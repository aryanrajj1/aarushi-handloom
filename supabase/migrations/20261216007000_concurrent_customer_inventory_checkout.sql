-- Keep idempotent checkout protection and serialize inventory reservations
-- across different customers ordering the same product/variant concurrently.
begin;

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
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then
   raise exception 'Your cart is empty';
 end if;

 -- Prevent the same customer submission from creating duplicate orders.
 perform pg_advisory_xact_lock(hashtext(v_uid::text),hashtext(p_idempotency_key::text));
 select * into v_existing
 from public.orders
 where customer_user_id=v_uid
   and checkout_request_key=p_idempotency_key
 limit 1;
 if found then
   return jsonb_build_object('id',v_existing.id,'access_token',v_existing.customer_access_token);
 end if;

 -- Different customers use different idempotency keys, so lock the actual
 -- stock rows in a stable order. The next checkout waits, then v3 validates
 -- the remaining stock and either places the order or rejects insufficient stock.
 perform v.id
 from public.product_variants v
 join (
   select distinct (value->>'variant_id')::uuid as id
   from jsonb_array_elements(p_items)
   where nullif(value->>'variant_id','') is not null
 ) requested on requested.id=v.id
 order by v.id
 for update of v;

 perform p.id
 from public.products p
 join (
   select distinct (value->>'product_id')::uuid as id
   from jsonb_array_elements(p_items)
   where nullif(value->>'variant_id','') is null
 ) requested on requested.id=p.id
 order by p.id
 for update of p;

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
