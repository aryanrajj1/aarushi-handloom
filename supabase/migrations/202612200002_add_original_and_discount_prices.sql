alter table public.products add column if not exists original_price numeric(10,2);
update public.products set original_price=price where original_price is null;
alter table public.products alter column original_price set default 0;
alter table public.products alter column original_price set not null;

alter table public.product_colors add column if not exists original_price numeric(10,2);
update public.product_colors set original_price=price where original_price is null;
alter table public.product_colors alter column original_price set default 0;
alter table public.product_colors alter column original_price set not null;

do $$
declare d text;
begin
 select pg_get_functiondef('public.save_product_with_inventory_v1(uuid,text,numeric,text,uuid,text,boolean,boolean,jsonb,text[],integer)'::regprocedure) into d;
 d:=replace(d,
   'set color_name=v_name,price=coalesce((v_colour->>''price'')::numeric,p_price),is_active=true',
   'set color_name=v_name,original_price=coalesce((v_colour->>''original_price'')::numeric,coalesce((v_colour->>''price'')::numeric,p_price)),price=coalesce((v_colour->>''price'')::numeric,p_price),is_active=true');
 d:=replace(d,
   'insert into public.product_colors(product_id,color_name,price,is_active)',
   'insert into public.product_colors(product_id,color_name,original_price,price,is_active)');
 d:=replace(d,
   'values(v_product_id,v_name,coalesce((v_colour->>''price'')::numeric,p_price),true)',
   'values(v_product_id,v_name,coalesce((v_colour->>''original_price'')::numeric,coalesce((v_colour->>''price'')::numeric,p_price)),coalesce((v_colour->>''price'')::numeric,p_price),true)');
 d:=replace(d,
   'on conflict(product_id,color_name) do update set price=excluded.price,is_active=true',
   'on conflict(product_id,color_name) do update set original_price=excluded.original_price,price=excluded.price,is_active=true');
 if position('original_price=coalesce((v_colour->>''original_price'')::numeric' in d)=0
    or position('product_colors(product_id,color_name,original_price,price,is_active)' in d)=0 then
   raise exception 'Could not safely patch product save function for original prices';
 end if;
 execute d;
end $$;