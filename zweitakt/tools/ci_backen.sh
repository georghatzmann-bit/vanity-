#!/bin/bash
# game/baked auf dem GitHub-Rechner herstellen (765 MB, steht nicht im Git). Vier Gruppen, damit der Zwischenspeicher nur neu rechnet, was sich geaendert hat.
# Aufruf: tools/ci_backen.sh himmel|boden|gebaeude|platz [...]      platz = Natur, Kleinkram, Verkehr (braucht boden und gebaeude)
# ZT_RAW (Standard ~/zt_roh): Rohdaten aus daten/roh, werden bei Bedarf ausgepackt.
set -euo pipefail
cd "$(dirname "$0")/.."
export ZT_RAW=${ZT_RAW:-$HOME/zt_roh}; export ZT_ROH=$ZT_RAW ZT_DATA=$ZT_RAW NATUR_TMP=$ZT_RAW/natur ZT_LOG=${ZT_LOG:-$ZT_RAW/log} OMP_NUM_THREADS=${OMP_NUM_THREADS:-4}
mkdir -p "$ZT_RAW/natur/work" "$ZT_LOG" game/baked      # work: bake_nature.py legt den Ordner nicht selbst an
[ -f "$ZT_RAW/out/dgm.npy" ] || python3 tools/ci_rohdaten.py holen "$ZT_RAW"
for g in "$@"; do
  case "$g" in himmel|boden|gebaeude) w=$g;; platz) w="natur kleinkram leben";; *) echo "Diese Gruppe gibt es nicht: $g"; exit 2;; esac
  if [ "$g" = platz ] && [ ! -s "$ZT_RAW/boden/fields.npz" ]; then echo "FEHLER: $ZT_RAW/boden/fields.npz fehlt, erst boden rechnen"; exit 1; fi
  tools/bake_all.sh $w || { echo "--- letzte Zeilen aller Protokolle"; tail -n 30 "$ZT_LOG"/*.log | tail -120; exit 1; }
  # Natur und Kleinkram lesen die Bodenhoehe mit eingeschnittenen Strassen aus boden/fields.npz. bake_ground.py legt sie nur noch als f/T.npy ab; ohne die Datei
  # nehmen beide still das grobe 2-m-Gelaende (am Strassenrand bis zu mehreren Dezimetern daneben)
  # gras_hoehe.py schreibt dazu G = Hoehe der fertigen Bodennetze, darauf stehen Halme und Blumen
  if [ "$g" = boden ]; then python3 tools/gras_hoehe.py "$ZT_RAW"; fi
  python3 tools/ci_pruefen.py baked "$g"
done
