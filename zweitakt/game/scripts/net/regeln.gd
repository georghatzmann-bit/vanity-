extends RefCounted
## REGELN DER RUNDE: Der Gastgeber legt sie fest, fuer alle anderen sind sie zu. Hier stehen Vorlagen, Texte und die Pruefung. Es wirkt nur, was in Game.runden_regeln steht.
##   VORLAGEN · FELDER · vorlage_von(r) -> "normal" | "" · pruefe(d, alt) -> Regeln · runde_pruefe(d) -> {name, max, privat} · unterschied(alt, neu) -> [[Titel, Wert]] · liste(r) · kurz(r)
##   gemerkt() / merke(runde, regeln)   letzte eigene Runde, steht in Game.settings.runde
##   erlaubt(cfg, r) -> cfg             Moped, wie es in dieser Runde fahren darf (nur Serie, kein Nitro). Der Spielstand bleibt, wie er ist.
const Paket := preload("res://scripts/net/paket.gd")
const MAX := 8
const VORLAGEN := {
	entspannt = {name = "Entspannt", text = "Sonne, wenig Verkehr, nichts geht kaputt.", sym = "gesicht", regeln = {polizei = "locker", verschleiss = "aus", traffic = .35, wetter = "klar", tageszeit = "mittag", assist_max = 1.0, stoss = false, tuning = "alles", nitro = true, tanken = false}},
	normal = {name = "Normal", text = "So, wie das Spiel gedacht ist.", sym = "moped", regeln = {polizei = "normal", verschleiss = "normal", traffic = .7, wetter = "wechselt", tageszeit = "laeuft", assist_max = 1.0, stoss = true, tuning = "alles", nitro = true, tanken = true}},
	hart = {name = "Hart", text = "Harte Polizei, viel Verkehr, kaum Hilfe.", sym = "polizei", regeln = {polizei = "hart", verschleiss = "realistisch", traffic = 1.0, wetter = "wechselt", tageszeit = "laeuft", assist_max = .6, stoss = true, tuning = "alles", nitro = false, tanken = true}},
	stunts = {name = "Nur Stunts", text = "Leere Straßen, keine Polizei, nichts geht kaputt.", sym = "blitz", regeln = {polizei = "aus", verschleiss = "aus", traffic = 0.0, wetter = "klar", tageszeit = "mittag", assist_max = 1.0, stoss = false, tuning = "alles", nitro = true, tanken = false}},
}
## [Regel, Titel, [[Wert, Name, was das heisst], ...]]   Die ersten sechs sieht man immer, der Rest steht unter "Mehr"
const FELDER := [
	["polizei", "Polizei", [["aus", "Aus", "Es gibt keine Streife."], ["locker", "Locker", "Die Streife verliert euch schnell und gibt bald auf."], ["normal", "Normal", "Die Streife schaut genau hin, bleibt dran und holt Verstärkung."], ["hart", "Hart", "Die Streife lässt kaum locker. Es kommen immer mehr Autos."]]],
	["assist_max", "Hilfe beim Fahren", [[1.0, "Jeder, wie er will", "Leicht, Normal und Echt sind erlaubt."], [.6, "Höchstens Normal", "Leicht ist aus. Beim Wheelie kann jeder umkippen."], [.1, "Nur Echt", "Keiner bekommt Hilfe beim Balancieren."]]],
	["verschleiss", "Teile gehen kaputt", [["aus", "Aus", "Nichts geht kaputt und kein Motor wird zu heiß."], ["locker", "Locker", "Es geht nur sehr selten etwas kaputt."], ["normal", "Normal", "Geht nur kaputt, wenn man es übertreibt oder nie pflegt."], ["realistisch", "Wie in echt", "Motor, Kette und Reifen brauchen Gefühl und Pflege."]]],
	["traffic", "Verkehr", [[0.0, "Keiner", "Ihr habt die Straßen für euch."], [.35, "Wenig", "Ab und zu ein Auto."], [.7, "Normal", "So viel wie im Ort üblich."], [1.0, "Viel", "Es ist immer etwas los."]]],
	["wetter", "Wetter", [["wechselt", "Wechselt", "Mal Sonne, mal Regen, für alle gleich."], ["klar", "Immer Sonne", "Trockene Straße, die Reifen halten gut."], ["wolkig", "Immer Wolken", "Bedeckt, aber trocken."], ["regen", "Immer Regen", "Nasse Straße. Man rutscht leichter weg."], ["nebel", "Immer Nebel", "Ihr seht nicht weit."], ["gewitter", "Immer Gewitter", "Gewitter. Nass und dunkel."]]],
	["tageszeit", "Tageszeit", [["laeuft", "Läuft weiter", "Es wird Abend, Nacht und wieder Morgen. Ein Tag dauert 48 Minuten."], ["morgen", "Immer Morgen", "Die Sonne steht tief, der Ort wacht auf."], ["mittag", "Immer Mittag", "Hell, beste Sicht."], ["abend", "Immer Abend", "Goldenes Licht."], ["nacht", "Immer Nacht", "Dunkel. Macht euer Licht an."]]],
	["stoss", "Zusammenstöße", [[true, "An", "Fahrt ihr ineinander, kracht es."], [false, "Aus", "Ihr fahrt durcheinander durch."]]],
	["tuning", "Mopeds", [["alles", "Mit Tuning", "Jeder fährt, was er gebaut hat."], ["serie", "Nur Serie", "Alle fahren mit Serienteilen. Eure Umbauten kommen nach der Runde zurück."]]],
	["nitro", "Nitro", [[true, "Erlaubt", "Nitro darf zünden."], [false, "Verboten", "Nitro bleibt zu Hause."]]],
	["tanken", "Tanken", [[true, "An", "Der Tank wird leer. Getankt wird an der Esso."], [false, "Aus", "Der Tank ist immer voll."]]],
	["sprechen", "Sprechen", [[true, "An", "Wer nah genug ist, hört dich. Jeder schaltet sein Mikrofon selbst an."], [false, "Aus", "Keiner hört den anderen. Schreiben geht weiter."]]],
]
const IMMER := 6                             ## so viele Zeilen ohne "Mehr"

