-- Keep the admin UI and database validation in sync: one main photo plus five
-- additional photos are supported for each colour.
begin;

do $$
declare
  v_definition text;
begin
  select pg_get_functiondef(
    'public.save_product_with_inventory_v1(uuid,text,numeric,text,uuid,text,boolean,boolean,jsonb,text[],integer)'::regprocedure
  ) into v_definition;

  if position('cardinality(v_images) > 5' in v_definition) = 0 then
    raise exception 'Expected product photo limit was not found; refusing an unsafe migration';
  end if;

  v_definition := replace(v_definition, 'cardinality(v_images) > 5', 'cardinality(v_images) > 6');
  execute v_definition;
end
$$;

-- Use a single privileged, explicitly admin-checked database action for order
-- status changes. This avoids client-side table UPDATE grant/RLS inconsistencies.
create or replace function public.admin_update_order_status_v1(
  p_order_id uuid,
  p_status text
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_order public.orders%rowtype;
begin
  if auth.uid() is null or not public.is_store_admin() then
    raise exception 'Only an authorised store admin can update orders';
  end if;

  if p_status not in ('accepted','rejected','preparing','out_for_delivery','delivered') then
    raise exception 'Unsupported order status';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found';
  end if;

  if (p_status in ('accepted','rejected') and v_order.status <> 'pending')
     or (p_status = 'preparing' and v_order.status not in ('accepted','preparing'))
     or (p_status = 'out_for_delivery' and v_order.status not in ('accepted','preparing'))
     or (p_status = 'delivered' and v_order.status <> 'out_for_delivery') then
    raise exception 'This order has already moved to another status. Refresh the order list and retry.';
  end if;

  update public.orders
  set status = p_status
  where id = p_order_id;

  return jsonb_build_object('id', p_order_id, 'status', p_status);
end;
$$;

revoke all on function public.admin_update_order_status_v1(uuid,text) from public, anon;
grant execute on function public.admin_update_order_status_v1(uuid,text) to authenticated;

commit;
