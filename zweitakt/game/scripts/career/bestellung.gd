extends Node
## BESTELLEN UND LIEFERN. Bestellt wird am Handy (Seite "Teile") oder in der Garage, rund 5 Minuten spaeter brummt das Handy: "Dein Paket ist da". Auspacken, dann liegt das Teil im Regal.
## Finden: Best.hol()      (const Best := preload("res://scripts/career/bestellung.gd"); legt den Knoten an, falls es ihn noch nicht gibt)
##
## EIN PAKET = EIN EINTRAG {nr, art, moped, slot, id, name, guete, groesse "klein"|"mittel"|"lang"|"gross", preis, versand, kommt_um, da, dazu [slots], kredit}
##   art "ersatz"   Ersatzteil fuer einen kaputten oder muedes Teil: slot, guete ("gebraucht"|"guenstig"|"normal"|"besser"). dazu = weitere Plaetze im selben Paket (zum Kolbenfresser gehoert der Zylinder)
##   art "teil"     jedes Teil aus dem Katalog: id (parts.json). Damit geht spaeter auch jedes einzelne Motorteil
##   art "mittel"   Pflegemittel: id = Schluessel aus defekte.json "mittel" (kettenspray, reiniger ...), moped ist leer
## Eine neue Art braucht nur je einen Zweig in angebot() (Name, Preis) und in _hinein() (wohin nach dem Auspacken).
##
## TUN       angebot(wunsch) -> {ok, grund, name, teil, versand, summe, kredit}      nur rechnen. wunsch = {art, moped, slot | id, guete}
##           bestelle(wunsch) -> int nr (0 = ging nicht, letzter_grund) · bestelle_alle([wunsch, ...]) -> [nr, ...] ein Versand fuer alles, kommt zusammen an
##           abbestellen(nr) -> bool   solange es unterwegs ist: ganzes Geld zurueck, auch der Versand
##           ausgepackt(nr) -> bool    am ENDE der Auspack-Bewegung rufen: legt den Inhalt ins Regal und nimmt das Paket weg
## LESEN     offene(moped := "") alle Pakete · unterwegs() · da() liegen in der Garage und warten aufs Auspacken · finde(nr) · fuer(art, moped, slot_oder_id) Paket fuer genau dieses Teil oder {}
##           rest(e) Sekunden bis zur Lieferung · rest_wort(e) "Kommt in 4 Minuten" · auf_lager(art, slot_oder_id, moped) hat der Laden es heute da?
##           neu_wort(slot) "Neue Kupplung" · fehlende(slot, moped) Plaetze, fuer die noch ein Teil gekauft werden muss · groesse(slot)
## SIGNALE   bestellt(e) · geliefert(e) · ist_ausgepackt(e) · abbestellt(e) · geaendert (irgendwas neu, fuer Listen)
##
## ZEIT      Eigene Uhr im Spielstand (state.bestellung.uhr, Sekunden). Sie laeuft beim Fahren, in der Garage und am Handy, nicht in der Pause, nicht im Hauptmenue und nicht, wenn nichts unterwegs ist. Nach einem Neustart geht es weiter.
## STOERT NIE Die Meldung wartet, solange ein Auftrag, eine Mission oder eine Verfolgung laeuft (_ruhig()). Das Paket ist trotzdem schon da.
## FESTSITZEN geht nicht: Moped verkauft = Geld zurueck. Kein Geld = Gebrauchtteil auf Kredit (verschleiss.gd schreibt an). Abbestellt auf Kredit = zuerst wird die Serviette kleiner, es gibt nie mehr Geld heraus als hinein ging.
## Allein und online gleich: Jeder hat seine eigenen Pakete im eigenen Spielstand, der Gastgeber muss nichts wissen.
signal bestellt(e: Dictionary)
signal geliefert(e: Dictionary)
signal ist_ausgepackt(e: Dictionary)
signal abbestellt(e: Dictionary)
signal geaendert

