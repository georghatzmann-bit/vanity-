extends RefCounted
## UMBAU: alles, was die Werkstatt ueber Teile wissen muss, ohne Oberflaeche. Reine Rechnung, headless pruefbar (dev/test_ui2.gd).
##   gruppen(bike)                     Gruppen in Alltagssprache: [{id, name, symbol, text, slots}] (nur, was es fuer dieses Moped gibt; unbekannte Slots landen ueber ihre Katalog-Gruppe)
##   karten(slot, bike)                Teile zum Anzeigen: Serie zuerst, dann nach Preis. "Ohne ..." ist nie eine Karte, sondern der Knopf "Abbauen"
##   ohne(slot, bike)                  id des "Ohne"-Teils oder ""             satz(id)   ein Satz, was es bringt
##   kette(cfg, ids, hab)              ids samt allem, was Pflicht dazu ist, in Einbau-Reihenfolge. hab(id) -> bool: gehoert dir (Eigenes wird zuerst genommen)
##   passt_dazu(cfg, id, hab)          Teile, die gut dazu passen (gerechnet, nicht Pflicht)
##   mit(cfg, ids)                     Umbau durchspielen; was dadurch keine Grundlage mehr hat, geht auf Serie       faellt(cfg, ids)   genau diese Teile
##   montiere(eco, bike, ids, text, rabatt) -> {ok, grund, fehlt, preis}   bezahlen und alles auf einmal anbauen
##   lager(id) · lager_wann(id) · kaufe(eco, bike, id, rabatt)              Laden: was heute da ist, nur kaufen (kommt ins Regal)
##   lohnt_nicht(cfg, id, a, b, rat) · gewinn_satz(a, b) · vorschlag(...)   "Bringt dir jetzt nichts, weil ..." und "Als Naechstes sinnvoll"
##   klein_ab(eco, bike) · klein_dran(eco, bike) · klein(cfg)              Blinker, Spiegel, Kennzeichen, Gepaecktraeger
##   uebersetze(eco, bike, ritzel)     kostet nichts: die Zahnraeder liegen in jeder Werkstatt
##   uebersetzungen(bike, cfg) · abgestimmt(cfg)                           "Fuer Profis"
const Motor := preload("res://scripts/bike/engine.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Zul := preload("res://scripts/law/zulassung.gd")

## Baugruppen, wie man sie am Moped sieht (Vorgabe 0.2.2: jemand ohne Ahnung findet sich zurecht). Reihenfolge der Plaetze = was am meisten bringt, zuerst
const GRUPPEN := [
	{id = "akku", name = "Akku", symbol = "akku", text = "Wie weit du kommst", slots = ["akku"]},
	{id = "controller", name = "Controller", symbol = "regler", text = "Wie viel Strom der Motor bekommt", slots = ["controller"]},
	{id = "motor", name = "Motor", symbol = "motor", text = "Mehr Kraft, mehr Tempo", slots = ["drossel", "zylinder", "vergaser", "luftfilter", "zuendung", "kopf", "kolben", "kurbelwelle", "membran", "gehaeuse", "kerze", "kuehlung", "motordeckel", "extra"]},
	{id = "auspuff", name = "Auspuff", symbol = "auspuff", text = "Klang und Schub", slots = ["auspuff", "kruemmer"]},
	{id = "getriebe", name = "Antrieb", symbol = "getriebe", text = "Bringt die Kraft ans Rad", slots = ["getriebe", "variomatik", "kupplung", "gewichte", "gegenfeder", "riemen", "primaer", "kettenrad", "kette"]},
	{id = "raeder", name = "Räder und Reifen", symbol = "reifen", text = "Halt auf der Straße", slots = ["reifen", "felgen"]},
	{id = "bremsen", name = "Bremsen", symbol = "bremsen", text = "Schneller stehen", slots = ["bremsen"]},
	{id = "fahrwerk", name = "Federung", symbol = "daempfer", text = "Vorn und hinten", slots = ["gabel", "daempfer", "schwinge", "faltenbalg"]},
	{id = "haltung", name = "Lenker und Sitz", symbol = "lenker", text = "Wie du sitzt und lenkst", slots = ["lenker", "sitzbank", "griffe", "armaturen", "fussrasten", "tacho", "spiegel"]},
	{id = "aussehen", name = "Licht und Anbauteile", symbol = "scheinwerfer", text = "Licht, Blinker, Gepäck, Schmuck", slots = ["scheinwerfer", "ruecklicht", "blinker", "unterlicht", "hupe", "kennzeichen", "verkleidung", "kotfluegel", "gepaeck", "buegel", "staender", "tankdeckel", "spoiler", "deko"]},
	{id = "lack", name = "Lack", symbol = "pinsel", text = "Farbe, Muster, Schild", slots = ["design"]},
	{id = "profi", name = "Feineinstellung", symbol = "regler", text = "Musst du nicht anfassen", slots = ["ritzel"]},
]
## neue Slots (z. B. vom Elektro-Moped): Katalog-Gruppe -> Gruppe hier
const SONST := {"Motor": "motor", "Gemisch & Auspuff": "motor", "Antrieb": "getriebe", "Fahrwerk": "fahrwerk", "Haltung & Cockpit": "haltung", "Licht & Hupe": "aussehen", "Anbau & Look": "aussehen", "Wahnsinn": "motor"}
const HILFE := {
	controller = "Bestimmt, wie viel Strom der Motor bekommt.", kuehlung = "Hält den Motor kühl, wenn du viel Gas gibst.", motordeckel = "Der Deckel an der Seite vom Motor.", schwinge = "Hält das Hinterrad.", faltenbalg = "Schützt die Gabel vor Dreck.", armaturen = "Bremse und Kupplung am Lenker.", staender = "Damit es nicht umfällt.", tankdeckel = "Macht den Tank zu.",
	zylinder = "Größer heißt mehr Kraft.", extra = "Nitro und Turbo.", auspuff = "Macht den Klang und schiebt kräftig mit.", kruemmer = "Das Rohr zwischen Motor und Auspuff.",
	vergaser = "Mischt Luft und Benzin. Muss zum Zylinder passen.", luftfilter = "Hier holt der Motor Luft.", getriebe = "Wie viele Gänge du hast und wie lang sie sind.", kupplung = "Zu schwach heißt: Sie rutscht durch.",
	reifen = "Wie viel Halt du hast.", bremsen = "Wie schnell du wieder stehst.", felgen = "Schönere und leichtere Räder.", gabel = "Federung vorn.", daempfer = "Federung hinten.",
	lenker = "Wie du sitzt und lenkst.", sitzbank = "Bequem oder sportlich.", verkleidung = "Weniger Wind, mehr Spitze.", scheinwerfer = "Damit du nachts etwas siehst.", unterlicht = "Buntes Licht unter dem Moped.", hupe = "Leise ist anders.", kotfluegel = "Über den Rädern.",
	spiegel = "Einer muss dran sein, sonst schaut die Streife hin.", blinker = "Dürfen auch ab.", ruecklicht = "Ohne sieht dich hinten keiner.", kennzeichen = "Ohne darfst du nicht auf die Straße.", gepaeck = "Für deine Lieferungen.", spoiler = "Sieht schnell aus.", buegel = "Schützt das Moped beim Umfallen.", deko = "Kleiner Schmuck.", tacho = "Zeigt dir, wie schnell du bist.", griffe = "Für die Hände.", fussrasten = "Für die Füße.", design = "Ein Muster über dem Lack.",
	variomatik = "Schaltet stufenlos für dich. Einen Gang gibt es nicht.", gewichte = "Leichter heißt: Der Motor dreht höher und zieht besser. Schwerer heißt: ruhiger.", gegenfeder = "Härter heißt: Am Berg dreht der Motor schneller wieder hoch.", riemen = "Treibt das Hinterrad an, statt einer Kette.",
	drossel = "Bestimmt, wie schnell es fahren darf. Davon hängt auch das Kennzeichen ab.", akku = "Hier steckt der Strom. Größer heißt weiter fahren.", kettenrad = "Das große Zahnrad hinten. Größer: mehr Kraft. Kleiner: mehr Tempo.",
	zuendung = "Zündet das Benzin. Eine bessere lässt den Motor höher drehen.", kurbelwelle = "Dreht sich im Motor. Dicke Zylinder brauchen eine starke.", kolben = "Geht im Zylinder auf und ab.", kopf = "Sitzt oben auf dem Zylinder.", gehaeuse = "Der Block um den Motor.", membran = "Eine Klappe vor dem Motor. Hilft beim Losfahren.", kerze = "Macht den Funken.", primaer = "Erstes Zahnrad nach dem Motor.", kette = "Zieht das Hinterrad.", ritzel = "Kleines Zahnrad vorn an der Kette.",
}
const SATZ := {
	zyl_stock = "So kam er aus dem Werk. Hält ewig.", zyl_alt = "So kam er aus dem Werk. Hält ewig.", zyl_50s = "Etwas mehr Kraft, dreht freier.", zyl_60 = "Mehr Kraft in jedem Gang.", zyl_60p = "Der kräftige 60er. Mit Sportauspuff richtig flott.", zyl_63 = "Viel mehr Kraft für den alten Motor.", zyl_75 = "Das Meiste, was der alte Motor kann.", zyl_85 = "Viel Kraft und hält im Alltag.", zyl_50r = "Unten schwach, oben stark.", zyl_70 = "Überall mehr Druck.", zyl_77 = "Schiebt von ganz unten. Gut für Wheelies.", zyl_70r = "Dreht hoch, viel Spitze.", zyl_90 = "Viel Schub, das Vorderrad wird leicht.", zyl_90m = "Sehr viel Kraft mit Reso-Auspuff.", zyl_110 = "Sehr viel Kraft schon von unten.", zyl_125 = "Der größte für die Straße. Sehr stark.", zyl_125gp = "Rennmotor. Hebt schon mit Gas.",
	ext_nitro = "Extra-Taste drücken: kurz viel mehr Kraft.", ext_turbo = "Pfeift, wartet kurz, schiebt dann stark.", ext_nitro2 = "Doppelt so viel Schub auf Knopfdruck.", ext_turbo2 = "Erst nichts, dann sehr viel auf einmal.",
	aus_stock = "Leise und brav. Ab Werk.", aus_stock_e = "Leise und liegt schön hoch. Ab Werk.", aus_leer = "Sieht brav aus, klingt aber laut.", aus_sport = "Lauter, etwas mehr Kraft überall.", aus_kurz = "Kurz und richtig laut.", aus_hoch = "Liegt hoch, gut für Feldwege.", aus_reso = "Lauter, viel mehr Spitze. Unten etwas müde.", aus_dreh = "Mehr Kraft von unten. Gut für Wheelies.", aus_flammen = "Gas weg, und hinten kommt Feuer raus.", aus_reso2 = "Oben noch mehr Druck, unten wenig.", aus_hochreso = "Hochgelegt, kräftig in der Mitte.", aus_titan = "Sehr leicht, sehr laut, sehr schnell.", aus_doppel = "Zwei Töpfe, viel Kraft, sehr laut.", aus_gp = "Nur für Rennmotoren.",
	krm_stock = "Ab Werk. Passt zum kleinen Motor.", krm_28k = "Etwas mehr Spitze für kleine Motoren.", krm_32 = "Mehr Platz fürs Abgas. Gut ab 60 Kubik.", krm_32l = "Mehr Kraft von unten. Gut ab 60 Kubik.", krm_band32 = "Hält das Abgas heiß. Etwas mehr Kraft.", krm_36 = "Mehr Spitze. Gut ab 90 Kubik.", krm_36l = "Mehr Kraft von unten. Gut ab 90 Kubik.", krm_band36 = "Mehr Spitze für große Motoren.", krm_ti34 = "Leicht und bunt. Passt fast immer.", krm_ti40 = "Riesig. Nur für die größten Motoren.",
	ver_stock = "Sparsam. Passt zum kleinen Motor.", ver_19 = "Etwas mehr Luft. Gut für 60 und 70 Kubik.", ver_21 = "Viel Luft. Gut für 70 und 90 Kubik.", ver_21m = "Reagiert sofort auf dein Gas.", ver_24 = "Für starke Motoren ab 90 Kubik.", ver_26 = "Sehr scharf. Braucht einen großen Motor.", ver_28 = "Für Rennmotoren ab 90 Kubik.", ver_32 = "Der größte. Nur für 110 Kubik und mehr.",
	luf_stock = "Leise und sauber. Ab Werk.", luf_sport = "Etwas mehr Kraft, etwas lauter.", luf_schaum = "Gut für staubige Feldwege.", luf_race = "Volle Luft und laut. Wird etwas heißer.", luf_box = "Holt kühle Luft. Klingt tief.",
	get_3 = "Drei Gänge. Ab Werk.", get_4 = "Vier Gänge. Ab Werk.", get_4h = "Vier Gänge. Ab Werk.", get_4n = "Ein Gang mehr für den alten Motor.", get_4k = "Kurze Gänge: schneller weg, mehr Wheelie.", get_4l = "Lange Gänge: mehr Spitze, ruhiger Motor.", get_5 = "Ein Gang mehr. Weniger Loch beim Schalten.", get_5w = "Langer erster Gang. Für starke Motoren.", get_5r = "Schaltet ohne Kuppeln. Viel Spitze.", get_6 = "Sechs Gänge für Rennmotoren.",
	kup_3 = "Reicht für den kleinen Motor.", kup_stock = "Leicht zu ziehen. Reicht für kleine Motoren.", kup_4 = "Packt fester zu. Gut bis 70 Kubik.", kup_fein = "Greift sanft und hält trotzdem viel.", kup_5 = "Viel Biss. Gut für starke Motoren und Wheelies.", kup_renn = "Hält jede Leistung.", kup_carbon = "Ganz leicht. Hält sogar Turbo und Nitro.",
	rei_stock = "Für die Straße. Ab Werk.", rei_werk = "Für Straße und Feldweg. Ab Werk.", rei_strasse = "Für die Straße. Leise und sicher.", rei_drift = "Rutscht schön. Gut zum Driften.", rei_spar = "Rollt leicht. Etwas mehr Spitze.", rei_enduro = "Gut auf Feldwegen und Wiese.", rei_sport = "Viel Halt in Kurven.", rei_regen = "Bester Halt, wenn es nass ist.", rei_cross = "Für Matsch und Wiese. Auf der Straße wackelig.", rei_semi = "Sehr viel Halt auf trockener Straße.", rei_slick = "Mehr Halt geht nicht. Bei Regen gefährlich.",
	fel_stock = "Chrom mit Speichen. Ab Werk.", fel_schwarz = "Schwarz. Fährt sich gleich.", fel_alu = "Leichter und moderner.", fel_gold = "Gold und ganz leicht.",
	gab_stock = "Weich und bequem. Ab Werk.", gab_prog = "Schlägt nicht mehr so leicht durch.", gab_tief = "Vorn tiefer. Sieht schnell aus.", gab_sport = "Straffer. Mehr Ruhe in Kurven.", gab_cross = "Viel Federweg für Sprünge.", gab_usd = "Wie an der Rennmaschine. Sehr ruhig.", gab_schwinge = "Weich und bequem. Ab Werk.", gab_sfeder = "Taucht beim Bremsen nicht mehr so ein.", gab_ssport = "Straffer. Mehr Ruhe in Kurven.", gab_sgas = "Das Beste für vorn. Sehr ruhig.",
	dae_stock = "Weich und bequem. Ab Werk.", dae_tief = "Hinten tiefer. Sieht schnell aus.", dae_sport = "Straffer. Mehr Ruhe in Kurven.", dae_offroad = "Lang und weich. Gut für Sprünge.", dae_luft = "Hinten hoch oder tief, wie du willst.", dae_gas = "Das Beste für hinten. Sehr ruhig.",
	bre_stock = "Bremst gemütlich. Ab Werk.", bre_renn = "Bremst spürbar besser.", bre_duplex = "Vorn doppelt so kräftig.", bre_scheibe = "Starke Bremse vorn. Gut ab 70 Kubik.", bre_race = "Steht sofort. Für schnelle Mopeds.", er_bre_stock = "Zwei Scheiben ab Werk. Packt schon gut zu.", er_bre_260 = "Größere Scheibe vorn. Bremst kürzer.", er_bre_vier = "Die stärkste Bremse für die E Ride.",
	bt_bre_stock = "Große Scheibe vorn. Ab Werk.", bt_bre_300 = "Größere Scheibe vorn. Bremst spürbar kürzer.", bt_bre_vier = "Zwei Finger reichen. Die stärkste für die Beta.",
	kol_stock = "Ab Werk. Reicht für den kleinen Motor.", kol_sport = "Etwas leichter, dreht williger.", kol_teflon = "Schützt den Motor, wenn er heiß wird.", kol_einring = "Weniger Reibung, mehr Spitze.", kol_schmiede = "Hält viel Hitze aus. Mehr Spitze.",
	kw_stock = "Ab Werk. Reicht bis 70 Kubik.", kw_fein = "Läuft ruhiger und dreht höher.", kw_verst = "Hält auch starke Motoren aus.", kw_lang = "Mehr Kraft von unten, weniger Spitze.", kw_voll = "Mehr Spitze für schnelle Motoren.", kw_renn = "Hält alles aus und dreht sehr hoch.",
	kpf_stock = "Ab Werk. Hält ewig.", kpf_plan = "Billig und etwas mehr Kraft. Wird wärmer.", kpf_kuehl = "Hält den Motor kühl.", kpf_sport = "Mehr Kraft in jedem Gang.", kpf_renn = "Viel Kraft von unten. Wird warm.",
	geh_stock = "Ab Werk.", geh_ueber = "Der Motor atmet besser. Mehr Spitze.", geh_weit = "Platz für dicke Zylinder. Viel Spitze.", geh_cnc = "Das Beste, was es für den Motor gibt.",
	zue_stock = "Ab Werk. Bei hoher Drehzahl ist Schluss.", zue_elek = "Der Motor dreht etwas höher.", zue_vape = "Starker Funke, dreht viel höher. Helles Licht.", zue_licht = "Ganz helles Licht, ruhiger Motor.", zue_race = "Am meisten Leistung.",
	krz_stock = "Ab Werk.", krz_iridium = "Ein kleines bisschen mehr Kraft.", krz_kalt = "Hilft, wenn der Motor zu heiß wird.", krz_race = "Bleibt kühl und zündet kräftig.",
	pri_stock = "Ab Werk.", pri_kurz = "Schneller weg, weniger Spitze.", pri_lang = "Mehr Spitze für starke Motoren.", pri_gerade = "Laut. Mehr Spitze.",
	ket_stock = "Ab Werk. Reicht bis 70 Kubik.", ket_verst = "Hält mehr aus.", ket_oring = "Hält sehr viel aus und braucht kein Fett.", ket_race = "Läuft leicht. Etwas mehr Kraft am Rad.",
	mem_gfk = "Mehr Kraft beim Losfahren.", mem_carbon = "Mehr Kraft in der Mitte.", mem_doppel = "Viel mehr Kraft im ganzen Bereich.",
}
## Aendern den Motor: danach stimmt er sich selbst neu ab
const LEISTUNG := ["zylinder", "kolben", "kurbelwelle", "kopf", "gehaeuse", "zuendung", "kerze", "vergaser", "membran", "luftfilter", "kruemmer", "auspuff", "kupplung", "primaer", "getriebe", "ritzel", "kette", "extra"]
## Plaetze, die nur Aussehen, Klang oder Platz bringen: ohne Balken
const OHNE_WERTE := ["lenker", "sitzbank", "verkleidung", "scheinwerfer", "unterlicht", "hupe", "kotfluegel", "spiegel", "blinker", "ruecklicht", "kennzeichen", "gepaeck", "spoiler", "buegel", "deko", "tacho", "griffe", "fussrasten", "design", "motordeckel", "faltenbalg", "armaturen", "staender", "tankdeckel"]
const FAHREN := ["reifen", "felgen", "gabel", "daempfer", "bremsen"]
const KLEIN := ["blinker", "spiegel", "kennzeichen", "gepaeck"]
static var _pass := {}; static var _rat := {}; static var _rat_schloss := Mutex.new(); static var _pass_schloss := Mutex.new()
static var _nach_platz := {}; static var _katalog_n := 0
static func _ordne() -> void:
	_nach_platz = {}; _katalog_n = (Game.catalog.get("parts", []) as Array).size()
	for p: Dictionary in Game.catalog.get("parts", []):
		if not _nach_platz.has(p.slot): _nach_platz[p.slot] = []
		_nach_platz[p.slot].append(p)
## Alles nachschlagen, bevor im Nebenfaden gerechnet wird: danach liest dort jeder nur noch
static func bereit(bike: String) -> void:
	for s: Dictionary in Game.catalog.get("slots", []): passende(s.id, bike)

static func teil(id: String) -> Dictionary: return Motor.part(id)
static func bike_daten(bike: String) -> Dictionary: return Game.catalog.get("bikes", {}).get(bike, {})
static func serienteil(slot: String, bike: String) -> String: return str((bike_daten(bike).get("stock", {}) as Dictionary).get(slot, ""))
static func drin(cfg: Dictionary, slot: String) -> String: return str((cfg.get("parts", {}) as Dictionary).get(slot, serienteil(slot, str(cfg.get("bike", "")))))
static func slot_name(slot: String) -> String:
	for s: Dictionary in Game.catalog.get("slots", []): if s.id == slot: return str(s.name)
	return slot.capitalize()

## Alles, was an dieses Moped passt: Serie zuerst, dann nach Preis. Gesperrt, weil Neben- und Hauptfaden zugleich fragen (_pass und _nach_platz)
static func passende(slot: String, bike: String) -> Array: _pass_schloss.lock(); var o := _passende(slot, bike); _pass_schloss.unlock(); return o
static func _passende(slot: String, bike: String) -> Array:
	var k := slot + "|" + bike; if _pass.has(k): return _pass[k]
	if _nach_platz.is_empty() or _katalog_n != (Game.catalog.get("parts", []) as Array).size(): _ordne()
	var s := serienteil(slot, bike); var l := []
	for p: Dictionary in _nach_platz.get(slot, []): var f: Array = p.get("fits", []); if (f.is_empty() or bike in f) or p.id == s: l.append(p)
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if (a.id == s) != (b.id == s): return a.id == s
		return float(a.price) < float(b.price) if a.price != b.price else str(a.id) < str(b.id))
	var o := l.map(func(p: Dictionary) -> String: return p.id); if not o.is_empty(): _pass[k] = o
	return o
