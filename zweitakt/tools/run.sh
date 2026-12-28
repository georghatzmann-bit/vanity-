#!/bin/bash
# Godot mit Software-Vulkan starten (max. 2 gleichzeitig, damit der Rechner nicht erstickt).
# Aufruf: tools/run.sh [WxH] <godot-argumente...>   z.B. tools/run.sh 1280x720 --script res://dev/shot.gd -- /tmp/x.png
# ZT_TIMEOUT = Sekunden bis zum Abbruch (Standard 280).
# Die Platz-Sperre (fd 9) haelt nur diese Shell, nie Xvfb/godot: sonst bleibt der Platz nach einem Abbruch belegt.
RES=1280x720; [[ "$1" =~ ^[0-9]+x[0-9]+$ ]] && { RES=$1; shift; }
SPERRE=${ZT_SPERRE:-/tmp/zt_render_}
cd "$(dirname "$0")/../game" || exit 1
PID=; aufraeumen(){ trap - EXIT; [ -n "$PID" ] && kill -TERM -- "-$PID" 2>/dev/null; }
trap aufraeumen EXIT; trap 'aufraeumen; exit 143' TERM INT HUP
start(){ export VK_ICD_FILENAMES=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
  setsid xvfb-run -a -s "-screen 0 ${RES}x24" timeout -k 10 "${ZT_TIMEOUT:-280}" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$RES" "$@" 9>&- &
  PID=$!; wait "$PID"; exit $?; }
# Dritter Platz nur fuer kurze Laeufe (ZT_TIMEOUT hoechstens 400) und nur, wenn genug Speicher frei ist.
frei(){ awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo; }
for i in $(seq 1 900); do for s in 1 2 3; do [ $s = 3 ] && { [ "${ZT_TIMEOUT:-280}" -le 400 ] && [ "$(frei)" -ge 4000 ] || continue; }; exec 9>"$SPERRE$s.lock"; if flock -n 9; then start "$@"; fi; done; sleep 1 9>&- & wait $!; done
echo "kein freier Render-Platz"; exit 1
