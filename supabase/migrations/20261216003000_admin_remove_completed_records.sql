-- Allow authenticated store admins to permanently remove completed orders and their private evidence.
begin;

drop policy if exists "admin delete orders" on public.orders;
create policy "admin delete orders"
  on public.orders for delete to authenticated
  using (public.is_store_admin());

drop policy if exists "admin delete order evidence" on storage.objects;
create policy "admin delete order evidence"
  on storage.objects for delete to authenticated
  using (bucket_id = 'order-evidence' and public.is_store_admin());

commit;
