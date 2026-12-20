alter table public.product_colors add column if not exists price numeric(10,2);
update public.product_colors c set price=p.price from public.products p where p.id=c.product_id and c.price is null;
alter table public.product_colors alter column price set default 0;
alter table public.product_colors alter column price set not null;

do $$
declare d text;
begin
 select pg_get_functiondef('public.save_product_with_inventory_v1(uuid,text,numeric,text,uuid,text,boolean,boolean,jsonb,text[],integer)'::regprocedure) into d;
 d:=replace(d,'set color_name=v_name,is_active=true','set color_name=v_name,price=coalesce((v_colour->>''price'')::numeric,p_price),is_active=true');
 d:=replace(d,'insert into public.product_colors(product_id,color_name,is_active)','insert into public.product_colors(product_id,color_name,price,is_active)');
 d:=replace(d,'values(v_product_id,v_name,true)','values(v_product_id,v_name,coalesce((v_colour->>''price'')::numeric,p_price),true)');
 d:=replace(d,'on conflict(product_id,color_name) do update set is_active=true','on conflict(product_id,color_name) do update set price=excluded.price,is_active=true');
 execute d;
end $$;

do $$
declare d text;
begin
 select pg_get_functiondef('public.place_customer_order_v3(text,text,text,text,text,jsonb,uuid)'::regprocedure) into d;
 d:=replace(d,'  v_variant_id uuid;','  v_variant_id uuid;'||chr(10)||'  v_color_price numeric(10,2);');
 d:=replace(d,'select c.color_name into v_color from public.product_colors c where c.id=v_variant.color_id and c.is_active=true;','select c.color_name,c.price into v_color,v_color_price from public.product_colors c where c.id=v_variant.color_id and c.is_active=true;');
 d:=replace(d,'      v_size := nullif(trim(v_item->>''size''),'''');','      v_color_price := v_product.price;'||chr(10)||'      v_size := nullif(trim(v_item->>''size''),'''');');
 d:=replace(d,'v_subtotal := v_subtotal + v_product.price*v_qty;','v_subtotal := v_subtotal + coalesce(v_color_price,v_product.price)*v_qty;');
 d:=replace(d,'''price'',v_product.price,','''price'',coalesce(v_color_price,v_product.price),');
 execute d;
end $$;