-- Individual product-level refund and exchange requests.
-- One order may contain any number of products; each selected line becomes
-- an independent order_requests row so admins can approve or decline separately.

begin;

alter table public.order_requests
  add column if not exists item_index integer,
  add column if not exists item_snapshot jsonb;

alter table public.order_requests
  add constraint order_requests_item_index_nonnegative
  check (item_index is null or item_index >= 0);

create index if not exists order_requests_order_item_idx
  on public.order_requests(order_id, request_type, item_index, created_at desc);

create or replace function public.get_customer_order_v2(
  p_order_id uuid,
  p_access_token text
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_order public.orders%rowtype;
begin
  select * into v_order
  from public.orders
  where id = p_order_id
    and customer_access_token = p_access_token;

  if not found then return null; end if;

  return jsonb_build_object(
    'order', to_jsonb(v_order) - 'customer_access_token',
    'status_history', coalesce((
      select jsonb_agg(jsonb_build_object('status',h.status,'changed_at',h.changed_at) order by h.changed_at,h.id)
      from public.order_status_history h where h.order_id = v_order.id
    ),'[]'::jsonb),
    'requests', coalesce((
      select jsonb_agg(to_jsonb(r) - 'decided_by' order by r.created_at desc)
      from public.order_requests r where r.order_id = v_order.id
    ),'[]'::jsonb)
  );
end;
$$;

create or replace function public.create_customer_order_request_items_v1(
  p_order_id uuid,
  p_access_token text,
  p_request_type text,
  p_reason text,
  p_items jsonb
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_order public.orders%rowtype;
  v_entry jsonb;
  v_snapshot jsonb;
  v_index integer;
  v_evidence text[];
  v_request_ids jsonb := '[]'::jsonb;
  v_request_id uuid;
  v_prefix text;
begin
  select * into v_order
  from public.orders
  where id = p_order_id and customer_access_token = p_access_token
  for update;

  if not found then raise exception 'Order could not be found. Check your order access details.'; end if;
  if p_request_type not in ('exchange','refund','damage_report') then raise exception 'Invalid request type'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'Please provide a reason for your request'; end if;
  if v_order.status <> 'delivered' or v_order.delivered_at is null then raise exception 'This request is available only after delivery'; end if;
  if now() > v_order.delivered_at + interval '5 days' then raise exception 'The 5-day request period has ended'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 then raise exception 'Select at least one product'; end if;
  if jsonb_array_length(p_items) > jsonb_array_length(v_order.items) then raise exception 'Invalid product selection'; end if;

  v_prefix := p_order_id::text || '/' || p_access_token || '/';

  for v_entry in select value from jsonb_array_elements(p_items) loop
    v_index := (v_entry->>'item_index')::integer;
    if v_index < 0 or v_index >= jsonb_array_length(v_order.items) then raise exception 'Selected product was not found in this order'; end if;
    if exists (select 1 from jsonb_array_elements(p_items) x where (x->>'item_index')::integer = v_index group by x->>'item_index' having count(*) > 1) then
      raise exception 'A product can only be selected once per request';
    end if;

    v_snapshot := v_order.items->v_index;
    v_evidence := array(select jsonb_array_elements_text(coalesce(v_entry->'evidence_urls','[]'::jsonb)));
    if cardinality(v_evidence) < 1 then raise exception 'Attach at least one photo for every selected product'; end if;
    if cardinality(v_evidence) > 5 then raise exception 'A maximum of 5 photos is allowed per product'; end if;
    if exists(select 1 from unnest(v_evidence) p where left(p,length(v_prefix)) <> v_prefix or length(p) <= length(v_prefix)) then
      raise exception 'Evidence must belong to this order access folder';
    end if;
    if exists(select 1 from public.order_requests r where r.order_id=p_order_id and r.request_type=p_request_type and r.item_index=v_index and r.status='pending') then
      raise exception 'A request for one of the selected products is already pending';
    end if;

    insert into public.order_requests(order_id,request_type,status,reason,evidence_urls,item_index,item_snapshot)
    values(p_order_id,p_request_type,'pending',trim(p_reason),v_evidence,v_index,v_snapshot)
    returning id into v_request_id;
    v_request_ids := v_request_ids || jsonb_build_array(v_request_id);
  end loop;

  return v_request_ids;
end;
$$;

revoke all on function public.create_customer_order_request_items_v1(uuid,text,text,text,jsonb) from public;
grant execute on function public.create_customer_order_request_items_v1(uuid,text,text,text,jsonb) to anon, authenticated;

commit;
