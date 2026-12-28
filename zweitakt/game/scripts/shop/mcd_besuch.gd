extends Node
## DER BESUCH IM McDONALD'S: bestellen, Nummer mitnehmen, hinsetzen, Nummer hinstellen, warten, essen, aufstehen, Tablett abgeben. mcd.gd legt den Knoten an und reicht F durch.
##   f_meins() · hinweis() · druck()                Was F gerade tut, steht in wahl: {art, text, ...}
##   nummer_knoten(n) · tablett_von(spieler) · nummer_von(spieler)     Dinge, die es im Raum gibt, eines je Bestellung
## Der Stand (wer sitzt wo, was ist bezahlt, was ist gegessen) gehoert net/mcd_netz.gd; die Bewegungen gehoeren bike/zufuss_sitz.gd; die Mitarbeiterin bringt das Tablett (mcd_bedienung.gd).
## Hier wird nur entschieden, was als Naechstes dran ist. Alles geht jederzeit abzubrechen: weglaufen, Sturz, Festnahme, aufs Moped steigen.
const Tablett := preload("res://scripts/shop/mcd_tablett.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const Karte := preload("res://scripts/shop/mcd_karte.gd")
const SAEULE := "res://scripts/ui/mcd_saeule.gd"
const St := {NUMMER = 1, BEZAHLT = 2, STEHT = 3, DA = 4, TRAEGT = 5}
const SEHR_NAH := 1.1; const NAH := 1.25     ## Umkreis zur Saeule, zum Platz und zur Rueckgabe (m)
var mcd: Node; var wahl := {}
var _nimmt := -1; var _merk := false; var _halten := false; var _gesagt := false          ## Ding auf dem Tablett, das als naechstes dran ist · F im Kauen gedrueckt (zaehlt einmal) · F gehalten: er isst weiter · Tasten erklaert
var _tab := {}; var _num := {}; var _vorn := {}          ## Bestellnummer -> Tablett · Bestellnummer -> Aufsteller · Saeule -> {n, k} vorderster Aufsteller im Halter
var _num_weg := {}; var _seit := {}; var _alt_tab: Array = []          ## Nummer schon mitgenommen · seit wann im Stand (s) · abgegebene Tabletts {k, t}
var _s := {}                                 ## Saeule, an der ich stehe
var _geh := {}; var _an: Node = null; var _wartet := ""; var _t := 0.0; var _haelt := false; var _tipp_t := 0.0; var _auf := false; var _rueck := {}; var _leer := 0.0          ## so lange (s) fehlt ihm schon, was er laut Stand in der Hand haben muesste

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; mcd.netz.antwort.connect(_antwort); mcd.netz.stand.connect(func(_d: Dictionary) -> void: _dinge()); mcd.bereit.connect(_bereit)
func _bereit() -> void:
	_dinge(); if mcd.bedienung and not mcd.bedienung.abgestellt.is_connected(_abgestellt): mcd.bedienung.abgestellt.connect(_abgestellt); mcd.bedienung.nummer_weg.connect(_nummer_weg)
func _fuss() -> Node3D: var f: Variant = Game.get("fuss"); return f if f is Node3D and is_instance_valid(f) else null
func _sitz() -> Node: var f := _fuss(); return f.sitz if f and f.get("sitz") else null
func _klang(n: String, o: Vector3, db := 0.0) -> void: if mcd.klang: mcd.klang.go(n, o, db)

# ================================================================ Was F gerade tut
func f_meins() -> bool: return not wahl.is_empty() or not _geh.is_empty() or _wartet != "" or not _s.is_empty()
func hinweis() -> Dictionary: return {taste = "interagieren", text = wahl.text} if not wahl.is_empty() and _geh.is_empty() and _wartet == "" else {}
func druck() -> bool:
	if not _geh.is_empty() or _wartet != "" or not _s.is_empty(): return true
	var f := _fuss(); if f == null: return false
	var w := _suche(); if w.is_empty(): return _sitz() != null and _sitz().sitzt()          # auf dem Weg zum Stuhl dreht er mit F wieder um
	match str(w.art):
		"saeule": _wartet = "saeule"; mcd.netz.wunsch("saeule", {s = w.nr})
		"platz": _wartet = "platz"; mcd.netz.wunsch("platz", {p = w.nr})
		"biss": _halten = true; _beisse(int(w.nr))
		"auf":
			if _sitz().isst(): return true          # der letzte Bissen ist noch im Mund: wer schnell drueckt, soll nicht aus Versehen aufstehen
			_aufstehen()
		"rueck": _abgeben(w)
		"tablett": _wartet = "nimm"; mcd.netz.wunsch("nimm")
		"nichts": pass
	return true
func _suche() -> Dictionary:
	var f := _fuss(); var s := _sitz(); if f == null or s == null or not mcd.geladen(): return {}
	var netz: Node = mcd.netz; var b: Dictionary = netz.meine(); var st := int(b.get("st", 0)); var n := int(b.get("n", 0))
	if s.an():
		if not s.sitzt() or _legt(s, st): return {}
		if st != St.DA or s.mahl == null or not is_instance_valid(s.mahl) or int(f._gesucht) > 0: return {art = "auf", text = "Aufstehen"}
		var i := _dran(s); if i < 0: return {art = "auf", text = "Tüte wegbringen" if n >= 200 else "Tablett wegbringen"}
		return {art = "biss", nr = i, text = _wort(s.mahl, i)}
	if not f.aktiv or f.zustand != f.Z.LAUFEN or not mcd.innen(f.global_position) or s.beschaeftigt(): return {}
	var o: Vector3 = f.global_position; var blick: Vector3 = Basis(Vector3.UP, f.gier) * Vector3.FORWARD; var jagd: bool = int(f._gesucht) > 0
	if s.traegt() and st == St.TRAEGT:
		var rest := range(b.sachen.size()).any(func(i: int) -> bool: return int(b.stufen[i]) < Karte.stufen(b.sachen[i]))          # liegt noch Essen drauf, geht der Stuhl vor: weggeben nur, wenn er die Rueckgabe wirklich ansieht
		for i in mcd.orte.rueckgabe.size():
			var r: Dictionary = mcd.rueckgabe(i + 1); var zu: Vector3 = (mcd.welt(mcd.v2(mcd.orte.rueckgabe[i].ort)) - o) * Vector3(1, 0, 1)          # ein Tisch gleich daneben: wohin er schaut, zaehlt
			if r.steh.distance_to(o) < NAH and (zu.normalized().dot(blick) > (.92 if rest else .25) or _bester_platz(o, blick) == 0): return {art = "rueck", nr = i + 1, r = r, text = "Tüte wegwerfen" if n >= 200 else "Tablett abgeben"}
	var frei: bool = st == 0 or st >= St.DA
	if frei and not s.traegt():
		var beste := SEHR_NAH; var w := {}
		for i in mcd.orte.saeulen.size():
			var q: Dictionary = mcd.orte.saeulen[i]; var steh: Vector3 = mcd.welt(mcd.v2(q.steh)); var d := steh.distance_to(o); if d > beste: continue
			var hin: Vector3 = (mcd.welt(mcd.v2(q.ort)) - o) * Vector3(1, 0, 1); if hin.normalized().dot(blick) < .35 or netz.saeule_von(i + 1) not in [0, -1, netz.ich()]: continue
			beste = d; w = {art = "saeule", nr = i + 1, text = "Bestellen"}
		if not w.is_empty():
			if jagd: return {art = "nichts", text = "Im Moment nicht möglich"}
			return w if netz.saeule_von(w.nr) != -1 else {}
	if st == St.DA and n >= 200 and not s.traegt() and mcd.welt(mcd.v2(mcd.orte.abholung.steh)).distance_to(o) < 1.7: return {art = "tablett", text = "Tüte nehmen"}
	var p := _bester_platz(o, blick); if p > 0: return {art = "nichts", text = "Im Moment nicht möglich"} if jagd else {art = "platz", nr = p, text = "Hinsetzen"}
	if st == St.DA and n < 200 and not s.traegt() and _tab.has(n) and is_instance_valid(_tab[n]) and (_tab[n] as Node3D).global_position.distance_to(o + Vector3(0, .75, 0)) < 1.2: return {art = "tablett", text = "Tablett nehmen"}
	return {}
func _legt(s: Node, st: int) -> bool: return _wartet != "" or st in [St.BEZAHLT, St.TRAEGT] and s.traegt() and s.beschaeftigt()
## Freier Platz, zu dem man von hier in einem Schritt kommt. Lieber den, zu dem man hinsieht, und nicht am Tisch von Fremden
func _bester_platz(o: Vector3, blick: Vector3) -> int:
	var l: Vector2 = mcd.lokal(o); var bv: Vector2 = mcd.lokal(o + blick) - l; var best := 0; var wert := 99.0; var netz: Node = mcd.netz
	for p: Dictionary in mcd.orte.plaetze:
		var g: Vector2 = mcd.v2(p.gang); var d := g.distance_to(l); if d > NAH: continue
		var nr := int(p.nr); if netz.platz_von(nr) != 0 or _verstellt(p): continue
		var zu: Vector2 = mcd.v2(p.ort) - l; var v := d + zu.length() * .5 - (zu.normalized().dot(bv) * .7 if zu.length() > .05 else 0.0)
		for q: Dictionary in mcd.orte.plaetze: if int(q.tisch) == int(p.tisch) and netz.platz_von(int(q.nr)) == -1: v += .8; break
		if mcd.gaeste and mcd.gaeste.gegenueber(nr).any(func(q: int) -> bool: return netz.platz_von(q) != 0): v += .8          # Schulter an Schulter am schmalen Gang nur, wenn sonst nichts frei ist
		if v < wert: wert = v; best = nr
	return best
## Auf der Bank kommt man nicht an dem vorbei, der vorn sitzt
func _verstellt(p: Dictionary) -> bool:
	if str(p.art) != "bank": return false
	var g: Vector2 = mcd.v2(p.gang); var weit := g.distance_to(mcd.v2(p.ort))
	for q: Dictionary in mcd.orte.plaetze:
		if q != p and str(q.art) == "bank" and int(q.tisch) == int(p.tisch) and absf(float(q.blick) - float(p.blick)) < 1.0 and mcd.netz.platz_von(int(q.nr)) != 0 and g.distance_to(mcd.v2(q.ort)) < weit - .1: return true
	return false

# ================================================================ Antworten des Gastgebers
func _antwort(was: String, ja: bool, d: Dictionary) -> void:
	var f := _fuss(); var s := _sitz(); if was == _wartet: _wartet = ""
	if f == null or s == null: return
	match was:
		"saeule":
			if not ja: Events.toast.emit("Besetzt", "Nimm die Säule daneben.", "info"); return
			if f.zustand != f.Z.LAUFEN: mcd.netz.wunsch("saeule_frei"); return
			var q: Dictionary = mcd.saeule(int(d.s)); if q.is_empty(): return
			_s = q; _laufe(q.steh, q.gier, _bestellen)
		"platz":
			if not ja:
				var st := int(d.get("statt", 0)); if st > 0 and mcd.platz(st).gang.distance_to(f.global_position) < 2.2: _wartet = "platz"; mcd.netz.wunsch("platz", {p = st})
				else: Events.toast.emit("Besetzt", "Hier sitzt schon jemand.", "info")
				return
			if f.zustand != f.Z.LAUFEN or not f.halt.is_empty() or not s.setzen(mcd.platz(int(d.p))): mcd.netz.wunsch("auf")
		"nimm":
			if not ja or s.an(): return
			var b: Dictionary = mcd.netz.meine(); var n := int(b.get("n", 0)); var k: Node3D = _tab.get(n); if k == null or not is_instance_valid(k): return
			if n >= 200: s.nimm(k, "r")
			else: s.trage(k)
		"hin": if ja and s.sitzt(): _vor_mir()

# ================================================================ Saeule
func _bestellen() -> void:
	var u := _oberflaeche(); if u == null or _s.is_empty(): _saeule_los(); return
	if not u.oeffne(_s): _saeule_los()
func _oberflaeche() -> Node:
	if mcd.saeulen_ui and is_instance_valid(mcd.saeulen_ui): return mcd.saeulen_ui
	var g: GDScript = load(SAEULE) if ResourceLoader.exists(SAEULE) else null; if g == null or not g.can_instantiate(): return null
	var u: Node = g.new(); mcd.saeulen_ui = u; mcd.add_child(u)
	u.geschlossen.connect(func(_g: String) -> void: _saeule_los())
	u.tippt.connect(func(o: Vector3) -> void: var s := _sitz(); _klang("mcd_tippen", o, -4.0); if s: s.tippe(o))
	u.nimmt_nummer.connect(_nimm_nummer)
	u.zahlt.connect(func() -> void: var s := _sitz(); if s and _s.get("karte"): s.zeige_karte(_s.karte.global_position))
	u.bon_da.connect(func() -> void: if _s.get("bon"): _klang("mcd_bon", _s.bon.global_position, -2.0))
	return u
func _saeule_los() -> void: if not _s.is_empty(): _s = {}; mcd.netz.wunsch("saeule_frei")
## Der vorderste Aufsteller geht aus dem Halter in seine linke Hand; dahinter steht schon der naechste
func _nimm_nummer(n: int) -> void:
	var s := _sitz(); var k := _nummer_bauen(n); if s and k and s.traegt_was() != k: s.nimm(k, "l")

# ================================================================ Dinge im Raum
func nummer_knoten(n: int) -> Node3D: var k: Variant = _num.get(n); return k if k != null and is_instance_valid(k) and not _num_weg.has(n) else null
func tablett_von(wer: int) -> Node3D:
	for b: Dictionary in mcd.netz.bestellungen(): if int(b.wer) == wer and int(b.st) >= St.DA: var k: Variant = _tab.get(int(b.n)); return k if k != null and is_instance_valid(k) else null
	return null
func nummer_von(wer: int) -> Node3D:
	for b: Dictionary in mcd.netz.bestellungen(): if int(b.wer) == wer and int(b.st) < St.DA and int(b.n) < 200: return nummer_knoten(int(b.n))
	return null
func _nummer_bauen(n: int) -> Node3D:
	if nummer_knoten(n): return _num[n]
	if n >= 200 or _num_weg.has(n) or not mcd.geladen(): return null
	var k := Tablett.nummer(n); mcd.add_child(k); _num[n] = k; var b: Dictionary = mcd.netz.nach_nr(n); var h: Node3D = mcd.knoten("saeule%d_halter" % int(b.get("halter", 0))); if h: k.global_transform = h.global_transform.orthonormalized()
	if int(b.get("st", 0)) >= St.STEHT: _nummer_hin(b, k)
	return k
func _nummer_hin(b: Dictionary, k: Node3D) -> void: var p: Dictionary = mcd.platz(int(b.get("platz", 0))); if not p.is_empty(): k.global_transform = p.nummer
func _nummer_weg(n: int) -> void: _num_weg[n] = true; if _num.has(n): var k: Variant = _num[n]; _num.erase(n); if k != null and is_instance_valid(k): _klang("mcd_nummer", k.global_position, -6.0)
func _abgestellt(n: int, t: Node3D) -> void:
	if _tab.has(n) and is_instance_valid(_tab[n]) and _tab[n] != t: _tab[n].queue_free()
	_tab[n] = t; _klang("mcd_tablett", t.global_position); mcd.netz.geliefert(n); _t = 0.0
func _haelt_wer(k: Node3D) -> bool: return get_tree().get_nodes_in_group("sitz").any(func(s: Node) -> bool: return s.gang != null and s.traegt_was() == k)
## Nach jeder Aenderung im Stand: was fehlt, kommt dazu, was es nicht mehr gibt, verschwindet
func _dinge() -> void:
	if not mcd.geladen(): return
	var da := {}; var ich: int = mcd.netz.ich(); var s := _sitz()
	for b: Dictionary in mcd.netz.bestellungen():
		var n := int(b.n); var st := int(b.st); da[n] = true; if not _seit.has(n) or _seit[n][0] != st: _seit[n] = [st, 0.0]
		if n < 200 and st <= St.STEHT: _nummer_bauen(n)
		if _tab.has(n) and is_instance_valid(_tab[n]) and _tab[n].has_method("setze_stufen") and int(b.wer) != ich: _tab[n].setze_stufen(b.stufen)
	for n: int in _seit.keys(): if not da.has(n): _seit.erase(n)
	for n: int in _num_weg.keys(): if not da.has(n): _num_weg.erase(n)
	for n: int in _num.keys():
		if da.has(n): continue
		var k: Variant = _num[n]; _num.erase(n); if k == null or not is_instance_valid(k): continue
		if s and s.traegt_was() == k: s.lass_los()
		k.queue_free()
	for n: int in _tab.keys():
		if da.has(n): continue
		var k: Variant = _tab[n]; _tab.erase(n); if k == null or not is_instance_valid(k): continue
		if s and s.traegt_was() == k: s.lass_los()
		_wohin(k)
	while not halter_schritt(): pass
## In jedem Halter steht der vorderste Aufsteller; je Aufruf hoechstens einer neu. true = alle da
func halter_schritt() -> bool:
	for i in mcd.orte.saeulen.size():
		var l: Array = mcd.netz.halter(i + 1); var n := int(l[0]) if not l.is_empty() else 0; var h: Node3D = mcd.knoten("saeule%d_halter" % (i + 1)); if h == null: continue
		var alt: Variant = _vorn[i][1] if _vorn.has(i) else null; var gut: bool = alt != null and is_instance_valid(alt); if _vorn.has(i) and _vorn[i][0] == n and (gut or n == 0): continue
		if gut: alt.queue_free()
		_vorn[i] = [n, null]; if n > 0: var k := Tablett.nummer(n); h.add_child(k); _vorn[i][1] = k
		return false
	return true
## Tablett ohne Besitzer: an der Rueckgabe bleibt es noch kurz stehen, sonst hat es jemand weggeraeumt
func _wohin(k: Node3D) -> void:
	for i in mcd.orte.rueckgabe.size():
		var r: Dictionary = mcd.rueckgabe(i + 1); if k.global_position.distance_to(r.ablage.origin) < 1.6 and k.has_method("dinge"):
			var hoch := 0.0; for a: Dictionary in _alt_tab: if is_instance_valid(a.k) and a.k.global_position.distance_to(r.ablage.origin) < .4: hoch += .022
			k.global_transform = Transform3D(r.ablage.basis, r.ablage.origin + Vector3(0, hoch, 0)); _alt_tab.append({k = k, t = 40.0}); return
	k.queue_free()

# ================================================================ Laufen, aufstehen, abgeben
func _laufe(ziel: Vector3, gier: float, dann: Callable) -> void: _geh = {ziel = ziel, gier = gier, dann = dann, t = 0.0}
func _geht(dt: float) -> void:
	var f := _fuss(); if f == null or f.zustand != f.Z.LAUFEN or not f.halt.is_empty(): _geh_ende(false); return
	_geh.t += dt; var d: Vector3 = (_geh.ziel - f.global_position) * Vector3(1, 0, 1); var w := d.length(); var dg := wrapf(float(_geh.gier) - f.gier, -PI, PI)
	if w > .30 and _geh.t < 1.6: f.fern = {weg = Vector2(d.x, d.z).normalized() * clampf(w * 1.5, .5, 1.0)}; return
	f.fern = {weg = Vector2.ZERO}; if w > .01 and _geh.t < 2.4: f.global_position += d.normalized() * minf(dt * .9, w)
	f.gier = wrapf(f.gier + clampf(dg * 7.0, -4.2, 4.2) * dt, -PI, PI)
	if absf(dg) < .06 and w < .05 or _geh.t > 2.8: _geh_ende(true)
func _geh_ende(gut: bool) -> void:
	var f := _fuss(); if f: f.fern = {}
	var g := _geh; _geh = {}; if gut: (g.dann as Callable).call()
	else: _saeule_los(); _rueck = {}
func _aufstehen() -> void:
	var s := _sitz(); if s == null: return
	var b: Dictionary = mcd.netz.meine(); var n := int(b.get("n", 0)); var k: Node3D = _tab.get(n) if int(b.get("st", 0)) == St.DA and n < 200 else null
	if k and is_instance_valid(k) and k.global_position.distance_to(s.p.tablett.origin) < .5: mcd.netz.wunsch("nimm"); s.aufstehen(k)
	else: s.aufstehen()
func _abgeben(w: Dictionary) -> void: _rueck = w; _laufe(w.r.steh, w.r.gier, _kippen)
func _kippen() -> void:
	var s := _sitz(); if s == null or not s.traegt() or _rueck.is_empty(): _rueck = {}; return
	if str(_rueck.r.art) == "station": s.kipp_aus(_rueck.r.klappe)
	s.leg_ab(_rueck.r.ablage)
## Das Tablett vor mir ist meins: essen
func _vor_mir() -> void:
	var s := _sitz(); if s == null or not s.sitzt() or s.mahl != null: return
	var b: Dictionary = mcd.netz.meine(); if int(b.get("st", 0)) != St.DA: return
	var k: Variant = _tab.get(int(b.n)); if k == null or not is_instance_valid(k) or not k.has_method("dinge") or k.global_position.distance_to(s.p.tablett.origin) > .5: return
	s.mahl = k; _tipp_t = 0.0; s.von_selbst = Vector2(24, 28); s._mahl_t = 25.0; _nimmt = -1; _merk = false
	if not _gesagt: _gesagt = true; Events.toast.emit("Guten Appetit", "%s abbeißen, gehalten isst du weiter. %s und %s wechselt, Leertaste steht auf." % [Eingabe.label("interagieren"), Eingabe.label("links"), Eingabe.label("rechts")], "info")

# ================================================================ Signale der Figur
func _verbinde() -> void:
	var s := _sitz(); if s == _an: return
	_an = s; _rueck = {}; _leer = 0.0; if s: s.fertig.connect(_fertig)
func _fertig(was: String) -> void:
	var s := _sitz(); if s == null: return
	var f := _fuss(); var hier: Vector3 = f.global_position + Vector3(0, .9, 0); var netz: Node = mcd.netz; var b: Dictionary = netz.meine(); var st := int(b.get("st", 0)); var n := int(b.get("n", 0))
	match was:
		"setzen":
			_auf = false; if s.traegt() and st == St.BEZAHLT: s.leg_ab(s.p.nummer)
			elif s.traegt() and st == St.TRAEGT: s.leg_ab(s.p.tablett if n < 200 else s.p.nummer)
			else: _vor_mir()
		"aufstehen": netz.wunsch("auf")
		"nimm": _klang("mcd_nummer" if n < 200 else "mcd_papier", hier, -5.0)
		"trage": _klang("mcd_heben", hier, -3.0)
		"leg_ab":
			if not _rueck.is_empty(): _klang("mcd_stapel", hier); _rueck = {}; netz.wunsch("rueck")
			elif st == St.BEZAHLT:
				_klang("mcd_nummer", hier); if s.an(): netz.wunsch("hin")
			elif st == St.TRAEGT and s.an(): _klang("mcd_tablett" if n < 200 else "mcd_papier", hier); netz.wunsch("hin")
		"geleert":
			_klang("mcd_klappe", hier); var k: Variant = _tab.get(n); if k != null and is_instance_valid(k) and k.has_method("dinge"): k.setze_stufen(k.dinge().map(func(d: Dictionary) -> int: return 99)); if k.has_method("ausgekippt"): k.ausgekippt()
		"tippen": pass
		"karte": _klang("mcd_karte", hier, -2.0)
		"biss":
			if s.mahl == null: return
			var i: int = s.biss_i; netz.wunsch("iss", {d = i}); _mund(s, i); var g := ""; for d: Dictionary in s.mahl.dinge(): if int(d.i) == i: g = str(d.griff)
			if g in ["happen", "tunken"]: _klang("mcd_greifen", hier, -6.0)
			elif g == "zwei": _klang("mcd_papier", hier, -8.0)
		"weg": _weg()
## Sturz, Festnahme, aufs Moped gestiegen: Haende leer, nichts bleibt haengen
func _weg() -> void:
	var netz: Node = mcd.netz; var b: Dictionary = netz.meine(); var st := int(b.get("st", 0)); _wartet = ""; _rueck = {}
	if netz.mein_platz() > 0: netz.wunsch("auf")
	if st == St.TRAEGT: netz.wunsch("rueck")
	elif st == St.BEZAHLT: netz.storniere("Du bist ohne Nummer gegangen.")
	elif st == St.NUMMER and _s.is_empty(): netz.wunsch("storno")

# ================================================================ Je Bild
func _process(dt: float) -> void:
	_verbinde(); var f := _fuss(); var s := _sitz()
	if not _geh.is_empty(): _geht(dt)
	if f == null or s == null: wahl = {}; return
	if _halten and not Input.is_action_pressed("interagieren"): _halten = false
	if (_halten or _merk) and s.sitzt() and not s.beschaeftigt(): var w := _suche(); _merk = false; if w.get("art") == "biss": _beisse(int(w.nr))
	if not _s.is_empty() and _geh.is_empty() and mcd.saeulen_ui and mcd.saeulen_ui.offen() and (not f.aktiv or f.global_position.distance_to(_s.steh) > 1.6): mcd.saeulen_ui.schliesse("weg")
	for a: Dictionary in _alt_tab.duplicate():
		a.t -= dt; if a.t <= 0.0: _alt_tab.erase(a); if is_instance_valid(a.k): a.k.queue_free()
	for n: int in _seit: _seit[n][1] += dt
	_t -= dt; if _t > 0.0: return
	_t = .1; wahl = _suche() if _s.is_empty() and _wartet == "" and _geh.is_empty() else {}; if mcd.geladen(): _pruefe(s)
	_zustand(s)
func _pruefe(s: Node) -> void:
	var netz: Node = mcd.netz
	for b: Dictionary in netz.bestellungen():
		var n := int(b.n); var st := int(b.st); var seit: float = _seit[n][1] if _seit.has(n) else 0.0
		if n >= 200:          # Mitnehmen: die Tuete steht an der Theke
			if st == St.STEHT and float(b.rest) <= 0.0 or st >= St.DA: if not _tab.has(n): _tuete(n); if st == St.STEHT: netz.geliefert(n)
			continue
		if st == St.STEHT and seit > 2.5 and nummer_knoten(n) and not _haelt_wer(_num[n]) and _num[n].get_parent() == mcd: _nummer_hin(b, _num[n])
		if st >= St.DA and not _tab.has(n) and seit > 6.0:          # niemand hat es gebracht (gerade erst dazugekommen, Weg versperrt)
			if mcd.bedienung and st == St.DA and seit < 9.0: mcd.bedienung.sofort(n)
			if not _tab.has(n): var k := Tablett.baue(b.sachen); mcd.add_child(k); k.setze_stufen(b.stufen); var p: Dictionary = mcd.platz(int(b.platz)); if not p.is_empty(): k.global_transform = p.tablett; _tab[n] = k; _nummer_weg(n)
	_leere_haende(s, _fuss())
	if s.sitzt() and not s.beschaeftigt(): _vor_mir()
	if not s.an() and netz.mein_platz() > 0 and _wartet == "" and not s.beschaeftigt(): _haelt = not _haelt; if not _haelt: netz.wunsch("auf")          # sitzt nicht mehr, aber der Platz ist noch auf ihn geschrieben
## Laut Stand hat er die Nummer oder das Tablett in der Hand, die Figur aber nicht: Er war im Hauptmenue, und "Weiter" hat eine neue Figur hingestellt.
## Dann hat er es gleich wieder. Sitzt er schon, steht es vor ihm. Sitzt er auf dem Moped (online geht es immer dort weiter), wird abbestellt wie beim Aufsteigen
func _leere_haende(s: Node, f: Node3D) -> void:
	var b: Dictionary = mcd.netz.meine(); var st := int(b.get("st", 0)); var n := int(b.get("n", 0))
	if not st in [St.NUMMER, St.BEZAHLT, St.TRAEGT] or not _s.is_empty() or not _geh.is_empty() or _wartet != "" or not _rueck.is_empty() or s.traegt() or s.beschaeftigt() or mcd.netz.wartet("hin") or mcd.netz.wartet("storno") or mcd.netz.wartet("rueck"): _leer = 0.0; return
	_leer += .1; var k: Node3D = null; var frist := 0.0 if mcd.netz.fuehrt() else 4.0          # beim Mitspieler kommt der neue Stand spaeter als die Antwort, laengstens nach 3 s
	if st == St.BEZAHLT: k = _nummer_bauen(n)
	elif st == St.TRAEGT: k = _tab.get(n) if _tab.has(n) and is_instance_valid(_tab[n]) else _tablett_neu(b)
	if s.sitzt() and st != St.NUMMER:
		if _leer < 1.5 + frist: return
		if k: k.global_transform = s.p.nummer if st == St.BEZAHLT or n >= 200 else s.p.tablett
		_leer = 0.0; mcd.netz.wunsch("hin")
	elif f.aktiv and f.zustand == f.Z.LAUFEN and st != St.NUMMER:
		if _leer > .15 + frist and k: _leer = 0.0; s.haelt_schon(k, "beide" if st == St.TRAEGT and n < 200 else "r" if n >= 200 else "l")
	elif not s.an() and _leer > 1.0 + frist: _leer = 0.0; _weg()
func _tablett_neu(b: Dictionary) -> Node3D:
	var k := Tablett.tuete() if int(b.n) >= 200 else Tablett.baue(b.sachen); mcd.add_child(k); if int(b.n) < 200: k.setze_stufen(b.stufen)
	_tab[int(b.n)] = k; return k
func _tuete(n: int) -> void:
	var a: Array = mcd.orte.abholung.ablage; var k := Tablett.tuete(); mcd.add_child(k); k.global_transform = Transform3D(Basis(Vector3.UP, mcd.gier(270)), mcd.welt(mcd.v2(a), a[2])); _tab[n] = k; _klang("mcd_papier", k.global_position); _klang("mcd_piep", k.global_position, -8.0)
func _zustand(s: Node) -> void:
	var f := _fuss(); var st := int(mcd.netz.meine().get("st", 0)); var z := 0
	if not f.aktiv or not mcd.innen(f.global_position): z = mcd.B.DRAUSSEN
	elif not _s.is_empty(): z = mcd.B.SAEULE
	elif s.an(): z = mcd.B.ESSEN_DA if st == St.DA else mcd.B.WARTET if st == St.STEHT else mcd.B.SITZT
	elif st == St.TRAEGT: z = mcd.B.TRAEGT
	elif st in [St.NUMMER, St.BEZAHLT]: z = mcd.B.HAT_NUMMER
	else: z = mcd.B.DRIN
	if z != mcd.stand: mcd.stand = z; mcd.zustand.emit(z)
# ================================================================ Selbst essen
## Was als Naechstes dran ist: das Gewaehlte, sonst das, wovon er gerade gegessen hat, sonst das erste mit einem Rest. -1 = alles leer
func _dran(s: Node) -> int:
	for i: int in [_nimmt, s.biss_i]: if i >= 0 and s.mahl.stufe(i) > 0: return i
	for d: Dictionary in s.mahl.dinge(): if s.mahl.stufe(int(d.i)) > 0: return int(d.i)
	return -1
func _ding(t: Node3D, i: int) -> Dictionary:
	for d: Dictionary in t.dinge(): if int(d.i) == i: return d
	return {}
static func _getraenk(d: Dictionary) -> bool: return str(d.get("art", "")).begins_with("becher") or str(d.get("art", "")) in ["flasche", "tasse"]
func _wort(t: Node3D, i: int) -> String:
	var d := _ding(t, i); var tut := "Abbeißen" if d.get("griff") == "zwei" else "Trinken" if d.get("griff") == "eine" and _getraenk(d) else "Essen"; return "%s: %s" % [tut, d.get("name", "")]
func _beisse(i: int) -> void:
	var s := _sitz(); if s == null or s.mahl == null: return
	if s.beschaeftigt(): _merk = true; return
	_nimmt = i; if s.mahl.has_method("hebe"): s.mahl.hebe(-1)
	s.iss(s.mahl, i)
## Rechts und links waehlt das naechste Ding, es hebt sich kurz vom Tablett. Gegessen wird mit F
func _unhandled_input(e: InputEvent) -> void:
	var s := _sitz(); if s == null or not s.sitzt() or s.mahl == null or not is_instance_valid(s.mahl) or not e.is_pressed() or e.is_echo(): return
	var r := 1 if e.is_action_pressed("rechts") else -1 if e.is_action_pressed("links") else 0; if r == 0: return
	var da: Array[int] = []; var wo := {}; var cam := get_viewport().get_camera_3d(); for d: Dictionary in s.mahl.dinge(): if s.mahl.stufe(int(d.i)) > 0: da.append(int(d.i)); wo[int(d.i)] = (d.knoten as Node3D).global_position.dot(cam.global_basis.x) if cam and is_instance_valid(d.knoten) else float(d.i)
	da.sort_custom(func(a: int, b: int) -> bool: return wo[a] < wo[b])          # rechts heisst: was im Bild rechts daneben liegt, egal von welcher Seite man schaut
	if da.is_empty(): return
	get_viewport().set_input_as_handled(); _nimmt = da[posmod(da.find(_dran(s)) + r, da.size())]; _t = 0.0; if s.mahl.has_method("hebe"): s.mahl.hebe(_nimmt)
## Was man beim Bissen hoert, je nachdem, was es ist
func _mund(s: Node, i: int) -> void:
	var d := _ding(s.mahl, i); var f := _fuss(); if d.is_empty() or f == null: return
	var o: Vector3 = f.kopf() + Vector3(0, -.05, 0); var rest: int = s.mahl.stufe(i)
	if _getraenk(d): _klang("mund_leer" if rest <= 0 and str(d.art) != "tasse" else "mund_schluck", o, -4.0)
	else:
		_klang("mund_knusper" if d.griff == "happen" else "mund_biss", o, -5.0); await get_tree().create_timer(.75, false).timeout
		if is_inside_tree() and is_instance_valid(f): _klang("mund_kauen", f.kopf() + Vector3(0, -.05, 0), -3.0)
