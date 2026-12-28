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
##   lohnt_nicht(cfg, id, a, b, rat, hab) · gewinn_satz(a, b) · vorschlag(...)   "Bringt dir jetzt nichts, weil ..." und "Als Naechstes sinnvoll" (ein Teil oder mehrere, die erst zusammen etwas bringen)
##   Alles in "Lohnt es sich?" rechnet mit dyno.gd und gehoert in den Nebenfaden. werte(cfg) merkt sich jede Rechnung. Pruefstand: dev/test_rat.gd
##   klein_ab(eco, bike) · klein_dran(eco, bike) · klein(cfg)              Blinker, Spiegel, Kennzeichen, Gepaecktraeger
##   uebersetze(eco, bike, ritzel)     kostet nichts: die Zahnraeder liegen in jeder Werkstatt
##   uebersetzungen(bike, cfg) · abgestimmt(cfg)                           "Fuer Profis"
const Motor := preload("res://scripts/bike/engine.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Satz := preload("res://scripts/bike/motorsatz.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const Wagen := preload("res://scripts/ui/umbau_auto.gd")                     ## Baugruppen und Woerter fuer das Auto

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
	zyl_stock = "So kam er aus dem Werk. Hält ewig.", zyl_alt = "So kam er aus dem Werk. Hält ewig.", zyl_50s = "Etwas mehr Kraft, dreht freier.", zyl_60 = "Mehr Kraft in jedem Gang.", zyl_60p = "Der kräftige 60er. Mit Sportauspuff richtig flott.", zyl_63 = "Viel mehr Kraft für den alten Motor.", zyl_75 = "Das Meiste, was der alte Motor kann.", zyl_85 = "Viel Kraft und hält im Alltag.", zyl_50r = "Unten schwach, oben stark.", zyl_70 = "Überall mehr Druck.", zyl_70r = "Dreht hoch, viel Spitze.", zyl_90 = "Viel Schub, das Vorderrad wird leicht.", zyl_90m = "Sehr viel Kraft mit Reso-Auspuff.", zyl_110 = "Sehr viel Kraft schon von unten.", zyl_125 = "Der größte für die Straße. Sehr stark.", zyl_125gp = "Rennmotor, ein Einzelstück. Hebt schon mit Gas.",
	ext_nitro = "Extra-Taste drücken: kurz viel mehr Kraft.", ext_turbo = "Pfeift, wartet kurz, schiebt dann stark.", ext_nitro2 = "Doppelt so viel Schub auf Knopfdruck.", ext_turbo2 = "Erst nichts, dann sehr viel auf einmal.",
	aus_stock = "Leise und brav. Ab Werk.", aus_stock_e = "Leise und liegt schön hoch. Ab Werk.", aus_leer = "Sieht brav aus, klingt aber laut.", aus_sport = "Lauter, etwas mehr Kraft überall.", aus_kurz = "Kurz und richtig laut.", aus_hoch = "Liegt hoch, gut für Feldwege.", aus_reso = "Lauter, viel mehr Spitze. Unten etwas müde.", aus_dreh = "Sieht aus wie Serie. Mehr Kraft von unten.", aus_flammen = "Gas weg, und hinten kommt Feuer raus.", aus_reso2 = "Oben noch mehr Druck, unten wenig.", aus_hochreso = "Hochgelegt, kräftig in der Mitte.", aus_titan = "Sehr leicht, sehr laut, sehr schnell.", aus_aoa4 = "Sieht aus wie Serie, geht aber besser.", aus_vabirne = "Edelstahl mit rotem Topf. Laut und schnell.", aus_doppel = "Für den großen Rennmotor. Sehr viel Druck ganz oben.", aus_gp = "Nur für Rennmotoren.",
	krm_stock = "Ab Werk. Passt zum kleinen Motor.", krm_28k = "Etwas mehr Spitze für kleine Motoren.", krm_32 = "Mehr Platz fürs Abgas. Gut ab 60 Kubik.", krm_32l = "Mehr Kraft von unten. Gut ab 60 Kubik.", krm_band32 = "Hält das Abgas heiß. Etwas mehr Kraft.", krm_36 = "Mehr Spitze. Gut ab 90 Kubik.", krm_36l = "Mehr Kraft von unten. Gut ab 90 Kubik.", krm_band36 = "Mehr Spitze für große Motoren.", krm_ti34 = "Leicht und bunt. Passt fast immer.", krm_ti40 = "Riesig. Nur für die Rennbirne am 130er.",
	ver_stock = "Sparsam. Passt zum kleinen Motor.", ver_19 = "Etwas mehr Luft. Gut für 60 und 70 Kubik.", ver_21 = "Viel Luft. Gut für 70 und 90 Kubik.", ver_21m = "Reagiert sofort auf dein Gas.", ver_24 = "Für starke Motoren ab 90 Kubik.", ver_26 = "Sehr scharf. Braucht einen großen Motor.", ver_28 = "Für Rennmotoren ab 90 Kubik.", ver_32 = "Der größte. Nur für 110 Kubik und mehr.",
	luf_stock = "Leise und sauber. Ab Werk.", luf_sport = "Etwas mehr Kraft, etwas lauter.", luf_schaum = "Gut für staubige Feldwege.", luf_race = "Volle Luft und laut. Wird etwas heißer.", luf_box = "Holt kühle Luft. Klingt tief.",
	get_3 = "Drei Gänge. Ab Werk.", get_4 = "Vier Gänge. Ab Werk.", get_4h = "Vier Gänge. Ab Werk.", get_4n = "Ein Gang mehr für den alten Motor.", get_4k = "Kurze Gänge: schneller weg, mehr Wheelie.", get_4l = "Lange Gänge: mehr Spitze, ruhiger Motor.", get_5 = "Ein Gang mehr. Weniger Loch beim Schalten.", get_5w = "Langer erster Gang. Für starke Motoren.", get_5r = "Hält starke Motoren aus. Viel Spitze.", get_6 = "Von Hand gebaut. Sechs Gänge für Rennmotoren.",
	kup_3 = "Reicht für den kleinen Motor.", kup_stock = "Leicht zu ziehen. Reicht für kleine Motoren.", kup_4 = "Packt fester zu. Gut bis 70 Kubik.", kup_fein = "Greift sanft und hält trotzdem viel.", kup_5 = "Viel Biss. Gut für starke Motoren und Wheelies.", kup_renn = "Hält jede Leistung.", kup_carbon = "Die stärkste Kupplung. Hält sogar Turbo und Nitro.",
	rei_stock = "Für die Straße. Ab Werk.", rei_werk = "Für Straße und Feldweg. Ab Werk.", rei_strasse = "Für die Straße. Leise und sicher.", rei_drift = "Rutscht schön. Gut zum Driften.", rei_spar = "Rollt leicht. Etwas mehr Spitze.", rei_enduro = "Gut auf Feldwegen und Wiese.", rei_sport = "Viel Halt in Kurven.", rei_weiss = "Weißer Ring wie früher. Profil für die Straße.", rei_regen = "Bester Halt, wenn es nass ist.", rei_cross = "Für Matsch und Wiese. Auf der Straße wackelig.", rei_semi = "Sehr viel Halt auf trockener Straße.", rei_slick = "Mehr Halt geht nicht. Bei Regen gefährlich.",
	fel_stock = "Chrom mit Speichen. Ab Werk.", fel_rot = "Rot von Felge bis Speiche.", fel_blau = "Blaues Alu. Leichter als Stahl.", fel_schwarz = "Schwarz. Fährt sich gleich.", fel_alu = "Leichter und moderner.", fel_gold = "Gold und ganz leicht.",
	gab_stock = "Weich und bequem. Ab Werk.", gab_prog = "Schlägt nicht mehr so leicht durch.", gab_tief = "Vorn tiefer. Sieht schnell aus.", gab_sport = "Straffer. Mehr Ruhe in Kurven.", gab_dlc = "Schwarz statt Chrom. Spricht feiner an.", gab_cross = "Viel Federweg für Sprünge.", gab_usd = "Wie an der Rennmaschine. Sehr ruhig.", gab_schwinge = "Weich und bequem. Ab Werk.", gab_sfeder = "Taucht beim Bremsen nicht mehr so ein.", gab_ssport = "Straffer. Mehr Ruhe in Kurven.", gab_sgas = "Das Beste für vorn. Sehr ruhig.",
	dae_stock = "Weich und bequem. Ab Werk.", dae_tief = "Hinten tiefer. Sieht schnell aus.", dae_sport = "Straffer. Mehr Ruhe in Kurven.", dae_offroad = "Lang und weich. Gut für Sprünge.", dae_luft = "Hinten hoch oder tief, wie du willst.", dae_gas = "Das Beste für hinten. Sehr ruhig.",
	bre_stock = "Bremst gemütlich. Ab Werk.", bre_renn = "Bremst spürbar besser.", bre_duplex = "Vorn doppelt so kräftig.", bre_scheibe = "Starke Bremse vorn. Gut ab 70 Kubik.", bre_race = "Steht sofort. Für schnelle Mopeds.", er_bre_stock = "Zwei Scheiben ab Werk. Packt schon gut zu.", er_bre_260 = "Größere Scheibe vorn. Bremst kürzer.", er_bre_vier = "Die stärkste Bremse für die E Ride.",
	bt_bre_stock = "Große Scheibe vorn. Ab Werk.", bt_bre_300 = "Größere Scheibe vorn. Bremst spürbar kürzer.", bt_bre_vier = "Zwei Finger reichen. Die stärkste für die Beta.",
	kol_stock = "Ab Werk. Reicht für den kleinen Motor.", kol_sport = "Etwas leichter, dreht williger.", kol_teflon = "Schützt den Motor, wenn er heiß wird.", kol_einring = "Weniger Reibung, mehr Spitze.", kol_schmiede = "Hält viel Hitze und hohe Drehzahl aus. Mehr PS gibt er nicht.",
	kw_stock = "Ab Werk. Reicht bis 70 Kubik.", kw_fein = "Läuft ruhiger und dreht höher.", kw_verst = "Hält auch starke Motoren aus.", kw_lang = "Mehr Kraft von unten, weniger Spitze.", kw_voll = "Mehr Spitze für schnelle Motoren.", kw_renn = "Hält alles aus und dreht sehr hoch.",
	kpf_stock = "Ab Werk. Hält ewig.", kpf_plan = "Billig und etwas mehr Kraft. Wird wärmer.", kpf_kuehl = "Hält den Motor kühl.", kpf_sport = "Mehr Kraft in jedem Gang.", kpf_gold = "Goldener Kopf. Mehr Kraft, wird kaum wärmer.", kpf_renn = "Viel Kraft von unten. Wird warm.",
	geh_stock = "Ab Werk.", geh_ueber = "Der Motor atmet besser. Mehr Spitze.", geh_weit = "Platz für dicke Zylinder. Viel Spitze.", geh_cnc = "Das Beste, was es für den Motor gibt.",
	zue_stock = "Ab Werk. Bei hoher Drehzahl ist Schluss.", zue_elek = "Der Motor dreht etwas höher.", zue_vape = "Starker Funke, dreht viel höher. Helles Licht.", zue_licht = "Ganz helles Licht, ruhiger Motor.", zue_race = "Für hohe Drehzahlen. Allein bringt sie kaum etwas.",
	krz_stock = "Ab Werk.", krz_iridium = "Hält fast doppelt so lange. Mehr PS gibt sie nicht.", krz_kalt = "Hilft, wenn der Motor zu heiß wird.", krz_race = "Bleibt kühl. Für starke Motoren.",
	pri_stock = "Ab Werk.", pri_kurz = "Schneller weg, weniger Spitze.", pri_lang = "Mehr Spitze für starke Motoren.", pri_gerade = "Laut. Mehr Spitze.",
	ket_stock = "Ab Werk. Reicht bis 70 Kubik.", ket_verst = "Hält mehr aus.", ket_oring = "Hält sehr viel aus und braucht kein Fett.", ket_race = "Läuft leicht. Etwas mehr Kraft am Rad.", ket_neo = "Bunte Kette. Läuft leicht, oft ölen.",
	mem_gfk = "Mehr Kraft beim Losfahren. Nur am Membran-Zylinder.", mem_carbon = "Mehr Kraft in der Mitte. Nur am Membran-Zylinder.", mem_doppel = "Kraft im ganzen Bereich. Nur am Membran-Zylinder.",
}
## Aendern den Motor: danach stimmt er sich selbst neu ab
const LEISTUNG := ["zylinder", "kolben", "kurbelwelle", "kopf", "gehaeuse", "zuendung", "kerze", "vergaser", "membran", "luftfilter", "kruemmer", "auspuff", "kupplung", "primaer", "getriebe", "ritzel", "kette", "extra", "akku", "controller", "motor", "kuehlung", "kettenrad", "variomatik", "gewichte", "gegenfeder", "riemen"]
## E Ride: haengen hintereinander, das schwaechste bestimmt die Kraft (engine.gd _strecke)
const STROM := {akku = "kw_akku", controller = "kw_ctrl", motor = "kw_motor"}
## Plaetze, die nur Aussehen, Klang oder Platz bringen: ohne Balken
const OHNE_WERTE := ["lenker", "sitzbank", "verkleidung", "scheinwerfer", "unterlicht", "hupe", "kotfluegel", "spiegel", "blinker", "ruecklicht", "kennzeichen", "gepaeck", "spoiler", "buegel", "deko", "tacho", "griffe", "fussrasten", "design", "motordeckel", "faltenbalg", "armaturen", "staender", "tankdeckel", "musik", "innen", "scheiben", "unterboden"]
const FAHREN := ["reifen", "felgen", "gabel", "daempfer", "bremsen", "stabi", "handbremse"]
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
## Kolben, Koepfe und Wellen gibt es in vielen Groessen (bike/motorsatz.gd). Ohne cfg kommt jede Sorte einmal, mit cfg in der Groesse, die der eingebaute Zylinder braucht
static func karten(slot: String, bike: String, cfg := {}) -> Array:
	var l := passende(slot, bike).filter(func(id: String) -> bool: return not id.ends_with("_ohne") and not Satz.ist_groesse(id)); if cfg.is_empty() or not slot in Satz.PLATZ.values(): return l
	var o := []; var da := drin(cfg, slot); var x := {bike = bike, parts = cfg.get("parts", {})}
	for id: String in l: var n: String = Satz.fuer(id, x); if (Satz.passt(n, x) or n == da) and not n in o: o.append(n)
	if da != "" and not da in o: o.push_front(da)
	return o
