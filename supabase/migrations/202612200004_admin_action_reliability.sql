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

-- The existing admin-only RLS policies remain the security boundary. Explicit
-- table privileges ensure the signed-in admin can perform the status update.
grant select, update on public.orders to authenticated;

commit;
