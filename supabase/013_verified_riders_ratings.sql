-- KIVO update 13: add verified riders (they accept first), remove riders, and ratings.
-- Run ONCE in Supabase > SQL Editor, after 012_rider_documents.sql. All-or-nothing.
begin;

alter table public.rider_profiles add column kivo_id text not null unique
  default 'KVR-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,6));

create table public.rider_invites (
  business_id uuid not null references public.businesses (id) on delete cascade,
  user_id uuid not null references public.rider_profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (business_id, user_id)
);
create table public.ratings (
  delivery_id uuid primary key references public.deliveries (id) on delete cascade,
  business_id uuid not null references public.businesses (id) on delete cascade,
  user_id uuid not null references public.rider_profiles (id) on delete cascade,
  stars int not null check (stars between 1 and 5),
  comment text check (char_length(comment) <= 300),
  created_at timestamptz not null default now()
);
create index on public.ratings (user_id);
-- No direct access: everything goes through the functions below.
alter table public.rider_invites enable row level security;
alter table public.ratings enable row level security;
revoke all on public.rider_invites, public.ratings from anon, authenticated;

-- A verified rider, in the same shape as the map's rider cards. Never a phone number.
create function public.rider_summary(p_user uuid) returns table (
  user_id uuid, name text, avatar_path text, vehicle_type text, vehicle_plate text,
  verified boolean, own boolean, completed int, lat double precision, lng double precision)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name, p.avatar_path, p.vehicle_type, p.vehicle_plate, true,
    exists (select 1 from public.riders r where r.business_id = auth.uid()
      and r.user_id = p.id and r.employed),
    (select count(*)::int from public.deliveries d join public.riders r on r.id = d.rider_id
       where r.user_id = p.id and d.rider_stage = 'completed'),
    null::double precision, null::double precision
  from public.rider_profiles p
  where p.id = p_user and p.verification_status = 'verified'
    and exists (select 1 from public.businesses where id = auth.uid());
$$;

create function public.find_rider(p_kivo_id text) returns table (
  user_id uuid, name text, avatar_path text, vehicle_type text, vehicle_plate text,
  verified boolean, own boolean, completed int, lat double precision, lng double precision)
language sql stable security definer set search_path = '' as $$
  select s.* from public.rider_profiles p, public.rider_summary(p.id) s
  where p.kivo_id = 'KVR-' || regexp_replace(upper(trim(p_kivo_id)), '^KVR-?', '');
$$;

-- Verified riders who have completed a delivery for you but are not on your list.
create function public.booked_riders() returns table (
  user_id uuid, name text, avatar_path text, vehicle_type text, vehicle_plate text,
  verified boolean, own boolean, completed int, lat double precision, lng double precision)
language sql stable security definer set search_path = '' as $$
  select s.* from public.riders x, public.rider_summary(x.user_id) s
  where x.business_id = auth.uid() and not x.employed
    and exists (select 1 from public.deliveries d
      where d.rider_id = x.id and d.rider_stage = 'completed');
$$;

create function public.invite_rider(p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.rider_summary(p_user) where not own) then
    raise exception 'You can only add verified riders who are not already on your list';
  end if;
  insert into public.rider_invites (business_id, user_id) values (auth.uid(), p_user)
    on conflict do nothing;
end $$;