## Kann man das, was dran ist, einfach abnehmen?
static func abnehmbar(cfg: Dictionary, slot: String) -> bool: var o := ohne(slot, str(cfg.bike)); return o != "" and drin(cfg, slot) != o
static func ist_leistung(slot: String) -> bool:
	if slot in LEISTUNG or slot in FAHREN: return true
	return not slot in OHNE_WERTE                                                                              # was wir nicht kennen, zeigt lieber Balken
## Ein Satz zum Platz und sein Name, je nachdem ob Moped oder Auto
static func hilfe(slot: String, bike: String) -> String: var h := Wagen.hilfe(slot) if Fahrzeug.auto(bike) else ""; return h if h != "" else str(HILFE.get(slot, ""))
static func platz_name(slot: String, bike: String) -> String: var n := Wagen.name_(slot) if Fahrzeug.auto(bike) else ""; return n if n != "" else slot_name(slot)
static func gruppen(bike: String) -> Array:
	var o := []; var bekannt := {}; var liste: Array = Wagen.GRUPPEN if Fahrzeug.auto(bike) else GRUPPEN
	for g: Dictionary in GRUPPEN: for s: String in g.slots: bekannt[s] = true
	if liste != GRUPPEN: for g: Dictionary in liste: for s: String in g.slots: bekannt[s] = true
	for g: Dictionary in liste:
		var l: Array = (g.slots as Array).duplicate(); for s: Dictionary in Game.catalog.get("slots", []): if not bekannt.has(s.id) and SONST.get(str(s.get("group", "")), "aussehen") == g.id: l.append(str(s.id))
		l = l.filter(func(s: String) -> bool: return karten(s, bike).size() > 1 or s in Satz.PLATZ.values() and passende(s, bike).size() > 1 or (ohne(s, bike) != "" and not karten(s, bike).is_empty()))
		if not l.is_empty() or g.id == "lack": var q := g.duplicate(); q.slots = l; o.append(q)
	if liste != GRUPPEN: return o
	if not Game.elektrisch(bike): return o.filter(func(g: Dictionary) -> bool: return not (g.id == "akku" or g.id == "controller"))
	for g: Dictionary in o:
		if g.id == "motor": g.text = "Tempo und Kraft"
		elif g.id == "getriebe": g.text = "Kettenrad und Kette"
	return o.filter(func(g: Dictionary) -> bool: return g.id != "profi")                                           # E Ride: kein Vergaser, keine Zuendung, nichts einzustellen
