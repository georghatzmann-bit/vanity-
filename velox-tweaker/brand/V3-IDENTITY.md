# VELOX 3 – Identität

Stand 2026-12-08 · Autor: Brand/UX-Design (Schritt A des v3-Plans) · Dateien: `brand/v3/` (Logo, Schriften, Style-Tile)

VELOX 3 ist ein neues Produkt, kein neuer Anstrich. Nichts aus v2 (Schwarz-Rot/Orange, "Versatz"-Logo, Funken-Intro) wird übernommen. Diese Datei ist der Vertrag für die Schritte B bis F.

## 0. Recherche (echte Quellen, nichts kopiert)

Gesehen und ausgewertet wurden Linear, Raycast, Wooting, Logitech G HUB, Razer Synapse 4 sowie Studien und Kritiken zum "KI-Look". Wir übernehmen **Prinzipien**, keine Logos, Texte oder Bilder.

| Erkenntnis | Quelle |
|---|---|
| Entwickler-Tools mit starker Wirkung: wenig Text, ein klarer Titel, ein knapper Untertitel, ein großer Knopf plus ein leiser zweiter. Zentrierte Heros dominieren; "kein Verkaufsgeschwätz", keine blinkenden Interaktionen am Anfang, stattdessen saubere Typografie und Abstände. Soziale Beweise: lieber ein einziges echtes Zitat als ein Logo-Karussell. FAQ ist der einzige Pflichtblock am Ende. | Evil Martians, "We studied 100 dev tool landing pages": https://evilmartians.com/chronicles/we-studied-100-devtool-landing-pages-here-is-what-actually-works-in-2025 |
| Linear-Startseite: Seite wird von echten Produktansichten getragen, Abschnitte kurz (Titel, 2–3 Sätze, ein Link), Änderungsprotokoll als kompakte Liste, ein Schluss-Aufruf. Kaum Fließtext. | https://linear.app/ |
| Raycast: sehr wenig Text je Block, ein Gedanke pro Abschnitt, weite Abstände, Tastatur-Grafik als Wiedererkennung statt Stockbilder, knackig-lockere Überschriften. | https://www.raycast.com/ |
| Wooting (Gamer-Hardware): Hero oft nur ein Titel und eine Zeile ("Ever better"), Produktkarten mit Name, einem Satz und drei Kurzdaten; zurückhaltender, direkter Ton; luftiger Hauptteil, dichter Fußbereich. Der RGB-Glow ist dort Produktfoto, nicht Seitenstil. | https://wooting.io/ |
| Peripherie-Software: Logitech G HUB wurde bei Neustart für flache Optik, viel Leerraum und Klartext statt Symbol-Gewimmel gelobt; Razer Synapse 4 wurde komplett neu geschrieben mit dem Ziel "weniger Klicks, mehr Information auf dem Schirm". Trend zu schlanker, geführter Ersteinrichtung (Wootility: "Guided Device Onboarding"). | https://pcgamer.com/logitech-replaces-its-old-gaming-software-with-the-snazzy-new-g-hub · https://press.razer.com/?p=5715 · https://wooting.io/wootility/changelogs/5.2.5 |
| Gelobte Tech-Seiten 2026: dunkle, ruhige Fläche, ein Fokus-Element, kurze gestapelte Textzeilen, **eine** knallige Akzentfarbe und ein Knopf in genau dieser Farbe; Bewegung nur dort, wo sie einen Ablauf erklärt, nie auf Lesetext; Pause-Schalter bei Autoplay. | https://www.framer.com/blog/tech-website-design-examples/ |
| Warum Seiten "nach KI" aussehen: Standard-Palette (Tailwind indigo/slate), immer gleiche Abfolge Hero > Feature-Raster > Zitate > Preise > FAQ, zentrierte Mitte, eine Standardschrift (Inter), überall große Radien plus Schlagschatten, Platzhalter-Texte ("Empower your team"), Violett-Verläufe, Glas-Karten. Gegenmittel: eigene Palette, asymmetrische Aufteilung, zwei Schriften bewusst gepaart, **ein** Radius und Rahmen statt Schatten, konkrete Aussagen mit Zahlen, laut vorlesen. | https://dev.to/alanwest/how-to-fix-the-ai-generated-look-in-your-frontend-1ahh · https://dev.to/alanwest/why-every-ai-built-website-looks-the-same-blame-tailwinds-indigo-500-3h2p |
| Farbdrift: Modelle landen auffällig oft bei Blau-Violett (um 240° Farbwinkel); Autor empfiehlt, bewusst außerhalb Blau-Violett zu wählen und Mitteltöne von Hand zu prüfen. (Die Zahl 95,4 % ist eine Eigenmessung eines Autors, nicht belastbar; die Richtung ist plausibel.) | https://dev.to/kenimo49/why-ai-generated-uis-are-all-the-same-color-and-the-data-to-prove-it-12oe |
| Schriftlizenzen: Bricolage Grotesque und Hanken Grotesk stehen unter SIL Open Font License 1.1 (Lizenztexte liegen in `brand/v3/fonts/`). | https://github.com/ateliertriay/bricolage · https://fontsource.org/fonts/hanken-grotesk/about |

**Was wir daraus machen (fünf Regeln):** (1) pro Bildschirm ein Fokus, (2) eine Akzentfarbe, die nur dort steht, wo geklickt wird, (3) Rahmen statt Schatten, ein Radiussystem, (4) Bewegung nur zur Erklärung, (5) jeder Satz konkret und kurz.

## a) Konzept in fünf Zeilen

1. **Name der Linie: "Zitrus auf Tinte".** Ein tiefes, leicht grünliches Dunkel und ein einziges, scharfes Zitronengelb-Grün: wie ein Marker auf einem Schaltplan.
2. **Haltung:** ruhig, präzise, ein bisschen frech. Das Produkt führt dich an der Hand (Einfach) oder lässt dich schrauben (Profi), schreit aber nie.
3. **Zeichen:** ein V, dessen rechte Spitze abgeschnitten und einen Schritt vorausgerückt ist. "Schnitt" = der Moment, in dem etwas schneller wird.
4. **Bewegung:** alles rastet ein ("Einrasten"): schneller Anlauf, weiches Ausrollen, nie wackeln, nie leuchten.
5. **Ton:** Du-Form, kurze Sätze, Zahlen statt Versprechen ("12 sichere Anpassungen", nicht "maximale Leistung").

## b) Farben

Gewählt, weil: Grün-Gelb (Farbwinkel ca. 68°) liegt weit entfernt vom KI-Standard (Blau-Violett 240°), ist weder Schwarz-Rot noch Schwarz-Orange noch Violett-Verlauf, und hat auf Dunkel einen Kontrast von 15:1. Der helle Modus kehrt das Prinzip um: Tinte wird zur Fläche des Hauptknopfs, Zitrus wird zur Aufschrift (13:1), und für Textakzente gibt es "Moos".

