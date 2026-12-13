<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="brand/wordmark.svg">
    <img src="docs/logo.svg" alt="VELOX" width="330">
  </picture>
</p>

# VELOX – der ultimative PC-Tweaker

VELOX macht Windows 10 und 11 schneller, ruhiger und privater. Hunderte Tweaks, fertige Presets,
eine KI, die deinen PC analysiert, und ein **Detweak**, der die Tweaks anderer Tools sauber
zurücksetzt, bevor VELOX seine eigenen anwendet.

Alles mit Sicherung: Jede Änderung wird vorher gespeichert und lässt sich mit einem Klick
rückgängig machen.

## Starten

1. **`VeloxSetup.exe`** herunterladen – sie liegt im Ordner [`dist/`](dist/VeloxSetup.exe)
   (eine einzige Datei, gut 1 MB).
2. Doppelklick auf `VeloxSetup.exe`. Zeigt Windows „Der Computer wurde durch Windows geschützt“:
   auf **Weitere Informationen** und dann auf **Trotzdem ausführen** klicken. Das kommt, weil das
   Setup nicht digital signiert ist.
3. Die Frage „Möchten Sie zulassen, dass…“ mit **Ja** beantworten und auf **Installieren** klicken.
   Unter **Optionen** kannst du vorher den Ordner und die Verknüpfungen ändern.
4. Fertig. VELOX startest du ab jetzt mit dem **VELOX-Symbol auf dem Desktop** (oder im Startmenü).
   Beim Start fragt Windows wieder nach Admin-Rechten – VELOX braucht sie, weil es
   Windows-Einstellungen ändert.

Du willst erst mal nur schauen? Im Startmenü gibt es **VELOX Testmodus**. Im Testmodus siehst du
deinen echten PC, aber VELOX verändert **nichts**.

Ein Update installierst du genauso: neue `VeloxSetup.exe` starten, **Aktualisieren** klicken.
Deine Einstellungen und Sicherungen bleiben erhalten. Entfernen: Windows-Einstellungen →
Apps → VELOX → Deinstallieren.

VELOX 1.1.0 meldet beim Start „Die Side-by-Side-Konfiguration ist ungültig“? Das war ein Fehler
in dieser Version. Lade die neue `VeloxSetup.exe` herunter, starte sie und klick **Aktualisieren** –
danach startet VELOX normal.

Läuft auf Windows 11 und Windows 10 (ab Version 1803). Für Admins: `VeloxSetup.exe /S` installiert
ohne Fenster (`/D=C:\Ordner\VELOX` als letztes Argument für einen anderen Ordner),
`Uninstall.exe /uninstall /S` entfernt VELOX ohne Fenster.

### Ohne Installation

1. Den Ordner `velox-tweaker` irgendwo hin entpacken (zum Beispiel auf den Desktop).
2. Doppelklick auf **`Start.bat`** (oder **`Start-Testmodus.bat`** für den Testmodus).
3. Die Frage „Möchten Sie zulassen, dass…“ mit **Ja** beantworten.
4. Ein eigenes Fenster mit der VELOX-Oberfläche geht auf. Das schwarze Konsolen-Fenster
   offen lassen – das ist der Motor im Hintergrund.

Auch hier kann „Der Computer wurde durch Windows geschützt“ kommen: **Weitere Informationen** →
**Trotzdem ausführen**.

## So sieht es aus

| | |
|---|---|
| ![Übersicht](docs/screenshots/state-overview-analyzed.png) | ![KI-Optimierer](docs/screenshots/state-advisor-result.png) |
| **Übersicht** – Score, Hardware, nächster Schritt | **KI-Optimierer** – persönlicher Plan mit Begründung |
| ![Detweak](docs/screenshots/state-detweak-scan.png) | ![Tweaks](docs/screenshots/tweaks-1360x880.png) |
| **Detweak** – Fremd-Tweaks finden und zurücksetzen | **Tweaks** – 499 Schalter mit Erklärung, Risiko und Quellen |

