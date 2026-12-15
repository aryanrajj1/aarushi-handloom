-- Allow signed-in admins to read and update customer order requests.
-- Row-level security remains the authorization boundary: the existing
-- "admin manage order requests" policy restricts access to store admins.
GRANT SELECT, UPDATE ON TABLE public.order_requests TO authenticated;
