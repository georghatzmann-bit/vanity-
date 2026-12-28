extends Node
## STROM FUER DIE E RIDE. Ein Knoten (main.gd legt ihn an, Gruppe "laden"), prueft viermal je Sekunde und tut nichts, wenn niemand ein elektrisches Moped hat.
## Alles geht von selbst und kostet nichts: Was man gerade nicht faehrt, steht in der Garage und laedt. Das gefahrene Moped laedt, solange der Garagen-Schirm
## offen ist oder es an einem der ORTE steht (Werkstatt hinter dem McDonald's, Haendler, Tankstelle). Losfahren hoert einfach auf.
## Opel Rocks: daheim an der Steckdose (Garagentor) langsam, an den echten Ladesaeulen (world/ladesaeule.gd, Kartendaten) schneller, beide Male mit Kabel. Die Saeule kostet KWH je kWh, daheim nichts.
## LESEN  laedt(id) · quelle() "" | "garage" | "daheim" | "saeule" | "steckdose"      SIGNAL  voll(id)
signal voll(id: String)
const ORTE := ["werkstatt", "spaet_tor", "haendler", "tankstelle"]
const JE_S := 0.04; const TAKT := 0.25                                   ## leer bis voll: 25 Sekunden, mit einem schnellen Ladegeraet (Teil, mods.lade_x) die Haelfte oder ein Viertel
const Saeule := preload("res://scripts/world/ladesaeule.gd"); const Zuhause := preload("res://scripts/shop/zuhause.gd")
const DAHEIM := 0.011; const AN_SAEULE := 0.022; const KWH := 0.49      ## Rocks: leer bis voll 90 Sekunden an der Steckdose, 45 an der Saeule (in echt 4 Stunden, das Ladegeraet im Auto bestimmt das Tempo). Preis wie an echten Saeulen
var _saeulen: Node3D; var _bei := -1; var _offen := 0.0
var _zonen := {}; var _t := 0.0; var _an := false; var _voll := {}

func _init() -> void: name = "laden"; add_to_group("laden"); process_mode = Node.PROCESS_MODE_ALWAYS
func _ready() -> void:
	Events.zone_entered.connect(func(id: String, _d: Dictionary) -> void: if id in ORTE or id == Zuhause.ZONE: _zonen[id] = true)
	Events.zone_left.connect(func(id: String) -> void: _zonen.erase(id))

func _mein() -> String: return str(Game.state.get("current", ""))
func _st() -> RefCounted: return Game.player.get("st") if is_instance_valid(Game.player) and Game.player.get("st") is RefCounted and str(Game.player.cfg.get("bike", "")) == _mein() and not (Game.player.cfg as Dictionary).get("leihe", false) else null
func _garage() -> bool: var ui := get_tree().get_first_node_in_group("ui"); return ui != null and ui.has_method("offen") and ui.offen("garage")
func _steckt(id: String) -> bool:
	if id != _mein() or _garage(): return true
	var st := _st(); return (quelle() != "" if _auto(id) else _zonen.keys().any(func(z: String) -> bool: return z in ORTE) or _saeule() >= 0) and st != null and absf(float(st.speed)) < 0.5 and not st.crashed
func laedt(id: String) -> bool:
	var b: Variant = Game.state.get("bikes"); if not b is Dictionary or not b.get(id) is Dictionary or not Game.elektrisch(id): return false
	return float(b[id].get("akku", 1.0)) < 1.0 and _steckt(id)
func _auto(id: String) -> bool: return int((Game.catalog.bikes.get(id, {}).get("base", {}) as Dictionary).get("raeder", 2)) == 4
func _saeule() -> int: return int(Saeule.naechste(Game.player.global_position)[0]) if is_instance_valid(Game.player) and float(Saeule.naechste(Game.player.global_position)[1]) < Saeule.R else -1
func quelle() -> String:
	if _garage(): return "garage"
	if _st() == null: return ""
	if _saeule() >= 0: return "saeule"
	if _zonen.has(Zuhause.ZONE): return "daheim"
	return "steckdose" if _zonen.has("werkstatt") or _zonen.has("spaet_tor") or _zonen.has("haendler") else ""
## Kabel ziehen oder einpacken, die Saeule abrechnen
func _kabel(l: bool) -> void:
	if _saeulen == null: return
	var q := quelle(); var m: Variant = Game.player.visual.marker("laden") if l and _auto(_mein()) and q in ["saeule", "daheim"] and is_instance_valid(Game.player) and Game.player.get("visual") != null and Game.player.visual.has_method("marker") else null
	if not m is Node3D: _saeulen.kabel_weg(); return
	var nach: Vector3 = (m as Node3D).global_position; _bei = _saeule() if q == "saeule" else -1
	if _bei >= 0: _saeulen.kabel(_saeulen.dose(_bei), nach, _bei)
	else:
		var h := Zuhause.haus(); var t := Vector2(h[Zuhause.TX], h[Zuhause.TZ]) if h.size() > Zuhause.TW else Vector2.INF; if t == Vector2.INF: return
		_saeulen.kabel(Vector3(t.x, Geo.height(t.x, t.y) + .03, t.y), nach)          # unter dem Garagentor durch
func _zahlen(id: String, anteil: float) -> void:
	if quelle() != "saeule": return
	var st := _st(); if st == null: return
	_offen += anteil * float(Game.player.p.get("akku_wh", 5500.0)) * .001 * KWH
	if _offen >= 1.0: var g := int(_offen); _offen -= g; Game.add_money(-mini(g, int(Game.state.money)))
func tempo(e: Dictionary) -> float:                      ## 1.0 = Seriengeraet
	var t: Variant = e.get("parts"); var m: Variant = Game.part(str(t.get("ladegeraet", ""))).get("mods") if t is Dictionary else null
	return clampf(float(m.get("lade_x", 1.0)), 1.0, 10.0) if m is Dictionary else 1.0

func _process(dt: float) -> void:
	_t += dt; if _t < TAKT: return
	var d := _t; _t = 0.0; if _saeulen == null and is_instance_valid(Game.world) and Game.world.is_inside_tree() and Geo.map.has("pts"): _saeulen = Saeule.new(); Game.world.add_child(_saeulen)
	if Game.in_menu or not Game.state.get("bikes") is Dictionary: _an = false; return
	for id: String in Game.state.bikes:
		if not Game.elektrisch(id): continue
		var e: Dictionary = Game.state.bikes[id]; var a := clampf(float(e.get("akku", 1.0)), 0.0, 1.0); var l := laedt(id)
		if l:
			var je := JE_S if not _auto(id) or id != _mein() else AN_SAEULE if quelle() == "saeule" else DAHEIM
			e.akku = minf(1.0, a + je * tempo(e) * d); if id == _mein() and _auto(id): _zahlen(id, float(e.akku) - a)
		if id != _mein(): continue
		_kabel(l)
		var st := _st(); if st: st.laedt = l; if l and not Game.player.can_process(): st.akku = float(e.akku)
		if l and not _an and a < 0.95: Events.toast.emit("Akku lädt", {saeule = "An der Säule geht es schneller. Eine kWh kostet 49 Cent.", daheim = "An der Steckdose dauert es etwas. An einer Ladesäule geht es schneller."}.get(quelle() if _auto(id) else "", "Geht von selbst. Fahr los, wann du willst."), "ok"); _voll[id] = false
		_an = l and (_an or a < 0.95)
		if l and float(e.akku) >= 1.0:
			_an = false; voll.emit(id); if not _voll.get(id, true): _voll[id] = true; Events.toast.emit("Akku voll", "100 %. Los geht's!", "ok")
