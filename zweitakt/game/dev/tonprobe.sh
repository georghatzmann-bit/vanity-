#!/bin/bash
# Haerteprobe gegen den Tonabsturz (Erklaerung: scripts/audio/waechter.gd). Aufruf: dev/tonprobe.sh [Sekunden]     nur Linux, braucht gcc. Dauer: gut 2x so lang
# Erst die Gegenprobe ohne Tonwaechter (muss abstuerzen), dann mit. Nach jeder neuen Godot-Fassung und nach Aenderungen an waechter.gd laufen lassen.
cd "$(dirname "$0")/.." || exit 2; sek=${1:-60}; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
gcc -O2 -shared -fPIC -o "$T/tonprobe.so" dev/tonprobe.c -lpthread || exit 2
lauf(){ LD_PRELOAD=$T/tonprobe.so HALT=30 XDG_DATA_HOME=$T timeout -k 3 $((sek + 60)) godot --headless --path . --script res://dev/tonprobe.gd -- --sek=$sek "$@" > "$T/log" 2>&1; r=$?; grep -h 'OHNE ABSTURZ\|crashed\|SCRIPT ERROR' "$T/log"; grep -h angehalten "$T/log" | tail -1; return $r; }
echo "== Gegenprobe ohne Tonwaechter"; lauf --ohne; a=$?; echo "== Mit Tonwaechter"; lauf; b=$?
[ $a -ge 128 ] || echo "HINWEIS: Die Gegenprobe ist nicht abgestuerzt. Probe zu kurz, oder Godot ist inzwischen repariert"
[ $b = 0 ] && echo "TONPROBE: ok" || { echo "TONPROBE: FEHLER (Ende mit $b)"; exit 1; }