### Nacht (Standard) und Tag

| Rolle | Nacht | Tag |
|---|---|---|
| Grund `--bg` | #09120F Tinte | #F3F1E8 Knochen |
| Fläche 1 `--s1` | #0E1A16 | #FBFAF4 |
| Fläche 2 `--s2` | #14231E | #EAE8DB |
| Fläche 3 `--s3` | #1B2E28 | #DFDCCB |
| Linie `--line` (Dekor) | #223730 | #D6D3C3 |
| Linie stark `--line-strong` (Eingaberahmen, 3:1) | #5D7B6C | #727F71 |
| Text | #EAF2ED | #12201A |
| Text 2 | #A3B8AE | #475A50 |
| Text 3 (Hinweise, noch AA) | #81998D | #53645A |
| Akzent "Zitrus" | #D6F23E | #D6F23E (nur als Fläche mit Tinte-Schrift) |
| Akzent als Text | #D6F23E | #445A00 "Moos" |
| Tinte auf Zitrus | #0A130B | #0A130B |
| OK / Achtung / Fehler / Info | #4DDB9A / #F4B03A / #FF7468 / #5DC8E8 | #08604E / #794C05 / #A61511 / #0D5B76 |

### Kontrasttabelle (berechnet mit WCAG-2.x-Formel, Skript `node`; Ziel AA: 4,5 für Text, 3 für Bedienelemente)

| Paar | Vorder | Hinter | Verhältnis | Ergebnis (Ziel) |
|---|---|---|---|---|
| Dunkel: Text auf Grund | #EAF2ED | #09120F | 16.67 | ok (4.5) |
| Dunkel: Text auf Fläche 2 | #EAF2ED | #14231E | 14.29 | ok (4.5) |
| Dunkel: Text-2 auf Grund | #A3B8AE | #09120F | 9.07 | ok (4.5) |
| Dunkel: Text-2 auf Fläche 2 | #A3B8AE | #14231E | 7.78 | ok (4.5) |
| Dunkel: Text-3 auf Grund | #81998D | #09120F | 6.22 | ok (4.5) |
| Dunkel: Text-3 auf Fläche 1 | #81998D | #0E1A16 | 5.84 | ok (4.5) |
| Dunkel: OK auf Grund | #4DDB9A | #09120F | 10.78 | ok (4.5) |
| Dunkel: Warn auf Grund | #F4B03A | #09120F | 10.06 | ok (4.5) |
| Dunkel: Fehler auf Grund | #FF7468 | #09120F | 7.19 | ok (4.5) |
| Dunkel: Info auf Grund | #5DC8E8 | #09120F | 9.86 | ok (4.5) |
| Dunkel: Eingabe-Rahmen (stark) auf Grund | #5D7B6C | #09120F | 4.09 | ok (3) |
| Dunkel: Button-Text (Tinte) auf Akzent | #0A130B | #D6F23E | 14.97 | ok (4.5) |
| Hell: Text auf Grund | #12201A | #F3F1E8 | 14.88 | ok (4.5) |
| Hell: Text auf Fläche 2 | #12201A | #EAE8DB | 13.68 | ok (4.5) |
| Hell: Text-2 auf Grund | #475A50 | #F3F1E8 | 6.52 | ok (4.5) |
| Hell: Text-2 auf Fläche 2 | #475A50 | #EAE8DB | 6.00 | ok (4.5) |
| Hell: Text-3 auf Grund | #53645A | #F3F1E8 | 5.56 | ok (4.5) |
| Hell: Text-3 auf Fläche 1 | #53645A | #FBFAF4 | 6.02 | ok (4.5) |
| Hell: OK auf Grund | #08604E | #F3F1E8 | 6.64 | ok (4.5) |
| Hell: Warn auf Grund | #794C05 | #F3F1E8 | 6.51 | ok (4.5) |
| Hell: Fehler auf Grund | #A61511 | #F3F1E8 | 6.78 | ok (4.5) |
| Hell: Info auf Grund | #0D5B76 | #F3F1E8 | 6.69 | ok (4.5) |
| Hell: Eingabe-Rahmen (stark) auf Grund | #727F71 | #F3F1E8 | 3.72 | ok (3) |
| Hell: Button-Text (Tinte) auf Akzent | #0A130B | #D6F23E | 14.97 | ok (4.5) |
| Dunkel: Akzent als Text auf Grund | #D6F23E | #09120F | 15.05 | ok (4.5) |
| Dunkel: Akzent als Text auf Fläche 2 | #D6F23E | #14231E | 12.90 | ok (4.5) |
| Hell: Akzent-Text (Moos) auf Grund | #445A00 | #F3F1E8 | 6.85 | ok (4.5) |
| Hell: Akzent-Text auf Fläche 1 | #445A00 | #FBFAF4 | 7.42 | ok (4.5) |
| Hell: Primär-Button (Tinte) gegen Grund | #12201A | #F3F1E8 | 14.88 | ok (3) |
| Hell: Citron-Text auf Tinten-Button | #D6F23E | #12201A | 13.33 | ok (4.5) |
| Dunkel: Akzent-Fläche gegen Grund (UI 3:1) | #D6F23E | #09120F | 15.05 | ok (3) |
| Thema Lagune: Text | #E6F4F3 | #071214 | 16.82 | ok (4.5) |
| Thema Lagune: Text-2 | #9DBDBB | #071214 | 9.43 | ok (4.5) |
| Thema Lagune: Akzent auf Grund | #46D6D0 | #071214 | 10.66 | ok (4.5) |
| Thema Lagune: Tinte auf Akzent | #041413 | #46D6D0 | 10.58 | ok (4.5) |
| Thema Koralle: Text | #F6EDE8 | #130E0C | 16.61 | ok (4.5) |
| Thema Koralle: Text-2 | #BBA79D | #130E0C | 8.33 | ok (4.5) |
| Thema Koralle: Akzent auf Grund | #FF8466 | #130E0C | 7.98 | ok (4.5) |
| Thema Koralle: Tinte auf Akzent | #1A0A05 | #FF8466 | 8.03 | ok (4.5) |
| Thema Bernstein: Text | #F5F0E3 | #120F08 | 16.82 | ok (4.5) |
| Thema Bernstein: Text-2 | #B8AE93 | #120F08 | 8.67 | ok (4.5) |
| Thema Bernstein: Akzent auf Grund | #FFB938 | #120F08 | 11.16 | ok (4.5) |
| Thema Bernstein: Tinte auf Akzent | #1A1003 | #FFB938 | 10.94 | ok (4.5) |
| Thema Eis: Text | #E8F1F8 | #0A1118 | 16.60 | ok (4.5) |
| Thema Eis: Text-2 | #9FB3C4 | #0A1118 | 8.79 | ok (4.5) |
| Thema Eis: Akzent auf Grund | #8FD0FF | #0A1118 | 11.42 | ok (4.5) |
| Thema Eis: Tinte auf Akzent | #051018 | #8FD0FF | 11.55 | ok (4.5) |
| Thema Flieder: Text | #EFEBF6 | #110F16 | 16.20 | ok (4.5) |
| Thema Flieder: Text-2 | #ADA5BF | #110F16 | 8.07 | ok (4.5) |
| Thema Flieder: Akzent auf Grund | #C7ACFF | #110F16 | 9.76 | ok (4.5) |
| Thema Flieder: Tinte auf Akzent | #120A22 | #C7ACFF | 9.86 | ok (4.5) |
| Thema Graphit: Text | #ECEFED | #0D0F0E | 16.61 | ok (4.5) |
| Thema Graphit: Text-2 | #A2A9A5 | #0D0F0E | 8.02 | ok (4.5) |
| Thema Graphit: Akzent auf Grund | #E9EDEA | #0D0F0E | 16.27 | ok (4.5) |
| Thema Graphit: Tinte auf Akzent | #0B0D0C | #E9EDEA | 16.49 | ok (4.5) |


