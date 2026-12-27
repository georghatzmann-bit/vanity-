extends "res://dev/test_sitz.gd"
## EIN FREUND IM McDONALD'S (net/mitsitz.gd), ohne Bild: Ich gehe mit dem Tablett los, setze mich, esse, stehe mit dem Tablett auf. Alles, was dabei an die anderen geht, wird mitgeschrieben und danach einem Mitfahrer vorgespielt. Er muss dasselbe tun.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_mitsitz.gd -- [--plaetze=20-20]
class Netz extends Node:
	var b: Array = []
	func bestellungen() -> Array: return b
	func meine() -> Dictionary: return {}
	func mein_platz() -> int: return 0
	func ich() -> int: return 1
const LADEN := "extends \"res://scripts/shop/mcd.gd\"\nvar tab: Node3D\nvar num: Node3D\nfunc tablett_von(wer: int) -> Node3D: return tab if wer == 2 else null\nfunc nummer_von(wer: int) -> Node3D: return num if wer == 2 else null\n"          # erst im Lauf uebersetzt, vorher kennt Godot hier die Autoloads nicht
func neuer_laden() -> Node3D: var s := GDScript.new(); s.source_code = LADEN; s.reload(); return s.new()
func _run() -> void:
	OS.set_environment("ZT_TEIL", "freund"); await super()
func t_freund(pl: Array[int]) -> void:
	var F: GDScript = load("res://scripts/net/mitfuss.gd"); var MS: GDScript = load("res://scripts/net/mitsitz.gd"); var nz := Netz.new(); m.add_child(nz); m.netz = nz
	var fr: Node3D = load("res://scripts/net/mitfahrer.gd").new(); fr.auch_ohne_bild = true; root.add_child(fr); fr.setup(2, "Freund", Color.RED, g.stock_config("s51")); await bis(1200, func() -> bool: return is_instance_valid(fr.n) and is_instance_valid(fr.n.rider))
	var z: RefCounted = load("res://scripts/bike/bike_state.gd").new(); z.transform = Transform3D(Basis(), m.welt(Vector2(8, -8))); var Pa: GDScript = load("res://scripts/net/paket.gd"); var e := {knoten = fr}; var folge: Array = []; var ich: Array = []; var s := 0; var bisse := [0]
	for nr in pl:
		folge.clear(); ich.clear(); var p: Dictionary = m.platz(nr); await hin(p); var t := tablett(); f.sitz.trage(t); await takte(60); f.sitz.setzen(p); var st := 2; var i := 0; var zu := 0; var stufen: Array = []; var fall := func(x: String) -> void: if x == "biss": bisse[0] += 1
		f.sitz.fertig.connect(fall)
		while i < 60 * 45:          # ich
			await physics_frame; i += 1
			if f.sitz.sitzt() and f.sitz.traegt() and not f.sitz.beschaeftigt(): f.sitz.leg_ab(p.tablett); st = 4; f.sitz.mahl = t
			if i == 60 * 28: st = 5; f.sitz.aufstehen(t)
			if i > 60 * 29 and f.zustand == f.Z.LAUFEN: zu += 1; if zu > 60: break
			stufen = t.stufen_liste(); var d := {t = "fuss", nr = 2, s = 0, a = 1, x = f.global_position.x, y = f.global_position.y, z = f.global_position.z, g = f.gier, v = f.gang.v, l = 0, u = 0, b = 0.0}; var zi: Dictionary = MS.von_mir(f); if not zi.is_empty(): d.mc = zi
			ich.append([f.gang.r.global_transform * (f.gang.r.P[0] as Vector3), f.sitz.phase]); if i % 6 == 0: folge.append([i, d, st if st != 2 else 0, stufen.duplicate()])
		ok("%d ich: gegessen, mit Tablett aufgestanden" % nr, bisse[0] > 1 and f.sitz.traegt_was() == t, "%d Bissen, %.1f s" % [bisse[0], i / 60.0]); f.sitz.fertig.disconnect(fall); f.sitz.lass_los(); t.queue_free(); f._auf_die_fuesse(m.welt(Vector2(9, 6))); await takte(10)
		# der Freund
		var ft := tablett(); m.tab = ft; ft.global_transform = p.tablett; var k := 0; var phasen := {}; var weit := 0.0; var weit_t := 0.0; var ruck := 0.0; var alt := Vector3.ZERO; var iss := 0; var war := false; var lang := ich.size() + 90; nz.b = [{wer = 2, st = 0, stufen = [0, 0, 0]}]
		for j in lang:
			while k < folge.size() and int(folge[k][0]) <= j:
				var x: Array = folge[k]; k += 1; s += 1; x[1].s = s; F.an_spieler(e, F.sauber(bytes_to_var(var_to_bytes(x[1])), 2)); nz.b = [{wer = 2, st = x[2], stufen = x[3]}]
				z.transform = Transform3D(Basis(), m.welt(Vector2(8, -8))); fr.paket(Pa.entpacke(Pa.packe(z, {}, Time.get_ticks_msec())))
			if j >= ich.size() and j % 6 == 0 and not folge.is_empty(): var x: Array = folge[-1]; s += 1; x[1].s = s; F.an_spieler(e, F.sauber(bytes_to_var(var_to_bytes(x[1])), 2))
			await physics_frame; await process_frame
			var si: Node = fr.fuss.sitzt.sitz if fr.fuss else null; var r: Node3D = fr.n.rider; var b := r.global_transform * (r.P[0] as Vector3)
			if si: phasen[si.phase] = int(phasen.get(si.phase, 0)) + 1; var is_: bool = si.isst(); if is_ and not war: iss += 1
			if si: war = si.isst()
			if j > 30 and j < ich.size():
				var ab: float = b.distance_to(ich[j][0]); if ab > weit: weit = ab; weit_t = j / 60.0
				ruck = maxf(ruck, b.distance_to(alt)); if arg.has("dbg") and b.distance_to(alt) > .028: print("     Ruck %.3f bei %.2f s %s / ich %s %.3f, ab %.3f  gang %s netz %s schritt %s" % [b.distance_to(alt), j / 60.0, si.phase if si else "-", ich[j][1], (ich[j][0] as Vector3).distance_to(ich[j - 1][0]), ab, m.lokal(fr.fuss.gang.ort), m.lokal(fr.fuss.ort), si._plan.size() if si else -1])
			alt = b
		var si2: Node = fr.fuss.sitzt.sitz; ok("%d Freund setzt sich, isst, steht auf" % nr, phasen.has("setzt") and phasen.has("sitzt") and phasen.has("auf") and si2 != null and si2.phase == "", str(phasen)); ok("%d Freund isst" % nr, iss > 0, "%d mal, ich %d" % [iss, bisse[0]]); ok("%d Freund traegt das Tablett" % nr, si2 != null and si2.traegt_was() == ft)
		ok("%d Freund ist, wo ich bin" % nr, weit < .9, "hoechstens %.2f m auseinander (bei %.1f s), groesster Schritt %.3f m je Bild" % [weit, weit_t, ruck]); bisse[0] = 0; nz.b = []; m.tab = null; await takte(30); ok("%d abgegeben: Haende leer" % nr, si2 == null or not is_instance_valid(si2) or not si2.traegt()); ft.queue_free()
	ok("Unsinn wird verworfen", MS.sauber({p = "x", f = 9}).is_empty() and MS.sauber(3).is_empty() and MS.sauber({p = 9999, f = 3}).is_empty()); fr.queue_free(); await takte(5)