static func ohne(slot: String, bike: String) -> String:
	for id: String in passende(slot, bike): if id.ends_with("_ohne"): return id
	return ""
static func karten(slot: String, bike: String) -> Array: return passende(slot, bike).filter(func(id: String) -> bool: return not id.ends_with("_ohne"))
## Kann man das, was dran ist, einfach abnehmen?
static func abnehmbar(cfg: Dictionary, slot: String) -> bool: var o := ohne(slot, str(cfg.bike)); return o != "" and drin(cfg, slot) != o
static func ist_leistung(slot: String) -> bool:
	if slot == "akku": return false                                                                            # macht nicht schneller, nur weiter
	if slot in LEISTUNG or slot in FAHREN: return true
	return not slot in OHNE_WERTE                                                                              # was wir nicht kennen, zeigt lieber Balken
static func gruppen(bike: String) -> Array:
	var o := []; var bekannt := {}
	for g: Dictionary in GRUPPEN: for s: String in g.slots: bekannt[s] = true
	for g: Dictionary in GRUPPEN:
		var l: Array = (g.slots as Array).duplicate(); for s: Dictionary in Game.catalog.get("slots", []): if not bekannt.has(s.id) and SONST.get(str(s.get("group", "")), "aussehen") == g.id: l.append(str(s.id))
		l = l.filter(func(s: String) -> bool: return karten(s, bike).size() > 1 or (ohne(s, bike) != "" and not karten(s, bike).is_empty()))
		if not l.is_empty() or g.id == "lack": var q := g.duplicate(); q.slots = l; o.append(q)
	if not Game.elektrisch(bike): return o.filter(func(g: Dictionary) -> bool: return not (g.id == "akku" or g.id == "controller"))
	for g: Dictionary in o:
		if g.id == "motor": g.text = "Tempo und Kraft"
		elif g.id == "getriebe": g.text = "Kettenrad und Kette"
	return o.filter(func(g: Dictionary) -> bool: return g.id != "profi")                                           # E Ride: kein Vergaser, keine Zuendung, nichts einzustellen
