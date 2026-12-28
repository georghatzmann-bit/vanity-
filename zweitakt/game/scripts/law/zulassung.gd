extends RefCounted
## Legal oder illegal: Anmeldung, Eintragung und laufende Verstoesse. Alles statisch, Daten liegen in Game.state.bikes[id].zulassung.
##
##   status(id) -> {art, legal, gruende: Array[String], bis_tag, tage, hinweise, offen: Array[String], nie: Array[String], zu_stark, kennzeichen, ps, ccm, vmax}
##   kosten(id, art, wo) -> int               art: versicherung | gross | eintragung | keine      wo: rathaus | haendler | handy (30 % teurer)
##   angebote(id, wo) -> Array[Dictionary]    fertige Auswahl fuers Menue: {art, titel, text, kosten, aktiv, moeglich, legal_danach, grund}
##   anmelden(id, art, wo, wunsch) -> bool    bezahlt, vergibt das Kennzeichen (cfg.kennzeichen); gleiche Art nochmal = verlaengern
##   abmelden(id) · eintragen(id, wo) -> bool · letzter_grund: String (warum etwas nicht ging) · letzter_text (was das Amt dazu sagt)
##   verstoss(st, ctx) -> Array[Dictionary]   {id, text, schwere 1..3, sicht: Meter, wert, limit}. Beliebig oft aufrufbar (Zeitfilter innen)
##   maengel(id) -> Array[Dictionary]         was eine Kontrolle an Papieren und Umbauten findet (gleiches Format, ohne Zeitfilter)
##   kontrolle(akte, id) -> Dictionary        komplette Kontrolle: rechnet, kassiert, schreibt die Maengelkarte, gibt Schonfrist
##   vorteile(id) -> {lohn, einsatz, sponsoren}   Faktoren fuer Jobs und Wetten
##
## ctx fuer verstoss (alles freiwillig): limit km/h (0 = frei) · nacht · strasse · gehweg · gegenrichtung (bool) · wheelie_meter · dt (s) · id · schonfrist=false (fuer "hart")
## sicht = ab welcher Entfernung die Streife es bemerken kann: 60 Fahrfehler, 20 Kennzeichen/laute Umbauten, 0 = faellt nur bei einer Kontrolle auf.
## chance (0..1, nur abgeschraubte Teile) = so oft faellt es der Streife bei einer Begegnung ueberhaupt auf; gewuerfelt wird in police.gd. Fehlt das Feld: immer.
##
## Vorbild, stark vereinfacht: Simson-Mopeds aus DDR-Produktion duerfen mit kleinem Versicherungskennzeichen 60 km/h fahren. Mehr Hubraum oder
## Leistung macht daraus ein Motorrad: grosses Kennzeichen und Umbauten eintragen lassen. Das hier ist ein Spiel und kein Rechtsrat.
const Dyno := preload("res://scripts/bike/dyno.gd")
const Texte := preload("res://scripts/law/texte.gd")
const Schild := preload("res://scripts/law/kennzeichen.gd")
const Bussgeld := preload("res://scripts/law/bussgeld.gd")

# --- Stellschrauben -----------------------------------------------------------------------------------------------------------
const TAGE := {versicherung = 7, gross = 14}                     ## Spieltage gueltig (1 Spieltag = rund 48 Minuten)
const WARNEN := 2                                                ## so viele Tage vorher erinnern
const PREIS_KLEIN := 59
const PREIS_GROSS := 120                                         ## + PREIS_CCM je cm3
const PREIS_CCM := 0.8
const PREIS_VERLAENGERN := 70                                    ## grosses Kennzeichen verlaengern
const PREIS_TERMIN := 45                                         ## Prueftermin, dazu je Teil 6 % vom Teilepreis (8..90 €)
const PREIS_WUNSCH := 10
const HANDY := 1.3
const SCHONFRIST := 6.0                                          ## Spielstunden nach einer Kontrolle, in denen Papiere/Umbauten nicht nochmal zaehlen
const KLEIN_CCM := 50.9
const KLEIN_KMH := 60.0
## Zeitfilter: [so lange muss es dauern (s), so lange wirkt es nach (s)]
const FILTER := {stoppie = [0.3, 1.5], drift = [0.6, 1.5], gegenspur = [1.8, 1.0], wiese = [2.0, 0.8], laut = [2.5, 1.5], tempo = [1.5, 1.2], licht = [6.0, 0.6], wheelie = [0.0, 2.5], gehweg = [1.5, 1.0], gegenrichtung = [3.0, 1.0], sirene = [0.4, 3.0], unterlicht = [3.0, 0.6], papiere = [1.0, 3.0]}
const TEMPO_AN := 10.0                                           ## erst ab so viel km/h drueber (nach 3 km/h Toleranz)
const TEMPO_AUS := 5.0
const WHEELIE_AB := 12.0                                         ## Meter

# --- Welche Teile brauchen einen Eintrag? Zuerst zaehlt das Feld "eintragung" am Teil, dann diese Tabellen, dann die Wirkung ------
const PFLICHT_SLOTS := ["zylinder", "kurbelwelle", "kopf", "gehaeuse", "membran", "primaer", "vergaser", "luftfilter", "auspuff", "kruemmer", "zuendung", "getriebe", "ritzel", "bremsen", "gabel", "daempfer", "felgen", "lenker", "extra", "motor", "controller", "stabi", "handbremse"]
const FREI_SLOTS := ["musik", "innen", "scheiben", "unterboden", "kolben", "kerze", "kupplung", "kette", "reifen", "sitzbank", "scheinwerfer", "spiegel", "kotfluegel", "kennzeichen", "ruecklicht", "blinker", "gepaeck", "verkleidung", "spoiler", "griffe", "fussrasten",
	"buegel", "tacho", "deko", "design", "hupe", "unterlicht", "lack", "lack2"]
