extends Node
## SPAETSCHICHT: Lieferungen fuer die versteckte Werkstatt und den McDonald's, Vertrauen der drei Leute dort (Toni, Jessi, Olaf).
##   uebersicht() -> {entdeckt, leute: [{id, name, rolle, punkte, stufe 0..4, stufe_name, fortschritt 0..1, bis (Punkte bis zur naechsten), rabatt 0..1, trinkgeld_ok, naechstes: String}], rabatt, stufe}
##   vertrauen(wer) -> int Punkte · stufe(wer) -> 0..4 ("" = Schnitt aller drei) · stufe_name(n) · rabatt(wer = "") -> 0..0.22 auf den Arbeitslohn
##   gib(wer, punkte, grund = "")       Vertrauen aendern (Auftraege macht dieses Modul selbst; andere duerfen auch: Spruch erraten, Werkzeug mitgebracht ...)
##   trinkgeld(wer, betrag) -> bool     Betraege TRINKGELD, je Person einmal am Spieltag
##   entdeckt() -> bool · entdecken()   Nach der ersten Panne oder den ersten 500 € kommt eine Handy-Nachricht von "Unbekannt". Die schickt dieses Modul selbst; tipp_selbst = false: jemand anderes macht das
##   nachricht() -> bool                diese Nachricht zeigen (einmal je Spielstand). Danach steht sie im Handy unter Nachrichten (fach().nachricht)
##   angebote(tageszeit)                Auftraege der Crew. Stehen ganz normal auf jobs.board(), erkennbar an o.crew ("toni"|"jessi"|"olaf") und o.vertrauen (Punkte bei 5 Sternen)
## Speicher: Game.state.spaetschicht = {entdeckt, nachricht, vertrauen: {toni, jessi, olaf}, trinkgeld: {wer: tag}} – gemeinsam mit scripts/shop/spaetschicht.gd, dort nur lesen oder gib() rufen.
## SIGNAL stufe_neu(wer, stufe)
signal stufe_neu(wer: String, stufe: int)
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Arten := preload("res://scripts/jobs/arten.gd")
const LEUTE := {
	toni = {name = "Toni", rolle = "Motor", frei = {1: "Toni lässt dich seine Umbauten einfahren.", 2: "10 % weniger Arbeitslohn bei Toni.", 3: "Toni gibt dir schärfere Umbauten zum Einfahren.", 4: "Toni nennt einen Kolben nach dir. Und 22 % Rabatt."}},
	jessi = {name = "Jessi", rolle = "Vergaser und Elektrik", frei = {1: "Jessi gibt dir eingestellte Vergaser mit.", 2: "10 % weniger Arbeitslohn bei Jessi.", 3: "Größere Runden mit mehr Kunden.", 4: "Jessi lobt dich. Einmal. Und 22 % Rabatt."}},
	olaf = {name = "Olaf", rolle = "Fahrwerk und Blech, Leiter der Nachtschicht", frei = {1: "Olaf vertraut dir nachts unauffällige Fuhren an.", 2: "10 % weniger Arbeitslohn bei Olaf.", 3: "Nachtfuhren bringen mehr Geld.", 4: "Olaf grüßt dich zurück. Und 22 % Rabatt."}}}
const STUFEN := [{name = "Kennt dich nicht", ab = 0, rabatt = 0.0}, {name = "Bekanntes Gesicht", ab = 12, rabatt = .05}, {name = "Kumpel", ab = 45, rabatt = .10}, {name = "Gehört dazu", ab = 110, rabatt = .16}, {name = "Familie", ab = 220, rabatt = .22}]
const TRINKGELD := {10: 1, 25: 2, 60: 4}
const TIPP_AB := 500                       ## so viel verdient -> die Nachricht ohne Absender kommt
const DANK := {
	toni = {gut = ["Ha! Schneller als mein letzter Kolbenring!", "Alles heil? Du bist eingestellt. Fast.", "Hör zu: Das wird der stärkste Motor im ganzen Landkreis!", "Stell's zum Zylinder. Nein, zum ANDEREN Zylinder."], mies = ["Das hat auf dem Weg gelitten. Ich auch.", "War da ein Schlagloch? Oder zehn?", "Na ja. Krieg ich wieder gerade geklopft."]},
	jessi = {gut = ["Pünktlich. Komisch. Gut.", "Nichts verbogen. Dann kann ich ja anfangen.", "Kunde ist zufrieden. Ich auch. Erzähl's keinem.", "Sauber gefahren."], mies = ["Hast du das geschüttelt? Das merkt man.", "Zu spät. Nicht schlimm. Aber zu spät.", "Ich stell es noch mal ein. Danke für nix."]},
	olaf = {gut = ["Hat dich wer gesehen? Gut. Dann hab ich dich auch nicht gesehen.", "Leise abgestellt, sehr gut.", "Du bist mir ein Rätsel. Ein nützliches.", "Kaffee steht hinten. Du warst nie hier."], mies = ["Musste das ganze Städtle zuschauen?", "Beim nächsten Mal bitte ohne Aufsehen.", "Ich hab Schweiß auf der Stirn. In der Kühlkammer."]}}
