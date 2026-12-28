extends RefCounted
## ALLE Geld-Stellschrauben an einer Stelle. Wer die Wirtschaft aendern will, dreht nur hier.
##
## Grundidee: Jede Verdienstart rechnet ihren Lohn aus "Minuten Aufwand x RATE[Ruf-Stufe]". Dadurch bleibt alles im selben Rahmen,
## egal wie weit eine Fahrt ist. Kontrolle: godot --headless --path . --script res://dev/test_jobs.gd -- --only=wirtschaft
const STUFEN := [
	{name = "Neuling", ruf = 0}, {name = "Im Viertel bekannt", ruf = 90}, {name = "Stadtgespräch", ruf = 420},
	{name = "Heimsheims Beste", ruf = 1300}, {name = "Legende", ruf = 3400}]
const RATE := [11.0, 14.5, 18.5, 23.0, 28.0]          ## Euro je Minute Aufwand, je Ruf-Stufe (seit 0.2.1 rund ein Drittel: voller Umbau 6 bis 8 Stunden)
const MENSCH := 1.12                                    ## echte Fahrer brauchen laenger als die Streckenschaetzung
const ANFAHRT := 38.0                                   ## Sekunden bis zum ersten Halt, im Schnitt
const RENN_EINSATZ := [0, 20, 50, 100]                   ## Rennen gegen Freunde: Einsatz je Fahrer in Euro
const RENN_GRENZE := 300                                ## mehr verliert niemand an einem Spieltag
const RENN_PRAEMIE := {drag = [15], rennen = [40, 25, 15, 10]}          ## Praemie fuers Mitfahren bis ins Ziel, nach Platz
const FREI_PLUS := 1.5                                  ## freie Missionen beim ersten Mal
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
	zylinder = 38, kolben = 14, kurbelwelle = 43, vergaser = 22, luftfilter = 6, auspuff = 28, kruemmer = 11, zuendung = 23, kupplung = 15, getriebe = 54, ritzel = 5, kette = 8,
	reifen = 25, felgen = 44, gabel = 40, daempfer = 24, bremsen = 12, lenker = 13, sitzbank = 30, scheinwerfer = 17, spiegel = 7, kotfluegel = 26, kennzeichen = 4, ruecklicht = 10, blinker = 12,
	gepaeck = 14, griffe = 4, fussrasten = 8, tacho = 20, kopf = 16, gehaeuse = 50, kerze = 4, primaer = 19, membran = 10, hupe = 6}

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
static func teile() -> Array: return game().catalog.get("parts", []).filter(func(p: Dictionary) -> bool: return not p.has("groesse_von"))          ## zum Auslosen: jede Sorte einmal, nicht in zwoelf Groessen (bike/motorsatz.gd)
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
	return game().catalog.get("bikes", {}).has(bike) and (load("res://scripts/bike/fahrzeug.gd").datei(bike) != "" or bike == "s51")
## Mopeds fuer Kunden, Wracks, Wetten und Leihauftraege. Die E Ride nicht: Dort dreht sich alles um Vergaser, Zylinder und Auspuff
static func mopeds() -> Array:
	var o := []; for b: String in game().catalog.get("bikes", {}): if moped_da(b) and not game().elektrisch(b) and not game().geheim(b): o.append(b)
	return o
static func serie(bike: String) -> Dictionary: return game().catalog.get("bikes", {}).get(bike, {}).get("stock", {})

static func geld(n: int) -> String:
	var s := str(absi(n)); var o := ""
	for i in s.length(): o += s[i]; if (s.length() - i - 1) % 3 == 0 and i < s.length() - 1: o += "."
	return ("-" if n < 0 else "") + o + " €"
static func komma(x: float, st := 1) -> String: return String.num(x, st).replace(".", ",")
static func minuten(sek: float) -> String:
	var s := maxi(0, roundi(sek)); return "%d:%02d" % [s / 60, s % 60]