const NIE := {extra = ["nitro"], reifen = ["slick"], auspuff = ["flammen"], hupe = ["sirene"]}      ## gibt es kein Formular fuer
const FREI_TEILE := {felgen = ["schwarz"]}                       ## nur Farbe
const EINZELN := {rei_semi = "frei"}                             ## einzelne Teile, die aus der Reihe fallen (hat gerade noch Profil)
const LAUT := ["auspuff", "kruemmer", "luftfilter", "extra"]     ## sieht oder hoert man im Vorbeifahren
const WIRKUNG := ["ccm", "bmep", "n_port", "res_n", "res_gain", "carb", "luft", "zuend", "n_zuend", "n_welle", "nitro", "rakete", "schub", "turbo", "gaenge", "ritzel", "kranz", "prim", "bremse", "k_v", "k_h", "fw_v", "fw_h"]

## Abgeschraubt oder schlecht zu sehen: fahren darf man damit, die Streife schaut nur etwas oefter hin. Wie oft, steht als "polizei_p" am Teil (parts.json).
const ANBAU := {blinker = ["Keine Blinker", "Blinker"], spiegel = ["Kein Spiegel", "Spiegel"], ruecklicht = ["Kein Rücklicht", "Rücklicht"]}      ## Slot -> [Verstoss, Wort im Hinweis]
const SICHT_ANBAU := 30.0

const NAME := {keine = "Nicht angemeldet", versicherung = "Kleines Kennzeichen", gross = "Großes Kennzeichen"}

static var letzter_grund := ""
static var letzter_text := ""
static var _dran := false
static var _uhr := -1.0
static var _uhr_stand: Dictionary = {}
static var _stand: Dictionary = {}
static var _pr := {}                                             ## Hash der Teile -> Ergebnis von pruefe()
static var _serie := {}
static var _filter := {}                                         ## Moped-Zustand (Instanz) -> Zeitfilter

# ================================================================ Tage und Uhr
static func _anschliessen() -> void:
	if not _dran: _dran = true; Events.time_changed.connect(_zeit); Bussgeld.anschliessen()
	if not is_same(Game.state, _stand): uebernehmen()

## Alle Mopeds des Spielstands nachtragen (alte Staende). Laeuft beim ersten Aufruf je Spielstand von selbst.
static func uebernehmen() -> void:
	_stand = Game.state
	if Game.state.get("bikes") is Dictionary: for id: String in Game.state.bikes: if hat(id): daten(id)

## Spieltag. Fuehrt das Jobs-Modul einen Kalender (Game.state.jobs.tag), gilt der - so zeigen Handy und Rathaus denselben Tag.
static func _kalender() -> Dictionary: return Game.state.jobs if Game.state.get("jobs") is Dictionary and (Game.state.jobs as Dictionary).has("tag") else Game.state
static func tag() -> int: return maxi(1, int(_kalender().get("tag", 1)))
static func _jetzt() -> float: return tag() + fposmod(_uhr if _uhr >= 0.0 else float(Game.state.get("hour", 12.0)), 24.0) / 24.0

static func _zeit(h: float) -> void:
	if not is_same(Game.state, _uhr_stand): _uhr_stand = Game.state; _uhr = h; return       # anderer Spielstand geladen
	var neu := h < _uhr - 6.0; _uhr = h                                                      # gleiche Regel wie in jobs.gd
	if not neu or not Game.state.get("bikes") is Dictionary: return
	if is_same(_kalender(), Game.state): Game.state.tag = tag() + 1
	tag_pruefen.call_deferred()                                                              # erst, wenn auch jobs.gd weitergezaehlt hat

## Einen Tag weiter (nur fuer Tests oder "Schlafen"; im Spiel zaehlt die Uhr von selbst)
static func neuer_tag() -> void: _kalender().tag = tag() + 1; tag_pruefen()

## Erinnert an ablaufende Kennzeichen, genau einmal vorher und einmal danach
static func tag_pruefen() -> void:
	if not Game.state.get("bikes") is Dictionary: return
	for id: String in Game.state.bikes:
		var z := daten(id)
		if z.art == "keine": continue
		var rest := int(z.bis_tag) - tag(); var stufe := 2 if rest < 0 else 1 if rest <= WARNEN else 0
		if stufe <= int(z.get("erinnert", 0)): continue
		z.erinnert = stufe
		if stufe == 2: Events.toast.emit("Kennzeichen abgelaufen", Texte.hole("ablauf_jetzt", {moped = moped_name(id)}), "warn")
		else: Events.toast.emit("Kennzeichen", Texte.hole("ablauf_bald", {moped = moped_name(id), tage = rest + 1}) if rest > 0 else "Dein Kennzeichen für %s gilt nur noch heute." % moped_name(id), "info")

