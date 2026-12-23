-- KIVO update 2: save exact map points. Run once in the Supabase SQL Editor.

begin;

alter table public.businesses
  add column if not exists lat double precision,
  add column if not exists lng double precision;

alter table public.deliveries
  add column if not exists pickup_lat  double precision,
  add column if not exists pickup_lng  double precision,
  add column if not exists dropoff_lat double precision,
  add column if not exists dropoff_lng double precision;

grant update (lat, lng) on public.businesses to authenticated;

commit;