static func satz(id: String) -> String:
	if SATZ.has(id): return SATZ[id]
	var t := str(teil(id).get("desc", ""))
	for z: String in [". ", "! "]: var i := t.find(z); if i > 0: t = t.left(i + 1)
	return t
## Erlaubt? {stufe = frei|pflicht|nie, wort, kurz, satz}
static func recht(id: String, bike: String) -> Dictionary:
	var p := teil(id); var r: String = Zul.regel(p, bike_daten(bike).get("stock", {})); if id == serienteil(str(p.get("slot", "")), bike): r = "frei"
	return {stufe = r, wort = {frei = "Erlaubt", pflicht = "Erlaubt mit Eintragung", nie = "Nur privat"}.get(r, "Erlaubt"), kurz = {frei = "Erlaubt", pflicht = "Eintragen", nie = "Nur privat"}.get(r, "Erlaubt"), satz = str(p.get("warum", ""))}

# ------------------------------------------------------------------------------------------------ Was gehoert dazu?
static func _fehlt(c: Dictionary, id: String) -> Array: var s := str(teil(id).get("slot", "")); return Motor.missing(c, id).filter(func(q: Dictionary) -> bool: return q.slot != s)
## guenstigster Weg zu "mindestens so gut wie q": erst das eigene Regal, dann das verlangte Teil
static func _nimm(q: Dictionary, bike: String, hab: Callable) -> String:
	var best := ""
	for id: String in passende(q.slot, bike):
		var p := teil(id); if int(p.get("level", 0)) >= int(q.get("level", 0)) and hab.call(id) and (best == "" or int(p.level) < int(teil(best).level)): best = id
	return best if best != "" else str(q.id)
