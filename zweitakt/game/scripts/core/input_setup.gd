extends RefCounted
## Legt alle Eingabe-Aktionen an (Tastatur + Gamepad mit analogen Achsen). Aufruf: preload("res://scripts/core/input_setup.gd").setup()
## Umbelegen: Game.settings.keys = {"gas": ["key:W", "key:Up", "axis:5+"], ...}; fehlende Aktionen behalten den Standard.
## Schreibweise: key:<Name wie OS.get_keycode_string, physische Lage auf US-Tastatur> · joy:<Knopf> · axis:<Achse><+|-> · mouse:<Knopf>
const DEFAULT := {
	gas = ["key:W", "key:Up", "axis:5+"], bremse = ["key:S", "key:Down", "axis:4+"],
	links = ["key:A", "key:Left", "axis:0-"], rechts = ["key:D", "key:Right", "axis:0+"],
	gewicht_hinten = ["key:Ctrl", "joy:0", "axis:1+"], gewicht_vorn = ["key:C", "axis:1-"],      ## nur Zugabe, zum Fahren braucht man das nicht
	springen = ["key:Space", "joy:1"], vorderbremse = [],          ## 0.2.2: Leertaste und B heissen Springen. "Nur Vorderbremse" hat ab Werk keine Taste, laesst sich aber belegen
	kupplung = ["key:Shift", "joy:9"], hoch = ["key:E", "joy:14"], runter = ["key:Q", "joy:13"],
	nitro = ["key:N", "joy:10"], hupe = ["key:H", "joy:7"], licht = ["key:L", "joy:15"], kamera = ["key:V", "joy:8"], reset = ["key:R", "joy:12"],
	interagieren = ["key:F", "joy:3"], absteigen = ["key:U"], trick1 = ["key:1"], trick2 = ["key:2"], trick3 = ["key:3"],
	karte = ["key:M", "joy:4"], pause = ["key:Escape", "joy:6"], foto = ["key:P"], handbremse = ["key:X", "joy:2"],
	schaltmodus = ["key:G"],                        ## am Pad: Gang hoch + runter zusammen (bike.gd _gangtaste)
	handy = ["key:T", "joy:11"],                    ## Steuerkreuz: hoch = Handy, links/rechts = schalten, runter = zuruecksetzen
	sprechen = ["key:Z"],                           ## deutsche Tastatur: Y, links unten neben X (V ist die Kamera). Am Pad ist ab Werk kein Knopf mehr frei
	boeller = ["key:J"],                            ## Boeller von Najib: druecken = anzuenden, halten = andere Sorte. Tut nichts, solange man keine hat (shop/boeller.gd)
	admin = ["key:F8"],                             ## Admin-Panel auf und zu. Tut nur etwas, wenn man Admin ist (net/admin.gd). F1 bis F7 gehoeren der Kamera
	radio = ["key:B"], musik = ["key:K"],         ## Sender wechseln, Musik stumm (scripts/audio/music.gd)
}
const NAMES := {
	gas = "Gas", bremse = "Bremse", links = "Links", rechts = "Rechts", gewicht_hinten = "Nach hinten lehnen", gewicht_vorn = "Nach vorn lehnen",
	springen = "Springen", vorderbremse = "Nur Vorderbremse", kupplung = "Kupplung (Wheelie, Stoppie)", hoch = "Gang hoch", runter = "Gang runter", nitro = "Nitro", hupe = "Hupe", licht = "Licht",
	kamera = "Kamera wechseln", reset = "Zurücksetzen", interagieren = "Benutzen, ab- und aufsteigen", absteigen = "Absteigen (geht überall)", trick1 = "Trick 1", trick2 = "Trick 2", trick3 = "Trick 3", karte = "Karte",
	pause = "Pause", foto = "Foto", handbremse = "Hinterrad blockieren (Drift)", handy = "Handy", radio = "Radio: nächster Sender", musik = "Musik aus / an", schaltmodus = "Automatik an/aus", sprechen = "Sprechen (online)", boeller = "Böller anzünden (halten: andere Sorte)", admin = "Admin-Panel",
}
const JOY := {0: "A", 1: "B", 2: "X", 3: "Y", 4: "Ansicht", 6: "Menü", 7: "L3", 8: "R3", 9: "LB", 10: "RB", 11: "Kreuz ↑", 12: "Kreuz ↓", 13: "Kreuz ←", 14: "Kreuz →", 15: "Teilen"}
const AXIS := {"0-": "Stick ←", "0+": "Stick →", "1-": "Stick ↑", "1+": "Stick ↓", "4+": "LT", "5+": "RT", "2-": "R-Stick ←", "2+": "R-Stick →", "3-": "R-Stick ↑", "3+": "R-Stick ↓"}

