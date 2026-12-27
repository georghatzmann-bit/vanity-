extends Node3D
## DIE FREUNDE (Easter Eggs ab 0.2.3.1): Maxi, Mert, Fabian und Najib. Dieser Knoten ist der Kern: Gruppe "kumpels" ("freunde" ist die Freundesliste, net/freunde.gd), von main.gd nach der Welt gebaut.
## Je Freund eine Datei life/freund_<wer>.gd (Grundklasse life/freund.gd). Fehlt sie, gibt es ihn eben nicht.
##   leute[wer]                                der Freund · da_und_nah(wer) -> geladen
##   signal knall(ort, staerke, wer)           1.0 = dicker Boeller, 0.3 kleiner, 0.15 Ninja-Knaller · melde_knall(ort, staerke, wer)
##                                             auf JEDEM Rechner rufen, auf dem es knallt. Entscheiden (Hund rennt weg) nur, wer fuehrt()
##   fach(wer) -> Dictionary                   Spielstand Game.state.freunde[wer] des eigenen Spielers. Zahlen kommen als float zurueck. .getroffen = true setzt kennt(wer)
##   sag(wer, satz, sek, ort)                  Untertitel und Mund. Wer fuehrt, schickt den Satz an alle; zu lesen ist er nur im Umkreis (HOERT). ort = Knoten, falls er nicht bei leute[wer].ort() steht
##   satz(wer, lage) -> String                 aus leute[wer].saetze[lage], nie zweimal hintereinander derselbe
##   handy(wer, satz)                          Nachricht aufs Handy, nur wenn man ihn schon kennt (fach.getroffen). Bleibt unter Handy, Nachrichten stehen
##   hilfe(text, ziel, tu, weite := 1.9)       F-Hinweis zu Fuss an diesem Knoten. Einmal anmelden reicht, neuer Text = nochmal rufen, text "" oder Knoten weg = abgemeldet
##                                             Auf dem Moped daneben steht dann "Absteigen". Liegt das eigene Moped naeher, geht das vor
##   figur(name, farben, eltern) -> Node3D     erfundene Person (life/freund_figur.gd: stelle, geh, schau, geste, takt ...)
##   fuehrt() · wunsch(wer, art, wert) an den Gastgeber (allein: sofort) · zustand(wer, d) an alle, ruft ueberall leute[wer].nimm(d), auch hier
##   spieler() -> {nr: Vector3} alle Spieler (auch ich) · naechster(ort) -> {nr, ort, d} · stunde() · tag() · frei() = ich habe gerade nichts Wichtiges vor
const NAMEN := {maxi = "Maxi", mert = "Mert", fabian = "Fabian", najib = "Najib"}
const LADEN := 250.0; const WEG := 300.0; const HOERT := 32.0
const Netz := preload("res://scripts/life/freunde_netz.gd")
const Figur := preload("res://scripts/life/freund_figur.gd")
signal knall(ort: Vector3, staerke: float, wer: String)
var leute := {}; var netz: RefCounted; var auch_im_menue := false          ## auch_im_menue: nur fuer Pruefstaende ohne Hauptmenue
var _t := 0.0; var _hilfen := {}; var _wahl := {}; var _zuletzt := {}; var _war_menue := true
func _init() -> void: name = "Freunde"; process_mode = Node.PROCESS_MODE_PAUSABLE; add_to_group("kumpels"); netz = Netz.new(self)
func _ready() -> void:
	for w: String in NAMEN: hol(w)
	load("res://scripts/shop/boeller.gd").hole()          # von Anfang an da, nicht erst bei Najib: Taste J nach dem Laden, und die Boeller der Mitspieler hoert und sieht man auch
func hol(w: String) -> Node3D:
	if leute.has(w): return leute[w]
	var p := "res://scripts/life/freund_%s.gd" % w; if not ResourceLoader.exists(p): return null
	var s: GDScript = load(p); if s == null or not s.can_instantiate(): push_warning("Freund defekt: " + w); return null
	var f: Node3D = s.new(); f.name = w.capitalize(); f.kern = self; f.wer = w; f.name_ = NAMEN[w]; add_child(f); leute[w] = f; f.bereit(); return f
