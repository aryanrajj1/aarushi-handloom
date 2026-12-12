-- Aarushi Handloom order-management foundation.
-- Apply this migration after the existing supabase/schema.sql.
-- Does not delete existing orders or modify the live deployment.

begin;

-- Customer access is granted per order using an unguessable token returned once at checkout.
alter table public.orders
  add column if not exists customer_access_token text not null default encode(gen_random_bytes(32), 'hex'),
  add column if not exists delivered_at timestamptz,
  add column if not exists updated_at timestamptz not null default now(),
  add column if not exists reorder_of uuid references public.orders(id) on delete set null;

create unique index if not exists orders_customer_access_token_uidx
  on public.orders(customer_access_token);

alter table public.orders drop constraint if exists orders_status_check;
alter table public.orders
  add constraint orders_status_check
  check (status in ('pending','accepted','rejected','preparing','out_for_delivery','delivered','cancelled'));

alter table public.products
  add column if not exists is_featured boolean not null default false;

-- A block list is keyed by the customer's phone number. Blocked customers can still
-- use existing order access tokens to see their history, but checkout is denied.
create table if not exists public.blocked_customers (
  phone text primary key check (phone ~ '^[0-9]{10}$'),
  blocked_at timestamptz not null default now()
);

alter table public.blocked_customers enable row level security;
drop policy if exists "admin manage blocked customers" on public.blocked_customers;
create policy "admin manage blocked customers"
  on public.blocked_customers for all
  using (public.is_store_admin())
  with check (public.is_store_admin());

-- Durable order timeline. Status changes are captured by a database trigger so
-- an admin action cannot update an order without creating a timeline entry.
create table if not exists public.order_status_history (
  id bigint generated always as identity primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  status text not null,
  changed_at timestamptz not null default now(),
  changed_by uuid references auth.users(id) on delete set null
);

-- Seed one current-status timeline entry for orders that existed before this feature.
-- This preserves prior orders without inventing unavailable historical transitions.
insert into public.order_status_history(order_id,status,changed_at)
select o.id,o.status,coalesce(o.delivered_at,o.created_at)
from public.orders o
where not exists (
  select 1 from public.order_status_history h where h.order_id=o.id
);

create index if not exists order_status_history_order_time_idx
  on public.order_status_history(order_id, changed_at, id);

alter table public.order_status_history enable row level security;
drop policy if exists "admin read order status history" on public.order_status_history;
create policy "admin read order status history"
  on public.order_status_history for select
  using (public.is_store_admin());

-- Customer requests and delivery evidence. The customer-facing app calls the
-- security-definer RPCs below; direct public table access remains disabled.
create table if not exists public.order_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  request_type text not null check (request_type in ('cancellation','exchange','refund','damage_report')),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','old_product_received','old_product_accepted','old_product_rejected','replacement_shipped','exchange_received','resolved')),
  reason text not null check (char_length(trim(reason)) between 3 and 1000),
  admin_reason text,
  evidence_urls text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  decided_by uuid references auth.users(id) on delete set null,
  constraint order_requests_rejection_reason_required
    check (status not in ('rejected','old_product_rejected') or nullif(trim(admin_reason),'') is not null)
);

create index if not exists order_requests_order_time_idx
  on public.order_requests(order_id, created_at desc);
create index if not exists order_requests_type_status_idx
  on public.order_requests(request_type, status, created_at desc);

alter table public.order_requests enable row level security;
drop policy if exists "admin manage order requests" on public.order_requests;
create policy "admin manage order requests"
  on public.order_requests for all
  using (public.is_store_admin())
  with check (public.is_store_admin());

create or replace function public.set_order_updated_at()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
  new.updated_at := now();
  if new.status = 'delivered' and old.status is distinct from 'delivered' then
    new.delivered_at := coalesce(new.delivered_at, now());
  end if;
  return new;
end;
$$;

drop trigger if exists orders_set_updated_at on public.orders;
create trigger orders_set_updated_at
before update on public.orders
for each row execute function public.set_order_updated_at();

create or replace function public.record_order_status_change()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if old.status is distinct from new.status then
    insert into public.order_status_history(order_id, status, changed_at, changed_by)
    values (new.id, new.status, now(), auth.uid());
  end if;
  return new;
end;
$$;

drop trigger if exists orders_record_status_change on public.orders;
create trigger orders_record_status_change
after update of status on public.orders
for each row execute function public.record_order_status_change();
revoke all on function public.record_order_status_change() from public, anon, authenticated;

create or replace function public.set_order_request_updated_at()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists order_requests_set_updated_at on public.order_requests;
create trigger order_requests_set_updated_at
before update on public.order_requests
for each row execute function public.set_order_request_updated_at();

