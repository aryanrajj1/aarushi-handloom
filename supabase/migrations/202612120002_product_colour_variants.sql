-- Multi-colour, per-size inventory and per-colour photo galleries.
-- Existing products remain visible and keep their legacy stock until variants are configured.
begin;

create table if not exists public.product_colors (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  color_name text not null check (char_length(trim(color_name)) between 1 and 40),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(product_id, color_name),
  unique(id, product_id)
);

create table if not exists public.product_color_images (
  id uuid primary key default gen_random_uuid(),
  color_id uuid not null references public.product_colors(id) on delete cascade,
  image_url text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists product_color_images_color_sort_idx
  on public.product_color_images(color_id, sort_order, created_at);

create table if not exists public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null,
  color_id uuid not null,
  size text not null check (char_length(trim(size)) between 1 and 20),
  stock integer not null default 0 check (stock >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint product_variants_product_fk foreign key(product_id)
    references public.products(id) on delete cascade,
  constraint product_variants_color_fk foreign key(color_id, product_id)
    references public.product_colors(id, product_id) on delete cascade,
  unique(color_id, size)
);

alter table public.product_colors add column if not exists is_active boolean not null default true;
alter table public.product_variants add column if not exists is_active boolean not null default true;

create index if not exists product_variants_product_idx
  on public.product_variants(product_id);

alter table public.product_colors enable row level security;
alter table public.product_color_images enable row level security;
alter table public.product_variants enable row level security;

drop policy if exists "public read product colors" on public.product_colors;
create policy "public read product colors" on public.product_colors
  for select using (exists (
    select 1 from public.products p where p.id=product_id
      and ((p.is_active=true and product_colors.is_active=true) or public.is_store_admin())
  ));
drop policy if exists "admin manage product colors" on public.product_colors;
drop policy if exists "admin insert product colors" on public.product_colors;
drop policy if exists "admin update product colors" on public.product_colors;
drop policy if exists "admin delete product colors" on public.product_colors;
create policy "admin insert product colors" on public.product_colors
  for insert to authenticated with check (public.is_store_admin());
create policy "admin update product colors" on public.product_colors
  for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete product colors" on public.product_colors
  for delete to authenticated using (public.is_store_admin());

drop policy if exists "public read product color images" on public.product_color_images;
create policy "public read product color images" on public.product_color_images
  for select using (exists (
    select 1 from public.product_colors c join public.products p on p.id=c.product_id
    where c.id=color_id and ((p.is_active=true and c.is_active=true) or public.is_store_admin())
  ));
drop policy if exists "admin manage product color images" on public.product_color_images;
drop policy if exists "admin insert product color images" on public.product_color_images;
drop policy if exists "admin update product color images" on public.product_color_images;
drop policy if exists "admin delete product color images" on public.product_color_images;
create policy "admin insert product color images" on public.product_color_images
  for insert to authenticated with check (public.is_store_admin());
create policy "admin update product color images" on public.product_color_images
  for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete product color images" on public.product_color_images
  for delete to authenticated using (public.is_store_admin());

drop policy if exists "public read product variants" on public.product_variants;
create policy "public read product variants" on public.product_variants
  for select using (exists (
    select 1 from public.products p where p.id=product_id
      and ((p.is_active=true and product_variants.is_active=true) or public.is_store_admin())
  ));
drop policy if exists "admin manage product variants" on public.product_variants;
drop policy if exists "admin insert product variants" on public.product_variants;
drop policy if exists "admin update product variants" on public.product_variants;
drop policy if exists "admin delete product variants" on public.product_variants;
create policy "admin insert product variants" on public.product_variants
  for insert to authenticated with check (public.is_store_admin());
create policy "admin update product variants" on public.product_variants
  for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete product variants" on public.product_variants
  for delete to authenticated using (public.is_store_admin());

-- v3 checkout records the exact colour, size, variant and gallery selected by the buyer.
create or replace function public.place_customer_order_v3(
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
  v_variant public.product_variants%rowtype;
  v_size text;
  v_color text;
  v_qty integer;
  v_items jsonb := '[]'::jsonb;
  v_order_id uuid;
  v_access_token text;
  v_variant_id uuid;
  v_images jsonb;
begin
  if char_length(trim(coalesce(p_customer_name,'')))=0 then raise exception 'Customer name is required'; end if;
  if coalesce(p_phone,'') !~ '^[0-9]{10}$' then raise exception 'Enter a valid 10-digit mobile number'; end if;
  if exists(select 1 from public.blocked_customers where phone=p_phone) then
    raise exception 'This account is currently blocked from placing new orders. Please contact the store.';
  end if;
  if char_length(trim(coalesce(p_address,'')))=0 then raise exception 'Delivery address is required'; end if;
  if lower(coalesce(p_area,'')) not like '%munger%' then raise exception 'Delivery is available only within Munger'; end if;
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Your cart is empty'; end if;

  -- Validate aggregate quantities per exact variant/product, including duplicate cart lines.
  if exists (
    select 1 from (
      select (value->>'variant_id')::uuid as variant_id,
             sum((value->>'quantity')::integer) as requested_qty
      from jsonb_array_elements(p_items)
      where nullif(value->>'variant_id','') is not null
      group by (value->>'variant_id')::uuid
    ) requested join public.product_variants v on v.id=requested.variant_id
    where not v.is_active or requested.requested_qty>v.stock
  ) then raise exception 'Selected colour and size have insufficient stock'; end if;

  if exists (
    select 1 from (
      select (value->>'product_id')::uuid as product_id,
             sum((value->>'quantity')::integer) as requested_qty
      from jsonb_array_elements(p_items)
      where nullif(value->>'variant_id','') is null
      group by (value->>'product_id')::uuid
    ) requested left join public.products p on p.id=requested.product_id
    where p.id is null or p.is_active=false or requested.requested_qty>p.stock
  ) then raise exception 'One or more products are unavailable or have insufficient stock'; end if;

  for v_item in select value from jsonb_array_elements(p_items) loop
    v_qty := (v_item->>'quantity')::integer;
    if v_qty is null or v_qty<1 or v_qty>20 then raise exception 'Invalid item quantity'; end if;
    v_variant_id := nullif(v_item->>'variant_id','')::uuid;
    if v_variant_id is not null then
      select * into v_variant from public.product_variants where id=v_variant_id for update;
      if not found or not v_variant.is_active or v_variant.stock<v_qty then raise exception 'Selected colour and size are out of stock'; end if;
      if v_variant.product_id <> (v_item->>'product_id')::uuid then
        raise exception 'Selected variant does not belong to this product';
      end if;
      select * into v_product from public.products where id=v_variant.product_id and is_active=true;
      if not found then raise exception 'One of the selected products is unavailable'; end if;
      select c.color_name into v_color from public.product_colors c where c.id=v_variant.color_id and c.is_active=true;
      if not found then raise exception 'Selected colour is no longer available'; end if;
      v_size := v_variant.size;
      select coalesce(jsonb_agg(i.image_url order by i.sort_order,i.created_at),'[]'::jsonb)
        into v_images from public.product_color_images i where i.color_id=v_variant.color_id;
    else
      select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_active=true for update;
      if not found then raise exception 'One of the selected products is unavailable'; end if;
      v_size := nullif(trim(v_item->>'size'),'');
      v_color := nullif(trim(v_item->>'color'),'');
      v_images := '[]'::jsonb;
      if v_product.stock<v_qty then raise exception 'Insufficient stock for %',v_product.name; end if;
      if v_size is null or not(v_size=any(v_product.sizes)) then raise exception 'Selected size is unavailable for %',v_product.name; end if;
    end if;
    v_subtotal := v_subtotal + v_product.price*v_qty;
    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'product_id',v_product.id,'variant_id',v_variant_id,'name',v_product.name,
      'price',v_product.price,'size',v_size,'color',v_color,
      'images',v_images,'quantity',v_qty
    ));
  end loop;

  select charge into v_delivery from public.delivery_slabs
    where is_active=true and v_subtotal>=min_amount and (max_amount is null or v_subtotal<=max_amount)
    order by min_amount desc limit 1;
  if v_delivery is null then raise exception 'Delivery charge is not configured for this order amount'; end if;

  -- Deduct stock from the exact selected colour+size variant (legacy products retain old stock).
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_variant_id := nullif(v_item->>'variant_id','')::uuid;
    if v_variant_id is not null then
      update public.product_variants set stock=stock-(v_item->>'quantity')::integer,updated_at=now()
        where id=v_variant_id;
    else
      update public.products set stock=stock-(v_item->>'quantity')::integer,updated_at=now()
        where id=(v_item->>'product_id')::uuid;
    end if;
  end loop;

  insert into public.orders(customer_name,phone,address,area,notes,items,subtotal,delivery_charge,total,payment_method,status,reorder_of)
  values(trim(p_customer_name),p_phone,trim(p_address),trim(p_area),nullif(trim(coalesce(p_notes,'')),''),
    v_items,v_subtotal,v_delivery,v_subtotal+v_delivery,'COD','pending',p_reorder_of)
  returning id,customer_access_token into v_order_id,v_access_token;

  insert into public.order_status_history(order_id,status,changed_at) values(v_order_id,'pending',now());
  return jsonb_build_object('id',v_order_id,'access_token',v_access_token);
end;
$$;

-- Disable the previous v2 checkout RPC: otherwise callers could bypass the
-- colour/size variant inventory by submitting the legacy product-level stock.
revoke all on function public.place_customer_order_v2(text,text,text,text,text,jsonb,uuid) from public, anon, authenticated;

revoke all on function public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid) from public;
grant execute on function public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid) to anon,authenticated;

alter function public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid) set search_path = pg_catalog, public;

commit;