# ================================================================ Daten je Moped (mit Uebernahme alter Spielstaende)
static func moped_name(id: String) -> String: return str((Game.catalog.get("bikes", {}).get(id, {}) as Dictionary).get("name", id.capitalize()))
## Eine 125er (Feld gross_kmh im Katalog) hat ab Werk ein großes Kennzeichen; ein kleines gibt es für sie nicht
static func gross_ab_werk(id: String) -> bool: return (Game.catalog.get("bikes", {}).get(id, {}) as Dictionary).has("gross_kmh")
## Der Rocks (Feld nur_klein) hat nur das kleine Kennzeichen; ist er schneller, gibt es gar keine Erlaubnis
static func nur_klein(id: String) -> bool: return bool((Game.catalog.get("bikes", {}).get(id, {}) as Dictionary).get("nur_klein", false))
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
static func hat(id: String) -> bool: return Game.state.get("bikes") is Dictionary and Game.state.bikes.get(id) is Dictionary

static func _startmoped(id: String) -> bool:                                             # das Moped, mit dem das Spiel anfing (Game.state.start), ist schon angemeldet
	var s: Variant = Game.state.get("start"); if s is Dictionary: return id == str(s.get("moped", "s51"))
	var b: Dictionary = Game.catalog.get("bikes", {}); var umsonst := false
	for k: String in b: umsonst = umsonst or float(b[k].get("price", 1)) <= 0.0
	return float((b.get(id, {}) as Dictionary).get("price", 1)) <= 0.0 if umsonst else id == "s51"

## Eintrag des Mopeds. Fehlt er (alter Spielstand, neuer Kauf), wird er angelegt: Das Startmoped gilt als angemeldet, jedes andere nicht.
static func daten(id: String) -> Dictionary:
	_anschliessen()
	var c: Dictionary = Game.state.bikes[id]; var z: Variant = c.get("zulassung")
	if z is Dictionary and (z as Dictionary).has("bis_tag") and TAGE.has(str(z.art)) or z is Dictionary and str(z.get("art", "")) == "keine" and (z as Dictionary).has("bis_tag"):
		if not z.get("eingetragen") is Array: z.eingetragen = []
		return z
	var akte := Bussgeld._akte(); var start := _startmoped(id) and not bool(akte.get("start", false)); if start: akte.start = true       # das Geschenk gibt es je Spielstand nur einmal
	var k: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}
	var art := "gross" if gross_ab_werk(id) else "versicherung"; var text := str(k.get("text", "")); var n := {art = art if start else "keine", bis_tag = tag() - 1 + int(TAGE[art]) if start else 0, eingetragen = [], letztes = text}
	if start:
		if not bool(Schild.pruefen(text, art).ok): text = Schild.neu(art) if art == "gross" else Schild.START
		n.letztes = text
	else: text = ""
	c.kennzeichen = {text = text, farbe = "schwarz" if start and art == "gross" else str(k.get("farbe", "blau")) if str(k.get("farbe", "")) in Schild.FARBEN else "blau"}
	c.zulassung = n; return n

# ================================================================ Technik: Was ist verbaut, wie stark ist es?
## "frei" | "pflicht" (eintragen lassen) | "nie" (nicht eintragbar)
static func regel(p: Dictionary, serie := {}) -> String:
	if p.is_empty(): return "frei"
	var slot := str(p.get("slot", "")); var id := str(p.get("id", "")); var v := str(p.get("visual", ""))
	if str(serie.get(slot, "")) == id: return "frei"
	if p.has("eintragung") and p.eintragung != null:
		var e: Variant = p.eintragung
		if e is bool: return "pflicht" if e else "frei"
		if e is float or e is int: return "frei" if float(e) == 0.0 else "nie" if float(e) < 0.0 else "pflicht"
		var s := str(e).to_lower().strip_edges()
		if s in ["frei", "nein", "ohne", "optik", "false", "0"]: return "frei"
		if s in ["nie", "nicht", "verboten", "unmoeglich", "unmöglich", "illegal"]: return "nie"
		if s != "": return "pflicht"
	if EINZELN.has(id): return EINZELN[id]
	for n: String in NIE.get(slot, []): if v == n or n in id: return "nie"
	if v in (FREI_TEILE.get(slot, []) as Array) or slot in FREI_SLOTS: return "frei"
	if slot in PFLICHT_SLOTS: return "frei" if v == "ohne" or (v in ["", "stock"] and int(p.get("level", 0)) == 0 and float(p.get("price", 0)) <= 0.0) else "pflicht"
	for m: String in p.get("mods", {}): for w: String in WIRKUNG: if m.begins_with(w): return "pflicht"      # unbekannter Slot: Wirkung entscheidet
	return "frei"

static func _serienwerte(bike: String) -> Dictionary:
	if not _serie.has(bike): _serie[bike] = _werte(Game.stock_config(bike))
	return _serie[bike]
static func _werte(cfg: Dictionary) -> Dictionary:
	# ohne Feineinstellung (cfg.setup): Ein Serienmoped bleibt legal, auch wenn man an der Duese dreht
	var s: Dictionary = Dyno.stats({bike = cfg.get("bike", "s51"), parts = cfg.get("parts", {})}); return {ps = float(s.get("ps", 0.0)), ccm = float(s.get("ccm", 50.0)), vmax = float(s.get("vmax", 0.0))}