static func _rein(c: Dictionary, id: String, o: Array, hab: Callable, tiefe: int) -> void:
	if tiefe < 6: for q: Dictionary in _fehlt(c, id): if not _fehlt(c, id).filter(func(x: Dictionary) -> bool: return x.id == q.id).is_empty(): _rein(c, _nimm(q, str(c.bike), hab), o, hab, tiefe + 1)
	c.parts[teil(id).slot] = id; o.append(id)
static func kette(cfg: Dictionary, ids: Array, hab: Callable) -> Array:
	var c := cfg.duplicate(true); var o := []; if not c.has("parts"): c.parts = {}
	for id: String in ids: c.parts[teil(id).slot] = id                                                             # was ohnehin mit drankommt, zaehlt schon
	for id: String in ids: _rein(c, id, o, hab, 0)
	var e := []
	for i in o.size(): if c.parts[teil(o[i]).slot] == o[i] and not o[i] in e: e.append(o[i])
	return e.filter(func(id: String) -> bool: return drin(cfg, teil(id).slot) != id)
static func kosten(ids: Array, hab: Callable, rabatt := 0.0) -> int:
	var x := 0; for id: String in ids: if not hab.call(id) and teil(id).get("slot", "") != "ritzel": x += roundi(float(teil(id).get("price", 0)) * (1.0 - clampf(rabatt, 0.0, .6)))
	return x
