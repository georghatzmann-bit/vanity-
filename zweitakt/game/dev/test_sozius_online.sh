#!/bin/bash
# Eine Online-Runde mit dem ganzen Spiel: ein Gastgeber und N Gaeste auf diesem Rechner. Aufruf: dev/test_sozius_online.sh ORDNER [N]   (N Gaeste, mit 2 schaut einer zu)
cd "$(dirname "$0")/.."; O=$1; N=${2:-1}; shift 2; rm -rf "$O"; mkdir -p "$O"; PIDS=()
start(){ XDG_DATA_HOME="$O/data_$1" timeout 420 godot --headless --path . --script res://dev/test_sozius_online.gd -- --rolle=$1 --nr=$2 --zahl=$N --ordner="$O" "${@:3}" > "$O/$1.txt" 2>&1 & PIDS+=($!); }
start wirt 0 "$@"; for i in $(seq $N); do start gast$i $i "$@"; done; wait "${PIDS[@]}"
for f in "$O"/*.txt; do echo "--- $(basename $f .txt)"; grep -hE "^gut|^FEHL|Pruefungen|SCRIPT ERROR|Parse|Meldung|ich sehe|   vor|zustand" -A1 $f | grep -v "^--\|^$"; done