const STUFE_SPRUCH := {
	toni = ["", "Dich kenn ich! Komm rum, ich hab was zum Einfahren.", "Für dich leg ich mich sogar unter den Auspuff.", "Du kriegst ab jetzt die wilden Sachen. Sag's nicht Olaf.", "Ich hab einen Kolben nach dir benannt. Kein Witz!"],
	jessi = ["", "Du kannst fahren, ohne was kaputt zu machen. Selten.", "Okay. Du darfst mein Werkzeug anschauen.", "Dir geb ich auch die empfindlichen Sachen mit.", "Gut gemacht. So. Das war das Lob."],
	olaf = ["", "Nachts hätt ich da was. Kein Wort zu niemandem.", "Du bist unauffällig. Das meine ich nett.", "Wenn einer fragt: Du bist der Neue am Grill.", "Du hast hier einen Haken für deine Jacke. Hinten links."]}
const NACHRICHT := {wer = "Unbekannt", text = "Hinter dem McDonald's ist ein weißer Schuppen. Stell dich davor und hup zweimal."}

var j: Node
var meldung := ""
var tipp_selbst := true
var _tipp_t := -1.0; var _pruef_t := 0.0; var _da := false; var _rabatt_an: Variant = null

func fach() -> Dictionary:
	if not Game.state is Dictionary or Game.state.is_empty(): return {vertrauen = {}, trinkgeld = {}}
	if not Game.state.get("spaetschicht") is Dictionary: Game.state.spaetschicht = {}
	var f: Dictionary = Game.state.spaetschicht
	for k: String in ["vertrauen", "trinkgeld"]: if not f.get(k) is Dictionary: f[k] = {}
	return f
func neu_laden() -> void: _tipp_t = -1.0; _da = false; _rabatt_an = null
func entdeckt() -> bool: var f := fach(); return bool(f.get("entdeckt", f.get("gefunden", false))) or bool(Game.state.get("werkstatt_entdeckt", false))
func entdecken() -> void:
	if entdeckt(): return
	fach().entdeckt = true; Events.toast.emit("Neuer Ort: Spätschicht", "Der weiße Schuppen steht jetzt auf deiner Karte." if bool(fach().get("nachricht", false)) else "Der weiße Schuppen hinter dem McDonald's. Zweimal hupen, dann geht das Tor auf.", "epic"); if j: j._brett_key = ""; j._klang("ui_level"); j.melden()
func nachricht() -> bool:
	if entdeckt() or bool(fach().get("nachricht", false)): return false
	fach().nachricht = true; Events.toast.emit("Nachricht von: " + str(NACHRICHT.wer), NACHRICHT.text, "nachricht"); if j: j.melden()
	return true

# ------------------------------------------------------------------ Vertrauen
func vertrauen(wer: String) -> int: return int((fach().vertrauen as Dictionary).get(wer, 0))
static func stufe_von(p: int) -> int:
	var s := 0; for i in STUFEN.size(): if p >= int(STUFEN[i].ab): s = i
	return s
func stufe(wer := "") -> int:
	if wer != "": return stufe_von(vertrauen(wer))
	var s := 0; for k: String in LEUTE: s += vertrauen(k)
	return stufe_von(s / LEUTE.size())
func stufe_name(n: int) -> String: return str(STUFEN[clampi(n, 0, STUFEN.size() - 1)].name)
func rabatt(wer := "") -> float:
	if LEUTE.has(wer): return float(STUFEN[stufe(wer)].rabatt)
	var s := 0.0; for k: String in LEUTE: s += float(STUFEN[stufe(k)].rabatt) / LEUTE.size()
	return snappedf(s, .01)