Der einzige bewusst nicht erfüllte Fall wäre Zitrus-Fläche gegen hellen Grund (1,12:1). Deshalb ist im hellen Modus der Hauptknopf **Tinte mit Zitrus-Schrift** (14,9:1 gegen den Grund), nie Zitrus auf Weiß.

### Kontrast in der App (VELOX 4.2)

Die Tabelle oben rechnet Paare aus der Farbtabelle. Seit 4.2 wird **gemessen, was die App wirklich malt**: `tests/ui` "Kontrast: alle Seiten und Zustände in ... erreichen WCAG AA" läuft in allen acht Farbwelten (und vier "Eigene Farbe"-Fällen) über jede Seite und jeden Zustand, den ein Mensch sieht (Seiten mit aufgeklappten Zeilen und Abschnitten, Vorgemerkt-Leiste, Vorschau-Schublade, Suche, "Dein Plan", Hinweis-Punkte, Toasts in allen Arten, Dialoge, Fortschrittsfenster), nimmt jeden sichtbaren Text, den Wert und Platzhalter jedes Feldes, die Rahmen von Feldern und Schaltern, Knopf- und Schalter-Symbole und rechnet gegen den **tatsächlichen Hintergrund** (Hintergründe der Vorfahren mit Alpha übereinander gerechnet, Deckkraft, Verläufe mit der schlechtesten Stufe). Verlangt: 4,5:1 für Text, 3:1 für große Schrift (ab 24 px oder 18,66 px fett), Bedienelemente, Rahmen, Symbole; ausgeschaltete Knöpfe (WCAG nimmt sie aus) trotzdem 3:1. Einzige Ausnahme: die riesigen Anfangsbuchstaben hinter einem Spiel-Cover ohne Bild (`.gc-initials`, sagen dasselbe wie der Titel davor).

Was die Messung vor 4.2 fand (368 Verstöße über die acht Farbwelten, Zitrus 18, Tag 60) und wie es an der Quelle behoben ist:

- **Die Flächen der sechs abgeleiteten Farbwelten waren zu hell.** Fläche 2 und 3 wurden mit 14 % und 28 % des Textes über Fläche 1 gemischt (Zitrus selbst: 3,5 % und 8 %): Auswahl- und Hover-Flächen waren mittelgraue Töne (Lagune `#49585A`), auf denen Text 2 nur 3,2 bis 3,7:1 hatte. Jetzt 3,5 % / 8 % wie bei Zitrus.
- **Text 3 und Rahmen auf allen vier Flächen**, Statusfarben auch auf ihrem eigenen 12-%-Ton (Risiko-Marken): der Generator (`brand/src/build-themes.mjs`, Schritt "fit") schiebt Text 3, die Statusfarben und den starken Rahmen entlang ihrer Helligkeit (gleicher Farbton, gleiche Sättigung), bis sie 4,55:1 (Rahmen 3,05:1) auf Grund, Fläche 1, 2 und 3 halten; Zitrus ändert sich dabei nur um Text 3 (`#7C9488` zu `#81998D`) und den Rahmen um eine Stufe. Auf Tag werden Ok / Achtung / Fehler / Info dunkler (`#08604E`, `#794C05`, `#A61511`, `#0D5B76`; vorher 4,2:1 auf dem eigenen Ton), das Moos minimal gelber (`#3E5A06` zu `#445A00`, damit Ok vom Moos mindestens 20 CIEDE2000 entfernt bleibt). Koralle: das Risiko-Rot wird heller (`#EF4988` zu `#FB5492`). Der Generator prüft all das nun selbst.
- **CSS:** Eingaberahmen im Profil-Teilen nahmen die Dekorlinie (1,4:1) statt der starken (3:1); Platzhalter hatten das Grau des Browsers (3,9:1) statt Text 3; Zitrus als Schriftfarbe (`color: var(--accent)`) steht jetzt überall als `--accent-text` (auf Tag Moos statt Zitrus auf Hell: 1,1:1); der Schritt-Punkt des Tuners nahm die Seitenfarbe als Schrift auf Zitrus (auf Tag hell auf hell: 1,1:1); ausgeschaltete Knöpfe stehen bei 0,7 Deckkraft (der Hauptknopf wird dabei neutral: Text 3 auf Fläche 3, 4,5:1 in jeder Farbwelt, statt gedimmtes Zitrus mit Tinte), Schalter, Haken und Zeilen, die per Deckkraft abgedunkelt waren, zwischen 0,55 und 0,94; nicht gewählte BIOS-Punkte werden über die Titelfarbe leise statt über Deckkraft.
- "Eigene Farbe" prüft Text 2 / 3 jetzt auch auf Fläche 3.

### Fertige CSS-Variablen

```css
:root{
  /* Nacht = Standard */
  --bg:#09120F; --s1:#0E1A16; --s2:#14231E; --s3:#1B2E28;
  --line:#223730; --line-strong:#5D7B6C;
  --text:#EAF2ED; --text-2:#A3B8AE; --text-3:#81998D;
  --accent:#D6F23E; --accent-text:#D6F23E; --accent-ink:#0A130B;
  --btn-bg:#D6F23E; --btn-fg:#0A130B;
  --ok:#4DDB9A; --warn:#F4B03A; --danger:#FF7468; --info:#5DC8E8;
  --r-s:8px; --r-m:12px; --r-l:20px;
}
:root[data-theme="tag"]{
  --bg:#F3F1E8; --s1:#FBFAF4; --s2:#EAE8DB; --s3:#DFDCCB;
  --line:#D6D3C3; --line-strong:#727F71;
  --text:#12201A; --text-2:#475A50; --text-3:#53645A;
  --accent:#D6F23E; --accent-text:#445A00; --accent-ink:#0A130B;
  --btn-bg:#12201A; --btn-fg:#D6F23E;
  --ok:#08604E; --warn:#794C05; --danger:#A61511; --info:#0D5B76;
}
```

