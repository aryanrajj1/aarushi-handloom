-- Idempotent checkout: the same browser submission key can create at most one order.
begin;

alter table public.orders
  add column if not exists checkout_request_key uuid;

create unique index if not exists orders_customer_checkout_request_key_uidx
  on public.orders(customer_user_id, checkout_request_key)
  where customer_user_id is not null and checkout_request_key is not null;

-- Disable the older wrapper signature so checkout must provide an idempotency key.
revoke all on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid)
  from public,anon,authenticated;

create or replace function public.place_customer_order_v4(
 p_customer_name text,
 p_phone text,
 p_address text,
 p_area text,
 p_notes text,
 p_items jsonb,
 p_reorder_of uuid,
 p_idempotency_key uuid
) returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public
as $$
declare
 v_result jsonb;
 v_uid uuid;
 v_existing public.orders%rowtype;
begin
 v_uid:=auth.uid();
 if v_uid is null then
   raise exception 'Please sign in before placing an order';
 end if;
 if p_idempotency_key is null then
   raise exception 'Checkout request key is missing. Please retry checkout.';
 end if;

 -- Serialize simultaneous retries carrying the same key.
 perform pg_advisory_xact_lock(hashtext(v_uid::text),hashtext(p_idempotency_key::text));

 select * into v_existing
 from public.orders
 where customer_user_id=v_uid
   and checkout_request_key=p_idempotency_key
 limit 1;

 if found then
   return jsonb_build_object('id',v_existing.id,'access_token',v_existing.customer_access_token);
 end if;

 -- Existing v3 routine atomically validates/deducts inventory and inserts the COD order.
 v_result:=public.place_customer_order_v3(
   p_customer_name,p_phone,p_address,p_area,p_notes,p_items,p_reorder_of
 );

 update public.orders
 set customer_user_id=v_uid,
     checkout_request_key=p_idempotency_key
 where id=(v_result->>'id')::uuid;

 return v_result;
end;
$$;

revoke all on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid,uuid)
  from public,anon;
grant execute on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid,uuid)
  to authenticated;

commit;