func _process(dt: float) -> void:
	netz.takt(dt)
	if Game.in_menu and not auch_im_menue or Game.ich() == null:
		if not _war_menue: _war_menue = true; aufraeumen()
		return
	_war_menue = false; _t += dt; var weit := _t >= .5; var p := _ich_ort()
	for w: String in leute:
		var f: Node3D = leute[w]; var nah := _soll_da(f, p)
		if nah != f.geladen:
			f.geladen = nah
			if nah: f.laden()
			else: f.entladen()
		if f.geladen or f.get("wach") == true: f.takt(dt)          # wach: er ist unterwegs, auch wenn ihn hier gerade keiner sieht
		elif weit: f.takt(_t)
	if weit: _t = 0.0
	_waehle()
func _soll_da(f: Node3D, p: Vector3) -> bool: return f.da() and Vector2(f.ort().x - p.x, f.ort().z - p.z).length() < (WEG if f.geladen else LADEN)
func aufraeumen() -> void:
	for w: String in leute: var f: Node3D = leute[w]; if f.geladen: f.geladen = false; f.entladen()
	for w: String in leute: leute[w].aufraeumen()
	_hilfen.clear(); _wahl = {}
func da_und_nah(w: String) -> bool: return leute.has(w) and leute[w].geladen
func _ich_ort() -> Vector3: var i: Node3D = Game.ich(); return i.global_position if is_instance_valid(i) else Vector3.INF

# ------------------------------------------------------------------ Spielstand, Saetze, Handy
func fach(w: String) -> Dictionary:
	var a: Variant = Game.state.get("freunde"); if not a is Dictionary: a = {}; Game.state.freunde = a
	if not a.get(w) is Dictionary: a[w] = {}
	return a[w]
func kennt(w: String) -> void: fach(w).getroffen = true
func satz(w: String, lage: String) -> String:
	var l: Array = leute[w].saetze.get(lage, []) if leute.has(w) else []; if l.is_empty(): return ""
	var k := w + "/" + lage; var i := randi() % l.size(); if l.size() > 1 and i == int(_zuletzt.get(k, -1)): i = (i + 1 + randi() % (l.size() - 1)) % l.size()
	_zuletzt[k] = i; return str(l[i])
func sag(w: String, t: String, sek := 3.0, o: Node3D = null) -> void:
	if t == "": return
	if netz.online() and netz.fuehrt(): netz.alle({w = w, s = t, d = sek})
	sag_hier(w, t, sek, o)
func sag_hier(w: String, t: String, sek := 3.0, o: Node3D = null) -> void:
	var p: Vector3 = o.global_position if is_instance_valid(o) else leute[w].ort() if leute.has(w) else Vector3.INF; if t == "" or p == Vector3.INF or _ich_ort().distance_to(p) > HOERT: return
	Events.say.emit(NAMEN.get(w, w), t, sek); var f: Variant = leute[w].get("figur") if leute.has(w) else null; if is_instance_valid(f) and f.has_method("rede"): f.rede(sek)
func handy(w: String, t: String) -> void:
	var f := fach(w); if t == "" or not bool(f.get("getroffen", false)): return
	f.post_nr = int(f.get("post_nr", 0)) + 1; var l: Array = f.get_or_add("post", []); l.push_front([f.post_nr, t]); while l.size() > 3: l.pop_back()
	Events.toast.emit("Nachricht von: " + str(NAMEN.get(w, w)), t, "nachricht")
## Fuer das Handy (jobs/handy_api.gd): [{id, wer, text}] neueste zuerst
func post() -> Array:
	var o := []; for w: String in NAMEN:
		var l: Variant = fach(w).get("post"); if l is Array: for q: Variant in l: if q is Array and q.size() == 2: o.append({id = "f_%s%d" % [w, int(q[0])], wer = NAMEN[w], text = str(q[1])})
	return o

# ------------------------------------------------------------------ F
func hilfe(text: String, ziel: Node3D, tu: Callable, weite := 1.9) -> void:
	if not is_instance_valid(ziel): return
	if text == "":
		_hilfen.erase(ziel.get_instance_id()); if not _wahl.is_empty() and _wahl.ziel == ziel: _wahl = {}
	else: _hilfen[ziel.get_instance_id()] = {text = text, ziel = ziel, tu = tu, weite = weite}
