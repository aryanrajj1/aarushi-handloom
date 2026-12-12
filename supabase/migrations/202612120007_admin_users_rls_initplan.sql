-- Keep auth.uid() evaluation outside per-row policy execution.
drop policy if exists "users can check own admin membership" on public.admin_users;
create policy "users can check own admin membership" on public.admin_users
  for select to authenticated using (user_id = (select auth.uid()));