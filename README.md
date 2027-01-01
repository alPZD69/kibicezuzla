# Kibice Żużla – wersja 1.0

Aplikacja społecznościowa dla kibiców żużla (Flutter + Supabase).

**Co działa w tej wersji:**

- zakładanie konta (e-mail i hasło), nick i ulubiony klub
- lista nadchodzących meczów, mecze Twojego klubu na górze
- pokój meczu: raporty kibiców na żywo (pada, sucho, tor polewany, osuszanie, kolejki, inne + komentarz)
- znaczek „na miejscu” dla raportów wysłanych do 2 km od stadionu gospodarzy (lokalizacja nie jest zapisywana)
- pokój otwarty od 12 h przed meczem do 6 h po nim, jeden raport na 2 minuty na osobę
- zgłaszanie raportów (3 zgłoszenia = raport znika) i blokowanie kibiców

- **odznaki:** meldowanie w pokoju meczu (do 1 km od stadionu, od 3 h przed meczem do 4 h po starcie), 8 odznak przyznawanych automatycznie i ekran „Moje odznaki” ze statystykami

Oceny stadionów, wyjazdy i powiadomienia push to kolejne kroki.

---

## Krok 1. Supabase (baza danych)

1. Załóż darmowe konto na **supabase.com** i utwórz projekt (region: Frankfurt lub inny w Europie).
2. Wejdź w **SQL Editor → New query**, wklej całą zawartość pliku `supabase/schema.sql` i kliknij **Run**.
3. Wejdź w **Authentication → Sign In / Providers → Email** i na czas testów **wyłącz „Confirm email”**. Inaczej każdy nowy kibic musi kliknąć link w mailu, który na razie prowadzi do pustej strony (konto i tak się potwierdza).
4. Dodaj kluby w **Table Editor → clubs** (Insert row): nazwa, miasto, nazwa stadionu i współrzędne stadionu.
   Współrzędne: w Google Maps kliknij prawym przyciskiem na środek stadionu i kliknij liczby na górze menu – skopiują się. Pierwsza to `stadium_lat`, druga `stadium_lng`.
5. Dodaj mecze w **Table Editor → matches**: id gospodarza, id gości, data i godzina (`starts_at`), liga.
   Do testu dodaj mecz z godziną za 1–2 godziny – wtedy pokój jest otwarty od razu. Przykłady SQL są w `supabase/przyklad_dane.sql`.
6. Wejdź w **Project Settings → API** (lub **API Keys**) i skopiuj:
   - **Project URL** (np. `https://abcd1234.supabase.co`)
   - klucz **anon public** (albo **publishable**, jeśli projekt pokazuje nowe klucze).
   Nigdy nie używaj klucza `service_role` / `secret` w aplikacji.

7. Odznaki: w **SQL Editor** uruchom też plik `supabase/02_odznaki.sql` (po `schema.sql`).

## Krok 2. GitHub (budowanie APK)

1. Utwórz nowe repozytorium na GitHubie i wgraj **całą zawartość** tego folderu, razem z ukrytym folderem `.github`.
   Jeśli wgrywasz przez przeglądarkę i folder `.github` się nie wgrał, utwórz plik ręcznie: **Add file → Create new file**, nazwa `.github/workflows/build-apk.yml`, i wklej treść z paczki.
2. W repozytorium wejdź w **Settings → Secrets and variables → Actions → New repository secret** i dodaj dwa sekrety:
   - `SUPABASE_URL` – Project URL z kroku 1.6
   - `SUPABASE_ANON_KEY` – klucz anon/publishable z kroku 1.6
3. Wejdź w zakładkę **Actions** → **Zbuduj APK** → **Run workflow**. Budowanie trwa ok. 5–10 minut.
4. Po zakończeniu kliknij ukończone zadanie i na dole pobierz **kibice-zuzla-apk**. W środku jest `app-release.apk` – zainstaluj go na telefonie (Android zapyta o zgodę na instalację z nieznanego źródła).

Każde wgranie zmian na gałąź `main` buduje nowe APK automatycznie.

**Uwaga:** na razie APK jest podpisane kluczem testowym tworzonym przy każdym budowaniu. Przy instalacji nowej wersji może być trzeba najpierw odinstalować starą. Przed publikacją w Google Play dodamy stały klucz.

## Jak przetestować

1. Załóż konto, wybierz nick i klub.
2. Otwórz mecz testowy (z plakietką „Pokój otwarty”), dodaj raport.
3. Zaloguj się drugim kontem na innym telefonie – raport pojawi się na żywo, a nowe raporty będą wpadać bez odświeżania.
4. Znaczek „na miejscu” sprawdzisz, wpisując na chwilę jako współrzędne stadionu swoją lokalizację.

## Gdy budowanie się nie uda

Otwórz nieudane zadanie w zakładce **Actions**, rozwiń czerwony krok i skopiuj końcówkę logu – na tej podstawie poprawimy kod.

## iPhone

Kod jest wspólny dla Androida i iPhone'a, ale do zbudowania wersji na iOS potrzebny jest Mac albo usługa w chmurze (np. Codemagic) i konto Apple Developer (99 USD rocznie). Zajmiemy się tym, gdy wersja na Androida będzie sprawdzona.

## Struktura

```
lib/
  main.dart                 start, logowanie → profil → ekran główny
  config.dart               dane Supabase (z sekretów) i nazwa aplikacji
  models.dart               kluby, mecze, raporty, rodzaje raportów
  format.dart               daty i "5 min temu"
  location.dart             pobieranie lokalizacji telefonu
  screens/
    auth_screen.dart        logowanie i rejestracja
    profile_screen.dart     nick i klub
    home_screen.dart        lista meczów
    match_room_screen.dart  pokój meczu, raporty, meldowanie, zgłaszanie, blokowanie
    badges_screen.dart      moje odznaki i statystyki
supabase/
  schema.sql                tabele, reguły dostępu, logika raportów
  02_odznaki.sql            meldowanie i odznaki
  przyklad_dane.sql         przykłady dodawania klubów i meczów
.github/workflows/build-apk.yml   budowanie APK na GitHubie
tool/patch_android.sh             uprawnienia i nazwa w AndroidManifest
```

Nazwę aplikacji zmienisz w `lib/config.dart` (`appName`) i w `tool/patch_android.sh`.
