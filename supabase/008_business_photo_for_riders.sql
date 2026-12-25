-- KIVO update 8: riders see the business's profile picture on their delivery cards.
-- Run ONCE in Supabase > SQL Editor, after 007_independent_riders.sql. All-or-nothing.
begin;

-- Uses rider_deliveries(), so a rider only gets pictures for jobs they can already see.
create function public.delivery_business_photos()
returns table (delivery_id uuid, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select d.id, b.avatar_path
  from public.rider_deliveries() j
  join public.deliveries d on d.id = j.id
  join public.businesses b on b.id = d.business_id
  where b.avatar_path is not null;
$$;

-- Only the profile photo, never the business's documents.
create function public.can_see_business_photo(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.delivery_business_photos() x
    where x.avatar_path = p_name and p_name like '%/photo');
$$;

create policy "rider sees business photo" on storage.objects for select to authenticated
  using (bucket_id = 'business-files' and public.can_see_business_photo(name));

revoke execute on function public.delivery_business_photos(),
  public.can_see_business_photo(text) from public, anon, authenticated;
grant execute on function public.delivery_business_photos(),
  public.can_see_business_photo(text) to authenticated;

commit;
