-- Customer checkout no longer calculates delivery charge from delivery_slabs.
-- The store admin sets the per-order charge after the order is received.
begin;
do $migration$
declare
  v_definition text;
  v_old text := $old$select charge into v_delivery from public.delivery_slabs
    where is_active=true and v_subtotal>=min_amount and (max_amount is null or v_subtotal<=max_amount)
    order by min_amount desc limit 1;
  if v_delivery is null then raise exception 'Delivery charge is not configured for this order amount'; end if;$old$;
  v_new text := 'v_delivery := 0;';
begin
  select pg_get_functiondef('public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid)'::regprocedure)
    into v_definition;
  if position(v_old in v_definition)=0 then
    raise exception 'Expected delivery slab logic was not found; migration stopped safely.';
  end if;
  v_definition := replace(v_definition,v_old,v_new);
  execute v_definition;
end
$migration$;
commit;
