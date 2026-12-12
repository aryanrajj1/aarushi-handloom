begin;
drop policy if exists "customer and admin read order evidence" on storage.objects;
drop policy if exists "customer read order evidence by token" on storage.objects;
drop policy if exists "admin read order evidence" on storage.objects;
create policy "customer read order evidence by token"
  on storage.objects for select to anon
  using (
    bucket_id = 'order-evidence'
    and exists (
      select 1 from public.orders o
      where o.id::text = (storage.foldername(name))[1]
        and o.customer_access_token = (storage.foldername(name))[2]
    )
  );
create policy "admin read order evidence"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'order-evidence'
    and (
      public.is_store_admin()
      or exists (
        select 1 from public.orders o
        where o.id::text = (storage.foldername(name))[1]
          and o.customer_access_token = (storage.foldername(name))[2]
      )
    )
  );
commit;