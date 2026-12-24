#!/bin/bash
# Spiel exportieren. Aufruf: tools/export.sh [Windows|Linux] [zielordner]     (Standard: Windows, dist/app)
# Arbeitet auf einer Kopie des Projekts (ZT_KOPIE), damit niemand gestoert wird, der gerade am Projekt baut.
set -euo pipefail
hier=$(cd "$(dirname "$0")/.." && pwd); art=${1:-Windows}
[ "$art" = Windows ] && { ziel=${2:-$hier/dist/app}; name=ZweitaktHeimsheim.exe; } || { ziel=${2:-$hier/dist/linux}; name=ZweitaktHeimsheim.x86_64; }
kopie=${ZT_KOPIE:-$hier/dist/projekt}; mkdir -p "$kopie" "$ziel"
rsync -a --delete --exclude '/dev/' --exclude '/baked/bld_raw/' --exclude '/assets/textures/' "$hier/game/" "$kopie/"
cp "$hier/docs/QUELLEN.md" "$kopie/data/quellen.txt"                      # Spiel zeigt die Liste unter "Mitwirkende"
rm -f "$ziel/$name" "$ziel"/*.pck
godot --headless --path "$kopie" --export-release "$art" "$ziel/$name" 2>&1 | grep -Ev '^\s*$|\[ *[0-9]+% \]|savepack|first_scan|update_scripts|loading_editor' | sort | uniq -c | sort -rn | head -40
[ -s "$ziel/$name" ] || { echo "FEHLER: $name wurde nicht gebaut"; exit 1; }
ls -la "$ziel"
