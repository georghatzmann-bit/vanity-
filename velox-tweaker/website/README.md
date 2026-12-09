# VELOX-Website

Die offizielle Seite von VELOX: eine reine statische Website (HTML, CSS, JavaScript). Kein Build,
keine fremden Server, keine Cookies, kein Tracking. Läuft auf GitHub Pages, Netlify, Cloudflare Pages
oder jedem anderen Webspace.

## Was hier drin ist

| Datei | Inhalt |
|---|---|
| `index.html` | Startseite als **ein durchgehender Film** (Redesign zu VELOX 2.1): acht Kapitel, je eine Überschrift (2–5 Wörter) und eine kurze Zeile – Zündung, KI-Spiel-Tuner, Gaming Lab, PC-Doktor, Pakete, Farben, Alles rückgängig, Download. Jedes Kapitel hat ein kleines Klick-/Touch-Spielzeug. Darunter nur eine winzige Fußzeile |
| `faq.html` | Alles, was nicht in den Film passt: Installieren (mit SmartScreen-Hinweis und Systemvoraussetzungen), häufige Fragen, Vergleich „Selbst machen oder VELOX“, Sicherheit, Zahlen und der **Changelog** |
| `bios.html` | Die Handy-Checkliste zum BIOS-Optimierer (öffnet sich über den QR-Code in VELOX) |
| `impressum.html`, `datenschutz.html` | **Vorlagen** – müssen vor dem Veröffentlichen ausgefüllt werden (siehe unten) |
| `404.html` | Seite für falsche Links |
| `sw.js` | Offline-Speicher nur für die BIOS-Checkliste |
| `brand-v2/` | Eingefrorener Stand des 2.x-Markenkits (Versatz) bis zum Neubau der Seite für VELOX 3 (Schritt E). **Nicht ändern.** Das Kit der App ist `velox-tweaker/brand/` |
| `assets/js/config.js` | **Version, Download-Link, Größe** – hier änderst du sie |
| `assets/css/`, `assets/js/` | Aussehen und Verhalten |
| `assets/img/app/` | Echte App-Screenshots (WebP, 1360 und 760 px) – erzeugt von `tools/capture-screens.mjs` |
| `assets/img/hero-*.webp` | Hero-Standbild (ohne WebGL, ohne JavaScript, bei „Bewegung reduzieren“) – erzeugt von `tools/capture-hero.mjs` aus der echten 3D-Szene |
| `assets/img/` | außerdem Handy-Bild und Vorschaubild für Social Media (`og.png`) |
| `assets/js/film/` | `film.js` (Scroll-Film: ein Wert `f` aus der Scroll-Position, Kapitel, Schnitte, HUD, Wischen, Tastatur, Ton), `widgets.js` (die Spielzeuge: Tuner-Demo, Frametime-Kurve, App-Fenster, Farben, Pakete, Zurückspulen, Download-Knopf), `scene.js` (die eine WebGL-Welt) |
| `assets/vendor/three/` | three.js r170 (MIT-Lizenz, Datei `LICENSE`), lokal – kein CDN. Wird erst nach dem ersten Bild nachgeladen |
| `assets/css/film.css`, `faq.css`, `accents.css` | Film-Layout; Zusatz-Stile der FAQ-Seite; `accents.css` wird **erzeugt** (nicht von Hand ändern) |
| `assets/data/stats.json` | **erzeugt** aus `velox-tweaker/data/` und `brand/themes.css` – alle Zahlen und Farbthemen der Seite |
| `tools/` | `build-stats.mjs`, `capture-screens.mjs`, `capture-hero.mjs` |
| `assets/data/bios/recommendations.json` | Kopie von `velox-tweaker/data/bios/recommendations.json` (Texte der BIOS-Checkliste) |
| `tests/` | Automatische Tests und Bild-Erzeugung (werden nicht gebraucht, um die Seite zu zeigen) |

## Bevor die Seite online geht – das musst du ausfüllen

1. **Impressum** (`impressum.html`): Name, Anschrift, E-Mail und ein zweiter Kontaktweg
   (Telefon oder Kontaktformular). In Deutschland Pflicht (§ 5 DDG). Alle gelb markierten
   `[Platzhalter]` ersetzen und danach den gelben Kasten oben löschen.
