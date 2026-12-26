#!/bin/bash
# Mitschnitt der Hoerbuehne: tools/klang_welt_probe.sh <szene> <ziel.wav> [weitere Schalter fuer dev/klang_welt_studio.gd]
cd "$(dirname "$0")/../game" || exit 1; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; S=$1; Z=$2; shift 2
XDG_DATA_HOME=$T/x timeout 300 nice -n 5 godot --headless --path . --audio-driver Dummy --script res://dev/klang_welt_studio.gd -- --szene=$S --out="$T/b.f32" "$@" 2>&1 | grep -a "Buehne\|SCRIPT\|ERROR.*gd\|Klang fehlt\|at: .*gd" | head -40
R=${MIX:-44100}; [ -s "$T/b.f32" ] && ffmpeg -v error -y -f f32le -ar $R -ac 2 -i "$T/b.f32" "$Z" && ls -la "$Z"
