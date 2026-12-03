-- Echoes Planner '26: usage stats. Run in the Supabase SQL editor.
-- People with an account, people with a plan, and groups
select
  (select count(*) from auth.users)                                   as people,
  (select count(*) from public.plans where cardinality(picks) > 0)    as people_with_a_plan,
  (select count(*) from public.profiles)                              as people_with_nickname,
  (select count(*) from public.groups)                                as groups,
  (select round(avg(c),1) from (select count(*) c from public.group_members group by group_id) x) as avg_group_size;

-- Most-picked sets (set_id = row number in the schedule, see index.html RAW list, 0-based)
select s.set_id, count(*) as people
from public.plans p, unnest(p.picks) as s(set_id)
group by s.set_id order by people desc limit 15;

-- Activity per day by event type
select date_trunc('day', created_at at time zone 'Asia/Kolkata') as day, event, count(*)
from public.usage_events group by 1, 2 order by 1 desc, 3 desc;

-- Clean up anonymous accounts after the festival (run on/after Jan 1, 2027)
-- delete from auth.users where is_anonymous is true and created_at < '2026-12-31';