## Was VELOX kann

Links stehen acht Bereiche – für alle dieselben. Jeder Bereich öffnet einfach; mehr Einstellungen zeigt der
Schalter **„Erweitert“** oben rechts im Bereich. Jede Funktion gibt es genau einmal.

| Bereich | Was passiert |
|---|---|
| **Start** | Zustand deines PCs, „PC optimieren“ mit einem Klick, „Sag, was du willst“ (die KI baut den Plan), „Frag die KI“, deine Spiele – und die letzte Änderung mit „Rückgängig“. |
| **Optimieren** | *Anpassungen*: die empfohlenen Schalter für deinen PC – unter „Erweitert“ alle 499 Tweaks mit Suche, Filter, Erklärung und Quellen. *KI-Vorschlag*: ein persönlicher Plan aus Ziel und Wunsch (offline, Claude Code, Claude API oder Groq). Unter „Erweitert“: *Pakete* (Sicherer Boost, Gaming Max, Esport, Maximum, Laptop plus Module; beim Maximum bietet die Vorschau „Noch mehr, mit Risiko“ getrennt und standardmäßig aus an) und *Profil* (dein Setup teilen und übernehmen). |
| **Spiele** | Erkennt deine Spiele und boostet sie mit einem Klick. Unter „Erweitert“: *KI-Tuner* (Einstellungen eines Spiels recherchieren, setzen, messen), *Spielmodus* (Regeln, die nur beim Spielen wirken) und *Messen* (FPS, Live-Monitor, Latenz). |
| **Netzwerk** | Der einzige Ort für Netzwerk-Tests: Ping, Jitter, Verlust, Bufferbloat, DNS – und was sich einstellen lässt. Unter „Erweitert“: Adapter, DNS, TCP/IP, MTU, Priorität, Zurücksetzen. |
| **BIOS** | *BIOS-Check*: was du im BIOS einstellen solltest – jeder Punkt einmal, mit dem Menüpfad deines Mainboards, „Neustart ins BIOS“ und Nachprüfung (mit Claude Code: „Alles vorbereiten“ mit einem Klick). *BIOS-Update*: VELOX holt die neueste Datei selbst vom Hersteller; sperrt der Hersteller das, öffnet VELOX die BIOS-Seite deines Boards – ein Klick auf Download, den Rest (Datei finden, prüfen, Stick vorbereiten) macht VELOX. Geflasht wird nie von VELOX. |
| **Gesundheit** | *PC-Doktor* mit PC-Score und „Alles beheben“ (VELOX 4.2: was sich sicher reparieren lässt, behebt er mit einem Klick – erst Vorschau, dann erneut untersuchen und vorher/nachher zeigen; Treiber und BIOS nie von selbst), *Aufräumen* (erst messen, dann löschen; Reparatur mit DISM, SFC, CHKDSK). Unter „Erweitert“: *Autostart & Apps* und *Wartung* (geplante Aufgaben). |
| **KI** | *Frag VELOX*: Fragen zu deinem PC. Die Antwort merkt Anpassungen vor oder öffnet die passende Seite – angewendet wird nie von selbst. |
| **Rückgängig** | *Verlauf*: alles, was VELOX geändert hat, mit allen Werten und einem Klick zurück. Unter „Erweitert“: *Fremd-Tweaks* (Änderungen anderer Tools auf Windows-Standard) und *Wiederherstellungspunkte*. |

## Der Start

Beim Start füllt ein Plakat aus fünf Spalten den Bildschirm: riesige Ausschnitte von V, E, L, O und X.
Es zieht sich zum Schriftzug zusammen, dann wird die Spitze des V mit einem Klick abgeschnitten und
rückt eine Stufe nach vorn – dann ist VELOX bereit. Das lange Intro (rund 2,6 Sekunden) kommt bei
jedem Start; die Kurzfassung baut den Schriftzug direkt Buchstabe für Buchstabe auf. Mit **Esc** überspringst du es, mit **M** schaltest du den
Ton um. Unter **Einstellungen → Start und Bewegung** wählst du **Startanimation: Lang / Kurz / Aus**
(Aus = nur das Logo, ohne Ton), schaltest den **Start-Sound** aus und spielst das Intro noch einmal
ab. Wünscht Windows weniger Bewegung, blendet VELOX den Schriftzug nur sanft ein.