static func mit(cfg: Dictionary, ids: Array) -> Dictionary:
	var c := cfg.duplicate(true)
	if not c.has("parts"): c.parts = {}
	for id: String in ids: var p := teil(id); if not p.is_empty(): c.parts[p.slot] = id
	for lauf in 4:
		var neu := false
		for s: String in (c.parts as Dictionary).keys():
			var id := str(c.parts[s]); var st := serienteil(s, str(c.bike)); if st == "" or st == id or Motor.missing(c, id).is_empty(): continue
			c.parts[s] = st; neu = true
		if not neu: break
	return c
static func faellt(cfg: Dictionary, ids: Array) -> Array:
	var c := mit(cfg, ids); var neu := ids.map(func(i: String) -> String: return str(teil(i).get("slot", ""))); var o := []
	for s: String in cfg.get("parts", {}): if not s in neu and str(c.parts.get(s, "")) != str(cfg.parts[s]): o.append(str(cfg.parts[s]))
	return o

static func _ps(c: Dictionary) -> float:
	var x := 0.0; for k: Vector3 in Dyno.curve(c): x = maxf(x, k.y)
	return x
## Gut dazu (nicht Pflicht): rechnet Vergaser, Kruemmer und Zuendung durch und schaut, ob Kupplung, Welle und Kette die Kraft aushalten
static func passt_dazu(cfg: Dictionary, id: String, hab: Callable) -> Array:
	var p := teil(id); if not str(p.get("slot", "")) in LEISTUNG or str(p.slot) in ["extra", "ritzel", "kette", "kupplung", "primaer", "getriebe", "kerze"] or id == serienteil(str(p.slot), str(cfg.bike)): return []
	var g: Dictionary = (cfg.get("parts", {}) as Dictionary).duplicate(); g[p.slot] = id; var k := hash([cfg.bike, g, karten("zylinder", str(cfg.bike)).filter(hab).size()]); _rat_schloss.lock(); var da_: Variant = _rat.get(k); _rat_schloss.unlock(); if da_ != null: return (da_ as Array).filter(func(i: String) -> bool: return drin(cfg, teil(i).slot) != i)
	var o := []; var c := mit(cfg, kette(cfg, [id], hab)); c.setup = {}; var bike := str(cfg.bike); var ps := maxf(_ps(c), .1); var basis := maxf(float(p.price), 60.0)
	if p.slot != "zylinder":                                                     # Rennteil am Serienmotor macht langsamer: den kleinsten Zylinder suchen, mit dem es etwas bringt
		var ohne_ := c.duplicate(true); ohne_.parts[p.slot] = drin(cfg, p.slot) if drin(cfg, p.slot) != id else serienteil(p.slot, bike); var ps0 := _ps(ohne_)
		if ps < ps0 * .985:
			for z: String in karten("zylinder", bike):
				if z == drin(c, "zylinder") or (float(teil(z).price) > basis * 3.0 and not hab.call(z)): continue
				var l := kette(c, [z], hab); var d := mit(c, l); var x := _ps(d); if x < ps0 * 1.15: continue
				var e := d.duplicate(true); e.parts[p.slot] = ohne_.parts[p.slot]; if x < _ps(e) * 1.02: continue
				o.append_array(l); c = d; ps = x; basis += float(teil(z).price); break
	if drin(c, "drossel") != "" and not Game.elektrisch(bike) and int(teil(drin(c, "drossel")).get("level", 0)) == 0:      # Beta: gedrosselt bringt kein Teil etwas
		for i: String in karten("drossel", bike): if int(teil(i).get("level", 0)) > 0: o.append(i); c.parts.drossel = i; ps = maxf(_ps(c), .1); break
	for s: String in ["vergaser", "kruemmer", "zuendung"] + (["auspuff"] if karten("kruemmer", bike).size() < 2 else []):
		if s == str(p.slot) or o.any(func(i: String) -> bool: return teil(i).slot == s): continue
		var da := int(teil(drin(c, s)).get("level", 0)); var best := ""; var bw := .04
		for i: String in karten(s, bike):
			var q := teil(i); if i == drin(c, s) or not _fehlt(c, i).is_empty() or (float(q.price) > basis * .75 and not hab.call(i)): continue
			var d := c.duplicate(true); d.parts[s] = i; var w := _ps(d) / ps - 1.0 - (0.0 if hab.call(i) else float(q.price) / basis * .25) - (.03 if int(q.level) < da else 0.0)
			if w > bw: bw = w; best = i
		if best != "": o.append(best); c.parts[s] = best; ps = maxf(_ps(c), .1)
	var m := Motor.params(c); var nm := 0.0
	for x: Vector3 in Dyno.curve(c): nm = maxf(nm, x.z)
	for h: Array in [["kupplung", func(q: Dictionary) -> bool: return nm <= float(q.kupplung_nm) * .97], ["kurbelwelle", func(q: Dictionary) -> bool: return nm <= float(q.nm_welle) * 1.02], ["kette", func(q: Dictionary) -> bool: return q.antrieb == "vario" or nm * float(q.gaenge[0]) * float(q.end) <= float(q.kette_nm) * 1.05]]:
		if h[1].call(m): continue
		var wahl := karten(h[0], bike); wahl.sort_custom(func(a: String, b: String) -> bool: return (0.0 if hab.call(a) else float(teil(a).price)) < (0.0 if hab.call(b) else float(teil(b).price)))
		for i: String in wahl: if _fehlt(c, i).is_empty(): var d := c.duplicate(true); d.parts[h[0]] = i; if h[1].call(Motor.params(d)): o.append(i); c = d; break
	_rat_schloss.lock(); if _rat.size() > 400: _rat.clear()
	_rat[k] = o; _rat_schloss.unlock(); return o

