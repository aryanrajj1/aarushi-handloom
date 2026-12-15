-- Email/password customer auth: delivery phone remains contact-only.
-- Customer order ownership is still bound to auth.uid(); do not match it to a phone number.
begin;

create or replace function public.place_customer_order_v4(
 p_customer_name text,
 p_phone text,
 p_address text,
 p_area text,
 p_notes text,
 p_items jsonb,
 p_reorder_of uuid default null
)
returns jsonb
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

 if p_phone !~ '^[0-9]{10}$' then
  raise exception 'Enter a valid 10-digit delivery contact number';
 end if;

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
