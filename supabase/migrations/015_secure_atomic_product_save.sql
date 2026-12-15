-- Product creation updates several inventory tables. The RPC is intentionally
-- SECURITY DEFINER because authenticated admins are not granted direct INSERT/
-- DELETE privileges on those tables. The function itself enforces is_store_admin()
-- before making any changes and uses a pinned search_path.
alter function public.save_product_with_inventory_v1(
  uuid, text, numeric, text, uuid, text, boolean, boolean, jsonb, text[], integer
) security definer;

alter function public.save_product_with_inventory_v1(
  uuid, text, numeric, text, uuid, text, boolean, boolean, jsonb, text[], integer
) set search_path = pg_catalog, public;

revoke all on function public.save_product_with_inventory_v1(
  uuid, text, numeric, text, uuid, text, boolean, boolean, jsonb, text[], integer
) from public, anon;

grant execute on function public.save_product_with_inventory_v1(
  uuid, text, numeric, text, uuid, text, boolean, boolean, jsonb, text[], integer
) to authenticated;
