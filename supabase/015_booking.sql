-- KIVO update 15: base price and rider photos on offers. Run ONCE after 014.
begin;
create table public.app_settings (id boolean primary key default true check (id),
  base_price int not null default 2000 check (base_price > 0));
insert into public.app_settings default values;
alter table public.app_settings enable row level security;
revoke all on public.app_settings from anon, authenticated;
create function public.base_price() returns int language sql stable security definer
  set search_path = '' as $$ select base_price from public.app_settings $$;

drop function public.offers_for(uuid);
create function public.offers_for(p_delivery uuid)
returns table (user_id uuid, price int, name text, vehicle text, average double precision,
  total int, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select p.id, o.price, p.name, p.vehicle_type,
    (select avg(stars)::double precision from public.ratings r where r.user_id = p.id),
    (select count(*)::int from public.ratings r where r.user_id = p.id), p.avatar_path
  from public.price_offers o join public.rider_profiles p on p.id = o.user_id
  join public.deliveries d on d.id = o.delivery_id
  where o.delivery_id = p_delivery and d.business_id = auth.uid() and o.price is not null
  order by o.price;
$$;
revoke execute on function public.base_price(), public.offers_for(uuid) from public, anon;
grant execute on function public.base_price(), public.offers_for(uuid) to authenticated;
commit;
