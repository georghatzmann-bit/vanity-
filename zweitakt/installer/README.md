# Installer für ZWEITAKT: HEIMSHEIM

Eine einzelne EXE für Windows 10 und 11. Sie holt das Spiel in Teilen aus dem Netz, prüft jede Datei, richtet alles ein und kann auch aktualisieren, reparieren und entfernen. Adminrechte braucht sie nicht.

## Bauen (Linux oder Git-Bash)

```bash
tools/export.sh                              # Spiel exportieren (PCK neben der EXE, nicht eingebettet)
tools/make_paket.sh dist/app                 # packt Teile + manifest.json nach dist/paket
tools/make_installer.sh                      # baut dist/ZWEITAKT-Heimsheim-Setup.exe mit dieser manifest.json
```

Danach alle Teile aus `dist/paket` und die Setup-EXE an die Adresse aus `paket.json` hochladen. Dort steht die Download-Adresse (`basis`) an genau einer Stelle, `{version}` wird ersetzt. Ein Teil ist höchstens 1,4 GB groß, eine größere PCK wird geteilt und beim Installieren wieder zusammengesetzt.

Zum Ausprobieren ohne echtes Spiel: `python3 installer/werkzeug/testspiel.py /tmp/spiel - 60`, dann wie oben, dazu `python3 installer/werkzeug/testserver.py dist/paket 8765 9` als Server, der auf 9 MB/s bremst.

## Woher das Spiel kommt

1. `/quelle=…` oder die Umgebungsvariable `ZWEITAKT_QUELLE` (Ordner oder Internetadresse)
2. Teile, die neben der Setup-EXE liegen (Installieren ohne Internet)
3. die Adresse aus `manifest.json`

Fehlt in einem Ordner ein Teil, kommt nur dieser aus dem Netz. Abgebrochene Downloads gehen dort weiter, wo sie aufgehört haben.

## Schalter

| Schalter | Wirkung |
|---|---|
| `/still` | ohne Fenster, ohne Rückfragen |
| `/ordner="C:\Spiele\Zweitakt"` | Zielordner, sonst `%LOCALAPPDATA%\Programs\ZweitaktHeimsheim` |
| `/uninstall` | entfernen, Spielstände bleiben |
| `/spielstaende` | zusammen mit `/uninstall /still`: Spielstände auch löschen |
| `/reparieren` | nur kaputte oder fehlende Dateien neu holen |
| `/quelle=…` | Ordner oder Adresse mit den Teilen |
| `/ohnedesktop`, `/ohnestartmenue` | kein Symbol anlegen |
| `/starten` | Spiel danach starten |
| `/protokoll=DATEI` | Protokoll dorthin, sonst in den Temp-Ordner |
| `/test` | Testmodus: eigener Eintrag und eigene Symbole mit „(Test)“ |
| `/bilder=ORDNER` | zeigt alle Seiten der Reihe nach und speichert sie als PNG |
| `/hilfe` | Kurzhilfe |

Rückgabe: 0 gut, 1 Fehler, 2 abgebrochen, 3 das Spiel läuft noch. Im Fenster: Tab und Eingabe bedienen alles, Esc geht zurück, M schaltet den Ton.

## Was beim Installieren passiert

Alles entsteht erst in `<Ziel>.zt-neu`, wird geprüft und dann in einem Zug umbenannt. Geht etwas schief, bleibt das alte Spiel, wie es war. Eigene Dateien im Spielordner und die Spielstände unter `%APPDATA%\Godot\app_userdata` rührt ein Update nicht an.

## Ordner

| Ordner | Inhalt |
|---|---|
| `setup/` | WPF-Oberfläche und `Engine.cs` (Kern ohne Oberfläche) |
| `test/` | `dotnet test installer/test/ZweitaktSetup.Test.csproj`, `windows.ps1` für die Probe auf echtem Windows |
| `werkzeug/` | Packer, Testspiel, Testserver |
| `kunst/` | erzeugt Bildschleife (Blender Cycles), Klänge, Symbol, Schriften |
| `assets/` | Ergebnis davon, wird eingebettet |

GitHub: `.github/workflows/zweitakt-installer.yml` baut und prüft bei jeder Änderung am Installer und legt EXE und Bilder als Artefakt ab.

## Testversion auf GitHub

`.github/workflows/zweitakt-testversion.yml` baut das ganze Spiel und legt es als normales Actions-Artefakt ab. Es entsteht kein Release und kein Tag.

**Neue Testversion auslösen**

1. In `VERSION.txt` steht in Zeile 1 nur die Version, ab Zeile 2 in einfachen Worten, was neu ist (landet in der `ANLEITUNG.txt` im Download).
2. Dieselbe Version in `game/project.godot` (`config/version`) und `game/export_presets.cfg` eintragen. `python3 tools/ci_pruefen.py version` prüft das.
3. **`VERSION.txt` in einem eigenen, letzten Push ändern.** GitHub schaut beim Auslösen nur die ersten 300 geänderten Dateien an, in einem großen Push geht sie sonst unter.

Der Knopf „Run workflow“ erscheint erst, wenn die Datei auch auf dem Hauptzweig liegt.

**Was passiert**

| Schritt | Dauer |
|---|---|
| Drei Ubuntu-Rechner gleichzeitig: `game/baked` aus `daten/roh` rechnen (`tools/ci_backen.sh`), danach aus dem Zwischenspeicher | beim ersten Mal knapp 10 Minuten, sonst 2 bis 3 |
| Natur und Kleinkram, Import, `tools/check.sh`, schnelle Prüfstände (`tools/ci_tests.sh`), Export, Paket, Setup, Suche nach privaten Spuren (`tools/ci_pruefen.py spuren`) | knapp 20 Minuten |
| Windows: Setup still installieren, Spiel ohne Bild und mit Fenster starten, Bilder machen, entfernen (`tools/ci_windows.ps1`) | etwa 20 Minuten |
| erst danach: Download `ZWEITAKT-Heimsheim-Testversion-<Version>`, 90 Tage | |

**Herunterladen:** GitHub > Actions > ZWEITAKT Testversion > neuester grüner Lauf > ganz unten unter „Artifacts“. Dafür muss man bei GitHub angemeldet sein. ZIP entpacken, `ZWEITAKT-Heimsheim-Setup.exe` starten. Das Setup nimmt die Teile, die neben ihm liegen, und braucht kein Internet.

**Nach gewollten Änderungen an den Backdaten** `python3 tools/ci_pruefen.py baked-merken` laufen lassen, sonst meldet der Bau eine falsche Größe. Ändern sich die Rohdaten: `python3 tools/ci_rohdaten.py packen <ordner>`.
