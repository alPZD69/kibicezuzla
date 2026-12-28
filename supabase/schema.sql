-- =====================================================================
-- Kibice Żużla – baza danych (Supabase / PostgreSQL)
-- Wklej całość w Supabase: SQL Editor -> New query -> Run.
-- =====================================================================

-- ---------- Tabele ----------------------------------------------------

create table if not exists public.clubs (
  id            bigint generated always as identity primary key,
  name          text not null,
  city          text not null,
  stadium_name  text,
  stadium_lat   double precision,   -- szerokość geograficzna stadionu (z Google Maps)
  stadium_lng   double precision,   -- długość geograficzna stadionu
  created_at    timestamptz not null default now()
);

create table if not exists public.matches (
  id            bigint generated always as identity primary key,
  home_club_id  bigint not null references public.clubs(id),
  away_club_id  bigint not null references public.clubs(id),
  starts_at     timestamptz not null,
  league        text,
  created_at    timestamptz not null default now(),
  check (home_club_id <> away_club_id)
);

create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  nick        text not null unique check (char_length(nick) between 3 and 24),
  club_id     bigint references public.clubs(id),
  created_at  timestamptz not null default now()
);

create table if not exists public.reports (
  id          bigint generated always as identity primary key,
  match_id    bigint not null references public.matches(id) on delete cascade,
  user_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind        text not null check (kind in ('rain','dry','watering','drying','queues','other')),
  note        text check (note is null or char_length(note) <= 200),
  lat         double precision,   -- używane tylko do sprawdzenia "na miejscu", potem kasowane
  lng         double precision,
  on_site     boolean not null default false,
  hidden      boolean not null default false,
  created_at  timestamptz not null default now()
);

create index if not exists reports_match_idx on public.reports(match_id, created_at desc);
create index if not exists matches_starts_idx on public.matches(starts_at);

create table if not exists public.flags (
  id           bigint generated always as identity primary key,
  report_id    bigint not null references public.reports(id) on delete cascade,
  reporter_id  uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  reason       text check (reason is null or char_length(reason) <= 200),
  created_at   timestamptz not null default now(),
  unique (report_id, reporter_id)
);

create table if not exists public.blocks (
  blocker_id  uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  blocked_id  uuid not null references public.profiles(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

-- ---------- Logika raportów -------------------------------------------

-- Odległość w metrach między dwoma punktami (wzór haversine).
create or replace function public.distance_m(lat1 float8, lng1 float8, lat2 float8, lng2 float8)
returns float8 language sql immutable as $$
  select 2 * 6371000 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
  ))
$$;

-- Przed dodaniem raportu:
--  * pokój meczu jest otwarty od 12 h przed startem do 6 h po starcie,
--  * jeden kibic może dodać raport do meczu najwyżej co 2 minuty,
--  * znaczek "na miejscu" = raport wysłany do 2 km od stadionu gospodarzy,
--  * współrzędne kibica są kasowane – nie przechowujemy lokalizacji.
create or replace function public.reports_before_insert()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  s_lat   float8;
  s_lng   float8;
  m_start timestamptz;
begin
  new.user_id := auth.uid();
  new.on_site := false;
  new.hidden  := false;

  select c.stadium_lat, c.stadium_lng, m.starts_at
    into s_lat, s_lng, m_start
    from matches m
    join clubs c on c.id = m.home_club_id
   where m.id = new.match_id;

  if m_start is null then
    raise exception 'Nie ma takiego meczu.';
  end if;

  if now() < m_start - interval '12 hours' or now() > m_start + interval '6 hours' then
    raise exception 'Pokój meczu jest zamknięty. Raporty można dodawać od 12 godzin przed meczem.';
  end if;

  if exists (
    select 1 from reports r
     where r.match_id = new.match_id
       and r.user_id = new.user_id
       and r.created_at > now() - interval '2 minutes'
  ) then
    raise exception 'Odczekaj chwilę przed kolejnym raportem.';
  end if;

  if new.lat is not null and new.lng is not null and s_lat is not null and s_lng is not null
     and distance_m(new.lat, new.lng, s_lat, s_lng) <= 2000 then
    new.on_site := true;
  end if;

  new.lat := null;
  new.lng := null;
  return new;
end $$;

drop trigger if exists reports_before_insert on public.reports;
create trigger reports_before_insert
  before insert on public.reports
  for each row execute function public.reports_before_insert();

-- Raport z 3 zgłoszeniami od różnych kibiców jest automatycznie ukrywany.
create or replace function public.flags_after_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from flags where report_id = new.report_id) >= 3 then
    update reports set hidden = true where id = new.report_id;
  end if;
  return new;
end $$;

drop trigger if exists flags_after_insert on public.flags;
create trigger flags_after_insert
  after insert on public.flags
  for each row execute function public.flags_after_insert();

-- ---------- Uprawnienia (Row Level Security) ---------------------------

alter table public.clubs    enable row level security;
alter table public.matches  enable row level security;
alter table public.profiles enable row level security;
alter table public.reports  enable row level security;
alter table public.flags    enable row level security;
alter table public.blocks   enable row level security;

grant select on public.clubs, public.matches to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, delete on public.reports to authenticated;
grant insert on public.flags to authenticated;
grant select, insert, delete on public.blocks to authenticated;

-- Kluby i mecze: czytają wszyscy zalogowani, dodajesz je w panelu Supabase.
drop policy if exists "clubs read" on public.clubs;
create policy "clubs read" on public.clubs for select to authenticated using (true);

drop policy if exists "matches read" on public.matches;
create policy "matches read" on public.matches for select to authenticated using (true);

-- Profile: nicki widzą wszyscy, każdy zmienia tylko swój.
drop policy if exists "profiles read" on public.profiles;
create policy "profiles read" on public.profiles for select to authenticated using (true);

drop policy if exists "profiles insert own" on public.profiles;
create policy "profiles insert own" on public.profiles for insert to authenticated
  with check (id = auth.uid());

drop policy if exists "profiles update own" on public.profiles;
create policy "profiles update own" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Raporty: widać nieukryte i nie od zablokowanych osób; usuwasz tylko swoje.
drop policy if exists "reports read" on public.reports;
create policy "reports read" on public.reports for select to authenticated
  using (
    hidden = false
    and not exists (
      select 1 from public.blocks b
       where b.blocker_id = auth.uid() and b.blocked_id = reports.user_id
    )
  );

drop policy if exists "reports insert" on public.reports;
create policy "reports insert" on public.reports for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists "reports delete own" on public.reports;
create policy "reports delete own" on public.reports for delete to authenticated
  using (user_id = auth.uid());

-- Zgłoszenia: każdy może zgłosić raport, nikt poza Tobą (w panelu) ich nie czyta.
drop policy if exists "flags insert" on public.flags;
create policy "flags insert" on public.flags for insert to authenticated
  with check (reporter_id = auth.uid());

-- Blokady: każdy widzi i zmienia tylko swoje.
drop policy if exists "blocks own read" on public.blocks;
create policy "blocks own read" on public.blocks for select to authenticated
  using (blocker_id = auth.uid());

drop policy if exists "blocks own insert" on public.blocks;
create policy "blocks own insert" on public.blocks for insert to authenticated
  with check (blocker_id = auth.uid());

drop policy if exists "blocks own delete" on public.blocks;
create policy "blocks own delete" on public.blocks for delete to authenticated
  using (blocker_id = auth.uid());

-- ---------- Raporty na żywo -------------------------------------------

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'reports'
  ) then
    alter publication supabase_realtime add table public.reports;
  end if;
end $$;
