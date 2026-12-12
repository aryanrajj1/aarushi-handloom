-- Cover foreign-key lookups and keep the legacy token-claim RPC guest-only.
begin;
create index if not exists order_requests_decided_by_idx
  on public.order_requests(decided_by);
create index if not exists order_status_history_changed_by_idx
  on public.order_status_history(changed_by);
create index if not exists orders_reorder_of_idx
  on public.orders(reorder_of);
create index if not exists product_variants_color_product_idx
  on public.product_variants(color_id,product_id);
create index if not exists products_category_id_idx
  on public.products(category_id);

revoke all on function public.claim_legacy_order_access_v1(text,text) from authenticated;
grant execute on function public.claim_legacy_order_access_v1(text,text) to anon;
commit;
