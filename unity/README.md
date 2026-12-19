# LamboCoin – wersja Unity (Unity 6.3 LTS, URP)

Nowa wersja gry napisana od zera w Unity. Gra w pionie (telefon), cała zbudowana w kodzie:
scena `Assets/Scenes/Main.unity` jest pusta, a `Game.cs` sam tworzy świat, garaż i interfejs.

## Jak otworzyć
1. Zainstaluj Unity Hub i edytor **6000.3.31f1** (z modułem Android Build Support).
2. W Unity Hub: *Add project from disk* → folder `unity/`.
3. Przy pierwszym otwarciu skrypt `LamboBuild` sam wygeneruje materiały w `Assets/Resources/Generated`.
4. Play w edytorze: sterowanie strzałkami / WASD / spacją albo myszką (przeciągnięcie = gest).
5. APK: menu **LamboCoin → Zbuduj APK**.

## Build w GitHub Actions
Workflow `.github/workflows/build-unity.yml` (GameCI) potrzebuje sekretów repozytorium:
`UNITY_LICENSE` (cała zawartość pliku `Unity_lic.ulf`), `UNITY_EMAIL`, `UNITY_PASSWORD`.
Bezpośrednie linki do APK:
- main: `https://github.com/paweltoja75/LamboCoin/releases/download/unity-latest/LamboCoin-Unity.apk`
- PR N: `https://github.com/paweltoja75/LamboCoin/releases/download/unity-pr-N/LamboCoin-Unity.apk`

## Struktura kodu (`Assets/Scripts`)
| Plik | Co robi |
|---|---|
| `Game.cs` | start gry, kamera, słońce, post-processing (bloom, ACES), przełączanie garaż ↔ jazda ↔ koniec |
| `Core/Save.cs`, `Core/Catalog.cs` | zapis, ekonomia, tuning (lakier, felgi, przód, maska, tył, wydech, lampy, spoiler, naklejki), auta, ulepszenia |
| `Core/ModelLib.cs` | modele z Blendera (`Resources/Models/*.bytes`, format z `tools/unity/convert_models.py`) |
| `Core/Mats.cs`, `Core/Proc.cs` | materiały URP, proceduralne siatki i tekstury |
| `Core/Sfx.cs`, `Core/Swipe.cs` | dźwięk (silnik z biegami, płomienie przy zmianie biegu), gesty |
| `Game/World.cs` | autostrada, zakręty (wizualne zgięcie drogi), miasto, pora dnia, odbicia |
| `Game/Traffic.cs` | ruch: auta z własną prędkością, migacze i zmiany pasów, korki, tiry, lawety |
| `Game/Run.cs` | przejazd: lawety (zawsze do wjechania), dachy tirów, czas w powietrzu (x2…x30 co 5 s), mnożnik stylu monet, drift, latająca Tesla z dronami i ptakami, power-upy |
| `Game/CarVisual.cs` | auto gracza + części tuningu, płomienie z wydechu, neon, koła |
| `Game/Garage.cs` | showroom: obrotnica, neony, reflektor, kamera pokazuje tuningowaną część |
| `UI/*` | ekran startowy-garaż, HUD, koniec przejazdu |

## Zasoby
- Modele: `python3 tools/unity/convert_models.py` (z `assets/**/*.glb` tworzonych przez `tools/blender/*.py`).
- Dźwięki i muzyka: `python3 tools/unity/make_audio.py` (sama synteza, bez cudzych nagrań).
- Czcionki: Russo One i Chakra Petch (SIL OFL 1.1).
