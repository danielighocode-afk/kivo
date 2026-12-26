-- KIVO update 12: riders also upload a rider's licence and a rider's permit.
-- Run ONCE in Supabase > SQL Editor. All-or-nothing.
-- Riders who are already verified stay verified.
begin;

create or replace function public.can_write_file(p_bucket text, p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(
    case
      when p_bucket = 'rider-files' then
        exists (select 1 from public.rider_profiles p where p.id = auth.uid()
          and (p_name = p.id::text || '/photo'
            or (p.verification_status in ('unverified','rejected')
                and p_name in (p.id::text || '/government_id', p.id::text || '/rider_licence',
                               p.id::text || '/rider_permit', p.id::text || '/vehicle_papers'))))
      when p_bucket = 'business-files' then
        exists (select 1 from public.businesses b where b.id = auth.uid()
          and (p_name = b.id::text || '/photo'
            or (b.verification_status in ('unverified','rejected')
                and p_name in (b.id::text || '/owner_id', b.id::text || '/cac_certificate'))))
    end, false);
$$;

create or replace function public.submit_for_verification() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from storage.objects where bucket_id = 'rider-files'
      and name in (auth.uid()::text || '/government_id',
                   auth.uid()::text || '/rider_licence',
                   auth.uid()::text || '/rider_permit',
                   auth.uid()::text || '/vehicle_papers')) < 4 then
    raise exception 'Upload all four documents first';
  end if;
  update public.rider_profiles set verification_status = 'pending', verification_note = null
    where id = auth.uid() and verification_status in ('unverified','rejected');
end $$;

commit;