## Technische Pruefung einer Zusammenstellung (auch fuer Mopeds, die man noch nicht hat). Ergebnis wird gemerkt, solange sich nichts aendert.
## So schnell darf es mit dem kleinen Kennzeichen sein: 60, neuere Mopeds (Feld klein_kmh im Katalog) 45
static func _klein_kmh(bike: String) -> float: return float((Game.catalog.get("bikes", {}).get(bike, {}) as Dictionary).get("klein_kmh", KLEIN_KMH))
static func pruefe(cfg: Dictionary, eingetragen: Array = []) -> Dictionary:
	var bike := str(cfg.get("bike", "s51")); var teile: Dictionary = cfg.get("parts", {}); var h := hash([bike, teile, eingetragen])
	if _pr.has(h): return _pr[h]
	var serie: Dictionary = (Game.catalog.get("bikes", {}).get(bike, {}) as Dictionary).get("stock", {})
	var r := {offen = [], nie = [], laut = false, ohne_schild = false, sirene = false, unterlicht = false, leistung = false, anbau = [], fehlt = [], schild_p = 1.0}
	for slot: String in teile:
		var p: Dictionary = Game.part(str(teile[slot]))
		if p.is_empty(): continue
		var v := str(p.get("visual", ""))
		match slot:
			"kennzeichen":
				r.ohne_schild = v == "ohne" or str(p.id).ends_with("_ohne"); var q := float((p.get("mods", {}) as Dictionary).get("polizei_p", 0.0))
				if r.ohne_schild: r.schild_p = q if q > 0.0 else 1.0
				elif q > 0.0: r.anbau.append({id = "lesbar", text = "Kennzeichen schlecht zu lesen", wort = "", p = q})
			"blinker", "spiegel", "ruecklicht": if v == "ohne":
				if slot == "blinker" and gross_ab_werk(bike): r.fehlt.append("Blinker")      # an einer 125er sind sie Pflicht
				r.anbau.append({id = slot, text = ANBAU[slot][0], wort = ANBAU[slot][1], p = float((p.get("mods", {}) as Dictionary).get("polizei_p", 0.1))})
			"hupe": r.sirene = v == "sirene" or "sirene" in str(p.id)
			"unterlicht": r.unterlicht = v != "ohne" and v != "" and not str(p.id).ends_with("_ohne")
		var g := regel(p, serie)
		if g == "nie": r.nie.append(p); r.laut = r.laut or (slot in LAUT)
		elif g == "pflicht" and not str(p.id) in eingetragen: r.offen.append(p); r.laut = r.laut or (slot in LAUT)
	var w := _werte(cfg); var s := _serienwerte(bike); r.merge(w)
	r.zu_stark = w.ccm > KLEIN_CCM or w.ps > s.ps * 1.06 + 0.15 or w.vmax > maxf(_klein_kmh(bike), s.vmax) + 3.0
	if _pr.size() > 80: _pr.clear()
	_pr[h] = r; return r

static func _namen(l: Array) -> Array[String]:
	var o: Array[String] = []; for p: Dictionary in l: o.append(str(p.get("name", p.get("id", "Teil"))))
	return o
static func _kette(l: Array[String], n := 3) -> String:
	if l.size() <= n: return ", ".join(l)
	return ", ".join(l.slice(0, n)) + " und %d weitere" % (l.size() - n)
static func _komma(x: float) -> String: return (String.num(x, 1) if absf(x - roundf(x)) > 0.04 else str(roundi(x))).replace(".", ",")

# ================================================================ Status und Preise
static func status(id: String) -> Dictionary:
	var g: Array[String] = []; var h: Array[String] = []
	if not hat(id): g.append("Dieses Moped gehört dir nicht."); return {art = "keine", legal = false, gruende = g, bis_tag = 0, tage = 0, hinweise = h, offen = [], nie = [], zu_stark = false, kennzeichen = "", ps = 0.0, ccm = 0.0, vmax = 0.0}
	var z := daten(id); var c: Dictionary = Game.state.bikes[id]; var p := pruefe(c, z.eingetragen); var art := str(z.art); var rest := int(z.bis_tag) - tag()
	var offen := _namen(p.offen); var nie := _namen(p.nie)
	if art == "keine": g.append(Fahrzeug.text("Das Moped ist nicht angemeldet.", id))
	else:
		if rest < 0: g.append("Das Kennzeichen ist abgelaufen.")
		elif rest <= WARNEN: h.append("Das Kennzeichen gilt nur noch heute." if rest == 0 else "Das Kennzeichen gilt nur noch %d Tage." % (rest + 1))
		if p.ohne_schild: g.append(Fahrzeug.text("Am Moped hängt kein Kennzeichen.", id))
		if art == "versicherung" and p.zu_stark and Game.stufenlos(id): g.append("Erlaubt ist er nur als Roller mit 50 cm³ und %d km/h. Er hat aber %s cm³, %s PS und fährt %d. Mit Serienteilen ist er legal." % [roundi(_klein_kmh(id)), _komma(p.ccm), _komma(p.ps), roundi(p.vmax)])
		elif art == "versicherung" and p.zu_stark and nur_klein(id): g.append("Zu schnell: %d km/h, erlaubt sind %d. Stell den Chip auf Serie, dann passt es wieder." % [roundi(p.vmax), roundi(_klein_kmh(id))] if p.vmax > _klein_kmh(id) + 3.0 else "Zu stark: %s PS, das ist kein Leichtfahrzeug mehr." % _komma(p.ps))
		elif art == "versicherung" and p.zu_stark: g.append("Zu schnell für das kleine Kennzeichen: %d km/h, erlaubt sind %d." % [roundi(p.vmax), roundi(_klein_kmh(id))] if Game.elektrisch(id) else "Zu stark für das kleine Kennzeichen: %s PS, %s cm³, %d km/h." % [_komma(p.ps), _komma(p.ccm), roundi(p.vmax)])
		if not offen.is_empty(): g.append("Nicht eingetragen: %s." % _kette(offen))
		if not nie.is_empty(): g.append("Auf der Straße nie erlaubt: %s." % _kette(nie))
		if not p.fehlt.is_empty(): g.append("Fehlt und ist Pflicht: %s." % ", ".join(p.fehlt))
	if p.unterlicht: h.append("Das Unterlicht ist nur im Stand erlaubt.")
	var ab: Array[String] = []; for x: Dictionary in p.anbau: if x.wort != "" and not (x.id == "blinker" and not p.fehlt.is_empty()): ab.append(x.wort)
	if not ab.is_empty(): h.append("Abgeschraubt: %s. Die Streife schaut etwas öfter hin." % ", ".join(ab))
	return {art = art, legal = g.is_empty(), gruende = g, bis_tag = int(z.bis_tag), tage = maxi(0, rest + 1) if art != "keine" else 0, hinweise = h, offen = offen, nie = nie, zu_stark = p.zu_stark, kennzeichen = str((c.get("kennzeichen", {}) as Dictionary).get("text", "")), ps = p.ps, ccm = p.ccm, vmax = p.vmax}

