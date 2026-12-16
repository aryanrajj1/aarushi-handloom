-- AARUSHI HANDLOOM database setup for Supabase
create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.is_store_admin()
returns boolean language sql stable security invoker set search_path = pg_catalog, public
as $function$ select exists (select 1 from public.admin_users where user_id = auth.uid()); $function$;
grant select on public.admin_users to authenticated;
drop policy if exists "users can check own admin membership" on public.admin_users;
create policy "users can check own admin membership" on public.admin_users
  for select to authenticated using (user_id = (select auth.uid()));
revoke all on function public.is_store_admin() from public, anon;
grant execute on function public.is_store_admin() to authenticated;

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(trim(name)) between 1 and 60),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  price numeric(10,2) not null check (price >= 0),
  image_url text,
  category_id uuid references public.categories(id) on delete set null,
  sizes text[] not null default array['Free Size']::text[],
  stock integer not null default 0 check (stock >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.delivery_slabs (
  id uuid primary key default gen_random_uuid(),
  min_amount numeric(10,2) not null default 0 check (min_amount >= 0),
  max_amount numeric(10,2) check (max_amount is null or max_amount >= min_amount),
  charge numeric(10,2) not null default 0 check (charge >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_name text not null,
  phone text not null check (phone ~ '^[0-9]{10}$'),
  address text not null,
  area text not null,
  notes text,
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  subtotal numeric(10,2) not null check (subtotal >= 0),
  delivery_charge numeric(10,2) not null check (delivery_charge >= 0),
  total numeric(10,2) not null check (total = subtotal + delivery_charge),
  payment_method text not null default 'COD' check (payment_method = 'COD'),
  status text not null default 'pending' check (status in ('pending','accepted','rejected','preparing','out_for_delivery','delivered')),
  delivery_time text,
  created_at timestamptz not null default now()
);

alter table public.admin_users enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.delivery_slabs enable row level security;
alter table public.orders enable row level security;

-- Public can view active catalogue and delivery charges. Only admin can change them.
drop policy if exists "public read active categories" on public.categories;
drop policy if exists "authenticated read categories" on public.categories;
create policy "public read active categories" on public.categories for select to anon using (is_active = true);
create policy "authenticated read categories" on public.categories for select to authenticated using (is_active = true or public.is_store_admin());
drop policy if exists "admin manage categories" on public.categories;
drop policy if exists "admin insert categories" on public.categories;
drop policy if exists "admin update categories" on public.categories;
drop policy if exists "admin delete categories" on public.categories;
create policy "admin insert categories" on public.categories for insert to authenticated with check (public.is_store_admin());
create policy "admin update categories" on public.categories for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete categories" on public.categories for delete to authenticated using (public.is_store_admin());

drop policy if exists "public read active products" on public.products;
drop policy if exists "authenticated read products" on public.products;
create policy "public read active products" on public.products for select to anon using (is_active = true);
create policy "authenticated read products" on public.products for select to authenticated using (is_active = true or public.is_store_admin());
drop policy if exists "admin manage products" on public.products;
drop policy if exists "admin insert products" on public.products;
drop policy if exists "admin update products" on public.products;
drop policy if exists "admin delete products" on public.products;
create policy "admin insert products" on public.products for insert to authenticated with check (public.is_store_admin());
create policy "admin update products" on public.products for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete products" on public.products for delete to authenticated using (public.is_store_admin());

drop policy if exists "public read delivery slabs" on public.delivery_slabs;
drop policy if exists "authenticated read delivery slabs" on public.delivery_slabs;
create policy "public read delivery slabs" on public.delivery_slabs for select to anon using (is_active = true);
create policy "authenticated read delivery slabs" on public.delivery_slabs for select to authenticated using (is_active = true or public.is_store_admin());
drop policy if exists "admin manage delivery slabs" on public.delivery_slabs;
drop policy if exists "admin insert delivery slabs" on public.delivery_slabs;
drop policy if exists "admin update delivery slabs" on public.delivery_slabs;
drop policy if exists "admin delete delivery slabs" on public.delivery_slabs;
create policy "admin insert delivery slabs" on public.delivery_slabs for insert to authenticated with check (public.is_store_admin());
create policy "admin update delivery slabs" on public.delivery_slabs for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete delivery slabs" on public.delivery_slabs for delete to authenticated using (public.is_store_admin());

drop policy if exists "customer can place order" on public.orders;
create policy "customer can place order" on public.orders for insert with check (
  status = 'pending' and payment_method = 'COD' and phone ~ '^[0-9]{10}$'
  and char_length(trim(customer_name)) > 0 and char_length(trim(address)) > 0
  and lower(area) like '%munger%'
);
drop policy if exists "admin read orders" on public.orders;
create policy "admin read orders" on public.orders for select to authenticated using (public.is_store_admin());
drop policy if exists "admin update orders" on public.orders;
create policy "admin update orders" on public.orders for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());

-- Product image storage bucket (public read; authenticated store admins upload/delete).
insert into storage.buckets (id, name, public) values ('products','products',true) on conflict (id) do nothing;
drop policy if exists "public view product images" on storage.objects;
create policy "public view product images" on storage.objects for select using (bucket_id = 'products');
drop policy if exists "admin upload product images" on storage.objects;
create policy "admin upload product images" on storage.objects for insert to authenticated with check (bucket_id = 'products' and public.is_store_admin());
drop policy if exists "admin update product images" on storage.objects;
create policy "admin update product images" on storage.objects for update to authenticated using (bucket_id = 'products' and public.is_store_admin()) with check (bucket_id = 'products' and public.is_store_admin());
drop policy if exists "admin delete product images" on storage.objects;
create policy "admin delete product images" on storage.objects for delete to authenticated using (bucket_id = 'products' and public.is_store_admin());

-- Suggested starter delivery slabs; change these in Admin > Delivery slabs.
insert into public.delivery_slabs (min_amount,max_amount,charge) values (0,499,50),(500,999,30),(1000,null,0);

-- Secure public checkout: prices and delivery charges are recalculated in the database,
-- so a browser cannot change the amount by editing client-side values.
drop policy if exists "customer can place order" on public.orders;
create or replace function public.place_customer_order(
  p_customer_name text,
  p_phone text,
  p_address text,
  p_area text,
  p_notes text,
  p_items jsonb
) returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_subtotal numeric(10,2) := 0;
  v_delivery numeric(10,2) := 0;
  v_total numeric(10,2) := 0;
  v_item jsonb;
  v_product public.products%rowtype;
  v_size text;
  v_qty integer;
  v_items jsonb := '[]'::jsonb;
  v_order_id uuid;
begin
  if char_length(trim(coalesce(p_customer_name,''))) = 0 then raise exception 'Customer name is required'; end if;
  if p_phone !~ '^[0-9]{10}$' then raise exception 'Enter a valid 10-digit mobile number'; end if;
  if char_length(trim(coalesce(p_address,''))) = 0 then raise exception 'Delivery address is required'; end if;
  if lower(coalesce(p_area,'')) not like '%munger%' then raise exception 'Delivery is available only within Munger'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Your cart is empty'; end if;

  for v_item in select value from jsonb_array_elements(p_items) loop
    select * into v_product from public.products where id = (v_item->>'product_id')::uuid and is_active = true;
    if not found then raise exception 'One of the selected products is unavailable'; end if;
    v_qty := (v_item->>'quantity')::integer;
    v_size := v_item->>'size';
    if v_qty < 1 or v_qty > 20 then raise exception 'Invalid item quantity'; end if;
    if v_product.stock < v_qty then raise exception 'Insufficient stock for %', v_product.name; end if;
    if not (v_size = any(v_product.sizes)) then raise exception 'Selected size is unavailable for %', v_product.name; end if;
    v_subtotal := v_subtotal + (v_product.price * v_qty);
    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'product_id',v_product.id,'name',v_product.name,'price',v_product.price,
      'size',v_size,'quantity',v_qty
    ));
  end loop;

  select charge into v_delivery from public.delivery_slabs
   where is_active = true and v_subtotal >= min_amount and (max_amount is null or v_subtotal <= max_amount)
   order by min_amount desc limit 1;
  if v_delivery is null then raise exception 'Delivery charge is not configured for this order amount'; end if;
  v_total := v_subtotal + v_delivery;

  insert into public.orders(customer_name,phone,address,area,notes,items,subtotal,delivery_charge,total,payment_method,status)
  values(trim(p_customer_name),p_phone,trim(p_address),trim(p_area),nullif(trim(coalesce(p_notes,'')),''),v_items,v_subtotal,v_delivery,v_total,'COD','pending')
  returning id into v_order_id;
  return v_order_id;
