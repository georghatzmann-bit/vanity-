extends RefCounted
## BENZIN: Tank, Verbrauch, Reserve, leer. bike.gd legt fuer jeden Verbrenner eins an und ruft je Physik-Takt takt(). Die E Ride hat keins (strom.gd).
## Tankgroessen und Preise: data/sprit.json. Gespeichert: bikes.<id>.tank 0..1 und .reserve. Fehlt das Feld (alter Spielstand, neues Moped), ist der Tank voll.
##   LESEN  stand(id) 0..1 · liter(id) voller Tank · preis(id) Euro je Liter · voll_preis(id) · minuten(b) so lange reicht es noch · aus() Regel der Runde
##   TUN    fuellen(b, anteil) dazu, nie ueber voll
## VERBRAUCH wie in echt nach Drehzahl und Gas, aber gestreckt: ein voller Tank haelt gemischt gefahren MISCH Sekunden, gemuetlich eine Stunde, mit Dauervollgas eine halbe. Mehr Leistung als Serie trinkt mehr.
## RESERVE (15 %): Simson und Beta stottern kurz, dann greift der Fahrer an den Benzinhahn (rider.gd hahn()). Jetforce und Ninja: nur die Lampe. LEER: stottert, geht aus, rollt aus. Dann schieben oder Kanister (tanken.gd).
## Leihmopeds (Probefahrt, Auftraege) und die Regel "Tanken aus": voll, kein Verbrauch.
const DATEI := "res://data/sprit.json"
const MISCH := 2700.0                       ## s, voller Tank bei gemischter Fahrt (45 min)
const RESERVE := 0.15
const F_SOCKEL := 0.56                       ## fluss() = 1 ist gemischte Fahrt. Echte Form nach Drehzahl und Gas auf einem Sockel: ohne ihn hielte ein Tank gemuetlich 100 Minuten und bei Vollgas 35 (gemessen), verlangt sind 60 und 30
const F_DREH := 0.24
const F_GAS := 0.64
const F_GAS_HOCH := 1.5                      ## halbes Gas trinkt viel weniger als die Haelfte. Nachgestellt am 27.12.: mit Ampeln, Anfahren, 50 und Landstrasse hielt ein Tank nur 38 statt 45 Minuten
const F_STAND := 0.40                        ## Leerlauf im Stehen, gegen den Sockel
const MEHR := 0.35                           ## getunt: (PS / PS Serie) hoch das ...
const MEHR_MAX := 1.40
static var _d := {}; static var _ps := {}
var id := ""; var inhalt := 1.0; var reserve := false; var leer := false; var eigen := false; var mehr := 1.0; var _lauf := 1.0          ## _lauf: Abgleich je Moped (sprit.json "lauf"), Riemen und 125er drehen anders
var _ein := {}; var stottert := 0.0                          ## s, so lange fehlt noch Benzin (Reserve: bis der Hahn umgelegt ist)
var _greift := 0.0; var _merk := 0.0; var _alt := -1.0; var _geht_aus := 0.0; var _spuckt := false; var _warn := false; var _neu := true; var _offen: Array = []          ## Meldung, die wartet, bis der Schaden ausgeredet hat

static func daten() -> Dictionary:
	if _d.is_empty(): _d = JSON.parse_string(FileAccess.get_file_as_string(DATEI))
	return _d
static func _m(i: String) -> Dictionary: return daten().mopeds.get(i, {})
static func hat(i: String) -> bool: return daten().mopeds.has(i)
static func liter(i: String) -> float: return float(_m(i).get("liter", 7.0))
static func sorte(i: String) -> String: return str(_m(i).get("sorte", "e5"))
static func sorte_name(i: String) -> String: return str(daten().namen.get(sorte(i), "Super E5"))
static func preis(i: String) -> float: return float(daten().preise[sorte(i)])
static func voll_preis(i: String) -> float: return liter(i) * preis(i)
static func _spiel() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
static func eintrag(i: String) -> Dictionary:
	var g := _spiel(); if g == null: return {}
	var b: Variant = g.state.get("bikes", {}); var e: Variant = b.get(i, {}) if b is Dictionary else {}; return e if e is Dictionary else {}
