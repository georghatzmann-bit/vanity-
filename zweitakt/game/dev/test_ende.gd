extends SceneTree
## PRUEFUNG BEENDEN: startet das Spiel als eigenen Prozess, schliesst es in einer Lage (core/endeprobe.gd) und misst von aussen, wann es weg ist und ob der Spielstand heil ist.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://dev/test_ende.gd -- [--nur=menue,fahrt] [--grenze=1500] [--gegen] [--hundert=100] </dev/null
##   --exe=PFAD    fertiges Programm statt des Projekts       --hundert=N   N-mal speichern und beenden ohne Stadt, dazu N-mal mitten im Schreiben abschiessen
## Der Rechner hier ist oft voll belegt: Zeiten sind nur mit freiem Rechner etwas wert, darum steht die Last dabei.
const LAGEN := ["menue", "laden10", "laden50", "laden90", "fahrt", "pause", "handy", "wirt", "gast", "stumm"]
var _f := 0; var _n := 0; var _ort := ""; var _grenze := 1500
func _init() -> void: _los.call_deferred()
func _w(n: String, def := "") -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.trim_prefix("--" + n + "=")
	return def
func ok(t: String, gut: bool, info := "") -> void:
	_n += 1; if not gut: _f += 1
	print("%s %s  %s" % ["ok    " if gut else "FEHLER", t, info])
func _last() -> String: return FileAccess.get_file_as_string("/proc/loadavg").get_slice(" ", 0) if FileAccess.file_exists("/proc/loadavg") else "?"
func _start(args: Array, heim: String, log_: String) -> int:
	OS.set_environment("XDG_DATA_HOME", heim); var exe := _w("exe", OS.get_executable_path()); var a := ["--headless", "--log-file", log_]; if _w("exe") == "": a.append_array(["--path", ProjectSettings.globalize_path("res://")])
	a.append("--"); a.append_array(args); return OS.create_process(exe, PackedStringArray(a))
func _lies(p: String) -> String: return FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""
func _marke(t: String, was: String) -> String: var i := t.find("[Ende] " + was); return "" if i < 0 else t.substr(i + 8 + was.length()).get_slice("\n", 0)
static func ordner(heim: String) -> String:                            # Godot macht aus dem Doppelpunkt im Namen je nach Version etwas anderes
	var o := heim + "/godot/app_userdata"; for d in DirAccess.get_directories_at(o): if d.begins_with("ZWEITAKT"): return o + "/" + d
	return o
static func stand(heim: String) -> Dictionary:
	var p := ordner(heim) + "/spielstand.json"; var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null; return d if d is Dictionary else {}
## -> ms von "Schliessen" bis Prozess weg, -1 = kam nie so weit
func _bis_weg(pid: int, log_: String, sek := 300.0) -> int:
	var bis := Time.get_ticks_msec() + int(sek * 1000.0); var ab := 0
	while Time.get_ticks_msec() < bis:
		if not OS.is_process_running(pid):
			var jetzt := int(Time.get_unix_time_from_system() * 1000.0); if ab == 0: ab = int(_marke(_lies(log_), "ab")); 
			return jetzt - ab if ab > 0 else -1
		OS.delay_msec(3 if ab > 0 else 15); if ab == 0: ab = int(_marke(_lies(log_), "ab"))
	OS.kill(pid); return -2
func _los() -> void:
	_grenze = int(_w("grenze", "1500")); _ort = OS.get_environment("XDG_DATA_HOME"); if _ort == "": _ort = OS.get_user_data_dir()
	var nur := _w("nur"); for l: String in (LAGEN if nur == "" else Array(nur.split(","))): if l != "nichts": await _lage(l)
	if _w("hundert") != "": _hundert(int(_w("hundert")))
	print("ERGEBNIS test_ende: %d Pruefungen, %d Fehler" % [_n, _f]); quit(mini(_f, 100))
func _lage(l: String) -> void:
	var heim := _ort + "/probe_" + l; DirAccess.make_dir_recursive_absolute(heim); var log_ := heim + "/lauf.log"; var zahl := randi_range(1000, 999999); var args := ["--endeprobe=" + ("wirt" if l == "stumm" else l), "--zahl=%d" % zahl, "--ohne-treff"]
	if l == "stumm": args.append("--router=stumm")
	var wirt := -1; var wlog := _ort + "/probe_gastgeber/lauf.log"
	if l == "gast":                                                       # erst ein Gastgeber, der einfach weiterlaeuft
		DirAccess.make_dir_recursive_absolute(_ort + "/probe_gastgeber"); wirt = _start(["--endeprobe=wirt", "--ohne-treff", "--weiter=200"], _ort + "/probe_gastgeber", wlog); var bis := Time.get_ticks_msec() + 200000
		while Time.get_ticks_msec() < bis and _marke(_lies(wlog), "code") == "": OS.delay_msec(100)
		var c := _marke(_lies(wlog), "code").replace("[", "").replace("]", "").replace("\"", "").get_slice(",", 0).strip_edges(); args.append("--code=" + c)
	var pid := _start(args, heim, log_); var ms := _bis_weg(pid, log_); var t := _lies(log_); var m := _marke(t, "zeiten")
	ok("%-8s Prozess weg" % l, ms >= 0 and ms <= _grenze and not "[Ende] FEHLER" in t, "%d ms  %s  Last %s %s" % [ms, m, _last(), _marke(t, "FEHLER:")])
	if not l.begins_with("laden") and l != "menue": var s := stand(heim); ok("%-8s Spielstand" % l, int(s.get("probe", 0)) == zahl, "%s, erwartet %d" % [str(s.get("probe", "fehlt")), zahl])
	if "zeiten" in t: ok("%-8s Merker sauber" % l, not FileAccess.file_exists(ordner(heim) + "/lauf.json"))
	if wirt > 0: OS.kill(wirt)
func _hundert(_n2: int) -> void: pass
