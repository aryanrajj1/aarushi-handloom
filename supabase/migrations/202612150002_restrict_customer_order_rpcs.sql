-- Order details and exchange/refund requests require an authenticated account.
begin;
revoke all on function public.get_customer_order_v2(uuid,text) from public,anon;
grant execute on function public.get_customer_order_v2(uuid,text) to authenticated;
revoke all on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) from public,anon;
grant execute on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) to authenticated;
commit;