Regeln: Zitrus steht nur auf Hauptknopf, aktivem Schalter, Fortschritt, Fokusring und dem Zeichen. Keine Verläufe. Kein Glühen. Signalfarben nur für Zustände (nie als Dekor).

### Sechs weitere Themen (aus dem gleichen Gerüst)

| Name | Grund | Fläche 1 | Text | Text 2 | Akzent | Tinte |
|---|---|---|---|---|---|---|
| Lagune | #071214 | #0C1C1F | #E6F4F3 | #9DBDBB | #46D6D0 | #041413 |
| Koralle | #130E0C | #1B1411 | #F6EDE8 | #BBA79D | #FF8466 | #1A0A05 |
| Bernstein | #120F08 | #1A160C | #F5F0E3 | #B8AE93 | #FFB938 | #1A1003 |
| Eis | #0A1118 | #101A24 | #E8F1F8 | #9FB3C4 | #8FD0FF | #051018 |
| Flieder | #110F16 | #181621 | #EFEBF6 | #ADA5BF | #C7ACFF | #120A22 |
| Graphit | #0D0F0E | #151817 | #ECEFED | #A2A9A5 | #E9EDEA | #0B0D0C |

```css
[data-theme="lagune"]{--bg:#071214;--s1:#0C1C1F;--s2:color-mix(in srgb,#0C1C1F 86%,#E6F4F3);--s3:color-mix(in srgb,#0C1C1F 72%,#E6F4F3);--line:color-mix(in srgb,#071214 82%,#E6F4F3);--line-strong:color-mix(in srgb,#071214 55%,#E6F4F3);--text:#E6F4F3;--text-2:#9DBDBB;--text-3:color-mix(in srgb,#9DBDBB 78%,#071214);--accent:#46D6D0;--accent-text:#46D6D0;--accent-ink:#041413;--btn-bg:#46D6D0;--btn-fg:#041413}
[data-theme="koralle"]{--bg:#130E0C;--s1:#1B1411;--s2:color-mix(in srgb,#1B1411 86%,#F6EDE8);--s3:color-mix(in srgb,#1B1411 72%,#F6EDE8);--line:color-mix(in srgb,#130E0C 82%,#F6EDE8);--line-strong:color-mix(in srgb,#130E0C 55%,#F6EDE8);--text:#F6EDE8;--text-2:#BBA79D;--text-3:color-mix(in srgb,#BBA79D 78%,#130E0C);--accent:#FF8466;--accent-text:#FF8466;--accent-ink:#1A0A05;--btn-bg:#FF8466;--btn-fg:#1A0A05}
[data-theme="bernstein"]{--bg:#120F08;--s1:#1A160C;--s2:color-mix(in srgb,#1A160C 86%,#F5F0E3);--s3:color-mix(in srgb,#1A160C 72%,#F5F0E3);--line:color-mix(in srgb,#120F08 82%,#F5F0E3);--line-strong:color-mix(in srgb,#120F08 55%,#F5F0E3);--text:#F5F0E3;--text-2:#B8AE93;--text-3:color-mix(in srgb,#B8AE93 78%,#120F08);--accent:#FFB938;--accent-text:#FFB938;--accent-ink:#1A1003;--btn-bg:#FFB938;--btn-fg:#1A1003}
[data-theme="eis"]{--bg:#0A1118;--s1:#101A24;--s2:color-mix(in srgb,#101A24 86%,#E8F1F8);--s3:color-mix(in srgb,#101A24 72%,#E8F1F8);--line:color-mix(in srgb,#0A1118 82%,#E8F1F8);--line-strong:color-mix(in srgb,#0A1118 55%,#E8F1F8);--text:#E8F1F8;--text-2:#9FB3C4;--text-3:color-mix(in srgb,#9FB3C4 78%,#0A1118);--accent:#8FD0FF;--accent-text:#8FD0FF;--accent-ink:#051018;--btn-bg:#8FD0FF;--btn-fg:#051018}
[data-theme="flieder"]{--bg:#110F16;--s1:#181621;--s2:color-mix(in srgb,#181621 86%,#EFEBF6);--s3:color-mix(in srgb,#181621 72%,#EFEBF6);--line:color-mix(in srgb,#110F16 82%,#EFEBF6);--line-strong:color-mix(in srgb,#110F16 55%,#EFEBF6);--text:#EFEBF6;--text-2:#ADA5BF;--text-3:color-mix(in srgb,#ADA5BF 78%,#110F16);--accent:#C7ACFF;--accent-text:#C7ACFF;--accent-ink:#120A22;--btn-bg:#C7ACFF;--btn-fg:#120A22}
[data-theme="graphit"]{--bg:#0D0F0E;--s1:#151817;--s2:color-mix(in srgb,#151817 86%,#ECEFED);--s3:color-mix(in srgb,#151817 72%,#ECEFED);--line:color-mix(in srgb,#0D0F0E 82%,#ECEFED);--line-strong:color-mix(in srgb,#0D0F0E 55%,#ECEFED);--text:#ECEFED;--text-2:#A2A9A5;--text-3:color-mix(in srgb,#A2A9A5 78%,#0D0F0E);--accent:#E9EDEA;--accent-text:#E9EDEA;--accent-ink:#0B0D0C;--btn-bg:#E9EDEA;--btn-fg:#0B0D0C}
```

Alle sechs bestehen Text, Text 2, Akzent-auf-Grund und Tinte-auf-Akzent mit AA (siehe Tabelle, jeweils 7,9:1 oder besser). Die Signalfarben (OK/Fehler/…) bleiben in allen Themen die der Nacht-Palette. Der Nutzer wählt in Profi unter "Aussehen"; Standard ist immer Zitrus.

## c) Typografie

| Rolle | Schrift | Lizenz | Datei |
|---|---|---|---|
| Titel, Zahlen, Knopfbeschriftung groß | **Bricolage Grotesque** (variabel, 200–800) | SIL OFL 1.1 | `brand/v3/fonts/bricolage-grotesque-latin-wght-normal.woff2` (41 KB) |
| Text, Bedienelemente, Tabellen | **Hanken Grotesk** (variabel, 100–900) | SIL OFL 1.1 | `brand/v3/fonts/hanken-grotesk-latin-wght-normal.woff2` (35 KB) |

