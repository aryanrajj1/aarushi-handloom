-- Restrict admin-role checks to signed-in users while keeping the catalogue public.
begin;

revoke all on function public.is_store_admin() from public, anon;
grant execute on function public.is_store_admin() to authenticated;

-- Public visitors see active catalogue data only; signed-in admins can also see inactive rows.
drop policy if exists "public read active categories" on public.categories;
drop policy if exists "authenticated read categories" on public.categories;
create policy "public read active categories" on public.categories for select to anon using (is_active = true);
create policy "authenticated read categories" on public.categories for select to authenticated using (is_active = true or public.is_store_admin());

drop policy if exists "public read active products" on public.products;
drop policy if exists "authenticated read products" on public.products;
create policy "public read active products" on public.products for select to anon using (is_active = true);
create policy "authenticated read products" on public.products for select to authenticated using (is_active = true or public.is_store_admin());

drop policy if exists "public read delivery slabs" on public.delivery_slabs;
drop policy if exists "authenticated read delivery slabs" on public.delivery_slabs;
create policy "public read delivery slabs" on public.delivery_slabs for select to anon using (is_active = true);
create policy "authenticated read delivery slabs" on public.delivery_slabs for select to authenticated using (is_active = true or public.is_store_admin());

drop policy if exists "public read product colors" on public.product_colors;
drop policy if exists "authenticated read product colors" on public.product_colors;
create policy "public read product colors" on public.product_colors for select to anon using (
  exists (select 1 from public.products p where p.id = product_colors.product_id and p.is_active = true and product_colors.is_active = true)
);
create policy "authenticated read product colors" on public.product_colors for select to authenticated using (
  exists (select 1 from public.products p where p.id = product_colors.product_id and ((p.is_active = true and product_colors.is_active = true) or public.is_store_admin()))
);

drop policy if exists "public read product variants" on public.product_variants;
drop policy if exists "authenticated read product variants" on public.product_variants;
create policy "public read product variants" on public.product_variants for select to anon using (
  exists (select 1 from public.products p where p.id = product_variants.product_id and p.is_active = true and product_variants.is_active = true)
);
create policy "authenticated read product variants" on public.product_variants for select to authenticated using (
  exists (select 1 from public.products p where p.id = product_variants.product_id and ((p.is_active = true and product_variants.is_active = true) or public.is_store_admin()))
);

drop policy if exists "public read product color images" on public.product_color_images;
drop policy if exists "authenticated read product color images" on public.product_color_images;
create policy "public read product color images" on public.product_color_images for select to anon using (
  exists (select 1 from public.product_colors c join public.products p on p.id = c.product_id
          where c.id = product_color_images.color_id and p.is_active = true and c.is_active = true)
);
create policy "authenticated read product color images" on public.product_color_images for select to authenticated using (
  exists (select 1 from public.product_colors c join public.products p on p.id = c.product_id
          where c.id = product_color_images.color_id and ((p.is_active = true and c.is_active = true) or public.is_store_admin()))
);

-- These policies are administrative and must never apply to anonymous visitors.
drop policy if exists "admin manage blocked customers" on public.blocked_customers;
create policy "admin manage blocked customers" on public.blocked_customers for all to authenticated
  using (public.is_store_admin()) with check (public.is_store_admin());

drop policy if exists "admin manage order requests" on public.order_requests;
create policy "admin manage order requests" on public.order_requests for all to authenticated
  using (public.is_store_admin()) with check (public.is_store_admin());

drop policy if exists "admin read order status history" on public.order_status_history;
create policy "admin read order status history" on public.order_status_history for select to authenticated
  using (public.is_store_admin());

drop policy if exists "admin read orders" on public.orders;
create policy "admin read orders" on public.orders for select to authenticated
  using (public.is_store_admin());

drop policy if exists "admin update orders" on public.orders;
create policy "admin update orders" on public.orders for update to authenticated
  using (public.is_store_admin()) with check (public.is_store_admin());

commit;
