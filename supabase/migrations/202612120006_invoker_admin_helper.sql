-- Remove SECURITY DEFINER from the admin membership helper and narrow guest RPC grants.
begin;
grant select on public.admin_users to authenticated;
drop policy if exists "users can check own admin membership" on public.admin_users;
create policy "users can check own admin membership" on public.admin_users
  for select to authenticated using (user_id = (select auth.uid()));
create or replace function public.is_store_admin()
returns boolean language sql stable security invoker set search_path = pg_catalog, public
as $function$
  select exists (select 1 from public.admin_users where user_id = auth.uid());
$function$;
revoke all on function public.is_store_admin() from public, anon, authenticated;
grant execute on function public.is_store_admin() to authenticated;
revoke all on function public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid) from public, authenticated;
grant execute on function public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid) to anon;
revoke all on function public.get_customer_order_v2(uuid,text) from public, authenticated;
grant execute on function public.get_customer_order_v2(uuid,text) to anon;
revoke all on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) from public, authenticated;
grant execute on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) to anon;
commit;