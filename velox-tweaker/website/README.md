# VELOX-Website (VELOX 3)

Die offizielle Seite von VELOX: eine reine statische Website (HTML, CSS, JavaScript). Kein Build, keine fremden Server,
keine Cookies, kein Tracking. Läuft auf GitHub Pages, Netlify, Cloudflare Pages oder jedem anderen Webspace.

Neu in VELOX 3: Die Seite ist komplett neu gebaut (Identität „Zitrus auf Tinte“, `brand/V3-IDENTITY.md`, Abschnitt g).
Wenig Text, große ruhige Schrift, sechs Szenen, echte Produktansichten, ein Bewegungs-Einfall mit Maß. Nicht mehr der
Partikel-Film von 2.x.

## Was hier drin ist

| Datei | Inhalt |
|---|---|
| `index.html` | Startseite: **sechs Szenen**, je eine Überschrift (2–5 Wörter) und eine kurze Zeile. Hero · Einfach · Spiele-Boost · Einfach/Profi · Ehrlich · Laden. Die Szenen 2–4 enthalten je eine kleine, funktionierende Produktansicht (Demo) |
| `faq.html` | Alles, was nicht auf die Startseite passt: Installieren (mit SmartScreen-Hinweis und Systemvoraussetzungen), häufige Fragen, Vergleich „Selbst machen oder VELOX“, Sicherheit, Zahlen und der **Changelog** |
| `bios.html` | Die Handy-Checkliste zum BIOS-Check (öffnet sich über den QR-Code in VELOX; Fragment-Format `v=1`, unverändert) |
| `impressum.html`, `datenschutz.html` | **Vorlagen** – müssen vor dem Veröffentlichen ausgefüllt werden (siehe unten) |
| `404.html` | Seite für falsche Links |
| `sw.js` | Offline-Speicher nur für die BIOS-Checkliste (Dateiliste: BIOS-Seite, Marken-Dateien, CSS, JS, Daten) |
| `brand/` | **Kopie** des Markenkits `velox-tweaker/brand/` (Farbthemen, Tokens, Schriften mit OFL-Lizenzen, Logo-SVGs). Nie hier ändern: in `brand/` ändern und `node tools/sync-brand.mjs` laufen lassen. Das alte 2.x-Kit (`brand-v2/`) gibt es nicht mehr |
| `assets/js/config.js` | **Version, Download-Link, Größe** (optional `sha256`) – hier änderst du sie. Die Seite liest alles von hier |
| `assets/js/theme.js`, `site.js` | Farbthema vor dem ersten Bild setzen; Werte aus `config.js`, Nacht/Tag-Schalter, Farb-Chips, Fortschrittslinie, Zahlen aus `stats.json` |
| `assets/js/home.js` | Startseite: Scroll-Film des Hero, Produktansichten, die drei Demos, „Gedrückt halten zum Laden“, Farben |
| `assets/js/logo3d.js` | Das **Schnitt**-Logo als echte 3D-Geometrie (three.js r170, `assets/vendor/three/`, MIT). Wird erst nach dem ersten Bild nachgeladen |
| `assets/css/site.css`, `home.css`, `faq.css`, `bios.css` | Aussehen. Farben kommen nur aus den Theme-Variablen (`--bg`, `--text`, `--accent` …), nie als feste Werte |
| `assets/img/app/start-<thema>-{1360,2040,m}.webp` | Echte App-Ansicht (Testmodus, Beispieldaten) in allen 8 Farbthemen – erzeugt von `tools/capture-screens.mjs` |
| `assets/img/og.png` | Vorschaubild für Social Media – erzeugt von `tests/make-assets.mjs` |
| `assets/data/stats.json` | **erzeugt** aus `velox-tweaker/data/` und `brand/` (474 Tweaks usw. und die sechs echten Tweak-Zeilen der Profi-Demo) |
| `assets/data/bios/recommendations.json` | Kopie von `velox-tweaker/data/bios/recommendations.json` (Texte der BIOS-Checkliste) |
| `tools/` | `build-stats.mjs`, `capture-screens.mjs` |
| `tests/` | Automatische Tests und Bild-Erzeugung (werden nicht gebraucht, um die Seite zu zeigen) |

## Bevor die Seite online geht – das musst du ausfüllen