static func _aufschlag(x: float, wo: String) -> int: return int(ceilf(x * HANDY - 0.001)) if wo == "handy" else roundi(x)

static func kosten(id: String, art: String, wo := "rathaus") -> int:
	if not hat(id): return 0
	var z := daten(id); var p := pruefe(Game.state.bikes[id], z.eingetragen)
	match art:
		"versicherung": return _aufschlag(PREIS_KLEIN, wo)
		"gross": return _aufschlag(PREIS_VERLAENGERN if z.art == "gross" else roundf((PREIS_GROSS + PREIS_CCM * p.ccm) / 5.0) * 5.0, wo)
		"eintragung":
			if p.offen.is_empty(): return 0
			var s := float(PREIS_TERMIN); for t: Dictionary in p.offen: s += clampf(roundf(float(t.get("price", 0)) * 0.06), 8.0, 90.0)
			return _aufschlag(s, wo)
	return 0

## Auswahl fuer Rathaus-, Haendler- und Handy-Menue
static func angebote(id: String, wo := "rathaus") -> Array[Dictionary]:
	var o: Array[Dictionary] = []
	if not hat(id): return o
	var z := daten(id); var p := pruefe(Game.state.bikes[id], z.eingetragen); var geld := int(Game.state.get("money", 0)); var sauber: bool = p.offen.is_empty() and p.nie.is_empty() and p.fehlt.is_empty() and not p.ohne_schild
	var gilt := int(z.bis_tag) >= tag()
	for art: String in ["gross"] if gross_ab_werk(id) else ["versicherung"] if nur_klein(id) else ["versicherung", "gross"]:
		var k := kosten(id, art, wo); var da: bool = z.art == art; var gross := art == "gross"
		var strom: bool = Game.elektrisch(id); var text := ("Für alles, was schneller ist" if strom else "Für Leichtkrafträder wie dieses" if gross_ab_werk(id) else "Für Umbauten und mehr als 50 cm³") + ". Gilt %d Tage. Umbauten müssen eingetragen sein." % TAGE.gross if gross else (Fahrzeug.text("Für E-Mopeds bis %d km/h", id) % roundi(_klein_kmh(id)) if strom else "Für Serienmopeds bis 50 cm³") + ". Gilt %d Tage. Günstig und einfach." % TAGE.versicherung
		var grund := "" if geld >= k else "Dir fehlen %d €." % (k - geld)
		if grund == "" and not gross and p.zu_stark: grund = Fahrzeug.text("Dein Moped", id) + " ist dafür zu %s. Das Schild bekommst du, legal bist du damit nicht." % ("schnell" if strom else "stark")
		o.append({art = art, titel = NAME[art] + (" verlängern" if da else ""), text = text, kosten = k, aktiv = da and gilt, moeglich = geld >= k, legal_danach = sauber and (gross or not p.zu_stark), grund = grund})
	if not p.offen.is_empty() or not p.nie.is_empty():
		var k := kosten(id, "eintragung", wo); var hindernis := "Vorher abbauen: %s." % _kette(_namen(p.nie)) if not p.nie.is_empty() else "Er ist zu schnell. Stell den Chip auf Serie." if nur_klein(id) and p.zu_stark else "Melde dein Moped erst groß an." if z.art == "versicherung" and p.zu_stark else ""
		o.append({art = "eintragung", titel = "Umbauten eintragen", text = "Prüftermin für %d %s: %s." % [p.offen.size(), "Teil" if p.offen.size() == 1 else "Teile", _kette(_namen(p.offen))] if not p.offen.is_empty() else "Es gibt nichts einzutragen.",
			kosten = k, aktiv = false, moeglich = hindernis == "" and geld >= k and not p.offen.is_empty(), legal_danach = hindernis == "" and z.art != "keine" and gilt and p.fehlt.is_empty() and not p.ohne_schild, grund = hindernis if hindernis != "" else "" if geld >= k else "Dir fehlen %d €." % (k - geld)})
	if z.art != "keine": o.append({art = "keine", titel = "Abmelden", text = "Kostet nichts. Danach fährst du ohne Kennzeichen.", kosten = 0, aktiv = false, moeglich = true, legal_danach = false, grund = ""})
	return o