create function public.sent_invites() returns table (user_id uuid, name text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name from public.rider_invites i join public.rider_profiles p on p.id = i.user_id
  where i.business_id = auth.uid();
$$;

create function public.cancel_invite(p_user uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.rider_invites where business_id = auth.uid() and user_id = p_user;
$$;

create function public.my_invites() returns table (business_id uuid, name text)
language sql stable security definer set search_path = '' as $$
  select b.id, b.name from public.rider_invites i join public.businesses b on b.id = i.business_id
  where i.user_id = auth.uid();
$$;

create function public.answer_invite(p_business uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.rider_profiles;
begin
  delete from public.rider_invites where business_id = p_business and user_id = auth.uid();
  if not found then raise exception 'That request is no longer open'; end if;
  if not p_accept then return; end if;
  select * into p from public.rider_profiles where id = auth.uid();
  if p.verification_status <> 'verified' then raise exception 'Get verified first'; end if;
  insert into public.riders (business_id, user_id, name, phone, employed)
    values (p_business, p.id, p.name, p.phone, true)
    on conflict (business_id, user_id) do update set employed = true, phone = excluded.phone;
end $$;

-- Which riders on your list are verified.
create function public.verified_riders() returns table (rider_id uuid, user_id uuid)
language sql stable security definer set search_path = '' as $$
  select r.id, r.user_id from public.riders r join public.rider_profiles p on p.id = r.user_id
  where r.business_id = auth.uid() and p.verification_status = 'verified';
$$;

create function public.remove_rider(p_rider uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.riders where id = p_rider and business_id = auth.uid();
  if not found then raise exception 'Rider not found'; end if;
  -- Take back requests the rider has not accepted yet.
  update public.deliveries set rider_id = null
    where rider_id = p_rider and status = 'pending' and rider_stage is null;
  if exists (select 1 from public.deliveries where rider_id = p_rider) then
    -- Past deliveries keep their rider. The old invite code stops working.
    update public.riders set employed = false,
      invite_code = upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))
      where id = p_rider;
  else
    delete from public.riders where id = p_rider;
  end if;
end $$;

create function public.new_invite_code(p_rider uuid) returns void
language sql security definer set search_path = '' as $$
  update public.riders set invite_code = upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))
  where id = p_rider and business_id = auth.uid() and user_id is null;
$$;

create function public.rate_delivery(p_delivery uuid, p_stars int, p_comment text) returns void
language plpgsql security definer set search_path = '' as $$
declare rider uuid;
begin
  select r.user_id into rider from public.deliveries d join public.riders r on r.id = d.rider_id
    where d.id = p_delivery and d.business_id = auth.uid() and d.rider_stage = 'completed';
  if rider is null then raise exception 'This delivery cannot be rated'; end if;
  insert into public.ratings (delivery_id, business_id, user_id, stars, comment)
    values (p_delivery, auth.uid(), rider, p_stars, nullif(trim(p_comment), ''))
    on conflict do nothing;
  if not found then raise exception 'You already rated this delivery'; end if;
end $$;

create function public.delivery_rating(p_delivery uuid) returns int
language sql stable security definer set search_path = '' as $$
  select stars from public.ratings where delivery_id = p_delivery and business_id = auth.uid();
$$;

create function public.rider_rating(p_user uuid) returns table (average double precision, total int)
language sql stable security definer set search_path = '' as $$
  select avg(stars)::double precision, count(*)::int from public.ratings where user_id = p_user;
$$;

create or replace function public.can_see_rider_photo(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.businesses where id = auth.uid())
    and exists (select 1 from public.rider_profiles p
      where p_name = p.id::text || '/photo'
        and (p.verification_status = 'verified'
          or exists (select 1 from public.riders r
                     where r.user_id = p.id and r.business_id = auth.uid())));
$$;

revoke execute on function public.rider_summary(uuid), public.find_rider(text),
  public.booked_riders(), public.invite_rider(uuid), public.sent_invites(),
  public.cancel_invite(uuid), public.my_invites(), public.answer_invite(uuid, boolean),
  public.verified_riders(), public.remove_rider(uuid), public.new_invite_code(uuid),
  public.rate_delivery(uuid, int, text), public.delivery_rating(uuid), public.rider_rating(uuid)
  from public, anon, authenticated;
grant execute on function public.find_rider(text),
  public.booked_riders(), public.invite_rider(uuid), public.sent_invites(),
  public.cancel_invite(uuid), public.my_invites(), public.answer_invite(uuid, boolean),
  public.verified_riders(), public.remove_rider(uuid), public.new_invite_code(uuid),
  public.rate_delivery(uuid, int, text), public.delivery_rating(uuid), public.rider_rating(uuid)
  to authenticated;

commit;