Beide lokal einbinden (`@font-face`, `font-display:swap`, `font-weight` als Bereich), nie von Google laden. Fallback: `"Segoe UI Variable Display","Segoe UI",system-ui,sans-serif`. Die Lizenztexte liegen als `OFL-*.txt` daneben; sie müssen im Installer mitgeliefert werden. Nur das lateinische Teilset ist enthalten (reicht für Deutsch/Englisch); Umlaute und ß sind drin.

Für Zahlen in Tabellen und Messwerten: `font-variant-numeric: tabular-nums` (Hanken).

| Stufe | Schrift | Größe / Zeile | Laufweite | Einsatz |
|---|---|---|---|---|
| Display | Bricolage 700 | clamp(44px,7vw,84px) / 0,95 | -0,035em | nur Startseite, Intro |
| Seite | Bricolage 700 | 40 / 1,05 | -0,02em | Seitentitel |
| Abschnitt | Bricolage 600 | 28 / 1,15 | -0,015em | Gruppen |
| Karte | Bricolage 700 | 18 / 1,2 | -0,01em | Kartentitel |
| Einleitung | Hanken 500 | 20 / 1,35 | 0 | Untertitel |
| Text | Hanken 400 | 16 / 1,55 | 0 | Standard (App: 15 erlaubt) |
| Klein | Hanken 400 | 14 / 1,5 | 0 | Hinweise |
| Beschriftung | Hanken 600 | 12 / 1,3 | +0,12em, groß | Eyebrow, Spaltenköpfe |

Verhältnis der Stufen ungefähr 1,25 bis 1,4: wenige, deutliche Sprünge. Keine drei Gewichte nebeneinander.

## d) Logo

Drei Kandidaten liegen als SVG in `brand/v3/candidates/` (je farbig und einfarbig): **Vektor** (asymmetrisches V, rechter Arm höher), **Doppel** (V in V), **Pfeil** (V mit Punkt, wirkt wie Person/Figur), dazu **Schnitt** (Vektor mit abgesetzter Spitze).

**Gewählt: "Schnitt".** Gründe: (1) trägt die Idee "ein Schritt voraus" ohne Pfeil-Klischee, (2) die abgetrennte Spitze ist auch bei 16 px als Kerbe erkennbar und macht das V unverwechselbar, (3) reine Geometrie aus zwei Polygonen, daher einfarbig, geprägt oder gestickt nutzbar, (4) kein Gesicht, kein Auge, kein Blitz, kein Häkchen-Verwechslungsrisiko wie bei anderen Kandidaten ("Takt" und "Bogen" wurden verworfen, weil sie wie Gesicht und Auge lasen), (5) das V ist zugleich der erste Buchstabe des Wortzeichens.

| Datei | Zweck |
|---|---|
| `mark.svg` | Zeichen in Zitrus, transparent, für dunkle Flächen |
| `mark-mono.svg` | Zeichen in `currentColor` (Standard Tinte), für alles Einfarbige |
| `wordmark.svg` | Wortzeichen: V mit Schnitt in Zitrus + ELOX in Off-White, für dunkel |
| `wordmark-light.svg` | komplett in Tinte, für hell |
| `wordmark-mono.svg` | `currentColor` |
| `app-icon.svg` | Tintenfarbenes Quadrat (Radius 15/64) mit Zeichen in Zitrus |

Das Wortzeichen ist **gezeichnet**, nicht gesetzt (E, L, O, X sind Balken und ein eckiger Ring mit Radius 12, gleiche Strichstärke 11 auf Höhe 56), also ohne Schriftabhängigkeit. Mindestgrößen: Zeichen 16 px, Wortzeichen 20 px Höhe. Schutzraum rundum = Breite der Spitze (ca. ein Viertel der Zeichenbreite). Nicht erlaubt: Zeichen drehen, mit Verlauf füllen, mit Schein umgeben, Spitze wieder anfügen, Zitrus auf Weiß.

## e) Bewegungssprache

**Idee "Einrasten":** Dinge kommen schnell an und setzen sich weich. Nie federn, nie wackeln, nie überschwingen.

| Name | Kurve | Wofür |
|---|---|---|
| `--ease-snap` | cubic-bezier(.2,.9,.1,1) | Eintritte, Schalter, Zeichen, alles Wichtige |
| `--ease-soft` | cubic-bezier(.3,0,.1,1) | Farbwechsel, Linien, Hintergründe |
| `--ease-in` | cubic-bezier(.5,0,.9,.4) | nur Austritte |

Dauern: 120 ms (Tastendruck, Hover), 200 ms (Farbe, Seitenwechsel aus), 320 ms (Schalter, Karten), 560 ms (Eintritt großer Dinge). Staffelung 50 ms, höchstens 6 Elemente. Nichts über 700 ms außer dem Intro. Nur `transform` und `opacity` (und `clip-path`, statisch) animieren; nie `filter: blur`, `box-shadow`, `width`, `height`.

**Signatur 1, das CSS-Intro (VELOX 4.1; ab 4.2 die Rückfallebene für das gerenderte Intro; lang 1,8 s, kurz 0,7 s):** ohne Linie und ohne Ladebalken. (1) Das V steht aus dem Boden auf: es kippt um den Fuß (Perspektive, 68° auf 0°), steigt und blendet ein (720 ms). (2) Die **Spitze** setzt bei 360 ms links unten an, beschleunigt und **rastet bei 700 ms ein**: ein kleiner Überschwinger, dann Ruhe. Das ist der "Schnitt", der Moment, der das Zeichen erklärt. (3) Im Klick gibt das ganze Wortzeichen 2 px nach (der Druck), hinter dem Zeichen steht **ein** sanfter Lichtpuls (Zitrus, 760 ms, dann weg) und **eine Lichtkante** läuft über das Zeichen (ein schmales Band, per transform bewegt, auf die Form des Zeichens beschnitten). (4) E, L, O, X steigen im Takt (55 ms Versatz, 500 ms je Buchstabe) aus ihrer Maske; bei 1,1 s läuft die Lichtkante über die Buchstaben (beschnitten auf ihre Form, sie stehen dann schon). (5) Ab 1,4 s kommt, wo geladen wird, der Status ein: ein kleiner Zitrus-Punkt, der Text, bei Messung die Prozentzahl, unten im Fenster, nie unter dem Logo. Die Ruhelage ist das Wortzeichen und sonst nichts. Dann Übergang zur App: **in der App fliegt das Wortzeichen an seinen Platz in der Seitenleiste** (520 ms, snap), der Rest des Bildschirms tritt zurück; ohne sichtbare Seitenleiste blendet das Intro aus (200 ms). Kein Ton-Zwang; Ton nur, wenn der Nutzer ihn einschaltet: Rauschen beim Aufstehen, Klick mit kurzem tiefem Schlag im Einrasten, vier leise Schritte im Takt der Buchstaben, ein heller Hauch zur Lichtkante, zwei Töne zum Schluss.

