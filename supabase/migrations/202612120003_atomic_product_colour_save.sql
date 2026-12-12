-- Save a product's complete colour, gallery and size inventory in one transaction.
-- Called only by an authenticated store admin after image uploads have completed.
begin;

create or replace function public.save_product_colour_inventory_v1(
  p_product_id uuid,
  p_colours jsonb
) returns void
language plpgsql
security invoker
set search_path = pg_catalog, public
as $$
declare
  v_colour jsonb;
  v_variant jsonb;
  v_colour_id uuid;
  v_active_colour_ids uuid[] := '{}';
  v_sizes text[] := '{}';
  v_stock integer := 0;
  v_name text;
  v_images text[];
begin
  if not public.is_store_admin() then
    raise exception 'Only an authorised store admin can save product inventory';
  end if;

  if p_colours is null or jsonb_typeof(p_colours) <> 'array' then
    raise exception 'Invalid colour data';
  end if;

  perform 1 from public.products where id = p_product_id for update;
  if not found then
    raise exception 'Product not found';
  end if;

  for v_colour in select value from jsonb_array_elements(p_colours) loop
    v_name := trim(coalesce(v_colour->>'color_name',''));
    if char_length(v_name) < 1 or char_length(v_name) > 40 then
      raise exception 'Colour name must contain 1 to 40 characters';
    end if;

    select coalesce(array_agg(value), '{}') into v_images
    from jsonb_array_elements_text(coalesce(v_colour->'images','[]'::jsonb));
    if coalesce(cardinality(v_images),0) < 1 or cardinality(v_images) > 5 then
      raise exception 'Each colour must have between 1 and 5 photos';
    end if;
    if jsonb_typeof(coalesce(v_colour->'variants','null'::jsonb)) <> 'array'
       or jsonb_array_length(v_colour->'variants') = 0 then
      raise exception 'Each colour must have at least one size';
    end if;

    if nullif(v_colour->>'id','') is not null then
      v_colour_id := (v_colour->>'id')::uuid;
      update public.product_colors
      set color_name = v_name, is_active = true
      where id = v_colour_id and product_id = p_product_id;
      if not found then
        raise exception 'Colour does not belong to this product';
      end if;
    else
      insert into public.product_colors(product_id,color_name,is_active)
      values(p_product_id,v_name,true)
      on conflict(product_id,color_name) do update set is_active = true
      returning id into v_colour_id;
    end if;

    v_active_colour_ids := array_append(v_active_colour_ids,v_colour_id);

    delete from public.product_color_images where color_id = v_colour_id;
    insert into public.product_color_images(color_id,image_url,sort_order)
    select v_colour_id, image_url, ordinality::integer - 1
    from unnest(v_images) with ordinality as image_rows(image_url,ordinality);

    for v_variant in select value from jsonb_array_elements(v_colour->'variants') loop
      if char_length(trim(coalesce(v_variant->>'size',''))) < 1
         or char_length(trim(v_variant->>'size')) > 20
         or coalesce(v_variant->>'stock','') !~ '^[0-9]+$' then
        raise exception 'Invalid size or stock quantity';
      end if;

      insert into public.product_variants(product_id,color_id,size,stock,is_active,updated_at)
      values(p_product_id,v_colour_id,trim(v_variant->>'size'),(v_variant->>'stock')::integer,true,now())
      on conflict(color_id,size) do update
        set stock = excluded.stock, is_active = true, updated_at = now();
      v_sizes := array_append(v_sizes,trim(v_variant->>'size'));
      v_stock := v_stock + (v_variant->>'stock')::integer;
    end loop;

    update public.product_variants
    set is_active = false, stock = 0, updated_at = now()
    where color_id = v_colour_id
      and not (size = any(array(
        select value->>'size' from jsonb_array_elements(v_colour->'variants')
      )));
  end loop;

  update public.product_variants
  set is_active = false, stock = 0, updated_at = now()
  where product_id = p_product_id
    and not (color_id = any(v_active_colour_ids));

  update public.product_colors
  set is_active = false
  where product_id = p_product_id
    and not (id = any(v_active_colour_ids));

  if cardinality(v_active_colour_ids) > 0 then
    update public.products
    set sizes = (select coalesce(array_agg(distinct s order by s),'{}')
                 from unnest(v_sizes) as s),
        stock = v_stock,
        updated_at = now()
    where id = p_product_id;
  end if;
end;
$$;

revoke all on function public.save_product_colour_inventory_v1(uuid,jsonb) from public, anon;
grant execute on function public.save_product_colour_inventory_v1(uuid,jsonb) to authenticated;

commit;
