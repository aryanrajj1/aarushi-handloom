-- Ensure the public catalogue relations are readable by API roles; RLS policies
-- continue to restrict rows to active catalogue data and authorised admins.
begin;
grant select on public.product_colors, public.product_color_images, public.product_variants
  to anon, authenticated;

-- Harden the two pre-existing trigger helpers flagged by the database advisor.
alter function public.keep_order_total() set search_path = pg_catalog, public;
alter function public.set_delivered_at() set search_path = pg_catalog, public;
commit;
