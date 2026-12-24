extends RefCounted
## ALLE Geld-Stellschrauben an einer Stelle. Wer die Wirtschaft aendern will, dreht nur hier.
##
## Grundidee: Jede Verdienstart rechnet ihren Lohn aus "Minuten Aufwand x RATE[Ruf-Stufe]". Dadurch bleibt alles im selben Rahmen,
## egal wie weit eine Fahrt ist. Kontrolle: godot --headless --path . --script res://dev/test_jobs.gd -- --only=wirtschaft
const STUFEN := [
	{name = "Neuling", ruf = 0}, {name = "Im Viertel bekannt", ruf = 90}, {name = "Stadtgespräch", ruf = 420},
	{name = "Heimsheims Beste", ruf = 1300}, {name = "Legende", ruf = 3400}]
const RATE := [34.0, 42.0, 52.0, 64.0, 78.0]          ## Euro je Minute Aufwand, je Ruf-Stufe
const MENSCH := 1.12                                    ## echte Fahrer brauchen laenger als die Streckenschaetzung
const ANFAHRT := 38.0                                   ## Sekunden bis zum ersten Halt, im Schnitt
const HALT := 6.0                                       ## Sekunden je Stopp (anhalten, einladen, losfahren)
const SERIE_PLUS := 0.04                                ## je guter Fahrt in Folge, hoechstens 5
const TRINK := [0.0, 0.0, 0.0, 0.04, 0.10, 0.20]        ## Trinkgeld-Anteil nach Sternen 0..5

const TEIL_WERT := 0.40                                 ## eigenes Teil verkaufen: Anteil vom Neupreis bei 100 % Zustand
const TEIL_KAUF := [0.36, 0.42]                         ## gebraucht kaufen: Sockel + Zustand x ...
const LAUNE := [0.90, 1.16]                             ## Tagesschwankung der Preise
const HANDELN := 0.18                                   ## mehr Rabatt gibt es nie
const MOPED_WERT := 0.62                                ## ganzes Moped verkaufen: Anteil vom Neupreis
const S51_NEU := 1500.0                                 ## das Startmoped kostet 0, hat aber einen Wert
const AUFARBEITEN := 0.30                               ## Kosten je 100 % Zustand, Anteil vom Neupreis
## Neuteil-Ersatz (Serie) je Bereich, fuer Reparaturen und Wracks
const ERSATZ := {
	zylinder = 85, kolben = 32, kurbelwelle = 95, vergaser = 48, luftfilter = 14, auspuff = 62, kruemmer = 24, zuendung = 52, kupplung = 34, getriebe = 120, ritzel = 12, kette = 18,
	reifen = 56, felgen = 98, gabel = 88, daempfer = 54, bremsen = 26, lenker = 28, sitzbank = 66, scheinwerfer = 38, spiegel = 16, kotfluegel = 58, kennzeichen = 9, ruecklicht = 22, blinker = 26,
	gepaeck = 32, griffe = 9, fussrasten = 18, tacho = 44, kopf = 36, gehaeuse = 110, kerze = 6, primaer = 42, membran = 22, hupe = 14}

static func rate(stufe: int) -> float: return RATE[clampi(stufe, 1, RATE.size()) - 1]
static func rund(x: float, s := 5) -> int: return maxi(s, roundi(x / s) * s)
static func stufe_von(ruf: float) -> int:
	var s := 1
	for i in STUFEN.size(): if ruf >= float(STUFEN[i].ruf): s = i + 1
	return s

static func game() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node("Game")
static var _idx := {}
static var _idx_n := 0
static func teil(id: String) -> Dictionary:
	var l: Array = game().catalog.get("parts", [])
	if _idx.is_empty() or _idx_n != l.size():
		_idx.clear(); _idx_n = l.size()
		for p: Dictionary in l: _idx[str(p.id)] = p
	return _idx.get(id, {})
static func teile() -> Array: return game().catalog.get("parts", [])
static func passt(p: Dictionary, bike: String) -> bool: return bike in (p.get("fits", [bike]) as Array)
static func teil_neu(id: String) -> float: return float(teil(id).get("price", 0))
static func ersatz(slot: String) -> int: return int(ERSATZ.get(slot, 30))
static func slot_name(slot: String) -> String:
	for s: Dictionary in game().catalog.get("slots", []): if s.id == slot: return str(s.get("name", slot))
	return slot.capitalize()

static func teil_verkauf(id: String, z: float, plus := 0.0) -> int: return int(teil_neu(id) * (TEIL_WERT + plus) * (0.5 + 0.5 * clampf(z, 0.0, 1.0)))
static func teil_kauf(id: String, z: float, laune: float) -> int: return maxi(4, int(ceil(teil_neu(id) * (TEIL_KAUF[0] + TEIL_KAUF[1] * z) * laune)))

static func moped_neu(bike: String) -> float:
	var p := float(game().catalog.get("bikes", {}).get(bike, {}).get("price", 0)); return p if p > 0.0 else S51_NEU
static func moped_name(bike: String) -> String: return str(game().catalog.get("bikes", {}).get(bike, {}).get("name", bike.capitalize()))
static func moped_da(bike: String) -> bool:
	return game().catalog.get("bikes", {}).has(bike) and (ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % bike) or bike == "s51")
## Mopeds fuer Kunden, Wracks, Wetten und Leihauftraege. Die E Ride nicht: Dort dreht sich alles um Vergaser, Zylinder und Auspuff
static func mopeds() -> Array:
	var o := []; for b: String in game().catalog.get("bikes", {}): if moped_da(b) and not game().elektrisch(b): o.append(b)
	return o
static func serie(bike: String) -> Dictionary: return game().catalog.get("bikes", {}).get(bike, {}).get("stock", {})

static func geld(n: int) -> String:
	var s := str(absi(n)); var o := ""
	for i in s.length(): o += s[i]; if (s.length() - i - 1) % 3 == 0 and i < s.length() - 1: o += "."
	return ("-" if n < 0 else "") + o + " €"
static func komma(x: float, st := 1) -> String: return String.num(x, st).replace(".", ",")
static func minuten(sek: float) -> String:
	var s := maxi(0, roundi(sek)); return "%d:%02d" % [s / 60, s % 60]
