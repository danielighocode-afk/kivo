-- KIVO update 16: riders can view a request before accepting, and businesses see
-- who is offering. Run ONCE in Supabase > SQL Editor, after 015. All-or-nothing.
begin;

-- Map points and the business picture. Still no customer name or phone.
drop function public.price_jobs();
create function public.price_jobs()
returns table (delivery_id uuid, business text, pickup text, dropoff text, price int, mine int,
  pickup_lat double precision, pickup_lng double precision,
  dropoff_lat double precision, dropoff_lng double precision, business_photo text)
language sql stable security definer set search_path = '' as $$
  select d.id, b.name, d.pickup_address, d.dropoff_address, d.fee, o.price,
    d.pickup_lat::double precision, d.pickup_lng::double precision,
    d.dropoff_lat::double precision, d.dropoff_lng::double precision, b.avatar_path
  from public.price_requests q join public.deliveries d on d.id = q.delivery_id
  join public.businesses b on b.id = d.business_id
  left join public.price_offers o on o.delivery_id = d.id and o.user_id = auth.uid()
  where q.open and d.status = 'pending' and d.rider_stage is null and d.rider_id is null
    and q.created_at > now() - interval '30 minutes'
    and not (o.user_id is not null and o.price is null)
    and exists (select 1 from public.rider_profiles where id = auth.uid()
      and online and verification_status = 'verified');
$$;

-- A rider may see the profile photo of a business whose request they can see.
create or replace function public.can_see_business_photo(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_name like '%/photo' and (
    exists (select 1 from public.delivery_business_photos() x where x.avatar_path = p_name)
    or exists (select 1 from public.price_jobs() j where j.business_photo = p_name));
$$;

drop function public.offers_for(uuid);
create function public.offers_for(p_delivery uuid)
returns table (user_id uuid, price int, name text, vehicle text, average double precision,
  total int, avatar_path text, completed int)
language sql stable security definer set search_path = '' as $$
  select p.id, o.price, p.name, p.vehicle_type,
    (select avg(stars)::double precision from public.ratings r where r.user_id = p.id),
    (select count(*)::int from public.ratings r where r.user_id = p.id), p.avatar_path,
    (select count(*)::int from public.deliveries x join public.riders r on r.id = x.rider_id
       where r.user_id = p.id and x.rider_stage = 'completed')
  from public.price_offers o join public.rider_profiles p on p.id = o.user_id
  join public.deliveries d on d.id = o.delivery_id
  where o.delivery_id = p_delivery and d.business_id = auth.uid() and o.price is not null
  order by o.price;
$$;

revoke execute on function public.price_jobs(), public.offers_for(uuid) from public, anon;
grant execute on function public.price_jobs(), public.offers_for(uuid) to authenticated;
commit;
