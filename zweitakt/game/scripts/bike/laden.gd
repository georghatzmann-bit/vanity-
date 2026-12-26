extends Node
## STROM FUER DIE E RIDE. Ein Knoten (main.gd legt ihn an, Gruppe "laden"), prueft viermal je Sekunde und tut nichts, wenn niemand ein elektrisches Moped hat.
## Alles geht von selbst und kostet nichts: Was man gerade nicht faehrt, steht in der Garage und laedt. Das gefahrene Moped laedt, solange der Garagen-Schirm
## offen ist oder es an einem der ORTE steht (Werkstatt hinter dem McDonald's, Haendler, Tankstelle). Losfahren hoert einfach auf.
## LESEN  laedt(id)      SIGNAL  voll(id)
signal voll(id: String)
const ORTE := ["werkstatt", "spaet_tor", "haendler", "tankstelle"]
const JE_S := 0.04; const TAKT := 0.25                                   ## leer bis voll: 25 Sekunden, mit einem schnellen Ladegeraet (Teil, mods.lade_x) die Haelfte oder ein Viertel
var _zonen := {}; var _t := 0.0; var _an := false; var _voll := {}

func _init() -> void: name = "laden"; add_to_group("laden"); process_mode = Node.PROCESS_MODE_ALWAYS
func _ready() -> void:
	Events.zone_entered.connect(func(id: String, _d: Dictionary) -> void: if id in ORTE: _zonen[id] = true)
	Events.zone_left.connect(func(id: String) -> void: _zonen.erase(id))

func _mein() -> String: return str(Game.state.get("current", ""))
func _st() -> RefCounted: return Game.player.get("st") if is_instance_valid(Game.player) and Game.player.get("st") is RefCounted and str(Game.player.cfg.get("bike", "")) == _mein() and not (Game.player.cfg as Dictionary).get("leihe", false) else null
func _garage() -> bool: var ui := get_tree().get_first_node_in_group("ui"); return ui != null and ui.has_method("offen") and ui.offen("garage")
func _steckt(id: String) -> bool:
	if id != _mein() or _garage(): return true
	var st := _st(); return not _zonen.is_empty() and st != null and absf(float(st.speed)) < 0.5 and not st.crashed
func laedt(id: String) -> bool:
	var b: Variant = Game.state.get("bikes"); if not b is Dictionary or not b.get(id) is Dictionary or not Game.elektrisch(id): return false
	return float(b[id].get("akku", 1.0)) < 1.0 and _steckt(id)
func tempo(e: Dictionary) -> float:                      ## 1.0 = Seriengeraet
	var t: Variant = e.get("parts"); var m: Variant = Game.part(str(t.get("ladegeraet", ""))).get("mods") if t is Dictionary else null
	return clampf(float(m.get("lade_x", 1.0)), 1.0, 10.0) if m is Dictionary else 1.0

func _process(dt: float) -> void:
	_t += dt; if _t < TAKT: return
	var d := _t; _t = 0.0; if Game.in_menu or not Game.state.get("bikes") is Dictionary: _an = false; return
	for id: String in Game.state.bikes:
		if not Game.elektrisch(id): continue
		var e: Dictionary = Game.state.bikes[id]; var a := clampf(float(e.get("akku", 1.0)), 0.0, 1.0); var l := laedt(id)
		if l: e.akku = minf(1.0, a + JE_S * tempo(e) * d)
		if id != _mein(): continue
		var st := _st(); if st: st.laedt = l; if l and not Game.player.can_process(): st.akku = float(e.akku)
		if l and not _an and a < 0.95: Events.toast.emit("Akku lädt", "Geht von selbst. Fahr los, wann du willst.", "ok"); _voll[id] = false
		_an = l and (_an or a < 0.95)
		if l and float(e.akku) >= 1.0:
			_an = false; voll.emit(id); if not _voll.get(id, true): _voll[id] = true; Events.toast.emit("Akku voll", "100 %. Los geht's!", "ok")