end;
$$;
revoke all on function public.place_customer_order(text,text,text,text,text,jsonb) from public;
grant execute on function public.place_customer_order(text,text,text,text,text,jsonb) to anon, authenticated;


-- Customer account profile support: saved addresses and private profile-photo storage.
create table if not exists public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  label text not null default 'Home' check (label in ('Home','Work','Other')),
  recipient_name text not null,
  phone text not null check (phone ~ '^[0-9]{10}$'),
  address_line text not null,
  area text not null,
  city text not null,
  state text not null,
  pincode text not null check (pincode ~ '^[0-9]{6}$'),
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists customer_addresses_user_id_idx on public.customer_addresses(user_id);
create unique index if not exists customer_addresses_one_default_idx on public.customer_addresses(user_id) where is_default = true;
alter table public.customer_addresses enable row level security;
drop policy if exists "customers manage own addresses" on public.customer_addresses;
create policy "customers manage own addresses" on public.customer_addresses
 for all to authenticated using (user_id = (select auth.uid()))
 with check (user_id = (select auth.uid()));

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('customer-avatars','customer-avatars',true,3145728,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=3145728,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "customers upload own avatar" on storage.objects;
create policy "customers upload own avatar" on storage.objects for insert to authenticated
 with check (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "customers update own avatar" on storage.objects;
create policy "customers update own avatar" on storage.objects for update to authenticated
 using (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text)
 with check (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "customers delete own avatar" on storage.objects;
create policy "customers delete own avatar" on storage.objects for delete to authenticated
 using (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
