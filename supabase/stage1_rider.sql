-- KIVO stage 1: rider accounts. Run ONCE in Supabase > SQL Editor, after schema.sql.
-- It is all-or-nothing: if any line fails, nothing changes.
begin;

create table public.rider_profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null,
  phone text not null,
  vehicle_type text,
  vehicle_plate text,
  avatar_path text,
  verification_status text not null default 'unverified'
    check (verification_status in ('unverified','pending','verified','rejected')),
  online boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.rider_sessions (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.rider_profiles (id) on delete cascade,
  started_at timestamptz not null default now(),
  ended_at timestamptz
);

alter table public.riders
  add column user_id uuid references public.rider_profiles (id) on delete set null,
  add column employed boolean not null default true,
  add column invite_code text not null unique
    default upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
  add unique (business_id, user_id);

alter table public.deliveries
  add column open_to_all boolean not null default false,
  add column rider_stage text check (rider_stage in
    ('accepted','at_pickup','picked_up','at_customer','completed','failed')),
  add column accepted_at timestamptz,
  add column delivered_at timestamptz,
  add column fail_reason text;

create table public.delivery_declines (
  delivery_id uuid references public.deliveries (id) on delete cascade,
  user_id uuid references public.rider_profiles (id) on delete cascade,
  primary key (delivery_id, user_id)
);

create table public.delivery_otps (
  delivery_id uuid primary key references public.deliveries (id) on delete cascade,
  code text not null default lpad(floor(random()*10000)::int::text, 4, '0'),
  attempts int not null default 0
);
insert into public.delivery_otps (delivery_id) select id from public.deliveries;

create function public.add_otp() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.delivery_otps (delivery_id) values (new.id);
  return new;
end $$;
create trigger delivery_add_otp after insert on public.deliveries
  for each row execute function public.add_otp();

create function public.tidy_delivery() returns trigger
language plpgsql set search_path = '' as $$
begin
  -- A business changed the rider: the new rider must accept again.
  if new.rider_id is distinct from old.rider_id
     and new.rider_stage is not distinct from old.rider_stage then
    new.rider_stage := null;
    new.accepted_at := null;
  end if;
  if new.status = 'delivered' and old.status <> 'delivered' then
    new.delivered_at := now();
  end if;
  return new;
end $$;
create trigger delivery_tidy before update on public.deliveries
  for each row execute function public.tidy_delivery();

-- Rider sign-ups must NOT become businesses.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m jsonb := new.raw_user_meta_data;
begin
  if m ->> 'role' = 'rider' then
    insert into public.rider_profiles (id, name, phone) values (new.id,
      coalesce(nullif(trim(m ->> 'name'),''), 'Rider'),
      coalesce(nullif(trim(m ->> 'phone'),''), 'Not given'));
  else
    insert into public.businesses (id, name, type, phone) values (new.id,
      coalesce(nullif(trim(m ->> 'business_name'),''), 'My Business'),
      m ->> 'business_type', m ->> 'phone');
  end if;
  return new;
end $$;

-- Security
alter table public.rider_profiles    enable row level security;
alter table public.rider_sessions    enable row level security;
alter table public.delivery_declines enable row level security;
alter table public.delivery_otps     enable row level security;

revoke all on public.rider_profiles, public.rider_sessions,
  public.delivery_declines, public.delivery_otps from anon, authenticated;

grant select, update (name, phone, vehicle_type, vehicle_plate, avatar_path)
  on public.rider_profiles to authenticated;
create policy "own profile" on public.rider_profiles for all to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

grant select on public.rider_sessions to authenticated;
create policy "own sessions" on public.rider_sessions for select to authenticated
  using (user_id = auth.uid());

grant select on public.delivery_otps to authenticated;
create policy "business sees otp" on public.delivery_otps for select to authenticated
  using (exists (select 1 from public.deliveries d
                 where d.id = delivery_id and d.business_id = auth.uid()));

-- A business must not link rider accounts or fake rider progress itself.
revoke insert, update on public.riders from authenticated;
grant insert (business_id, name, phone), update (name, phone) on public.riders to authenticated;
revoke update on public.deliveries from authenticated;
grant update (rider_id, status, recipient_name, recipient_phone, pickup_address,
  dropoff_address, preference, fee, paid, open_to_all) on public.deliveries to authenticated;

