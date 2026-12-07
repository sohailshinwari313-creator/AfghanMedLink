-- Afghan Pharma Market: Supabase starter schema
-- Run in Supabase Dashboard > SQL Editor.
-- IMPORTANT: review Afghan regulatory requirements before enabling live medicine sales.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  pharmacy_name text not null default '',
  phone text not null default '',
  province text not null default '',
  address text not null default '',
  role text not null default 'buyer' check (role in ('buyer','admin')),
  approved boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  strength text not null default '',
  generic_name text not null default '',
  company text not null default '',
  category text not null default 'نور',
  pack_size text not null default '',
  wholesale_price numeric(12,2) not null check (wholesale_price >= 0),
  stock integer not null default 0 check (stock >= 0),
  expiry_date date,
  image_url text,
  active boolean not null default true,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null references auth.users(id),
  pharmacy_name text not null,
  phone text not null,
  province text not null,
  address text not null default '',
  note text not null default '',
  status text not null default 'pending' check (status in ('pending','confirmed','rejected','dispatched','delivered','cancelled')),
  total numeric(12,2) not null default 0 check (total >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.products(id),
  product_name text not null,
  quantity integer not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  line_total numeric(12,2) generated always as (quantity * unit_price) stored
);

create or replace function public.is_admin()
returns boolean language sql stable security definer
set search_path = public
as $$
  select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

create policy "profiles read own or admin" on public.profiles
for select to authenticated using (id = auth.uid() or public.is_admin());
create policy "profiles insert own" on public.profiles
for insert to authenticated with check (id = auth.uid() and role = 'buyer' and approved = false);
create policy "profiles update own basic fields" on public.profiles
for update to authenticated using (id = auth.uid()) with check (id = auth.uid() and role = 'buyer' and approved = false);

create policy "active products public read" on public.products
for select to anon, authenticated using (active = true or public.is_admin());
create policy "admin manages products" on public.products
for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy "buyer reads own orders admin reads all" on public.orders
for select to authenticated using (buyer_id = auth.uid() or public.is_admin());
create policy "approved buyer creates order" on public.orders
for insert to authenticated with check (
  buyer_id = auth.uid()
  and exists(select 1 from public.profiles p where p.id = auth.uid() and p.approved = true and p.role = 'buyer')
);
create policy "admin updates orders" on public.orders
for update to authenticated using (public.is_admin()) with check (public.is_admin());

create policy "buyer reads own order items admin reads all" on public.order_items
for select to authenticated using (
  exists(select 1 from public.orders o where o.id = order_id and (o.buyer_id = auth.uid() or public.is_admin()))
);
create policy "approved buyer adds own order items" on public.order_items
for insert to authenticated with check (
  exists(select 1 from public.orders o where o.id = order_id and o.buyer_id = auth.uid())
  and exists(select 1 from public.profiles p where p.id = auth.uid() and p.approved = true)
);

-- Create the first admin account only AFTER signing up that account.
-- Replace EMAIL with the exact account email, then run this separately:
-- update public.profiles p set role='admin', approved=true
-- from auth.users u where p.id=u.id and u.email='EMAIL';