1. **Impressum** (`impressum.html`): Name, Anschrift, E-Mail und ein zweiter Kontaktweg
   (Telefon oder Kontaktformular). In Deutschland Pflicht (§ 5 DDG). Alle markierten `[Platzhalter]` ersetzen und danach
   den Hinweis-Kasten oben löschen.
2. **Datenschutz** (`datenschutz.html`): Name, Anschrift, E-Mail, die zuständige Datenschutz-Aufsichtsbehörde, das Datum
   („Stand“). Beim Hosting nur den Absatz stehen lassen, den du wirklich nutzt (GitHub Pages, Netlify oder Cloudflare).
   Dann den Hinweis-Kasten löschen.
3. Keine Rechtsberatung: Wenn du unsicher bist, lass beide Seiten kurz prüfen.

## Was du bei einem neuen Release änderst

1. **Version und Download-Link:** nur in `assets/js/config.js` (`version`, `download`, `size`, optional `sha256`). Die Seite
   liest alles von dort (Elemente mit `data-velox="version|size|download|sha256"`), auch `faq.html`. Die gleiche Nummer
   steht als Rückfall (für Besucher ohne JavaScript) noch im HTML von `index.html` und `faq.html` – mit „Suchen und
   Ersetzen“ die alte durch die neue Nummer ersetzen. Der Test meldet, wenn etwas nicht zusammenpasst (auch, wenn die
   Nummer nicht zu `velox-tweaker/VERSION` passt). Ist `sha256` gesetzt, zeigt die Laden-Szene die Prüfsumme; sonst
   bleibt die Zeile versteckt.
2. **Changelog:** in `faq.html` im Abschnitt `id="changelog"`. Der Eintrag **3.0.0** steht dort schon als
   `release upcoming` mit „Demnächst“ (er sagt ehrlich, dass er noch nicht veröffentlicht ist). Beim Release:
   Klasse `upcoming` durch `latest` ersetzen, das Wort „Demnächst“ gegen das Datum tauschen, den Absatz „Noch nicht
   veröffentlicht …“ löschen und `latest` vom Eintrag 2.1.0 entfernen.
3. **Download-Link:** zeigt im Moment auf den Branch `claude/new-session-apxmkj`. Wenn alles in `main` landet, wird daraus
   `https://github.com/georghatzmann-bit/vanity-/raw/main/velox-tweaker/dist/VeloxSetup.exe` (in `config.js` **und** in
   `index.html` / `faq.html` ersetzen). Noch besser auf Dauer: eine GitHub-Release mit der `VeloxSetup.exe` als Anhang.
4. **Zahlen** (474 Tweaks, 9 Pakete, 636 Detweak-Stellen, 293/171/10 Risiko-Stufen, 37 Reinigungsziele, 14 Reparatur-
   Werkzeuge, 15 Spiel-Profile, 8 Farbthemen) kommen aus `velox-tweaker/data/`. Ändert sich der Katalog:
   `node velox-tweaker/website/tools/build-stats.mjs` ausführen; der Test sagt genau, welche Zahl auf der Seite
   nicht mehr stimmt (Elemente mit `data-count="…"` in `faq.html` und in der Profi-Demo).
5. **BIOS-Texte geändert?** `velox-tweaker/data/bios/recommendations.json` wieder nach
   `assets/data/bios/recommendations.json` kopieren.
6. **App sieht anders aus?** `node velox-tweaker/website/tools/capture-screens.mjs` – fotografiert die Startseite der App
   (Einfach, Testmodus) in allen Farbthemen (Mock-Backend, ändert nichts; braucht ImageMagick `convert`). Die Seite braucht
   danach keine Änderung.
7. **Marken-Kit geändert?** In `velox-tweaker/brand/` ändern, dann `node velox-tweaker/tools/sync-brand.mjs` (kopiert auch
   nach `website/brand/`). `node velox-tweaker/tools/sync-brand.mjs --check` und `node velox-tweaker/brand/tools/check-copies.mjs`
   prüfen, dass alle Kopien byte-gleich sind.

## Die Adresse der Seite (Site-URL)

Voreingestellt ist `https://georghatzmann-bit.github.io/vanity-/` (GitHub Pages, siehe Weg A unten).
Nimmst du eine andere Adresse, ändere sie hier:

- `index.html` und `faq.html` oben: `canonical`, `og:url` und `og:image` (Suchen und Ersetzen der alten Adresse).
- `404.html`: `<base href="/vanity-/">` – das ist der Ordner der Seite auf dem Server. Bei einer eigenen Domain oder
  Netlify/Cloudflare wird daraus `<base href="/">`.
- **In der App:** Der QR-Code des BIOS-Checks muss auf `<deine Adresse>/bios.html` zeigen. Das ist die Konstante
  `VELOX_SITE` in `velox-tweaker/ui/js/pages/bios.js` (zum Beispiel `https://georghatzmann-bit.github.io/vanity-/bios.html`).

## Veröffentlichen

**Wichtig:** GitHub Pages kann eine Seite nur aus dem **obersten Ordner** (`/`) oder aus dem Ordner **`/docs`** eines
Branches zeigen. `velox-tweaker/website` direkt auszuwählen geht nicht. Kostenlos geht GitHub Pages nur bei einem
**öffentlichen** Repository. Du hast diese Möglichkeiten:

### Weg A: eigener Branch `gh-pages` (empfohlen bei GitHub)

Der Inhalt von `velox-tweaker/website` wird in einen eigenen Branch kopiert, in dem er ganz oben liegt.
Im Ordner `vanity-` in der Kommandozeile:

```
git subtree split --prefix velox-tweaker/website -b gh-pages
git push -f origin gh-pages
git branch -D gh-pages
```

Dann auf GitHub: **Settings → Pages → Build and deployment → Source: „Deploy from a branch“ →
Branch: `gh-pages`, Ordner `/ (root)` → Save.** Nach ein bis zwei Minuten ist die Seite unter
`https://georghatzmann-bit.github.io/vanity-/` erreichbar. Bei jeder Änderung die drei Befehle wiederholen.

### Weg B: in den Ordner `/docs` kopieren

Den **Inhalt** von `velox-tweaker/website` (nicht den Ordner selbst) in einen Ordner `docs` ganz oben im Repository
kopieren, committen und pushen. Dann **Settings → Pages → Branch `main`, Ordner `/docs` → Save.** Nachteil: Die Seite liegt
dann doppelt im Repository, und du musst nach jeder Änderung wieder kopieren.

### Weg C: Netlify oder Cloudflare Pages (Drag & Drop, ohne Git)

- **Netlify:** auf <https://app.netlify.com/drop> den Ordner `website` ins Browserfenster ziehen.
- **Cloudflare Pages:** Workers & Pages → Erstellen → Pages → „Direct Upload“ → Ordner hochladen.

Danach in `404.html` `<base href="/">` setzen und die Site-URL wie oben beschrieben anpassen. Eine eigene Domain
(zum Beispiel `velox-tweaker.de`) kannst du bei allen drei Anbietern in den Einstellungen verbinden.

### Für Fortgeschrittene: GitHub Actions

Unter **Settings → Pages → Source: „GitHub Actions“** kann ein kleiner Workflow den Ordner bei jedem Push automatisch
veröffentlichen. Datei `.github/workflows/pages.yml`:

```yaml
name: Website
on:
  push:
    branches: [main]
    paths: ['velox-tweaker/website/**']
permissions: { contents: read, pages: write, id-token: write }
jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: { name: github-pages, url: '${{ steps.d.outputs.page_url }}' }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/upload-pages-artifact@v3
        with: { path: velox-tweaker/website }
      - id: d
        uses: actions/deploy-pages@v4
```

(Den Ordner `tests/` lädt das mit hoch; er ist harmlos, weil er nur Test-Skripte enthält.)

## Selbst ansehen und testen

Die Seite braucht einen kleinen Webserver – per Doppelklick auf `index.html` laden die Module und die BIOS-Texte nicht:

```
cd velox-tweaker/website
python -m http.server 8000        # dann http://localhost:8000/ öffnen
```

Tests (Playwright mit Chromium; keine Installation nötig, das globale Modul wird benutzt):

```
node velox-tweaker/website/tests/site-test.mjs            # alles prüfen, Bilder in tests/screenshots/
node velox-tweaker/website/tests/site-test.mjs --no-shots # nur prüfen
node velox-tweaker/tools/sync-brand.mjs --check           # website/brand/ = brand/ ?
node velox-tweaker/website/tools/build-stats.mjs --check  # stats.json = data/ ?
```