# ------------------------------------------------------------------------------------------------ Lager: gekauft wird nur im Laden und nur, was heute da ist
## So viele Stueck stehen heute im Regal. 0 = nicht auf Lager. Haengt nur an Teil und Spieltag: In einer gemeinsamen Welt sieht jeder denselben Laden. Billiges ist immer da, Teures seltener
static func lager(id: String, tag := -1) -> int:
	var t := tag if tag >= 0 else Zul.tag(); var pr := float(teil(id).get("price", 0)); var r := absi(hash([id, t, "lager"])); var weg := 0
	var v: Variant = Game.state.get("lager"); if v is Dictionary and int(v.get("tag", -1)) == t: weg = int((v.get("weg", {}) as Dictionary).get(id, 0))
	if pr <= 60.0: return maxi(1, 3 + r % 6 - weg)
	return maxi(0, 1 + r / 100 % (4 if pr < 250.0 else 2) - weg) if r % 100 < (82 if pr < 250.0 else 68 if pr < 700.0 else 55) else 0
## "Morgen wieder da" oder "Wieder da in 3 Tagen"
static func lager_wann(id: String) -> String:
	for i in range(1, 15): if lager(id, Zul.tag() + i) > 0: return "Morgen wieder da" if i == 1 else "In %d Tagen wieder da" % i
	return "Gerade nicht zu bekommen"
## Aendert sich, sobald heute etwas gekauft wurde (fuer gemerkte Rechnungen)
static func lager_stand() -> int: return hash(Game.state.get("lager", {}))
static func _entnommen(id: String) -> void:
	if not Game.state.get("lager") is Dictionary or int(Game.state.lager.get("tag", -1)) != Zul.tag(): Game.state.lager = {tag = Zul.tag(), weg = {}}
	Game.state.lager.weg[id] = int(Game.state.lager.weg.get(id, 0)) + 1
## Nur kaufen: bezahlen und ins Regal legen. Eingebaut wird in der Werkstatt. -> {ok, grund, fehlt, preis}
static func kaufe(eco: Node, bike: String, id: String, rabatt := 0.0) -> Dictionary:
	var p := teil(id); if eco == null or not Game.state.get("bikes", {}).has(bike) or p.is_empty() or not id in passende(str(p.slot), bike): return {ok = false, grund = "Das passt nicht an dein Moped.", fehlt = 0, preis = 0}
	if eco.besitzt(id, bike): return {ok = false, grund = "Das gehört dir schon.", fehlt = 0, preis = 0}
	if lager(id) <= 0: return {ok = false, grund = "Nicht auf Lager. %s." % lager_wann(id), fehlt = 0, preis = 0}
	var k := kosten([id], func(_i: String) -> bool: return false, rabatt); var geld := int(Game.state.money)
	if geld < k: return {ok = false, grund = "Dir fehlen %d €." % (k - geld), fehlt = k - geld, preis = k}
	if k > 0 and not eco.bezahle(k, str(p.name), "teile"): return {ok = false, grund = "Dir fehlt Geld.", fehlt = 1, preis = k}
	if not Game.state.get("owned") is Dictionary: Game.state.owned = {}
	if not Game.state.owned.has(bike): Game.state.owned[bike] = {}
	Game.state.owned[bike][id] = true; _entnommen(id); Game.save(); return {ok = true, grund = "", fehlt = 0, preis = k}

