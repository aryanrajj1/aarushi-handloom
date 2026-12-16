-- Prevent concurrent checkout transactions from overselling product or size stock.
-- Lock every requested inventory row in a stable order before the existing v3
-- checkout validates aggregate quantities and performs its stock deductions.
begin;

create or replace function public.place_customer_order_v4(
 p_customer_name text,
 p_phone text,
 p_address text,
 p_area text,
 p_notes text,
 p_items jsonb,
 p_reorder_of uuid default null
) returns jsonb
language plpgsql
security definer
set search_path=pg_catalog,public
as $$
declare
 v_result jsonb;
 v_uid uuid;
begin
 v_uid:=auth.uid();
 if v_uid is null then
   raise exception 'Please sign in before placing an order';
 end if;
 if coalesce(p_phone,'') !~ '^[0-9]{10}$' then
   raise exception 'Enter a valid 10-digit mobile number';
 end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then
   raise exception 'Your cart is empty';
 end if;

 -- Acquire locks for all size/colour variants in deterministic ID order.
 -- These locks are held until the order transaction commits or rolls back.
 perform v.id
 from public.product_variants v
 join (
   select distinct (value->>'variant_id')::uuid as id
   from jsonb_array_elements(p_items)
   where nullif(value->>'variant_id','') is not null
 ) requested on requested.id=v.id
 order by v.id
 for update of v;

 -- Legacy products without a variant are locked separately, also in stable order.
 perform p.id
 from public.products p
 join (
   select distinct (value->>'product_id')::uuid as id
   from jsonb_array_elements(p_items)
   where nullif(value->>'variant_id','') is null
 ) requested on requested.id=p.id
 order by p.id
 for update of p;

 -- The existing v3 routine now validates stock after these locks are acquired,
 -- then deducts stock and inserts the order in the same database transaction.
 v_result:=public.place_customer_order_v3(
   p_customer_name,p_phone,p_address,p_area,p_notes,p_items,p_reorder_of
 );

 update public.orders
 set customer_user_id=v_uid
 where id=(v_result->>'id')::uuid;

 return v_result;
end;
$$;

revoke all on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid) from public,anon;
grant execute on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid) to authenticated;

commit;
