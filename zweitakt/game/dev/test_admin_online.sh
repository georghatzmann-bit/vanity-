#!/bin/bash
# Admin in einer echten Online-Runde: zwei ganze Spiele auf diesem Rechner. Gastgeber = normaler Spieler, Gast = Admin (Probeschluessel). Aufruf: dev/test_admin_online.sh ORDNER [--teil=himmel,geschenke,koerper,zufuss,show,ende] [--nur=rakete,ballon]
cd "$(dirname "$0")/.."; O=$1; shift; rm -rf "$O"; mkdir -p "$O"; PIDS=()
start(){ XDG_DATA_HOME="$O/data_$1" timeout "${ZT_TIMEOUT:-900}" nice -n 5 godot --headless --path . --script res://dev/test_admin_online.gd -- --rolle=$1 --nr=$2 --zahl=1 --ordner="$O" "${@:3}" > "$O/$1.txt" 2>&1 & PIDS+=($!); }
start wirt 0 "$@"; start gast1 1 "$@"; wait "${PIDS[@]}"
for f in "$O"/*.txt; do echo "--- $(basename $f .txt): $(grep -c 'SCRIPT ERROR' $f) SCRIPT ERROR"; grep -hE "^FEHL|Pruefungen" $f; grep -A3 "SCRIPT ERROR" $f | head -20; done
