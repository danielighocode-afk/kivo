-- KIVO update 4: profile pictures, business documents and the admin dashboard.
-- Run ONCE in Supabase > SQL Editor, after 003_connect.sql. All-or-nothing.
begin;

alter table public.businesses
  add column avatar_path text,
  add column verification_note text;
alter table public.rider_profiles add column verification_note text;
grant update (avatar_path) on public.businesses to authenticated;

-- Who may use the admin dashboard. Only you add rows, in this SQL Editor.
create table public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade
);
alter table public.admins enable row level security;
revoke all on public.admins from anon, authenticated;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

insert into storage.buckets (id, name, public) values ('business-files','business-files',false);
update storage.buckets
  set file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg','image/png','image/webp','image/heic']
  where id in ('rider-files','business-files');

-- Anyone may change their own photo. Documents are frozen while waiting or approved.
create function public.can_write_file(p_bucket text, p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(
    case
      when p_bucket = 'rider-files' then
        exists (select 1 from public.rider_profiles p where p.id = auth.uid()
          and (p_name = p.id::text || '/photo'
            or (p.verification_status in ('unverified','rejected')
                and p_name in (p.id::text || '/government_id', p.id::text || '/vehicle_papers'))))
      when p_bucket = 'business-files' then
        exists (select 1 from public.businesses b where b.id = auth.uid()
          and (p_name = b.id::text || '/photo'
            or (b.verification_status in ('unverified','rejected')
                and p_name in (b.id::text || '/owner_id', b.id::text || '/cac_certificate'))))
    end, false);
$$;

drop policy "rider own files" on storage.objects;
create policy "kivo read files" on storage.objects for select to authenticated
  using (bucket_id in ('rider-files','business-files')
    and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy "kivo add files" on storage.objects for insert to authenticated
  with check (public.can_write_file(bucket_id, name));
create policy "kivo replace files" on storage.objects for update to authenticated
  using (public.can_write_file(bucket_id, name))
  with check (public.can_write_file(bucket_id, name));

create or replace function public.submit_for_verification() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from storage.objects where bucket_id = 'rider-files'
      and name in (auth.uid()::text || '/government_id',
                   auth.uid()::text || '/vehicle_papers')) < 2 then
    raise exception 'Upload your ID and vehicle papers first';
  end if;
  update public.rider_profiles set verification_status = 'pending', verification_note = null
    where id = auth.uid() and verification_status in ('unverified','rejected');
end $$;

create function public.submit_business_verification() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from storage.objects where bucket_id = 'business-files'
      and name = auth.uid()::text || '/owner_id') then
    raise exception 'Upload the owner''s ID first';
  end if;
  if not exists (select 1 from public.businesses where id = auth.uid()
      and length(trim(coalesce(address,''))) > 0) then
    raise exception 'Save your business address first';
  end if;
  update public.businesses set verification_status = 'pending', verification_note = null
    where id = auth.uid() and verification_status in ('unverified','rejected');
end $$;

create function public.admin_accounts() returns table (
  kind text, id uuid, name text, phone text, email text, status text, note text,
  details jsonb, avatar_path text, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
  return query
    select 'rider', p.id, p.name, p.phone, u.email::text, p.verification_status,
      p.verification_note,
      jsonb_build_object('Vehicle', p.vehicle_type, 'Plate number', p.vehicle_plate),
      p.avatar_path, p.created_at
    from public.rider_profiles p join auth.users u on u.id = p.id
    union all
    select 'business', b.id, b.name, b.phone, u.email::text, b.verification_status,
      b.verification_note,
      jsonb_build_object('Type', b.type, 'Address', b.address, 'CAC number', b.cac_number),
      b.avatar_path, b.created_at
    from public.businesses b join auth.users u on u.id = b.id
    where not exists (select 1 from public.admins a where a.user_id = b.id)
    order by 10 desc;
end $$;

create function public.admin_set_status(p_kind text, p_id uuid, p_status text,
  p_note text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
  if p_status is null or p_status not in ('verified','rejected') then
    raise exception 'Unknown status';
  end if;
  if p_kind = 'rider' then
    update public.rider_profiles set verification_status = p_status,
      verification_note = case when p_status = 'rejected' then p_note end where id = p_id;
  elsif p_kind = 'business' then
    update public.businesses set verification_status = p_status,
      verification_note = case when p_status = 'rejected' then p_note end where id = p_id;
  else
    raise exception 'Unknown account type';
  end if;
  if not found then raise exception 'Account not found'; end if;
end $$;

revoke execute on function public.is_admin(), public.can_write_file(text, text),
  public.submit_business_verification(), public.admin_accounts(),
  public.admin_set_status(text, uuid, text, text) from public, anon, authenticated;
grant execute on function public.is_admin(), public.can_write_file(text, text),
  public.submit_business_verification(), public.admin_accounts(),
  public.admin_set_status(text, uuid, text, text) to authenticated;

commit;