const VER := "res://scripts/bike/verschleiss.gd"
const U := preload("res://scripts/ui/umbau.gd")
const DAUER := Vector2(240.0, 360.0)                     ## Sekunden Spielzeit bis zur Lieferung
const VERSAND := {klein = 4, mittel = 5, lang = 6, gross = 6}      ## Euro
const KLEIN := ["kerze", "kolben", "griffe", "spiegel", "blinker", "kette", "ritzel", "kupplung", "luftfilter", "membran", "zuendung", "riemen", "gewichte", "gegenfeder", "bremsen", "oel", "regler", "armaturen", "tankdeckel", "drossel", "design", "hupe", "unterlicht", "ruecklicht", "rahmen", "deko", "tacho", "faltenbalg", "extra", "kennzeichen"]
const LANG := ["auspuff", "kruemmer", "gabel", "lenker", "schwinge", "buegel", "daempfer", "spoiler"]
const GROSS := ["reifen", "felgen", "kotfluegel", "verkleidung", "sitzbank", "gepaeck"]
const NEU := {kerze = "Neue Zündkerze", kolben = "Neuer Kolben", zylinder = "Neuer Zylinder", kurbelwelle = "Neue Kurbelwelle", kopf = "Neuer Zylinderkopf", gehaeuse = "Neues Kurbelgehäuse", zuendung = "Neue Zündung", vergaser = "Neuer Vergaser", luftfilter = "Neuer Luftfilter", membran = "Neue Membran", kruemmer = "Neuer Krümmer", auspuff = "Neuer Auspuff",
	kupplung = "Neue Kupplung", primaer = "Neue Primärübersetzung", getriebe = "Neues Getriebe", ritzel = "Neues Ritzel", kette = "Neue Kette", reifen = "Neue Reifen", felgen = "Neue Felgen", gabel = "Neue Federung vorn", daempfer = "Neue Dämpfer hinten", bremsen = "Neue Bremsen", griffe = "Neue Griffe", lenker = "Neuer Lenker", fussrasten = "Neue Fußrasten",
	spiegel = "Neue Spiegel", blinker = "Neue Blinker", scheinwerfer = "Neuer Scheinwerfer", ruecklicht = "Neues Rücklicht", kennzeichen = "Neuer Kennzeichen-Halter", motordeckel = "Neuer Motordeckel", kuehlung = "Neue Kühlung", variomatik = "Neue Variomatik", gewichte = "Neue Variogewichte", gegenfeder = "Neue Gegendruckfeder", riemen = "Neuer Riemen", schwinge = "Neue Schwinge",
	faltenbalg = "Neuer Gabelschutz", armaturen = "Neue Hebel", controller = "Neuer Controller", akku = "Neuer Akku", regler = "Neuer Regler", kuehler = "Neuer Kühler", oel = "Neues Motoröl", kettenrad = "Neues Kettenrad", seitendeckel = "Neue Seitendeckel", motor = "Neuer E-Motor", ladegeraet = "Neues Ladegerät"}
## Bei manchen Schaeden muss nicht das ganze Teil neu. So heisst das, was wirklich im Paket liegt
const STUECK := {kolben_klemmer = "Kolben", kolben_loch = "Kolben", kolbenring = "Kolbenringe", unterbrecher = "Unterbrecher", kondensator = "Kondensator", zuendspule = "Zündspule", vergaser_zu = "Vergaserdüse", schwimmer = "Schwimmernadel", platt_h = "Schlauch hinten", platt_v = "Schlauch vorn", felge_krumm = "Felge", bremsbelag = "Bremsbeläge", gabel_undicht = "Dichtringe für vorn", birne_vorn = "Birne vorn",
	birne_hinten = "Birne hinten", radlager = "Radlager", motorlager = "Ritzel am Motor", gabel_krumm = "Gabelrohre", oel_niedrig = "Motoröl", kw_lager = "Kurbelwellenlager", ziehkeil = "Ziehkeil", akku_zelle = "Akkuzellen"}

var letzter_grund := ""
var _stand: Variant = null; var _t := 0.0; var _gesucht := 0; var _mission := false; var _post: Array = []; var _v: Node; var _brumm := 0; var _brumm_t := 0.0; var _still := 0.0

static func hol() -> Node:
	var t := Engine.get_main_loop() as SceneTree; var n := t.get_first_node_in_group("bestellung"); if n: return n
	n = (load("res://scripts/career/bestellung.gd") as GDScript).new(); n.name = "Bestellung"; Game.add_child(n); return n
