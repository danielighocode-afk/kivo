-- KIVO update 10: Google sign-in. Run ONCE in Supabase > SQL Editor. All-or-nothing.
begin;

-- Google does not tell us if someone is a rider or a business,
-- so the app creates their profile after asking. Email sign-up works as before.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m jsonb := new.raw_user_meta_data;
begin
  if new.raw_app_meta_data ->> 'provider' = 'google' then
    return new;
  end if;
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

create function public.account_kind() returns text
language sql stable security definer set search_path = '' as $$
  select case
    when exists (select 1 from public.rider_profiles where id = auth.uid()) then 'rider'
    when exists (select 1 from public.businesses where id = auth.uid()) then 'business'
  end;
$$;

create function public.complete_google_signup(
  p_role text, p_name text, p_phone text, p_type text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first'; end if;
  if public.account_kind() is not null then raise exception 'This account is already set up'; end if;
  if length(trim(coalesce(p_name,''))) = 0 or length(trim(coalesce(p_phone,''))) = 0 then
    raise exception 'Fill every box';
  end if;
  if p_role = 'rider' then
    insert into public.rider_profiles (id, name, phone)
    values (auth.uid(), trim(p_name), trim(p_phone));
  elsif p_role = 'business' then
    insert into public.businesses (id, name, type, phone)
    values (auth.uid(), trim(p_name), p_type, trim(p_phone));
  else
    raise exception 'Unknown account type';
  end if;
end $$;

revoke execute on function public.account_kind(),
  public.complete_google_signup(text, text, text, text) from public, anon, authenticated;
grant execute on function public.account_kind(),
  public.complete_google_signup(text, text, text, text) to authenticated;

commit;
