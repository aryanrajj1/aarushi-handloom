alter table public.products
  add column if not exists company_name text;

comment on column public.products.company_name is
  'Optional company or brand name displayed with the product in the customer catalogue.';
