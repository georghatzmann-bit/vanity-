extends Node
## Drei Tagesaufgaben plus Serie. Jeden Spieltag neu: eine zum Fahren, eine fuer Tricks, eine zum Arbeiten.
##   liste() -> [{id, text, stand, ziel, einheit, lohn, fertig}] · serie (Tage in Folge alle drei geschafft) · bonus() -> int (Geld, wenn alle drei fertig sind)
## Andere Module duerfen Fortschritt melden: melde("ort", 1), melde("verkauft", 1) ...
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
## art: sum = Summe, max = Bestwert, min.: Aufwand in Minuten (Lohn) · n: [klein, gross] waechst mit dem Ruf
const POOL := {
	km = {g = 0, text = "Fahr %s km durch Heimsheim", n = [5, 12], art = "sum", e = "km", m = 1.6}, sauber = {g = 0, text = "Fahr %s km ohne Sturz", n = [2, 5], art = "sum", e = "km", m = 1.8}, top = {g = 0, text = "Erreiche %s km/h", n = [0, 0], art = "max", e = "km/h", m = 1.6},
	ort_schloss = {g = 0, text = "Fahr am Schleglerschloss vorbei", n = [1, 1], art = "sum", e = "", m = 1.4, ort = Vector2(-85, 853)}, ort_mc = {g = 0, text = "Schau beim McDonald's vorbei", n = [1, 1], art = "sum", e = "", m = 2.6, ort = Vector2(480, -1200)}, ort_bank = {g = 0, text = "Fahr hoch zur Aussichtsbank über den Reben", n = [1, 1], art = "sum", e = "", m = 2.4, ort = Vector2(354, 1596)}, ort_wald = {g = 0, text = "Besuch den Wanderparkplatz Mittelberg", n = [1, 1], art = "sum", e = "", m = 2.6, ort = Vector2(-130, -720)},
	wh_max = {g = 1, text = "Mach einen Wheelie über %s m", n = [10, 45], art = "max", e = "m", m = 2.0}, wh_sum = {g = 1, text = "Fahr zusammen %s m auf dem Hinterrad", n = [50, 250], art = "sum", e = "m", m = 2.6}, stoppie = {g = 1, text = "Zeig %s Stoppies", n = [2, 5], art = "sum", e = "", m = 1.8},
	drift = {g = 1, text = "Drifte oder dreh Donuts, %s-mal", n = [2, 5], art = "sum", e = "", m = 2.0}, luft = {g = 1, text = "Spring %s-mal ab, ein kleiner Hüpfer reicht", n = [2, 4], art = "sum", e = "", m = 2.2}, knapp = {g = 1, text = "Fahr %s-mal knapp an Autos vorbei", n = [2, 5], art = "sum", e = "", m = 2.2}, flip = {g = 1, text = "Lande %s Flip", n = [1, 2], art = "sum", e = "", m = 3.0, ab = 4},
	auftrag = {g = 2, text = "Schaff %s Lieferaufträge", n = [2, 4], art = "sum", e = "", m = 1.6}, fuenf = {g = 2, text = "Hol %s-mal fünf Sterne", n = [1, 3], art = "sum", e = "", m = 1.6}, wurf = {g = 2, text = "Triff %s Fußmatten mit der Zeitung", n = [4, 9], art = "sum", e = "", m = 2.2}, foto = {g = 2, text = "Mach %s Fotos mit mindestens 4 Sternen", n = [2, 3], art = "sum", e = "", m = 1.8},
	schrott = {g = 2, text = "Finde %s Schrottteile", n = [2, 4], art = "sum", e = "", m = 2.0}, kunde = {g = 2, text = "Mach %s Kundenmopeds fertig", n = [1, 2], art = "sum", e = "", m = 1.8}, verkauft = {g = 2, text = "Verkauf %s Teil auf dem Markt", n = [1, 2], art = "sum", e = "", m = 1.2, ab = 2}, wette = {g = 2, text = "Gewinne %s Wette", n = [1, 2], art = "sum", e = "", m = 1.8}}
var j: Node
var serie: int:
	get: return int(fach().serie) if not Game.state.is_empty() else 0
var _wh := 0.0
var _luft := false
const SPRUNG_V := 5.0                    ## m/s: so schnell muss man beim Abheben mindestens sein
const LUFT := .22                          ## s in der Luft zaehlt als Sprung (ueber eine Kante oder Kuppe reicht, mit der Taste springen auch)

func fach() -> Dictionary: return j.fach("tages", {tag = 0, liste = [], serie = 0, bonus = false})
func _ready() -> void:
	Events.stunt.connect(_stunt); Events.crash.connect(func(_i: float, _p: Vector3): _null("sauber")); Events.wheelie_live.connect(_wheelie)
	j.finished.connect(_fertig)
func neu_laden() -> void: _neu()
func neuer_tag(_a: float) -> void: _neu()