## Punkte koennen auch fallen, aber eine erreichte Stufe bleibt.
func gib(wer: String, n: int, grund := "") -> void:
	if not LEUTE.has(wer) or n == 0 or Game.state.is_empty(): return
	var alt := stufe(wer); var p := clampi(vertrauen(wer) + n, int(STUFEN[alt].ab), int(STUFEN[-1].ab) + 80); fach().vertrauen[wer] = p; var neu_ := stufe(wer)
	if neu_ > alt:
		if j: j._brett_key = ""; j._klang("ui_level")
		Events.toast.emit("%s: %s" % [LEUTE[wer].name, stufe_name(neu_)], str(LEUTE[wer].frei.get(neu_, "")) if entdeckt() else "Olaf vom McDonald's merkt sich dein Gesicht.", "epic"); _spaeter(str(LEUTE[wer].name), str(STUFE_SPRUCH[wer][neu_])); stufe_neu.emit(wer, neu_)
	elif grund != "": Events.toast.emit("Vertrauen %s%d" % ["+" if n > 0 else "", n], grund, "ok" if n > 0 else "warn")
	_rabatt_an = null; if j: j.melden()

func trinkgeld(wer: String, betrag: int) -> bool:
	if not LEUTE.has(wer) or not TRINKGELD.has(betrag): return _nein("Diesen Betrag gibt es nicht.")
	if not entdeckt(): return _nein("Dafür musst du die Leute erst kennen.")
	if int(fach().trinkgeld.get(wer, 0)) == j.tag: return _nein("%s nimmt heute nichts mehr an." % LEUTE[wer].name)
	if not j.konto.buche(-betrag, "Trinkgeld für " + str(LEUTE[wer].name), "trinkgeld"): return _nein("So viel Geld hast du nicht dabei.")
	fach().trinkgeld[wer] = j.tag; gib(wer, int(TRINKGELD[betrag]), "%s steckt das Trinkgeld in die Schürze." % LEUTE[wer].name); Game.save(); return true
func _nein(t: String) -> bool: meldung = t; Events.toast.emit("Geht nicht", t, "warn"); return false
func _spaeter(wer: String, t: String) -> void:
	if t != "" and is_inside_tree(): get_tree().create_timer(2.2, false).timeout.connect(Events.say.emit.bind(wer, t, 4.0))

func uebersicht() -> Dictionary:
	var l := []
	for k: String in LEUTE:
		var p := vertrauen(k); var s := stufe(k); var a := int(STUFEN[s].ab); var voll := s >= STUFEN.size() - 1; var b := a if voll else int(STUFEN[s + 1].ab)
		l.append({id = k, name = LEUTE[k].name, rolle = LEUTE[k].rolle, punkte = p, stufe = s, stufe_name = stufe_name(s), fortschritt = 1.0 if voll else clampf(float(p - a) / maxf(1.0, b - a), 0, 1), bis = 0 if voll else b - p, rabatt = rabatt(k), trinkgeld_ok = entdeckt() and int(fach().trinkgeld.get(k, 0)) != (j.tag if j else 0), naechstes = "" if voll else str(LEUTE[k].frei.get(s + 1, ""))})
	return {entdeckt = entdeckt(), leute = l, rabatt = rabatt(), stufe = stufe()}

