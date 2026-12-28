#!/bin/bash
# Drag Race mit zwei ganzen Spielen auf diesem Rechner: einer macht auf, der andere tritt bei. Aufruf: dev/test_rennen_netz.sh ORDNER
cd "$(dirname "$0")/.."; O=$1; rm -rf "$O"; mkdir -p "$O"; PIDS=()
start(){ ZT_RENN_BILD=1 XDG_DATA_HOME="$O/data_$1" timeout 420 godot --headless --path . --script res://dev/test_rennen_netz.gd -- --rolle=$1 --ordner="$O" > "$O/$1.txt" 2>&1 & PIDS+=($!); }
start wirt; start gast; R=0; for p in "${PIDS[@]}"; do wait $p || R=1; done
for f in wirt gast; do echo "--- $f"; grep -hE "^gut|^ROT|ERGEBNIS|SCRIPT ERROR|Error calling|Parse|^   " -A1 "$O/$f.txt" | grep -v "^--\|^$"; done; exit $R
