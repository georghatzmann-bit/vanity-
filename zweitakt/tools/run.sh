#!/bin/bash
# Godot mit Software-Vulkan starten (max. 2 gleichzeitig, damit der Rechner nicht erstickt).
# Aufruf: tools/run.sh [WxH] <godot-argumente...>   z.B. tools/run.sh 1280x720 --script res://dev/shot.gd -- /tmp/x.png
RES=1280x720; [[ "$1" =~ ^[0-9]+x[0-9]+$ ]] && { RES=$1; shift; }
cd "$(dirname "$0")/../game" || exit 1
for i in $(seq 1 900); do for s in 1 2; do exec 9>"/tmp/zt_render_$s.lock"; if flock -n 9; then
  export VK_ICD_FILENAMES=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
  exec timeout ${ZT_TIMEOUT:-280} xvfb-run -a -s "-screen 0 ${RES}x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution $RES "$@"
fi; done; sleep 1; done; echo "kein freier Render-Platz"; exit 1