# ------------------------------------------------------------------ Auftraege
## Zwei Plaetze auf dem Brett, moeglichst fuer zwei verschiedene Leute
func angebote(tz: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []; if not entdeckt() or j == null: return out
	var h: float = (float(j.TAGESZEIT[tz][0]) + (float(j.TAGESZEIT[tz + 1][0]) if tz + 1 < j.TAGESZEIT.size() else 24.0)) * .5; var weg: Dictionary = j.z().brett.get("weg", {}); var wer_da := []
	for i in 2:
		var g := int(weg.get("s%d" % i, 0)); var saat := hash("spaet/%d/%d/%d/%d" % [j.tag, tz, i, g]); var r := RandomNumberGenerator.new(); r.seed = saat; var l := []
		for a: String in Arten.ARTEN: if passt(a, h) and not str(Arten.ARTEN[a].crew) in wer_da: l.append(a)
		while not l.is_empty():
			var a: String = l[r.randi() % l.size()]; l.erase(a); var o: Dictionary = j.ang(a, saat, "S%d-%d-s%d-%d" % [j.tag, tz, i, g])
			if j._fehlt: return out
			if not o.is_empty(): out.append(o); wer_da.append(o.crew); break
	return out
func passt(a: String, h: float) -> bool:
	var d := Arten.art(a); if not d.has("spaet") or stufe(str(d.crew)) < int(d.spaet): return false
	var z: Array = d.zeit; return h >= float(z[0]) and h < float(z[1]) if float(z[0]) < float(z[1]) else h >= float(z[0]) or h < float(z[1])

## Tonis Umbau: Serienmoped mit scharfen Teilen, die wirklich zusammenpassen. Je mehr Vertrauen, desto wilder.
func umbau(r: RandomNumberGenerator) -> Dictionary:
	var l: Array = W.mopeds(); var bike: String = l[r.randi() % l.size()]; var c: Dictionary = Game.stock_config(bike); var st := clampi(1 + stufe("toni"), 2, 5); var liste: Array = []
	for slot: String in ["zylinder", "vergaser", "auspuff", "luftfilter", "ritzel", "reifen"]:
		var k: Array = j.kunden._kandidaten(slot, bike, st).filter(func(p: Dictionary): return int(p.get("level", 1)) >= st - 1); if not k.is_empty(): j.kunden._rein(c, str(k[r.randi() % k.size()].id), liste)
	var v: float = j.kunden.wert(c, "vmax"); return {bike = bike, parts = c.parts, vziel = int(clampf(floorf(v * .84 / 5.0) * 5.0, 50.0, 95.0))}

## jobs.gd ruft das nach jedem Auftrag; auch Burger und Nachschub fuer den McDonald's zaehlen (Olaf arbeitet dort).
func auftrag_fertig(l: Dictionary, sterne: int, ok: bool) -> void:
	var d := Arten.art(str(l.get("art", ""))); var wer := str(d.get("crew", "")); if wer == "": return
	if not ok:
		if d.has("spaet"): gib(wer, -3, "%s hatte auf dich gezählt." % LEUTE[wer].name)
		return
	gib(wer, roundi(float(d.vertrauen) * float([0, 0, .5, .75, .9, 1.0][sterne])), "" if not d.has("spaet") else "%s hat gesehen, wie du fährst." % LEUTE[wer].name)
func spruch(wer: String, sterne: int) -> String: var l: Array = DANK[wer].gut if sterne >= 4 else DANK[wer].mies; return l[randi() % l.size()]

# ------------------------------------------------------------------ Takt: Nachricht von Unbekannt, Rabatt ans Moped
func panne(_d: Variant = null) -> void: if j: j.zaehl("pannen")
func takt(dt: float, p: Node3D) -> void:
	_pruef_t -= dt
	if _pruef_t <= 0.0:
		_pruef_t = .5; var v: Variant = p.get("verschleiss"); if not is_instance_valid(v): v = get_tree().get_first_node_in_group("verschleiss")
		if is_instance_valid(v) and v is Node:
			if v.has_signal("defekt") and not v.is_connected("defekt", panne): v.connect("defekt", panne)
			if not is_same(_rabatt_an, v) and v.get("rabatt") != null and get_tree().get_first_node_in_group("spaetschicht") == null: _rabatt_an = v; v.set("rabatt", rabatt())      # gibt es die Werkstatt-Szene, setzt sie den Rabatt selbst
		if tipp_selbst and str(Game.settings.get("tipps", "selten")) != "aus" and not entdeckt() and _tipp_t < 0.0 and (float(j.z().get("stat", {}).get("pannen", 0.0)) > 0.0 or int(j.konto.gesamt().ein) >= TIPP_AB): _tipp_t = 5.0; _da = false
	if _tipp_t < 0.0: return
	# erst wenn Ruhe ist: kein Auftrag, keine Flucht, langsam unterwegs
	if not _da and (not j.z().lauf.is_empty() or j._fremd or j.gesucht > 0 or absf(p.st.speed) > 9.0 or p.st.crashed): return
	_tipp_t -= dt; if _tipp_t > 0.0: return
	if not _da: _da = true; nachricht(); _tipp_t = 9.0           # erst lesen lassen, dann erscheint der Ort auf der Karte
	else: _tipp_t = -1.0; entdecken(); Game.save()