static func satz(id: String) -> String:
	if SATZ.has(id): return SATZ[id]
	if Satz.ist_groesse(id) and SATZ.has(Satz.grund(id)) and not teil(Satz.grund(id)).get("groessen", {}).has("name"): return SATZ[Satz.grund(id)]
	var t := str(teil(id).get("desc", ""))
	for z: String in [". ", "! "]: var i := t.find(z); if i > 0: t = t.left(i + 1)
	return t
## Erlaubt? {stufe = frei|pflicht|nie, wort, kurz, satz}
static func recht(id: String, bike: String) -> Dictionary:
	var p := teil(id); var r: String = Zul.regel(p, bike_daten(bike).get("stock", {})); if id == serienteil(str(p.get("slot", "")), bike): r = "frei"
	return {stufe = r, wort = {frei = "Erlaubt", pflicht = "Erlaubt mit Eintragung", nie = "Nur privat"}.get(r, "Erlaubt"), kurz = {frei = "Erlaubt", pflicht = "Eintragen", nie = "Nur privat"}.get(r, "Erlaubt"), satz = str(p.get("warum", ""))}

# ------------------------------------------------------------------------------------------------ Was gehoert dazu?
static func _fehlt(c: Dictionary, id: String) -> Array: var s := str(teil(id).get("slot", "")); return Motor.missing(c, id).filter(func(q: Dictionary) -> bool: return q.slot != s)
## guenstigster Weg zu "mindestens so gut wie q": erst das eigene Regal (am liebsten dieselbe Sorte wie bisher), dann das verlangte Teil
static func _nimm(q: Dictionary, c: Dictionary, hab: Callable) -> String:
	var best := ""; var bike := str(c.bike); var bisher: String = Satz.grund(drin(c, q.slot))
	for id: String in passende(q.slot, bike):
		if q.has("nur") and not id in q.nur: continue
		var p := teil(id); if int(p.get("level", 0)) < int(q.get("level", 0)) or not hab.call(id) or (Satz._mass_von(p) != Satz._mass_von(q) and not p.get("passt_alle", false)): continue
		if Satz.grund(id) == bisher: return id
		if best == "" or int(p.level) < int(teil(best).level): best = id
	return best if best != "" else str(q.id)
static func _rein(c: Dictionary, id: String, o: Array, hab: Callable, tiefe: int) -> void:
	if tiefe < 6: for q: Dictionary in _fehlt(c, id): if not _fehlt(c, id).filter(func(x: Dictionary) -> bool: return x.id == q.id).is_empty(): _rein(c, _nimm(q, c, hab), o, hab, tiefe + 1)
	c.parts[teil(id).slot] = id; o.append(id)
## "Sport-Kolben" heisst immer: der, der zum Zylinder passt. Wer eine bestimmte andere Groesse will, bekommt den Zylinder dazu
static func _in_groesse(c: Dictionary, ids: Array, hab: Callable) -> Array:
	var z := {}; for id: String in ids: if teil(id).get("slot", "") == "zylinder": z = teil(id)
	var zf := z; if z.is_empty(): z = Satz.zylinder(c)
	var o := ids.map(func(id: String) -> String: return id if Satz.ist_groesse(id) else Satz.fuer(id, c, z))
	if zf.is_empty(): for id: String in o: if not Satz._passt(teil(id), z): var n := _zylinder_zu(id, str(c.bike), hab); if n != "": return [n] + o
	return o
static func _zylinder_zu(id: String, bike: String, hab: Callable) -> String:
	var best := ""; for i: String in passende("zylinder", bike): if Satz._passt(teil(id), teil(i)) and (best == "" or hab.call(i) and not hab.call(best)): best = i          # nach Preis sortiert: der erste ist der billigste
	return best
static func kette(cfg: Dictionary, ids: Array, hab: Callable) -> Array:
	var c := cfg.duplicate(true); var o := []; if not c.has("parts"): c.parts = {}
	ids = _in_groesse(c, ids, hab)
	for id: String in ids: c.parts[teil(id).slot] = id                                                             # was ohnehin mit drankommt, zaehlt schon
	for id: String in ids: _rein(c, id, o, hab, 0)
	for id: String in ids: if c.parts[teil(id).slot] == id and not _fehlt(c, id).is_empty(): _rein(c, id, o, hab, 0)          # ein spaeteres Teil der Liste war zu schwach fuer ein frueheres (Zylinder will die Renn-Kupplung): das staerkere bleibt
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
		var neu := false; var z: Dictionary = Satz.zylinder(c)
		for s: String in Satz.PLATZ.values(): if c.parts.has(s): var n: String = Satz.fuer(c.parts[s], c, z); if Satz._passt(teil(n), z): c.parts[s] = n          # gerechnet wird immer mit der passenden Groesse
		for q: Dictionary in Satz.zum_zylinder(c, z): c.parts[q.slot] = str(q.id)
		for s: String in (c.parts as Dictionary).keys():
			var id := str(c.parts[s]); var st := serienteil(s, str(c.bike)); if st == "" or st == id or Motor.missing(c, id).is_empty(): continue
			c.parts[s] = st; neu = true
		if not neu: break
	return c
static func faellt(cfg: Dictionary, ids: Array) -> Array:
	var c := mit(cfg, ids); var neu := ids.map(func(i: String) -> String: return str(teil(i).get("slot", ""))); var o := []
	for s: String in cfg.get("parts", {}): if not s in neu and str(c.parts.get(s, "")) != str(cfg.parts[s]): o.append(str(cfg.parts[s]))
	return o

