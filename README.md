# Karmienie psa: instrukcja uruchomienia

Wszystko jest na darmowych planach, bez podawania karty. Zajmie ok. 20–30 minut.

**Co jest w folderze:**

| Folder / plik | Co to jest | Gdzie trafia |
|---|---|---|
| `docs/` | Sama apka (strona + ikony + obsługa powiadomień) | GitHub |
| `supabase/1_baza.sql` | Tabele i funkcje bazy | Supabase → SQL Editor |
| `supabase/functions/remind/index.ts` | Funkcja, która wysyła pushe | Supabase → Edge Functions |
| `NIE_PUBLIKUJ/sekrety.txt` | Tajne klucze do powiadomień | Supabase → Secrets |
| `NIE_PUBLIKUJ/2_harmonogram.sql` | Sprawdzanie co 5 minut | Supabase → SQL Editor |

> Folderu `NIE_PUBLIKUJ` **nigdy** nie wrzucaj na GitHuba.

---

## Krok 1. Projekt w Supabase

1. Na **supabase.com** kliknij **New project**. Nazwa: np. `karmienie`. Region: **Central EU (Frankfurt)**. Hasło do bazy wygeneruj i zapisz (nie będzie potrzebne w apce).
2. Poczekaj, aż projekt się utworzy (ok. 2 minuty).
3. Wejdź w **Project Settings → Data API** (albo **API**) i zanotuj:
   - **Project URL**, np. `https://abcdefgh.supabase.co`. Część `abcdefgh` to identyfikator projektu.
   - **Publishable key** (`sb_publishable_…`), a jeśli go nie ma, to **anon public key** (`eyJ…`). Ten klucz może być publiczny.

## Krok 2. Baza danych

1. W Supabase otwórz **SQL Editor → New query**.
2. Wklej całą zawartość pliku `supabase/1_baza.sql` i kliknij **Run**. Powinno być „Success”.
   Jeśli Supabase zapyta o potwierdzenie („destructive operation”), potwierdź: plik na początku czyści poprzednią wersję tabel apki.

## Krok 2a. Logowanie (konta domowników)

1. Otwórz **Authentication → Sign In / Providers** (albo **Providers**) → **Email**.
2. Upewnij się, że **Email** jest włączony, i **wyłącz „Confirm email”**. Zapisz.
   Dzięki temu konto działa od razu po rejestracji. Darmowy Supabase wysyła tylko kilka maili na godzinę, więc potwierdzanie maili by przeszkadzało.

## Krok 3. Funkcja wysyłająca powiadomienia

1. Otwórz **Edge Functions → Secrets** (albo **Project Settings → Edge Functions → Secrets**) i dodaj 4 sekrety z pliku `NIE_PUBLIKUJ/sekrety.txt`:
   `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`, `CRON_SECRET` (nazwa po lewej od `=`, wartość po prawej).
2. Otwórz **Edge Functions → Deploy a new function → Via Editor**.
3. Nazwa funkcji: **`remind`** (dokładnie tak).
4. Usuń przykładowy kod, wklej całą zawartość `supabase/functions/remind/index.ts` i kliknij **Deploy**.
5. W ustawieniach tej funkcji (**Details**) **wyłącz „Enforce JWT verification” / „Verify JWT”** i zapisz. Funkcję i tak chroni `CRON_SECRET`.

## Krok 4. Sprawdzanie co 5 minut

1. Otwórz plik `NIE_PUBLIKUJ/2_harmonogram.sql` i zamień `TWOJ-PROJEKT` na identyfikator projektu z kroku 1.
2. W Supabase: **SQL Editor → New query**, wklej plik, kliknij **Run**.

## Krok 5. Połączenie apki z bazą

Otwórz `docs/config.js` w Notatniku i wpisz swój **Project URL** i **klucz** z kroku 1 (zostaw cudzysłowy). Zapisz.

## Krok 6. Apka w internecie (GitHub Pages)

1. Na **github.com** kliknij **+ → New repository**. Nazwa: `karmienie-psa`. Zaznacz **Public** (darmowe GitHub Pages działa tylko dla publicznych). Kliknij **Create repository**.
2. Kliknij link **uploading an existing file**. Przeciągnij **zawartość** folderu `docs` (pliki, nie sam folder). Kliknij **Commit changes**.
3. Otwórz **Settings → Pages**. W **Source** wybierz **Deploy from a branch**, gałąź **main**, folder **/ (root)**. Kliknij **Save**.
4. Po 1–2 minutach apka będzie pod adresem `https://TWOJ-LOGIN.github.io/karmienie-psa/`.
5. Wróć do Supabase: **Authentication → URL Configuration**. W **Site URL** wpisz adres apki z punktu 4 (i dodaj go też w **Redirect URLs**). Zapisz. To potrzebne do linków „Nie pamiętam hasła”.