## Bei der E Ride heissen drei Tasten anders (sie hat keine Kupplung und keine Gaenge), beim Roller auch: er faehrt immer mit Automatik
const NAMES_E := {kupplung = "Wheelie-Modus, mit Bremse Stoppie", hoch = "Fahrstufe höher", runter = "Fahrstufe niedriger"}
const NAMES_R := {kupplung = "Wheelie-Modus, mit Bremse Stoppie", hoch = "Höher schalten (nicht beim Roller)", runter = "Runter schalten (nicht beim Roller)"}
## Im Auto (Opel Rocks)
const NAMES_A := {kupplung = "Handbremse", handbremse = "Handbremse", hoch = "Blinker rechts", runter = "Blinker links", springen = "Springen (nur Moped und zu Fuß)", gewicht_hinten = "Nach hinten lehnen (nur Moped)", gewicht_vorn = "Nach vorn lehnen (nur Moped)", interagieren = "Benutzen, aus- und einsteigen", absteigen = "Aussteigen (geht überall)", trick1 = "Trick 1 (nur Moped)", trick2 = "Trick 2 (nur Moped)", trick3 = "Trick 3 (nur Moped)", nitro = "Nitro (nur Moped)", schaltmodus = "Automatik an/aus (nur Moped)"}
static func name_fuer(a: String) -> String:
	var g := _game(); var da: String = str(g.state.get("current", "")) if g != null and g.state is Dictionary else ""
	if da != "" and int((g.catalog.bikes.get(da, {}).get("base", {}) as Dictionary).get("raeder", 2)) == 4 and NAMES_A.has(a): return NAMES_A[a]
	var n: Dictionary = {} if da == "" else (NAMES_E if g.elektrisch(da) else (NAMES_R if g.stufenlos(da) else {})); return str(n[a]) if n.has(a) else str(NAMES.get(a, a))
static func _game() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")

## Alte Spielstaende (vor 0.2.2): Leertaste und B lagen auf "Nur Vorderbremse" und gehoeren jetzt dem Springen, auch wenn dort sonst etwas geaendert war.
## Hat der Spieler die Leertaste oder B selbst auf etwas anderes gelegt, bleibt das so. Springen bekommt dann eine freie Taste. Laeuft genau einmal (settings.tasten_stand)
const STAND := 22
static func umzug(einst: Dictionary) -> void:
	if int(einst.get("tasten_stand", 0)) >= STAND: return
	einst.tasten_stand = STAND
	if not einst.get("keys") is Dictionary: einst.keys = {}
	var k: Dictionary = einst.keys; if k.has("springen"): return
	if k.has("vorderbremse"):
		var rest: Array = (k.vorderbremse as Array).filter(func(q: Variant) -> bool: return not str(q) in DEFAULT.springen)
		if rest.is_empty(): k.erase("vorderbremse")
		else: k.vorderbremse = rest
	var weg := {}
	for a: String in DEFAULT:
		if a != "springen": for q: Variant in k.get(a, DEFAULT[a]): weg[str(q)] = true
	var l: Array = (DEFAULT.springen as Array).filter(func(q: String) -> bool: return not weg.has(q))
	if not l.any(func(q: String) -> bool: return q.begins_with("key:")):
		for q: String in ["key:J", "key:U", "key:Z", "key:O"]:
			if not weg.has(q): l.push_front(q); break
	if l != DEFAULT.springen: k.springen = l

## 0.2.3: Die Tasten zum Absteigen und Sprechen sind neu. Hat jemand sie schon auf etwas anderes gelegt, behaelt er das, und die neue nimmt die naechste freie
static func umzug_absteigen(einst: Dictionary) -> void: _umzug_neu(einst, "absteigen", ["key:O", "key:Y", "key:I", "key:Comma"])
static func umzug_sprechen(einst: Dictionary) -> void: _umzug_neu(einst, "sprechen", ["key:U", "key:O", "key:Y", "key:I", "key:Comma"])
static func umzug_boeller(einst: Dictionary) -> void: _umzug_neu(einst, "boeller", ["key:O", "key:Y", "key:I", "key:Comma"])
static func umzug_admin(einst: Dictionary) -> void: _umzug_neu(einst, "admin", ["key:F9", "key:F10", "key:F12"])
static func _umzug_neu(einst: Dictionary, was: String, frei: Array) -> void:
	if not einst.get("keys") is Dictionary or einst.keys.is_empty() or einst.keys.has(was): return
	var weg := {}
	for a: String in DEFAULT:
		if a != was: for q: Variant in einst.keys.get(a, DEFAULT[a]): weg[str(q)] = true
	if not (DEFAULT[was] as Array).any(func(q: String) -> bool: return weg.has(q)): return
	for q: String in frei:
		if not weg.has(q): einst.keys[was] = [q]; return
	einst.keys[was] = []

