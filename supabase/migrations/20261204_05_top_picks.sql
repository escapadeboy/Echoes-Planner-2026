-- Most-picked sets across everyone's plans, for the "Most picked" row and badges.
-- Returns only totals per set (never who picked what), and only sets picked by at least 3 people.
create or replace function public.top_picks()
returns table(set_id smallint, n integer)
language sql
stable
security definer
set search_path = public
as $$
  select s::smallint as set_id, count(*)::int as n
  from public.plans, unnest(picks) as s
  group by s
  having count(*) >= 3
  order by count(*) desc, s
  limit 12;
$$;
revoke all on function public.top_picks() from public;
grant execute on function public.top_picks() to anon, authenticated;