2. **Datenschutz** (`datenschutz.html`): Name, Anschrift, E-Mail, die zuständige
   Datenschutz-Aufsichtsbehörde, das Datum („Stand“). Beim Hosting nur den Absatz stehen lassen,
   den du wirklich nutzt (GitHub Pages, Netlify oder Cloudflare). Dann den gelben Kasten löschen.
3. Keine Rechtsberatung: Wenn du unsicher bist, lass beide Seiten kurz prüfen.

## Was du bei einem neuen Release änderst

1. **Version und Download-Link:** in `assets/js/config.js` (`version`, `download`, `size`).
   Die gleiche Versionsnummer steht als Rückfall (für Besucher ohne JavaScript) auch noch in `index.html`
   und `faq.html` – einfach mit „Suchen und Ersetzen“ `2.1.0` durch die neue Nummer ersetzen.
   Der Test (`tests/site-test.mjs`) meldet, wenn etwas nicht zusammenpasst – auch, wenn die Nummer
   nicht zu `velox-tweaker/VERSION` passt.
2. **Changelog:** in `faq.html` im Abschnitt `id="changelog"` einen neuen Eintrag oben einfügen und
   `latest` vom alten zum neuen Eintrag verschieben.
3. **Download-Link:** Er zeigt im Moment auf den Branch `claude/new-session-apxmkj`. Wenn alles in
   `main` landet, wird daraus
   `https://github.com/georghatzmann-bit/vanity-/raw/main/velox-tweaker/dist/VeloxSetup.exe`
   (in `config.js` **und** in `index.html` / `faq.html` ersetzen). Noch besser auf Dauer: eine GitHub-Release mit
   der `VeloxSetup.exe` als Anhang, dann den Release-Link nehmen.
4. **Zahlen** (474 Tweaks, 9 Presets, 636 Detweak-Stellen, 293/171/10 Risiko-Stufen, 37 Reinigungs­ziele,
   14 Reparatur-Werkzeuge) kommen aus `velox-tweaker/data/`. Ändert sich der Katalog, sagt dir der
   Test genau, welche Zahl auf der Seite nicht mehr stimmt (Elemente mit `data-count="…"` im Abschnitt „In Zahlen“
   von `faq.html`, die Balken-Anteile in `assets/css/site.css` bei `.riskbar-track`). Der Film selbst zeigt nur
   wenige Zahlen (Spiel-Profile, Module, Farbthemen); `film.js` füllt sie aus `stats.json`.
5. **BIOS-Texte geändert?** `velox-tweaker/data/bios/recommendations.json` wieder nach
   `assets/data/bios/recommendations.json` kopieren.
6. **Neue Screenshots?** Aus `velox-tweaker/tests/ui/screenshots/` (neu erzeugen mit
   `node tests/ui/run-ui-tests.mjs --mock`), zuschneiden, damit keine Meldungen unten rechts drauf
   sind, und als WebP speichern, zum Beispiel:
   `convert state-tweak-details.png -crop 1360x845+0+0 +repage -quality 82 assets/img/tweaks-1360.webp`
   und eine kleine Version mit `-resize 760x` als `tweaks-760.webp`.

## Die Adresse der Seite (Site-URL)

Voreingestellt ist `https://georghatzmann-bit.github.io/vanity-/` (GitHub Pages, siehe Weg A unten).
Nimmst du eine andere Adresse, ändere sie hier:

- `index.html` oben: `canonical`, `og:url` und `og:image` (Suchen und Ersetzen der alten Adresse).
- `404.html`: `<base href="/vanity-/">` – das ist der Ordner der Seite auf dem Server. Bei einer
  eigenen Domain oder Netlify/Cloudflare wird daraus `<base href="/">`.
- **In der App:** Der QR-Code des BIOS-Optimierers muss auf `<deine Adresse>/bios.html` zeigen.
  Das ist die Konstante `VELOX_SITE` in `velox-tweaker/ui/js/pages/bios.js`
  (zum Beispiel `https://georghatzmann-bit.github.io/vanity-/bios.html`).

## Veröffentlichen