static func setup() -> void:
	var g := _game(); if g: umzug(g.settings); umzug_absteigen(g.settings); umzug_sprechen(g.settings); umzug_boeller(g.settings); umzug_admin(g.settings)
	var own: Dictionary = g.settings.get("keys", {}) if g else {}
	for a in DEFAULT:
		var dz := 0.18 if a in ["links", "rechts"] else (0.45 if a in ["gewicht_hinten", "gewicht_vorn"] else 0.06)
		if InputMap.has_action(a): InputMap.action_erase_events(a)
		else: InputMap.add_action(a, dz)
		InputMap.action_set_deadzone(a, dz)
		var list: Array = own.get(a, DEFAULT[a])
		for s in list:
			var e := parse(str(s))
			if e: InputMap.action_add_event(a, e)

static func parse(s: String) -> InputEvent:
	var kv := s.split(":", true, 1)
	if kv.size() < 2: return null
	match kv[0]:
		"key":
			var e := InputEventKey.new(); e.physical_keycode = OS.find_keycode_from_string(kv[1])
			return e if e.physical_keycode != KEY_NONE else null
		"joy":
			var e := InputEventJoypadButton.new(); e.device = -1; e.button_index = int(kv[1]) as JoyButton; return e
		"axis":
			var e := InputEventJoypadMotion.new(); e.device = -1; e.axis = int(kv[1].left(-1)) as JoyAxis; e.axis_value = -1.0 if kv[1].ends_with("-") else 1.0; return e
		"mouse":
			var e := InputEventMouseButton.new(); e.device = -1; e.button_index = int(kv[1]) as MouseButton; return e
	return null

static func to_text(e: InputEvent) -> String:
	if e is InputEventKey: return "key:" + OS.get_keycode_string(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)
	if e is InputEventJoypadButton: return "joy:%d" % e.button_index
	if e is InputEventJoypadMotion: return "axis:%d%s" % [e.axis, "-" if e.axis_value < 0.0 else "+"]
	if e is InputEventMouseButton: return "mouse:%d" % e.button_index
	return ""

## Neue Taste fuer eine Aktion merken. slot 0 = Tastatur, 1 = zweite Taste, 2 = Gamepad ... (wird bei Bedarf angehaengt)
static func rebind(action: String, slot: int, e: InputEvent) -> void:
	var g := _game(); if g == null or not DEFAULT.has(action): return
	var list: Array = (g.settings.keys.get(action, DEFAULT[action]) as Array).duplicate()
	if slot < list.size(): list[slot] = to_text(e)
	else: list.append(to_text(e))
	g.settings.keys[action] = list; g.save_settings(); setup()

static func reset_keys() -> void:
	var g := _game(); if g: g.settings.keys = {}; g.save_settings(); setup()

## Lesbarer Name der Belegung, z. B. fuer Hinweise "[F]". joypad = true liefert den Gamepad-Knopf.
## Ist auf dem gewuenschten Geraet nichts belegt, kommt der Name vom anderen Geraet, damit nie "[–]" im Satz steht. Fuer eine Belegungsliste: belegt()
static func label(action: String, joypad := false) -> String:
	var t := belegt(action, joypad); return t if t != "–" else belegt(action, not joypad)
## Wie label(), aber nur dieses eine Geraet. "–" = nichts belegt
static func belegt(action: String, joypad := false) -> String:
	var g := _game(); var list: Array = (g.settings.keys if g else {}).get(action, DEFAULT.get(action, []))
	for s: String in list:
		var v := s.get_slice(":", 1)
		if joypad:
			if s.begins_with("joy:"): return JOY.get(int(v), "Knopf " + v)
			if s.begins_with("axis:"): return AXIS.get(v, "Achse " + v)
		elif s.begins_with("key:"):
			var k := OS.find_keycode_from_string(v); var d := k
			if DisplayServer.get_name() != "headless": d = DisplayServer.keyboard_get_keycode_from_physical(k)
			return {"Ctrl": "Strg", "Space": "Leertaste", "Escape": "Esc", "Up": "↑", "Down": "↓", "Left": "←", "Right": "→"}.get(v, OS.get_keycode_string(d if d != KEY_NONE else k))
		elif s.begins_with("mouse:"): return "Maus " + v
	return "–"