-- New checkout RPC. It revalidates products, sizes, stock, blocked phone numbers,
-- subtotal and delivery slab inside PostgreSQL, then reserves stock atomically.
-- Returns {id, access_token}; the client stores the token locally for My Orders.
create or replace function public.place_customer_order_v2(
  p_customer_name text,
  p_phone text,
  p_address text,
  p_area text,
  p_notes text,
  p_items jsonb,
  p_reorder_of uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_subtotal numeric(10,2) := 0;
  v_delivery numeric(10,2);
  v_item jsonb;
  v_product public.products%rowtype;
  v_size text;
  v_qty integer;
  v_color text;
  v_items jsonb := '[]'::jsonb;
  v_order_id uuid;
  v_access_token text;
begin
  if char_length(trim(coalesce(p_customer_name,''))) = 0 then
    raise exception 'Customer name is required';
  end if;
  if coalesce(p_phone,'') !~ '^[0-9]{10}$' then
    raise exception 'Enter a valid 10-digit mobile number';
  end if;
  if exists (select 1 from public.blocked_customers where phone = p_phone) then
    raise exception 'This account is currently blocked from placing new orders. Please contact the store.';
  end if;
  if char_length(trim(coalesce(p_address,''))) = 0 then
    raise exception 'Delivery address is required';
  end if;
  if lower(coalesce(p_area,'')) not like '%munger%' then
    raise exception 'Delivery is available only within Munger';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Your cart is empty';
  end if;

  -- Reject aggregate quantities that exceed stock, including duplicate cart lines.
  if exists (
    select 1
    from (
      select (value->>'product_id')::uuid as product_id,
             sum((value->>'quantity')::integer) as requested_qty
      from jsonb_array_elements(p_items)
      group by (value->>'product_id')::uuid
    ) cart
    left join public.products p on p.id = cart.product_id
    where p.id is null or p.is_active = false or cart.requested_qty > p.stock
  ) then
    raise exception 'One or more products are unavailable or have insufficient stock';
  end if;

  for v_item in select value from jsonb_array_elements(p_items) loop
    select * into v_product
    from public.products
    where id = (v_item->>'product_id')::uuid
      and is_active = true
    for update;

    if not found then
      raise exception 'One of the selected products is unavailable';
    end if;

    v_qty := (v_item->>'quantity')::integer;
    v_size := nullif(trim(v_item->>'size'),'');
    v_color := nullif(trim(v_item->>'color'),'');
    if v_qty < 1 or v_qty > 20 then
      raise exception 'Invalid item quantity';
    end if;
    if v_size is null or not (v_size = any(v_product.sizes)) then
      raise exception 'Selected size is unavailable for %', v_product.name;
    end if;

    v_subtotal := v_subtotal + (v_product.price * v_qty);
    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'product_id',v_product.id,
      'name',v_product.name,
      'price',v_product.price,
      'size',v_size,
      'color',v_color,
      'quantity',v_qty
    ));
  end loop;

  select charge into v_delivery
  from public.delivery_slabs
  where is_active = true
    and v_subtotal >= min_amount
    and (max_amount is null or v_subtotal <= max_amount)
  order by min_amount desc
  limit 1;

  if v_delivery is null then
    raise exception 'Delivery charge is not configured for this order amount';
  end if;

  -- Reserve stock only after all input and delivery charges have been validated.
  for v_item in select value from jsonb_array_elements(p_items) loop
    update public.products
    set stock = stock - (v_item->>'quantity')::integer,
        updated_at = now()
    where id = (v_item->>'product_id')::uuid;
  end loop;

  insert into public.orders(
    customer_name,phone,address,area,notes,items,subtotal,
    delivery_charge,total,payment_method,status,reorder_of
  )
  values(
    trim(p_customer_name),p_phone,trim(p_address),trim(p_area),
    nullif(trim(coalesce(p_notes,'')),''),
    v_items,v_subtotal,v_delivery,v_subtotal + v_delivery,
    'COD','pending',p_reorder_of
  )
  returning id, customer_access_token into v_order_id, v_access_token;

  insert into public.order_status_history(order_id,status,changed_at)
  values(v_order_id,'pending',now());

  return jsonb_build_object('id',v_order_id,'access_token',v_access_token);
end;
$$;

-- Keep the current storefront's checkout and order tracker working during rollout.
-- Retire these legacy RPCs only after the new frontend is live (migration 010).
revoke all on function public.place_customer_order_v2(text,text,text,text,text,jsonb,uuid) from public;
grant execute on function public.place_customer_order_v2(text,text,text,text,text,jsonb,uuid) to anon, authenticated;

-- Read one customer order only when both its UUID and its unguessable access token match.
create or replace function public.get_customer_order_v2(
  p_order_id uuid,
  p_access_token text
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_order public.orders%rowtype;
begin
  select * into v_order
  from public.orders
  where id = p_order_id
    and customer_access_token = p_access_token;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'order', to_jsonb(v_order) - 'customer_access_token',
    'status_history', coalesce((
      select jsonb_agg(jsonb_build_object(
        'status',h.status,'changed_at',h.changed_at
      ) order by h.changed_at,h.id)
      from public.order_status_history h
      where h.order_id = v_order.id
    ),'[]'::jsonb),
    'requests', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',r.id,'request_type',r.request_type,'status',r.status,
        'reason',r.reason,'admin_reason',r.admin_reason,
        'evidence_urls',r.evidence_urls,'created_at',r.created_at,'updated_at',r.updated_at
      ) order by r.created_at desc)
      from public.order_requests r
      where r.order_id = v_order.id
    ),'[]'::jsonb)
  );