static func _ps(c: Dictionary) -> float:                              ## wie Dyno.curve, aber grob gesucht und nur oben fein: ein Drittel der Zeit. Gemerkt wie werte()
	var k := _werte_schl([c.get("bike"), c.get("parts"), c.get("setup"), "ps"]); _werte_schloss.lock(); var da: Variant = _werte.get(k); _werte_schloss.unlock(); if da != null: return da
	var o := _ps_rechne(c); _werte_schloss.lock(); _werte[k] = o; _werte_schloss.unlock(); return o
static func _ps_rechne(c: Dictionary) -> float:
	var p := Motor.params(c); var ende := float(p.n_max) + 1.0; var von := 1500.0 if p.antrieb != "elektro" else 100.0; var n := von; var best := von; var x := 0.0
	while n <= ende:
		var q := Motor.full(p, n) * n; if q > x: x = q; best = n
		n += 400.0
	n = maxf(von, best - 300.0)
	while n <= minf(ende, best + 300.0): x = maxf(x, Motor.full(p, n) * n); n += 100.0
	return x * 0.10471976 / 735.5
## Dyno.stats mit Gedaechtnis: Rat und Tafel fragen dieselben Umbauten immer wieder. Aus beiden Nebenfaeden zugleich, darum mit Schloss
static var _werte := {}; static var _werte_schloss := Mutex.new()
static func _werte_schl(x: Array) -> int: return hash(x) << 31 ^ hash([x, 1])          ## hash() allein hat nur 32 Bit: bei tausenden Umbauten trifft sich da schon mal einer
static func werte(c: Dictionary) -> Dictionary:
	var k := _werte_schl([c.get("bike"), c.get("parts"), c.get("setup"), c.get("pannen")]); _werte_schloss.lock(); var da: Variant = _werte.get(k); _werte_schloss.unlock(); if da != null: return da
	var o := Dyno.stats(c); _werte_schloss.lock(); if _werte.size() > 6000: _werte.clear()
	_werte[k] = o; _werte_schloss.unlock(); return o
## Kupplung, Kurbelwelle, Kette: was es braucht, damit die Kraft nicht durchrutscht oder etwas bricht (das billigste, das reicht)
static func _haelt(c0: Dictionary, hab: Callable) -> Array:
	var c := c0; var bike := str(c.bike); var o := []; var m := Motor.params(c); var nm := float(werte(c).nm)
	for h: Array in [["kupplung", func(q: Dictionary) -> bool: return nm <= float(q.kupplung_nm) * .97], ["kurbelwelle", func(q: Dictionary) -> bool: return nm <= float(q.nm_welle) * 1.02], ["kette", func(q: Dictionary) -> bool: return q.antrieb == "vario" or nm * float(q.gaenge[0]) * float(q.end) <= float(q.kette_nm) * 1.05]]:
		if h[1].call(m): continue
		var wahl := karten(h[0], bike, c); wahl.sort_custom(func(a: String, b: String) -> bool: return (0.0 if hab.call(a) else float(teil(a).price)) < (0.0 if hab.call(b) else float(teil(b).price)))
		for i: String in wahl: if _fehlt(c, i).is_empty(): var d := c.duplicate(true); d.parts[h[0]] = i; if h[1].call(Motor.params(d)): o.append(i); c = d; break
	return o
## E Ride: so viel laesst dieses Teil durch (kW). Serie steht nicht im Teil, sondern im Moped
static func _kw(slot: String, id: String, bike: String) -> float: return float((teil(id).get("mods", {}) as Dictionary).get(STROM[slot], float((bike_daten(bike).get("base", {}) as Dictionary).get("kw", 25.0)) * (Motor.E_MOTOR if slot == "motor" else 1.0)))
## Das schwaechste Glied: Platz, der mehr Kraft gerade verhindert
static func engpass(cfg: Dictionary) -> String:
	var o := ""; var x := INF
	for s: String in STROM: var k := _kw(s, drin(cfg, s), str(cfg.bike)); if k < x: x = k; o = s
	return o
## Alle Verbindungen aus Akku, Controller und Motor (mit Pflichtteilen), die mehr koennen als jede billigere. fest = dieses Teil muss dabei sein
static func _strom(cfg: Dictionary, hab: Callable, fest := "") -> Array:
	var bike := str(cfg.bike); var wahl := {}; var alle := []; var w := {}                                     # w: je Teil einmal nachschlagen [kW, Preis samt Kuehlung und Antrieb, Volt, Nm, Wh, Controller-Stufe, die es verlangt]
	for s: String in STROM:
		wahl[s] = [fest] if fest != "" and str(teil(fest).slot) == s else karten(s, bike).filter(func(i: String) -> bool: return i == drin(cfg, s) or _kw(s, i, bike) >= _kw(s, drin(cfg, s), bike))
		for i: String in wahl[s]:
			var q := teil(i); var mo: Dictionary = q.get("mods", {}); var drauf := i == drin(cfg, s); var l := [] if drauf else kette(cfg, [i], hab).filter(func(x: String) -> bool: return x == i or not STROM.has(teil(x).slot)); var stufe := 0
			for n: String in q.get("needs", []): if teil(n).get("slot", "") == "controller": stufe = maxi(stufe, int(teil(n).level))
			w[i] = [_kw(s, i, bike), kosten(l, hab), float(mo.get("volt", 72.0)), float(mo.get("nm", 0.0)) if s == "controller" else float(mo.get("nm_x", 1.0)), float(mo.get("akku_wh", 3600.0)), stufe, int(q.get("level", 0))]
	for a: String in wahl.akku: for c: String in wahl.controller: for m: String in wahl.motor:
		var wa: Array = w[a]; var wc: Array = w[c]; var wm: Array = w[m]; if wa[5] > wc[6] or wm[5] > wc[6] or (a == drin(cfg, "akku") and c == drin(cfg, "controller") and m == drin(cfg, "motor")): continue
		alle.append([wa[1] + wc[1] + wm[1], minf(wa[0], minf(wc[0], wm[0])), wa[2], wc[3] * wm[3], wa[4], [c, a, m]])
	alle.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0]); var o := []
	for x: Array in alle: if not o.any(func(y: Array) -> bool: return y[1] >= x[1] and y[2] >= x[2] and y[3] >= x[3] and y[4] >= x[4]): o.append(x)
	return o.map(func(x: Array) -> Array: return kette(cfg, x[5].filter(func(i: String) -> bool: return drin(cfg, teil(i).slot) != i), hab)).filter(func(l: Array) -> bool: return not l.is_empty())
## Zu diesem Akku, Controller oder Motor der guenstigste Rest, mit dem man es wirklich merkt
static func _strom_dazu(cfg: Dictionary, id: String, hab: Callable) -> Array:
	var a := werte(cfg); var best := []; var wert := 0.0; var allein := kette(cfg, [id], hab); var g0 := nutzen(a, werte(mit(cfg, allein)))
	for l: Array in _strom(cfg, hab, id):
		var b := werte(mit(cfg, l)); var g := nutzen(a, b); var w := g / (60.0 + kosten(l, hab)); if g <= maxf(MERKBAR, g0 + MERKBAR) or w <= wert or _worte(a, b)[0].is_empty(): continue
		var o := werte(mit(cfg, l.filter(func(i: String) -> bool: return i != id))); if nutzen(o, b) < .2 or float(b.vmax) < float(o.vmax) + 2.0: continue          # ohne dieses Teil waere es genauso gut: dann liegt es an den anderen
		wert = w; best = l
	return best.filter(func(i: String) -> bool: return not i in allein)
