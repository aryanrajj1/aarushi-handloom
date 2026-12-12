-- Restore inventory exactly once when an unaccepted order is cancelled or rejected.
-- Handles both legacy product-level stock and new colour/size variant stock.
begin;

alter table public.orders
  add column if not exists inventory_restored_at timestamptz;

create or replace function public.restore_pending_order_inventory()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_item jsonb;
  v_variant_id uuid;
  v_product_id uuid;
  v_qty integer;
begin
  if old.status = 'pending'
     and new.status in ('cancelled','rejected')
     and new.inventory_restored_at is null then

    for v_item in
      select value from jsonb_array_elements(coalesce(new.items,'[]'::jsonb))
    loop
      v_variant_id := nullif(v_item->>'variant_id','')::uuid;
      v_product_id := nullif(v_item->>'product_id','')::uuid;
      v_qty := coalesce(nullif(v_item->>'quantity','')::integer,0);

      if v_qty > 0 then
        if v_variant_id is not null then
          update public.product_variants
             set stock = stock + v_qty,
                 updated_at = now()
           where id = v_variant_id
             and product_id = v_product_id;
        elsif v_product_id is not null then
          update public.products
             set stock = stock + v_qty,
                 updated_at = now()
           where id = v_product_id;
        end if;
      end if;
    end loop;

    new.inventory_restored_at := now();
  end if;

  return new;
end;
$$;

drop trigger if exists orders_restore_pending_inventory on public.orders;
create trigger orders_restore_pending_inventory
before update of status on public.orders
for each row
execute function public.restore_pending_order_inventory();

revoke all on function public.restore_pending_order_inventory() from public, anon, authenticated;

commit;
