extends RefCounted
## Kennzeichen-Texte: pruefen, vergeben, Farbe des Versicherungsjahrs. Auch fuer die Werkstatt (freie Eingabe) gedacht.
##   pruefen(text, art) -> {ok: bool, text: String, grund: String}    art = "versicherung" (3 Ziffern + 3 Buchstaben) | "gross" (PF ZT 71)
##   neu(art, belegt) -> String                                       zufaellige freie Nummer
##   art_von(text) -> "versicherung" | "gross" | ""                   welche Sorte Schild ist das?
## Vorbild: Versicherungskennzeichen wechseln jedes Jahr die Schriftfarbe (blau, gruen, schwarz). PF = Pforzheim und Enzkreis.
const FARBEN := ["blau", "gruen", "schwarz"]
const FARBNAME := {blau = "blau", gruen = "grün", schwarz = "schwarz"}
const KREIS := "PF"
const START := "071 ZWT"

## Bei echten Zulassungsstellen gesperrt (Abkuerzungen aus der NS-Zeit) plus Schimpfwoerter und Aehnliches. Grund wird im Spiel nie erklaert.
const SPERR_PAAR := ["SS", "SA", "SD", "HJ", "KZ", "NS", "AH", "HH", "IS"]            # als ganze Buchstabengruppe
const SPERR_DRIN := ["SS", "HJ", "KZ", "NSD"]                                       # auch als Teil einer Dreiergruppe
const SPERR_DREI := [
	"NPD", "DVU", "KKK", "NSU", "SAU", "DEP", "FCK", "FUK", "FUC", "FIK", "FIC", "SEX", "ARS", "ASI", "TOT", "MRD", "HUR", "HRE", "NUT", "NTE", "NGR", "NIG", "NEG", "ZIG", "JUD", "WIX", "WXR", "KAK", "KOT", "PIS", "TIT",
	"SHT", "SHI", "WTF", "HIV", "OPF", "MOF", "GAS", "ISI", "RAF", "BKA", "BND", "LKA", "POL", "DIK", "DCK", "CUM", "GAY", "FAG", "KRP", "HSS", "HLR", "HTL", "PLO"]
const SPERR_ZAHL := [18, 28, 88, 188, 888, 1488, 8818, 1888, 8888, 1933, 1945, 110, 112]
const MITLAUTE := "BCDFGHJKLMNPRTVWXZ"                                               # ohne Selbstlaute entstehen keine Woerter

static func _nur(s: String, von: String, bis: String) -> bool:
	if s == "": return false
	for i in s.length(): if s[i] < von or s[i] > bis: return false
	return true

static func _teile(text: String) -> Array:                                             # ["ABC", "123", zahl_zuerst]
	var t := text.to_upper().replace(" ", "").replace("-", "").replace(".", "").replace("_", "")
	if t == "" or t.length() > 9: return []
	var vorn := t[0] >= "0" and t[0] <= "9"; var i := 0
	while i < t.length() and (t[i] >= "0" and t[i] <= "9") == vorn: i += 1
	var a := t.left(i); var b := t.substr(i)
	var z := a if vorn else b; var w := b if vorn else a
	return [w, z, vorn] if _nur(w, "A", "Z") and _nur(z, "0", "9") else []

static func art_von(text: String) -> String:
	var q := _teile(text)
	if q.is_empty(): return ""
	if q[2] and str(q[0]).length() == 3 and str(q[1]).length() <= 3: return "versicherung"
	return "gross" if not q[2] and str(q[1]).length() <= 4 else ""

static func gesperrt(buchstaben: String, zahl: int) -> bool:
	if zahl in SPERR_ZAHL: return true
	if buchstaben.length() < 3: return buchstaben in SPERR_PAAR
	for s: String in SPERR_DRIN: if s in buchstaben: return true
	return buchstaben in SPERR_DREI

static func pruefen(text: String, art := "versicherung") -> Dictionary:
	var q := _teile(text); var gross := art == "gross"
	var muster := "So muss es aussehen: PF ZT 71." if gross else "So muss es aussehen: 071 ZWT."
	if q.is_empty() or q[2] == gross: return {ok = false, text = "", grund = muster}
	var w: String = q[0]; var z: String = q[1]; var n := int(z)
	if gross:
		if w.length() >= 3 and w.begins_with(KREIS): w = w.substr(KREIS.length())
		if w.length() > 2 or z.length() > 4 or z.begins_with("0"): return {ok = false, text = "", grund = muster}
	elif w.length() != 3 or z.length() > 3 or n == 0: return {ok = false, text = "", grund = muster}
	if gesperrt(w, n): return {ok = false, text = "", grund = "Diese Kombination vergibt das Amt nicht. Nimm eine andere."}
	return {ok = true, text = "%s %s %d" % [KREIS, w, n] if gross else "%03d %s" % [n, w], grund = ""}

static func neu(art := "versicherung", belegt: Array = []) -> String:
	for k in 200:
		var w := ""; var t := ""
		for i in (3 if art != "gross" else randi_range(1, 2)): w += MITLAUTE[randi() % MITLAUTE.length()]
		t = "%s %s %d" % [KREIS, w, randi_range(2, 999)] if art == "gross" else "%03d %s" % [randi_range(1, 999), w]
		if bool(pruefen(t, art).ok) and not t in belegt: return t
	return "PF ZT 71" if art == "gross" else START

static func naechste_farbe(farbe: String) -> String: return FARBEN[(FARBEN.find(farbe) + 1) % FARBEN.size()]