## Gut dazu (nicht Pflicht): rechnet Vergaser, Kruemmer und Zuendung durch und schaut, ob Kupplung, Welle und Kette die Kraft aushalten
static func passt_dazu(cfg: Dictionary, id: String, hab: Callable) -> Array:
	var p := teil(id); if not str(p.get("slot", "")) in LEISTUNG or str(p.slot) in ["extra", "ritzel", "kette", "kupplung", "primaer", "getriebe", "kerze", "kuehlung", "kettenrad", "variomatik", "gewichte", "gegenfeder", "riemen"] or id == serienteil(str(p.slot), str(cfg.bike)): return []
	var g: Dictionary = (cfg.get("parts", {}) as Dictionary).duplicate(); var vor := drin(cfg, str(p.slot)); g[p.slot] = id; var eigen := 0; for s: String in ["zylinder", "vergaser", "kruemmer", "zuendung", "auspuff", "kupplung", "kurbelwelle", "akku", "controller", "motor", "kuehlung"]: eigen = eigen * 31 + karten(s, str(cfg.bike)).filter(hab).size()
	var k := hash([cfg.bike, g, vor, eigen]); _rat_schloss.lock(); var da_: Variant = _rat.get(k); _rat_schloss.unlock(); if da_ != null: return (da_ as Array).filter(func(i: String) -> bool: return drin(cfg, teil(i).slot) != i)
	if STROM.has(p.slot): var e := _strom_dazu(cfg, id, hab); _rat_schloss.lock(); _rat[k] = e; _rat_schloss.unlock(); return e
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
		for i: String in karten(s, bike, c):
			var q := teil(i); if i == drin(c, s) or not _fehlt(c, i).is_empty() or (float(q.price) > basis * .75 and not hab.call(i)): continue
			var d := c.duplicate(true); d.parts[s] = i; var w := _ps(d) / ps - 1.0 - (0.0 if hab.call(i) else float(q.price) / basis * .25) - (.03 if int(q.level) < da else 0.0)
			if w > bw: bw = w; best = i
		if best != "": o.append(best); c.parts[s] = best; ps = maxf(_ps(c), .1)
	o.append_array(_haelt(c, hab))
	_rat_schloss.lock(); if _rat.size() > 1200: _rat.clear()
	_rat[k] = o; _rat_schloss.unlock(); return o

# ------------------------------------------------------------------------------------------------ Lager: gekauft wird nur im Laden und nur, was heute da ist
## So viele Stueck stehen heute im Regal. 0 = nicht auf Lager. Haengt nur an Teil und Spieltag: In einer gemeinsamen Welt sieht jeder denselben Laden. Billiges ist immer da, Teures seltener
static func lager(id: String, tag := -1) -> int:
	var t := tag if tag >= 0 else Zul.tag(); var v: Variant = Game.state.get("lager"); return _lager(id, t, int((v.get("weg", {}) as Dictionary).get(id, 0)) if v is Dictionary and int(v.get("tag", -1)) == t else 0)
## Dasselbe ohne Blick in den Spielstand, fuer den Nebenfaden: {id: Stueck} fuer alles, was der Rat anschaut
static func lager_alles(bike: String, t: int, weg: Dictionary) -> Dictionary:
	var o := {}; for s: Dictionary in Game.catalog.get("slots", []): if not s.id in OHNE_WERTE: for id: String in passende(s.id, bike): o[id] = _lager(id, t, int(weg.get(id, 0)))
	return o
static func _lager(id: String, t: int, weg: int) -> int:
	var pr := float(teil(id).get("price", 0)); var r := absi(hash([id, t, "lager"]))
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
	Game.state.owned[bike][id] = true; load("res://scripts/bike/verschleiss.gd").vergiss(bike, id); _entnommen(id); Game.save(); return {ok = true, grund = "", fehlt = 0, preis = k}

# ------------------------------------------------------------------------------------------------ Lohnt es sich?
## Pflichtteile, die dir noch fehlen (die musst du erst selbst kaufen)
static func braucht(cfg: Dictionary, id: String, hab: Callable) -> Array: return kette(cfg, [id], hab).filter(func(i: String) -> bool: return i != id and not hab.call(i) and str(teil(i).slot) != "ritzel")
static func und(l: Array) -> String: return "" if l.is_empty() else str(l[0]) if l.size() == 1 else ", ".join(l.slice(0, -1)) + " und " + str(l[-1])
static func name_von(id: String) -> String: return str(teil(id).get("name", id))
static func name_kurz(id: String) -> String: return name_von(id).get_slice(",", 0)                              ## "X-9000-Controller, 50 kW" -> ohne Zahl, fuer Aufzaehlungen
static func gedrosselt(cfg: Dictionary) -> bool: var d := drin(cfg, "drossel"); return d != "" and not Game.elektrisch(str(cfg.bike)) and int(teil(d).get("level", 0)) == 0 and karten("drossel", str(cfg.bike)).size() > 1
## Wie viel man merkt: 10 km/h = 1 s von 0 auf 50 = 2 m Bremsweg = 30 km Reichweite (E Ride). Wer dabei woanders verliert, zaehlt weniger
const MERKBAR := .25
static func nutzen(a: Dictionary, b: Dictionary) -> float: return (float(b.vmax) - float(a.vmax)) / 10.0 + clampf(float(a.t50) - float(b.t50), -4.0, 4.0) + clampf((float(a.bremsweg50) - float(b.bremsweg50)) / 2.0, -2.0, 2.0) + ((float(b.reichweite) - float(a.reichweite)) / 60.0 if bool(b.get("elektro", false)) else 0.0)
static func _komma(x: float) -> String: return ("%.1f" % x).replace(".", ",")
## Was sich aendert, in Worten: [Gewinn, Verlust]. Nur, was man wirklich merkt
static func _worte(a: Dictionary, b: Dictionary) -> Array:
	var gut := []; var arm := []; var v := roundi(float(b.vmax) - float(a.vmax)); var t := snappedf(float(a.t50) - float(b.t50), .1); var w := snappedf(float(a.bremsweg50) - float(b.bremsweg50), .1); var r := roundi(float(b.reichweite) - float(a.reichweite)) if bool(b.get("elektro", false)) else 0
	if absi(v) >= 2: (gut if v > 0 else arm).append("%d km/h %s" % [absi(v), "schneller" if v > 0 else "langsamer"])
	if absf(t) >= .3 and minf(float(a.t50), float(b.t50)) < 59.0: (gut if t > 0.0 else arm).append("%s Sekunden %s auf 50" % [_komma(absf(t)), "früher" if t > 0.0 else "später"] if maxf(float(a.t50), float(b.t50)) < 59.0 else "endlich auf 50" if t > 0.0 else "kaum noch auf 50")
	if absf(w) >= .5: (gut if w > 0.0 else arm).append("%s m %s Bremsweg" % [_komma(absf(w)), "weniger" if w > 0.0 else "mehr"])
	if absi(r) >= 5: (gut if r > 0 else arm).append("%d km %s" % [absi(r), "weiter" if r > 0 else "weniger Reichweite"])
	return [gut, arm]
