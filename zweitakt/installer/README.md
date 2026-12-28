# Launcher für ZWEITAKT: HEIMSHEIM

Eine kleine EXE (unter 3 MB) für Windows 10 und 11. Sie lädt das Spiel, hält es aktuell, repariert, verschiebt und entfernt es und startet es. Adminrechte braucht sie nicht. Beim Installieren legt sie sich selbst in den Zielordner, die Symbole auf dem Desktop und im Startmenü öffnen sie.

## Bauen (Linux oder Git-Bash)

```bash
tools/export.sh                              # Spiel exportieren nach dist/app (PCK neben der EXE, nicht eingebettet)
tools/make_installer.sh                      # baut dist/ZWEITAKT-Launcher.exe, unabhängig von der Spielversion
python3 tools/ablage.py dist/app --version=0.2.0 --launcher=dist/ZWEITAKT-Launcher.exe --aus=dist/ablage --alt=<vorige Ablage>
```

`--alt` ist freiwillig: gleiche Stücke werden dann nicht neu gepackt, und am Ende steht da, wie viel ein Update lädt. `python3 tools/ablage.py --pruefen=dist/ablage` liest alles zurück und vergleicht die Prüfsummen.

**Ändert sich etwas am Launcher, muss in `paket.json` die Zahl bei `launcher` hoch.** Nur dann holen sich installierte Launcher die neue Fassung. Mit dem Spiel hat diese Zahl nichts zu tun.

**Neuigkeiten:** Was in der neuen Version steckt, steht in `VERSION.txt`. Kommt eine neue Fassung dran, wandert der alte Text vorher mit Datum nach oben in `installer/neuigkeiten.txt`: daraus baut `ablage.py` die Versionsliste im Launcher (bis zu 40 Fassungen). Dateien in `installer/zusatz/` (zum Beispiel Bilder zu den Neuigkeiten) legt `ablage.py` neben `manifest.json` und trägt sie dort mit Prüfsumme ein.

## Adressen

Sie stehen nur in `paket.json` (`basis`, `fest`, `seite`, `zweite`). Es gibt zwei Arten von Release:

| Release | Inhalt | |
|---|---|---|
| `zweitakt` | `manifest.json`, `ZWEITAKT-Launcher.exe` | feste Adresse, wird bei jeder Version ausgetauscht |
| `zweitakt-v<Version>` | `zweitakt-<Version>-verzeichnis.json.gz`, `…-teilN.bin` | wird nie verändert |

Nie `latest`: im selben Projekt liegen andere Programme, die sich darüber aktualisieren. Hochladen übernimmt `tools/ablegen.sh` im Arbeitsablauf.

## Damit jeder das Update sieht

„Bei mir steht kein Aktualisieren“ hatte mehrere Ursachen. So geht der Launcher damit um:

| Fall | Was der Launcher macht |
|---|---|
| Nur der alte Installer 0.1 | erkennt den alten Aufbau und räumt ihn beim Update um |
| Spielordner kopiert, vom USB-Stick, aus einer ZIP, ohne Eintrag in Windows | `Suche.cs` schaut in die Liste der Apps, zum laufenden Spiel, auf Symbole, in Downloads, Desktop, Dokumente und Laufwerke. Fehlt der Beleg, liest er die Version aus der Spiel-EXE. Notfalls „Ordner wählen“ |
| Das Netz macht Ärger | vier Wege nacheinander (`Quelle.cs`): Windows mit Proxy, direkt ohne Proxy, zweite Adresse (`zweite`), `curl.exe`. Klappt keiner, steht da, woran es liegt (kein Internet, Anmeldung, Sperre, falsche Uhr, Störung), und ein Satz, was hilft |
| Es steht „Spielen“ da, obwohl es Neues gibt | jede Abfrage umgeht Zwischenspeicher, alle 5 Minuten, beim Zurückholen des Fensters und mit „Nach Updates suchen“ wird neu geschaut. Eine ältere Antwort als die letzte bekannte wird 48 Stunden lang nicht geglaubt |
| Der Launcher selbst ist alt | er holt den neuen, tauscht sich aus und startet neu (`Erneuerung.cs`). Ist die Datei gesperrt oder der Ordner schreibgeschützt, läuft der neue aus `%LOCALAPPDATA%\ZWEITAKT-Launcher\neu\<Version>` und die angeklickte Datei wird später ersetzt |

