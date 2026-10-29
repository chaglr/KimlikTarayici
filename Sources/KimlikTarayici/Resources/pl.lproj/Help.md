# Beam Scan – Pomoc

Beam Scan skanuje dowody osobiste, paszporty, stare zdjęcia i dokumenty wielostronicowe za pomocą skanera AirScan (eSCL) w sieci. Automatycznie wykrywa i prostuje karty, a następnie zapisuje je lub drukuje w rzeczywistym rozmiarze jako PDF A4. Wszystko odbywa się na Macu; żadne dane nie są wysyłane na zewnątrz.

## Pierwsze kroki

- Mac i skaner muszą być w tej samej sieci. Większość modeli sieciowych firm Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh i Lexmark obsługuje AirScan.
- Przy pierwszym uruchomieniu macOS prosi o dostęp do **Sieci lokalnej**. Wybierz **Pozwól**. Dostęp możesz włączyć później w Ustawieniach systemowych › Prywatność i ochrona › Sieć lokalna.
- Skaner jest wykrywany automatycznie, a jego nazwa i stan pojawiają się w lewym górnym rogu. Jeśli nie zostanie znaleziony, użyj **Według adresu IP…** w Ustawieniach › Skaner › Urządzenie. Jeśli nie podasz portu, sprawdzane są typowe porty (80, 443, 8080). Aby połączenie było szyfrowane, dodaj `https://` na początku adresu.

### Na iPhonie

- Gdy pojawi się prośba, zezwól na dostęp do **Sieci lokalnej**. Dostęp możesz włączyć później w Ustawieniach › Prywatność i ochrona › Sieć lokalna.
- **Ustawienia** i **Pomoc Beam Scan** znajdują się w menu **Więcej** w prawym górnym rogu, razem z **Udostępnij…**. Język aplikacji wybierasz w aplikacji Ustawienia, na stronie Beam Scan.
- Zmieniaj typ kartami u góry albo przesuwając palcem przez środek ekranu. Skróty klawiszowe w tej pomocy dotyczą Maca.
- Rozpoznawanie i tworzenie plików PDF odbywa się na iPhonie. Jeśli opuścisz aplikację podczas skanowania, skanowanie zostanie anulowane; po powrocie zeskanuj ponownie.

### Skaner demonstracyjny

Nie masz pod ręką skanera? Wybierz **Skaner demonstracyjny** jako urządzenie w panelu skanera. Zwraca przykładowe karty wbudowane w aplikację, dzięki czemu każdy krok można wypróbować bez sprzętu. Jeśli po około dziesięciu sekundach nie zostanie znaleziony żaden skaner, w panelu skanera i na pustym ekranie pojawi się **Wypróbuj skaner demonstracyjny**.

## Tryby skanowania

Wybierz tryb na górnym pasku lub w menu **Skanowanie**.

### Jedna (⌘1)

Skanuje karty pojedynczo, prowadząc krok po kroku.

1. Połóż kartę na szybie, 3–5 mm od krawędzi.
2. Kliknij **Skanuj następną** (⌘T). Szybki podgląd najpierw lokalizuje kartę, a następnie skanowany jest tylko jej obszar w wybranej rozdzielczości.
3. Jeśli karta ma tył, odwróć ją i ponownie naciśnij ⌘T.
4. Dodaj kolejną kartę przyciskiem **Nowa karta** (⌘N).

Jeśli na szybie zostanie wykrytych kilka kart, aplikacja proponuje tryb **Wiele**.

### Wiele (⌘2)

Skanuje kilka kart w jednym przebiegu.

1. Połóż karty na szybie w odstępach co najmniej 1 cm i kliknij **Skanuj przody**.
2. Odwróć karty mające tył, nie zmieniając ich położenia, i kliknij **Skanuj tyły**. Tyły są dopasowywane do przodów na podstawie położenia na szybie.
3. Wybierz sposób zapisu: **Jeden PDF** (wszystkie karty na stronach A4) lub **Osobne strony** (osobny plik dla każdej karty). Możesz później zmienić wybór przyciskiem **Jak zachować?**.

