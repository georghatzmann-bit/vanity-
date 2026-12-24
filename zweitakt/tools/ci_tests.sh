#!/bin/bash
# Schnelle Pruefstaende ohne Bild vor dem Export (zusammen etwa 5 Minuten). Jeder mit eigenem, leerem Spielstand-Ordner.
# Aufruf: tools/ci_tests.sh [name...]     Protokolle: $ZT_LOG (Standard /tmp/zt_tests)     Rueckgabe 1, wenn einer rot ist
set -u -o pipefail
cd "$(dirname "$0")/../game" || exit 1
LOG=${ZT_LOG:-/tmp/zt_tests}; mkdir -p "$LOG"; rot=()
# name | Sekunden bis zum Abbruch | Godot-Schalter | Schalter fuer den Pruefstand
LISTE='test_klang|180||
test_recht|180||
test_katalog|300|--fixed-fps 120|--only=schema,dominanz
test_figuren|300||
test_shop|300||
test_jobs|400||--only=arten,orte,geld,speichern,kunden,markt
test_missionen|400||--only=katalog,kurse
test_verschleiss|300|--fixed-fps 120|--only=daten,aus'
while IFS='|' read -r n sek gs ts <&3; do
  [ $# -gt 0 ] && [[ " $* " != *" $n "* ]] && continue
  t0=$SECONDS; XDG_DATA_HOME=$(mktemp -d); export XDG_DATA_HOME
  # die Schalter sollen getrennt ankommen:
  # shellcheck disable=SC2086
  timeout -k 10 "$sek" godot --headless $gs --path . --script "res://dev/$n.gd" -- $ts >"$LOG/$n.log" 2>&1 </dev/null; r=$?; rm -rf "$XDG_DATA_HOME"
  if [ $r = 0 ] && ! grep -qE 'SCRIPT ERROR|Parse Error|Failed to load script' "$LOG/$n.log"; then echo "gut     $n ($((SECONDS-t0)) s)"
  else rot+=("$n"); echo "FEHLER  $n (Rueckgabe $r nach $((SECONDS-t0)) s)"; { grep -E 'FEHLER|SCRIPT ERROR|Parse Error|Failed to load' "$LOG/$n.log" | head -15; echo ...; tail -n 8 "$LOG/$n.log"; } | sed 's/^/        /'; fi
done 3<<<"$LISTE"
[ ${#rot[@]} = 0 ] && { echo "Alle Pruefstaende gruen."; exit 0; }
echo "Rot: ${rot[*]}"; exit 1
