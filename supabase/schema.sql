-- KIVO: first database setup (Business app).
-- Run once in Supabase: SQL Editor > New query > paste all > Run.

begin;

create table public.businesses (
  id                  uuid primary key references auth.users (id) on delete cascade,
  name                text not null,
  type                text,
  phone               text,
  address             text,
  cac_number          text,
  verification_status text not null default 'unverified'
                      check (verification_status in ('unverified', 'pending', 'verified', 'rejected')),
  trial_ends_at       timestamptz not null default now() + interval '30 days',
  created_at          timestamptz not null default now()
);

-- Riders that a business employs.
create table public.riders (
  id          uuid primary key default gen_random_uuid(),
  business_id uuid not null default auth.uid() references public.businesses (id) on delete cascade,
  name        text not null check (length(trim(name)) > 0),
  phone       text not null check (length(trim(phone)) > 0),
  created_at  timestamptz not null default now(),
  unique (id, business_id)
);

create sequence public.delivery_number start 1001;

create table public.deliveries (
  id              uuid primary key default gen_random_uuid(),
  code            text not null unique default 'KIV-' || nextval('public.delivery_number'),
  business_id     uuid not null default auth.uid() references public.businesses (id) on delete cascade,
  rider_id        uuid,
  recipient_name  text not null check (length(trim(recipient_name)) > 0),
  recipient_phone text not null check (length(trim(recipient_phone)) > 0),
  pickup_address  text not null,
  dropoff_address text not null,
  preference      text not null default 'Fastest Delivery',
  status          text not null default 'pending'
                  check (status in ('pending', 'in_transit', 'delayed', 'delivered', 'cancelled')),
  fee             integer not null default 0 check (fee >= 0),  -- naira
  paid            boolean not null default false,
  created_at      timestamptz not null default now(),
  unique (id, business_id),
  -- A business can only assign its own riders.
  foreign key (rider_id, business_id) references public.riders (id, business_id)
);

create table public.disputes (
  id          uuid primary key default gen_random_uuid(),
  business_id uuid not null default auth.uid() references public.businesses (id) on delete cascade,
  delivery_id uuid,
  description text not null check (length(trim(description)) > 0),
  created_at  timestamptz not null default now(),
  foreign key (delivery_id, business_id) references public.deliveries (id, business_id)
);

create index on public.riders (business_id);
create index on public.deliveries (business_id, created_at desc);
create index on public.disputes (business_id);

-- Create the business profile automatically when someone signs up.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.businesses (id, name, type, phone)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'business_name'), ''), 'My Business'),
    new.raw_user_meta_data ->> 'business_type',
    new.raw_user_meta_data ->> 'phone'
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Security: each business sees and changes only its own records.
alter table public.businesses enable row level security;
alter table public.riders     enable row level security;
alter table public.deliveries enable row level security;
alter table public.disputes   enable row level security;

create policy "own business" on public.businesses for all to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
create policy "own riders" on public.riders for all to authenticated
  using (business_id = auth.uid()) with check (business_id = auth.uid());
create policy "own deliveries" on public.deliveries for all to authenticated
  using (business_id = auth.uid()) with check (business_id = auth.uid());
create policy "own disputes" on public.disputes for all to authenticated
  using (business_id = auth.uid()) with check (business_id = auth.uid());

revoke all on public.businesses, public.riders, public.deliveries, public.disputes
  from anon, authenticated;

grant select on public.businesses to authenticated;
-- A business cannot mark itself verified or extend its free period.
grant update (name, type, phone, address, cac_number) on public.businesses to authenticated;
grant select, insert, update, delete on public.riders to authenticated;
grant select, insert, update on public.deliveries to authenticated;
grant select, insert on public.disputes to authenticated;
grant usage on sequence public.delivery_number to authenticated;

commit;
