# Launcher für ZWEITAKT: HEIMSHEIM

Eine kleine EXE (rund 2 MB) für Windows 10 und 11. Sie lädt das Spiel, hält es aktuell, repariert, verschiebt und entfernt es und startet es. Adminrechte braucht sie nicht. Beim Installieren legt sie sich selbst in den Zielordner, die Symbole auf dem Desktop und im Startmenü öffnen sie.

## Bauen (Linux oder Git-Bash)

```bash
tools/export.sh                              # Spiel exportieren nach dist/app (PCK neben der EXE, nicht eingebettet)
tools/make_installer.sh                      # baut dist/ZWEITAKT-Launcher.exe, unabhängig von der Spielversion
python3 tools/ablage.py dist/app --version=0.2.0 --launcher=dist/ZWEITAKT-Launcher.exe --aus=dist/ablage --alt=<vorige Ablage>
```

`--alt` ist freiwillig: gleiche Stücke werden dann nicht neu gepackt, und am Ende steht da, wie viel ein Update lädt. `python3 tools/ablage.py --pruefen=dist/ablage` liest alles zurück und vergleicht die Prüfsummen.

**Ändert sich etwas am Launcher, muss in `paket.json` die Zahl bei `launcher` hoch.** Nur dann holen sich installierte Launcher die neue Fassung. Mit dem Spiel hat diese Zahl nichts zu tun.

## Adressen

Sie stehen nur in `paket.json` (`basis`, `fest`, `seite`). Es gibt zwei Arten von Release:

| Release | Inhalt | |
|---|---|---|
| `zweitakt` | `manifest.json`, `ZWEITAKT-Launcher.exe` | feste Adresse, wird bei jeder Version ausgetauscht |
| `zweitakt-v<Version>` | `zweitakt-<Version>-verzeichnis.json.gz`, `…-teilN.bin` | wird nie verändert |

Nie `latest`: im selben Projekt liegen andere Programme, die sich darüber aktualisieren. Hochladen übernimmt `tools/ablegen.sh` im Arbeitsablauf.

## So werden Updates klein

`ablage.py` schneidet das Spiel in Stücke von rund 1 MB, in der `.pck` genau an den Grenzen der Dateien darin. Jedes Stück hat eine Prüfsumme und ist einzeln gepackt. Der Launcher baut die neue Fassung in `spiel.neu` aus dem, was im alten Spiel schon gleich ist, und holt nur den Rest, mit mehreren Verbindungen und HTTP-Range aus den Sammeldateien. Erst wenn alles stimmt, wird umbenannt. Geht etwas schief, bleibt das alte Spiel, wie es war. Fertige Stücke werden gemerkt: nach Abbruch, WLAN-Aussetzer oder Neustart geht es dort weiter.

## Im Zielordner

`ZWEITAKT-Launcher.exe`, `.zweitakt.json` (Beleg), `spiel/` (das Spiel, dazu `.fassung.json` und `.verzeichnis.gz`). Während des Ladens zusätzlich `spiel.neu/`, `.laden.json`, `.laden.gz`. Eigene Dateien im Spielordner und die Spielstände unter `%APPDATA%\Godot\app_userdata` rührt ein Update nicht an. Eine Installation der Version 0.1 (Spiel direkt im Ordner) räumt der Launcher beim ersten Update um.

Eigene Ablage des Launchers: `%LOCALAPPDATA%\ZWEITAKT-Launcher` (Ton, automatisch aktualisieren, letzte `manifest.json`, Protokoll, gerechnete Hintergrundbilder).

Die Einstellungen im Launcher schreiben in die `einstellungen.json` des Spiels, nur bei geschlossenem Spiel und immer nur den einen Wert. Unbekannte Einträge bleiben Zeichen für Zeichen stehen. Die Werte der Grafikstufen stehen in `setup/Einstellungen.cs` und müssen zu `STUFEN.skala` in `game/scripts/world/sky.gd` passen.

## Schalter

| Schalter | Wirkung |
|---|---|
| `/still` | ohne Fenster: installieren oder aktualisieren |
| `/ordner="C:\Spiele\Zweitakt"` | Zielordner, sonst `%LOCALAPPDATA%\Programs\ZweitaktHeimsheim` |
| `/quelle=…` | Ablage-Ordner (mit `fest/` und `version/`) oder Adresse. Geht auch über die Umgebungsvariable `ZWEITAKT_QUELLE`. Ein Ordner neben der EXE wird von selbst gefunden |
| `/reparieren` | mit `/still`: nur kaputte oder fehlende Stücke neu holen |
| `/umziehen=ORDNER` | mit `/still`: das Spiel verschieben |
| `/uninstall` | entfernen, Spielstände bleiben. Mit `/still /spielstaende` gehen auch die |
| `/ohnedesktop`, `/ohnestartmenue` | kein Symbol anlegen |
| `/starten` | Spiel danach starten |
| `/protokoll=DATEI` | Protokoll dorthin |
| `/test` | Testmodus: eigener Eintrag, eigene Symbole und eigene Ablage mit „(Test)“ |
| `/bilder=ORDNER` | zeigt alle Seiten der Reihe nach und speichert sie als PNG |

