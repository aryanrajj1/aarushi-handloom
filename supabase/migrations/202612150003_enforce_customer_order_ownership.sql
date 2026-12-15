-- Enforce customer-account ownership for customer order detail and requests.
begin;
revoke all on function public.claim_legacy_order_access_v1(text,text) from public,anon,authenticated;
revoke all on function public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid) from public,anon,authenticated;

create or replace function public.get_customer_order_v2(p_order_id uuid,p_access_token text)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_order public.orders%rowtype; v_uid uuid;
begin
 v_uid:=auth.uid(); if v_uid is null then raise exception 'Sign in required'; end if;
 select * into v_order from public.orders where id=p_order_id and customer_access_token=p_access_token and customer_user_id=v_uid;
 if not found then return null; end if;
 return jsonb_build_object(
  'order',to_jsonb(v_order)-'customer_access_token',
  'status_history',coalesce((select jsonb_agg(jsonb_build_object('status',h.status,'changed_at',h.changed_at) order by h.changed_at,h.id) from public.order_status_history h where h.order_id=v_order.id),'[]'::jsonb),
  'requests',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'request_type',r.request_type,'status',r.status,'reason',r.reason,'admin_reason',r.admin_reason,'evidence_urls',r.evidence_urls,'created_at',r.created_at,'updated_at',r.updated_at) order by r.created_at desc) from public.order_requests r where r.order_id=v_order.id),'[]'::jsonb)
 );
end; $$;
revoke all on function public.get_customer_order_v2(uuid,text) from public,anon;
grant execute on function public.get_customer_order_v2(uuid,text) to authenticated;

create or replace function public.create_customer_order_request_v2(p_order_id uuid,p_access_token text,p_request_type text,p_reason text,p_evidence_urls text[] default '{}'::text[])
returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_order public.orders%rowtype; v_request_id uuid; v_initial_status text:='pending'; v_uid uuid;
begin
 v_uid:=auth.uid(); if v_uid is null then raise exception 'Sign in required'; end if;
 select * into v_order from public.orders where id=p_order_id and customer_access_token=p_access_token and customer_user_id=v_uid for update;
 if not found then raise exception 'Order could not be found in your account'; end if;
 if p_request_type not in ('cancellation','exchange','refund','damage_report') then raise exception 'Invalid request type'; end if;
 if char_length(trim(coalesce(p_reason,'')))<3 then raise exception 'Please provide a reason for your request'; end if;
 if p_request_type='cancellation' then
  if v_order.status<>'pending' then raise exception 'Orders can only be cancelled before the store accepts them'; end if;
  update public.orders set status='cancelled' where id=p_order_id; v_initial_status:='approved';
 else
  if coalesce(cardinality(p_evidence_urls),0)>5 then raise exception 'A maximum of 5 evidence photos is allowed'; end if;
  if exists(select 1 from unnest(coalesce(p_evidence_urls,'{}'::text[])) as evidence(path) where left(evidence.path,length(p_order_id::text||'/'||p_access_token||'/'))<>p_order_id::text||'/'||p_access_token||'/' or length(evidence.path)<=length(p_order_id::text||'/'||p_access_token||'/')) then raise exception 'Evidence must belong to this order access folder'; end if;
  if v_order.status<>'delivered' or v_order.delivered_at is null then raise exception 'This request is available only after delivery'; end if;
  if now()>v_order.delivered_at+interval '5 days' then raise exception 'The 5-day request period has ended'; end if;
  if coalesce(array_length(p_evidence_urls,1),0)=0 then raise exception 'Please attach product photo/video proof'; end if;
  if p_request_type='exchange' and exists(select 1 from public.order_requests r where r.order_id=p_order_id and r.request_type='exchange' and r.status in ('approved','old_product_received','old_product_accepted','replacement_shipped','exchange_received')) then raise exception 'A second exchange is not available. Please contact the store for manual assistance.'; end if;
  if exists(select 1 from public.order_requests r where r.order_id=p_order_id and r.request_type=p_request_type and r.status='pending') then raise exception 'A request of this type is already pending'; end if;
 end if;
 insert into public.order_requests(order_id,request_type,status,reason,evidence_urls) values(p_order_id,p_request_type,v_initial_status,trim(p_reason),coalesce(p_evidence_urls,'{}'::text[])) returning id into v_request_id;
 return v_request_id;
end; $$;
revoke all on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) from public,anon;
grant execute on function public.create_customer_order_request_v2(uuid,text,text,text,text[]) to authenticated;
commit;
