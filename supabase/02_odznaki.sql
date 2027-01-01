-- =====================================================================
-- Kibice Żużla – meldowanie na stadionie i odznaki
-- Wklej całość w Supabase: SQL Editor -> New query -> Run.
-- Można uruchamiać wielokrotnie.
-- =====================================================================

-- ---------- Tabele ----------------------------------------------------

create table if not exists public.badges (
  code         text primary key,
  name         text not null,
  description  text not null,
  icon         text not null default 'emoji_events',
  sort         int  not null default 0
);

create table if not exists public.checkins (
  id               bigint generated always as identity primary key,
  user_id          uuid   not null references public.profiles(id) on delete cascade,
  match_id         bigint not null references public.matches(id) on delete cascade,
  stadium_club_id  bigint not null references public.clubs(id),
  is_away          boolean not null default false,  -- mecz wyjazdowy klubu kibica
  created_at       timestamptz not null default now(),
  unique (user_id, match_id)
);

create index if not exists checkins_user_idx on public.checkins(user_id);

create table if not exists public.user_badges (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  badge_code  text not null references public.badges(code) on delete cascade,
  earned_at   timestamptz not null default now(),
  primary key (user_id, badge_code)
);

-- ---------- Lista odznak (możesz zmieniać nazwy i opisy) ---------------

insert into public.badges (code, name, description, icon, sort) values
  ('first_match', 'Pierwszy mecz',       'Zamelduj się na stadionie po raz pierwszy.',       'flag',                  10),
  ('first_away',  'Pierwszy wyjazd',     'Zamelduj się na meczu wyjazdowym swojego klubu.',  'directions_bus',        20),
  ('season_5',    'Stały bywalec',       'Bądź na 5 meczach w jednym sezonie.',              'event_repeat',          30),
  ('season_10',   '10 meczów w sezonie', 'Bądź na 10 meczach w jednym sezonie.',             'local_fire_department', 40),
  ('away_5',      'Wyjazdowicz',         'Bądź na 5 meczach wyjazdowych swojego klubu.',     'route',                 50),
  ('stadiums_3',  'Turysta',             'Odwiedź 3 różne stadiony.',                        'explore',               60),
  ('stadiums_8',  'Objazd ligi',         'Odwiedź 8 różnych stadionów.',                     'map',                   70),
  ('total_25',    'Weteran trybun',      'Bądź łącznie na 25 meczach.',                      'military_tech',         80)
on conflict (code) do update
  set name = excluded.name,
      description = excluded.description,
      icon = excluded.icon,
      sort = excluded.sort;

-- ---------- Przyznawanie odznak ---------------------------------------

-- Sprawdza statystyki kibica i dopisuje odznaki, których jeszcze nie ma.
-- Zwraca tylko odznaki zdobyte w tym wywołaniu.
create or replace function public.award_badges(p_uid uuid)
returns setof public.badges
language plpgsql security definer set search_path = public as $$
declare
  c_total    int;
  c_away     int;
  c_stadiums int;
  c_season   int;
begin
  select count(*),
         count(*) filter (where is_away),
         count(distinct stadium_club_id)
    into c_total, c_away, c_stadiums
    from checkins
   where user_id = p_uid;

  select count(*)
    into c_season
    from checkins
   where user_id = p_uid
     and extract(year from created_at at time zone 'Europe/Warsaw')
       = extract(year from now() at time zone 'Europe/Warsaw');

  return query
  with earned(code) as (
    select unnest(array_remove(array[
      case when c_total    >= 1  then 'first_match' end,
      case when c_away     >= 1  then 'first_away'  end,
      case when c_season   >= 5  then 'season_5'    end,
      case when c_season   >= 10 then 'season_10'   end,
      case when c_away     >= 5  then 'away_5'      end,
      case when c_stadiums >= 3  then 'stadiums_3'  end,
      case when c_stadiums >= 8  then 'stadiums_8'  end,
      case when c_total    >= 25 then 'total_25'    end
    ], null))
  ),
  added as (
    insert into user_badges (user_id, badge_code)
    select p_uid, e.code from earned e
    on conflict do nothing
    returning badge_code
  )
  select b.* from badges b join added a on a.badge_code = b.code
   order by b.sort;
end $$;

-- ---------- Meldowanie na stadionie -----------------------------------

-- Warunki: od 3 h przed meczem do 4 h po starcie, do 1 km od stadionu
-- gospodarzy, raz na mecz. Lokalizacja nie jest zapisywana.
create or replace function public.check_in(p_match_id bigint, p_lat float8, p_lng float8)
returns setof public.badges
language plpgsql security definer set search_path = public as $$
declare
  v_uid    uuid := auth.uid();
  v_club   bigint;
  v_home   bigint;
  v_away   bigint;
  v_start  timestamptz;
  s_lat    float8;
  s_lng    float8;
  v_dist   float8;
begin
  if v_uid is null then
    raise exception 'Zaloguj się, żeby się zameldować.';
  end if;

  select club_id into v_club from profiles where id = v_uid;
  if not found then
    raise exception 'Najpierw uzupełnij profil.';
  end if;

  select m.home_club_id, m.away_club_id, m.starts_at, c.stadium_lat, c.stadium_lng
    into v_home, v_away, v_start, s_lat, s_lng
    from matches m
    join clubs c on c.id = m.home_club_id
   where m.id = p_match_id;

  if v_start is null then
    raise exception 'Nie ma takiego meczu.';
  end if;

  if now() < v_start - interval '3 hours' or now() > v_start + interval '4 hours' then
    raise exception 'Meldować się można od 3 godzin przed meczem do 4 godzin po jego rozpoczęciu.';
  end if;

  if s_lat is null or s_lng is null then
    raise exception 'Ten stadion nie ma jeszcze ustawionej lokalizacji.';
  end if;

  if p_lat is null or p_lng is null then
    raise exception 'Włącz lokalizację, żeby się zameldować.';
  end if;

  v_dist := distance_m(p_lat, p_lng, s_lat, s_lng);
  if v_dist > 1000 then
    raise exception 'Jesteś za daleko od stadionu (ok. % km). Zamelduj się na miejscu.',
      replace(round((v_dist / 1000)::numeric, 1)::text, '.', ',');
  end if;

  if exists (select 1 from checkins where user_id = v_uid and match_id = p_match_id) then
    raise exception 'Już jesteś zameldowany na tym meczu.';
  end if;

  insert into checkins (user_id, match_id, stadium_club_id, is_away)
  values (v_uid, p_match_id, v_home, v_club is not null and v_club = v_away);

  return query select * from award_badges(v_uid);
end $$;

-- ---------- Uprawnienia ------------------------------------------------

alter table public.badges      enable row level security;
alter table public.checkins    enable row level security;
alter table public.user_badges enable row level security;

grant select on public.badges, public.checkins, public.user_badges to authenticated;

drop policy if exists "badges read" on public.badges;
create policy "badges read" on public.badges for select to authenticated using (true);

drop policy if exists "checkins own read" on public.checkins;
create policy "checkins own read" on public.checkins for select to authenticated
  using (user_id = auth.uid());

drop policy if exists "user badges read" on public.user_badges;
create policy "user badges read" on public.user_badges for select to authenticated
  using (true);

-- Meldować się można tylko przez funkcję check_in; award_badges działa tylko od środka.
revoke execute on function public.award_badges(uuid) from public, anon, authenticated;
revoke execute on function public.check_in(bigint, float8, float8) from public, anon;
grant  execute on function public.check_in(bigint, float8, float8) to authenticated;
