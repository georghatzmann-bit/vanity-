#!/bin/bash
# Neue Assets importieren (exklusiv gesperrt - nie zwei Importe gleichzeitig!)
cd "$(dirname "$0")/../game" || exit 1
exec 8>/tmp/zt_import.lock; flock 8
timeout ${ZT_TIMEOUT:-900} godot --headless --path . --import 2>&1 | grep -Ev '^\s*$|reimport|\[ *[0-9]+% \]|first_scan|update_scripts|loading_editor' | tail -${1:-25}