# ================================================================ Handeln
static func _nein(grund: String, text := "") -> bool: letzter_grund = grund; letzter_text = text if text != "" else grund; return false

static func _zahlen(k: int, wofuer: String) -> bool:
	var geld := int(Game.state.get("money", 0))
	if geld < k: return _nein("Das kostet %d €. Dir fehlen %d €." % [k, k - geld], Texte.hole("geld_fehlt", {preis = k, geld = geld, fehlt = k - geld}))
	if k > 0: Bussgeld.beschriften(wofuer, "amt"); return Game.pay(k)
	return true

static func anmelden(id: String, art: String, wo := "rathaus", wunsch := "") -> bool:
	letzter_grund = ""; letzter_text = ""
	if not hat(id): return _nein("Dieses Moped gehört dir nicht.")
	if art == "keine": abmelden(id); return true
	if art == "gross" and nur_klein(id): return _nein("Ein großes Kennzeichen gibt es für dieses Auto nicht. Mit Serien-Chip reicht das kleine.")
	if not TAGE.has(art): return _nein("Diese Anmeldung gibt es nicht.")
	var z := daten(id); var c: Dictionary = Game.state.bikes[id]; var k := kosten(id, art, wo); var text := ""
	if wunsch.strip_edges() != "":
		var w := Schild.pruefen(wunsch, art)
		if not bool(w.ok): return _nein(str(w.grund))
		if str(w.text) in _belegt(id): return _nein("Dieses Kennzeichen hängt schon an einem anderen Moped von dir.")
		text = w.text; k += PREIS_WUNSCH
	if not _zahlen(k, "Anmeldung " + moped_name(id)): return false
	var alt := str((c.get("kennzeichen", {}) as Dictionary).get("text", "")); var verlaengert: bool = z.art == art
	# ohne Wunsch: die bisherige Nummer behalten, wenn sie zur Art passt, sonst eine neue vergeben
	if text == "": for t: String in [alt, str(z.get("letztes", ""))]:
		var q := Schild.pruefen(t, art)
		if text == "" and bool(q.ok) and not str(q.text) in _belegt(id): text = q.text
	if text == "": text = Schild.neu(art, _belegt(id))
	var farbe := str((c.get("kennzeichen", {}) as Dictionary).get("farbe", "blau"))
	if art == "gross": farbe = "schwarz"
	elif verlaengert: farbe = Schild.naechste_farbe(farbe)
	elif not (z.art == "keine" and farbe in Schild.FARBEN): farbe = "blau"
	z.bis_tag = (maxi(int(z.bis_tag), tag() - 1) if verlaengert else tag() - 1) + int(TAGE[art]); z.art = art; z.letztes = text; z.erase("karte_bis"); z.erase("erinnert")
	c.kennzeichen = {text = text, farbe = farbe}
	letzter_text = Texte.hole("rathaus_verlaengert" if verlaengert else "rathaus_gross" if art == "gross" else "rathaus_klein", {text = text})
	Events.bike_config_changed.emit(); return true

static func _belegt(ausser: String) -> Array:
	_anschliessen(); var o := []; for b: String in Game.state.bikes: if b != ausser and Game.state.bikes[b].get("kennzeichen") is Dictionary: o.append(str(Game.state.bikes[b].kennzeichen.get("text", "")))
	return o

## Eintragungen bleiben in den Papieren stehen, das Kennzeichen kommt ab.
static func abmelden(id: String) -> void:
	letzter_grund = ""; letzter_text = ""
	if not hat(id): return
	var z := daten(id); var c: Dictionary = Game.state.bikes[id]
	if z.art == "keine": return
	var k: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}
	if str(k.get("text", "")) != "": z.letztes = str(k.text)
	z.art = "keine"; z.bis_tag = 0; c.kennzeichen = {text = "", farbe = str(k.get("farbe", "blau"))}
	letzter_text = Texte.hole("rathaus_abmelden"); Events.bike_config_changed.emit()

## Prueftermin: traegt alle verbauten Teile ein. Eingetragene Teile bleiben eingetragen, auch wenn man sie zwischendurch ausbaut.
static func eintragen(id: String, wo := "rathaus") -> bool:
	letzter_grund = ""; letzter_text = ""
	if not hat(id): return _nein("Dieses Moped gehört dir nicht.")
	var z := daten(id); var p := pruefe(Game.state.bikes[id], z.eingetragen)
	if not p.nie.is_empty(): return _nein("Vorher abbauen: %s." % _kette(_namen(p.nie)), Texte.hole("tuev_nein", {teil = _namen(p.nie)[0]}))
	if p.zu_stark and nur_klein(id): return _nein("Er ist zu schnell. Stell den Chip auf Serie, dann trägt der Prüfer den Rest ein.")
	if z.art == "versicherung" and p.zu_stark: return _nein("Zu stark für das kleine Kennzeichen. Melde dein Moped erst groß an.", Texte.hole("tuev_zu_stark", {ps = _komma(p.ps)}))
	if p.offen.is_empty(): letzter_text = "Alles schon eingetragen. Heute kostet das nichts."; return true
	if not _zahlen(kosten(id, "eintragung", wo), "Umbauten eintragen"): return false
	var l: Array = (z.eingetragen as Array).duplicate(); for t: Dictionary in p.offen: l.append(str(t.id))
	z.eingetragen = l; letzter_text = Texte.hole("tuev_ok"); Events.bike_config_changed.emit(); return true