**Gerendertes Intro (VELOX 4.2, löst das CSS-Intro als erste Wahl ab; dritte Fassung "Linie und Licht", ein Blatt):** Das Intro ist ein vorgerendertes Video (flaches 2D, kein 3D-Metall, keine Partikel), das mit Hardware-Dekodierung läuft und den Hauptthread der Seite nicht braucht. Die erste Fassung (3D-Metall mit Funken, Schockring, Streifen und Kamerafahrt) wirkte "nach KI" und ist ersetzt; die zweite (vier getrennte Wischer mit je eigener Haarlinie, Radial-Lampe im V, breiter Halo) war unruhig und der Glow wirkte milchig. Prinzip der dritten: **ein einziges Motiv**, der Schrägwinkel des Spitzen-Schnitts (Richtung der Kante der abgesetzten Spitze); alles Bewegte läuft entlang seiner Normalen, es gibt ein Licht-Blatt (eine Kante mit Haarlinie), einen weichen Bloom und sonst nichts. Ablauf (lang 2,15 s, ms): 200 bis 940 eine dünne Linie (2,4 px im Bild) zeichnet die Kontur des V vom Fuß aus, beide Seiten zugleich, Kopf als kurzes helleres Stück (kein Funke, kein Punkt); 740 bis 1120 eine Kante flutet das V mit Licht (hell, dann Zitrus; die Kontur existiert nur vor der Kante) und geht mit ihrer Haarlinie aus, sobald sie das V verlässt (keine Linie ohne Form); der Bloom (eng und weit, zwei Unschärfen, wenig Deckkraft) steigt mit; **1230 Klick**: dieselbe Kante schneidet die Spitze mit einer exakten Linie ein (130 ms, sie fängt an der Spitze an und landet dort), hängt einen Atemzug lang und läuft ab 1430 in einem Zug über E L O X, schnell aus dem Schnitt, mit langer weicher Landung (Wisch mit harter Kante, dahinter eine kurze Lichtfahne, die verschwindet; jeder Buchstabe steht danach scharf da); 1680 bis 1990 geht der Bloom aus; **das letzte Bild ist exakt das flache statische Wortzeichen** (Marke und Bone der Farbwelt), die Seite legt ihre eigenen Teile darüber (160 ms Überblendung, kein Sprung). Kurz (0,88 s) ist eine **eigene Fassung**, nicht die lange auf kürzerer Uhr: keine Kontur, das V wird sofort geflutet (40 bis 290), Schnitt bei 330, ein Zug bis 640, Bloom aus bis 760. Der Ton (`sound.js`, `BEATS`/`PLANS.vlong`/`vshort`) liest dieselben Zeiten und ist zurückgenommen: ein leises Rauschen beim Zeichnen (kurz: bei der Flut), EIN präziser Klick mit kleinem Schlag beim Schnitt, ein Hauch beim Zug über die Buchstaben, zwei leise Töne, wenn der letzte Buchstabe landet. **Alle acht Farbwelten haben ihr eigenes Video** (Grund, V und Buchstaben in den Farben der Farbwelt; auf "Tag" ohne Glow, derselbe Film in Tinte); nur "Eigene Farbe", reduzierte Bewegung, ein fehlender Codec, eine zu spät geladene Datei und Fehler laufen mit dem CSS-Intro, das dieselbe Geste auf dem Compositor nachbildet (V steigt, Spitze rastet, ein Blatt gleitet von E L O X: eine Deckfläche in der Grundfarbe mit Haarlinie, nur transform und opacity).

*Quellparameter* (`node brand/tools/render-intro.mjs [--theme all]`, Szene `brand/tools/intro-scene.js`, Canvas 2D in Headless-Chromium, kein GPU nötig): 1280 x 720, 60 Bilder/s, reine Funktion der Zeit (gleiche Eingabe, gleiche Bilder); das Bild ist **1,75 x so breit wie das Wortzeichen** (1 Einheit = 3,2 px, die Box des Wortzeichens ist 731 px breit: bei 150 % Skalierung und 460 px Wortbreite wird das Video nicht hochskaliert, die Kanten bleiben scharf; die 4.2-Zwischenfassung rechnete mit 1,75 px je Einheit und war dort unscharf), die Box ist im letzten Bild mittig; Linie 2,1 bis 2,4 px; Glow `blur` 3,2 und 14 Einheiten, kein breiter Verlauf; Ground = Ink der Farbwelt fest eingerechnet; **Raster-Rauschen** (±1 Stufe, in jedem Bild dasselbe Muster, nur auf dem dunklen Dunst des Blooms, nie auf reinem Grund oder den Formen): ohne es bänderte der Bloom und VP9 zeigte seine Blöcke (bei 8-facher Kontrastanhebung sichtbar), mit ihm ist der Verlauf glatt und kostet fast nichts, weil das Muster stillsteht; kodiert VP9, `yuv420p`, Limited Range, zwei Durchgänge mit `-crf 26` (lang) / `-crf 28` (kurz), Keyframe je Sekunde, ohne Ton. **Farbmatrix:** das Video trägt BT.601 (Matrix, Primärfarben, Kennlinie `smpte170m`): Chromiums Software-Videopfad las BT.709 mit sichtbarer Farbverschiebung bei gesättigten Farben (Zitrus kam um 7 Stufen in Rot und Blau falsch an), BT.601 kommt flächig auf 1 bis 2 Stufen genau an (gemessen für Zitrus, Koralle, Eis und Tinte, Clip gegen Wortzeichen der Seite), und jeder Dekoder, der die Kennzeichnung liest, rechnet richtig. Größe: lang etwa 38 KB, kurz etwa 20 KB je Farbwelt (Tag kleiner); die Web-Oberfläche trägt alle 16 Dateien (rund 440 KB), Installer und VELOX.exe nur das Standardpaar (jede Datei dreimal im Installer: App, VELOX.exe, Setup; Budget 3 MB). Neu rendern, dann `node tools/sync-brand.mjs`. **1080p-Paar (4.2):** für die Standardfarbwelt gibt es zusätzlich `intro-long-hd.webm` (57 KB) und `intro-short-hd.webm` (28 KB), 1920 x 1080, dasselbe Bild mit 1,5-facher Auflösung (`render-intro.mjs --hd --crf 27 --crf-short 29`; das Raster-Rauschen läuft hier mit, die Rauschtabelle wächst mit dem Bild); `intro.js` wählt es ab `devicePixelRatio` 1,75 (`VIDEO.hdFrom`) und nur für die Standardfarbwelt (die anderen Farbwelten behalten ihre 1280-px-Clips). Grund: ein 460 px breites Wortzeichen braucht bei Skalierung 2 genau 1610 Bildpunkte, die 1280-px-Clips werden dort 1,26-fach hochgerechnet (weiche Kanten, ein Schärfesprung beim Übergang). Web-Oberfläche und VELOX.exe tragen das Paar, der Installer nicht (`hd: false` beim Mounten): sein Wortzeichen ist höchstens 0,34 x 880 = 299 px breit, 2 x 1,75 x 299 = 1046 Bildpunkte reichen den 1280-px-Clips immer, und VeloxSetup.exe bleibt so bei 2,84 MB (Budget 3 MB; ohne das Paar 2,69 MB). **Übergang Video zu DOM, gemessen** (`node brand/tools/verify-handover.mjs`: letztes Bild des Clips gegen das Wortzeichen der Seite, Pixel für Pixel): in den flachen Flächen (V, Buchstaben) im Mittel 0,34 bis 0,75 Stufen daneben, an den Kanten (zwei Zeichner: Canvas im Clip, SVG in der Seite) weichen bei Skalierung 2 mit dem 1080p-Clip 2,9 % der Fläche um mehr als 8 Stufen ab, mit dem 1280-px-Clip 4,3 %; kurz 3,4 % statt 4,7 %.

