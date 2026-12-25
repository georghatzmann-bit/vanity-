#!/bin/bash
# Nimmt die Filme aus tools/film_auftrag.txt auf (Software-Grafik, darum langsam). Aufruf: tools/ci_film.sh <Teil> <Teile> <Zielordner>
# Jeder Rechner faehrt die Strecke von vorn, zeichnet aber nur sein Stueck. Die halbe Sekunde davor (15 Bilder) ist Anlauf fuers Bild und fliegt raus.
set -euo pipefail
cd "$(dirname "$0")/.."
teil=$1; teile=$2; ziel=$3; auftrag=$PWD/tools/film_auftrag.txt; mkdir -p "$ziel"
command -v xvfb-run >/dev/null && ls /usr/share/vulkan/icd.d/lvp_icd*.json >/dev/null 2>&1 || {
  sudo apt-get update -qq; sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends xvfb xauth mesa-vulkan-drivers libvulkan1 libxcursor1 libxinerama1 libxrandr2 libxi6 >/dev/null; }
export VK_ICD_FILENAMES; VK_ICD_FILENAMES=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
free -m | sed -n 2p; cd game
grep -v '^#' "$auftrag" | while IFS='|' read -r name gross von bis schalter; do
  [ -n "$name" ] || continue
  read -r a b < <(python3 -c "import sys; v,b,i,n=map(float,sys.argv[1:]); d=round((b-v)/n*30)/30; print(round(v+i*d,4), round(v+(i+1)*d if i<n-1 else b,4))" "$von" "$bis" "$teil" "$teile")
  o=$ziel/$name; mkdir -p "$o/bilder"; echo "== $name Teil $teil: $a bis $b s"
  # shellcheck disable=SC2086
  xvfb-run -a -s "-screen 0 ${gross}x24" timeout -k 10 4200 stdbuf -oL godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$gross" --fixed-fps 30 --script res://dev/lenk_film.gd -- --bild --ziel="$o/bilder" --von="$a" --bis="$b" $schalter </dev/null 2>&1 | tee "$o/protokoll_$teil.txt" | grep -E '^Bild|^BILD|STURZ|ERROR|: .* m, ' | head -200 || echo "Abbruch, siehe Protokoll"
  ls "$o/bilder" | wc -l; test -s "$o/bilder/00014.jpg"
done