## Ein Satz, wenn der Kauf jetzt nichts bringt: {satz, teil}. teil = was dazu oder zuerst dran ist. Leer = lohnt sich. a, b = Werte jetzt und nachher (Dyno.stats, Pflichtteile schon dabei), rat = passt_dazu
static func lohnt_nicht(cfg: Dictionary, id: String, a: Dictionary, b: Dictionary, rat: Array, hab := Callable()) -> Dictionary:
	var s := str(teil(id).get("slot", "")); if not ist_leistung(s) or drin(cfg, s) == id or s == "ladegeraet": return {}
	if s in LEISTUNG and gedrosselt(cfg):
		var dr := karten("drossel", str(cfg.bike)).filter(func(i: String) -> bool: return int(teil(i).get("level", 0)) > 0)
		if not dr.is_empty(): return {satz = "Bringt dir jetzt nichts: Dein Moped ist noch gedrosselt.", teil = dr[0]}
	var x := _worte(a, b); var gut: Array = x[0]; var arm: Array = x[1]; var g := nutzen(a, b); var schlechter := "Allein macht es dein Moped %s." % arm[0] if not arm.is_empty() else ""
	if s == "drossel": return {} if arm.is_empty() else {satz = _arm_satz(arm[0]), teil = ""}
	if s == "extra" and arm.is_empty(): return {}                                                              # Nitro: wirkt auf Knopfdruck, nicht in den Balken
	if s == "auspuff" and arm.is_empty() and gut.is_empty() and rat.is_empty(): return {satz = "Schneller wirst du damit nicht. Er klingt nur anders und sieht anders aus.", teil = "", gut = true}
	if s == "bremsen": return {satz = "Bringt dir nichts: Deine jetzige Bremse ist besser.", teil = ""} if float(b.bremsweg50) > float(a.bremsweg50) + .2 else {} if not gut.is_empty() else {satz = "Merkst du beim Bremsen kaum.", teil = ""}
	if s == "reifen": return _reifen_satz(a, b, gut, arm)
	if not s in LEISTUNG: return {} if arm.is_empty() else {satz = _arm_satz(arm[0]), teil = ""}
	if not gut.is_empty() and g > MERKBAR and not (s in STROM and str(gut[0]).ends_with("weiter")): return {}
	# --- allein bringt es nichts: gibt es etwas dazu, mit dem es sich lohnt?
	if not rat.is_empty():
		var h := hab if hab.is_valid() else func(_i: String) -> bool: return false
		var z := werte(mit(cfg, kette(cfg, [id] + rat, h))); var zu: Array = _worte(a, z)[0]
		if not zu.is_empty() and nutzen(a, z) > maxf(MERKBAR, g + .1):
			var grund := "Allein bringt dir das nichts" if schlechter == "" else schlechter.trim_suffix(".")
			if STROM.has(s) and gut.is_empty(): var e := engpass(mit(cfg, kette(cfg, [id], h))); if e != s: grund = "Allein bringt dir das nichts, dein %s ist zu schwach" % slot_name(e)
			return {satz = "%s. Zusammen mit %s: %s." % [grund, (und(rat.map(name_kurz)) if rat.size() < 4 else "%s, %s und %d mehr" % [name_kurz(rat[0]), name_kurz(rat[1]), rat.size() - 2]), zu[0]], teil = rat[0], zusammen = true}
	if arm.is_empty() and gut.size() == 1 and str(gut[0]).ends_with("weiter"): return {satz = "Schneller wirst du damit nicht. Du kommst aber %s." % gut[0], teil = "", gut = true}
	if s in ATMET and arm.is_empty() and g <= .1 and am_ende(mit(cfg, [id])):                                   # der Zylinder setzt die Grenze, nicht dieses Teil
		var st := int(teil(drin(cfg, "zylinder")).get("level", 0)); var mehr := karten("zylinder", str(cfg.bike)).filter(func(i: String) -> bool: return int(teil(i).get("level", 0)) > st)
		return {satz = "Dein Zylinder gibt nicht mehr her. " + ("Mehr PS kommen nur mit einem größeren." if not mehr.is_empty() else "Mehr geht mit diesem Motor nicht."), teil = mehr[0] if not mehr.is_empty() else ""}
	if not gut.is_empty(): return {} if arm.is_empty() and g > .1 else {satz = "%s, aber %s." % [_gut_satz(gut[0]), arm[0]] if not arm.is_empty() else "Merkst du beim Fahren kaum. Spar dein Geld lieber.", teil = ""}
	if arm.is_empty(): var fuer := wofuer(cfg, id); if not fuer.is_empty(): return {satz = "Schneller wirst du damit allein nicht. Du brauchst es aber für: %s." % und(fuer.slice(0, 2).map(name_kurz)), teil = fuer[0], gut = true}
	if s in ["kupplung", "kurbelwelle", "kette", "kolben", "riemen"] and arm.is_empty():
		return {} if id in _haelt(cfg, func(i: String) -> bool: return i == id) else {satz = "Merkst du jetzt noch nicht: Dein Motor ist dafür zu schwach. Erst mit mehr Kraft wichtig." if s != "kolben" else "Schneller wirst du damit kaum. Der Kolben hält nur länger.", teil = ""}
	if s == "kuehlung": return {satz = "Schneller wirst du damit nicht. " + ("Der Motor bleibt aber kühler, wenn du lange Vollgas gibst." if float(b.hitze) < float(a.hitze) - .005 or STROM.has("motor") and Game.elektrisch(str(cfg.bike)) else "Es schützt nur den Kühler."), teil = ""}
	if not arm.is_empty(): return {satz = "Bringt dir jetzt nichts: %s" % _arm_satz(arm[0]) + (" Dafür kommt es vorn leichter hoch." if float(b.wheelie) > float(a.wheelie) + .02 else ""), teil = ""}
	if float(b.wheelie) > float(a.wheelie) + .04: return {satz = "Schneller wirst du damit nicht. Es kommt nur vorn leichter hoch.", teil = ""}
	return {satz = "Merkst du beim Fahren kaum. Spar dein Geld lieber.", teil = ""}
const ATMET := ["kopf", "vergaser", "membran", "luftfilter", "kruemmer", "auspuff", "zuendung", "kurbelwelle", "gehaeuse"]
## Holt der Motor aus diesem Zylinder schon alles heraus? (engine.gd hinweise)
static func am_ende(cfg: Dictionary) -> bool: return Motor.hinweise(Motor.params(cfg)).any(func(h: Dictionary) -> bool: return str(h.text).begins_with("Dieser Zylinder"))
## Teile, die genau dieses als Grundlage verlangen und die es an deinem Moped jetzt noch nicht gaebe
static func wofuer(cfg: Dictionary, id: String) -> Array:
	var p := teil(id); var bike := str(cfg.bike); var o := []; var stufe := int(teil(drin(cfg, str(p.slot))).get("level", 0)); if int(p.get("level", 0)) <= stufe: return o
	for q: Dictionary in Game.catalog.get("parts", []):
		if (q.get("needs", []) as Array).is_empty() or not bike in q.get("fits", []) or q.slot == p.slot: continue
		if Motor.missing(cfg, q.id).any(func(x: Dictionary) -> bool: return x.slot == p.slot and int(x.get("level", 0)) <= int(p.level) and int(x.get("level", 0)) > stufe): o.append(q.id)
	o.sort_custom(func(x: String, y: String) -> bool: return float(teil(x).price) < float(teil(y).price)); return o