**Wichtig:** GitHub Pages kann eine Seite nur aus dem **obersten Ordner** (`/`) oder aus dem Ordner
**`/docs`** eines Branches zeigen. `velox-tweaker/website` direkt auszuwählen geht nicht. Kostenlos
geht GitHub Pages nur bei einem **öffentlichen** Repository. Du hast diese Möglichkeiten:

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
`https://georghatzmann-bit.github.io/vanity-/` erreichbar. Bei jeder Änderung die drei Befehle
wiederholen.

### Weg B: in den Ordner `/docs` kopieren

Den **Inhalt** von `velox-tweaker/website` (nicht den Ordner selbst) in einen Ordner `docs` ganz oben
im Repository kopieren, committen und pushen. Dann **Settings → Pages → Branch `main`, Ordner
`/docs` → Save.** Nachteil: Die Seite liegt dann doppelt im Repository, und du musst nach jeder
Änderung wieder kopieren.

### Weg C: Netlify oder Cloudflare Pages (Drag & Drop, ohne Git)

- **Netlify:** auf <https://app.netlify.com/drop> den Ordner `website` ins Browserfenster ziehen.
- **Cloudflare Pages:** Workers & Pages → Erstellen → Pages → „Direct Upload“ → Ordner hochladen.

Danach in `404.html` `<base href="/">` setzen und die Site-URL wie oben beschrieben anpassen. Eine
eigene Domain (zum Beispiel `velox-tweaker.de`) kannst du bei allen drei Anbietern in den
Einstellungen verbinden.

### Für Fortgeschrittene: GitHub Actions

Unter **Settings → Pages → Source: „GitHub Actions“** kann ein kleiner Workflow den Ordner bei jedem
Push automatisch veröffentlichen. Datei `.github/workflows/pages.yml`:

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

Die Seite braucht einen kleinen Webserver – per Doppelklick auf `index.html` startet die Animation
nicht (der Browser verbietet dort Module) und die BIOS-Checkliste lädt ihre Texte nicht. So geht es:

```
cd velox-tweaker/website
python -m http.server 8000        # dann http://localhost:8000/ öffnen
```

Tests (Playwright mit Chromium; prüft alle Seiten hell/dunkel auf PC und Handy, Links, Zahlen,
Version, den Film (Textmenge pro Kapitel, jede Klick-Funktion mit Maus, Touch und Tastatur, Wischen, Download-Halten),
Rückfälle (ohne JavaScript/WebGL, reduzierte Bewegung), BIOS-Checkliste inkl. Offline-Betrieb, und speichert
Screenshots in `tests/screenshots/`):

```
node velox-tweaker/website/tests/site-test.mjs
node velox-tweaker/website/tests/make-assets.mjs   # Handy-Bild und og.png neu erzeugen
node velox-tweaker/brand/tools/check-copies.mjs    # brand/-Kopien noch identisch?
```

## Regeln, damit die Seite sicher und schnell bleibt

- Keine fremden Schriften, Skripte oder Bilder von anderen Servern, keine Statistik-Dienste.
- Kein JavaScript oder CSS direkt im HTML (die Seiten haben eine strenge Content-Security-Policy).
- Keine erfundenen Bewertungen, Nutzerzahlen, Siegel oder FPS-Versprechen.
- Orange (`#FF5A1F`) nur für die Haupt-Knöpfe, den Fokus-Rahmen und die kleinen „Schnitt“-Striche.


## Der Film – so ist er gebaut (Redesign zu VELOX 2.1)

Die Seite ist ein einziger, durchgehender Film. Wenig Text, große Schrift, viel Bild – für Handy und PC.

- **Ein Film, eine Welt:** Eine feste Leinwand (WebGL, three.js lokal) hinter allem. Die Welt „endet“ nie: ein
  Partikelfeld, das von Kapitel zu Kapitel seine Form wechselt (Feld → Netz → Kamm → Radar → Sockel → Ring →
  Zifferblatt → Kern), dazu die Kamera, die den Weg abfliegt. Das VELOX-Zeichen (jeder Buchstabe einmal geschnitten)
  zündet im ersten Kapitel; scrollen öffnet den Schnitt, die Kamera fliegt durch das Licht.