func _neu() -> void:
	var f := fach(); if int(f.tag) == j.tag: return
	if int(f.tag) > 0 and not f.bonus: f.serie = 0                      # gestern nicht alles geschafft
	f.tag = j.tag; f.bonus = false; f.liste = []; var r := RandomNumberGenerator.new(); r.seed = hash("tages%d" % j.tag)
	for g in 3:
		var k := POOL.keys().filter(func(q: String): return POOL[q].g == g and int(POOL[q].get("ab", 1)) <= j.level and (not q.begins_with("wh") or Dyno.wh_kraft(Game.config()) >= Dyno.HAELT))      # Wheelie-Meter nur, wenn das Moped oben bleiben kann
		var id: String = k[r.randi() % k.size()]; var p: Dictionary = POOL[id]
		var n := roundf(lerpf(p.n[0], p.n[1], clampf((j.level - 1) / 4.0 + r.randf_range(-.1, .15), 0, 1)))
		if id == "top": var v := Dyno.vmax(Dyno.Motor.params(Game.config())) * 3.6; n = maxf(35.0, floorf(v * .93 / 5.0) * 5.0)
		if id.begins_with("wh"): n = roundf(n / 5.0) * 5.0
		f.liste.append({id = id, ziel = n, stand = 0.0, lohn = W.rund(W.rate(j.level) * float(p.m)), fertig = false})
	j.melden()

func _text(id: String, n: float) -> String:
	var t: String = POOL[id].text; if not "%s" in t: return t
	t = t % W.komma(n, 0); if n > 1.0: t = t.replace(" Flip", " Flips").replace(" Teil auf", " Teile auf").replace(" Wette", " Wetten")
	elif id == "kunde": t = "Mach ein Kundenmoped fertig"
	elif id == "fuenf": t = "Hol dir fünf Sterne bei einem Auftrag"
	return t
func liste() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if Game.state.is_empty(): return o
	for q: Dictionary in fach().liste: if POOL.has(q.id): o.append({id = q.id, text = _text(q.id, float(q.ziel)), stand = minf(float(q.stand), float(q.ziel)), ziel = float(q.ziel), einheit = POOL[q.id].e, lohn = int(q.lohn), fertig = bool(q.fertig)})
	return o
func bonus() -> int: return W.rund(W.rate(j.level) * 2.4 * (1.0 + .1 * mini(5, serie)))

func melde(k: String, x := 1.0) -> void:
	if Game.state.is_empty() or j == null: return
	if k == "wurf": x = 1.0 if x > .7 else 0.0
	if k == "foto": x = 1.0 if x >= 4 else 0.0
	if x == 0.0: return
	for q: Dictionary in fach().liste:
		if q.id != k or q.fertig or not POOL.has(k): continue
		q.stand = maxf(float(q.stand), x) if POOL[k].art == "max" else float(q.stand) + x
		if float(q.stand) >= float(q.ziel) - .0001: _geschafft(q)
func _null(k: String) -> void: if not Game.state.is_empty() and j: for q: Dictionary in fach().liste: if q.id == k and not q.fertig: q.stand = 0.0

func _geschafft(q: Dictionary) -> void:
	q.fertig = true; j.konto.buche(int(q.lohn), "Tagesaufgabe: " + _text(q.id, float(q.ziel)), "tages"); Events.toast.emit("Tagesaufgabe geschafft", "%s: +%s" % [_text(q.id, float(q.ziel)), W.geld(int(q.lohn))], "money"); j.gib_ruf(4)
	var f := fach()
	if not f.bonus and (f.liste as Array).all(func(x: Dictionary): return x.fertig):
		f.bonus = true; f.serie = int(f.serie) + 1; var b := bonus(); j.konto.buche(b, "Alle drei Tagesaufgaben (Serie %d)" % int(f.serie), "tages"); j.gib_ruf(8); Events.toast.emit("Alle drei geschafft", "Tag %d in Folge: +%s" % [int(f.serie), W.geld(b)], "epic")
	j.melden()

func _fertig(id: String, _lohn: int, s: int) -> void:
	if id.begins_with("K"): melde("kunde"); return
	if id.begins_with("G"): melde("verkauft"); return
	melde("auftrag"); if s >= 5: melde("fuenf")
func _stunt(k: String, _p: int, _t: String) -> void:
	match k:
		"stoppie": melde("stoppie")
		"drift": melde("drift")
		"nearmiss": melde("knapp")
		"backflip", "frontflip": melde("flip")
func _wheelie(m: float, _s: float, _a: float) -> void:
	if m <= 0.0 and _wh > 3.0: melde("wh_max", _wh); melde("wh_sum", _wh)
	_wh = m
func takt(dt: float, p: Node3D) -> void:
	var v := absf(p.st.speed)
	if p.st.crashed: _luft = false; return
	var km := v * dt * .001; if km > 0.0 and v < 80.0: melde("km", km); melde("sauber", km)
	if p.st.contact_r: melde("top", v * 3.6)
	# Ein Sprung zaehlt beim Landen und nur aus der Fahrt heraus. Hinstellen oder Aufheben nach einem Sturz ist keiner
	if float(p.st.air_time) > LUFT: _luft = _luft or v > SPRUNG_V
	elif _luft and float(p.st.air_time) <= 0.0:
		_luft = false
		if v > SPRUNG_V * .6: melde("luft")
	for q: Dictionary in fach().liste: if not q.fertig and POOL.has(q.id) and POOL[q.id].has("ort") and j.ort2(p).distance_to(POOL[q.id].ort) < 28.0: melde(q.id)
