extends RefCounted
## FREUNDE IM NETZ. Der Gastgeber fuehrt, Spieler schicken Wuensche. Eine Nachrichtenart "freunde":
##   Spieler -> Gastgeber  {w = wer, a = art, x = wert}                 kern.wunsch()
##   Gastgeber -> alle     {w, z = Zustand} kern.zustand() · {w, s = Satz, d = Sekunden} kern.sag()
## Wer spaeter kommt oder kurz weg war, bekommt den Zustand aller Freunde. Wechselt der Gastgeber, fuehrt der neue mit dem Zustand weiter, den er schon hat.
const Paket := preload("res://scripts/net/paket.gd")
var kern: Node3D; var net: Node = null; var _suche := 0.0; var _nach := {}; var _fuehrte := true
func _init(k: Node3D) -> void: kern = k
func online() -> bool: return is_instance_valid(net) and bool(net.online) and net.players.size() > 0
func fuehrt() -> bool: return not online() or bool(net.gastgeber)
func ich() -> int: return int(net.ich) if online() else 1
func takt(dt: float) -> void:
	if not is_instance_valid(net):
		net = null; _suche -= dt; if _suche > 0.0 or not kern.is_inside_tree(): return
		_suche = 1.0; net = kern.get_tree().get_first_node_in_group("net"); if net == null or not "arten" in net: net = null; return
		net.arten["freunde"] = _vom_netz; for q: String in ["player_joined", "wieder"]: net.connect(q, func(nr: int) -> void: _nach[nr] = 1.2)
		net.connect("player_left", func(nr: int) -> void: _nach.erase(nr))
	if not online(): _nach.clear(); return
	for nr: int in _nach.keys():
		_nach[nr] -= dt; if _nach[nr] > 0.0: continue
		_nach.erase(nr); if not net.gastgeber or nr == net.ich or not net._pid.has(nr): continue
		for w: String in kern.leute: var z: Dictionary = kern.leute[w].zustand(); if not z.is_empty(): net._an(net._pid[nr], {t = "freunde", w = w, z = z})
func wunsch(w: String, art: String, x: Variant) -> void: net._an(1, {t = "freunde", w = w, a = art, x = x})
func alle(d: Dictionary, sicher := true) -> void: d.t = "freunde"; net.an_alle(d, sicher)
func _vom_netz(von: int, d: Dictionary) -> void:
	if not is_instance_valid(kern) or Game.in_menu and not kern.auch_im_menue: return
	var w := Paket.wort(d, "w", 12); if not kern.leute.has(w): return
	if net.gastgeber:
		var a := Paket.wort(d, "a", 24); if a != "": kern.leute[w].wunsch(von, a, d.get("x"))
		return
	if d.get("z") is Dictionary: kern.leute[w].nimm(d.z)
	elif d.has("s"): kern.sag_hier(w, Paket.satz(d.s), Paket.zahl(d, "d", 1.0, 8.0, 3.0))
