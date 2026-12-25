-- KIVO update 9: in-app chat between a business and the rider on a delivery.
-- Run ONCE in Supabase > SQL Editor, after 008. All-or-nothing.
begin;

-- Each rider has a separate thread, so a new rider never sees the last one's messages.
create table public.messages (
  id bigint generated always as identity primary key,
  delivery_id uuid not null references public.deliveries (id) on delete cascade,
  rider_user uuid not null,
  sender uuid not null,
  body text not null default '' check (length(body) <= 1000),
  photo_path text,
  created_at timestamptz not null default now()
);
create index on public.messages (delivery_id, rider_user, id);
create table public.chat_reads (
  delivery_id uuid not null references public.deliveries (id) on delete cascade,
  rider_user uuid not null,
  user_id uuid not null,
  read_id bigint not null default 0,
  seen_at timestamptz not null default now(),
  primary key (delivery_id, rider_user, user_id)
);
-- No direct access: everything goes through the functions below.
alter table public.messages enable row level security;
alter table public.chat_reads enable row level security;
revoke all on public.messages, public.chat_reads from anon, authenticated;

-- The delivery's rider, but only if you are that rider or the business.
create function public.chat_rider(p_delivery uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select r.user_id from public.deliveries d
  join public.riders r on r.id = d.rider_id
  where d.id = p_delivery and r.user_id is not null
    and (d.business_id = auth.uid() or r.user_id = auth.uid());
$$;

-- Returns the chat and marks it as read.
create function public.chat_open(p_delivery uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_rider uuid := public.chat_rider(p_delivery);
  v_d public.deliveries;
  v_peer uuid;
  v_name text;
  v_photo text;
  v_bucket text;
begin
  if v_rider is null then
    raise exception 'Chat opens once a rider on KIVO Rider is assigned';
  end if;
  select * into v_d from public.deliveries where id = p_delivery;
  if auth.uid() = v_rider then
    v_peer := v_d.business_id;
    v_bucket := 'business-files';
    select name, avatar_path into v_name, v_photo from public.businesses where id = v_peer;
  else
    v_peer := v_rider;
    v_bucket := 'rider-files';
    select name, avatar_path into v_name, v_photo from public.rider_profiles where id = v_peer;
  end if;

  insert into public.chat_reads as c (delivery_id, rider_user, user_id, read_id, seen_at)
  values (p_delivery, v_rider, auth.uid(),
    coalesce((select max(id) from public.messages
      where delivery_id = p_delivery and rider_user = v_rider), 0), now())
  on conflict (delivery_id, rider_user, user_id)
    do update set read_id = excluded.read_id, seen_at = excluded.seen_at;

  return jsonb_build_object(
    'me', auth.uid(), 'rider', v_rider, 'name', v_name, 'photo', v_photo, 'bucket', v_bucket,
    'code', v_d.code, 'fee', v_d.fee, 'address', v_d.dropoff_address,
    'online', exists (select 1 from public.chat_reads where delivery_id = p_delivery
      and rider_user = v_rider and user_id = v_peer and seen_at > now() - interval '12 seconds'),
    'peer_read', coalesce((select read_id from public.chat_reads where delivery_id = p_delivery
      and rider_user = v_rider and user_id = v_peer), 0),
    'messages', coalesce((select jsonb_agg(to_jsonb(m) order by m.id) from (
      select id, sender, body, photo_path, created_at from public.messages
      where delivery_id = p_delivery and rider_user = v_rider
      order by id desc limit 200) m), '[]'::jsonb));
end $$;

create function public.chat_send(p_delivery uuid, p_body text, p_photo text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_rider uuid := public.chat_rider(p_delivery);
begin
  if v_rider is null then raise exception 'You cannot chat about this delivery'; end if;
  if exists (select 1 from public.deliveries where id = p_delivery
      and (status = 'cancelled'
        or (status = 'delivered' and delivered_at < now() - interval '1 day'))) then
    raise exception 'This delivery is closed';
  end if;
  if length(trim(coalesce(p_body, ''))) = 0 and p_photo is null then
    raise exception 'Type a message first';
  end if;
  if p_photo is not null and p_photo not like
      p_delivery::text || '/' || v_rider::text || '/' || auth.uid()::text || '-%' then
    raise exception 'That photo cannot be sent';
  end if;
  insert into public.messages (delivery_id, rider_user, sender, body, photo_path)
  values (p_delivery, v_rider, auth.uid(), trim(coalesce(p_body, '')), p_photo);
end $$;

create function public.chat_unread() returns table (delivery_id uuid, unread int)
language sql stable security definer set search_path = '' as $$
  select m.delivery_id, count(*)::int from public.messages m
  left join public.chat_reads c on c.delivery_id = m.delivery_id
    and c.rider_user = m.rider_user and c.user_id = auth.uid()
  where m.sender <> auth.uid() and m.id > coalesce(c.read_id, 0)
    and m.rider_user = public.chat_rider(m.delivery_id)
  group by m.delivery_id;
$$;

create function public.can_use_chat_file(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.deliveries d
    where d.id::text = split_part(p_name, '/', 1)
      and public.chat_rider(d.id)::text = split_part(p_name, '/', 2));
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-files', 'chat-files', false, 5242880,
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic']);
create policy "chat photo read" on storage.objects for select to authenticated
  using (bucket_id = 'chat-files' and public.can_use_chat_file(name));
create policy "chat photo add" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-files' and public.can_use_chat_file(name));

revoke execute on function public.chat_rider(uuid), public.chat_open(uuid),
  public.chat_send(uuid, text, text), public.chat_unread(), public.can_use_chat_file(text)
  from public, anon, authenticated;
grant execute on function public.chat_open(uuid), public.chat_send(uuid, text, text),
  public.chat_unread(), public.can_use_chat_file(text) to authenticated;

commit;