## Beides soll sich lohnen: legal = bester Lohn und Sponsoren, illegal = keine Gebuehren und hoehere Einsaetze.
static func vorteile(id: String) -> Dictionary:
	var l: bool = status(id).legal; return {legal = l, lohn = 1.2 if l else 1.0, einsatz = 1.0 if l else 1.5, sponsoren = l, text = Texte.hole("legal" if l else "illegal")}

# ================================================================ Verstoesse
static func _v(id: String, text: String, schwere: int, sicht: float, wert := 0.0) -> Dictionary: return {id = id, text = text, schwere = schwere, sicht = sicht, wert = wert}

static func maengel(id: String) -> Array[Dictionary]:
	var o: Array[Dictionary] = []
	if not hat(id): return o
	var z := daten(id); var c: Dictionary = Game.state.bikes[id]; var p := pruefe(c, z.eingetragen); var leer := str((c.get("kennzeichen", {}) as Dictionary).get("text", "")) == ""
	if z.art == "keine": o.append(_v("anmeldung", "Nicht angemeldet", 3, 20.0 if leer else 8.0))
	elif int(z.bis_tag) < tag(): o.append(_v("ablauf", "Kennzeichen abgelaufen", 2, 12.0))
	if p.ohne_schild or (z.art == "keine" and leer):
		var k := _v("kennzeichen", "Kein Kennzeichen", 2, 20.0); o.append(k)
		if z.art != "keine": k.chance = p.schild_p                                             # angemeldet, nur abgeschraubt: faellt nicht jedes Mal auf
	for x: Dictionary in p.anbau: var a := _v(x.id, x.text, 1, SICHT_ANBAU); a.chance = x.p; o.append(a)
	var klein: bool = z.art == "versicherung" and p.zu_stark
	if klein or not p.offen.is_empty() or not p.nie.is_empty():
		var schlimm: bool = klein or not p.nie.is_empty()
		o.append(_v("umbau", "Zu stark für das kleine Kennzeichen" if klein and p.offen.is_empty() and p.nie.is_empty() else "Umbauten nicht eingetragen", 3 if schlimm else 2, 20.0 if p.laut else 0.0))
	return o

## Laufende Verstoesse. st = BikeState, ctx siehe oben. Kurze Ausrutscher zaehlen nicht, beendete wirken kurz nach.
static func verstoss(st: Object, ctx: Dictionary = {}) -> Array[Dictionary]:
	var o: Array[Dictionary] = []; var id := str(ctx.get("id", Game.state.get("current", "")))
	if st == null or not hat(id): return o
	var z := daten(id); var key := st.get_instance_id(); var jetzt := Time.get_ticks_msec()
	if not _filter.has(key):
		if _filter.size() > 8: _filter.clear()
		_filter[key] = {t = jetzt, an = {}, nach = {}, wert = 0.0, limit = 50.0, meter = 0.0}
	var f: Dictionary = _filter[key]
	var dt := float(ctx.get("dt", minf((jetzt - int(f.t)) * 0.001, 0.5))); f.t = jetzt
	var kmh := absf(float(st.speed)) * 3.6; var auf: bool = not bool(st.crashed); var strasse: bool = bool(ctx.get("strasse", true)) and auf; var gehweg: bool = bool(ctx.get("gehweg", false)) and auf
	var limit := float(ctx.get("limit", 50.0)); var drueber := kmh - 3.0 - limit; var nacht := bool(ctx.get("nacht", false)); var rollt := kmh > 6.0
	# Tempo: an ab +10, aus erst unter +5; gemerkt wird der hoechste Wert
	var zu := strasse and limit > 0.0 and drueber > (TEMPO_AUS if _aktiv(f, "tempo") else TEMPO_AN)
	if _filtern(f, "tempo", zu, dt):
		if zu: f.wert = maxf(f.wert, drueber); f.limit = limit
		var s := 3 if f.wert > 40.0 else 2 if f.wert > 20.0 else 1; var v := _v("tempo", "%d km/h zu schnell" % roundi(f.wert), s, 60.0, float(roundi(f.wert))); v.limit = f.limit; v.kmh = float(roundi(f.wert + 3.0 + f.limit)); o.append(v)
	elif not zu: f.wert = 0.0
	if _filtern(f, "gegenrichtung", strasse and rollt and bool(ctx.get("gegenrichtung", false)), dt): o.append(_v("gegenrichtung", "Falsche Richtung", 2, 60.0))
	if _filtern(f, "gehweg", gehweg and rollt, dt): o.append(_v("gehweg", "Auf dem Gehweg", 2, 60.0))
	var m := float(ctx.get("wheelie_meter", 0.0)); var hoch := m >= WHEELIE_AB and (strasse or gehweg)
	if _filtern(f, "wheelie", hoch, dt): f.meter = maxf(f.meter, m if hoch else 0.0); o.append(_v("wheelie", "Wheelie auf der Straße", 3 if f.meter >= 60.0 else 2, 60.0, float(roundi(f.meter))))
	else: f.meter = 0.0
	if _filtern(f, "stoppie", strasse and rollt and bool(st.stoppie), dt): o.append(_v("stoppie", "Hinterrad in der Luft", 1, 60.0))
	if _filtern(f, "drift", strasse and kmh > 12.0 and (absf(float(st.slip_side)) > 2.4 or absf(float(st.spin_r)) > 5.0), dt): o.append(_v("drift", "Quer durch die Kurve", 1, 60.0))
	if _filtern(f, "gegenspur", strasse and rollt and bool(ctx.get("gegenspur", false)), dt): o.append(_v("gegenspur", "Auf der Gegenspur", 2, 60.0))
	if _filtern(f, "wiese", auf and kmh > 10.0 and bool(ctx.get("wiese", false)), dt): o.append(_v("wiese", "Quer über die Wiese", 1, 40.0))
	if _filtern(f, "licht", nacht and (strasse or gehweg) and rollt and not bool(st.headlight), dt): o.append(_v("licht", "Nachts ohne Licht", 1, 60.0))
	var p := pruefe(Game.state.bikes[id], z.eingetragen)
	if _filtern(f, "sirene", p.sirene and bool(st.horn) and (strasse or gehweg), dt): o.append(_v("sirene", "Sirene benutzt", 2, 60.0))
	if _filtern(f, "laut", p.laut and strasse and limit > 0.0 and limit <= 50.0 and float(st.rpm) > 0.78 * float(st.rpm_max) and float(st.throttle) > 0.5, dt): o.append(_v("laut", "Sehr laut im Ort", 1, 45.0))
	# Papiere und Bauzustand zaehlen nur auf oeffentlicher Strasse und nicht waehrend der Schonfrist nach einer Kontrolle
	var schon: bool = bool(ctx.get("schonfrist", true)) and float(z.get("karte_bis", 0.0)) > _jetzt()
	if _filtern(f, "unterlicht", p.unterlicht and nacht and rollt and strasse and not schon, dt): o.append(_v("unterlicht", "Unterlicht während der Fahrt", 1, 60.0))
	if _filtern(f, "papiere", (strasse or gehweg) and rollt and not schon, dt): o.append_array(maengel(id))
	if o.size() > 1: o.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.schwere > b.schwere)
	return o