Der Test prüft: höchstens sechs Szenen und die Text-Diät (Wörter je Szene), keine Anfrage an fremde Server, kein Konsolenfehler,
kein seitliches Scrollen (PC 1440×900, Handy 390×844 und 360×740, Nacht und Tag), three.js wird erst nach dem ersten Bild
geladen, die angepinnte Hero-Szene auch per Touch-Wischen, jede Funktion mit Maus, Touch und Tastatur (Nacht/Tag, Farb-Chips,
„PC optimieren“, Spiele-Boost, Einfach/Profi mit Suche, Gedrückt-halten-zum-Laden), die Version aus `config.js`, die Rückfälle
(ohne JavaScript, „Bewegung reduzieren“, ohne WebGL), die BIOS-Checkliste inklusive Offline-Betrieb, Marken-Kopien, Gewicht
(JavaScript < 250 KB gzip, Bilder ≤ 150 KB) und dass die Bild-Regeln der Identität im CSS eingehalten sind (keine Verläufe,
Schatten, Glas).

## Regeln, damit die Seite sicher und schnell bleibt

- Keine fremden Schriften, Skripte oder Bilder von anderen Servern, keine Statistik-Dienste.
- Kein JavaScript oder CSS direkt im HTML (die Seiten haben eine strenge Content-Security-Policy).
- Keine erfundenen Bewertungen, Nutzerzahlen, Siegel oder FPS-Versprechen. Jede Demo ist als **Demo** beschriftet
  („Nichts wird geändert“, „Keine Messung“); das App-Fenster im Hero stammt aus dem Testmodus („Beispieldaten“).
- Farben nur aus den Theme-Variablen (Zitrus steht auf Hauptknopf, aktivem Schalter, Fortschritt, Fokus und dem Zeichen).
  Kein Verlauf, kein Glühen, kein Glas, keine Schlagschatten, keine Emoji als Symbole.
- Bewegung nur `transform`/`opacity`/`clip-path`, Kurve „Einrasten“ (`cubic-bezier(.2,.9,.1,1)`), nie federn.

## So ist die Startseite gebaut

- **Eine Szene ist angepinnt:** der Hero. Ein hoher Block (`.hero-track`, 320 svh) mit einer klebenden Bühne
  (`position: sticky`) – normales Scrollen, deshalb funktioniert es auch auf dem Handy ohne Tricks. `home.js` macht aus der
  Scroll-Position einen Wert `p` (0..1): das 3D-Logo (der Schnitt rutscht auf und rastet wieder ein, die Kamera dreht langsam),
  der Text blendet aus (`--co`), das echte App-Fenster steigt von unten auf und legt sich flach (`--wt`).
- **Die anderen fünf Szenen** scrollen normal. Die Produktansichten legen sich beim Einblenden flach (`--e`); Texte blenden mit
  8 px Versatz ein.
- **3D nur mit Maß:** `logo3d.js` extrudiert genau die zwei Polygone aus `brand/mark.svg` (flache Flächen, kein Glanz, kein
  Leuchten), gerendert nur dann, wenn sich etwas ändert. three.js lädt nach dem ersten Bild; ohne WebGL, ohne JavaScript oder bei
  „Bewegung reduzieren“ steht dasselbe Logo als 2D-Zeichen im Seitenfluss.
- **Demos** (`data-demo="optimize|boost|mode"`) sind nachgebaute App-Ausschnitte mit echten Texten der App („Gilt ab dem
  nächsten Start des Spiels.“, „Zurück auf Windows-Standard.“, echte Tweak-Namen aus dem Katalog). Sie ändern nichts und messen
  nichts und sagen das auch.
- **Farben:** `data-theme` auf `<html>` ist die Theme-ID der App (`zitrus` = Nacht, `tag`, `lagune`, `koralle`, `bernstein`, `eis`,
  `flieder`, `graphit`). Der Nacht/Tag-Schalter oben wechselt zwischen Zitrus und Tag (und merkt sich die zuletzt gewählte Farbe);
  die sieben Farb-Chips in der Laden-Szene färben Seite, Hero-Bild und 3D-Logo um. Die Wahl wird im Browser gemerkt.
- **Handy zuerst:** getestet bei 390×844 und 360×740: Touch-Wischen im angepinnten Hero, Tippflächen ≥ 44 px, kein seitliches
  Scrollen, `svh`-Einheiten, Safe-Area-Abstände.
