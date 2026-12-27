extends RefCounted
## KARTE UND GELD fuer den McDonald's (data/mcd_karte.json, nur Text und Preise). Alles statisch.
##   sache(nr) -> {nr, rubrik, name, satz, ct, menue_ct?, aktion?, teile? | form, bau?} · rubriken() -> [Name] ohne leere · liste(rubrik) -> [sache] · da(nr) Aktion noch gueltig?
##   Eine Bestellung ist ueberall eine flache Liste von nr (Big Mac Menue = [11, 35, 44]). nr + 100 = grosses Getraenk. teile(nr) loest Sachen auf, die aus mehreren Teilen bestehen
##   flaeche(nr) wie viel Platz es auf dem Tablett braucht (Dips 0, Teilen-Schachtel 2) · passt(sachen) -> bool · stufen(nr) wie oft man abbeissen kann
##   euro(ct) -> "7,49 €" · preis(nrs, gross) Preis einer Zeile (Menue mit Beilage, Getraenk, Sosse)
##   GELD MIT CENT: Das Konto zaehlt ganze Euro. Der Rest unter einem Euro steht in Game.state.mcd_ct (0..99) und wird beim naechsten Kauf mitgezaehlt, dann stimmt die Summe auf den Cent.
##   reicht(ct) · fehlt(ct) Euro, die fehlen · zahle(ct) -> bool · erstatte(ct)
const DATEI := "res://data/mcd_karte.json"
static var _d := {}; static var _nach := {}
static func daten() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string(DATEI))
		for s: Dictionary in _d.sachen:
			s.nr = int(s.nr); s.ct = int(s.ct); if s.has("menue_ct"): s.menue_ct = int(s.menue_ct)
			if s.has("teile"): s.teile = (s.teile as Array).map(func(x: Variant) -> int: return int(x))
			_nach[s.nr] = s
	return _d
static func sache(nr: int) -> Dictionary: daten(); return _nach.get(nr % 100, {})
static func name_(nr: int) -> String: return str(sache(nr).get("name", "?"))
static func form(nr: int) -> String: return str(sache(nr).get("form", ""))
static func gibt(nr: int) -> bool: daten(); return nr > 0 and nr < 200 and _nach.has(nr % 100)
## Aktionssachen verschwinden nach dem letzten Tag von selbst
static func aktion() -> bool: var a: Dictionary = daten().aktion; var h := Time.get_date_string_from_system(); return h >= str(a.von) and h <= str(a.bis)
static func da(nr: int) -> bool: return gibt(nr) and (not sache(nr).get("aktion", false) or aktion())
static func liste(rubrik: String) -> Array: return (daten().sachen as Array).filter(func(s: Dictionary) -> bool: return s.rubrik == rubrik and da(s.nr))
static func rubriken() -> Array: return (daten().rubriken as Array).filter(func(r: String) -> bool: return not liste(r).is_empty())
static func teile(nr: int) -> Array: var s := sache(nr); return (s.teile as Array).duplicate() if s.has("teile") else [nr]
static func flach(l: Array) -> Array:
	var o := []; for nr: Variant in l: o.append_array(teile(int(nr)))
	return o
static func flaeche(nr: int) -> int: return {schale_dip = 0, schachtel_gross = 2}.get(form(nr), 1)
static func passt(l: Array) -> bool:
	var f := 0; var dips := 0
	for nr: int in flach(l): var x := flaeche(nr); f += x; if x == 0: dips += 1
	return f <= int(daten().tablett_hoechstens) and dips <= int(daten().dips_hoechstens)
## Bissen, Schlucke oder Griffe, bis nichts mehr da ist
static func stufen(nr: int) -> int:
	match form(nr):
		"schachtel_burger", "papier_burger", "huelle_wrap": return 5
		"becher_kalt", "becher_klar", "becher_klar_sahne", "flasche": return 5
		"becher_heiss", "huelle_tasche": return 4
		"tuete_pommes_s": return 4
		"schuette_pommes_m", "becher_eis", "schale_salat": return 6
		"schuette_pommes_l": return 7
		"schachtel_nuggets": return 9 if nr % 100 == 29 else 6
		"schachtel_snack": return 5
		"schachtel_gross": return 10
		"tuete_klein": return 1
	return 0          # Dip: nur zum Tunken
## Preis einer Zeile im Warenkorb: [11, 35, 44, 40] = Big Mac Menue mit Ketchup, [23er Teile] = McSmart Menue, [44] = einzeln
static func preis(nrs: Array, gross := false) -> int:
	if nrs.is_empty(): return 0
	var l := nrs.map(func(x: Variant) -> int: return int(x)); var ct := -1; var ab := 1
	for s: Dictionary in daten().sachen: if s.has("teile") and l.size() == s.teile.size() and l.slice(0, -1) == (s.teile as Array).slice(0, -1): return int(s.ct)
	var a := sache(l[0]); if l.size() >= 3 and a.has("menue_ct"): ct = int(a.menue_ct) + (int(daten().menue.gross_aufpreis_ct) if gross else 0); ab = 3
	else: ct = int(a.get("ct", 0))
	for i in range(ab, l.size()): ct += int(sache(l[i]).get("ct", 0))
	return ct
static func euro(ct: int) -> String: return "%s%d,%02d €" % ["−" if ct < 0 else "", absi(ct) / 100, absi(ct) % 100]

# ------------------------------------------------------------------ Geld
static func rest() -> int: return clampi(int(Game.state.get("mcd_ct", 0)), 0, 99)
static func fehlt(ct: int) -> int: return maxi(0, (rest() + ct) / 100 - int(Game.state.get("money", 0)))
static func reicht(ct: int) -> bool: return fehlt(ct) == 0
static func _kasse() -> Node: return Game.get_tree().get_first_node_in_group("economy") if Game.is_inside_tree() else null
static func zahle(ct: int) -> bool:
	if ct <= 0 or not reicht(ct): return false
	var s := rest() + ct; var e := _kasse(); if e == null or s >= 100 and not e.bezahle(s / 100, "McDonald's", "essen"): return false
	Game.state.mcd_ct = s % 100; return true
static func erstatte(ct: int) -> void:
	if ct <= 0: return
	var s := rest() - ct; var euro_ := 0; if s < 0: euro_ = ceili(-s / 100.0); s += euro_ * 100
	var e := _kasse(); if e and euro_ > 0: e._buche(euro_, "McDonald's: Geld zurück", "essen")
	elif euro_ > 0: Game.add_money(euro_)
	Game.state.mcd_ct = s
