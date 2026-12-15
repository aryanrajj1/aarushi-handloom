-- Allow authenticated store admins to permanently remove completed orders and their private evidence.
begin;

-- Existing delivered orders have no reliable transition timestamp; start their
-- 5-day admin-removal waiting period from this migration instead of guessing.
update public.orders
set delivered_at = now()
where status = 'delivered' and delivered_at is null;


drop policy if exists "admin delete orders" on public.orders;
create policy "admin delete orders"
  on public.orders for delete to authenticated
  using (public.is_store_admin());

drop policy if exists "admin delete order evidence" on storage.objects;
create policy "admin delete order evidence"
  on storage.objects for delete to authenticated
  using (bucket_id = 'order-evidence' and public.is_store_admin());

commit;