end;
$$;

revoke all on function public.get_customer_order_v2(uuid,text) from public;
grant execute on function public.get_customer_order_v2(uuid,text) to anon, authenticated;

-- Customer cancellation, exchange, refund and damage-report requests are created
-- through this token-checked RPC. Exchange/refund/damage proof is mandatory.
create or replace function public.create_customer_order_request_v2(
  p_order_id uuid,
  p_access_token text,
  p_request_type text,
  p_reason text,
  p_evidence_urls text[] default '{}'
) returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_order public.orders%rowtype;
  v_request_id uuid;
  v_initial_status text := 'pending';
begin
  select * into v_order
  from public.orders
  where id = p_order_id
    and customer_access_token = p_access_token
  for update;

  if not found then
    raise exception 'Order could not be found. Check your order access details.';
  end if;
  if p_request_type not in ('cancellation','exchange','refund','damage_report') then
    raise exception 'Invalid request type';
  end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then
    raise exception 'Please provide a reason for your request';
  end if;

  if p_request_type = 'cancellation' then
    -- Cancellation is allowed only while the order is still pending (before admin acceptance).
    if v_order.status <> 'pending' then
      raise exception 'Orders can only be cancelled before the store accepts them';
    end if;
    update public.orders set status = 'cancelled' where id = p_order_id;
    v_initial_status := 'approved';
  else
    if coalesce(cardinality(p_evidence_urls),0) > 5 then
      raise exception 'A maximum of 5 evidence photos is allowed';
    end if;
    if exists (
      select 1 from unnest(coalesce(p_evidence_urls,'{}'::text[])) as evidence(path)
      where left(evidence.path, length(p_order_id::text || '/' || p_access_token || '/'))
        <> p_order_id::text || '/' || p_access_token || '/'
         or length(evidence.path) <= length(p_order_id::text || '/' || p_access_token || '/')
    ) then
      raise exception 'Evidence must belong to this order access folder';
    end if;
    if v_order.status <> 'delivered' or v_order.delivered_at is null then
      raise exception 'This request is available only after delivery';
    end if;
    if now() > v_order.delivered_at + interval '5 days' then
      raise exception 'The 5-day request period has ended';
    end if;
    if coalesce(array_length(p_evidence_urls,1),0) = 0 then
      raise exception 'Please attach product photo/video proof';
    end if;
    if p_request_type = 'exchange' and exists (
      select 1 from public.order_requests r
      where r.order_id = p_order_id
        and r.request_type = 'exchange'
        and r.status in ('approved','old_product_received','old_product_accepted','replacement_shipped','exchange_received')
    ) then
      raise exception 'A second exchange is not available. Please contact the store for manual assistance.';
    end if;
    if exists (
      select 1 from public.order_requests r
      where r.order_id = p_order_id
        and r.request_type = p_request_type
        and r.status = 'pending'
    ) then
      raise exception 'A request of this type is already pending';
    end if;
  end if;

  insert into public.order_requests(
    order_id,request_type,status,reason,evidence_urls
  )
  values(
    p_order_id,p_request_type,v_initial_status,trim(p_reason),
    coalesce(p_evidence_urls,'{}'::text[])
  )
  returning id into v_request_id;

  return v_request_id;
end;
$$;

revoke all on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) from public;
grant execute on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) to anon, authenticated;

-- Private evidence bucket. A customer can upload/read only under the matching
-- order-id/access-token folder; admins can read evidence for review.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('order-evidence','order-evidence',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "customer upload evidence for token order" on storage.objects;
create policy "customer upload evidence for token order"
  on storage.objects for insert to anon, authenticated
  with check (
    bucket_id='order-evidence'
    and exists (
      select 1 from public.orders o
      where o.id::text=(storage.foldername(name))[1]
        and o.customer_access_token=(storage.foldername(name))[2]
    )
  );

drop policy if exists "customer and admin read order evidence" on storage.objects;
create policy "customer and admin read order evidence"
  on storage.objects for select to anon, authenticated
  using (
    bucket_id='order-evidence'
    and (
      public.is_store_admin()
      or exists (
        select 1 from public.orders o
        where o.id::text=(storage.foldername(name))[1]
          and o.customer_access_token=(storage.foldername(name))[2]
      )
    )
  );


-- Harden fixed search paths for SECURITY DEFINER and legacy RPC functions.
alter function public.is_store_admin() set search_path = pg_catalog, public;
alter function public.place_customer_order_v2(text,text,text,text,text,jsonb,uuid) set search_path = pg_catalog, public;
alter function public.get_customer_order_v2(uuid,text) set search_path = pg_catalog, public;
alter function public.create_customer_order_request_v2(uuid,text,text,text,text[]) set search_path = pg_catalog, public;
do $harden$
begin
  if to_regprocedure('public.track_customer_order(text,text)') is not null then
    execute 'alter function public.track_customer_order(text,text) set search_path = pg_catalog, public';
  end if;
end
$harden$;

commit;
