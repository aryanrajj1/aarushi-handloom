-- Apply only after the new frontend is live and legacy orders can claim token access.
-- Disable old checkout and phone-only tracking; existing orders remain accessible through claimed tokens.
begin;
revoke all on function public.place_customer_order(text,text,text,text,text,jsonb) from public,anon,authenticated;
do $migration$
begin
  if to_regprocedure('public.track_customer_order(text,text)') is not null then
    execute 'revoke all on function public.track_customer_order(text,text) from public,anon,authenticated';
  end if;
end
$migration$;
commit;
