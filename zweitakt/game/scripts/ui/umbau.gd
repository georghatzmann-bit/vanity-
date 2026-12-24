extends RefCounted
## UMBAU: alles, was die Werkstatt ueber Teile wissen muss, ohne Oberflaeche. Reine Rechnung, headless pruefbar (dev/test_ui2.gd).
##   gruppen(bike)                     Gruppen in Alltagssprache: [{id, name, symbol, text, slots}] (nur, was es fuer dieses Moped gibt; unbekannte Slots landen ueber ihre Katalog-Gruppe)
##   karten(slot, bike)                Teile zum Anzeigen: Serie zuerst, dann nach Preis. "Ohne ..." ist nie eine Karte, sondern der Knopf "Abbauen"
##   ohne(slot, bike)                  id des "Ohne"-Teils oder ""             satz(id)   ein Satz, was es bringt
##   kette(cfg, ids, hab)              ids samt allem, was Pflicht dazu ist, in Einbau-Reihenfolge. hab(id) -> bool: gehoert dir (Eigenes wird zuerst genommen)
##   passt_dazu(cfg, id, hab)          Teile, die gut dazu passen (gerechnet, nicht Pflicht)
##   mit(cfg, ids)                     Umbau durchspielen; was dadurch keine Grundlage mehr hat, geht auf Serie       faellt(cfg, ids)   genau diese Teile
##   montiere(eco, bike, ids, text, rabatt) -> {ok, grund, fehlt, preis}   bezahlen und alles auf einmal anbauen
##   pakete(bike) · paket(bike, art)   fertige Zusammenstellungen: serie, schneller, wheelie, vollgas
##   klein_ab(eco, bike) · klein_dran(eco, bike) · klein(cfg)              Blinker, Spiegel, Kennzeichen, Gepaecktraeger
##   uebersetze(eco, bike, ritzel)     kostet nichts: die Zahnraeder liegen in jeder Werkstatt
##   uebersetzungen(bike, cfg) · abgestimmt(cfg)                           "Fuer Profis"
const Motor := preload("res://scripts/bike/engine.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Zul := preload("res://scripts/law/zulassung.gd")

const GRUPPEN := [
	{id = "motor", name = "Motor", symbol = "motor", text = "Mehr Kraft, mehr Tempo", slots = ["zylinder", "extra"]},
	{id = "auspuff", name = "Auspuff", symbol = "auspuff", text = "Klang und Schub", slots = ["auspuff", "kruemmer"]},
	{id = "vergaser", name = "Vergaser", symbol = "vergaser", text = "Mehr Luft und Benzin", slots = ["vergaser", "luftfilter"]},
	{id = "getriebe", name = "Getriebe", symbol = "getriebe", text = "Gänge und Kupplung", slots = ["getriebe", "kupplung"]},
	{id = "raeder", name = "Räder & Bremsen", symbol = "reifen", text = "Halt und Bremsen", slots = ["reifen", "bremsen", "felgen"]},
	{id = "fahrwerk", name = "Fahrwerk", symbol = "daempfer", text = "Federung vorn und hinten", slots = ["gabel", "daempfer"]},
	{id = "aussehen", name = "Aussehen", symbol = "lenker", text = "Lenker, Sitz, Licht, Hupe", slots = ["lenker", "sitzbank", "verkleidung", "scheinwerfer", "unterlicht", "hupe", "kotfluegel", "spiegel", "blinker", "ruecklicht", "kennzeichen", "gepaeck", "spoiler", "buegel", "deko", "tacho", "griffe", "fussrasten"]},
	{id = "lack", name = "Lack", symbol = "pinsel", text = "Farbe, Muster, Schild", slots = ["design"]},
	{id = "profi", name = "Für Profis", symbol = "regler", text = "Musst du nicht anfassen", slots = ["zuendung", "kurbelwelle", "kolben", "kopf", "gehaeuse", "membran", "kerze", "primaer", "kette", "ritzel"]},
]
## neue Slots (z. B. vom Elektro-Moped): Katalog-Gruppe -> Gruppe hier
const SONST := {"Motor": "motor", "Gemisch & Auspuff": "vergaser", "Antrieb": "getriebe", "Fahrwerk": "fahrwerk", "Haltung & Cockpit": "aussehen", "Licht & Hupe": "aussehen", "Anbau & Look": "aussehen", "Wahnsinn": "motor"}
const HILFE := {
	zylinder = "Das Herz vom Moped. Größer heißt mehr Kraft.", extra = "Nitro, Turbo, Rakete. Du brauchst es nicht. Es macht nur Spaß.", auspuff = "Macht den Klang und schiebt kräftig mit.", kruemmer = "Das Rohr zwischen Motor und Auspuff.",
	vergaser = "Mischt Luft und Benzin. Muss zum Zylinder passen.", luftfilter = "Hier holt der Motor Luft.", getriebe = "Wie viele Gänge du hast und wie lang sie sind.", kupplung = "Bringt die Kraft vom Motor ans Rad.",
	reifen = "Wie gut du an der Straße klebst.", bremsen = "Wie schnell du wieder stehst.", felgen = "Schönere und leichtere Räder.", gabel = "Federung vorn.", daempfer = "Federung hinten.",
	lenker = "Wie du sitzt und lenkst.", sitzbank = "Bequem oder sportlich.", verkleidung = "Weniger Wind, mehr Rennmaschine.", scheinwerfer = "Damit du nachts etwas siehst.", unterlicht = "Buntes Licht unter dem Moped.", hupe = "Leise ist anders.", kotfluegel = "Über den Rädern.",
	spiegel = "Einer muss dran sein, sonst meckert die Streife.", blinker = "Dürfen auch ab.", ruecklicht = "Ohne sieht dich hinten keiner.", kennzeichen = "Ohne darfst du nicht auf die Straße.", gepaeck = "Für deine Lieferungen.", spoiler = "Sieht schnell aus.", buegel = "Schützt das Moped beim Umfallen.", deko = "Kleiner Schmuck.", tacho = "Zeigt dir, wie schnell du bist.", griffe = "Für die Hände.", fussrasten = "Für die Füße.", design = "Ein Muster über dem Lack.",
	drossel = "Bestimmt, wie schnell es fahren darf. Davon hängt auch das Kennzeichen ab.", akku = "Hier steckt der Strom. Größer heißt weiter fahren.", kettenrad = "Das große Zahnrad hinten. Größer: mehr Kraft. Kleiner: mehr Tempo.",
	zuendung = "Zündet das Benzin. Eine bessere lässt den Motor höher drehen.", kurbelwelle = "Dreht sich im Motor. Dicke Zylinder brauchen eine starke.", kolben = "Geht im Zylinder auf und ab.", kopf = "Sitzt oben auf dem Zylinder.", gehaeuse = "Der Block um den Motor.", membran = "Eine Klappe vor dem Motor. Hilft beim Losfahren.", kerze = "Macht den Funken.", primaer = "Erstes Zahnrad nach dem Motor.", kette = "Zieht das Hinterrad.", ritzel = "Kleines Zahnrad vorn an der Kette.",
}
const SATZ := {
	zyl_stock = "So kam er aus dem Werk. Hält ewig.", zyl_alt = "So kam er aus dem Werk. Hält ewig.", zyl_50s = "Etwas mehr Kraft, dreht freier.", zyl_60 = "Mehr Kraft in jedem Gang.", zyl_63 = "Viel Kraft von unten. Gut am Berg.", zyl_50r = "Unten müde, oben schreit er.", zyl_70 = "Der Klassiker: überall richtig Druck.", zyl_77 = "Schiebt von ganz unten. Gut für Wheelies.", zyl_70r = "Dreht hoch hinaus, viel Spitze.", zyl_90 = "Brutaler Schub, das Vorderrad wird leicht.", zyl_110 = "Kraft ohne Ende, steigt in jedem Gang.", zyl_125 = "Rennmotor. Halt dich gut fest.", zyl_125gp = "Unten brav, oben ein Düsenjäger.",
	ext_sprung = "Extra-Taste drücken: Das Moped hüpft.", ext_nitro = "Extra-Taste drücken: kurz viel mehr Kraft.", ext_turbo = "Pfeift, wartet kurz, schiebt wie verrückt.", ext_nitro2 = "Doppelt so viel Schub auf Knopfdruck.", ext_turbo2 = "Erst nichts, dann eine Wand aus Kraft.", ext_rakete = "Ein echter Raketenmotor. Völlig verrückt.", ext_duese = "Eine kleine Turbine. Schiebt lange und laut.",
	aus_stock = "Leise und brav. Ab Werk.", aus_stock_e = "Leise und liegt schön hoch. Ab Werk.", aus_leer = "Sieht brav aus, klingt aber laut.", aus_sport = "Lauter, etwas mehr Kraft überall.", aus_kurz = "Kurz und richtig laut.", aus_hoch = "Liegt hoch, gut für Feldwege.", aus_reso = "Lauter, viel mehr Spitze. Unten etwas müde.", aus_dreh = "Mehr Kraft von unten. Gut für Wheelies.", aus_flammen = "Gas weg, und hinten kommt Feuer raus.", aus_reso2 = "Oben noch mehr Druck. Unten schläft er.", aus_hochreso = "Hochgelegt, kräftig in der Mitte.", aus_titan = "Sehr leicht, sehr laut, sehr schnell.", aus_doppel = "Zwei Töpfe, viel Kraft, viel Lärm.", aus_gp = "Nur für Rennmotoren. Dann aber richtig.",
	krm_stock = "Ab Werk. Passt zum kleinen Motor.", krm_28k = "Etwas mehr Spitze für kleine Motoren.", krm_32 = "Mehr Platz fürs Abgas. Gut ab 60 Kubik.", krm_32l = "Mehr Kraft von unten. Gut ab 60 Kubik.", krm_band32 = "Hält das Abgas heiß. Etwas mehr Kraft.", krm_36 = "Mehr Spitze. Gut ab 90 Kubik.", krm_36l = "Mehr Kraft von unten. Gut ab 90 Kubik.", krm_band36 = "Mehr Spitze für große Motoren.", krm_ti34 = "Leicht und bunt. Passt fast immer.", krm_ti40 = "Riesig. Nur für den 125er.",
	ver_stock = "Sparsam. Passt zum kleinen Motor.", ver_19 = "Etwas mehr Luft. Gut für 60 und 70 Kubik.", ver_21 = "Viel Luft. Gut für 70 und 90 Kubik.", ver_21m = "Reagiert sofort auf dein Gas.", ver_24 = "Für starke Motoren ab 90 Kubik.", ver_26 = "Sehr scharf. Braucht einen großen Motor.", ver_28 = "Für Rennmotoren ab 90 Kubik.", ver_32 = "Der größte. Nur für 110 Kubik und mehr.",
	luf_stock = "Leise und sauber. Ab Werk.", luf_sport = "Der Motor atmet freier und klingt kerniger.", luf_schaum = "Gut für staubige Feldwege.", luf_race = "Volle Luft und laut. Wird etwas heißer.", luf_box = "Holt kühle Luft. Klingt tief und böse.",
	get_3 = "Drei Gänge. Ab Werk.", get_4 = "Vier Gänge. Ab Werk.", get_4n = "Ein Gang mehr für den alten Motor.", get_4k = "Kurze Gänge: schneller weg, mehr Wheelie.", get_4l = "Lange Gänge: mehr Spitze, ruhiger Motor.", get_5 = "Ein Gang mehr. Der Motor bleibt immer wach.", get_5w = "Schnell weg und viel Spitze.", get_5r = "Schaltet ohne Kuppeln. Viel Spitze.", get_6 = "Sechs Gänge für Rennmotoren.",
	kup_3 = "Reicht für den kleinen Motor.", kup_stock = "Leicht zu ziehen. Reicht für kleine Motoren.", kup_4 = "Packt fester zu. Gut bis 70 Kubik.", kup_fein = "Greift sanft und hält trotzdem viel.", kup_5 = "Viel Biss. Gut für starke Motoren und Wheelies.", kup_renn = "Hält jede Leistung.", kup_carbon = "Ganz leicht. Hält sogar Turbo und Nitro.",
	rei_stock = "Für die Straße. Ab Werk.", rei_werk = "Für Straße und Feldweg. Ab Werk.", rei_strasse = "Für die Straße. Leise und sicher.", rei_drift = "Rutscht schön. Gut zum Driften.", rei_spar = "Rollt leicht. Etwas mehr Spitze.", rei_enduro = "Gut auf Feldwegen und Wiese.", rei_sport = "Klebt richtig. Super in Kurven.", rei_regen = "Bester Halt, wenn es nass ist.", rei_cross = "Für Matsch und Wiese. Auf der Straße wackelig.", rei_semi = "Sehr viel Halt auf trockener Straße.", rei_slick = "Mehr Halt geht nicht. Bei Regen gefährlich.",
	fel_stock = "Chrom mit Speichen. Ab Werk.", fel_schwarz = "Sieht böse aus. Fährt sich gleich.", fel_alu = "Leichter und moderner.", fel_gold = "Gold und ganz leicht. Der Hingucker.",
	gab_stock = "Weich und bequem. Ab Werk.", gab_prog = "Schlägt nicht mehr so leicht durch.", gab_tief = "Vorn tiefer. Sieht schnell aus.", gab_sport = "Straffer. Mehr Ruhe in Kurven.", gab_cross = "Viel Federweg für Sprünge.", gab_usd = "Wie an der Rennmaschine. Sehr ruhig.", gab_schwinge = "Weich und bequem. Ab Werk.", gab_sfeder = "Taucht beim Bremsen nicht mehr so ein.", gab_ssport = "Straffer. Mehr Ruhe in Kurven.", gab_sgas = "Das Beste für vorn. Sehr ruhig.",
	dae_stock = "Weich und bequem. Ab Werk.", dae_tief = "Hinten tiefer. Sieht schnell aus.", dae_sport = "Straffer. Mehr Ruhe in Kurven.", dae_offroad = "Lang und weich. Gut für Sprünge.", dae_luft = "Hinten hoch oder tief, wie du willst.", dae_gas = "Das Beste für hinten. Sehr ruhig.",
	bre_stock = "Bremst gemütlich. Ab Werk.", bre_renn = "Bremst spürbar besser.", bre_duplex = "Vorn doppelt so kräftig.", bre_scheibe = "Starke Bremse vorn. Gut ab 70 Kubik.", bre_race = "Steht sofort. Für schnelle Mopeds.",
	kol_stock = "Ab Werk. Reicht für den kleinen Motor.", kol_sport = "Etwas leichter, dreht williger.", kol_teflon = "Schützt den Motor, wenn er heiß wird.", kol_einring = "Weniger Reibung, mehr Spitze.", kol_schmiede = "Hält Hitze aus und holt das Letzte raus.",
	kw_stock = "Ab Werk. Reicht bis 70 Kubik.", kw_fein = "Läuft ruhiger und dreht höher.", kw_verst = "Hält auch starke Motoren aus.", kw_lang = "Mehr Kraft von unten, weniger Spitze.", kw_voll = "Mehr Spitze für schnelle Motoren.", kw_renn = "Hält alles aus und dreht wie verrückt.",
	kpf_stock = "Ab Werk. Regt sich nie auf.", kpf_plan = "Billig und etwas mehr Kraft. Wird wärmer.", kpf_kuehl = "Hält den Motor kühl.", kpf_sport = "Mehr Kraft in jedem Gang.", kpf_renn = "Viel Kraft von unten. Wird warm.",
	geh_stock = "Ab Werk.", geh_ueber = "Der Motor atmet besser. Mehr Spitze.", geh_weit = "Platz für dicke Zylinder. Viel Spitze.", geh_cnc = "Das Beste, was es für den Motor gibt.",
	zue_stock = "Ab Werk. Bei hoher Drehzahl ist Schluss.", zue_elek = "Der Motor dreht etwas höher.", zue_vape = "Starker Funke, dreht viel höher. Helles Licht.", zue_licht = "Ganz helles Licht, ruhiger Motor.", zue_race = "Holt aus dem Motor alles raus.",
	krz_stock = "Ab Werk.", krz_iridium = "Ein kleines bisschen mehr Kraft.", krz_kalt = "Hilft, wenn der Motor zu heiß wird.", krz_race = "Bleibt kühl und zündet kräftig.",
	pri_stock = "Ab Werk.", pri_kurz = "Schneller weg, weniger Spitze.", pri_lang = "Mehr Spitze für starke Motoren.", pri_gerade = "Heult wie ein Rennwagen. Mehr Spitze.",
	ket_stock = "Ab Werk. Reicht bis 70 Kubik.", ket_verst = "Hält mehr aus.", ket_oring = "Hält sehr viel aus und braucht kein Fett.", ket_race = "Läuft leicht. Etwas mehr Kraft am Rad.",
	mem_gfk = "Mehr Kraft beim Losfahren.", mem_carbon = "Mehr Kraft in der Mitte.", mem_doppel = "Atmet wie ein Rennpferd. Viel mehr Kraft.",
}
## Aendern den Motor: danach stimmt er sich selbst neu ab
const LEISTUNG := ["zylinder", "kolben", "kurbelwelle", "kopf", "gehaeuse", "zuendung", "kerze", "vergaser", "membran", "luftfilter", "kruemmer", "auspuff", "kupplung", "primaer", "getriebe", "ritzel", "kette", "extra"]
const FAHREN := ["reifen", "felgen", "gabel", "daempfer", "bremsen"]
const KLEIN := ["blinker", "spiegel", "kennzeichen", "gepaeck"]
const PAKETE := {
	serie = ["Serie", "stern_leer", "Wie ab Werk. Damit darfst du überall fahren."],
	schneller = ["Schneller", "tempo", "Spürbar mehr Kraft in jedem Gang."],
	wheelie = ["Wheelie-Maschine", "wheelie", "Viel Kraft von unten. Das Vorderrad kommt hoch."],
	vollgas = ["Vollgas", "feuerwehr", "Alles rein, was geht. Nur für schnelle Hände."],
}
## je Slot der Wunsch, von links nach rechts; genommen wird das erste, das an dieses Moped passt ("" = dann lieber nichts)
const WUNSCH := {
	schneller = {zylinder = ["zyl_60"], vergaser = ["ver_19"], kruemmer = ["krm_32"], auspuff = ["aus_sport", "bt_aus_renn"], luftfilter = ["luf_sport"], zuendung = ["zue_elek"], kupplung = ["kup_4"], ritzel = ["rit_16", "rit_r19"], getriebe = ["get_4n", ""], drossel = ["er_dro_80", "bt_dro_offen"], kettenrad = [""], akku = [""]},
	wheelie = {zylinder = ["zyl_77"], kurbelwelle = ["kw_verst"], vergaser = ["ver_21"], kruemmer = ["krm_32l"], auspuff = ["aus_dreh"], luftfilter = ["luf_sport"], zuendung = ["zue_vape"], kupplung = ["kup_5"], getriebe = ["get_4k"], ritzel = ["rit_14", "rit_r16", "bt_rit_11"], drossel = ["er_dro_offen", "bt_dro_offen"], kettenrad = ["er_kra_62"], akku = [""], kette = ["ket_verst"], kopf = ["kpf_sport"], membran = ["mem_gfk"], bremsen = ["bre_renn"]},
	vollgas = {zylinder = ["zyl_125", "zyl_90", "zyl_70r"], kurbelwelle = ["kw_renn"], gehaeuse = ["geh_weit"], zuendung = ["zue_race"], vergaser = ["ver_32", "ver_28", "ver_24"], kruemmer = ["krm_ti40", "krm_36"], auspuff = ["aus_gp", "aus_doppel", "aus_titan"], luftfilter = ["luf_box"], kupplung = ["kup_renn"], getriebe = ["get_6", "get_5r"], ritzel = ["rit_18", "rit_r21"], drossel = ["er_dro_offen", "bt_dro_offen"], kettenrad = ["er_kra_48"], kette = ["ket_race"], kolben = ["kol_schmiede"], kopf = ["kpf_kuehl"], kerze = ["krz_race"], bremsen = ["bre_race"], reifen = ["rei_semi"], gabel = ["gab_sport", "gab_ssport"], daempfer = ["dae_sport"]},
}
## Mopeds mit eigenen Teilen: Stufe des Teils statt fester Name
const STUFE := {schneller = 1, wheelie = 3, vollgas = 6}

static var _pass := {}; static var _pak := {}; static var _rat := {}

static func teil(id: String) -> Dictionary: return Motor.part(id)
static func bike_daten(bike: String) -> Dictionary: return Game.catalog.get("bikes", {}).get(bike, {})
static func serienteil(slot: String, bike: String) -> String: return str((bike_daten(bike).get("stock", {}) as Dictionary).get(slot, ""))
static func drin(cfg: Dictionary, slot: String) -> String: return str((cfg.get("parts", {}) as Dictionary).get(slot, serienteil(slot, str(cfg.get("bike", "")))))
static func slot_name(slot: String) -> String:
	for s: Dictionary in Game.catalog.get("slots", []): if s.id == slot: return str(s.name)
	return slot.capitalize()

## Alles, was an dieses Moped passt: Serie zuerst, dann nach Preis
static func passende(slot: String, bike: String) -> Array:
	var k := slot + "|" + bike; if _pass.has(k): return _pass[k]
	var s := serienteil(slot, bike); var l := []
	for p: Dictionary in Game.catalog.get("parts", []):
		if p.slot != slot: continue
		var f: Array = p.get("fits", []); if (f.is_empty() or bike in f) or p.id == s: l.append(p)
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
	return not GRUPPEN.any(func(g: Dictionary) -> bool: return slot in g.slots)                                    # unbekannte Slots zeigen immer Balken
static func gruppen(bike: String) -> Array:
	var o := []; var bekannt := {}
	for g: Dictionary in GRUPPEN: for s: String in g.slots: bekannt[s] = true
	for g: Dictionary in GRUPPEN:
		var l: Array = (g.slots as Array).duplicate(); for s: Dictionary in Game.catalog.get("slots", []): if not bekannt.has(s.id) and SONST.get(str(s.get("group", "")), "aussehen") == g.id: l.append(str(s.id))
		l = l.filter(func(s: String) -> bool: return karten(s, bike).size() > 1 or (ohne(s, bike) != "" and not karten(s, bike).is_empty()))
		if "drossel" in l: l.erase("drossel"); l.push_front("drossel")                                                 # der erste und billigste Schritt
		if not l.is_empty() or g.id == "lack": var q := g.duplicate(); q.slots = l; o.append(q)
	if not Game.elektrisch(bike): return o
	var kette_ := []; for g: Dictionary in o: if g.id == "profi": kette_ = g.slots                                # E Ride: kein Getriebe und nichts einzustellen, nur Kette und Kettenrad
	o = o.filter(func(g: Dictionary) -> bool: return g.id != "profi")
	for g: Dictionary in o:
		if g.id == "motor": g.text = "Tempo, Kraft und Akku"
		elif g.id == "getriebe": g.name = "Antrieb"; g.text = "Kettenrad und Kette"; g.slots = g.slots + kette_
	return o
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
	var g: Dictionary = (cfg.get("parts", {}) as Dictionary).duplicate(); g[p.slot] = id; var k := hash([cfg.bike, g, karten("zylinder", str(cfg.bike)).filter(hab).size()]); if _rat.has(k): return _rat[k].filter(func(i: String) -> bool: return drin(cfg, teil(i).slot) != i)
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
	for h: Array in [["kupplung", func(q: Dictionary) -> bool: return nm <= float(q.kupplung_nm) * .97], ["kurbelwelle", func(q: Dictionary) -> bool: return nm <= float(q.nm_welle) * 1.02], ["kette", func(q: Dictionary) -> bool: return nm * float(q.gaenge[0]) * float(q.end) <= float(q.kette_nm) * 1.05]]:
		if h[1].call(m): continue
		var wahl := karten(h[0], bike); wahl.sort_custom(func(a: String, b: String) -> bool: return (0.0 if hab.call(a) else float(teil(a).price)) < (0.0 if hab.call(b) else float(teil(b).price)))
		for i: String in wahl: if _fehlt(c, i).is_empty(): var d := c.duplicate(true); d.parts[h[0]] = i; if h[1].call(Motor.params(d)): o.append(i); c = d; break
	_rat[k] = o; if _rat.size() > 400: _rat.clear()
	return o

# ------------------------------------------------------------------------------------------------ Anbauen
static func hat(eco: Node, bike: String) -> Callable: return func(id: String) -> bool: return eco != null and eco.besitzt(id, bike)
## Bezahlen und alles auf einmal anbauen. ids schon mit kette() ergaenzt oder nicht: Pflichtteile kommen von selbst dazu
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

# ------------------------------------------------------------------------------------------------ Pakete
static func paket(bike: String, art: String) -> Array:
	var k := bike + "|" + art; if _pak.has(k): return _pak[k]
	var o := []; var alle := {}
	for s: Dictionary in Game.catalog.get("slots", []): alle[str(s.id)] = true
	if art == "serie":
		for s: String in alle: var st := serienteil(s, bike); if st != "": o.append(st)
	else:
		var w: Dictionary = WUNSCH[art]; var c := Game.stock_config(bike)
		for s: String in alle:
			var l := karten(s, bike); if l.size() < 2: continue
			var hit := ""
			for i: String in w.get(s, []): if i in l or i == "": hit = i if i != "" else "-"; break
			if hit == "-": continue
			if hit == "" and (w.has(s) or not GRUPPEN.any(func(g: Dictionary) -> bool: return s in g.slots)):                         # eigener Katalog dieses Mopeds: nach Stufe
				for i: String in l: if int(teil(i).get("level", 0)) <= int(STUFE[art]) and int(teil(i).get("level", 0)) > int(teil(hit).get("level", 0)): hit = i
			if hit != "" and hit != serienteil(s, bike): o.append(hit)
		o = kette(c, o, func(_i: String) -> bool: return false)
	if not o.is_empty(): _pak[k] = o
	return o
static func pakete(bike: String) -> Array: return PAKETE.keys().map(func(a: String) -> Dictionary: return {art = a, name = PAKETE[a][0], symbol = PAKETE[a][1], text = PAKETE[a][2], teile = paket(bike, a)})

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
