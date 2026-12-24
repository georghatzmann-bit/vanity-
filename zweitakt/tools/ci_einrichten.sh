#!/bin/bash
# Werkzeuge fuer den Bau auf dem GitHub-Rechner (Ubuntu, x86_64): Godot, Export-Vorlagen fuer Windows, Python-Pakete, Bibliotheken fuer Blender.
# Alles aus fester Quelle mit fester Pruefsumme. Aufruf: tools/ci_einrichten.sh [godot] [python] [system]     ohne Angabe: alles
set -euo pipefail
cd "$(dirname "$0")/.."
V=4.7.2; ORT=${ZT_WERKZEUG:-$HOME/zt_werkzeug}; VORLAGEN=${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$V.stable; NETZ=https://github.com/godotengine/godot/releases/download/$V-stable
# sha512 aus SHA512-SUMS.txt der Godot-Veroeffentlichung 4.7.2-stable
SUM_GODOT=9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65
SUM_VORLAGEN=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
holen(){ curl -fsSL --retry 5 --retry-all-errors -o "$2" "$1"; echo "$3  $2" | sha512sum -c --quiet || { echo "FEHLER: Pruefsumme von $1 stimmt nicht"; exit 1; }; }

godot_(){
  local T; T=$(mktemp -d); mkdir -p "$ORT" "$VORLAGEN"
  if [ ! -x "$ORT/godot" ]; then
    holen "$NETZ/Godot_v$V-stable_linux.x86_64.zip" "$T/g.zip" $SUM_GODOT
    unzip -q -j "$T/g.zip" "Godot_v$V-stable_linux.x86_64" -d "$T"; install -m 755 "$T/Godot_v$V-stable_linux.x86_64" "$ORT/godot"
  fi
  if [ ! -s "$VORLAGEN/windows_release_x86_64.exe" ]; then
    holen "$NETZ/Godot_v$V-stable_export_templates.tpz" "$T/v.tpz" $SUM_VORLAGEN
    unzip -q -j -o "$T/v.tpz" templates/version.txt templates/windows_release_x86_64.exe templates/windows_debug_x86_64.exe -d "$VORLAGEN"
  fi
  rm -rf "$T"; [ -n "${GITHUB_PATH:-}" ] && echo "$ORT" >> "$GITHUB_PATH"
  "$ORT/godot" --headless --version; cat "$VORLAGEN/version.txt"; echo
}
python_(){ python3 -m pip install --disable-pip-version-check --only-binary :all: -r tools/ci_pakete.txt | tail -2; python3 -c 'import bpy, cv2, numba, shapely, triangle, mapbox_earcut; print("Blender", bpy.app.version_string)'; }
system_(){
  sudo apt-get update -qq
  # Bibliotheken, die das Blender-Modul beim Laden sucht; DejaVu fuer die Schilder an den Haeusern
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends fonts-dejavu-core fonts-liberation fontconfig rsync unzip libgl1 libegl1 libxi6 libxrender1 libxxf86vm1 libxfixes3 libxkbcommon0 libsm6 libice6 >/dev/null
}
[ $# = 0 ] && set -- system godot python
for s in "$@"; do case "$s" in godot|python|system) echo "== $s"; "${s}_";; *) echo "Unbekannt: $s"; exit 2;; esac; done