static func stand(i: String) -> float:
	if not hat(i): return -1.0
	var g := _spiel(); var p: Variant = g.get("player") if g else null
	if is_instance_valid(p) and p.get("tank") is RefCounted and p.tank.eigen and p.tank.id == i: return p.tank.inhalt
	return clampf(float(eintrag(i).get("tank", 1.0)), 0.0, 1.0)
## Online kann der Gastgeber das Tanken abschalten. Allein gilt es immer
static func aus() -> bool: var g := _spiel(); return g != null and g.regel("tanken") == false

func setup(b: Node) -> void:
	var neu := str(b.cfg.get("bike", "s51")); if eigen and neu == id and is_same(_ein, eintrag(id)): _schreib()          # sonst schriebe ein neues Spiel den alten Tank fort
	id = neu; eigen = not bool(b.cfg.get("leihe", false)) and not b.remote and not eintrag(id).is_empty()
	_ein = eintrag(id); var e := _ein if eigen else {}; inhalt = clampf(float(e.get("tank", 1.0)), 0.0, 1.0); reserve = bool(e.get("reserve", false)) and inhalt <= RESERVE
	leer = inhalt <= 0.0; stottert = 0.0; _greift = 0.0; _geht_aus = 0.0; _alt = inhalt; _warn = reserve; _neu = true; _lauf = float(_m(id).get("lauf", 1.0))
	mehr = clampf(pow(maxf(float(b.motor.ps_peak), 0.1) / _serie(id), MEHR), 1.0, MEHR_MAX); _zeigen(b)
static func _serie(i: String) -> float:
	if not _ps.has(i):
		var g := _spiel(); var M: GDScript = load("res://scripts/bike/engine.gd"); var p: Dictionary = M.params(g.stock_config(i)); var m: RefCounted = (load("res://scripts/bike/vario.gd") if p.antrieb == "vario" else M).new(); m.setup(g.stock_config(i), p); _ps[i] = maxf(float(m.ps_peak), 0.5)
	return _ps[i]

func _zeigen(b: Node) -> void: b.st.tank = inhalt; b.st.reserve = reserve
func _schreib() -> void: var e := eintrag(id); if eigen and not e.is_empty(): e.tank = snappedf(inhalt, 0.00001); e.reserve = reserve; _alt = float(e.tank)

## Verbrauch gegen die gemischte Fahrt: 1 = genau die
static func fluss(gas: float, dreh: float) -> float:
	var g := clampf(gas, 0.0, 1.0); return F_SOCKEL * (F_STAND if g < 0.03 and dreh < 0.32 else 1.0) + clampf(dreh, 0.0, 1.1) * (F_DREH + F_GAS * pow(g, F_GAS_HOCH))
## Fahrzeit bis leer bei gemischter Fahrt
func minuten() -> float: return inhalt * MISCH / 60.0 / mehr
static func minuten_von(i: String) -> float: var s := stand(i); return 999.0 if s < 0.0 or aus() else s * MISCH / 60.0

## Vor einem Auftrag: reicht der Tank? "" = ja. sek = Dauer, wenn bekannt, sonst aus den Kilometern. Dazu ein Rest, damit man danach noch zur Esso kommt
static func warnung(sek: float, km := 0.0) -> String:
	var g := _spiel(); var i := str(g.state.get("current", "")) if g else ""; if aus() or not hat(i): return ""
	var p: Variant = g.get("player"); if is_instance_valid(p) and p.get("cfg") is Dictionary and p.cfg.get("leihe", false): return ""
	var m: float = p.tank.minuten() if is_instance_valid(p) and p.get("tank") is RefCounted and p.tank.eigen else minuten_von(i); var b := maxf(sek, km * 100.0) / 60.0
	return "" if m > b * 0.75 + 2.5 else "Der Tank reicht nur noch rund %d Minuten. Fahr vorher zur Esso." % maxi(1, roundi(m)) if m > 0.05 else "Dein Tank ist leer. Tanke zuerst."

