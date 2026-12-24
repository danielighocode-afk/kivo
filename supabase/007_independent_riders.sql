-- KIVO update 7: choose an independent rider from the map.
-- Run ONCE in Supabase > SQL Editor, after 006_banner.sql. All-or-nothing.
begin;

-- Verified riders (and your own) who are online, free and within about 20 km.
-- No phone numbers. Other riders' positions are rounded to about 100 m.
create function public.independent_riders() returns table (
  user_id uuid, name text, avatar_path text, vehicle_type text, vehicle_plate text,
  verified boolean, own boolean, completed int,
  lat double precision, lng double precision)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name, p.avatar_path, p.vehicle_type, p.vehicle_plate,
    p.verification_status = 'verified',
    mine.id is not null,
    (select count(*)::int from public.deliveries d join public.riders r on r.id = d.rider_id
       where r.user_id = p.id and d.rider_stage = 'completed'),
    case when mine.id is null then round(l.lat::numeric, 3)::double precision else l.lat end,
    case when mine.id is null then round(l.lng::numeric, 3)::double precision else l.lng end
  from public.businesses b
  join public.rider_profiles p on p.online
  join public.rider_locations l on l.user_id = p.id
    and l.updated_at > now() - interval '5 minutes'
  left join public.riders mine
    on mine.business_id = b.id and mine.user_id = p.id and mine.employed
  where b.id = auth.uid()
    and (mine.id is not null or (p.verification_status = 'verified'
         and abs(l.lat - b.lat) < 0.18 and abs(l.lng - b.lng) < 0.18))
    and not exists (select 1 from public.deliveries d join public.riders r on r.id = d.rider_id
       where r.user_id = p.id and d.status in ('pending','in_transit','delayed')
         and d.rider_stage in ('accepted','at_pickup','picked_up','at_customer'));
$$;

-- Picture and vehicle of a rider on one of your deliveries.
create function public.rider_card(p_rider uuid) returns table (
  user_id uuid, name text, avatar_path text, vehicle_type text, vehicle_plate text,
  verified boolean, own boolean, completed int)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name, p.avatar_path, p.vehicle_type, p.vehicle_plate,
    p.verification_status = 'verified', x.employed,
    (select count(*)::int from public.deliveries d join public.riders r on r.id = d.rider_id
       where r.user_id = p.id and d.rider_stage = 'completed')
  from public.riders x join public.rider_profiles p on p.id = x.user_id
  where x.id = p_rider and x.business_id = auth.uid();
$$;

-- Send one delivery to one chosen rider. They accept or decline in KIVO Rider.
create function public.request_rider(p_delivery uuid, p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare d public.deliveries; p public.rider_profiles; rid uuid;
begin
  select * into d from public.deliveries
    where id = p_delivery and business_id = auth.uid() for update;
  if not found or d.status <> 'pending' or d.rider_stage is not null then
    raise exception 'This delivery already has a rider or is closed';
  end if;
  select * into p from public.rider_profiles where id = p_user and online;
  if not found or not (p.verification_status = 'verified' or exists (
      select 1 from public.riders x where x.business_id = auth.uid()
        and x.user_id = p_user and x.employed)) then
    raise exception 'That rider is no longer available';
  end if;
  insert into public.riders (business_id, user_id, name, phone, employed)
    values (auth.uid(), p.id, p.name, 'Shared after accepting', false)
    on conflict (business_id, user_id) do nothing;
  select id into rid from public.riders where business_id = auth.uid() and user_id = p_user;
  delete from public.delivery_declines where delivery_id = p_delivery and user_id = p_user;
  update public.deliveries set rider_id = rid, open_to_all = false where id = p_delivery;
end $$;

-- Withdraw a request. Does nothing if the rider has already accepted.
create function public.cancel_rider_request(p_delivery uuid) returns void
language sql security definer set search_path = '' as $$
  update public.deliveries set rider_id = null
  where id = p_delivery and business_id = auth.uid()
    and status = 'pending' and rider_stage is null;
$$;

-- The rider's phone number is shared only once they accept (or are hired).
create function public.share_rider_phone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.rider_stage = 'accepted' then
    update public.riders r set phone = p.phone from public.rider_profiles p
      where r.id = new.rider_id and p.id = r.user_id
        and r.phone = 'Shared after accepting';
  end if;
  return new;
end $$;
create trigger delivery_share_phone after update of rider_stage on public.deliveries
  for each row execute function public.share_rider_phone();

create function public.share_hired_phone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.employed and new.phone = 'Shared after accepting' then
    select phone into new.phone from public.rider_profiles where id = new.user_id;
  end if;
  return new;
end $$;
create trigger rider_share_phone before update on public.riders
  for each row execute function public.share_hired_phone();

-- A business may see the uploaded photo (never documents) of riders it can choose or has used.
create function public.can_see_rider_photo(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.businesses where id = auth.uid())
    and exists (select 1 from public.rider_profiles p
      where p_name = p.id::text || '/photo'
        and ((p.online and p.verification_status = 'verified')
          or exists (select 1 from public.riders r
                     where r.user_id = p.id and r.business_id = auth.uid())));
$$;
create policy "business sees rider photo" on storage.objects for select to authenticated
  using (bucket_id = 'rider-files' and public.can_see_rider_photo(name));

revoke execute on function public.independent_riders(), public.rider_card(uuid),
  public.request_rider(uuid, uuid), public.cancel_rider_request(uuid),
  public.share_rider_phone(), public.share_hired_phone(), public.can_see_rider_photo(text)
  from public, anon, authenticated;
grant execute on function public.independent_riders(), public.rider_card(uuid),
  public.request_rider(uuid, uuid), public.cancel_rider_request(uuid),
  public.can_see_rider_photo(text) to authenticated;

commit;
