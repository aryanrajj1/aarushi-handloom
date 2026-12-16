-- Customer account profile support: saved addresses and private profile-photo storage.
create table if not exists public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  label text not null default 'Home' check (label in ('Home','Work','Other')),
  recipient_name text not null,
  phone text not null check (phone ~ '^[0-9]{10}$'),
  address_line text not null,
  area text not null,
  city text not null,
  state text not null,
  pincode text not null check (pincode ~ '^[0-9]{6}$'),
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists customer_addresses_user_id_idx on public.customer_addresses(user_id);
create unique index if not exists customer_addresses_one_default_idx on public.customer_addresses(user_id) where is_default = true;
alter table public.customer_addresses enable row level security;
drop policy if exists "customers manage own addresses" on public.customer_addresses;
create policy "customers manage own addresses" on public.customer_addresses
 for all to authenticated using (user_id = (select auth.uid()))
 with check (user_id = (select auth.uid()));

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('customer-avatars','customer-avatars',true,3145728,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=3145728,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "customers upload own avatar" on storage.objects;
create policy "customers upload own avatar" on storage.objects for insert to authenticated
 with check (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "customers update own avatar" on storage.objects;
create policy "customers update own avatar" on storage.objects for update to authenticated
 using (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text)
 with check (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "customers delete own avatar" on storage.objects;
create policy "customers delete own avatar" on storage.objects for delete to authenticated
 using (bucket_id='customer-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
