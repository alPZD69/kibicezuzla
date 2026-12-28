-- Przykład dodawania klubów i meczów (opcjonalnie – to samo zrobisz w Table Editor).
-- Współrzędne stadionu: w Google Maps kliknij prawym przyciskiem na środek stadionu
-- i skopiuj dwie liczby (szerokość, długość). Bez nich znaczek "na miejscu" nie działa.
-- Zamień wartości w nawiasach ostrych i usuń "--" na początku linii.

-- insert into public.clubs (name, city, stadium_name, stadium_lat, stadium_lng) values
--   ('<Nazwa klubu A>', '<Miasto A>', '<Stadion A>', <szerokość>, <długość>),
--   ('<Nazwa klubu B>', '<Miasto B>', '<Stadion B>', <szerokość>, <długość>);

-- Mecz: id klubów sprawdzisz w tabeli clubs. Godzina w czasie polskim:
-- insert into public.matches (home_club_id, away_club_id, starts_at, league) values
--   (1, 2, '2027-04-11 19:15 Europe/Warsaw', 'Ekstraliga');

-- Mecz testowy, żeby sprawdzić pokój meczu od razu (startuje za godzinę):
-- insert into public.matches (home_club_id, away_club_id, starts_at, league) values
--   (1, 2, now() + interval '1 hour', 'Test');