# ------------------------------------------------------------------------------------------------ Lohnt es sich?
## Pflichtteile, die dir noch fehlen (die musst du erst selbst kaufen)
static func braucht(cfg: Dictionary, id: String, hab: Callable) -> Array: return kette(cfg, [id], hab).filter(func(i: String) -> bool: return i != id and not hab.call(i) and str(teil(i).slot) != "ritzel")
static func und(l: Array) -> String: return "" if l.is_empty() else str(l[0]) if l.size() == 1 else ", ".join(l.slice(0, -1)) + " und " + str(l[-1])
static func name_von(id: String) -> String: return str(teil(id).get("name", id))
static func gedrosselt(cfg: Dictionary) -> bool: var d := drin(cfg, "drossel"); return d != "" and not Game.elektrisch(str(cfg.bike)) and int(teil(d).get("level", 0)) == 0 and karten("drossel", str(cfg.bike)).size() > 1
## Ein Satz, wenn der Kauf jetzt nichts bringt: {satz, teil}. teil = was stattdessen zuerst dran ist. Leer = lohnt sich. a, b = Werte jetzt und nachher (Dyno.stats), rat = passt_dazu
static func lohnt_nicht(cfg: Dictionary, id: String, a: Dictionary, b: Dictionary, rat: Array) -> Dictionary:
	var s := str(teil(id).get("slot", "")); if not ist_leistung(s) or drin(cfg, s) == id or s == "drossel": return {}
	var schneller := float(b.vmax) - float(a.vmax); var flotter := float(a.t50) - float(b.t50); var kuerzer := float(a.bremsweg50) - float(b.bremsweg50)
	if s in LEISTUNG and gedrosselt(cfg):
		var dr := karten("drossel", str(cfg.bike)).filter(func(i: String) -> bool: return int(teil(i).get("level", 0)) > 0)
		if not dr.is_empty(): return {satz = "Bringt dir jetzt nichts: Dein Moped ist noch gedrosselt.", teil = dr[0]}
	if s in LEISTUNG and schneller < -1.5 and flotter < .15 and not s in ["getriebe", "primaer"]:
		return {satz = "Bringt dir jetzt nichts: Allein macht es dein Moped langsamer. Dazu fehlt: %s." % und(rat.map(name_von)) if not rat.is_empty() else "Bringt dir jetzt nichts: Für deinen Motor ist es zu groß.", teil = rat[0] if not rat.is_empty() else ""}
	if s in ["kupplung", "kurbelwelle", "kette", "kolben", "riemen"] and absf(schneller) < 1.0 and absf(flotter) < .1: return {satz = "Merkst du jetzt noch nicht: Dein Motor ist dafür zu schwach. Erst mit mehr Kraft wichtig.", teil = ""}
	if s in LEISTUNG and s != "extra" and absf(schneller) < 1.0 and absf(flotter) < .1: return {satz = "Merkst du beim Fahren kaum. Spar dein Geld lieber.", teil = ""}
	if s == "bremsen" and kuerzer < -.2: return {satz = "Bringt dir nichts: Deine jetzige Bremse ist besser.", teil = ""}
	return {}
## Der groesste Gewinn in einem Satz. Leer = nichts, was man merkt
static func gewinn_satz(a: Dictionary, b: Dictionary) -> String:
	var v := roundi(float(b.vmax) - float(a.vmax)); var t := snappedf(float(a.t50) - float(b.t50), .1); var w := snappedf(float(a.bremsweg50) - float(b.bremsweg50), .1)
	var k := func(x: float) -> String: return ("%.1f" % x).replace(".", ",")
	if v >= 3 and t >= .5 and float(a.t50) < 59.0: return "Damit fährst du %d km/h schneller und bist %s Sekunden früher auf 50." % [v, k.call(t)]
	if v >= 2: return "Damit fährst du %d km/h schneller." % v
	if t >= .3 and float(a.t50) < 59.0: return "Damit bist du %s Sekunden früher auf 50." % k.call(t)
	if w >= .5: return "Damit stehst du aus 50 km/h %s m früher." % k.call(w)
	return ""
const RAT_PLAETZE := ["drossel", "zylinder", "auspuff", "vergaser", "kruemmer", "luftfilter", "bremsen", "reifen", "kettenrad", "variomatik", "gewichte", "gegenfeder", "zuendung"]
## "Als Naechstes sinnvoll": {teil, satz, art = "einbauen"|"kaufen"|"sparen"} oder {}. Reine Rechnung ohne Knoten, laeuft im Nebenfaden (garage.gd): besitz = {id: true}, da = {id: Stueck}
static func vorschlag(cfg: Dictionary, besitz: Dictionary, da: Dictionary, geld: int, rabatt := 0.0, stopp := {}) -> Dictionary:
	var hab := func(i: String) -> bool: return besitz.has(i)
	var bike := str(cfg.bike); var a := Dyno.stats(cfg); var best := {}; var wert := 0.0; var spar := {}; var swert := 0.0; var eng := gedrosselt(cfg)
	for s: String in RAT_PLAETZE:
		if eng and s in LEISTUNG and s != "drossel": continue
		for id: String in karten(s, bike):
			if stopp.get("aus", false): return {}
			if drin(cfg, s) == id or (id == serienteil(s, bike)) or not braucht(cfg, id, hab).is_empty(): continue
			var eigen: bool = besitz.has(id); var pr := roundi(float(teil(id).get("price", 0)) * (1.0 - rabatt)); if not eigen and int(da.get(id, 0)) <= 0: continue
			if not eigen and pr > geld * 3 + 200: continue
			var b := Dyno.stats(mit(cfg, kette(cfg, [id], hab))); var satz_ := gewinn_satz(a, b); if satz_ == "": continue
			# wie viel man merkt: 10 km/h = 1 s von 0 auf 50 = 2 m Bremsweg. Wer dabei woanders verliert, zaehlt weniger
			var g := (float(b.vmax) - float(a.vmax)) / 10.0 + clampf(float(a.t50) - float(b.t50), -4.0, 4.0) + clampf((float(a.bremsweg50) - float(b.bremsweg50)) / 2.0, -2.0, 2.0); if g <= .2: continue
			if recht(id, bike).stufe == "nie": g *= .55
			var w := g / (60.0 + (0.0 if eigen else float(pr)))
			if eigen or pr <= geld:
				if w > wert: wert = w; best = {teil = id, satz = satz_, art = "einbauen" if eigen else "kaufen"}
			elif w > swert: swert = w; spar = {teil = id, satz = "%s Dafür fehlen dir noch %d €." % [satz_, pr - geld], art = "sparen"}
	return best if not best.is_empty() else spar

