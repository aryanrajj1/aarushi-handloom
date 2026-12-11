# AARUSHI HANDLOOM — Men's Wear Store

A simple Next.js storefront and admin dashboard prepared for Netlify + Supabase deployment.

## Included
- Responsive men's clothing storefront with editable categories/products
- Product-wise sizes, price, photo and stock fields
- Cart and checkout with mandatory 10-digit mobile number
- Munger-only delivery validation
- Cash on Delivery only (no OTP or payment gateway)
- Delivery fee slabs configurable from admin
- Admin login, order accept/reject/status controls and manual delivery-time setting
- Shop contact/address displayed on the site

## Stack
Next.js 15, React, Supabase (database, auth, product image storage), Netlify (Next.js Runtime) and Supabase.

## Setup
1. Create a Supabase project.
2. Open Supabase SQL Editor and run `supabase/schema.sql`.
3. In Supabase Authentication, create your admin user with email and a strong password.
4. In SQL Editor, add that user's UUID to the admin allow-list:

   ```sql
   insert into public.admin_users (user_id)
   values ('PASTE_AUTH_USER_UUID_HERE');
   ```

   Find the UUID in Supabase Authentication > Users. Do not share your password or service-role key.
5. Copy `.env.example` to `.env.local` and set the Supabase Project URL and anon/public key.
6. Install and run locally:

   ```bash
   npm install
   npm run dev
   ```
7. Push the project to a GitHub repository, import that repository in Netlify, and add the same two environment variables in Site configuration > Environment variables. The included `netlify.toml` configures the Next.js Runtime. Trigger a deploy after saving the variables.

## Important launch checks
- Add real product photos, prices, sizes and stock before announcing the store.
- Edit delivery slabs in Admin > Delivery slabs. Ensure there are no overlapping or missing amount ranges.
- Admin dashboard: `/admin`; storefront: `/`.
- Checkout requires the area field to include the word `Munger` as a basic location check. Verify delivery address manually before accepting an order.
- This starter uses public product catalogue data and public customer order submission. Admin order reads/updates are protected by Supabase RLS and the `admin_users` allow-list.
- Before launch, test an order from a second browser/device and verify it appears only in the admin dashboard.

## Free-tier notes
Netlify Free can host this Next.js project subject to its current usage limits and terms. Supabase also has free-tier limits and may pause inactive projects. OTP and payment gateway are intentionally not included. COD is the only payment method in this version. External service pricing and platform terms can change. This project is prepared for Netlify; it has not been deployed to your Netlify account yet.
