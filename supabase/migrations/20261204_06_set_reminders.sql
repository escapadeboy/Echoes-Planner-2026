-- Set reminders: a push notification 15 minutes before each set in someone's plan.
create extension if not exists pg_cron;
create extension if not exists pg_net;

create table if not exists public.set_times (
  id smallint primary key,
  starts_at timestamptz not null,
  artist text not null,
  stage text not null
);
alter table public.set_times enable row level security;
revoke all on public.set_times from anon, authenticated;
insert into public.set_times(id, starts_at, artist, stage) values
(0,'2026-12-05 15:00:00+05:30','Sulk Station','Red Riddler'),
(1,'2026-12-05 16:30:00+05:30','Hashbass','Red Riddler'),
(2,'2026-12-05 18:00:00+05:30','When Chai Met Toast','Red Riddler'),
(3,'2026-12-05 19:45:00+05:30','Thievery Corporation','Red Riddler'),
(4,'2026-12-05 15:45:00+05:30','Akashalive','Corona Striker'),
(5,'2026-12-05 17:15:00+05:30','Ulloo','Corona Striker'),
(6,'2026-12-05 18:45:00+05:30','HENGE','Corona Striker'),
(7,'2026-12-05 20:45:00+05:30','Parra for Cuva','Corona Striker'),
(8,'2026-12-05 14:00:00+05:30','Priyansha','The Dragon'),
(9,'2026-12-05 15:15:00+05:30','Kamari','The Dragon'),
(10,'2026-12-05 16:30:00+05:30','Film','The Dragon'),
(11,'2026-12-05 18:00:00+05:30','Rafiki','The Dragon'),
(12,'2026-12-05 19:30:00+05:30','Sweely','The Dragon'),
(13,'2026-12-05 20:30:00+05:30','Hearthug','The Dragon'),
(14,'2026-12-05 14:00:00+05:30','Amit Nadig presents Amitharanga','The Big Trees'),
(15,'2026-12-05 15:30:00+05:30','Two Eyed Wizard','The Big Trees'),
(16,'2026-12-05 17:15:00+05:30','Notep','The Big Trees'),
(17,'2026-12-05 19:00:00+05:30','Alboe','The Big Trees'),
(18,'2026-12-05 20:30:00+05:30','Monophonik','The Big Trees'),
(19,'2026-12-06 16:00:00+05:30','Lubiana','Red Riddler'),
(20,'2026-12-06 17:30:00+05:30','Curtain Blue','Red Riddler'),
(21,'2026-12-06 19:15:00+05:30','Cosmo''s Midnight','Red Riddler'),
(22,'2026-12-06 20:45:00+05:30','MEUTE','Red Riddler'),
(23,'2026-12-06 15:00:00+05:30','Tamil Jazz Collective','Corona Striker'),
(24,'2026-12-06 16:45:00+05:30','Notep','Corona Striker'),
(25,'2026-12-06 18:15:00+05:30','Yussef Dayes','Corona Striker'),
(26,'2026-12-06 20:00:00+05:30','Weval','Corona Striker'),
(27,'2026-12-06 14:00:00+05:30','Santana','The Dragon'),
(28,'2026-12-06 15:15:00+05:30','Answer','The Dragon'),
(29,'2026-12-06 16:45:00+05:30','Fish56Octagon','The Dragon'),
(30,'2026-12-06 18:30:00+05:30','Anyasa B2B Arjun Vagale presents Housewerk','The Dragon'),
(31,'2026-12-06 20:30:00+05:30','Joris Voorn','The Dragon'),
(32,'2026-12-06 15:00:00+05:30','Sakré','The Big Trees'),
(33,'2026-12-06 16:30:00+05:30','GNDHI','The Big Trees'),
(34,'2026-12-06 18:00:00+05:30','SYEYL','The Big Trees'),
(35,'2026-12-06 19:30:00+05:30','Akashalive','The Big Trees'),
(36,'2026-12-06 20:45:00+05:30','Sound Therapy ft. Calm Chor, Life Enjoyers Club, Elvis Lobo, Ranjit Arapurakal','The Big Trees')
on conflict (id) do update set starts_at = excluded.starts_at, artist = excluded.artist, stage = excluded.stage;