Ab Werk aktualisiert sich das Spiel von selbst: ein paar Sekunden steht eine Leiste da, „Später“ hält es an. Gezählt wird nur, solange die Leiste zu sehen ist (`LeisteZuSehen`), also nicht beim Startfilm und nicht auf anderen Seiten. Klappt ein Update, das niemand angeklickt hat, nicht, springt keine Fehlermeldung auf, der Grund steht auf der Startseite. „Bericht kopieren“ (`Bericht.cs`) legt alles Wichtige für die Fehlersuche in die Zwischenablage, ohne Benutzernamen, PC-Namen und Ordner.

## Wenn das Spiel gleich wieder ausgeht

Der Launcher bleibt unsichtbar da, bis das Spiel eine Minute im Menü ist (`Aufpasser.cs`). Das Spiel schreibt dafür `startbericht.json` neben die Spielstände (`game/scripts/core/startklar.gd`, `ort`): wie weit es kam, mit welcher Grafik, warum es nicht ging. Geht es vorher aus, kommt der Launcher zurück, sagt in einem Satz, was er anders macht, und nimmt beim nächsten Klick den nächsten Weg (`Startweg.cs`, dort steht auch die Liste der Ursachen):

| Weg | Was anders ist |
|---|---|
| `normal` | wie immer. Godot weicht dabei schon selbst von Vulkan auf Direct3D 12 aus, wenn Vulkan gar nicht geht |
| `sicher` | übersetzte Shader weg, einfache Grafik, kleineres Bild, im Fenster, ohne Overlays (`VK_LOADER_LAYERS_DISABLE`) |
| `d3d12` | einfache Grafik im Fenster, dazu `--rendering-driver d3d12` |
| `einfach` | einfache Grafik im Fenster, dazu `--rendering-method mobile`: verlangt viel weniger von Karte und Treiber und sieht fast gleich aus. OpenGL gibt es nicht als Weg, damit wird der Boden weiß |

Danach geht es wieder vorne los, mit dem Hinweis auf den Treiber. Der Weg, der bis ins Menü kam, bleibt, bis es einen neuen Treiber oder eine neue Spielversion gibt. Langes Laden zählt nie als Fehler. Hat der Spieler das Spiel beim Laden selbst abgewürgt (Rückgabe 1, Grafik war schon da), bleibt der Weg beim ersten Mal gleich und die übersetzten Shader bleiben liegen: Es geht dort weiter. Steht das Fenster beim Laden länger als 3 Sekunden, zeigt der Launcher daneben „Es geht weiter“ (`Begleiter.cs`).

Schalter für das Spiel, nach `--`: `--launcher=PFAD --weg=NAME [--frisch] [--grafikspeicher=MB]`. Grafikkarte, Treiber und Speicher liest `Windows.cs` (`Pc`) aus der Registrierung. Die letzten 12 Starts stehen in `starts.json` in der Ablage des Launchers und im kopierten Bericht.

Die Oberfläche kennt nur `Zustand.cs`: ein Zustand mit fertigen Sätzen, ein großer Knopf, eine Handvoll Befehle. Die Regeln dahinter stehen dort und werden in `test/` geprüft.

## So werden Updates klein

`ablage.py` schneidet das Spiel in Stücke von rund 1 MB, in der `.pck` genau an den Grenzen der Dateien darin. Jedes Stück hat eine Prüfsumme und ist einzeln gepackt. Der Launcher baut die neue Fassung in `spiel.neu` aus dem, was im alten Spiel schon gleich ist, und holt nur den Rest, mit mehreren Verbindungen und HTTP-Range aus den Sammeldateien. Erst wenn alles stimmt, wird umbenannt. Geht etwas schief, bleibt das alte Spiel, wie es war. Fertige Stücke werden gemerkt: nach Abbruch, WLAN-Aussetzer oder Neustart geht es dort weiter.

## Im Zielordner

`ZWEITAKT-Launcher.exe`, `.zweitakt.json` (Beleg), `spiel/` (das Spiel, dazu `.fassung.json` und `.verzeichnis.gz`). Während des Ladens zusätzlich `spiel.neu/`, `.laden.json`, `.laden.gz`. Eigene Dateien im Spielordner und die Spielstände unter `%APPDATA%\Godot\app_userdata` rührt ein Update nicht an. Eine Installation der Version 0.1 (Spiel direkt im Ordner) räumt der Launcher beim ersten Update um.

Eigene Ablage des Launchers: `%LOCALAPPDATA%\ZWEITAKT-Launcher` (Ton, automatisch aktualisieren, zuletzt gesehene Version, letzte `manifest.json`, Protokoll, `starts.json` mit den letzten Starts, `neu/` für den neuen Launcher).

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
| `/weg=NAME` | nur diesen Weg ins Netz nehmen: `Windows`, `Direkt`, `ZweiteAdresse`, `Curl` (zum Prüfen) |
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

