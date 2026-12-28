extends SceneTree
## SCHLUESSEL FUER DEN ADMIN MACHEN (net/admin_schloss.gd). Der Code wird nie ausgegeben und steht danach nirgends.
##   cd game && ZT_ADMIN_CODE=... godot --headless --path . --script res://dev/admin_schluessel.gd -- --aus=/pfad/admin.json          (oder --code=... statt der Variablen, dann steht er aber in der Prozessliste)
##   --pruefe=/pfad/admin.json prueft nur: Passt der Code zu dieser Datei?
## Ein neuer Aufruf macht einen neuen Schluessel: Der alte Code gilt dann nur noch in alten Fassungen.
const Schloss := preload("res://scripts/net/admin_schloss.gd")
func _initialize() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var code: String = a.get("code", OS.get_environment("ZT_ADMIN_CODE")); quit(_mache(a, code))
func _mache(a: Dictionary, code: String) -> int:
	if Schloss.sauber(code).length() < 12: print("FEHLER: Code fehlt oder ist zu kurz (mindestens 12 Zeichen, ZT_ADMIN_CODE oder --code=)"); return 1
	var ziel: String = a.get("pruefe", a.get("aus", "")); if ziel == "": print("FEHLER: --aus=datei fehlt"); return 1
	if not a.has("pruefe"):
		var d := Schloss.erzeuge(code); var f := FileAccess.open(ziel + ".neu", FileAccess.WRITE); if f == null: print("FEHLER: kann nicht schreiben: ", ziel); return 1
		f.store_string(JSON.stringify(d, "\t")); f.close(); if DirAccess.rename_absolute(ziel + ".neu", ziel) != OK: print("FEHLER: umbenennen"); return 1
	# Gegenprobe wie im Spiel: lesen, oeffnen, unterschreiben, pruefen. Und ein falscher Code geht nicht
	var l := Schloss.lies(ziel); if l.is_empty(): print("FEHLER: Datei nicht lesbar"); return 1
	var t := Time.get_ticks_msec(); var g := Schloss.oeffne(l, code); t = Time.get_ticks_msec() - t; if g.is_empty(): print("FEHLER: Der Code passt nicht zu dieser Datei"); return 1
	var s := Schloss.unterschrift(g.key, "aufgabe", "RUNDE", 3); var gut := Schloss.echt(l, "aufgabe", "RUNDE", 3, s) and not Schloss.echt(l, "aufgabe", "RUNDE", 4, s) and Schloss.oeffne(l, code + "X").is_empty() and not FileAccess.get_file_as_string(ziel).to_upper().contains(Schloss.sauber(code))
	print("%s: %s (Freischalten dauert hier %d ms)" % ["GUT" if gut else "FEHLER", ziel, t]); return 0 if gut else 1
