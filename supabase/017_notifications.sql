-- KIVO update 17: in-app notifications for businesses and riders.
-- Run ONCE in Supabase > SQL Editor, after 016. All-or-nothing.
begin;
create table public.notifications (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null, body text not null default '',
  delivery_id uuid references public.deliveries (id) on delete cascade,
  read boolean not null default false,
  created_at timestamptz not null default now());
create index on public.notifications (user_id, id desc);
alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
create policy "own notifications" on public.notifications for select to authenticated
  using (user_id = auth.uid());

create function public.read_notifications(p_up_to bigint) returns void
language sql security definer set search_path = '' as $$
  update public.notifications set read = true where user_id = auth.uid() and id <= p_up_to;
$$;

create function public.notify(p_user uuid, p_title text, p_body text, p_delivery uuid)
returns void language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, title, body, delivery_id)
  select p_user, p_title, p_body, p_delivery where p_user is not null;
$$;

create function public.notify_delivery() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_user uuid; v_name text; v_offered boolean; v_title text;
begin
  select user_id, name into v_user, v_name from public.riders where id = new.rider_id;
  v_offered := exists (select 1 from public.price_offers
    where delivery_id = new.id and user_id = v_user and price is not null);

  if tg_op = 'INSERT' then
    if new.rider_id is not null then
      perform public.notify(v_user, 'New delivery for you', new.dropoff_address, new.id);
    elsif new.open_to_all and new.status = 'pending' then
      perform public.notify(p.id, 'New delivery request',
          new.pickup_address || ' to ' || new.dropoff_address, new.id)
        from public.rider_profiles p where p.online and (p.verification_status = 'verified'
          or exists (select 1 from public.riders r where r.business_id = new.business_id
            and r.user_id = p.id and r.employed));
    end if;
    return new;
  end if;

  if new.rider_id is distinct from old.rider_id and new.rider_stage is null and not v_offered then
    perform public.notify(v_user, 'New delivery for you', new.dropoff_address, new.id);
  end if;

  if new.rider_stage is distinct from old.rider_stage then
    if new.rider_stage = 'accepted' and v_offered then
      perform public.notify(v_user, 'Your price was accepted', 'Head to ' || new.pickup_address, new.id);
    end if;
    v_title := case new.rider_stage
      when 'accepted' then 'Rider on the way to pickup'
      when 'at_pickup' then 'Your rider has arrived'
      when 'picked_up' then 'Package picked up'
      when 'at_customer' then 'Rider is with your customer'
      when 'completed' then 'Delivery completed'
      when 'failed' then 'Delivery failed' end;
    if v_title is not null and auth.uid() is distinct from new.business_id then
      perform public.notify(new.business_id, v_title,
        coalesce(v_name, 'Your rider') || ' · ' || new.dropoff_address, new.id);
    end if;
  end if;
  return new;
end $$;
create trigger notify_delivery after insert or update of rider_id, rider_stage
  on public.deliveries for each row execute function public.notify_delivery();

create function public.notify_price_request() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.notify(p.id, 'New request: ₦' || to_char(d.fee, 'FM999,999,999'),
      d.pickup_address || ' to ' || d.dropoff_address, d.id)
    from public.deliveries d, public.rider_profiles p
    where d.id = new.delivery_id and p.online and p.verification_status = 'verified';
  return new;
end $$;
create trigger notify_price_request after insert on public.price_requests
  for each row execute function public.notify_price_request();

create function public.notify_offer() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_business uuid; v_shop text; v_rider text;
begin
  select d.business_id, b.name into v_business, v_shop from public.deliveries d
    join public.businesses b on b.id = d.business_id where d.id = new.delivery_id;
  if new.price is not null then
    if tg_op = 'UPDATE' then
      if old.price is not distinct from new.price then return new; end if;
    end if;
    select name into v_rider from public.rider_profiles where id = new.user_id;
    perform public.notify(v_business,
      v_rider || ' offered ₦' || to_char(new.price, 'FM999,999,999'),
      'Open the booking to accept or decline.', new.delivery_id);
  elsif tg_op = 'UPDATE' then
    if old.price is not null and auth.uid() is distinct from new.user_id then
      perform public.notify(new.user_id, 'Offer declined',
        v_shop || ' did not accept your price.', new.delivery_id);
    end if;
  end if;
  return new;
end $$;
create trigger notify_offer after insert or update of price on public.price_offers
  for each row execute function public.notify_offer();

create function public.notify_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_business uuid; v_to uuid; v_from text;
begin
  select business_id into v_business from public.deliveries where id = new.delivery_id;
  if new.sender = v_business then
    v_to := new.rider_user;
    select name into v_from from public.businesses where id = v_business;
  else
    v_to := v_business;
    select name into v_from from public.rider_profiles where id = new.sender;
  end if;
  perform public.notify(v_to, 'Message from ' || coalesce(v_from, 'KIVO'),
    case when new.body = '' then 'Sent a photo' else left(new.body, 100) end, new.delivery_id);
  return new;
end $$;
create trigger notify_message after insert on public.messages
  for each row execute function public.notify_message();

create function public.notify_verification() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.verification_status is distinct from old.verification_status
      and new.verification_status in ('verified', 'rejected') then
    perform public.notify(new.id,
      case when new.verification_status = 'verified' then 'You are verified'
        else 'Verification not approved' end,
      coalesce(new.verification_note, ''), null);
  end if;
  return new;
end $$;
create trigger notify_rider_verification after update of verification_status
  on public.rider_profiles for each row execute function public.notify_verification();
create trigger notify_business_verification after update of verification_status
  on public.businesses for each row execute function public.notify_verification();

revoke execute on function public.read_notifications(bigint), public.notify(uuid,text,text,uuid),
  public.notify_delivery(), public.notify_price_request(), public.notify_offer(),
  public.notify_message(), public.notify_verification() from public, anon, authenticated;
grant execute on function public.read_notifications(bigint) to authenticated;
commit;
