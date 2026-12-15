-- Allow authenticated store admins to read private customer return/refund evidence.
-- Customer uploads remain private; only the store admin can create signed viewing URLs.
drop policy if exists "admin view order evidence" on storage.objects;
create policy "admin view order evidence"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'order-evidence'
    and public.is_store_admin()
  );