static func _arm_satz(x: String) -> String: return "Damit %s %s." % ["wirst du" if x.ends_with("langsamer") else "kommst du" if x.begins_with("kaum") else "brauchst du" if x.ends_with("Bremsweg") else "hast du" if x.ends_with("Reichweite") else "bist du", x]
static func _gut_satz(x: String) -> String: return "Damit %s %s" % ["kommst du" if x.ends_with("weiter") or x.begins_with("endlich") else "brauchst du" if x.ends_with("Bremsweg") else "bist du", x]
## Reifen: Was man in den Balken nicht sieht, steht in Worten da (Stollen machen auf der Strasse langsamer und halten dafuer auf der Wiese)
static func _reifen_satz(a: Dictionary, b: Dictionary, gut: Array, arm: Array) -> Dictionary:
	var feld := float(b.grip_off) > float(a.grip_off) + .05; var nass := float(b.grip_nass) > float(a.grip_nass) + .04; var fest := float(b.grip) > float(a.grip) + .03; var glatt := float(b.grip) < float(a.grip) - .04
	var halt := "" if not (feld or nass or fest) else "Er hält aber besser %s." % ("auf Feldwegen und Wiese" if feld else "in der Kurve" if fest else "bei Regen")
	if arm.is_empty() and not glatt: return {} if not gut.is_empty() else {satz = "Schneller wirst du damit nicht. " + halt, teil = "", gut = true} if halt != "" else {satz = "Merkst du beim Fahren kaum.", teil = ""}
	return {satz = (_arm_satz(arm[0]).trim_suffix(".") + ", jedenfalls auf der Straße." if not arm.is_empty() else "Damit rutschst du auf der Straße eher weg.") + (" " + halt if halt != "" else ""), teil = ""}
## Der groesste Gewinn in einem Satz. Leer = nichts, was man merkt. Verliert man dabei etwas, steht das dahinter
static func gewinn_satz(a: Dictionary, b: Dictionary, vorn := "Damit") -> String:
	var v := roundi(float(b.vmax) - float(a.vmax)); var t := snappedf(float(a.t50) - float(b.t50), .1); var w := snappedf(float(a.bremsweg50) - float(b.bremsweg50), .1); var o := ""; var x := _worte(a, b)
	if v >= 3 and t >= .5 and float(a.t50) < 59.0: o = "%s fährst du %d km/h schneller und bist %s Sekunden früher auf 50." % [vorn, v, _komma(t)]
	elif v >= 2: o = "%s fährst du %d km/h schneller." % [vorn, v]
	elif t >= .3 and float(a.t50) < 59.0: o = "%s bist du %s Sekunden früher auf 50." % [vorn, _komma(t)]
	elif w >= .5: o = "%s stehst du aus 50 km/h %s m früher." % [vorn, _komma(w)]
	elif not (x[0] as Array).is_empty(): o = "%s kommst du %s." % [vorn, x[0][0]] if str(x[0][0]).ends_with("weiter") else ""
	return o + (" Dafür %s." % x[1][0] if o != "" and not (x[1] as Array).is_empty() else "")
## Plaetze, die der Rat anschaut. Das Ritzel kostet nichts (Feineinstellung, "Laengere Uebersetzung")
const RAT_PLAETZE := ["drossel", "zylinder", "auspuff", "vergaser", "kruemmer", "luftfilter", "zuendung", "kopf", "gehaeuse", "membran", "kurbelwelle", "kolben", "getriebe", "primaer", "kupplung", "kette", "kerze", "ritzel", "kettenrad", "variomatik", "gewichte", "gegenfeder", "riemen", "akku", "controller", "motor", "bremsen", "reifen", "extra"]
## Zu diesen gehoert fast immer noch etwas (Vergaser, Kruemmer, Zuendung ...): die schaut er auch als Paar an. Mehr Kraft braucht oft auch eine laengere Uebersetzung: RAT_LANG
const RAT_PAARE := ["zylinder", "auspuff"]
static func _laenger(id: String, da: String, bike: String) -> bool:
	if id == da: return false
	var b: Dictionary = bike_daten(bike).get("base", {}); var wert := func(i: String) -> float: var m: Dictionary = teil(i).get("mods", {}); return float(m.get("ritzel", b.get("ritzel", 1.0))) / maxf(float(m.get("kranz", b.get("kranz", 1.0))), 1.0)
	return str(teil(id).slot) == "gewichte" or wert.call(id) > wert.call(da)
const RAT_LANG := ["ritzel", "kettenrad", "gewichte"]
## Bringen etwas nur ueber die Kraft
const RAT_KRAFT := ["zylinder", "auspuff", "vergaser", "kruemmer", "luftfilter", "zuendung", "kopf", "gehaeuse", "membran", "kurbelwelle", "kolben", "kerze"]
## "Als Naechstes sinnvoll": {teil, teile, titel, satz, preis, art = "einbauen"|"kaufen"|"bestellen"|"sparen"} oder {} = es gibt nichts mehr, was man merkt.
## teile = alles, was dazugehoert (Einbau-Reihenfolge), teil = damit faengt man an. Reine Rechnung ohne Knoten, laeuft im Nebenfaden (garage.gd): besitz = {id: true}, da = {id: Stueck}
static func vorschlag(cfg: Dictionary, besitz: Dictionary, da: Dictionary, geld: int, rabatt := 0.0, stopp := {}) -> Dictionary:
	var bike := str(cfg.bike); var hab := func(i: String) -> bool: return besitz.has(i) or i == serienteil(str(teil(i).get("slot", "")), bike) or float(teil(i).get("price", 1)) <= 0.0 or str(teil(i).get("slot", "")) == "ritzel"
	var a := werte(cfg); var eng := gedrosselt(cfg); var liste := []; var gesehen := {}; var best := {}; var wert := 0.0; var spar := {}; var swert := 0.0; var lang := uebersetzungen(bike, cfg); var ritzel := lang.map(func(x: Array) -> String: return x[0])
	for s: String in RAT_PLAETZE:
		if eng and s in LEISTUNG and s != "drossel": continue
		for id: String in karten(s, bike, cfg): if drin(cfg, s) != id and (s != "ritzel" or id in ritzel): liste.append([kette(cfg, [id], hab), id])
	if not eng and Game.elektrisch(bike): for l: Array in _strom(cfg, hab): liste.append([l, l[-1]])
	var i := -1; var stark := []; var strom := Game.elektrisch(bike); var ps0 := _ps(cfg)
	var ganz := false; var treffer := []; var ps := _werte_schl([bike, cfg.get("parts"), cfg.get("setup"), besitz.keys(), "paare"])
	while true:
		if i + 1 >= liste.size() and stark.is_empty():
			if ganz:
				if not stopp.get("aus", false): _werte_schloss.lock(); _werte[ps] = treffer; _werte_schloss.unlock()
				break
			if eng or not best.is_empty() or not spar.is_empty(): break
			_werte_schloss.lock(); var alt: Variant = _werte.get(ps); _werte_schloss.unlock()
			ganz = true; for l: Array in (_paare(cfg, hab, ps0, ritzel, stopp) if alt == null else alt): liste.append([l, l[-1], true])          # bevor es "gut so" heisst: wirklich alle Paare. Nur ganz am Ende eines Umbaus, deshalb darf es laenger dauern. Beim naechsten Mal (anderes Geld) nur noch die, die etwas brachten
			continue
		if i + 1 >= liste.size():                                                                             # alles einmal gerechnet: das Kraeftigste fuers Geld noch einmal mit laengerer Uebersetzung
			stark.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			for x: Array in stark.slice(0, 7 if strom else 4): for s: String in RAT_LANG: for id: String in karten(s, bike): if _laenger(id, drin(cfg, s), bike) and (s != "ritzel" or id in ritzel) and not x[1].any(func(q: String) -> bool: return teil(q).slot == s): liste.append([kette(cfg, x[1] + [id], hab), x[2], true])
			stark = []; continue
		i += 1; if stopp.get("aus", false): return {}
		var l: Array = liste[i][0]; var id: String = liste[i][1]; var s := str(teil(id).slot); var schl := hash(l); if l.is_empty() or gesehen.has(schl): continue
		gesehen[schl] = true; var c := mit(cfg, l); var allein: bool = (liste[i] as Array).size() < 3; if allein and s in RAT_PAARE and not eng: var z := passt_dazu(cfg, id, hab); if not z.is_empty(): liste.append([kette(cfg, [id] + z, hab), id, true])
		if allein and s in RAT_KRAFT and not eng and _ps(c) < ps0 * 1.015: continue                               # keine Spur mehr Kraft: die lange Rechnung lohnt nicht
		if ganz and _ps(c) < ps0 * 1.015 and not l.any(func(x: String) -> bool: return teil(x).slot in RAT_LANG or teil(x).slot == "getriebe"): continue
		var b := werte(c)
		if nutzen(a, b) <= .15: continue
		if ganz: treffer.append(l)
		if s in LEISTUNG and s != "ritzel" and (float(b.nm) > float(a.nm) + .05 or s in ["kupplung", "kurbelwelle", "kette", "getriebe", "primaer"]):      # haelt das die Kraft aus? Sonst gehoert Kupplung, Welle oder Kette gleich dazu
			var h := _haelt(c, hab).filter(func(x: String) -> bool: return not x in l); if not h.is_empty(): l = kette(cfg, l + h, hab); c = mit(cfg, l); b = werte(c)
		var g := nutzen(a, b); if float(b.ps) > float(a.ps) * 1.04 and not l.any(func(x: String) -> bool: return teil(x).slot in RAT_LANG): stark.append([(float(b.ps) - float(a.ps)) / (60.0 + kosten(l, hab, rabatt)), l, id])
		var satz_ := gewinn_satz(a, b, "Damit" if l.size() == 1 else "Zusammen"); if satz_ == "" or g <= MERKBAR: continue
		var fehlt := l.filter(func(x: String) -> bool: return not hab.call(x)); var pr := kosten(l, hab, rabatt); var weg := fehlt.filter(func(x: String) -> bool: return int(da.get(x, 0)) <= 0)
		if l.any(func(x: String) -> bool: return recht(x, bike).stufe == "nie"): g *= .55
		var w := g / (60.0 + pr) * (1.0 if weg.is_empty() else .85); var o := {teil = fehlt[0] if not fehlt.is_empty() else l[0], teile = l, preis = pr, titel = _rat_titel(l, id), satz = satz_}
		if l.size() == 1 and s == "ritzel": for x: Array in lang: if x[0] == id: o.titel = "Übersetzung: " + str(x[1]); o.satz += " Kostet nichts."
		if pr <= geld:
			if w <= wert: continue
			wert = w; best = o; o.art = "einbauen" if fehlt.is_empty() else "bestellen" if o.teil in weg else "kaufen"
		else:
			if pr > geld * 3 + 200: w *= .4                                                                  # erst das naehere Ziel
			if w <= swert: continue
			swert = w; spar = o; o.art = "sparen"; o.fehlt = pr - geld
	return best if not best.is_empty() else spar