func _init() -> void: add_to_group("bestellung"); process_mode = Node.PROCESS_MODE_ALWAYS
func _ready() -> void:
	Events.wanted_changed.connect(func(l: int) -> void: _gesucht = l); Events.busted.connect(func(_f: int) -> void: _gesucht = 0)
	Events.mission_started.connect(func(_d: Dictionary) -> void: _mission = true); Events.mission_ended.connect(func(_d: Dictionary, _ok: bool) -> void: _mission = false)

# ------------------------------------------------------------------------------------------------ Speicher
static func _zahl(x: Variant) -> bool: return (x is float or x is int) and is_finite(float(x))
## Fach im Spielstand. Alte, fremde oder beschaedigte Eintraege fliegen still heraus, bevor jemand damit rechnet
func _fach() -> Dictionary:
	if is_same(_stand, Game.state) and Game.state.get("bestellung") is Dictionary: return Game.state.bestellung
	_stand = Game.state; _post.clear(); if not Game.state.get("bestellung") is Dictionary: Game.state.bestellung = {}
	var f: Dictionary = Game.state.bestellung; f.uhr = maxf(0.0, float(f.uhr)) if _zahl(f.get("uhr")) else 0.0; f.nr = maxi(0, int(f.nr)) if _zahl(f.get("nr")) else 0
	var l: Array = f.liste if f.get("liste") is Array else []; var gut := []; var nrn := {}
	for e: Variant in l:
		if not e is Dictionary or not str(e.get("art", "")) in ["ersatz", "teil", "mittel"] or not _zahl(e.get("nr")) or nrn.has(int(e.nr)): continue
		e.nr = int(e.nr); nrn[e.nr] = true; f.nr = maxi(f.nr, e.nr)
		for k: String in ["moped", "slot", "id", "name"]: e[k] = str(e.get(k, ""))
		for k: String in ["preis", "versand", "kredit"]: e[k] = maxi(0, int(e[k])) if _zahl(e.get(k)) else 0
		e.guete = str(e.get("guete", "normal")); e.groesse = str(e.get("groesse", "")); if not VERSAND.has(e.groesse): e.groesse = groesse(e.slot)
		e.kommt_um = minf(float(e.kommt_um), f.uhr + DAUER.y) if _zahl(e.get("kommt_um")) else f.uhr; e.da = e.get("da") == true; e.gemeldet = e.get("gemeldet") == true
		e.dazu = (e.dazu as Array).filter(func(s: Variant) -> bool: return s is String) if e.get("dazu") is Array else []; gut.append(e)
	f.liste = gut; return f

# ------------------------------------------------------------------------------------------------ Lesen
func offene(moped := "") -> Array: var l: Array = _fach().liste; return l.duplicate() if moped == "" else l.filter(func(e: Dictionary) -> bool: return e.moped == moped)
func unterwegs() -> Array: return (_fach().liste as Array).filter(func(e: Dictionary) -> bool: return not e.da)
func da() -> Array: return (_fach().liste as Array).filter(func(e: Dictionary) -> bool: return e.da)
func finde(nr: int) -> Dictionary:
	for e: Dictionary in _fach().liste: if e.nr == nr: return e
	return {}
func fuer(art: String, moped: String, was: String) -> Dictionary:
	for e: Dictionary in _fach().liste: if e.art == art and (art == "mittel" or e.moped == moped) and (e.slot == was or was in e.dazu if art == "ersatz" else e.id == was): return e
	return {}
func rest(e: Dictionary) -> float: return 0.0 if e.get("da", false) else maxf(0.0, float(e.get("kommt_um", 0.0)) - float(_fach().uhr))
func rest_wort(e: Dictionary) -> String:
	if e.get("da", false): return "Ist da"
	var s := rest(e); return "Gleich da" if s < 40.0 else "Kommt in einer Minute" if s < 90.0 else "Kommt in %d\u00a0Minuten" % roundi(s / 60.0)          # das feste Leerzeichen haelt Zahl und Wort in einer Zeile