## Sicherheit

- Vor der ersten Änderung legt VELOX einen **Windows-Wiederherstellungspunkt** an.
- Jeder Schalter zeigt, **wie riskant** er ist: Sicher, Mittel oder Riskant.
- Riskante Tweaks (zum Beispiel Sicherheits-Schutz aus für mehr FPS) sind **nie** in Presets
  und werden nur nach ausdrücklicher Bestätigung angewendet.
- Dinge, die Windows kaputt machen oder dich ungeschützt lassen (Defender aus, Firewall aus,
  Updates komplett aus, Store löschen), sind gar nicht erst eingebaut.
- Die Oberfläche läuft nur lokal auf deinem PC (`127.0.0.1`) und ist mit einem Zufalls-Schlüssel
  geschützt.

## Echte KI im KI-Optimierer

Der KI-Optimierer kann vier Wege nutzen. Du wählst ihn direkt auf der Seite, eingerichtet wird unter
**Einstellungen → KI**:

| Weg | Was du brauchst | Kosten |
|---|---|---|
| **Claude Code** (empfohlen) | dein Claude-Abo (Pro oder Max) und Claude Code auf dem PC | keine Extrakosten, zählt zu deinem normalen Limit |
| **Claude API** | einen API-Key von [console.anthropic.com](https://console.anthropic.com) | ein paar Cent pro Analyse |
| **Groq** | einen kostenlosen Key von [console.groq.com/keys](https://console.groq.com/keys) | kostenlos, sehr schnell, etwas einfachere Vorschläge |
| **Smart-Analyse** | nichts | kostenlos, offline, in Sekunden |

**Claude Code einrichten:** PowerShell als normaler Benutzer öffnen (nicht als Administrator) und
`irm https://claude.ai/install.ps1 | iex` eingeben. Danach `claude` starten und dich mit deinem
Claude-Konto anmelden. In VELOX auf „Erneut prüfen“ klicken – fertig, ein API-Key ist nicht nötig.
VELOX startet Claude Code ohne Adminrechte, ohne Werkzeuge und ohne Zugriff auf deine Dateien.

Keys werden verschlüsselt auf deinem PC gespeichert. „Verbindung testen“ kostet nichts. An die KI
geschickt werden nur Hardware-Daten und welche Tweaks aktiv sind – keine Namen, keine Dateien.
Jeder Vorschlag wird von VELOX noch einmal geprüft: erfundene, unpassende oder riskante Tweaks
fliegen raus.

## Für Entwickler

- Aufbau und Regeln: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
- Marke (Schriftzug, Symbol, Farben, Startanimation mit Ton): [`brand/README.md`](brand/README.md).
  `brand/` ist die einzige Quelle; `node tools/sync-brand.mjs` kopiert sie nach `ui/brand/` und
  `native/…/brand/`, `node tools/sync-brand.mjs --check` prüft die Kopien
- Daten prüfen: `pwsh tools/Validate-Catalog.ps1`
- Backend-Tests: `pwsh tests/Run-Tests.ps1`
- Oberflächen-Tests: `node tests/ui/run-ui-tests.mjs`
- Setup bauen: `native/build.sh` (Linux/macOS) oder `native/Build.ps1` (Windows), braucht das .NET SDK 8
- Setup-Tests: `node tests/native/run-setup-ui-tests.mjs` und `pwsh tests/native/Test-HostPid.ps1`;
  mit Wine zusätzlich `tests/native/wine-smoke.sh` (Setup, VELOX.exe und Deinstallation echt ausgeführt)