static func _game() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node("Game")
static func feld(k: String) -> Array:
	for f: Array in FELDER: if f[0] == k: return f
	return []
static func _gleich(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int): return absf(float(a) - float(b)) < .011
	return typeof(a) == typeof(b) and a == b
## Name des Werts, wie ihn der Spieler liest. Zwischenwerte (Verkehr 0,5) nehmen den naechsten Namen
static func wert_name(k: String, w: Variant) -> String:
	var f := feld(k); if f.is_empty(): return ""
	var n: String = f[2][0][1]; var d := 9.0
	for o: Array in f[2]:
		if _gleich(o[0], w): return o[1]
		if o[0] is float and (w is float or w is int) and absf(float(o[0]) - float(w)) < d: d = absf(float(o[0]) - float(w)); n = o[1]
	return n
static func vorlage_von(r: Dictionary) -> String:
	for v: String in VORLAGEN: if (VORLAGEN[v].regeln as Dictionary).keys().all(func(k: String) -> bool: return _gleich(VORLAGEN[v].regeln[k], r.get(k))): return v
	return ""
static func kurz(r: Dictionary) -> String: var v := vorlage_von(r); return str(VORLAGEN[v].name) if v != "" else "Eigene Regeln"
static func liste(r: Dictionary) -> Array: return FELDER.map(func(f: Array) -> Array: return [f[1], wert_name(f[0], r.get(f[0]))])
static func unterschied(alt: Dictionary, neu: Dictionary) -> Array:
	var l := []; for f: Array in FELDER: if not _gleich(alt.get(f[0]), neu.get(f[0])): l.append([f[1], wert_name(f[0], neu.get(f[0]))])
	return l
## Regeln aus dem Netz oder aus der Datei: nur bekannte Namen, richtiger Typ, erlaubter Wert. Kaputtes = alt, sonst die Vorgabe des Spiels
static func pruefe(d: Variant, alt := {}) -> Dictionary:
	var g := _game(); var o := {}; var q: Dictionary = d if d is Dictionary else {}
	for k: String in g.REGELN:
		var vor: Variant = alt.get(k, g.REGELN[k]); var v: Variant = q.get(k)
		if vor is String: o[k] = v if v is String and v in g.WERTE[k] else vor
		elif vor is bool: o[k] = v if v is bool else vor
		else: o[k] = snappedf(Paket.zahl(q, k, 0.0, 600.0 if k == "zeitraffer" else 1.0, float(vor)), .001)
	return o
static func runde_pruefe(d: Variant) -> Dictionary:
	var q: Dictionary = d if d is Dictionary else {}; return {name = Paket._rein(q.get("name"), 24) if q.get("name") is String else "", max = int(Paket.zahl(q, "max", 2, MAX, MAX)), privat = q.get("privat") is bool and q.privat}
## Letzte eigene Runde. Beim ersten Mal: Vorlage Normal
static func gemerkt() -> Dictionary:
	var s: Variant = _game().settings.get("runde"); var d: Dictionary = s if s is Dictionary else {}; var r := runde_pruefe(d); r.regeln = pruefe(d.get("regeln"), VORLAGEN.normal.regeln); return r
static func merke(runde: Dictionary, regeln: Dictionary) -> void:
	var g := _game(); var neu := {name = runde.name, max = runde.max, privat = runde.privat, regeln = pruefe(regeln)}; if g.settings.get("runde") == neu: return
	g.settings.runde = neu; g.save_settings()
static func erlaubt(c: Dictionary, r: Dictionary) -> Dictionary:
	var g := _game(); var serie := str(r.get("tuning", "alles")) == "serie"; var ohne := not bool(r.get("nitro", true)); if not serie and not ohne or not c.get("parts") is Dictionary: return c
	var o := c.duplicate(); o.parts = (c.parts as Dictionary).duplicate(); var st: Dictionary = g.stock_config(str(c.get("bike", "s51"))).parts
	if serie: for s: String in o.parts: if s not in ["design", "kennzeichen"] and st.has(s): o.parts[s] = st[s]
	if ohne and zuendet(g.part(str(o.parts.get("extra", "")))): o.parts.extra = st.get("extra", "ext_ohne")
	return o
static func zuendet(t: Dictionary) -> bool: var m: Dictionary = t.get("mods", {}); return m.has("nitro_x") or m.has("rakete_n") or m.has("duese_n")
