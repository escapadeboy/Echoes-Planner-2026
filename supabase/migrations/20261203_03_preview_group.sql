-- Invite preview: name and member count for a group code. Applied only after review.
create or replace function public.preview_group(p_code text)
returns table(name text, members int) language sql stable security definer set search_path = ''
as $$
  select g.name, (select count(*)::int from public.group_members m where m.group_id = g.id)
  from public.groups g where g.code = upper(btrim(p_code))
$$;
revoke all on function public.preview_group(text) from public;
grant execute on function public.preview_group(text) to anon, authenticated;

-- allow logging music previews
alter table public.usage_events drop constraint if exists usage_events_event_check;
alter table public.usage_events add constraint usage_events_event_check
  check (event in ('visit','add','remove','preset','share','compare','calendar','group_create','group_join','preview'));