create table if not exists public.push_subs (
  endpoint text primary key check (endpoint ~ '^https://' and char_length(endpoint) < 1000),
  sub jsonb not null,
  user_id uuid,
  picks smallint[] not null default '{}' check (cardinality(picks) <= 60),
  updated_at timestamptz not null default now()
);
alter table public.push_subs enable row level security; -- no policies: reached only through the functions below
revoke all on public.push_subs from anon, authenticated;

create table if not exists public.push_sent (
  endpoint text not null,
  set_id smallint not null,
  sent_at timestamptz not null default now(),
  primary key (endpoint, set_id)
);
alter table public.push_sent enable row level security;
revoke all on public.push_sent from anon, authenticated;

create schema if not exists private;
create table if not exists private.push_cfg (
  id boolean primary key default true check (id),
  url text not null,
  secret text not null
);
revoke all on private.push_cfg from anon, authenticated;

create or replace function public.push_save(p_sub jsonb, p_picks smallint[])
returns void language plpgsql security definer set search_path = public as $$
declare ep text := p_sub->>'endpoint';
begin
  if ep is null or ep !~ '^https://' or char_length(ep) >= 1000 or p_sub->'keys'->>'p256dh' is null or p_sub->'keys'->>'auth' is null then
    raise exception 'bad subscription';
  end if;
  insert into public.push_subs(endpoint, sub, user_id, picks, updated_at)
  values (ep, jsonb_build_object('endpoint', ep, 'keys', p_sub->'keys'), auth.uid(), coalesce(p_picks, '{}'), now())
  on conflict (endpoint) do update set sub = excluded.sub, user_id = excluded.user_id, picks = excluded.picks, updated_at = now();
end $$;
revoke all on function public.push_save(jsonb, smallint[]) from public;
grant execute on function public.push_save(jsonb, smallint[]) to anon, authenticated;

create or replace function public.push_del(p_endpoint text)
returns void language sql security definer set search_path = public as $$
  delete from public.push_subs where endpoint = p_endpoint;
$$;
revoke all on function public.push_del(text) from public;
grant execute on function public.push_del(text) to anon, authenticated;

-- Runs every minute: finds sets starting in the next 5-15 minutes for each subscriber,
-- records them so each reminder goes out once, and hands them to the app's /api/push to send.
create or replace function private.send_due_reminders()
returns integer language plpgsql security definer set search_path = public, private as $$
declare msgs jsonb; cfg private.push_cfg; n integer;
begin
  select * into cfg from private.push_cfg limit 1;
  if cfg is null then return 0; end if;
  with due as (
    select p.endpoint, p.sub, t.id, t.artist, t.stage, t.starts_at
    from public.push_subs p
    join public.set_times t on t.id = any(p.picks)
    where t.starts_at > now() + interval '4 minutes'
      and t.starts_at <= now() + interval '15 minutes'
      and not exists (select 1 from public.push_sent s where s.endpoint = p.endpoint and s.set_id = t.id)
  ), ins as (
    insert into public.push_sent(endpoint, set_id) select endpoint, id from due
    on conflict do nothing returning endpoint, set_id
  )
  select jsonb_agg(jsonb_build_object(
           'sub', d.sub,
           'title', d.artist || ' in ' || ceil(extract(epoch from d.starts_at - now()) / 60)::int || ' min',
           'body', d.stage || ' · ' || to_char(d.starts_at at time zone 'Asia/Kolkata', 'FMHH12:MI AM') || '. Tap to open your plan.',
           'tag', 'ep26-' || d.id)), count(*)
    into msgs, n
  from due d join ins on ins.endpoint = d.endpoint and ins.set_id = d.id;
  if n > 0 then
    perform net.http_post(url := cfg.url,
      body := jsonb_build_object('msgs', msgs),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', cfg.secret),
      timeout_milliseconds := 10000);
  end if;
  return n;
end $$;
revoke all on function private.send_due_reminders() from public, anon, authenticated;

select cron.unschedule('ep26-reminders') where exists (select 1 from cron.job where jobname = 'ep26-reminders');
select cron.schedule('ep26-reminders', '* * * * *', 'select private.send_due_reminders()');
