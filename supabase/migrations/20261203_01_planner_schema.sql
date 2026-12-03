-- Echoes Planner '26 schema (applied 2026-12-03)
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  nickname text not null check (char_length(btrim(nickname)) between 1 and 24),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.plans (
  user_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  picks smallint[] not null default '{}' check (cardinality(picks) <= 60),
  updated_at timestamptz not null default now()
);
create table public.groups (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-Z2-9]{6}$'),
  name text not null check (char_length(btrim(name)) between 1 and 40),
  created_by uuid references auth.users(id) on delete set null default auth.uid(),
  meet_sat text check (char_length(meet_sat) <= 80),
  meet_sun text check (char_length(meet_sun) <= 80),
  created_at timestamptz not null default now()
);
create table public.group_members (
  group_id uuid not null references public.groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  joined_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index group_members_user_idx on public.group_members(user_id);
create table public.usage_events (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users(id) on delete set null default auth.uid(),
  event text not null check (event in ('visit','add','remove','preset','share','compare','calendar','group_create','group_join')),
  set_id smallint,
  created_at timestamptz not null default now()
);
create index usage_events_created_idx on public.usage_events(created_at);

alter table public.profiles enable row level security;
alter table public.plans enable row level security;
alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.usage_events enable row level security;

create policy "insert own profile" on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy "update own profile" on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy "insert own plan" on public.plans for insert to authenticated with check (user_id = (select auth.uid()));
create policy "update own plan" on public.plans for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "leave group" on public.group_members for delete to authenticated using (user_id = (select auth.uid()));
create policy "log own events" on public.usage_events for insert to authenticated with check (user_id = (select auth.uid()));

create or replace function public.create_group(p_name text)
returns text language plpgsql security definer set search_path = ''
as $$
declare v_code text; v_id uuid; alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; i int;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if (select count(*) from public.group_members where user_id = auth.uid()) >= 5 then
    raise exception 'You can be in up to 5 groups'; end if;
  loop
    v_code := '';
    for i in 1..6 loop
      v_code := v_code || substr(alphabet, 1 + floor(random()*length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.groups where code = v_code);
  end loop;
  insert into public.groups(code, name, created_by) values (v_code, btrim(p_name), auth.uid()) returning id into v_id;
  insert into public.group_members(group_id, user_id) values (v_id, auth.uid());
  return v_code;
end $$;

create or replace function public.join_group(p_code text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select id into v_id from public.groups where code = upper(btrim(p_code));
  if v_id is null then raise exception 'No group with that code'; end if;
  if (select count(*) from public.group_members where group_id = v_id) >= 30 then
    raise exception 'This group is full (30 people)'; end if;
  if (select count(*) from public.group_members where user_id = auth.uid()) >= 5 then
    raise exception 'You can be in up to 5 groups'; end if;
  insert into public.group_members(group_id, user_id) values (v_id, auth.uid()) on conflict do nothing;
  return v_id;
end $$;
revoke all on function public.create_group(text) from public, anon;
revoke all on function public.join_group(text) from public, anon;
grant execute on function public.create_group(text) to authenticated;
grant execute on function public.join_group(text) to authenticated;

create or replace function public.touch_updated_at() returns trigger language plpgsql set search_path = ''
as $$ begin new.updated_at := now(); return new; end $$;
create trigger plans_touch before update on public.plans for each row execute function public.touch_updated_at();
create trigger profiles_touch before update on public.profiles for each row execute function public.touch_updated_at();

alter publication supabase_realtime add table public.plans, public.group_members, public.groups, public.profiles;
