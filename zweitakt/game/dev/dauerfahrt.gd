extends "res://dev/zeitmesser.gd"
## WAECHST DER SPEICHER? Lange Fahrt kreuz und quer durch den Ort ohne Bild; jede Spielminute eine Zeile mit Knoten, Resourcen, Objekten und Arbeitsspeicher. Am Ende: wie viel kam nach Minute 3 noch dazu.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path game --script res://dev/dauerfahrt.gd -- --menue=0 --fahrt=600 --ereignisse [--stufe=niedrig]
var _z := []; var _n := 0
func _anfang(art: int, d: float) -> void:
	super(art, d)
	if art != 0 or not _faehrt: return
	_n += 1; if _n % 3600 != 1: return
	var P := Performance; var f := FileAccess.open("/proc/self/statm", FileAccess.READ); var rss := int(f.get_line().get_slice(" ", 1)) * 4 / 1024 if f else 0; var kl := {}
	for k: Node in root.find_children("*", "", true, false): var n := (k.get_script() as Script).resource_path.get_file() if k.get_script() else k.get_class(); kl[n] = int(kl.get(n, 0)) + 1
	_z.append([P.get_monitor(P.OBJECT_NODE_COUNT), P.get_monitor(P.OBJECT_RESOURCE_COUNT), P.get_monitor(P.OBJECT_COUNT), OS.get_static_memory_usage() / 1048576, rss, P.get_monitor(P.OBJECT_ORPHAN_NODE_COUNT), kl])
	var z: Array = _z[-1]; print("[Dauer] Minute %2d  Knoten %d  Resourcen %d  Objekte %d  Spiel selbst %d MB  Arbeitsspeicher %d MB  verwaist %d" % ([_n / 3600] + z.slice(0, 6)))
	if _z.size() < 5: return
	var a: Array = _z[3]; var l := []; for k in kl: if kl[k] - int(a[6].get(k, 0)) > 20: l.append("%s +%d" % [k, kl[k] - int(a[6].get(k, 0))])
	print("[Dauer]    seit Minute 3: Knoten %+d, Resourcen %+d, Arbeitsspeicher %+d MB  %s" % [z[0] - a[0], z[1] - a[1], z[4] - a[4], ", ".join(l)])
