-- KIVO update 5: figures for the admin dashboard.
-- Run ONCE in Supabase > SQL Editor, after 004_admin.sql. All-or-nothing.
begin;

alter table public.businesses add column reviewed_at timestamptz;
alter table public.rider_profiles add column reviewed_at timestamptz;

create or replace function public.admin_set_status(p_kind text, p_id uuid, p_status text,
  p_note text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
  if p_status is null or p_status not in ('verified','rejected') then
    raise exception 'Unknown status';
  end if;
  if p_kind = 'rider' then
    update public.rider_profiles set verification_status = p_status, reviewed_at = now(),
      verification_note = case when p_status = 'rejected' then p_note end where id = p_id;
  elsif p_kind = 'business' then
    update public.businesses set verification_status = p_status, reviewed_at = now(),
      verification_note = case when p_status = 'rejected' then p_note end where id = p_id;
  else
    raise exception 'Unknown account type';
  end if;
  if not found then raise exception 'Account not found'; end if;
end $$;

-- Totals and recent items. No customer names, phones or addresses.
create function public.admin_overview() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare today date := (now() at time zone 'Africa/Lagos')::date;
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
  return jsonb_build_object(
    'today', today,
    'total', (select count(*) from public.deliveries),
    'delivered_fees', (select coalesce(sum(fee),0) from public.deliveries where status = 'delivered'),
    'statuses', (select coalesce(jsonb_object_agg(status, n), '{}'::jsonb)
      from (select status, count(*) as n from public.deliveries group by status) s),
    'days', (select jsonb_agg(jsonb_build_object('day', d.day,
        'deliveries', (select count(*) from public.deliveries x
           where (x.created_at at time zone 'Africa/Lagos')::date = d.day)) order by d.day)
      from (select today - i as day from generate_series(0, 29) i) d),
    'recent', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]'::jsonb)
      from (select d.code, b.name as business, p.name as rider, d.status, d.fee, d.created_at
        from public.deliveries d
        join public.businesses b on b.id = d.business_id
        left join public.riders p on p.id = d.rider_id
        order by d.created_at desc limit 25) r),
    'reviews', (select coalesce(jsonb_agg(v order by v.at desc), '[]'::jsonb)
      from (select * from (
          select name, verification_status as status, reviewed_at as at
            from public.rider_profiles where reviewed_at is not null
          union all
          select name, verification_status, reviewed_at
            from public.businesses where reviewed_at is not null) a
        order by at desc limit 10) v));
end $$;

revoke execute on function public.admin_overview() from public, anon, authenticated;
grant execute on function public.admin_overview() to authenticated;

commit;
