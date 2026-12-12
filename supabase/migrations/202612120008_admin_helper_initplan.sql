create or replace function public.is_store_admin()
returns boolean language sql stable security invoker set search_path = pg_catalog, public
as $function$ select exists (select 1 from public.admin_users where user_id = (select auth.uid())); $function$;