## Zustand in EINEM Wort, ueberall gleich (Garage, Laden, Handy). t = Eintrag aus verschleiss.teile(). "Ueberfaellig" erst, wenn das Moped schon warnt: Nur muede Teile halten oft noch Stunden, wer sie alle sofort tauscht, wird arm
static func wort(t: Dictionary) -> String: return ("Überfällig" if t.defekt.stufe == "warnung" else "Kaputt") if not t.defekt.is_empty() else "Bald dran" if float(t.zustand) < .5 else "Gut"
static func muede(t: Dictionary) -> String: return "Hält nicht mehr lange. Danach geht es unterwegs kaputt." if float(t.zustand) < .25 else "Fährt noch gut. Ein neues kannst du schon mal besorgen."
static func noetig(t: Dictionary) -> bool: return wort(t) != "Gut"
## "Neue Kupplung", "Schlauch hinten", "Kolben und Zylinder": was auf dem Bestellknopf steht
func bestell_wort(slot: String, moped: String) -> String: var n: String = angebot({art = "ersatz", moped = moped, slot = slot}).name; return neu_wort(slot) if n == "" or n == str((load(VER) as GDScript).slot_name(slot)) else n
static func groesse(slot: String) -> String: return "klein" if slot in KLEIN else "lang" if slot in LANG else "gross" if slot in GROSS else "mittel"
static func neu_wort(slot: String) -> String: return str(NEU.get(slot, "Neues Teil"))
## Der Laden hat Kleinkram immer da, groessere Ersatzteile nicht jeden Tag. Haengt nur an Teil und Spieltag: Online sieht jeder denselben Laden
func auf_lager(art: String, was: String, moped := "") -> bool:
	if art == "mittel": return true
	if art == "teil": return U.lager(was) > 0
	return int(ver().preis_ersatzteil(was, moped)) <= 15 or absi(hash([was, moped, U.Zul.tag(), "ersatz"])) % 100 < 55
## Verschleiss-Knoten: der vom Fahrer, sonst ein eigener (Menue, Pruefstand)
func ver() -> Node:
	var p: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null; if p is Node and p.has_method("ins_regal"): return p
	if not is_instance_valid(_v): _v = load(VER).new(); _v.process_mode = Node.PROCESS_MODE_DISABLED; add_child(_v); _v.remove_from_group("verschleiss")
	return _v
func _daten() -> Dictionary: return (load(VER) as GDScript).daten()
func hat(moped: String) -> bool: return (Game.state.get("bikes", {}) as Dictionary).has(moped)
## Welche Plaetze brauchen fuer diese Reparatur noch ein neues Teil? Leer = es liegt alles im Regal (oder es muss nur eingestellt werden)
func fehlende(slot: String, moped: String) -> Array:
	var v := ver(); var o := []; if not v.braucht_teil(slot, moped): return o
	if v.ersatzteile(slot, moped) <= 0: o.append(slot)
	for d: Dictionary in v.defekte(moped):
		if d.slot != slot: continue
		var m := str(d.get("mit", "")); if m != "" and m != slot and not m in o and (load(VER) as GDScript).hat_slot(moped, m) and v.ersatzteile(m, moped) <= 0: o.append(m)
	return o
## Wie das Ding heisst, das bestellt wird: "Schlauch hinten", nicht "Reifen", wenn nur der Schlauch platt ist
func stueck(slot: String, moped: String) -> String:
	var gross := 0.0; var n := ""; for d: Dictionary in ver().defekte(moped):
		if d.slot != slot: continue
		var t := float((load(VER) as GDScript).def(d.id).get("reparatur", {}).get("teil", 0.0)); if t > gross: gross = t; n = str(STUECK.get(d.art_id, ""))
	if n.begins_with("Schlauch") and moped in ["ninja", "jet", "r125", "fantic", "rieju"]: n = "Reifen-Flickzeug"
	return n if n != "" else str((load(VER) as GDScript).slot_name(slot))

