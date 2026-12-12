-- Ensure the public catalogue relations are readable by API roles; RLS policies
-- continue to restrict rows to active catalogue data and authorised admins.
begin;
grant select on public.product_colors, public.product_color_images, public.product_variants
  to anon, authenticated;

-- Harden legacy trigger helpers when present in this project's base schema.
do $migration$
begin
  if to_regprocedure('public.keep_order_total()') is not null then
    execute 'alter function public.keep_order_total() set search_path = pg_catalog, public';
  end if;
  if to_regprocedure('public.set_delivered_at()') is not null then
    execute 'alter function public.set_delivered_at() set search_path = pg_catalog, public';
  end if;
end
$migration$;
commit;