- **Scroll = Zeit:** `film.js` macht aus der Scroll-Position eine einzige Zahl `f` (0..7). Ganze Zahlen = Kapitel
  „hält“ (hier kann man spielen), dazwischen läuft ein Schnitt (Speedlines, Klinge, Ring; Überschrift-Hälften gleiten
  durcheinander). Alles andere (HUD, Wörter, Spielzeuge) ist eine reine Funktion von `f` – rückwärts scrollen spielt
  den Film rückwärts. Längen der Kapitel: `LEN` in `film.js`.
- **HUD:** Timecode, Kapitelname und acht Kapitel-Punkte auf einer Zeitleiste (antippen = springen).
- **Klick-/Touch-Funktionen** (Maus, Touch und Tastatur): Hero antippen = Funken + Stoßwelle, halten = aufladen,
  ziehen = Logo kippen; Pfeiltasten und Wischen links/rechts = Kapitel; KI-Tuner-Demo; Frametime-Kurve durchfahren;
  App-Fenster antippen = nächster echter Screenshot (Flug durch das alte Bild); Pakete antippen = 3D-Blöcke stapeln
  mit Zähler; Farbpunkt antippen = alles umfärben (UI + 3D + App-Fenster, Welle, wird gemerkt); Zurückspulen;
  Download-Knopf 0,6 s halten (oder einfach klicken / Enter). Vibration (`navigator.vibrate`), wo es geht; Ton-Schalter
  (standardmäßig aus) mit selbst erzeugtem Zündungs-Ton.
- **Kapitel = `<section class="scene" data-scene>`** mit genau einer Überschrift (`.ttl`) und einer Zeile (`.line`),
  dazu optional ein Spielzeug (`.widget`). Neue Kapitel: Abschnitt in `index.html` ergänzen, `LEN`, `CUTS` in `film.js`
  und eine Formation in `scene.js` (`makeForms`) anpassen.
- **Farben:** `html[data-accent="cyber"]` färbt Seite und 3D-Welt mit den Farbthemen der App um (`accents.css`, erzeugt
  aus `brand/themes.css`). Die Wahl wird im Browser gemerkt. Hell/Dunkel (Knopf oben) wirkt auch im Film.
- **Ohne Film:** Ohne JavaScript, bei „Bewegung reduzieren“ oder ohne WebGL gibt es Rückfälle: ohne JavaScript und bei
  „Bewegung reduzieren“ eine normale, lesbare Seite mit denselben acht kurzen Texten (bei „Bewegung reduzieren“ laufen
  die Spielzeuge ohne Animation, three.js wird nicht einmal geladen); ohne WebGL läuft der Film mit DOM-Effekten, HUD
  und Spielzeugen auf dunklem Grund mit dem Hero-Standbild.
- **Handy zuerst:** Getestet bei 390×844 und 360×740: gepinnte Szenen funktionieren per Touch, 3D mit niedrigerem
  Pixel-Verhältnis (max. 1,25), Tippflächen ≥ 44 px, kein seitliches Scrollen, `svh`-Einheiten, Safe-Area-Abstände.
- **Leistung:** Pixel-Verhältnis der Leinwand maximal 1,6 (Handy 1,25); sinkt die Bildrate, nimmt die Welt automatisch
  Qualität zurück (weniger Partikel, kleinere Auflösung). Eigenes JavaScript klein (Test: < 250 KB gzip ohne
  three.js), three.js wird erst nach dem ersten Bild nachgeladen, Bilder höchstens 150 KB.
- **Ehrlich:** Keine erfundenen Zahlen. Die Tuner-Demo sagt „Demo – keine Messung“, die Kurve im Gaming Lab ist als
  „Beispielkurve“ beschriftet, die App-Fenster stammen aus dem Testmodus („Beispieldaten“).

## Vor jedem Release erneuern

```
node velox-tweaker/website/tools/capture-screens.mjs     # alle App-Seiten neu fotografieren (Mock-Backend, ändert nichts)
node velox-tweaker/website/tools/capture-hero.mjs        # Hero-Standbild aus der 3D-Welt (?poster)
node velox-tweaker/website/tools/build-stats.mjs         # Zahlen + Farbthemen aus data/ und brand/
node velox-tweaker/website/tests/site-test.mjs           # alles prüfen (Screenshots in tests/screenshots/)
```
`capture-screens.mjs <name> …` fotografiert nur einzelne Bilder, `--list` zeigt alle. Braucht ImageMagick (`convert`).