# ------------------------------------------------------------------------------------------------ Bestellen
func _nein(o: Dictionary, g: String) -> Dictionary: o.ok = false; o.grund = g; return o
func angebot(w: Dictionary) -> Dictionary:
	var art := str(w.get("art", "ersatz")); var m := str(w.get("moped", "")); var slot := str(w.get("slot", "")); var id := str(w.get("id", "")); var guete := str(w.get("guete", "normal"))
	var o := {ok = true, grund = "", name = "", teil = 0, versand = 0, summe = 0, kredit = false, dazu = [], slot = slot}
	if not Game.has_save(): return _nein(o, "Starte zuerst ein Spiel.")
	if art != "mittel" and not hat(m): return _nein(o, "Das Moped hast du nicht.")
	match art:
		"ersatz":
			var v := ver(); if not _daten().teile.has(slot) or not (load(VER) as GDScript).hat_slot(m, slot): return _nein(o, "Das gibt es an deinem Moped nicht.")
			if not _daten().guete.has(guete): guete = "normal"
			if not _heft(m): return _nein(o, "Das Moped bist du noch nie gefahren. Da ist nichts kaputt.")
			o.name = stueck(slot, m); o.teil = int(v.preis_ersatzteil(slot, m, guete)); o.kredit = guete == "gebraucht"
			for s: String in fehlende(slot, m): if s != slot: o.dazu.append(s); o.teil += int(v.preis_ersatzteil(s, m, guete)); o.name += " und " + str((load(VER) as GDScript).slot_name(s))
			o.versand = VERSAND[groesse(slot)]; for s: String in o.dazu: o.versand = maxi(o.versand, VERSAND[groesse(s)])
		"teil":
			var p := U.teil(id); if p.is_empty(): return _nein(o, "Das Teil gibt es nicht.")
			o.name = str(p.name); o.slot = str(p.slot); o.teil = int(p.get("price", 0)); o.versand = VERSAND[groesse(o.slot)]
			if not id in U.passende(o.slot, m): return _nein(o, "Das passt nicht an dein Moped.")
			if _besitzt(id, m): return _nein(o, "Das gehört dir schon.")
		"mittel":
			var x: Variant = _daten().mittel.get(id); if not x is Array: return _nein(o, "Das gibt es nicht.")
			o.name = str(x[0]); o.teil = int(x[1]); o.versand = VERSAND.klein
		_: return _nein(o, "Das gibt es nicht.")
	o.summe = o.teil + (0 if w.get("ohne_versand", false) else o.versand); if w.get("ohne_versand", false): o.versand = 0
	var e := fuer(art, m, slot if art == "ersatz" else id); if not e.is_empty(): return _nein(o, "Liegt schon in deiner Garage." if e.da else "Ist schon unterwegs.")
	var geld := int(Game.state.get("money", 0)); if geld < o.summe and not o.kredit: return _nein(o, "Dir fehlen %d €." % (o.summe - geld))
	return o
func _besitzt(id: String, m: String) -> bool:
	var p := U.teil(id); var c: Dictionary = Game.state.bikes[m]; if int(p.get("price", 0)) <= 0 or str(c.get("parts", {}).get(p.slot, "")) == id: return true
	var o: Variant = Game.state.get("owned", {}).get(m); return o is Dictionary and o.has(id)
## Moped, das noch nie gefahren wurde: Heft fuer Verschleiss und Ersatzteile gibt es erst nach der ersten Fahrt
func _heft(m: String) -> bool: var c: Variant = Game.state.bikes.get(m, {}).get("pannen"); return c is Dictionary and c.has("ersatz")

func bestelle(w: Dictionary) -> int:
	var a := angebot(w); letzter_grund = a.grund; if not a.ok: return 0
	var v := ver(); var f := _fach(); var vorher: int = v.schulden(); var bar := int(Game.state.money)
	if a.kredit: if not v._zahle(a.summe, "Bestellt: " + a.name, true, true): letzter_grund = "Dir fehlt Geld."; return 0
	if not a.kredit: _buche(-a.summe, "Bestellt: " + a.name)
	f.nr += 1; var art := str(w.get("art", "ersatz")); var gr := groesse(a.slot); for s: String in a.dazu: if VERSAND[groesse(s)] > VERSAND[gr]: gr = groesse(s)
	var kommt: float = float(w.kommt_um) if _zahl(w.get("kommt_um")) else float(f.uhr) + randf_range(DAUER.x, DAUER.y)
	var e := {nr = f.nr, art = art, moped = str(w.get("moped", "")) if art != "mittel" else "", slot = a.slot, id = str(w.get("id", "")), name = a.name, guete = str(w.get("guete", "normal")) if _daten().guete.has(w.get("guete", "normal")) else "normal", groesse = gr, preis = a.teil, versand = a.versand, kredit = maxi(0, v.schulden() - vorher), kommt_um = kommt, da = false, gemeldet = false, dazu = a.dazu}
	f.liste.append(e); if bar != int(Game.state.money) or e.kredit > 0: _ton("kasse")
	Game.save(); bestellt.emit(e); geaendert.emit(); return e.nr
