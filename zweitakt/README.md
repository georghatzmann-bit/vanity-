# ZWEITAKT: HEIMSHEIM

Ein 3D-Mopedspiel für Windows. Du fährst mit Simson S51, Schwalbe und Co. durch das nachgebaute Heimsheim (71296), schraubst, sparst und machst Wheelies.

## Spielen

1. `ZWEITAKT-Launcher.exe` starten (eine kleine Datei, 2 MB).
2. Der Launcher lädt das Spiel, hält es aktuell und legt ein Symbol auf den Desktop.
3. **Neues Spiel** wählen. Du startest mit einer S51 im Serienzustand auf dem Marktplatz.

Gebraucht wird Windows 10 oder 11 (64 Bit) und eine Grafikkarte mit Vulkan. Ruckelt es, stell im Menü unter **Einstellungen → Grafik** eine kleinere Stufe ein.

## Steuerung

| Was | Tastatur | Gamepad |
|---|---|---|
| Gas / Bremse | W / S | RT / LT |
| Lenken | A / D | linker Stick |
| Kupplung | Umschalt | LB |
| Wheelie | Umschalt halten, Gas, Umschalt loslassen | LB halten, RT, LB loslassen |
| Stoppie | Umschalt halten und S | LB halten und LT |
| Zurücklehnen / vorlehnen (muss man nicht) | Strg / C | linker Stick zurück / vor |
| Gang hoch / runter | E / Q | Steuerkreuz rechts / links |
| Automatik oder selbst schalten | G | Steuerkreuz links + rechts |
| Perspektive wechseln | V, direkt F1 bis F7 | rechten Stick drücken |
| Springen (halten und loslassen: höher), auch zu Fuß | Leertaste | B |
| Nur Vorderbremse | ab Werk ohne Taste, unter Steuerung belegbar | – |
| Benutzen, einsteigen, schrauben | F | Y |
| Karte / Pause | M / Esc | Ansicht / Menü |

Alle Tasten lassen sich im Spiel ändern.

**Wheelie mit wenig Leistung:** Kupplung halten, Gas geben, Gewicht nach hinten, Kupplung loslassen. Ein voll getuntes Moped geht allein mit Gas hoch.

## Ordner

| Ordner | Inhalt |
|---|---|
| `game/` | das Spiel (Godot 4.7) |
| `blender/` | Programme, die Mopeds, Figuren, Autos und Gebäude bauen |
| `tools/` | Karte, Texturen und Klänge erzeugen, Bilder rendern, prüfen, exportieren |
| `installer/` | der Launcher: lädt, aktualisiert und startet das Spiel |
| `docs/` | Bauplan und Quellen |

## Selbst bauen

`game/baked/` ist zu groß für das Repository und wird aus den Rohdaten neu erzeugt:

```bash
tools/bake_all.sh
```

```bash
tools/import.sh
```

```bash
tools/export.sh Windows
```

## Daten und Rechte

- Gelände, Gebäude und Luftbilder: LGL-BW (2026), Datenlizenz Deutschland, Namensnennung, Version 2.0, www.lgl-bw.de (bearbeitet)
- Straßen und Orte: © OpenStreetMap-Mitwirkende, ODbL 1.0
- Alle weiteren Quellen: [docs/QUELLEN.md](docs/QUELLEN.md)

Alle Figuren im Spiel sind frei erfunden. Marken- und Fahrzeugnamen gehören ihren Inhabern und bezeichnen nur den nachgebauten Ort oder das Fahrzeug. Das Spiel hat keine Verbindung zu ihnen.

Im echten Straßenverkehr gilt: Helm auf, an die Regeln halten und nur mit zugelassenen Teilen fahren.
