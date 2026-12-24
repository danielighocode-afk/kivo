-- KIVO update 6: each business chooses its daytime profile banner.
-- Run ONCE in Supabase > SQL Editor, after 005_dashboard.sql.
alter table public.businesses
  add column banner text not null default 'city_day'
  check (banner in ('city_day','coast','mountains'));
grant update (banner) on public.businesses to authenticated;
