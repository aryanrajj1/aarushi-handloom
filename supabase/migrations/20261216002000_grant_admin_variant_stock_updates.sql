-- Allow authenticated store admins to update size-wise inventory.
-- Existing RLS policies restrict UPDATE rows to is_store_admin().
GRANT UPDATE ON TABLE public.product_variants TO authenticated;