*Wiedergabe* (`intro.js`): `<video muted playsinline>` direkt in der Bühne (kein Vorfahr mit transform, perspective oder will-change), 1,75 x so breit wie das Wortzeichen und auf ihm zentriert (der Installer spielt es groß in der Mitte und lässt das Wort danach in seinen Platz oben links fliegen, 600 ms, Kurve `cubic-bezier(.55,0,.1,1)`: weicher Start, lange ruhige Landung; dieselbe Kurve trägt die Landung in der Seitenleiste, 560 ms). Es startet erst bei `canplaythrough` (höchstens 800 ms Wartezeit), blockiert nie etwas: die App lädt dahinter, der Overlay lässt Klicks durch. Der erste Scan der App startet schon während des Intros.

**Fortschritt (4.1, überall gleich):** keine Linie, kein Balken, kein Ring. Ein kleiner Zitrus-Punkt (atmet per opacity, solange gearbeitet wird; ruht, wenn fertig; Fehlerfarbe bei Fehler), der Status in Worten und, wenn gemessen wird, die Prozentzahl in tabellarischen Ziffern. Im Intro (`.vx-load`) unten im Fenster, im Installer (`ticks.js`) als Zeile im Inhalt, in der App (Erstscan) unter dem Wort, in den Notfall-Fenstern von VELOX.exe (`DrawLoader`) dieselbe Zeile in GDI+.

**Bestätigung nach einer Änderung (4.1):** keine Karte mit Riesenzahl in der Bildschirmmitte. Der Toast unten rechts ("12 Tweaks angewendet", mit "Rückgängig") trägt die Signatur: das Zeichen, dessen Spitze einrastet (einmal, 460 ms) und eine schwache Lichtkante über den Toast. Bei Reduziert und Aus steht er ohne Bewegung da.

**Intro ruckelt nicht, wenn** (Pflicht für Schritt B): reines CSS/WAAPI auf dem Compositor (kein Canvas, kein Worker, kein Per-Frame-JS); Schrift und SVG sind inline und vorab geladen; die Animation startet erst nach zwei `requestAnimationFrame` nach `document.fonts.ready`; der Backend-Start (PowerShell) beginnt erst, wenn die Animation läuft, oder wird mit niedriger Priorität gehalten, und die Seite darf während des Intros keine Layout-Arbeit erzeugen (feste Größen, `contain: paint`, `will-change` nur für die Dauer). Fällt ein Bild aus (Messung > 20 ms), springt es zum Endzustand statt zu stottern.

**Signatur 2, Seitenwechsel:** neue Seite: 8 px nach oben + Einblenden, 200 ms snap; alte Seite blendet nur 120 ms aus. Karten einer Liste staffeln mit 40 ms.

**Signatur 3, "Optimieren":** der Hauptknopf zieht sich zu einer Linie zusammen; diese füllt sich in Zitrus von links nach rechts, darüber tickt der Name des aktuellen Schritts durch (Textwechsel mit 120 ms Hochschieben). Am Ende rastet ein "Fertig" ein; nichts konfettiert.

`prefers-reduced-motion`: alles springt in den Endzustand (das Intro blendet in 240 ms ein).

**Vermeiden (ausdrücklich):** Leuchten/Glow um Knöpfe und Zahlen (einzige Ausnahme seit 4.1: der eine Lichtpuls und die eine Lichtkante des Intros, beide in der Ruhelage unsichtbar); Glas-Karten (`backdrop-filter`); Verlauf-Heros und Verlaufstext; Violett; Emoji oder Sticker als Symbole (Symbole sind eigene, einfarbige Linien-SVGs mit 1,75 px Strich); Schlagschatten (Tiefe über Fläche und Rahmen); Federn/Überschwingen; Partikel und Funken; endlose Hintergrundanimation; Zähler, die hochzählen, nur um zu beeindrucken; Karussell; Cursor-Spielereien.

## f) UX-Grundsätze: Einfach und Profi

**Prinzipien**
1. **Ein Klick ist ein Versprechen.** Jede Einfach-Aktion macht genau das, was auf dem Knopf steht, und hat immer "Rückgängig".
2. **Zeige das Ergebnis, nicht die Technik.** "Dein PC reagiert schneller" statt Registry-Schlüssel. Technik nur in Profi.
3. **Weniger, aber echt.** Einfach zeigt höchstens fünf Dinge auf einem Bildschirm. Wer mehr will, geht nach Profi.
4. **Sicher voreingestellt.** Einfach führt nur geprüfte, rückholbare Anpassungen aus; riskantes (BIOS, Dienste, Treiber) gibt es nur in Profi und immer mit Vorschau.
5. **Ehrlich.** Keine erfundenen Prozente. Gemessen wird vorher/nachher oder es steht "geschätzt".
6. **Eine Sprache.** Gleiche Wörter überall: "Optimieren", "Rückgängig", "Sicher", "Neustart nötig".

**Wechsel:** oben rechts ein zweigeteilter Schalter "Einfach | Profi" (siehe Style-Tile). Beim ersten Start steht er auf Einfach. Profi schaltet nichts anderes frei als Tiefe: die gleiche Seite bekommt zusätzliche Bereiche, keine zweite App.

