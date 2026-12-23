-- KIVO update 3: connect the Business and Rider apps.
-- Run ONCE in Supabase > SQL Editor, after stage1_rider.sql. All-or-nothing.
begin;

-- Saving map pins on an existing delivery.
grant update (pickup_lat, pickup_lng, dropoff_lat, dropoff_lng)
  on public.deliveries to authenticated;

-- Latest position of each rider. Apps reach it only through the functions below.
create table public.rider_locations (
  user_id    uuid primary key references public.rider_profiles (id) on delete cascade,
  lat        double precision not null check (lat between -90 and 90),
  lng        double precision not null check (lng between -180 and 180),
  updated_at timestamptz not null default now()
);
alter table public.rider_locations enable row level security;
revoke all on public.rider_locations from anon, authenticated;

create function public.update_my_location(p_lat double precision, p_lng double precision)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.rider_profiles where id = auth.uid()) then
    raise exception 'Not a rider';
  end if;
  insert into public.rider_locations (user_id, lat, lng) values (auth.uid(), p_lat, p_lng)
  on conflict (user_id) do update set lat = excluded.lat, lng = excluded.lng, updated_at = now();
end $$;

-- The assigned rider's position, only for the business that owns an unfinished delivery
-- the rider has accepted.
create function public.delivery_rider_location(p_id uuid)
returns table (lat double precision, lng double precision, updated_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select l.lat, l.lng, l.updated_at
  from public.deliveries d
  join public.riders r on r.id = d.rider_id
  join public.rider_locations l on l.user_id = r.user_id
  where d.id = p_id and d.business_id = auth.uid()
    and d.status in ('pending','in_transit','delayed')
    and d.rider_stage in ('accepted','at_pickup','picked_up','at_customer');
$$;

-- Online riders for the "Find a Rider" map: your own riders, plus verified independent
-- riders within about 20 km (no names, position rounded to about 100 m).
create function public.nearby_riders()
returns table (lat double precision, lng double precision, name text)
language sql stable security definer set search_path = '' as $$
  select case when own.name is null then round(l.lat::numeric, 3)::double precision else l.lat end,
         case when own.name is null then round(l.lng::numeric, 3)::double precision else l.lng end,
         own.name
  from public.businesses b
  join public.rider_profiles p on p.online
  join public.rider_locations l on l.user_id = p.id
    and l.updated_at > now() - interval '5 minutes'
  left join public.riders own
    on own.business_id = b.id and own.user_id = p.id and own.employed
  where b.id = auth.uid()
    and (own.id is not null or (p.verification_status = 'verified'
         and abs(l.lat - b.lat) < 0.18 and abs(l.lng - b.lng) < 0.18));
$$;

-- When the rider uses KIVO Rider, only the customer's code can finish the delivery.
-- The business can still finish it if the rider reported a failure or the code is locked.
create function public.require_code() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'delivered' and old.status <> 'delivered'
     and new.rider_stage is distinct from 'completed'
     and old.rider_stage is distinct from 'failed'
     and exists (select 1 from public.riders r where r.id = old.rider_id and r.user_id is not null)
     and not exists (select 1 from public.delivery_otps o
                     where o.delivery_id = old.id and o.attempts >= 5) then
    raise exception 'Only the rider can mark this delivered, using the customer''s code';
  end if;
  return new;
end $$;
create trigger delivery_require_code before update on public.deliveries
  for each row execute function public.require_code();

-- The Rider app now receives the saved map pins.
drop function public.rider_deliveries();
create function public.rider_deliveries() returns table (
  id uuid, code text, business_name text, business_phone text,
  pickup_address text, dropoff_address text, fee int, status text,
  rider_stage text, recipient_name text, recipient_phone text,
  created_at timestamptz, delivered_at timestamptz,
  pickup_lat double precision, pickup_lng double precision,
  dropoff_lat double precision, dropoff_lng double precision)
language sql stable security definer set search_path = '' as $$
  select d.id, d.code, b.name, b.phone, d.pickup_address, d.dropoff_address,
    d.fee, d.status, d.rider_stage,
    case when r.user_id = auth.uid() and d.rider_stage is not null then d.recipient_name end,
    case when r.user_id = auth.uid() and d.rider_stage is not null
              and d.status <> 'delivered' then d.recipient_phone end,
    d.created_at, d.delivered_at,
    d.pickup_lat, d.pickup_lng, d.dropoff_lat, d.dropoff_lng
  from public.deliveries d
  join public.businesses b on b.id = d.business_id
  join public.rider_profiles me on me.id = auth.uid()
  left join public.riders r on r.id = d.rider_id
  where r.user_id = auth.uid()
     or (me.online and d.rider_id is null and d.status = 'pending' and d.open_to_all
         and (me.verification_status = 'verified' or exists (
              select 1 from public.riders x where x.business_id = d.business_id
                and x.user_id = auth.uid() and x.employed))
         and not exists (select 1 from public.delivery_declines n
                         where n.delivery_id = d.id and n.user_id = auth.uid()))
  order by d.created_at desc;
$$;

revoke execute on function public.update_my_location(double precision, double precision),
  public.delivery_rider_location(uuid), public.nearby_riders(), public.require_code(),
  public.rider_deliveries() from public, anon, authenticated;
grant execute on function public.update_my_location(double precision, double precision),
  public.delivery_rider_location(uuid), public.nearby_riders(), public.rider_deliveries()
  to authenticated;

commit;
