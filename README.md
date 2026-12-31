# Pulse

Mała aplikacja w pasku menu macOS, która pokazuje, co dzieje się z Twoim Makiem: procesor, pamięć RAM, dysk, sieć i baterię.

![Panel Pulse z otwartą kartą procesora i kartą pamięci](docs/panel.png)

*Na obrazku są przykładowe dane.*

## Co potrafi

- **Procesor:** użycie, wykres z ostatnich dwóch minut, obciążenie każdego rdzenia i pięć najbardziej zajętych procesów.
- **Pamięć RAM:** podział taki jak w Monitorze aktywności i pięć procesów, które zajmują najwięcej.
- **Dysk, sieć i bateria:** wolne miejsce, prędkość pobierania i wysyłania, stan baterii i liczba cykli.
- **Pożeracze baterii:** aplikacje, które dzisiaj zużyły najwięcej energii procesora podczas pracy na baterii.
- **Wycieki pamięci:** ostrzeżenie, gdy aplikacja przez ponad dwie godziny zajmuje coraz więcej pamięci, z przyciskiem, który ją zamyka.
- **Wykresy:** po najechaniu myszką pokazują wartość i to, ile sekund temu była zmierzona.
- **Alerty:** powiadomienie przy długim wysokim obciążeniu procesora, braku pamięci, pełnym dysku i słabej baterii.
- **Ustawienia:** co widać w pasku menu, jak często odświeżać dane, język polski albo angielski, uruchamianie przy logowaniu.

Panel otwiera się kliknięciem w pasku menu albo skrótem <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>P</kbd> z każdej aplikacji.

## Instalacja

Potrzebujesz macOS 14 lub nowszego i Xcode 27. Pulse był sprawdzany tylko na macOS 27 i Macu z procesorem Apple.

1. Pobierz repozytorium i otwórz `Pulse.xcodeproj`.
2. Uruchom aplikację przez **Product → Run** (<kbd>⌘</kbd> <kbd>R</kbd>).
3. Żeby zainstalować ją na stałe, zbuduj wersję Release i przenieś `Pulse.app` do folderu Aplikacje:

```bash
xcodebuild -project Pulse.xcodeproj -scheme Pulse -configuration Release -derivedDataPath /tmp/pulse-build build
ditto /tmp/pulse-build/Build/Products/Release/Pulse.app /Applications/Pulse.app
```

## Skąd są dane

| Odczyt | Źródło | Z czym się zgadza |
|---|---|---|
| Procesor | liczniki jądra macOS dla każdego rdzenia | `top` |
| Pamięć RAM | statystyki pamięci jądra | Monitor aktywności |
| Dysk | pojemność woluminu podana przez macOS | `diskutil` |
| Sieć | 64-bitowe liczniki interfejsów Wi-Fi i Ethernet | `netstat` |
| Bateria | IOKit i `system_profiler` | `pmset` |
| Procesy | `ps` (procesor) i `top` (pamięć) | `top` |
| Energia i wzrost pamięci aplikacji | liczniki jądra dla Twoich procesów, bez procesów systemowych innych użytkowników | |

Użycie procesora przez proces liczy się tak jak w Monitorze aktywności: 100% to jeden w pełni zajęty rdzeń.

Odczyty zostają na Twoim Macu i Pulse nigdzie ich nie wysyła. Z internetem łączy się tylko po to, żeby sprawdzić na GitHubie, czy jest nowsza wersja, i ją pobrać.

## Aktualizacje

Gdy na GitHubie pojawi się nowsze wydanie, w panelu pokaże się pasek z przyciskiem **Aktualizuj**. Jedno kliknięcie pobiera plik, sprawdza go, podmienia aplikację i uruchamia ją ponownie.

## Testy

**Product → Test** (<kbd>⌘</kbd> <kbd>U</kbd>) sprawdza obliczenia odczytów, zapis liczb i reguły alertów.

## Licencja

Pulse możesz za darmo pobierać i używać. Kopiowanie, przerabianie i dalsze udostępnianie wymaga zgody autora. Szczegóły są w pliku [LICENSE](LICENSE).
