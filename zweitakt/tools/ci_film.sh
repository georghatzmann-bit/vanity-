#!/bin/bash
# Nimmt die Filme aus tools/film_auftrag.txt auf (Software-Grafik, darum langsam). Aufruf: tools/ci_film.sh <Teil> <Teile> <Zielordner>
# Jeder Rechner faehrt die Strecke von vorn, zeichnet aber nur sein Stueck. Die halbe Sekunde davor (15 Bilder) ist Anlauf fuers Bild und fliegt raus.
# Zeilen, die mit foto anfangen, machen einzelne Bilder der Karte (game/dev/karten_foto.gd, Orte in tools/foto_orte.json):
#   foto|1600x900|alle|45|--preset=hoch --glatt=smaa --voll      = alle Orte (oder name,name,...), hoechstens 45 Minuten, Schalter fuer karten_foto.gd
# Jeder Rechner nimmt jeden dritten Ort. Bricht das Spiel ab, geht es beim naechsten fehlenden Ort weiter (hoechstens dreimal).
# Zeilen, die mit zeig_ anfangen, sind kurze Szenen mit Ton (game/dev/zeig_film.gd): zeig_<szene>|1280x720|||--preset=mittel --skala=0.67
#   Bilder liegen in <szene>/bilder (Nummer = Bild der Szene), daneben ton_<teil>.wav (ganze Szene) und spur_<teil>.json. Zusammensetzen: film_bau.sh der Leitung
set -euo pipefail
cd "$(dirname "$0")/.."
teil=$1; teile=$2; ziel=$3; auftrag=$PWD/tools/film_auftrag.txt; mkdir -p "$ziel"
command -v xvfb-run >/dev/null && ls /usr/share/vulkan/icd.d/lvp_icd*.json >/dev/null 2>&1 || {
  sudo apt-get update -qq; sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends xvfb xauth mesa-vulkan-drivers libvulkan1 libxcursor1 libxinerama1 libxrandr2 libxi6 >/dev/null; }
export VK_ICD_FILENAMES; VK_ICD_FILENAMES=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
free -m | sed -n 2p; cd game
foto() {   # name groesse orte minuten schalter
  local o=$ziel/$1 nur='' v rest t0=$SECONDS; mkdir -p "$o"; [ "$3" = alle ] || nur=--nur=$3; : >"$o/protokoll_$teil.txt"
  for v in 1 2 3; do
    rest=$(( $4 - (SECONDS - t0) / 60 )); [ $rest -gt 3 ] || break
    echo "== $1 Teil $teil von $teile, Versuch $v, noch $rest Minuten"
    # shellcheck disable=SC2086
    xvfb-run -a -s "-screen 0 ${2}x24" timeout -k 10 $((rest * 60 + 600)) stdbuf -oL godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$2" --fixed-fps 12 --script res://dev/karten_foto.gd -- --ziel="$o" --teil="$teil" --teile="$teile" --minuten="$rest" $nur $5 </dev/null 2>&1 | tee -a "$o/protokoll_$teil.txt" | grep -E '^(FOTO|Orte|Welt|ZEIT|FERTIG|FEHLER)|\[Welt\]|SCRIPT ERROR|Vulkan ' | head -300 || echo "Abbruch, siehe Protokoll"
    grep -qE '^(FERTIG|Orte: 0$)' "$o/protokoll_$teil.txt" && break
  done
  echo "$1: $(find "$o" -name '*.jpg' | wc -l) Bilder"
}
zeig() {   # name groesse schalter: ganze Szene fahren, eigenes Drittel zeichnen, Ton der ganzen Szene daneben. Eine kaputte Szene haelt die anderen nicht auf
  local o=$ziel/$1 v; mkdir -p "$o/bilder"
  for v in 1 2; do
    echo "== $1 Teil $teil von $teile, Versuch $v"; rm -f "$o/ton_$teil.avi" "$o/bilder"/*.jpg
    # shellcheck disable=SC2086
    xvfb-run -a -s "-screen 0 ${2}x24" timeout -k 10 2400 stdbuf -oL godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$2" --fixed-fps 60 --write-movie "$o/ton_$teil.avi" --script res://dev/zeig_film.gd -- --bild --ziel="$o/bilder" --spur="$o" --szene="${1#zeig_}" --teil="$teil" --teile="$teile" $3 </dev/null 2>&1 | tee "$o/protokoll_$teil.txt" | grep -E '^(SZENE|BILD|Bild|FERTIG|FEHLER)|^  (ok|FEHLT)|^ +-?[0-9.]+ s  |SCRIPT ERROR|Vulkan ' | awk 'NR <= 200' || echo "Abbruch, siehe Protokoll"
    grep -q '^FERTIG' "$o/protokoll_$teil.txt" && break
  done
  python3 -I ../tools/film_ton.py "$o/ton_$teil.avi" "$o/spur_$teil.json" "$o/ton_$teil.wav" || echo "FEHLER: kein Ton fuer $1"
  rm -f "$o/ton_$teil.avi"; echo "$1: $(find "$o/bilder" -name '*.jpg' | wc -l) Bilder"
}
grep -v '^#' "$auftrag" | while IFS='|' read -r name gross von bis schalter; do
  [ -n "$name" ] || continue
  case "$name" in foto*) foto "$name" "$gross" "$von" "$bis" "$schalter"; [ -n "$(find "$ziel/$name" -name '*.jpg' -print -quit)" ] || { echo "FEHLER: kein einziges Bild fuer $name"; exit 1; }; continue;; esac
  case "$name" in zeig_*) zeig "$name" "$gross" "$schalter"; continue;; esac
  read -r a b < <(python3 -c "import sys; v,b,i,n=map(float,sys.argv[1:]); d=round((b-v)/n*30)/30; print(round(v+i*d,4), round(v+(i+1)*d if i<n-1 else b,4))" "$von" "$bis" "$teil" "$teile")
  o=$ziel/$name; mkdir -p "$o/bilder"; echo "== $name Teil $teil: $a bis $b s"
  # shellcheck disable=SC2086
  xvfb-run -a -s "-screen 0 ${gross}x24" timeout -k 10 4200 stdbuf -oL godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$gross" --fixed-fps 30 --script res://dev/lenk_film.gd -- --bild --ziel="$o/bilder" --von="$a" --bis="$b" $schalter </dev/null 2>&1 | tee "$o/protokoll_$teil.txt" | grep -E '^Bild|^BILD|STURZ|ERROR|: .* m, ' | head -200 || echo "Abbruch, siehe Protokoll"
  ls "$o/bilder" | wc -l; test -s "$o/bilder/00014.jpg"
done
