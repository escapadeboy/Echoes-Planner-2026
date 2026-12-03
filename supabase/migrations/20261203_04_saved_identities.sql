-- "Save your plan": a handle (Instagram handle or name) + 4-digit PIN that brings a plan back on any device.
-- The PIN is stored only as a bcrypt hash. 5 wrong PINs lock that handle for 15 minutes.
alter table public.plans add column if not exists checks jsonb not null default '{}'::jsonb;

create table if not exists public.identities (
  handle text primary key check (handle ~ '^[a-z0-9._]{2,30}$'),
  display text not null,
  pin_hash text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  fails int not null default 0,
  locked_until timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists identities_user_idx on public.identities(user_id);
alter table public.identities enable row level security; -- no policies: reached only through the functions below
revoke all on public.identities from anon, authenticated;

create or replace function private.norm_handle(p text) returns text language sql immutable set search_path = '' as $$
  select left(regexp_replace(regexp_replace(lower(btrim(coalesce(p,''))), '^@', ''), '[^a-z0-9._]+', '.', 'g'), 30)
$$;

create or replace function public.claim_identity(p_handle text, p_pin text, p_display text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); h text := private.norm_handle(p_handle); d text; r public.identities;
begin
  if uid is null then return jsonb_build_object('error','not_signed_in'); end if;
  if h !~ '^[a-z0-9._]{2,30}$' then return jsonb_build_object('error','bad_handle'); end if;
  if coalesce(p_pin,'') !~ '^[0-9]{4}$' then return jsonb_build_object('error','bad_pin'); end if;
  d := left(coalesce(nullif(btrim(p_display),''), '@'||h), 24);
  select * into r from public.identities where handle = h;
  if found and r.user_id <> uid then return jsonb_build_object('error','taken'); end if;
  delete from public.identities where user_id = uid and handle <> h;
  insert into public.identities(handle, display, pin_hash, user_id)
    values (h, d, extensions.crypt(p_pin, extensions.gen_salt('bf', 8)), uid)
    on conflict (handle) do update set display = excluded.display, pin_hash = excluded.pin_hash, updated_at = now();
  insert into public.profiles(id, nickname) values (uid, d)
    on conflict (id) do update set nickname = excluded.nickname, updated_at = now();
  return jsonb_build_object('handle', h, 'display', d);
end $$;

create or replace function public.login_identity(p_handle text, p_pin text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); h text := private.norm_handle(p_handle); r public.identities; old uuid;
begin
  if uid is null then return jsonb_build_object('error','not_signed_in'); end if;
  select * into r from public.identities where handle = h for update;
  if not found then return jsonb_build_object('error','not_found'); end if;
  if r.locked_until is not null and r.locked_until > now() then return jsonb_build_object('error','locked'); end if;
  if extensions.crypt(coalesce(p_pin,''), r.pin_hash) <> r.pin_hash then
    update public.identities set fails = fails + 1,
      locked_until = case when fails + 1 >= 5 then now() + interval '15 minutes' else null end,
      updated_at = now() where handle = h;
    return jsonb_build_object('error','wrong_pin');
  end if;
  old := r.user_id;
  if old <> uid then
    -- this device takes over the saved plan, name and groups
    insert into public.plans(user_id, picks, checks, updated_at)
      select uid, picks, checks, now() from public.plans where user_id = old
      on conflict (user_id) do update set picks = excluded.picks, checks = excluded.checks, updated_at = now();
    insert into public.profiles(id, nickname) values (uid, r.display)
      on conflict (id) do update set nickname = excluded.nickname, updated_at = now();
    insert into public.group_members(group_id, user_id)
      select group_id, uid from public.group_members where user_id = old on conflict do nothing;
    delete from public.group_members where user_id = old;
    delete from public.identities where user_id = uid and handle <> h;
    update public.identities set user_id = uid where handle = h;
  end if;
  update public.identities set fails = 0, locked_until = null, updated_at = now() where handle = h;
  return jsonb_build_object('handle', h, 'display', r.display,
    'picks', coalesce((select picks from public.plans where user_id = uid), '{}'::smallint[]),
    'checks', coalesce((select checks from public.plans where user_id = uid), '{}'::jsonb));
end $$;

create or replace function public.my_identity()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('handle', handle, 'display', display) from public.identities where user_id = auth.uid()
$$;

revoke all on function public.claim_identity(text,text,text), public.login_identity(text,text), public.my_identity() from public, anon;
grant execute on function public.claim_identity(text,text,text), public.login_identity(text,text), public.my_identity() to authenticated;
