-- Final checkout hardening: require a structured address with a six-digit PIN
-- at the database boundary as well as in the browser. Keeps v4 idempotency and
-- deterministic inventory row locking from migration 07000.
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
 if coalesce(p_customer_name,'') !~ '[^[:space:]]' then
   raise exception 'Customer name is required';
 end if;
 if coalesce(p_phone,'') !~ '^[0-9]{10}$' then
   raise exception 'Enter a valid 10-digit mobile number';
 end if;
 -- Expected format: house/flat, road, locality, optional landmark, PIN: 6 digits.
 if char_length(trim(coalesce(p_address,''))) < 20
    or array_length(string_to_array(p_address, ','),1) < 3
    or p_address !~ 'PIN: [0-9]{6}$' then
   raise exception 'Enter house/flat, road, locality and a valid 6-digit PIN code';
 end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then
   raise exception 'Your cart is empty';
 end if;

 -- Serialize retries for this user/key; return the original order if it exists.
 perform pg_advisory_xact_lock(hashtext(v_uid::text),hashtext(p_idempotency_key::text));
 select * into v_existing
 from public.orders
 where customer_user_id=v_uid and checkout_request_key=p_idempotency_key
 limit 1;
 if found then
   return jsonb_build_object('id',v_existing.id,'access_token',v_existing.customer_access_token);
 end if;

 -- Do not let a caller bypass per-size inventory by omitting variant_id
 -- for a product that has active colour/size variants.
 if exists (
   select 1
   from jsonb_array_elements(p_items) item
   join public.products p on p.id=(item->>'product_id')::uuid
   where nullif(item->>'variant_id','') is null
     and exists (
       select 1 from public.product_variants v
       where v.product_id=p.id and v.is_active=true
     )
 ) then
   raise exception 'Please select an available colour and size for each product';
 end if;

 -- Lock requested colour/size rows and legacy product rows in stable order.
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

 -- v3 revalidates each selected variant, price and stock, deducts stock and
 -- inserts the order in this same transaction. Any failure rolls everything back.
 v_result:=public.place_customer_order_v3(
   p_customer_name,p_phone,p_address,p_area,p_notes,p_items,p_reorder_of
 );

 update public.orders
 set customer_user_id=v_uid, checkout_request_key=p_idempotency_key
 where id=(v_result->>'id')::uuid;

 return v_result;
end;
$$;

revoke all on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid,uuid)
 from public,anon;
grant execute on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid,uuid)
 to authenticated;

commit;