### Zdjęcia (⌘3)

Do archiwizowania starych zdjęć w najwyższej rozdzielczości (1200 dpi na tym skanerze).

1. Połóż jedno lub kilka zdjęć na szybie, pozostawiając między nimi odstępy.
2. Kliknij **Skanuj zdjęcia**. Każde zdjęcie jest wykrywane w podglądzie, a następnie skanowane osobno, w kolorze i w trybie zdjęć.
3. Zdjęcia są automatycznie prostowane i kadrowane. W razie potrzeby możesz obrócić je o 90° lub usunąć z listy.
4. Wybierz folder przyciskiem **Zachowaj zdjęcia…**. Każde zdjęcie jest zapisywane w pełnej rozdzielczości jako JPEG (jakość 95%) lub TIFF pod nazwą `Photo_data_n`. Istniejące pliki w folderze nie są nadpisywane.

Jeśli nie zostanie znalezione żadne zdjęcie, cała szyba jest skanowana w rozdzielczości 600 dpi. Skanowanie w wysokiej rozdzielczości może potrwać kilka minut.

### Dokumenty (⌘4)

Skanuje wielostronicowe dokumenty A4 na skanerach z automatycznym podajnikiem dokumentów (ADF).

1. Włóż papier do podajnika stroną do zeskanowania skierowaną w górę i kliknij **Skanuj dokumenty**.
2. Możesz zmieniać kolejność stron, obracać je lub usuwać. **Dodaj strony** rozpoczyna kolejny przebieg podajnika, a **Skanuj stronę z szyby** dodaje jedną stronę z szyby.
3. **Zapisz PDF** łączy wszystkie strony w rzeczywistym rozmiarze w jeden PDF.

Aplikacja informuje o pustym podajniku, zacięciu papieru lub otwartej pokrywie podajnika. Nie wkładaj kart identyfikacyjnych do podajnika; skanuj je na szybie.

## Karty i kadrowanie

- Karty są automatycznie prostowane, nawet jeśli leżą lekko ukośnie. Jeśli są odwrócone do góry nogami, aplikacja obraca je na podstawie tekstu.
- Lista po lewej pokazuje nazwę, typ dokumentu i zeskanowane strony każdej karty. Kliknij kartę prawym przyciskiem, aby zmienić jej typ lub ją usunąć.
- Użyj ⌘+ / ⌘−, aby przybliżyć lub oddalić obraz, oraz ⌘0, aby go dopasować lub wyświetlić w rzeczywistym rozmiarze.
- Aby kadrować ręcznie, przytrzymaj ⌥ i przeciągnij po karcie. Obszar kadrowania można też dostosować klawiaturą i za pomocą VoiceOver. Return stosuje kadrowanie, Escape je anuluje. Ręcznie wykadrowany obszar jest traktowany jako sama karta i na jego podstawie obliczany jest rozmiar wydruku.
- **Obróć** pozwala obracać każdą stronę osobno o 90°.
- Zsuń lub rozsuń palce albo przewijaj z wciśniętym ⌘, aby zmienić powiększenie; kliknij dwukrotnie, aby powiększyć.

## Rozpoznawanie dokumentów (Apple Intelligence)

Aplikacja rozpoznaje każdą kartę na Macu; nic nie jest wysyłane na zewnątrz.

- Odczytuje strefy odczytu maszynowego (MRZ) z paszportów, dowodów osobistych i kart pobytu. Obsługuje formaty TD1, TD2 i TD3 oraz długie numery dokumentów. Weryfikuje cyfry kontrolne.
- Jeśli nie ma MRZ (na przykład na prawie jazdy), model językowy na urządzeniu szacuje typ dokumentu i kraj, gdy Apple Intelligence jest włączone.
- Obok każdej karty pojawia się typ dokumentu, a przy zapisie proponowana jest nazwa pliku, np. **Personalausweis_DE_2026-10-09**. Możesz ją zmienić w oknie zapisu.
- Przy skanowaniu wielu kart pojawia się ostrzeżenie, jeśli tył zostanie rozpoznany jako inny typ dokumentu niż przód.
- Rozpoznany tekst nie jest przechowywany. W pamięci pozostają tylko typ dokumentu i kraj, dopóki aplikacja jest otwarta.