Rückgabe: 0 gut, 1 Fehler, 2 abgebrochen, 3 das Spiel läuft noch. Im Fenster: Tab und Eingabe bedienen alles, Esc geht zurück, M schaltet den Ton.

## Ausprobieren ohne echtes Spiel

```bash
python3 installer/werkzeug/testspiel.py /tmp/spiel - 60
python3 tools/ablage.py /tmp/spiel --version=9.9.1 --aus=/tmp/ablage
python3 installer/werkzeug/testserver.py /tmp/ablage 8765 --mbs=9 --abriss=14      # leitet weiter wie GitHub, bremst, reißt einmal ab
ZWEITAKT-Launcher.exe /test /quelle=http://127.0.0.1:8765
```

## Ordner

| Ordner | Inhalt |
|---|---|
| `setup/` | Oberfläche (WPF) und Kern ohne Oberfläche: `Engine.cs` (Arbeit), `Quelle.cs` (Netz und Ordner), `Paket.cs` (Verzeichnis), `Lzma.cs`, `Einstellungen.cs` |
| `test/` | `dotnet test installer/test/ZweitaktSetup.Test.csproj`, `windows.ps1` für die Probe auf echtem Windows |
| `werkzeug/` | Testspiel, Testserver (sagt auch an, wie viele Downloads gleichzeitig laufen: höchstens 6) |
| `kunst/` | erzeugt Bildschleife (Blender Cycles), Klänge, Symbol, Schriften |
| `assets/` | Ergebnis davon, wird eingebettet |

**Warum die EXE so klein ist:** Von der Bildschleife stecken nur 24 Bilder darin, dazu ein grobes Bewegungsfeld. Die 100 Bilder dazwischen rechnet der Launcher beim ersten Öffnen im Hintergrund (`Zwischenbild.cs`). Die Klänge packt ein eigener kleiner Kompressor (`kunst/klang.py`, `Klangdatei.cs`), die Schriften enthalten nur die Zeichen, die vorkommen (`kunst/schrift.py`: bei neuen Sonderzeichen neu laufen lassen).

GitHub: `.github/workflows/zweitakt-installer.yml` baut und prüft bei jeder Änderung am Launcher und legt EXE und Bilder als Artefakt ab.

## Testversion auf GitHub

`.github/workflows/zweitakt-testversion.yml` baut das ganze Spiel, probiert es auf Windows aus und legt es danach für den Launcher ab (`tools/ablegen.sh`).

**Neue Testversion auslösen**

1. In `VERSION.txt` steht in Zeile 1 nur die Version, ab Zeile 2 in einfachen Worten, was neu ist (steht im Launcher unter „Neu in dieser Version“ und in der `ANLEITUNG.txt`).
2. Dieselbe Version in `game/project.godot` (`config/version`) und `game/export_presets.cfg` eintragen. `python3 tools/ci_pruefen.py version` prüft das.
3. **`VERSION.txt` in einem eigenen, letzten Push ändern.** GitHub schaut beim Auslösen nur die ersten 300 geänderten Dateien an, in einem großen Push geht sie sonst unter.

Der Knopf „Run workflow“ erscheint erst, wenn die Datei auch auf dem Hauptzweig liegt.

**Was passiert**

| Schritt | Dauer |
|---|---|
| Drei Ubuntu-Rechner gleichzeitig: `game/baked` aus `daten/roh` rechnen (`tools/ci_backen.sh`), danach aus dem Zwischenspeicher | beim ersten Mal knapp 10 Minuten, sonst 2 bis 3 |
| Natur und Kleinkram, Import, `tools/check.sh`, schnelle Prüfstände (`tools/ci_tests.sh`), Export, Launcher, Ablage, Suche nach privaten Spuren (`tools/ci_pruefen.py spuren`) | knapp 25 Minuten |
| Windows: still installieren, Update von einer künstlich älteren Fassung, Launcher mit Fenster, Spiel ohne Bild und mit Fenster starten, Bilder machen, entfernen (`tools/ci_windows.ps1`) | etwa 20 Minuten |
| erst danach: Ablegen in den Releases `zweitakt` und `zweitakt-v<Version>` | |

**Herunterladen:** nur `ZWEITAKT-Launcher.exe` aus dem Release `zweitakt`. Eine Anmeldung bei GitHub ist nicht nötig, solange das Projekt öffentlich ist.

**Nach gewollten Änderungen an den Backdaten** `python3 tools/ci_pruefen.py baked-merken` laufen lassen, sonst meldet der Bau eine falsche Größe. Ändern sich die Rohdaten: `python3 tools/ci_rohdaten.py packen <ordner>`.