## Alles auf einmal: ein Versand (der teuerste) und eine Lieferung. Reicht das Geld nicht fuer alles, wird gar nichts bestellt
func bestelle_alle(l: Array) -> Array:
	var s := summe_alle(l); var o := []; if s.anzahl == 0 or s.summe > int(Game.state.get("money", 0)): letzter_grund = "Dir fehlen %d €." % (s.summe - int(Game.state.get("money", 0))) if s.anzahl > 0 else "Da ist nichts zu bestellen."; return o
	var kommt := float(_fach().uhr) + randf_range(DAUER.x, DAUER.y); var erst := true; l = l.duplicate(); l.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return angebot(p).versand > angebot(q).versand)
	for w: Dictionary in l: var x := w.duplicate(); x.kommt_um = kommt; x.ohne_versand = not erst; var nr := bestelle(x); if nr > 0: o.append(nr); erst = false
	return o
func summe_alle(l: Array) -> Dictionary:
	var o := {anzahl = 0, summe = 0, versand = 0}; for w: Dictionary in l: var a := angebot(w); if a.ok or a.grund.begins_with("Dir fehlen"): o.anzahl += 1; o.summe += a.teil; o.versand = maxi(o.versand, a.versand)
	o.summe += o.versand; return o
func abbestellen(nr: int) -> bool:
	var e := finde(nr); if e.is_empty(): letzter_grund = "Das Paket gibt es nicht mehr."; return false
	if e.da: letzter_grund = "Das Paket ist schon da."; return false
	_weg(e); _zurueck(e, e.preis + e.versand, "Abbestellt: " + e.name); Game.save(); abbestellt.emit(e); geaendert.emit(); return true
func _weg(e: Dictionary) -> void: (_fach().liste as Array).erase(e); _post.erase(e)
## Geld zurueck. Was angeschrieben war, geht zuerst von der Serviette ab
func _zurueck(e: Dictionary, betrag: int, text: String) -> void:
	var v := ver(); var k := mini(mini(int(e.kredit), v.schulden()), betrag); if k > 0: Game.state.anschreiben = v.schulden() - k
	if betrag - k > 0: _buche(betrag - k, text)
func _buche(betrag: int, text: String) -> void:
	var k := get_tree().get_first_node_in_group("konto") if is_inside_tree() else null; if k and k.has_method("merke"): k.merke(text, "teile")
	var v := ver(); v._tilgt = true; Game.add_money(betrag); v._tilgt = false                 # Geld zurueck ist keine Einnahme: davon geht nichts auf die Serviette

# ------------------------------------------------------------------------------------------------ Auspacken
func ausgepackt(nr: int) -> bool:
	var e := finde(nr); if e.is_empty() or not e.da: return false
	_weg(e); if not _hinein(e): _zurueck(e, e.preis, "Paket zurückgeschickt"); Events.toast.emit("Zurückgeschickt", "Dafür hast du kein Moped mehr. Du hast %d € wieder." % e.preis, "info")
	Game.save(); ist_ausgepackt.emit(e); geaendert.emit(); return true
func _hinein(e: Dictionary) -> bool:
	match e.art:
		"ersatz":
			if not hat(e.moped) or not _heft(e.moped): return false
			var v := ver(); v.ins_regal(e.slot, e.moped, e.guete); for s: String in e.dazu: v.ins_regal(s, e.moped, e.guete)
		"teil":
			if not hat(e.moped) or U.teil(e.id).is_empty(): return false
			if not Game.state.get("owned") is Dictionary: Game.state.owned = {}
			if not Game.state.owned.get(e.moped) is Dictionary: Game.state.owned[e.moped] = {}
			Game.state.owned[e.moped][e.id] = true; (load(VER) as GDScript).vergiss(e.moped, e.id)
		"mittel":
			var x: Variant = _daten().mittel.get(e.id); if not x is Array: return false
			Game.state.mittel[e.id] = int(ver().mittel(e.id)) + int(x[2]); ver().geaendert.emit()
	return true

