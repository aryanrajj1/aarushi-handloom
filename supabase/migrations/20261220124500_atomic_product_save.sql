-- Make the complete product save a single database transaction. The previous
-- client workflow could create the product, then fail on a follow-up company or
-- variant-price update and report that saving had failed.
create or replace function public.save_product_with_inventory_v2(
  p_product_id uuid,
  p_name text,
  p_price numeric,
  p_description text,
  p_category_id uuid,
  p_image_url text,
  p_is_active boolean,
  p_is_featured boolean,
  p_colours jsonb,
  p_legacy_sizes text[],
  p_legacy_stock integer,
  p_company_name text,
  p_original_price numeric
) returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_product_id uuid;
  v_colour jsonb;
  v_variant jsonb;
  v_colour_id uuid;
  v_original numeric;
  v_price numeric;
begin
  if auth.uid() is null or not public.is_store_admin() then
    raise exception 'Only an authorised store admin can save products';
  end if;

  if p_original_price is null or p_original_price < 0 or p_price is null
     or p_price < 0 or p_price > p_original_price then
    raise exception 'Enter a valid original price and discount price';
  end if;

  if char_length(coalesce(p_company_name,'')) > 100 then
    raise exception 'Company name must be 100 characters or fewer';
  end if;

  v_product_id := public.save_product_with_inventory_v1(
    p_product_id, p_name, p_price, p_description, p_category_id,
    p_image_url, p_is_active, p_is_featured, p_colours,
    p_legacy_sizes, p_legacy_stock
  );

  update public.products
  set company_name = nullif(trim(coalesce(p_company_name,'')), ''),
      original_price = p_original_price,
      updated_at = now()
  where id = v_product_id;

  for v_colour in select value from jsonb_array_elements(coalesce(p_colours,'[]'::jsonb)) loop
    select id into v_colour_id
    from public.product_colors
    where product_id = v_product_id
      and lower(trim(color_name)) = lower(trim(v_colour->>'color_name'))
    limit 1;

    if v_colour_id is null then
      raise exception 'Could not verify saved colour: %', v_colour->>'color_name';
    end if;

    for v_variant in select value from jsonb_array_elements(coalesce(v_colour->'variants','[]'::jsonb)) loop
      v_original := coalesce(nullif(v_variant->>'original_price','')::numeric,
                             nullif(v_colour->>'original_price','')::numeric,
                             p_original_price);
      v_price := coalesce(nullif(v_variant->>'price','')::numeric,
                          nullif(v_colour->>'price','')::numeric,
                          p_price);

      if v_original < 0 or v_price < 0 or v_price > v_original then
        raise exception 'Invalid price for colour % and size %',
          v_colour->>'color_name', v_variant->>'size';
      end if;

      update public.product_variants
      set original_price = v_original,
          price = v_price,
          updated_at = now()
      where product_id = v_product_id
        and color_id = v_colour_id
        and size = trim(v_variant->>'size');

      if not found then
        raise exception 'Could not verify saved variant: % / %',
          v_colour->>'color_name', v_variant->>'size';
      end if;
    end loop;
    v_colour_id := null;
  end loop;

  return v_product_id;
end;
$$;

revoke all on function public.save_product_with_inventory_v2(uuid,text,numeric,text,uuid,text,boolean,boolean,jsonb,text[],integer,text,numeric) from public, anon;
grant execute on function public.save_product_with_inventory_v2(uuid,text,numeric,text,uuid,text,boolean,boolean,jsonb,text[],integer,text,numeric) to authenticated;