static func _aktiv(f: Dictionary, k: String) -> bool: return float(f.nach.get(k, 0.0)) > 0.0
static func _filtern(f: Dictionary, k: String, da: bool, dt: float) -> bool:
	var r: Array = FILTER[k]; var a := float(f.an.get(k, 0.0)); var n := float(f.nach.get(k, 0.0))
	if da:
		a = minf(a + dt, float(r[0]))
		if a >= float(r[0]) - 0.001 or n > 0.0: n = float(r[1])      # laeuft der Verstoss schon, haelt ihn jeder Treffer wach
	else: a = maxf(0.0, a - dt * 2.0); n = maxf(0.0, n - dt)
	f.an[k] = a; f.nach[k] = n; return n > 0.0

## Zeitfilter leeren (nach Kontrolle, Teleport, Mopedwechsel)
static func vergessen() -> void: _filter.clear()

## Eine komplette Kontrolle. akte = was die Streife gesehen hat (Bussgeld.sammeln). Papiere und Umbauten schaut sie immer an.
## {sauber, verwarnung, summe, bezahlt, offen, raten, posten, hallo, tschuess, karte: String (mehrzeilig), text: String}
static func kontrolle(akte: Array = [], id := "") -> Dictionary:
	if id == "": id = str(Game.state.get("current", ""))
	var a := Bussgeld._akte(); var liste := Bussgeld.sammeln(akte, maengel(id)); var b := Bussgeld.berechnen(liste); var erste := int(a.get("kontrollen", 0)) == 0
	a.kontrollen = int(a.get("kontrollen", 0)) + 1; vergessen()
	var o := {sauber = liste.is_empty(), verwarnung = false, summe = int(b.summe), bezahlt = 0, offen = Bussgeld.offen(), raten = false, posten = b.posten, hallo = Texte.hole("kontrolle_hallo"), tschuess = Texte.hole("kontrolle_tschuess"), karte = "", text = ""}
	if o.sauber: a.sauber = int(a.get("sauber", 0)) + 1; o.text = Texte.hole("kontrolle_sauber"); return o
	if hat(id): daten(id).karte_bis = _jetzt() + SCHONFRIST / 24.0
	var leicht := true; for v: Dictionary in liste: leicht = leicht and int(v.schwere) <= 1
	if leicht and (erste or str(Game.regel("polizei")) == "locker" and int(a.kontrollen) % 2 == 1): o.verwarnung = true; o.summe = 0; o.text = Texte.hole("verwarnung")          # Kleinkram: beim ersten Mal kostenlos, mit der lockeren Streife jedes zweite Mal
	else:
		var k := Bussgeld.kassieren(o.summe); o.bezahlt = k.bezahlt; o.offen = k.offen; o.raten = k.raten; o.text = k.text
	var z := PackedStringArray(["MÄNGELKARTE"])
	for p: Dictionary in o.posten: z.append("• %s%s" % [p.spruch, "" if o.verwarnung else "  %d €" % p.betrag])
	z.append("Verwarnung: 0 €" if o.verwarnung else "Zusammen: %d €" % o.summe); z.append(Texte.hole("karte_fuss")); o.karte = "\n".join(z); return o