# ------------------------------------------------------------------------------------------------ Uhr
func _laeuft() -> bool:
	if Game.in_menu or not Game.has_save(): return false
	if not get_tree().paused: return true
	var ui := get_tree().get_first_node_in_group("ui"); if ui == null or not ui.has_method("oberster"): return false
	var o: Control = ui.oberster(); return o != null and str(o.name) in ["garage", "handy", "dealer", "ort"]          # dort vergeht die Zeit weiter, in der Pause nicht
func _process(dt: float) -> void:
	if _brumm > 0: _brumme(dt)
	if not _laeuft(): return
	weiter(minf(dt / maxf(Engine.time_scale, .05), .25))
## Zeit vergehen lassen (auch fuer Pruefstaende)
func weiter(sek: float) -> void:
	var f := _fach(); if (f.liste as Array).is_empty() and _post.is_empty(): return
	if (f.liste as Array).any(func(e: Dictionary) -> bool: return not e.da): f.uhr += sek
	_t -= sek; if _t > 0.0: return
	_t = .5; var neu := false
	for e: Dictionary in (f.liste as Array).duplicate():
		if e.art != "mittel" and not hat(e.moped):                                                # Moped verkauft: nichts verschicken, was nirgends mehr passt
			_weg(e); _zurueck(e, e.preis + (0 if e.da else e.versand), "Bestellung zurück: " + e.name); neu = true; Events.toast.emit("Bestellung storniert", "%s: Das Moped hast du nicht mehr. Du bekommst dein Geld zurück." % e.name, "info"); abbestellt.emit(e); continue
		if not e.da and f.uhr >= e.kommt_um: e.da = true; neu = true; geliefert.emit(e)
		if e.da and not e.gemeldet and not e in _post: _post.append(e)
	if neu: Game.save(); geaendert.emit()
	_still = _still + .5 if _ruhig() else 0.0; if not _post.is_empty() and _still >= 1.0: _melden()
## Darf das Handy gerade stoeren?
func _ruhig() -> bool:
	if _gesucht > 0 or _mission: return false
	var j := get_tree().get_first_node_in_group("jobs"); return j == null or not j.get("current") is Dictionary or (j.current as Dictionary).is_empty()
func _melden() -> void:
	var l := _post.duplicate(); _post.clear(); for e: Dictionary in l: e.gemeldet = true
	var e: Dictionary = l[0]; var ui := get_tree().get_first_node_in_group("ui"); var daheim: bool = ui != null and ui.has_method("offen") and ui.offen("garage")
	if l.size() == 1: Events.toast.emit("Dein Paket ist da", "%s%s. %s" % [e.name, " für %s" % kurz(e.moped) if e.moped != "" else "", "Pack es aus." if daheim else "Es liegt in deiner Garage."], "nachricht")
	else: Events.toast.emit("%d Pakete sind da" % l.size(), "Pack sie aus." if daheim else "Sie liegen in deiner Garage.", "nachricht")
	_brumm = 2; _brumm_t = 0.0
static func kurz(m: String) -> String: return str(Game.catalog.get("bikes", {}).get(m, {}).get("name", "dein Moped")).trim_prefix("Simson ").trim_prefix("Peugeot ").trim_prefix("Kawasaki ").trim_prefix("Fantic ").trim_prefix("Rieju ")
## Das Handy brummt zweimal in der Hosentasche: Ton (falls vorhanden) und Pad
func _brumme(dt: float) -> void:
	_brumm_t -= dt; if _brumm_t > 0.0: return
	if _brumm == 2: _ton("handy_brummt")
	_brumm -= 1; _brumm_t = .42; for p: int in Input.get_connected_joypads(): Input.start_joy_vibration(p, .35, .1, .24)
func _ton(n: String) -> void: var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s: s.play(n)