func _waehle() -> void:
	_wahl = {}; var z: Node3D = Game.fuss; if not is_instance_valid(z): return
	var best := INF; var p := _ich_ort(); var zf: bool = Game.zu_fuss()
	for i: int in _hilfen.keys():
		var h: Dictionary = _hilfen[i]; if not is_instance_valid(h.ziel) or not h.ziel.is_inside_tree(): _hilfen.erase(i); continue
		var q: Vector3 = h.ziel.global_position; var d := Vector2(q.x - p.x, q.z - p.z).length(); if absf(q.y - p.y) > 2.2 or d > (float(h.weite) if zf else float(h.weite) + 2.2) or d >= best: continue
		best = d; _wahl = h.duplicate(); _wahl.d = d
## zufuss.gd fragt: Gehoert F gerade einem Freund? d = Abstand zum eigenen Moped, falls das auch in Reichweite ist
func f_meins(d := INF) -> bool: return not _wahl.is_empty() and is_instance_valid(_wahl.ziel) and float(_wahl.d) < d and Game.zu_fuss()
func hinweis() -> Dictionary: return {taste = "interagieren", text = _wahl.text} if not _wahl.is_empty() else {}
func hinweis_moped() -> String: return "Absteigen" if not _wahl.is_empty() and not Game.zu_fuss() else ""
func druck() -> bool:
	if _wahl.is_empty() or not (_wahl.tu as Callable).is_valid(): return false
	var tu: Callable = _wahl.tu; _wahl = {}; tu.call(); return true

# ------------------------------------------------------------------ Knall, Leute, Netz
func melde_knall(o: Vector3, staerke: float, w: String) -> void: knall.emit(o, clampf(staerke, 0.0, 2.0), w)
func figur(n: String, farben: Dictionary, eltern: Node) -> Node3D: var f: Node3D = Figur.new(); f.name = n if n != "" else "Figur"; eltern.add_child(f); f.bauen(farben); return f
func fuehrt() -> bool: return netz.fuehrt()
func wunsch(w: String, art: String, wert: Variant = null) -> void:
	if not fuehrt(): netz.wunsch(w, art, wert)
	elif leute.has(w): leute[w].wunsch(netz.ich(), art, wert)
func zustand(w: String, d: Dictionary) -> void:
	if not fuehrt() or not leute.has(w): return
	if netz.online(): netz.alle({w = w, z = d})
	leute[w].nimm(d)
## Viele kleine Meldungen (Ort beim Fahren): ohne Sicherung, nur an die anderen
func eil(w: String, d: Dictionary) -> void: if fuehrt() and netz.online(): netz.alle({w = w, z = d}, false)
func spieler() -> Dictionary:
	var o := {}; if netz.online(): for nr: int in netz.net.players: var k: Variant = netz.net.players[nr].knoten; if nr != netz.net.ich and is_instance_valid(k) and not netz.net.players[nr].get("fehlt", false): o[nr] = k.ort()
	var p := _ich_ort(); if p != Vector3.INF: o[netz.ich()] = p
	return o
func naechster(o: Vector3) -> Dictionary:
	var b := {nr = 0, ort = Vector3.INF, d = INF}; var l := spieler(); for nr: int in l: var d: float = (l[nr] as Vector3).distance_to(o); if d < b.d: b = {nr = nr, ort = l[nr], d = d}
	return b
func stunde() -> float: return float(Game.state.get("hour", 12.0))
func tag() -> int: var j := get_tree().get_first_node_in_group("jobs"); return int(j.tag) if j else 1
## Kein Auftrag, kein Rennen, keine Polizei: dann darf ein Freund ihn ansprechen oder anschreiben
## wer = der Freund, der fragt: Solange man gegen Mert faehrt, sprechen einen die anderen nicht an
func frei(wer := "") -> bool:
	if wer != "mert" and leute.has("mert") and bool(leute.mert.get("rennt")): return false
	var j := get_tree().get_first_node_in_group("jobs"); if j and j.get("current") is Dictionary and not j.current.is_empty(): return false
	var z: Variant = Game.fuss; if is_instance_valid(z) and (z._im_rennen() or z.sperre != "" or not z.halt.is_empty()): return false
	var m := get_tree().get_first_node_in_group("missions"); return m == null or not is_instance_valid(m.get("lauf"))
