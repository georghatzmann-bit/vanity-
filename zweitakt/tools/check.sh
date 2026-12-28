#!/bin/bash
# Syntaxpruefung aller (oder der angegebenen) GDScript-Dateien. Aufruf: tools/check.sh [res://scripts/x.gd ...]
cd "$(dirname "$0")/../game" || exit 1
cat > /tmp/zt_check_$$.gd <<'G'
extends SceneTree
func _initialize():
	await process_frame
	var bad := 0
	for f in OS.get_cmdline_user_args():
		var s = load(f)
		if s == null or not s.can_instantiate(): print("FEHLER ", f); bad += 1
	print("geprueft: ", OS.get_cmdline_user_args().size(), " fehlerhaft: ", bad); quit(1 if bad else 0)
G
F="$*"; [ -z "$F" ] && F=$(find scripts -name '*.gd' | sed 's#^#res://#')
python3 ../tools/falle.py > /tmp/zt_falle_$$.txt || cat /tmp/zt_falle_$$.txt; rm -f /tmp/zt_falle_$$.txt
timeout 120 godot --headless --path . --script /tmp/zt_check_$$.gd -- $F 2>&1 | grep -v '^$' | tail -60; r=${PIPESTATUS[0]}; rm -f /tmp/zt_check_$$.gd; exit $r
