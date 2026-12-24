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