## Apple Intelligence

W Ustawieniach › **Inteligencja** wiersz dostępności pokazuje, czy Apple Intelligence jest gotowe, wyłączone w Ustawieniach systemowych, niedostępne na tym Macu lub czy model nadal się pobiera. Gdy jest wyłączone, **Otwórz Ustawienia systemowe** otwiera ustawienia systemowe.

- **Rozpoznawaj dokumenty:** Rozpoznaje typy dokumentów i sprawdza sparowane strony za pomocą OCR i reguł na urządzeniu. Wyłączenie zatrzymuje też używanie modelu, sugestie nazw, automatyczne szablony i ostrzeżenia o wygaśnięciu.
- **Używaj Apple Intelligence:** Najpierw sprawdza reguły MRZ i tytułów dokumentów, a modelu na urządzeniu używa tylko wtedy, gdy reguły nie rozpoznają typu, z limitem 4 sekund. Ten przełącznik jest nieaktywny, gdy rozpoznawanie jest wyłączone.
- **Sugeruj nazwy plików:** Proponuje nazwy plików na podstawie rozpoznanego typu za pomocą reguł na urządzeniu.
- **Automatycznie wybieraj szablony:** Ustawia pasujący szablon za pomocą reguł na urządzeniu, dopóki samodzielnie nie wybierzesz innego.
- **Ostrzegaj o wygasłych dokumentach:** Sprawdza datę ważności w MRZ za pomocą reguł na urządzeniu i ostrzega, jeśli dokument utracił ważność.

Wszystkie pięć przełączników jest domyślnie włączonych. Wszystko pozostaje na tym Macu; rozpoznany tekst nigdy nie jest zapisywany.

## Ustawienia strony i zapisu

Panel po prawej (⌥⌘I) pokazuje podgląd A4 i ustawienia wyjściowe.

- **Układ:** Automatycznie (wg rozmiaru), Jedna pod drugą (dwie kolumny) lub Obok siebie (tył po prawej). Układ pionowy mieści cztery karty z przodem i tyłem na jednej stronie A4.
- **Rozmiar:** Rzeczywisty rozmiar (skan) lub Karta ID (85,6 mm). Druga opcja zawsze drukuje kartę w jej oficjalnym rozmiarze.
- **Nadmiarowe karty:** Przejdź na następną stronę lub Pomniejsz (jedna strona).
- **Plik:** Limit rozmiaru PDF: 1, 2 lub 5 MB albo Bez limitu (najwyższa jakość). Przydatne do e-maili i formularzy internetowych.
- **Zapisz jako PDF…** (⌘S) i **Drukuj…** (⌘P) zawsze używają skali 100%. Wydrukowana karta powinna mieć długość 85,6 mm.

## Ustawienia (⌘,)

- **Ogólne:** Język aplikacji (turecki, angielski, niemiecki, francuski, hiszpański, włoski, niderlandzki, polski). Zmiana zaczyna obowiązywać po ponownym uruchomieniu.
- **Skaner:**
  - Wybór urządzenia i adres IP.
  - Rozdzielczość i kolor.
  - **Tryb skanowania:** Automatycznie, Zdjęcie lub Tekst i grafika. Tryb zdjęć najlepiej zachowuje oryginalny wygląd portretu i kolorów.
  - **Jasność** i **Kontrast**, jeśli skaner je obsługuje, oraz przycisk resetowania.