Publiczne repozytorium jest w porządku: w kodzie nie ma żadnych tajemnic. Dane Waszego domu widzą tylko zalogowani domownicy.

## Krok 7. Pierwsze uruchomienie

1. Otwórz adres apki, kliknij **Zakładam konto**, wpisz swoje imię, e-mail i hasło.
2. Kliknij **Zakładam nowy dom**. Otworzą się ustawienia: wpisz imię psa, posiłki i porcje i kliknij **Zapisz**. **Przypomnienia działają dopiero po zapisaniu ustawień.**
3. Domowników bez telefonu (np. dzieci) możesz dodać w ustawieniach przyciskiem **Dodaj osobę**. Ktoś może też później „przejąć” taką osobę, rejestrując się i wybierając ją przy dołączaniu.
4. W ustawieniach w **Zaproś domowników** skopiuj link i wyślij go domownikom (SMS, Messenger, WhatsApp).

## Krok 8. Instalacja na telefonach (każdy domownik)

**Android (Chrome):**
1. Otwórz link zaproszenia w Chrome.
2. Menu ⋮ → **Zainstaluj aplikację** (albo **Dodaj do ekranu głównego**).
3. Otwórz apkę z ikonki, kliknij **Zakładam konto** (albo **Mam konto**) i dołącz do domu. Przy dołączaniu wybierz, kim jesteś: jedną z osób bez konta albo „Nowa osoba”.
4. Kliknij **Włącz powiadomienia** → **Zezwól**.
5. Kliknij **Wyślij próbne**: powiadomienie powinno przyjść w kilka sekund.

**iPhone (iOS 16.4 lub nowszy):**
1. Otwórz link zaproszenia w **Safari** (nie w Chrome, nie w Messengerze).
2. **Udostępnij** (kwadrat ze strzałką) → **Do ekranu początkowego** → **Dodaj**.
3. Otwórz apkę **z ikonki na ekranie** i dopiero tam załóż konto albo się zaloguj. iPhone trzyma apkę z ekranu osobno od Safari, więc logowanie w Safari się nie liczy.
4. Przy dołączaniu wklej link zaproszenia (jeśli nie wpisał się sam) i wybierz, kim jesteś.
5. Kliknij **Włącz powiadomienia** → **Zezwól**. Potem **Wyślij próbne**.

Każdy loguje się tylko raz: apka pamięta logowanie, dopóki ktoś nie kliknie **Wyloguj się** w ustawieniach.

## Jak działają przypomnienia

- Co 5 minut Supabase sprawdza, czy od pory posiłku minęło tyle minut, ile ustawiliście (domyślnie 60), a nikt nie nakarmił psa.
- Jeśli tak, wysyła **jedno** powiadomienie „Nakarm psa!” na wszystkie telefony z włączonymi powiadomieniami, poza osobami, które kliknęły **Nie ma mnie w domu**.
- Kliknięcie w powiadomienie otwiera apkę. Jeśli ktoś w międzyczasie nakarmił psa, zobaczysz „Pies jest już nakarmiony”. Jeśli nie, zobaczysz duży alarm z przyciskami **OK, karmię** i **Nie ma mnie w domu**.
- Gdy alarm wypada ponad 3 godziny po terminie (np. po zmianie godzin w ustawieniach), powiadomienie nie jest już wysyłane.

## Gdy coś nie działa

- **„Apka nie jest jeszcze połączona z bazą”**: sprawdź `config.js` (krok 5) i wrzuć go ponownie na GitHuba.
- **Próbne powiadomienie nie przychodzi**: sprawdź sekrety (krok 3), czy funkcja nazywa się `remind` i czy JWT jest wyłączone. Logi są w Supabase: **Edge Functions → remind → Logs**.
- **Przypomnienia nie przychodzą, a próbne tak**: sprawdź krok 4 i czy ustawienia w apce zostały zapisane. W Supabase: **Integrations → Cron → Jobs** (albo SQL: `select * from cron.job_run_details order by start_time desc limit 5;`).
- **Ktoś zapomniał hasła**: na ekranie logowania wpisz e-mail i kliknij **Nie pamiętam hasła**. Link z maila otwórz na telefonie. (Na iPhonie link otworzy się w Safari: tam ustaw nowe hasło, a potem zaloguj się nim w apce z ikonki.)
- **Supabase uśpił projekt** (po 7 dniach bez używania apki): wejdź na supabase.com i kliknij **Restore project**.
