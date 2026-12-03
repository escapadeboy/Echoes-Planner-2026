-- Helper functions live in a private (non-API) schema to avoid RLS recursion without exposing them.
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

create or replace function private.my_group_ids()
returns setof uuid language sql stable security definer set search_path = ''
as $$ select gm.group_id from public.group_members gm where gm.user_id = auth.uid() $$;
create or replace function private.co_member_ids()
returns setof uuid language sql stable security definer set search_path = ''
as $$ select distinct gm.user_id from public.group_members gm
      where gm.group_id in (select g.group_id from public.group_members g where g.user_id = auth.uid()) $$;
revoke all on function private.my_group_ids() from public, anon;
revoke all on function private.co_member_ids() from public, anon;
grant execute on function private.my_group_ids() to authenticated;
grant execute on function private.co_member_ids() to authenticated;

create policy "read own or group mates" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or id in (select private.co_member_ids()));
create policy "read own or group mates plans" on public.plans for select to authenticated
  using (user_id = (select auth.uid()) or user_id in (select private.co_member_ids()));
create policy "members read group" on public.groups for select to authenticated
  using (id in (select private.my_group_ids()));
create policy "members update group" on public.groups for update to authenticated
  using (id in (select private.my_group_ids())) with check (id in (select private.my_group_ids()));
create policy "members read membership" on public.group_members for select to authenticated
  using (group_id in (select private.my_group_ids()));