- **Wynik:** Opisane powyżej ustawienia strony i pliku.
- **Szablony:** Wbudowane typy dokumentów (Personalausweis, Reisepass, Führerschein, Aufenthaltstitel, Gesundheitskarte, Schwerbehindertenausweis) i własne szablony. Szablon określa, czy dokument ma tył. Usunięcie własnego szablonu wymaga potwierdzenia.

## Stan skanera

Górny pasek pokazuje stan skanera: Gotowe, Zajęty, Nieosiągalny lub Problem. Kliknij stan, aby zobaczyć szczegóły.

- Poziomy tuszu lub tonera.
- Stan uśpienia. Uśpiony skaner budzi się po rozpoczęciu skanowania.
- Sytuacje wymagające uwagi: mało tuszu, brak wkładu, brak lub zacięcie papieru, otwarta pokrywa podajnika i podobne problemy.
- Ustawienia zasilania drukarek HP. Aplikacja pokazuje, czy drukarka wyłącza się po okresie bezczynności. Ustaw Auto-Off na **Never** na stronie ustawień drukarki, aby skaner był zawsze osiągalny.
- Przycisk **Otwórz stronę WWW** otwiera stronę ustawień skanera.

Jeśli zapisany skaner jest uśpiony lub wyłączony, pozostaje na liście jako **Zapisany skaner (offline)**. Aplikacja łączy się automatycznie, gdy zostanie ponownie włączony. Gdy skaner znów jest gotowy po co najmniej 30 sekundach nieosiągalności, aplikacja informuje o tym w wierszu stanu, a jeśli działa w tle — także powiadomieniem macOS.

## Skróty klawiszowe

| Skrót | Działanie |
|---|---|
| ⌘T | Rozpocznij następne skanowanie |
| ⌘. | Anuluj skanowanie |
| ⌘N | Nowa karta |
| ⌘S | Zapisz jako PDF |
| ⌘P | Drukuj |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Jedna / Wiele / Zdjęcia / Dokumenty |
| ⌥⌘I | Pokaż/ukryj panel podglądu |
| ⌘+ / ⌘− / ⌘0 | Przybliż / Oddal / Dopasuj |
| ⌘, | Ustawienia |

## Prywatność i bezpieczeństwo

- Skanowanie, rozpoznawanie i tworzenie PDF odbywają się w całości na Macu. Aplikacja nie wysyła danych do internetu.
- Pliki tymczasowe są przechowywane w folderze przeznaczonym dla aplikacji i automatycznie usuwane.
- Przed użyciem adres zapisanego skanera jest weryfikowany na podstawie tożsamości urządzenia (UUID i modelu). Inne urządzenie w sieci nie może zająć jego miejsca.
- W przypadku skanerów z szyfrowaniem (HTTPS) certyfikat jest zapisywany przy pierwszym połączeniu. Jeśli później się zmieni, połączenie zostanie odrzucone.

## Rozwiązywanie problemów

- **"Nieosiągalny":** Skaner może być wyłączony lub uśpiony (naciśnij przycisk zasilania) albo mogło zostać zerwane połączenie Wi-Fi. Sprawdź, czy dostęp do sieci lokalnej jest włączony.
- **Nie znaleziono karty:** Połóż kartę 3–5 mm od krawędzi i zamknij pokrywę. Ciemne brzegi podglądu wskazują na otwartą pokrywę.
- **Karta dotyka krawędzi szyby:** Przesuń ją nieco do środka i zeskanuj ponownie, inaczej jej brzeg może zostać ucięty.
- **Nieprawidłowy rozmiar wydruku karty:** W oknie drukowania upewnij się, że skala wynosi 100%, a opcja „Dopasuj do strony” jest wyłączona.
- **Skanowanie trwa długo:** Skanowanie zdjęć i skanowanie w wysokiej rozdzielczości może trwać kilka minut. Jeśli nie ma postępu, aplikacja zatrzyma skanowanie po pewnym czasie; możesz też anulować je skrótem ⌘..
- **Brak powiadomień:** Zezwól na powiadomienia w Ustawieniach systemowych › Powiadomienia › Beam Scan.
