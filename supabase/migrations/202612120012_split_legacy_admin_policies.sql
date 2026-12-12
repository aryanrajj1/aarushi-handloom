-- Replace legacy PUBLIC-wide admin policies from the manually provisioned base schema.
-- Admin write access is explicitly limited to authenticated store admins.
begin;

drop policy if exists "admin manage categories" on public.categories;
drop policy if exists "admin insert categories" on public.categories;
drop policy if exists "admin update categories" on public.categories;
drop policy if exists "admin delete categories" on public.categories;
create policy "admin insert categories" on public.categories
  for insert to authenticated with check (public.is_store_admin());
create policy "admin update categories" on public.categories
  for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete categories" on public.categories
  for delete to authenticated using (public.is_store_admin());

drop policy if exists "admin manage products" on public.products;
drop policy if exists "admin insert products" on public.products;
drop policy if exists "admin update products" on public.products;
drop policy if exists "admin delete products" on public.products;
create policy "admin insert products" on public.products
  for insert to authenticated with check (public.is_store_admin());
create policy "admin update products" on public.products
  for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete products" on public.products
  for delete to authenticated using (public.is_store_admin());

drop policy if exists "admin manage delivery slabs" on public.delivery_slabs;
drop policy if exists "admin insert delivery slabs" on public.delivery_slabs;
drop policy if exists "admin update delivery slabs" on public.delivery_slabs;
drop policy if exists "admin delete delivery slabs" on public.delivery_slabs;
create policy "admin insert delivery slabs" on public.delivery_slabs
  for insert to authenticated with check (public.is_store_admin());
create policy "admin update delivery slabs" on public.delivery_slabs
  for update to authenticated using (public.is_store_admin()) with check (public.is_store_admin());
create policy "admin delete delivery slabs" on public.delivery_slabs
  for delete to authenticated using (public.is_store_admin());

commit;