## Jedes Paar aus zwei Plaetzen, das Kraft oder Uebersetzung aendert. Teile, die allein schon viel Kraft kosten, bleiben draussen
static func _paare(cfg: Dictionary, hab: Callable, ps0: float, ritzel: Array, stopp: Dictionary) -> Array:
	var gut := []; var r := []; var bike := str(cfg.bike)
	for s: String in RAT_PLAETZE:
		if not s in LEISTUNG or s == "drossel": continue
		for id: String in karten(s, bike, cfg):
			if stopp.get("aus", false): return []
			if drin(cfg, s) == id or s == "ritzel" and not id in ritzel: continue
			if s in RAT_LANG or s == "getriebe" or _ps(mit(cfg, kette(cfg, [id], hab))) > ps0 * .8: gut.append(id)
	for i in gut.size():
		for j in range(i + 1, gut.size()):
			if teil(gut[i]).slot != teil(gut[j]).slot: r.append(kette(cfg, [gut[i], gut[j]], hab))
	return r
static func _rat_titel(l: Array, id: String) -> String:
	if l.size() == 1: return name_von(l[0])
	if teil(id).slot == "ritzel": id = l.filter(func(x: String) -> bool: return teil(x).slot != "ritzel")[-1]          # die Uebersetzung kostet nichts und ist kein Teil zum Kaufen: vorn steht immer das Teil
	var r := l.filter(func(x: String) -> bool: return x != id and not (teil(x).slot == "ritzel" and l.size() > 2)); if l.all(func(x: String) -> bool: return STROM.has(teil(x).slot) or teil(x).slot in ["kuehlung", "kettenrad"]): return und(l.filter(func(x: String) -> bool: return STROM.has(teil(x).slot)).map(func(x: String) -> String: return slot_name(teil(x).slot)))
	return "%s und %s" % [name_kurz(id), "Übersetzung" if teil(r[0]).slot == "ritzel" else slot_name(teil(r[0]).slot)] if r.size() == 1 else "%s und %d Teile dazu" % [name_kurz(id), r.size()]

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
## Baut nur ein, was wirklich da ist, auch wenn noch etwas fehlt. Dann springt das Moped nicht an (cfg.baustelle, bike/motorsatz.gd), bis der Rest drin ist oder der alte Motor wieder
static func baue_ein(eco: Node, bike: String, ids: Array) -> Dictionary:
	var c: Dictionary = Game.state.get("bikes", {}).get(bike, {}); if c.is_empty() or eco == null: return {ok = false, grund = "Das Moped gehört dir nicht.", teile = []}
	if not Game.state.owned.has(bike): Game.state.owned[bike] = {}
	var h := hat(eco, bike); var l := ids.filter(func(i: String) -> bool: return not teil(i).is_empty() and i in passende(teil(i).slot, bike) and h.call(i)); if l.is_empty(): return {ok = false, grund = "Das Teil hast du noch nicht.", teile = []}
	for i: String in l.duplicate():
		if teil(i).slot == "zylinder": for q: Dictionary in Satz.zum_zylinder(c, teil(i)): var e := _nimm(q, c, h); if h.call(e) and not e in l: l.append(e)          # was dazu schon im Regal liegt, kommt gleich mit
	for i: String in l:
		var s := str(teil(i).slot); var alt := drin(c, s); if alt != "" and alt != i and s != "ritzel" and not eco.ist_serie(alt, bike) and not eco.gratis(alt, bike): Game.state.owned[bike][alt] = true
		c.parts[s] = i
	c.baustelle = true; abstimmen(c); eco._abhaengige(bike); eco._melde(bike); return {ok = true, grund = "", teile = l, fehlt = Satz.baustelle(c)}
## Der alte Motor kommt wieder rein: kostet nichts, geht immer. Die anderen Teile bleiben im Regal
static func motor_plaetze(bike: String) -> Array: return (["zylinder"] + Satz.PLATZ.values()).filter(func(s: String) -> bool: return serienteil(s, bike) != "")
static func motor_original(cfg: Dictionary) -> bool: return motor_plaetze(str(cfg.get("bike", ""))).all(func(s: String) -> bool: return drin(cfg, s) == serienteil(s, str(cfg.bike)))
static func original(eco: Node, bike: String) -> Dictionary: return montiere(eco, bike, motor_plaetze(bike).map(func(s: String) -> String: return serienteil(s, bike)))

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