Ärger nachstellen: `testserver.py … --fall=404|403|407|503|haengt|webseite|kappt|alt`, mit `--fallzahl=N` nur bei den ersten N Anfragen. `alt` liefert die alte Liste aus `--altmanifest=DATEI`, wie ein Zwischenspeicher.

## Ordner

| Ordner | Inhalt |
|---|---|
| `setup/` | Oberfläche (WPF): `Fenster.xaml` (Rahmen, Leiste links), `seiten/` (eine Datei je Seite, dazu `Dialoge`), `Auftakt.cs` (Startfilm), `Buehne.cs` (lebendes Bild), `Kulisse.cs` (Hintergrund hinter den Seiten), `Beweg.cs` (alle Bewegungen, „Weniger Bewegung“), `FensterProbe.cs` (`/bilder=`). Kern ohne Oberfläche: `Zustand.cs` (was gerade ist, Schnittstelle zur Oberfläche), `Engine.cs` (Arbeit), `Suche.cs` (Spiel finden), `Quelle.cs` (Netz und Ordner), `Erneuerung.cs` (Launcher selbst), `Paket.cs` (Verzeichnis), `Bericht.cs`, `Windows.cs`, `Lzma.cs`, `Einstellungen.cs` |
| `test/` | `dotnet test installer/test/ZweitaktSetup.Test.csproj`, `windows.ps1` für die Probe auf echtem Windows (auch alter Installer, kopierter Ordner, Netzärger, gesperrter Launcher) |
| `werkzeug/` | Testspiel, Testserver (sagt auch an, wie viele Downloads gleichzeitig laufen: höchstens 6) |
| `kunst/` | erzeugt Bühnenbilder und Freisteller der Mopeds (`buehne.py` in Blender Cycles, danach `buehne_packen.py`), Werte für die Garage (`garage_daten.py`), den Shader (`buehne.fx`, `shader.sh`), Klänge, Symbol, Schriften |
| `assets/` | Ergebnis davon, wird eingebettet |

**Warum sich das Bild bewegt und die EXE klein bleibt:** Es steckt kein Film darin. Jede Szene ist ein Standbild, das Blender viermal mit je einer Lampengruppe gerechnet hat (Grundlicht, Streiflicht, Leuchtröhren, Scheinwerfer), dazu ein Tiefenbild. Der Launcher mischt die vier auf der Grafikkarte (`buehne.fx`, Pixelshader 2.0). So kann er jede Lampe einzeln angehen lassen, das Bild mit der Maus räumlich verschieben und Rauch dazwischen legen. Auch der Startfilm entsteht so aus drei Szenen.

Ohne Grafikkarte, mit der Einstellung „Weniger Bewegung“ oder wenn Windows Animationen aus hat, steht dasselbe Bild still. Ruckelt es, schaltet der Launcher von selbst zurück.

Neues Moped: `python3 kunst/buehne.py ID --garage=1 --arbeit=ORDNER`, dann `python3 kunst/buehne_packen.py ORDNER` und `python3 kunst/garage_daten.py`. Mopeds ohne Bild zeigt die Garage nicht.

Die Klänge sind echte Aufnahmen (`kunst/aufnahmen/`, Quellen und Lizenzen dort in `QUELLEN.txt`): eine Schwalbe wird angetreten, dazu Schalter und ein Schlüssel. `kunst/klang.py` schneidet sie; die Zeiten von „anspringen“ stehen dort und in `Auftakt.cs`, `Drehzahlmesser.cs`, `Fenster.xaml.cs`. Es packt sie ein eigener kleiner Kompressor (`kunst/klang.py`, `Klangdatei.cs`), die Schriften enthalten nur die Zeichen, die vorkommen (`kunst/schrift.py`: bei neuen Sonderzeichen neu laufen lassen).

GitHub: `.github/workflows/zweitakt-installer.yml` baut und prüft bei jeder Änderung am Launcher und legt EXE und Bilder als Artefakt ab.

## Testversion auf GitHub

`.github/workflows/zweitakt-testversion.yml` baut das ganze Spiel, probiert es auf Windows aus und legt es danach für den Launcher ab (`tools/ablegen.sh`).

**Neue Testversion auslösen**

1. In `VERSION.txt` steht in Zeile 1 nur die Version, ab Zeile 2 in einfachen Worten, was neu ist (steht im Launcher unter „Neuigkeiten“ und in der `ANLEITUNG.txt`). Der alte Text kommt vorher mit Datum in `installer/neuigkeiten.txt`.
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
