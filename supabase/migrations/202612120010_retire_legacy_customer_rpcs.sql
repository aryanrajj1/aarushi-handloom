-- Apply only after the new frontend using token-based My Orders and v3 checkout is live.
-- Retire legacy phone-only lookup and product-level checkout paths after cutover.
begin;
revoke all on function public.place_customer_order(text,text,text,text,text,jsonb) from public, anon, authenticated;
do $migration$
begin
  if to_regprocedure('public.track_customer_order(text,text)') is not null then
    execute 'revoke all on function public.track_customer_order(text,text) from public, anon, authenticated';
  end if;
end
$migration$;
commit;