# ------------------------------------------------------------------------------------------------ Anbauen
static func hat(eco: Node, bike: String) -> Callable: return func(id: String) -> bool: return eco != null and eco.besitzt(id, bike)
## Bezahlen und anbauen. ids schon mit kette() ergaenzt oder nicht: Pflichtteile kommen von selbst dazu
static func montiere(eco: Node, bike: String, ids: Array, text := "", rabatt := 0.0) -> Dictionary:
	var c: Dictionary = Game.state.get("bikes", {}).get(bike, {}); if c.is_empty() or eco == null: return {ok = false, grund = "Das Moped gehört dir nicht.", fehlt = 0, preis = 0}
	if not c.has("parts"): c.parts = {}
	var h := hat(eco, bike); var l := kette(c, ids.filter(func(i: String) -> bool: return not teil(i).is_empty() and i in passende(teil(i).slot, bike)), h); var k := kosten(l, h, rabatt); var geld := int(Game.state.money)
	if l.is_empty(): return {ok = false, grund = "Das ist schon dran.", fehlt = 0, preis = 0}
	if geld < k: return {ok = false, grund = "Dir fehlen %d €." % (k - geld), fehlt = k - geld, preis = k}
	if not Game.state.has("owned"): Game.state.owned = {}
	if not Game.state.owned.has(bike): Game.state.owned[bike] = {}
	var regal: Dictionary = Game.state.owned[bike]; var gekauft := l.filter(func(i: String) -> bool: return not h.call(i))
	if k > 0 and not eco.bezahle(k, text if text != "" else str(teil(l[-1]).name), "teile"): return {ok = false, grund = "Dir fehlt Geld.", fehlt = 1, preis = k}
	for i: String in gekauft: if teil(i).slot != "ritzel": regal[i] = true
	for i: String in l:
		var s := str(teil(i).slot); var alt := drin(c, s); if alt != "" and s != "ritzel" and not eco.ist_serie(alt, bike) and not eco.gratis(alt, bike): regal[alt] = true          # ausgebaut = liegt im Regal
		c.parts[s] = i
	if l.any(func(i: String) -> bool: return teil(i).slot in LEISTUNG and teil(i).slot != "ritzel"): abstimmen(c)
	eco._abhaengige(bike); eco._melde(bike); return {ok = true, grund = "", fehlt = 0, preis = k, teile = l}
## Motor passt sich selbst an: Duese und Zuendung zurueck auf "passt genau"
static func abstimmen(c: Dictionary) -> void:
	if c.get("setup") is Dictionary: (c.setup as Dictionary).erase("duese"); (c.setup as Dictionary).erase("zuendung")
static func abgestimmt(c: Dictionary) -> bool:
	if not c.get("setup") is Dictionary: return true
	for k: String in Motor.SETUP: if absf(float((c.setup as Dictionary).get(k, Motor.SETUP[k][2])) - float(Motor.SETUP[k][2])) > .001: return false
	return true

# ------------------------------------------------------------------------------------------------ Kleinteile
static func klein(cfg: Dictionary) -> Array: return KLEIN.filter(func(s: String) -> bool: return ohne(s, str(cfg.bike)) != "")
static func klein_ab(eco: Node, bike: String, slots: Array = KLEIN) -> bool:
	var c: Dictionary = Game.state.bikes[bike]; var l := []; if not c.get("ab") is Dictionary: c.ab = {}
	for s: String in slots: if abnehmbar(c, s): c.ab[s] = drin(c, s); l.append(ohne(s, bike))
	return montiere(eco, bike, l).ok
static func klein_dran(eco: Node, bike: String, slots: Array = KLEIN) -> bool:
	var c: Dictionary = Game.state.bikes[bike]; var l := []; var ab: Dictionary = c.ab if c.get("ab") is Dictionary else {}
	for s: String in slots:
		if ohne(s, bike) == "" or drin(c, s) != ohne(s, bike): continue
		var alt := str(ab.get(s, "")); var st := serienteil(s, bike)
		if alt == "" or not alt in karten(s, bike) or not eco.besitzt(alt, bike): alt = st if st != ohne(s, bike) else ""
		if alt != "": l.append(alt)
	return montiere(eco, bike, l).ok

# ------------------------------------------------------------------------------------------------ Fuer Profis
## Uebersetzung in hoechstens fuenf Stufen: [[id, Text]], kurz -> lang. Das eingebaute Ritzel ist immer dabei
static func uebersetze(eco: Node, bike: String, id: String) -> bool: return montiere(eco, bike, [id]).ok
static func _zaehne(i: String) -> float: return float((teil(i).get("mods", {}) as Dictionary).get("ritzel", 0.0))
static func uebersetzungen(bike: String, cfg: Dictionary) -> Array:
	var l := karten("ritzel", bike); if l.size() < 2: return []
	l.sort_custom(func(a: String, b: String) -> bool: return _zaehne(a) < _zaehne(b))
	var s := serienteil("ritzel", bike); var da := drin(cfg, "ritzel")
	while l.size() > 5:
		var weg := ""
		for i: String in l: if i != s and i != da and i != l[0] and i != l[-1] and (weg == "" or absi(l.find(i) - l.find(s)) < absi(l.find(weg) - l.find(s))): weg = i
		if weg == "": break
		l.erase(weg)
	var m := l.find(s); var kurz := ["Kürzer", "Ganz kurz"]; var lang := ["Länger", "Lang", "Ganz lang", "Riesig"]
	return range(l.size()).map(func(i: int) -> Array: return [l[i], "Normal" if i == m else (kurz[mini(m - i - 1, 1)] if i < m else lang[mini(i - m - 1, 3)])])
