-- KIVO update 11: signup fields. Run ONCE in Supabase > SQL Editor, after 010.
begin;

alter table public.rider_profiles add column if not exists delivery_location text;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m jsonb := new.raw_user_meta_data;
begin
  if new.raw_app_meta_data ->> 'provider' = 'google' then
    return new;
  end if;
  if m ->> 'role' = 'rider' then
    insert into public.rider_profiles (id, name, phone, delivery_location) values (new.id,
      coalesce(nullif(trim(m ->> 'name'),''), 'Rider'),
      coalesce(nullif(trim(m ->> 'phone'),''), 'Not given'),
      nullif(trim(m ->> 'delivery_location'),''));
  else
    insert into public.businesses (id, name, type, phone, address) values (new.id,
      coalesce(nullif(trim(m ->> 'business_name'),''), 'My Business'),
      m ->> 'business_type', m ->> 'phone', nullif(trim(m ->> 'address'),''));
  end if;
  return new;
end $$;

drop function if exists public.complete_google_signup(text, text, text, text);

create function public.complete_google_signup(
  p_role text, p_name text, p_phone text, p_type text default null, p_address text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first'; end if;
  if public.account_kind() is not null then raise exception 'This account is already set up'; end if;
  if length(trim(coalesce(p_name,''))) = 0 or length(trim(coalesce(p_phone,''))) = 0 then
    raise exception 'Fill every box';
  end if;
  if p_role = 'rider' then
    insert into public.rider_profiles (id, name, phone, delivery_location)
    values (auth.uid(), trim(p_name), trim(p_phone), nullif(trim(p_address),''));
  elsif p_role = 'business' then
    insert into public.businesses (id, name, type, phone, address)
    values (auth.uid(), trim(p_name), p_type, trim(p_phone), nullif(trim(p_address),''));
  else
    raise exception 'Unknown account type';
  end if;
end $$;

revoke execute on function public.complete_google_signup(text, text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.complete_google_signup(text, text, text, text, text)
  to authenticated;

commit;
