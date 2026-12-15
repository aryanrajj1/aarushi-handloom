-- Free phone + password customer accounts; no SMS/OTP flow is used by the app.
begin;
alter table public.orders add column if not exists customer_user_id uuid references auth.users(id) on delete set null;
create index if not exists orders_customer_user_id_created_idx on public.orders(customer_user_id,created_at desc);
create or replace function public.place_customer_order_v4(p_customer_name text,p_phone text,p_address text,p_area text,p_notes text,p_items jsonb,p_reorder_of uuid default null)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_result jsonb; v_uid uuid;
begin
 v_uid:=auth.uid();
 if v_uid is null then raise exception 'Please sign in before placing an order'; end if;
 if not exists(select 1 from auth.users u where u.id=v_uid and u.phone='+91'||p_phone) then raise exception 'Use the mobile number linked to your signed-in account'; end if;
 v_result:=public.place_customer_order_v3(p_customer_name,p_phone,p_address,p_area,p_notes,p_items,p_reorder_of);
 update public.orders set customer_user_id=v_uid where id=(v_result->>'id')::uuid;
 return v_result;
end; $$;
revoke all on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid) from public,anon;
grant execute on function public.place_customer_order_v4(text,text,text,text,text,jsonb,uuid) to authenticated;
create or replace function public.get_my_customer_orders_v1()
returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_uid uuid;
begin
 v_uid:=auth.uid(); if v_uid is null then raise exception 'Sign in required'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',o.id,'token',o.customer_access_token,'ref',upper(left(o.id::text,8)),'phone',o.phone) order by o.created_at desc) from public.orders o where o.customer_user_id=v_uid),'[]'::jsonb);
end; $$;
revoke all on function public.get_my_customer_orders_v1() from public,anon;
grant execute on function public.get_my_customer_orders_v1() to authenticated;
commit;