func takt(b: Node, dt: float) -> void:
	var m: RefCounted = b.motor
	if not eigen or aus():
		if leer or stottert > 0.0: _wieder(b)
		if not eigen: inhalt = 1.0
		reserve = reserve and inhalt <= RESERVE; _zeigen(b); return
	if _neu: _neu = false; leer = inhalt <= 0.0
	if b.st.engine_on and not m.aus and b.input_enabled or not b.drive.is_empty() and b.st.engine_on: inhalt = maxf(inhalt - _lauf * fluss(m.throttle, m.rpm() / maxf(float(b.p.n_max), 1.0)) * mehr * dt / MISCH, 0.0)
	if inhalt <= 0.0 and not leer: _versiegt(b, dt)
	elif inhalt <= RESERVE and not reserve and (stottert > 0.0 or not is_instance_valid(b.verschleiss) or not b.verschleiss.redet()): _auf_reserve(b, dt)
	if leer: m.tot = true; b._liegt = true
	elif _spuckt: m.aussetzer = maxf(m.aussetzer, 0.72 if _geht_aus > 0.0 else 0.58)
	if not _offen.is_empty() and not (is_instance_valid(b.verschleiss) and b.verschleiss.has_method("redet") and b.verschleiss.redet()): var o := _offen; _offen = []; b._emit("toast", o[0]); _melde(o[1])
	_zeigen(b); _merk += dt
	if _merk > 1.0:
		_merk = 0.0; var e := eintrag(id); if e.is_empty(): return
		if e.has("tank") and absf(float(e.tank) - _alt) > 0.0005: inhalt = clampf(float(e.tank), 0.0, 1.0); reserve = reserve and inhalt <= RESERVE; if leer and inhalt > 0.0: _wieder(b)      # Spielstand von aussen geaendert
		_schreib()

## Reserve: der Motor hustet, bis der Hahn umgelegt ist. Nie mitten im Kunststueck, in der Luft oder im Sturz
func _auf_reserve(b: Node, dt: float) -> void:
	if not _m(id).has("hahn"): reserve = true; _sag_reserve(b); return
	if stottert <= 0.0:
		if b.st.wheelie or b.st.stoppie or b.st.airborne or b.st.crashed or not b.st.engine_on or absf(b.st.lean) > 0.35: return
		stottert = 1.75; _greift = 0.55; _spuckt = true; return
	stottert -= dt; if b.st.crashed: stottert = 0.0
	if _greift > 0.0:
		_greift -= dt; if _greift <= 0.0: var h: Array = _m(id).hahn; if is_instance_valid(b.rider) and b.rider.has_method("hahn"): b.rider.hahn(Vector3(h[0], h[1], h[2]))
	if stottert <= 0.0: reserve = true; stottert = 0.0; _ruhig(b); _sag_reserve(b)
func _versiegt(b: Node, dt: float) -> void:
	if _geht_aus <= 0.0: _geht_aus = 2.4; _spuckt = true; reserve = true
	_geht_aus -= dt
	if _geht_aus > 0.0 and b.st.engine_on and not b.st.crashed: return
	_geht_aus = 0.0; leer = true; _ruhig(b); _schreib()
	if b.crash.mine(b): _offen = [["Tank leer", "[%s] halten: Moped schieben. Oder am Handy einen Kanister bringen lassen." % b._taste("gas"), "bad"], "leer"]
func _ruhig(b: Node) -> void: _spuckt = false; b.motor.aussetzer = float(b._fak.get("aussetzer", 0.0)); if b.motor.aussetzer <= 0.0: b.motor.fehlt = false
func _sag_reserve(b: Node) -> void:
	_schreib(); if _warn or not b.crash.mine(b): return
	_warn = true; _offen = [["Reserve", "Reicht noch rund %d Minuten. Die Esso ist auf der Karte markiert." % maxi(1, roundi(minuten())), "warn"], "reserve"]
func _melde(was: String) -> void: var t := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("tanken"); if t: t.meldung(was)

## Wieder Benzin da: ankicken muss er selbst (bike.gd _anlassen)
func _wieder(b: Node) -> void:
	var war := leer; leer = false; stottert = 0.0; _geht_aus = 0.0; _ruhig(b)
	if war: b.motor.tot = false; b._liegt = false; if not b._fak.is_empty(): b.faktoren(b._fak)
	if war and not b.motor.tot: b.motor.aus = true; b._still_t = 0.01
func fuellen(b: Node, anteil: float) -> void:
	inhalt = clampf(inhalt + anteil, 0.0, 1.0); if inhalt > RESERVE: reserve = false; _warn = false
	if leer and inhalt > 0.0: _wieder(b)
	_zeigen(b); _schreib()