-- What a rider can do
create function public.join_business(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare r public.riders; bname text;
begin
  if not exists (select 1 from public.rider_profiles where id = auth.uid()) then
    raise exception 'Only riders can use an invite code';
  end if;
  select * into r from public.riders
    where invite_code = upper(trim(p_code)) and user_id is null for update;
  if not found then raise exception 'Invite code not valid'; end if;
  update public.riders set employed = true
    where business_id = r.business_id and user_id = auth.uid();
  if not found then
    update public.riders set user_id = auth.uid() where id = r.id;
  end if;
  select name into bname from public.businesses where id = r.business_id;
  return bname;
end $$;

create function public.set_online(p_online boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.rider_profiles set online = p_online where id = auth.uid();
  if not found then raise exception 'Not a rider'; end if;
  update public.rider_sessions set ended_at = now()
    where user_id = auth.uid() and ended_at is null;
  if p_online then
    insert into public.rider_sessions (user_id) values (auth.uid());
  end if;
end $$;

create function public.submit_for_verification() returns void
language sql security definer set search_path = '' as $$
  update public.rider_profiles set verification_status = 'pending'
  where id = auth.uid() and verification_status in ('unverified','rejected');
$$;

-- New requests and the rider's own jobs. Customer details appear only after accepting.
create function public.rider_deliveries() returns table (
  id uuid, code text, business_name text, business_phone text,
  pickup_address text, dropoff_address text, fee int, status text,
  rider_stage text, recipient_name text, recipient_phone text,
  created_at timestamptz, delivered_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select d.id, d.code, b.name, b.phone, d.pickup_address, d.dropoff_address,
    d.fee, d.status, d.rider_stage,
    case when r.user_id = auth.uid() and d.rider_stage is not null then d.recipient_name end,
    case when r.user_id = auth.uid() and d.rider_stage is not null
              and d.status <> 'delivered' then d.recipient_phone end,
    d.created_at, d.delivered_at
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

create function public.accept_delivery(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare d public.deliveries; me public.rider_profiles; rid uuid;
begin
  select * into me from public.rider_profiles where id = auth.uid();
  if not found then raise exception 'Not a rider'; end if;
  select * into d from public.deliveries where id = p_id for update;
  if not found or d.status <> 'pending' or d.rider_stage is not null then
    raise exception 'This delivery is no longer available';
  end if;
  if d.rider_id is null then
    if not (d.open_to_all and me.online and (me.verification_status = 'verified'
        or exists (select 1 from public.riders x where x.business_id = d.business_id
                   and x.user_id = me.id and x.employed))) then
      raise exception 'You cannot accept this delivery';
    end if;
    insert into public.riders (business_id, user_id, name, phone, employed)
      values (d.business_id, me.id, me.name, me.phone, false)
      on conflict (business_id, user_id) do nothing;
    select id into rid from public.riders
      where business_id = d.business_id and user_id = me.id;
  else
    select id into rid from public.riders where id = d.rider_id and user_id = me.id;
    if rid is null then raise exception 'You cannot accept this delivery'; end if;
  end if;
  update public.deliveries set rider_id = rid, rider_stage = 'accepted',
    accepted_at = now() where id = p_id;
end $$;

create function public.my_delivery(p_id uuid) returns public.deliveries
language plpgsql security definer set search_path = '' as $$
declare d public.deliveries;
begin
  select x.* into d from public.deliveries x
    join public.riders r on r.id = x.rider_id
    where x.id = p_id and r.user_id = auth.uid() for update of x;
  if not found then raise exception 'Not your delivery'; end if;
  return d;
end $$;

create function public.decline_delivery(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.rider_deliveries() x
                 where x.id = p_id and x.rider_stage is null and x.status = 'pending') then
    raise exception 'Nothing to decline';
  end if;
  insert into public.delivery_declines values (p_id, auth.uid()) on conflict do nothing;
  update public.deliveries d set rider_id = null from public.riders r
    where d.id = p_id and r.id = d.rider_id and r.user_id = auth.uid();
end $$;

create function public.advance_delivery(p_id uuid, p_stage text, p_reason text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare d public.deliveries := public.my_delivery(p_id);
begin
  if d.status not in ('pending','in_transit','delayed') or not coalesce(
       (d.rider_stage = 'accepted'  and p_stage = 'at_pickup') or
       (d.rider_stage = 'at_pickup' and p_stage = 'picked_up') or
       (d.rider_stage = 'picked_up' and p_stage = 'at_customer') or
       (d.rider_stage in ('accepted','at_pickup','picked_up','at_customer')
          and p_stage = 'failed'), false) then
    raise exception 'That step is not allowed now';
  end if;
  update public.deliveries set rider_stage = p_stage,
    status = case when p_stage = 'picked_up' then 'in_transit'
                  when p_stage = 'failed' then 'delayed' else status end,
    fail_reason = case when p_stage = 'failed' then p_reason end
  where id = p_id;
end $$;

-- Returns false for a wrong code. Locks after 5 wrong tries.
create function public.confirm_delivery(p_id uuid, p_code text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare d public.deliveries := public.my_delivery(p_id); o public.delivery_otps;
begin
  if d.rider_stage is distinct from 'at_customer'
     or d.status not in ('in_transit','delayed') then
    raise exception 'That step is not allowed now';
  end if;
  select * into o from public.delivery_otps where delivery_id = p_id for update;
  if o.attempts >= 5 then raise exception 'Too many wrong codes. Call the business.'; end if;
  if o.code is distinct from p_code then
    update public.delivery_otps set attempts = attempts + 1 where delivery_id = p_id;
    return false;
  end if;
  update public.deliveries set status = 'delivered', rider_stage = 'completed' where id = p_id;
  return true;
end $$;

revoke execute on function public.add_otp(), public.join_business(text),
  public.set_online(boolean), public.submit_for_verification(), public.rider_deliveries(),
  public.accept_delivery(uuid), public.my_delivery(uuid), public.decline_delivery(uuid),
  public.advance_delivery(uuid,text,text), public.confirm_delivery(uuid,text)
  from public, anon, authenticated;
grant execute on function public.join_business(text), public.set_online(boolean),
  public.submit_for_verification(), public.rider_deliveries(), public.accept_delivery(uuid),
  public.decline_delivery(uuid), public.advance_delivery(uuid,text,text),
  public.confirm_delivery(uuid,text) to authenticated;

-- Private folder for rider photos and documents: each rider sees only their own.
insert into storage.buckets (id, name, public) values ('rider-files','rider-files',false);
create policy "rider own files" on storage.objects for all to authenticated
  using (bucket_id = 'rider-files' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'rider-files' and (storage.foldername(name))[1] = auth.uid()::text);

commit;