**Startbildschirm Einfach (die ersten fünf Sekunden)**
- Links ein schmaler Streifen mit vier Wörtern: *Start, Spiele, Netzwerk, Hilfe*. Kein Baum, keine Symbole-Wand.
- In der Mitte ein einziger großer Knopf: **"PC optimieren"** (Zitrus, 64 px hoch). Darunter eine Zeile: "12 sichere Anpassungen · jederzeit rückgängig".
- Darüber der Zustand in einem Satz mit einer Zahl: "Dein PC ist bereit. Letzte Optimierung: nie." (nach Lauf: "heute, 14:02").
- Rechts oder darunter eine Karte **Spiele-Boost**: "FiveM erkannt" (oder die zuletzt gespielten Spiele) mit Schalter. Spiel wählen, Schalter, fertig.
- Darunter, klein: ein Link "Was wird geändert?" (öffnet eine lesbare Liste) und "Rückgängig".
- Nichts blinkt, nichts zählt. Beim ersten Start führt eine einzige Sprechblase zum Knopf.

**Der eine große Klick:** erstellt zuerst einen Wiederherstellungspunkt, führt dann das Paket aus (Ablauf siehe Signatur 3), zeigt am Ende "Fertig. Neustart empfohlen" mit zwei Knöpfen (Jetzt / Später) und einer Zeile, was geändert wurde.

**Profi** schaltet frei: (a) auf dem Start dieselben Karten, aber mit Einzelschaltern je Anpassung, Gruppen (System, Spiele, Netzwerk, BIOS, Aufräumen), Suche und Filter "Risiko"; (b) je Eintrag ein ausklappbarer Bereich mit Befehl/Schlüssel, Standardwert und Änderungsprotokoll; (c) eigene Profile (Name, Auswahl, pro Spiel zuweisen); (d) Messwerte (Latenz, Frametime, Auslastung) mit Vorher/Nachher; (e) Aussehen (Themen). Profi-Bereiche sind visuell gleich ruhig; sie sind dichter (Zeilen mit 40 px statt 64 px), nicht lauter.

**Muster, die beide Modi teilen:** Karte = Fläche 1 + 1 px Linie + Radius 12, ohne Schatten; Schalter wie im Style-Tile (46×28); Risiko-Chips "Sicher / Neustart / Vorsicht" in Signalfarbe mit Umriss; Fokusring 2 px Zitrus-Text-Farbe mit 3 px Abstand; Mindestzielgröße 44 px.

## g) Webseite für v3

**Richtung:** wie eine Produkt-Seite, die weiß, was sie ist: viel Dunkelheit, ein Zeichen, ein Knopf, wenige Sätze. Nicht wie ein Baukasten.

**Höchstens sechs kurze Szenen**
1. **Hero:** Wortzeichen (Intro-Bewegung läuft einmal), eine Zeile "Ein Klick. Dein PC, schneller.", ein Knopf "VELOX 3 laden", darunter klein "Windows 10/11 · kostenlos · rückgängig machbar".
2. **Einfach:** ein echter, gezeichneter App-Ausschnitt (HTML, kein Foto): der große Knopf "PC optimieren". Zeile daneben: "Ein Klick. Wiederherstellungspunkt inklusive." Interaktion: Knopf lässt sich anklicken und spielt den Ablauf nach.
3. **Spiele-Boost:** Spiel aus drei Beispielen wählen (FiveM, Valorant, CS2) und der Ausschnitt zeigt in zwei Zeilen, was angepasst wird. Kein Versprechen von FPS-Zahlen ohne Messung.
4. **Profi:** ein Umschalter "Einfach | Profi" auf der Seite selbst: gleicher Ausschnitt wird dichter und zeigt die Einzelschalter. Das ist die eine "große" Interaktion der Seite.
5. **Ehrlich:** drei Zeilen, was VELOX nie tut (nichts ohne Wiederherstellungspunkt, keine Werbung, kein Konto) plus ein echtes Zitat, wenn ein reales vorliegt; sonst weglassen.
6. **Laden:** großer Knopf, Version, Prüfsumme, drei FAQ-Zeilen als Akkordeon.

**Interaktionen insgesamt:** Intro (einmal), Hell/Dunkel folgt dem System mit kleinem Schalter, Einfach/Profi-Umschalter, anklickbarer Knopf-Ablauf, Spielauswahl. Sonst nichts. Scroll-Bewegung nur Einblenden mit 8 px, nie Parallax, nie Scroll-Hijacking.

**Warum es nicht nach KI aussieht**
- Palette außerhalb Blau/Violett, mit Hell-Variante, die das Prinzip umkehrt (Tinten-Knopf, Zitrus-Schrift).
- Gezeichnetes Wortzeichen statt Standardschrift im Logo; Titel in einer Schrift mit Charakter (Bricolage), Text in einer anderen (Hanken), nicht Inter.
- Keine Standardabfolge mit Feature-Raster aus sechs gleichen Kacheln: höchstens sechs Szenen, jede mit **einer** Aussage und einem echten Ausschnitt aus der App.
- Linksbündig und asymmetrisch (Text links, Ausschnitt rechts/versetzt), nicht alles zentriert; ein Radius (12/20), Rahmen statt Schatten, keine Glas-Karten, keine Verlaufstexte, keine Emoji.
- Konkrete Sätze mit Zahlen oder Aussagen, die falsch sein könnten ("12 sichere Anpassungen", "ein Klick"), laut gelesen, keine "Entfessle"/"Revolutioniere"-Wörter, keine erfundenen Bewertungen.
- Viel Leerraum: höchstens 40 Wörter pro Szene (Hero 12).

## Dateien in `brand/v3/`

| Datei | Inhalt |
|---|---|
| `style-tile.html` | Selbstständige Seite (keine externen Anfragen) mit Zeichen, Palette Nacht/Tag, Themen, Schrift, Knopf/Karte/Schalter/Umschalter, Intro-Bewegung mit Wiederholknopf |
| `style-tile-1440x900.png`, `style-tile-390x844.png` | Bildschirmfotos der ersten Ansicht (Playwright, Chromium) |
| `style-tile-1440-full.png`, `style-tile-390-full.png` | gesamte Seite |
| `mark.svg`, `mark-mono.svg`, `wordmark*.svg`, `app-icon.svg` | finales Logo |
| `candidates/` | vier Entwürfe, je farbig und einfarbig |
| `fonts/` | zwei woff2-Dateien und die OFL-Lizenztexte |

## Übergabe an Schritt B

- v2-Tokens (`brand/tokens.css`, `themes.css`, `tokens-app.css`), v2-Logos und `intro.*`, `glyphs.js`, `light-worker.js`, `sound.js` werden ersetzt, nicht erweitert.
- App-Variablen sollen die obigen `--bg … --btn-fg` übernehmen; bestehende App-Namen werden in `tokens-app.css` darauf abgebildet.
- Intro: nach Abschnitt e) neu bauen (CSS/WAAPI), Ruckeln wie dort beschrieben beheben und mit einer Messung belegen (Frame-Zeiten).
- Auch im Installer und im nativen Startfenster: gleiche Datei-Kopien, `check-copies` weiterverwenden.
