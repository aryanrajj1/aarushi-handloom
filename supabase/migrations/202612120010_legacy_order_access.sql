-- Preserve access to orders placed before token-based My Orders was introduced.
-- Only rows that existed at migration time receive legacy access; all new orders default to false.
begin;
alter table public.orders
  add column if not exists legacy_access_allowed boolean not null default false;

update public.orders set legacy_access_allowed=true;

create or replace function public.claim_legacy_order_access_v1(
  p_ref text,
  p_phone text
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_order public.orders%rowtype;
begin
  if coalesce(p_ref,'') !~* '^[0-9a-f]{8}$' or coalesce(p_phone,'') !~ '^[0-9]{10}$' then
    raise exception 'Enter a valid order reference and 10-digit mobile number';
  end if;

  select * into v_order
  from public.orders
  where left(id::text,8)=lower(trim(p_ref))
    and phone=trim(p_phone)
    and legacy_access_allowed=true
  order by created_at desc
  limit 1
  for update;

  if not found then
    return null;
  end if;

  return jsonb_build_object('id',v_order.id,'access_token',v_order.customer_access_token);
end;
$$;

revoke all on function public.claim_legacy_order_access_v1(text,text) from public;
grant execute on function public.claim_legacy_order_access_v1(text,text) to anon,authenticated;
commit;
