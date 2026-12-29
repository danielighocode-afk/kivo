-- KIVO update 14: price offers between businesses and verified riders. Run ONCE.
begin;
create table public.price_requests (
  delivery_id uuid primary key references public.deliveries (id) on delete cascade,
  auto_accept boolean not null default false, open boolean not null default true,
  created_at timestamptz not null default now());
create table public.price_offers (
  delivery_id uuid not null references public.price_requests on delete cascade,
  user_id uuid not null references public.rider_profiles (id) on delete cascade,
  price int check (price > 0),  -- null means the rider declined
  primary key (delivery_id, user_id));
alter table public.price_requests enable row level security;
alter table public.price_offers enable row level security;
revoke all on public.price_requests, public.price_offers from anon, authenticated;

create function public.take_offer(p_delivery uuid, p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare d public.deliveries; p public.rider_profiles; amount int; rid uuid;
begin
  select * into d from public.deliveries where id = p_delivery for update;
  select price into amount from public.price_offers where delivery_id = p_delivery and user_id = p_user;
  select * into p from public.rider_profiles where id = p_user and verification_status = 'verified';
  if amount is null or p.id is null or d.status <> 'pending' or d.rider_stage is not null then
    raise exception 'That offer is no longer available';
  end if;
  insert into public.riders (business_id, user_id, name, phone, employed)
    values (d.business_id, p.id, p.name, 'Shared after accepting', false)
    on conflict (business_id, user_id) do nothing;
  select id into rid from public.riders where business_id = d.business_id and user_id = p.id;
  update public.deliveries set rider_id = rid, fee = amount, open_to_all = false where id = p_delivery;
  update public.deliveries set rider_stage = 'accepted' where id = p_delivery;
  update public.price_requests set open = false where delivery_id = p_delivery;
end $$;

create function public.ask_price(p_delivery uuid, p_price int, p_auto boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.deliveries set fee = p_price, rider_id = null, open_to_all = false
    where id = p_delivery and business_id = auth.uid() and status = 'pending'
      and rider_stage is null and p_price > 0;
  if not found then raise exception 'This delivery already has a rider or is closed'; end if;
  delete from public.price_requests where delivery_id = p_delivery;
  insert into public.price_requests (delivery_id, auto_accept) values (p_delivery, p_auto);
end $$;

create function public.cancel_price(p_delivery uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.price_requests where delivery_id = p_delivery
    and exists (select 1 from public.deliveries where id = p_delivery and business_id = auth.uid());
$$;

create function public.offers_for(p_delivery uuid)
returns table (user_id uuid, price int, name text, vehicle text, average double precision, total int)
language sql stable security definer set search_path = '' as $$
  select p.id, o.price, p.name, p.vehicle_type,
    (select avg(stars)::double precision from public.ratings r where r.user_id = p.id),
    (select count(*)::int from public.ratings r where r.user_id = p.id)
  from public.price_offers o join public.rider_profiles p on p.id = o.user_id
  join public.deliveries d on d.id = o.delivery_id
  where o.delivery_id = p_delivery and d.business_id = auth.uid() and o.price is not null
  order by o.price;
$$;

create function public.accept_offer(p_delivery uuid, p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.deliveries where id = p_delivery and business_id = auth.uid();
  if not found then raise exception 'Delivery not found'; end if;
  perform public.take_offer(p_delivery, p_user);
end $$;

create function public.decline_offer(p_delivery uuid, p_user uuid) returns void
language sql security definer set search_path = '' as $$
  update public.price_offers set price = null where delivery_id = p_delivery and user_id = p_user
    and exists (select 1 from public.deliveries where id = p_delivery and business_id = auth.uid());
$$;

-- Open requests for a verified rider who is online. No phone numbers or customer names.
create function public.price_jobs()
returns table (delivery_id uuid, business text, pickup text, dropoff text, price int, mine int)
language sql stable security definer set search_path = '' as $$
  select d.id, b.name, d.pickup_address, d.dropoff_address, d.fee, o.price
  from public.price_requests q join public.deliveries d on d.id = q.delivery_id
  join public.businesses b on b.id = d.business_id
  left join public.price_offers o on o.delivery_id = d.id and o.user_id = auth.uid()
  where q.open and d.status = 'pending' and d.rider_stage is null and d.rider_id is null
    and q.created_at > now() - interval '30 minutes'
    and not (o.user_id is not null and o.price is null)
    and exists (select 1 from public.rider_profiles where id = auth.uid()
      and online and verification_status = 'verified');
$$;

create function public.offer_price(p_delivery uuid, p_price int) returns void
language plpgsql security definer set search_path = '' as $$
declare j record;
begin
  select * into j from public.price_jobs() where delivery_id = p_delivery;
  if not found then raise exception 'That request has closed'; end if;
  insert into public.price_offers values (p_delivery, auth.uid(), p_price)
    on conflict (delivery_id, user_id) do update set price = p_price;
  if p_price <= j.price and exists (select 1 from public.price_requests
      where delivery_id = p_delivery and auto_accept) then
    perform public.take_offer(p_delivery, auth.uid());
  end if;
end $$;

revoke execute on function public.take_offer(uuid,uuid), public.ask_price(uuid,int,boolean),
  public.cancel_price(uuid), public.offers_for(uuid), public.accept_offer(uuid,uuid),
  public.decline_offer(uuid,uuid), public.price_jobs(), public.offer_price(uuid,int)
  from public, anon, authenticated;
grant execute on function public.ask_price(uuid,int,boolean), public.cancel_price(uuid),
  public.offers_for(uuid), public.accept_offer(uuid,uuid), public.decline_offer(uuid,uuid),
  public.price_jobs(), public.offer_price(uuid,int) to authenticated;
commit;
