extends SceneTree
## Pruefstand fuer Anmeldung, Eintragung, Verstoesse und Bussgelder (ohne Grafik, aendert keinen Spielstand auf der Platte). Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_recht.gd [-- --only=umbau,geld]
## Rueckgabewert = Zahl der Fehler.
const BikeState := preload("res://scripts/bike/bike_state.gd")
var Z: GDScript; var B: GDScript; var S: GDScript; var T: GDScript
var G: Node; var E: Node
var fails := 0; var checks := 0
var toasts := []; var umbauten := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var only := []
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
	G = root.get_node("Game"); E = root.get_node("Events")
	Z = load("res://scripts/law/zulassung.gd"); B = load("res://scripts/law/bussgeld.gd"); S = load("res://scripts/law/kennzeichen.gd"); T = load("res://scripts/law/texte.gd")
	E.toast.connect(func(a: String, b: String, c: String) -> void: toasts.append([a, b, c])); E.bike_config_changed.connect(func() -> void: umbauten += 1)
	for n: String in ["texte", "schild", "start", "altstand", "klein", "umbau", "gross", "nie", "regeln", "katalog", "abmelden", "ablauf", "uhr", "wunsch", "geldmangel", "filter", "strassenlage", "sicht", "bussgeld", "raten", "konto", "kontrolle", "vorteile", "angebote", "tempo"]:
		if not only.is_empty() and not n in only: continue
		print("\n== ", n); neu(); await call("t_" + n)
	print("\n%d Prüfungen, %d Fehler" % [checks, fails]); quit(fails)

func ok(name: String, cond: bool, info: Variant = "") -> void:
	checks += 1; if not cond: fails += 1
	print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])

func neu(geld := 150) -> void:
	G.state = G.new_state(); G.state.money = geld; Z.vergessen(); toasts.clear()
	E.time_changed.emit(12.0)

func teil(slot: String, visual: String) -> String:                                     # billigstes Teil dieser Variante
	var best := {}
	for p: Dictionary in G.catalog.parts: if p.slot == slot and "s51" in p.fits and str(p.get("visual", "")) == visual and float(p.get("price", 0)) > 0.0 and (best.is_empty() or p.price < best.price): best = p
	return str(best.get("id", ""))
func bau(ids: Array, bike := "s51") -> void:
	for id: String in ids: G.state.bikes[bike].parts[G.part(id).slot] = id
func zweites() -> String:                                                             # irgendein anderes Moped als Neukauf
	for b: String in G.catalog.bikes: if b != "s51": G.state.bikes[b] = G.stock_config(b); return b
	return ""
func fahr(st: RefCounted, ctx: Dictionary, sek: float) -> Array:                      # 10 x je Sekunde fragen, letztes Ergebnis zurueck
	var r := []; var c := ctx.duplicate(); c.dt = 0.1
	for i in roundi(sek * 10.0): r = Z.verstoss(st, c)
	return r
func ids(l: Array) -> Array: return l.map(func(v: Dictionary) -> String: return v.id)
func hat_id(l: Array, id: String) -> bool: return id in ids(l)

# ----------------------------------------------------------------------------------------------------------------------------
func t_texte() -> void:
	ok("mindestens 80 Texte", T.anzahl() >= 80, T.anzahl())
	var lang := 0; var alle := {}; var doppelt := 0; var anrede := []
	for k: String in T.T: for s: String in T.T[k]:
		lang = maxi(lang, s.length()); if alle.has(s): doppelt += 1
		alle[s] = true
		for w: String in [" Sie ", " Ihr ", " Ihnen ", "TODO"]: if w in " " + s: anrede.append(s)
	ok("alle kurz genug (<= 125 Zeichen)", lang <= 125, lang); ok("keine Doppelten", doppelt == 0); ok("Du-Form", anrede.is_empty(), anrede)
	var wdh := false; var vor := ""
	for i in 300: var t: String = T.hole("kontrolle_hallo"); wdh = wdh or t == vor; vor = t
	ok("nie zweimal derselbe", not wdh); ok("unbekannter Topf macht nichts kaputt", T.hole("gibtsnicht") == "")
	var rest := []
	var w := {wert = 1, limit = 50, text = "071 ZWT", preis = 1, geld = 1, fehlt = 1, teil = "x", ps = "4", moped = "m", tage = 2, bezahlt = 1, offen = 1, kmh = 71}
	for s: String in alle: if "{" in s.format(w): rest.append(s)
	ok("alle Platzhalter bekannt", rest.is_empty(), rest)
	for v: String in ["kennzeichen", "anmeldung", "ablauf", "umbau", "tempo", "licht", "wheelie", "gehweg", "gegenrichtung", "sirene", "unterlicht", "blinker", "spiegel", "ruecklicht", "lesbar", "flucht"]: if not T.T.has("karte_" + v) or not (v == "tempo" or B.TABELLE.has(v)): ok("Text und Betrag für " + v, false)

func t_schild() -> void:
	for q: Array in [["071 ZWT", "versicherung", "071 ZWT"], ["71zwt", "versicherung", "071 ZWT"], [" 5-abc ", "versicherung", "005 ABC"], ["PF ZT 71", "gross", "PF ZT 71"], ["zt71", "gross", "PF ZT 71"], ["pf-x-1234", "gross", "PF X 1234"], ["PF 71", "gross", "PF PF 71"]]:
		var r: Dictionary = S.pruefen(q[0], q[1]); ok("%s -> %s" % [q[0], q[2]], r.ok and r.text == q[2], r)
	for q: Array in [["", "versicherung"], ["000 ABC", "versicherung"], ["1234 ABC", "versicherung"], ["12 AB", "versicherung"], ["ABC 123", "versicherung"], ["071 ÄBC", "versicherung"], ["12 A3C", "versicherung"], ["PF ZT 071", "gross"], ["PF ABC 1", "gross"], ["071 ZWT", "gross"], ["PF ZT 12345", "gross"], ["<b>", "gross"]]:
		ok("abgelehnt: '%s'" % q[0], not S.pruefen(q[0], q[1]).ok)
	for q: Array in [["123 ASS", "versicherung"], ["088 ABC", "versicherung"], ["018 ABC", "versicherung"], ["123 KKK", "versicherung"], ["123 SAU", "versicherung"], ["PF SS 1", "gross"], ["PF HJ 5", "gross"], ["PF A 1488", "gross"], ["PF AH 7", "gross"]]:
		var r: Dictionary = S.pruefen(q[0], q[1]); ok("gesperrt: " + q[0], not r.ok and "Amt" in str(r.grund))
	var schlecht := 0; var bel := []
	for i in 3000:
		var a := "gross" if i % 2 else "versicherung"; var t: String = S.neu(a, bel); var r: Dictionary = S.pruefen(t, a)
		if not r.ok or r.text != t or S.art_von(t) != a: schlecht += 1
	ok("3000 Zufallsnummern gültig", schlecht == 0, schlecht)
	ok("Farben wechseln im Kreis", S.naechste_farbe("blau") == "gruen" and S.naechste_farbe("gruen") == "schwarz" and S.naechste_farbe("schwarz") == "blau")

func t_start() -> void:
	var s: Dictionary = Z.status("s51")
	ok("neue Karriere: Serien-S51 ist angemeldet", s.art == "versicherung" and s.legal, s)
	ok("Kennzeichen hängt dran", G.config().kennzeichen.text == "071 ZWT" and G.config().kennzeichen.farbe == "blau", G.config().kennzeichen)
	ok("Frist läuft", s.bis_tag == 7 and s.tage == 7); ok("nichts bezahlt", G.state.money == 150)
	var b := zweites(); s = Z.status(b); ok("neues Moped ist nicht angemeldet", s.art == "keine" and not s.legal and s.gruende.size() == 1, [b, s.gruende]); ok("ohne Schild-Text", G.state.bikes[b].kennzeichen.text == "")
	s = Z.status("gibtsnicht"); ok("fremdes Moped: kein Absturz", not s.legal and s.art == "keine")
	ok("Typen stimmen", Z.status("s51").gruende is Array and Z.status("s51").bis_tag is int and Z.kosten("s51", "gross") is int)
	G.state.bikes.erase("s51"); G.state.bikes.s51 = G.stock_config("s51"); ok("Startmoped verkauft und neu gekauft: nicht wieder gratis angemeldet", Z.status("s51").art == "keine")

func t_altstand() -> void:
	# alter Stand ohne zulassung, durch JSON geschickt (alle Zahlen werden float)
	G.state = JSON.parse_string(JSON.stringify(G.new_state())); ok("alter Stand: Serien-S51 gilt als angemeldet", Z.status("s51").legal, Z.status("s51"))
	G.state = JSON.parse_string(JSON.stringify(G.state)); var s: Dictionary = Z.status("s51"); ok("nach Speichern und Laden gleich", s.legal and s.art == "versicherung" and s.bis_tag == 7)
	neu(); G.state.bikes.s51.kennzeichen = {text = "123 MOP", farbe = "gruen"}; Z.status("s51"); ok("eigener Schild-Text bleibt", G.config().kennzeichen.text == "123 MOP" and G.config().kennzeichen.farbe == "gruen")
	neu(); G.state.bikes.s51.setup = {duese = -3, zuendung = 4}; ok("Feineinstellung macht Serie nicht illegal", Z.status("s51").legal and not Z.status("s51").zu_stark)
	neu(); bau([teil("zylinder", "70")]); s = Z.status("s51"); ok("alter Stand mit 70er: angemeldet, aber nicht legal", s.art == "versicherung" and not s.legal, s.gruende)
	neu(); var b := zweites(); G.state.bikes[b].kennzeichen = {text = "555 KLM", farbe = "blau"}; ok("zweites Moped im alten Stand: nicht angemeldet", Z.status(b).art == "keine" and G.state.bikes[b].kennzeichen.text == "")
	G.state.money = 500; Z.anmelden(b, "versicherung"); ok("bekommt beim Anmelden sein altes Schild zurück", G.state.bikes[b].kennzeichen.text == "555 KLM")
	for kaputt: Variant in [{}, null, 7, "x", {art = "quatsch", bis_tag = 3}, {art = "gross"}, []]:
		neu(); G.state.bikes.s51.zulassung = kaputt; G.state.bikes.s51.kennzeichen = kaputt; ok("kaputter Eintrag %s wird ersetzt" % str(kaputt), Z.status("s51").art == "versicherung" and G.config().kennzeichen.text == "071 ZWT")
	neu(); G.state.bikes.s51.zulassung = {art = "gross", bis_tag = 20.0}; ok("Eintrag ohne 'eingetragen' läuft", Z.status("s51").legal)
	G.state.erase("bikes"); ok("leerer Spielstand: kein Absturz", Z.status("s51").art == "keine" and Z.verstoss(BikeState.new(), {}).is_empty()); E.time_changed.emit(23.0); E.time_changed.emit(1.0)

func t_klein() -> void:
	var b := zweites(); var k: int = Z.kosten(b, "versicherung"); var u := umbauten; ok("erster Aufruf trägt alle Mopeds nach", G.state.bikes.s51.has("zulassung"))
	ok("kleines Kennzeichen kaufen", Z.anmelden(b, "versicherung") and G.state.money == 150 - k, k); ok("jetzt legal", Z.status(b).legal, Z.status(b).gruende)
	ok("Nummer 3 Ziffern + 3 Buchstaben", S.pruefen(G.state.bikes[b].kennzeichen.text, "versicherung").ok, G.state.bikes[b].kennzeichen); ok("nicht doppelt", G.state.bikes[b].kennzeichen.text != G.state.bikes.s51.kennzeichen.text)
	ok("Modell wird benachrichtigt", umbauten == u + 1); ok("Amt sagt etwas", Z.letzter_text != "" and not "{" in Z.letzter_text, Z.letzter_text)
	ok("Handy ist teurer", Z.kosten(b, "versicherung", "handy") > k and Z.kosten(b, "versicherung", "haendler") == k, Z.kosten(b, "versicherung", "handy"))
	for t: Array in [["sitzbank", "hoecker"], ["lack", ""], ["spiegel", "ohne"], ["kotfluegel", "kurz"], ["scheinwerfer", "led"], ["reifen", "gelaende"], ["felgen", "schwarz"]]:
		var id := teil(t[0], t[1]); if id != "": bau([id], b)
	ok("reine Optik bleibt frei", Z.status(b).legal, Z.status(b).gruende)

func t_umbau() -> void:
	G.state.money = 5000; bau([teil("zylinder", "70")]); var s: Dictionary = Z.status("s51")
	ok("70er-Zylinder: nicht mehr legal", not s.legal and s.zu_stark, s.gruende); ok("Eintragen am kleinen Schild geht nicht", not Z.eintragen("s51") and Z.letzter_grund != "" and G.state.money == 5000, Z.letzter_grund)
	neu(5000); bau([teil("bremsen", "scheibe")]); s = Z.status("s51"); ok("Scheibenbremse: nicht eingetragen, aber nicht zu stark", not s.legal and not s.zu_stark and s.offen.size() == 1, s.gruende)
	var k: int = Z.kosten("s51", "eintragung"); ok("Eintragen am kleinen Schild", Z.eintragen("s51") and G.state.money == 5000 - k and Z.status("s51").legal, k)
	ok("nochmal eintragen ist gratis", Z.kosten("s51", "eintragung") == 0 and Z.eintragen("s51") and G.state.money == 5000 - k)
	bau([teil("gabel", "sport")]); ok("nach weiterem Umbau wieder nötig", not Z.status("s51").legal and Z.status("s51").offen.size() == 1)
	Z.eintragen("s51"); bau([str(G.catalog.bikes.s51.stock.bremsen)]); ok("zurück auf Serie ist immer erlaubt", Z.status("s51").legal); bau([teil("bremsen", "scheibe")]); ok("eingetragenes Teil wieder dran: noch legal", Z.status("s51").legal)

func t_gross() -> void:
	G.state.money = 5000; bau([teil("zylinder", "70"), teil("auspuff", "resonanz"), teil("vergaser", "21")]); var k: int = Z.kosten("s51", "gross")
	ok("groß anmelden", Z.anmelden("s51", "gross") and G.state.money == 5000 - k, k); ok("Schild im richtigen Muster", S.pruefen(G.config().kennzeichen.text, "gross").ok and G.config().kennzeichen.text.begins_with("PF "), G.config().kennzeichen)
	var s: Dictionary = Z.status("s51"); ok("noch nicht legal: Teile offen", not s.legal and s.offen.size() == 3, s.gruende); var e: int = Z.kosten("s51", "eintragung"); ok("Eintragung kostet je Teil", e > 60 and e < 200, e)
	ok("eintragen", Z.eintragen("s51")); s = Z.status("s51"); ok("70er mit Resonanz jetzt legal", s.legal and s.zu_stark, [s.ps, s.vmax, s.gruende])
	var st := BikeState.new(); st.speed = 12.0; ok("keine Verstöße", fahr(st, {limit = 50}, 5.0).is_empty())
	bau([teil("zylinder", "125")]); ok("125er drauf: wieder offen", not Z.status("s51").legal and hat_id(fahr(st, {limit = 50}, 3.0), "umbau"))
	Z.anmelden("s51", "versicherung"); ok("Wechsel zurück auf klein ändert das Schild", S.pruefen(G.config().kennzeichen.text, "versicherung").ok and not Z.status("s51").legal, G.config().kennzeichen)
	neu(5000); var v0: int = Z.kosten("s51", "gross"); Z.anmelden("s51", "gross"); var bis: int = Z.status("s51").bis_tag; ok("Verlängern ist billiger", Z.kosten("s51", "gross") < v0); var nr: String = G.config().kennzeichen.text; Z.anmelden("s51", "gross"); ok("Verlängern hängt Tage dran und behält die Nummer", Z.status("s51").bis_tag == bis + 14 and G.config().kennzeichen.text == nr)

func t_nie() -> void:
	G.state.money = 9000; Z.anmelden("s51", "gross"); var geld: int = G.state.money
	for q: Array in [["extra", "nitro"], ["reifen", "slick"], ["auspuff", "flammen"], ["hupe", "sirene"]]:
		if teil(q[0], q[1]) == "": print("   -      %s gibt es noch nicht" % q[1]); continue
		bau(["rei_slick" if q[1] == "slick" else teil(q[0], q[1])]); ok("%s: nicht legal, nicht eintragbar, kostet nichts" % q[1], not Z.status("s51").legal and not Z.eintragen("s51") and G.state.money == geld and "abbauen" in Z.letzter_grund, Z.letzter_text)
		G.state.bikes.s51.parts[q[0]] = G.catalog.bikes.s51.stock[q[0]]
	ok("wieder abgebaut: legal", Z.status("s51").legal)

func t_regeln() -> void:
	for q: Array in [[{}, "frei"], [{slot = "zylinder", id = "a", eintragung = false}, "frei"], [{slot = "sitzbank", id = "a", eintragung = true}, "pflicht"], [{slot = "x", id = "a", eintragung = "nie"}, "nie"], [{slot = "zylinder", id = "a", eintragung = "frei"}, "frei"],
		[{slot = "x", id = "a", eintragung = "pflicht"}, "pflicht"], [{slot = "x", id = "a", eintragung = 1.0}, "pflicht"], [{slot = "x", id = "a", eintragung = 0.0}, "frei"], [{slot = "x", id = "a", eintragung = null}, "frei"], [{slot = "x", id = "a", mods = {ccm = 80}}, "pflicht"], [{slot = "x", id = "a", mods = {masse_p = 1}}, "frei"],
		[{slot = "hupe", id = "hup_sirene"}, "nie"], [{slot = "hupe", id = "hup_ente", visual = "ente"}, "frei"], [{slot = "auspuff", id = "aus_fl", visual = "flammen", price = 90}, "nie"], [{slot = "kruemmer", id = "kru_t", visual = "titan", price = 90}, "pflicht"], [{slot = "extra", id = "ext_turbo", visual = "turbo", price = 90}, "pflicht"], [{slot = "extra", id = "ext_ohne", visual = "ohne"}, "frei"],
		[{slot = "design", id = "d", visual = "flammen"}, "frei"], [{slot = "auspuff"}, "frei"], [{slot = "zylinder", id = "serie", eintragung = true}, "frei"]]:
		ok("%s -> %s" % [q[0], q[1]], Z.regel(q[0], {zylinder = "serie"}) == q[1], Z.regel(q[0], {zylinder = "serie"}))
	# neue Teile mit fehlenden Feldern in den Katalog mischen
	var alt: Array = G.catalog.parts.duplicate(); G.catalog.parts.append_array([{id = "tst_ks", slot = "kennzeichen", visual = "ohne", price = 5}, {id = "tst_si", slot = "hupe", visual = "sirene", price = 5}, {id = "tst_ul", slot = "unterlicht", visual = "blau", price = 5}, {id = "tst_nackt", slot = "neuerslot"}])
	neu(500); G.state.bikes.s51.parts.kennzeichen = "tst_ks"; G.state.bikes.s51.parts.neuerslot = "tst_nackt"; G.state.bikes.s51.parts.leer = "gibtsnicht"; var s: Dictionary = Z.status("s51"); ok("Kennzeichen abgebaut trotz Anmeldung", not s.legal and s.gruende.size() == 1, s.gruende)
	var st := BikeState.new(); st.speed = 11.0; ok("Verstoß kennzeichen", ids(fahr(st, {}, 2.0)) == ["kennzeichen"])
	neu(500); G.state.bikes.s51.parts.hupe = "tst_si"; ok("Sirene verbaut: nicht legal", not Z.status("s51").legal, Z.status("s51").gruende); ok("Sirene stumm: Streife merkt nichts", fahr(st, {}, 3.0).all(func(v: Dictionary) -> bool: return v.sicht == 0.0)); st.horn = true; ok("Sirene an: Verstoß", hat_id(fahr(st, {}, 1.0), "sirene")); st.horn = false
	neu(500); G.state.bikes.s51.parts.unterlicht = "tst_ul"; s = Z.status("s51"); ok("Unterlicht: legal mit Hinweis", s.legal and s.hinweise.size() == 1, s.hinweise); ok("tagsüber egal", fahr(st, {}, 5.0).is_empty()); ok("nachts in Fahrt: Verstoß", ids(fahr(st, {nacht = true}, 5.0)) == ["unterlicht"]); st.speed = 0.0; ok("im Stand egal", fahr(st, {nacht = true}, 5.0).is_empty())
	G.catalog.parts = alt

func t_katalog() -> void:
	# Jedes Moped und jedes Teil im echten Katalog: kein Absturz, Serie immer legal
	var n := 0; var schlecht := []; var arten := {frei = 0, pflicht = 0, nie = 0}
	for b: String in G.catalog.bikes:
		neu(100000); G.state.bikes[b] = G.stock_config(b); Z.anmelden(b, "gross" if Z.gross_ab_werk(b) else "versicherung"); if not Z.status(b).legal: schlecht.append([b, Z.status(b).gruende])
	ok("alle %d Mopeds sind in Serie mit ihrem Kennzeichen legal (125er: das große)" % G.catalog.bikes.size(), schlecht.is_empty(), schlecht); schlecht.clear()
	for p: Dictionary in G.catalog.parts:
		neu(100000); var b := str((p.get("fits", ["s51"]) as Array)[0]) if p.get("fits", ["s51"]) is Array and not (p.get("fits", ["s51"]) as Array).is_empty() else "s51"; if not G.catalog.bikes.has(b): b = "s51"
		G.state.bikes[b] = G.stock_config(b); Z.anmelden(b, "versicherung" if b == "rocks" else "gross"); G.state.bikes[b].parts[p.slot] = p.id; var r: String = Z.regel(p, G.catalog.bikes[b].stock); arten[r] += 1; n += 1
		var ohne := str(p.slot) == "kennzeichen" and str(p.get("visual", "")) == "ohne"; var kann: bool = Z.eintragen(b)
		if kann != (r != "nie") or Z.status(b).legal != (r != "nie" and not ohne): schlecht.append([p.id, r, Z.status(b).gruende])
	ok("alle %d Teile einzeln geprüft" % n, schlecht.is_empty(), schlecht if not schlecht.is_empty() else arten)
	# Die Ninja als Startmoped: großes Schild ab Werk. Ohne Endtopf und ohne Blinker ist sie nicht erlaubt, aber nie wegen "mehr als 50 cm³" oder "zu schnell"
	neu(500); G._startmoped("ninja", false); var nj: Dictionary = Z.status("ninja"); var gr := " ".join(nj.gruende)
	ok("Ninja am Start: großes Kennzeichen, angemeldet", nj.art == "gross" and nj.kennzeichen != "" and nj.tage > 0, nj.kennzeichen)
	ok("Ninja ohne Topf und Blinker: nicht erlaubt", not nj.legal and "Ohne Endtopf" in gr and "Blinker" in gr, nj.gruende); ok("Ninja: nie wegen 50 cm³ oder Tempo", not "cm³" in gr and not "km/h" in gr and not "Zu s" in gr, nj.gruende)
	for q: Array in [["auspuff", "ni_aus_stock"], ["blinker", "bli_stock"], ["spiegel", "ni_spi_stock"]]: G.state.bikes.ninja.parts[q[0]] = q[1]
	ok("Ninja mit Originalteilen: erlaubt", Z.status("ninja").legal, Z.status("ninja").gruende)
	# Die R125 kommt ganz in Serie: großes Schild, erlaubt. Topf ab ist verboten
	neu(500); G._startmoped("r125", false); var yr: Dictionary = Z.status("r125"); ok("R125 am Start: großes Kennzeichen, angemeldet, erlaubt", yr.art == "gross" and yr.kennzeichen != "" and yr.tage > 0 and yr.legal, [yr.kennzeichen, yr.gruende])
	G.state.bikes.r125.parts.auspuff = "yr_aus_ohne"; yr = Z.status("r125"); ok("R125 ohne Endtopf: nicht erlaubt", not yr.legal and "Ohne Endtopf" in " ".join(yr.gruende), yr.gruende)

func t_abmelden() -> void:
	Z.abmelden("s51"); var s: Dictionary = Z.status("s51"); ok("abgemeldet", s.art == "keine" and not s.legal and G.config().kennzeichen.text == "" and G.state.money == 150); Z.abmelden("s51"); Z.abmelden("gibtsnicht")
	var st := BikeState.new(); st.speed = 10.0; var v := fahr(st, {}, 2.0); ok("auf der Straße: zwei Verstöße", ids(v) == ["anmeldung", "kennzeichen"], v); ok("auf dem Feldweg: nichts", fahr(st, {strasse = false}, 5.0).is_empty())
	ok("wieder anmelden bringt die alte Nummer", Z.anmelden("s51", "versicherung") and G.config().kennzeichen.text == "071 ZWT" and Z.status("s51").legal); ok("anmelden mit 'keine' meldet ab", Z.anmelden("s51", "keine") and Z.status("s51").art == "keine")
	neu(5000); bau([teil("bremsen", "scheibe")]); Z.eintragen("s51"); Z.abmelden("s51"); Z.anmelden("s51", "versicherung"); ok("Eintragungen überleben das Abmelden", Z.status("s51").legal)

func t_ablauf() -> void:
	Z.status("s51"); toasts.clear()
	for i in 4: Z.neuer_tag()
	ok("Tag 5: noch gültig, erinnert genau einmal", Z.status("s51").legal and toasts.size() == 1 and Z.status("s51").hinweise.size() == 1, toasts)
	Z.neuer_tag(); Z.neuer_tag(); ok("Tag 7: letzter Tag gilt noch", Z.status("s51").legal and Z.tag() == 7 and Z.status("s51").tage == 1); Z.neuer_tag(); var s: Dictionary = Z.status("s51")
	ok("Tag 8: abgelaufen, eine Meldung", not s.legal and s.art == "versicherung" and s.tage == 0 and toasts.size() == 2, [s.gruende, toasts]); var st := BikeState.new(); st.speed = 10.0; ok("Verstoß ablauf", ids(fahr(st, {}, 2.0)) == ["ablauf"]); Z.neuer_tag(); Z.neuer_tag(); ok("nervt nicht weiter", toasts.size() == 2)
	ok("verlängern: neue Farbe, wieder gültig ab heute", Z.anmelden("s51", "versicherung") and Z.status("s51").legal and G.config().kennzeichen.farbe == "gruen" and Z.status("s51").bis_tag == 10 + 6, G.config().kennzeichen)

func t_uhr() -> void:
	Z.status("s51"); E.time_changed.emit(12.0); ok("Start Tag 1", Z.tag() == 1)
	for h in [18.5, 23.9, 0.1, 5.0, 12.0, 23.0, 2.0]: E.time_changed.emit(h)
	ok("zwei Mitternächte = zwei Tage", Z.tag() == 3, Z.tag()); for h in [9.0, 15.0, 9.0, 20.0, 15.0]: E.time_changed.emit(h)
	ok("Uhr verstellen zählt nicht", Z.tag() == 3); E.time_changed.emit(23.0); G.state = G.new_state(); E.time_changed.emit(1.0); ok("anderer Spielstand zählt nicht als Tag", Z.tag() == 1)
	neu(500); G.state.jobs = {tag = 3}; Z.anmelden("s51", "gross"); ok("Kalender vom Jobs-Modul gilt", Z.tag() == 3 and Z.status("s51").bis_tag == 16, Z.status("s51").bis_tag); E.time_changed.emit(23.0); E.time_changed.emit(1.0); ok("dann zählt nur einer", G.state.jobs.tag == 3 and not G.state.has("tag"))
	G.state.jobs.tag = 14; toasts.clear(); E.time_changed.emit(23.0); E.time_changed.emit(1.0); E.time_changed.emit(23.0); E.time_changed.emit(1.0); await process_frame; ok("Erinnerung kommt über die Uhr und nur einmal", toasts.size() == 1 and "3 Tage" in toasts[0][1], toasts)

func t_wunsch() -> void:
	G.state.money = 1000; var k: int = Z.kosten("s51", "versicherung"); ok("Wunschnummer", Z.anmelden("s51", "versicherung", "rathaus", "7 mop") and G.config().kennzeichen.text == "007 MOP" and G.state.money == 1000 - k - 10, G.config().kennzeichen)
	ok("gesperrte Wunschnummer: abgelehnt, nichts bezahlt", not Z.anmelden("s51", "versicherung", "rathaus", "123 KKK") and G.state.money == 1000 - k - 10 and Z.letzter_grund != "", Z.letzter_grund)
	var b := zweites(); ok("schon vergeben", not Z.anmelden(b, "versicherung", "rathaus", "007 MOP") and "anderen Moped" in Z.letzter_grund); ok("groß mit Wunsch", Z.anmelden(b, "gross", "rathaus", "zt 71") and G.state.bikes[b].kennzeichen.text == "PF ZT 71")

func t_geldmangel() -> void:
	G.state.money = 20; Z.abmelden("s51"); ok("zu wenig Geld: abgelehnt", not Z.anmelden("s51", "versicherung") and G.state.money == 20 and Z.status("s51").art == "keine" and "fehlen" in Z.letzter_grund, [Z.letzter_grund, Z.letzter_text])
	ok("unbekannte Art", not Z.anmelden("s51", "raumschiff")); ok("fremdes Moped", not Z.anmelden("gibtsnicht", "gross") and not Z.eintragen("gibtsnicht")); bau([teil("bremsen", "scheibe")]); ok("Eintragen ohne Geld", not Z.eintragen("s51") and G.state.money == 20)

func t_filter() -> void:
	var st := BikeState.new(); st.speed = 70.0 / 3.6; ok("70 bei 50, kurz (1 s): zählt nicht", fahr(st, {limit = 50}, 1.0).is_empty()); st.speed = 13.0; fahr(st, {limit = 50}, 1.0)
	st.speed = 58.0 / 3.6; ok("58 bei 50, lange: zählt nicht", fahr(st, {limit = 50}, 20.0).is_empty()); st.speed = 80.0 / 3.6; var v := fahr(st, {limit = 50}, 2.0); ok("80 bei 50, 2 s: Verstoß", ids(v) == ["tempo"] and v[0].wert == 27.0 and v[0].schwere == 2, v)
	st.speed = 60.0 / 3.6; ok("60 danach: hält an, Höchstwert bleibt", fahr(st, {limit = 50}, 3.0)[0].wert == 27.0); st.speed = 50.0 / 3.6; ok("50: wirkt kurz nach", fahr(st, {limit = 50}, 0.5).size() == 1); ok("dann vorbei", fahr(st, {limit = 50}, 2.0).is_empty())
	st.speed = 120.0 / 3.6; ok("kein Limit (0): nie zu schnell", fahr(st, {limit = 0}, 5.0).is_empty()); ok("Schwere 3 bei +67", fahr(st, {limit = 50}, 3.0)[0].schwere == 3); st.speed = 0.0; fahr(st, {}, 3.0)
	st.speed = 10.0; ok("Gehweg gestreift (0,8 s)", fahr(st, {gehweg = true}, 0.8).is_empty()); fahr(st, {}, 2.0); ok("Gehweg gefahren (2 s)", hat_id(fahr(st, {gehweg = true, strasse = false}, 2.0), "gehweg")); fahr(st, {}, 3.0)
	ok("Gegenrichtung kurz", fahr(st, {gegenrichtung = true}, 2.0).is_empty()); fahr(st, {}, 3.0); ok("Gegenrichtung lang", hat_id(fahr(st, {gegenrichtung = true}, 4.0), "gegenrichtung")); fahr(st, {}, 3.0)
	st.headlight = false; ok("nachts Licht vergessen, 3 s Zeit", fahr(st, {nacht = true}, 3.0).is_empty()); ok("nachts dauerhaft ohne", hat_id(fahr(st, {nacht = true}, 4.0), "licht")); st.headlight = true; ok("Licht an: sofort gut", fahr(st, {nacht = true}, 1.0).is_empty()); st.headlight = false; ok("tagsüber ohne Licht: egal", fahr(st, {}, 20.0).is_empty()); st.headlight = true
	ok("Wheelie 8 m: egal", fahr(st, {wheelie_meter = 8.0}, 1.0).is_empty()); v = fahr(st, {wheelie_meter = 25.0}, 0.1); ok("Wheelie 25 m: sofort", ids(v) == ["wheelie"] and v[0].schwere == 2); v = fahr(st, {wheelie_meter = 80.0}, 0.5); ok("80 m: schwer", v[0].schwere == 3 and v[0].wert == 80.0); ok("wirkt nach dem Aufsetzen nach", fahr(st, {}, 1.0)[0].wert == 80.0); ok("dann weg", fahr(st, {}, 2.0).is_empty()); ok("Wheelie im Gelände: frei", fahr(st, {wheelie_meter = 80.0, strasse = false}, 2.0).is_empty())
	# Flackern: Strassenerkennung springt hin und her
	Z.abmelden("s51"); fahr(st, {}, 2.0); var weg := 0
	for i in 60: if Z.verstoss(st, {strasse = i % 3 == 0, dt = 0.1}).is_empty(): weg += 1
	ok("Flackern der Straßenerkennung stört nicht", weg == 0, weg)
	neu(); st.speed = 80.0 / 3.6; st.crashed = true; ok("gestürzt: kein Verstoß", fahr(st, {limit = 50, gehweg = true}, 5.0).is_empty()); st.crashed = false
	var a := BikeState.new(); a.speed = 80.0 / 3.6; fahr(a, {limit = 50}, 3.0); ok("Zeitfilter je Moped getrennt", fahr(st, {limit = 50}, 0.5).is_empty()); fahr(a, {limit = 50}, 1.0); ok("zweimal im selben Moment fragen ändert nichts", Z.verstoss(a, {limit = 50, dt = 0.0}) == Z.verstoss(a, {limit = 50, dt = 0.0}))
	Z.vergessen(); var t0 := Time.get_ticks_msec(); var kam := 0; while Time.get_ticks_msec() - t0 < 2200: if not Z.verstoss(a, {limit = 50}).is_empty() and kam == 0: kam = Time.get_ticks_msec() - t0
	ok("ohne dt läuft die echte Uhr (1,5 s)", kam > 1300 and kam < 1900, kam)

func t_strassenlage() -> void:
	var st := BikeState.new(); st.speed = 48.0 / 3.6
	ok("legal und normal: 2 Minuten nichts", fahr(st, {limit = 50, nacht = true, wheelie_meter = 3.0}, 120.0).is_empty()); ok("leeres ctx geht", Z.verstoss(st).is_empty()); ok("ohne Zustand geht", Z.verstoss(null, {}).is_empty()); st.speed = -1.2; ok("Moped auf dem Gehweg schieben ist erlaubt", fahr(st, {gehweg = true, nacht = true}, 8.0).is_empty()); st.speed = -4.0; ok("rückwärts auf dem Gehweg fahren nicht", hat_id(fahr(st, {gehweg = true}, 3.0), "gehweg"))

func t_sicht() -> void:
	var st := BikeState.new(); st.speed = 10.0; G.state.money = 5000; bau([teil("zylinder", "70")]); var v := fahr(st, {}, 2.0); ok("70er mit Serienauspuff fällt von außen nicht auf", v.size() == 1 and v[0].id == "umbau" and v[0].sicht == 0.0, v)
	bau([teil("auspuff", "resonanz")]); v = fahr(st, {}, 2.0); ok("mit Resonanzauspuff hört man ihn (20 m)", v[0].sicht == 20.0); Z.abmelden("s51"); v = fahr(st, {}, 2.0); ok("ohne Schild sieht man es ab 20 m", v.filter(func(x: Dictionary) -> bool: return x.id == "kennzeichen")[0].sicht == 20.0)
	for x: Dictionary in v: ok("Felder vollständig: " + x.id, x.has_all(["id", "text", "schwere", "sicht", "wert"]) and x.schwere >= 1 and x.schwere <= 3)

	# abgeschraubt: bleibt legal, faellt aber manchmal auf
	neu(); G.state.bikes.s51.parts.blinker = "bli_ohne"; G.state.bikes.s51.parts.spiegel = "spi_ohne"; G.state.bikes.s51.parts.ruecklicht = "rue_ohne"; var s: Dictionary = Z.status("s51"); ok("ohne Blinker, Spiegel, Rücklicht: weiter legal, mit Hinweis", s.legal and s.hinweise.size() == 1 and "Blinker" in s.hinweise[0], s.hinweise)
	v = Z.maengel("s51"); ok("drei Kleinigkeiten mit Chance unter 20 %", v.size() == 3 and v.all(func(x: Dictionary) -> bool: return x.schwere == 1 and x.chance > 0.0 and x.chance < 0.2), v); var k: Dictionary = Z.kontrolle([]); ok("erste Kontrolle: nur Verwarnung", k.verwarnung and k.summe == 0 and k.posten.size() == 3, k.karte); k = Z.kontrolle([]); ok("danach kleines Geld", k.summe > 0 and k.summe <= 30, k.summe)
	neu(); G.state.bikes.s51.parts.kennzeichen = "ken_ohne"; v = Z.maengel("s51"); ok("angemeldet, Halter ab: nur manchmal", v.size() == 1 and v[0].id == "kennzeichen" and v[0].chance < 0.5, v); Z.abmelden("s51"); ok("gar nicht angemeldet: fällt immer auf", Z.maengel("s51").all(func(x: Dictionary) -> bool: return not x.has("chance")))
	neu(); G.state.bikes.s51.parts.kennzeichen = "ken_seite"; ok("seitlicher Halter: legal, fällt selten auf", Z.status("s51").legal and Z.maengel("s51")[0].id == "lesbar" and Z.maengel("s51")[0].chance < 0.1); neu(); ok("Serie: keine Mängel", Z.maengel("s51").is_empty())

func t_bussgeld() -> void:
	var vor := 0; var steigt := true
	for d in range(1, 100): var b: int = B.tempo(d); steigt = steigt and b >= vor; vor = b
	ok("Tempo-Strafe steigt immer", steigt); ok("Blitzer mit Toleranz", B.blitzer(53.0, 50.0) == 0 and B.blitzer(60.0, 50.0) == 15 and B.blitzer(100.0, 0.0) == 0)
	var e: Dictionary = B.berechnen([{id = "licht", text = "a", schwere = 1}]); ok("ein Verstoß zählt voll", e.summe == 10 and e.posten.size() == 1); e = B.berechnen([{id = "anmeldung", schwere = 3}, {id = "kennzeichen", schwere = 2}]); ok("der zweite zählt halb", e.summe == 65 + 12, e.summe)
	e = B.berechnen([{id = "licht", schwere = 1}, {id = "licht", schwere = 1}, {id = "neuerverstoss"}]); ok("doppelte einmal, unbekannte gehen", e.posten.size() == 2 and e.posten.all(func(p: Dictionary) -> bool: return p.spruch != ""), e.posten)
	var alles := []; for k: String in B.TABELLE: alles.append({id = k, schwere = 3})
	alles.append({id = "tempo", schwere = 3, wert = 90}); e = B.berechnen(alles); var sum := 0; for p: Dictionary in e.posten: sum += p.betrag
	ok("Obergrenze je Kontrolle", e.summe == B.HOECHST and sum == e.summe, e.summe); ok("nichts = nichts", B.berechnen([]).summe == 0)
	var ak: Array = B.sammeln([{id = "tempo", schwere = 1, wert = 12.0}], [{id = "tempo", schwere = 2, wert = 25.0}, {id = "licht", schwere = 1, wert = 0.0}]); ak = B.sammeln(ak, [{id = "tempo", schwere = 1, wert = 11.0}]); ok("Akte merkt das Schlimmste", ak.size() == 2 and ak[0].wert == 25.0, ak); ok("Flucht wird teurer", B.betrag(B.flucht(1)) < B.betrag(B.flucht(2)) and B.betrag(B.flucht(9)) == 120)

func t_raten() -> void:
	G.state.money = 1000; var r: Dictionary = B.kassieren(100); ok("genug Geld: sofort bezahlt", r.bezahlt == 100 and r.offen == 0 and not r.raten and G.state.money == 900)
	neu(100); r = B.kassieren(200); ok("knapp: höchstens 60 % sofort, Rest als Rate", r.bezahlt == 60 and r.offen == 140 and r.raten and G.state.money == 40 and not "{" in r.text, r); await process_frame
	neu(10); r = B.kassieren(155); ok("fast pleite: nichts sofort", r.bezahlt == 0 and G.state.money == 10 and r.offen == 155); neu(0); r = B.kassieren(155); ok("ganz pleite: kein Absturz", r.bezahlt == 0 and G.state.money == 0)
	neu(0); B.kassieren(50); G.add_money(80); await process_frame; await process_frame; ok("Einnahme 80: 20 gehen ab", G.state.money == 60 and B.offen() == 30, [G.state.money, B.offen()]); toasts.clear()
	G.add_money(400); await process_frame; await process_frame; ok("letzte Rate: nie mehr als offen, Meldung", G.state.money == 430 and B.offen() == 0 and toasts.size() == 1, toasts); G.add_money(100); await process_frame; ok("danach wieder alles behalten", G.state.money == 530)
	neu(5); for i in 12: B.kassieren(300)
	ok("Schulden sind gedeckelt", B.offen() == B.SCHULD_MAX, B.offen()); G.state = JSON.parse_string(JSON.stringify(G.state)); ok("Schulden überleben Speichern", B.offen() == B.SCHULD_MAX); G.state.money = 100; ok("abbezahlen soweit es reicht", B.abbezahlen() == 100 and G.state.money == 0 and B.offen() == B.SCHULD_MAX - 100)
	neu(150); var g: Array = []; E.money_changed.connect(func(w: int, _d: int) -> void: g.append(w)); B.kassieren(500); g.clear(); G.add_money(40); await process_frame; await process_frame; ok("HUD sieht am Ende den richtigen Stand", g[-1] == G.state.money, g)
	var min_geld := 99999; neu(150); for i in 40: G.add_money(60); await process_frame; B.kassieren(260); min_geld = mini(min_geld, G.state.money)
	ok("40 Strafen in Folge: nie pleite", min_geld >= 20, min_geld)

func t_konto() -> void:
	# Zusammenspiel mit dem Kontobuch der Jobs (falls vorhanden)
	if not ResourceLoader.exists("res://scripts/jobs/jobs.gd"): print("   -      jobs.gd gibt es noch nicht"); return
	var j: Node = load("res://scripts/jobs/jobs.gd").new(); root.add_child(j); await process_frame
	if j.get("konto") == null: print("   -      kein Kontobuch"); j.free(); return
	G.state.money = 500; B.kassieren(90); var l: Array = j.konto.liste(1); ok("Bußgeld steht im Kontobuch", l.size() == 1 and l[0].text == "Bußgeld" and int(l[0].betrag) == -90, l); Z.anmelden("s51", "gross"); l = j.konto.liste(1); ok("Anmeldung steht im Kontobuch", "Anmeldung" in str(l[0].text), l); j.queue_free(); await process_frame

func t_kontrolle() -> void:
	var k: Dictionary = Z.kontrolle([]); ok("legal: alles sauber, kostet nichts", k.sauber and k.summe == 0 and G.state.money == 150 and k.text != "" and k.hallo != "" and k.tschuess != "", k.text)
	neu(); k = Z.kontrolle([{id = "licht", text = "Nachts ohne Licht", schwere = 1, wert = 0.0}]); ok("erstes Mal, Kleinkram: Verwarnung", k.verwarnung and k.summe == 0 and G.state.money == 150, k.karte); k = Z.kontrolle([{id = "licht", text = "Nachts ohne Licht", schwere = 1, wert = 0.0}]); ok("zweites Mal kostet", k.summe == 10 and G.state.money == 140)
	neu(400); Z.abmelden("s51"); var st := BikeState.new(); st.speed = 80.0 / 3.6; var akte: Array = B.sammeln([], fahr(st, {limit = 50}, 3.0)); k = Z.kontrolle(akte); ok("ohne Anmeldung und zu schnell", k.posten.size() == 3 and k.summe == 70 + 32 + 12 and k.bezahlt == k.summe, [k.summe, k.posten]); print(k.karte.indent("        "))
	st.speed = 10.0; ok("Schonfrist: Papiere zählen gerade nicht", fahr(st, {}, 5.0).is_empty()); ok("bei 'hart' schon", not fahr(st, {schonfrist = false}, 3.0).is_empty()); fahr(st, {}, 5.0); st.speed = 80.0 / 3.6; ok("Fahrfehler zählen trotzdem", ids(fahr(st, {limit = 50}, 3.0)) == ["tempo"]); st.speed = 10.0; fahr(st, {}, 5.0)
	E.time_changed.emit(17.9); ok("kurz vor Ende noch Schonfrist", fahr(st, {}, 3.0).is_empty()); E.time_changed.emit(18.2); ok("nach 6 Spielstunden vorbei", hat_id(fahr(st, {}, 3.0), "anmeldung")); ok("anmelden, alles gut", Z.anmelden("s51", "versicherung") and fahr(st, {}, 5.0).is_empty()); k = Z.kontrolle([B.flucht(2)]); ok("Flucht steht auf der Karte", k.summe == 80, k.summe)

func t_vorteile() -> void:
	var v: Dictionary = Z.vorteile("s51"); ok("legal: besserer Lohn und Sponsoren", v.legal and v.lohn > 1.0 and v.sponsoren and v.einsatz == 1.0, v); Z.abmelden("s51"); v = Z.vorteile("s51"); ok("illegal: höherer Einsatz", not v.legal and v.lohn == 1.0 and v.einsatz > 1.0 and not v.sponsoren, v)

func t_angebote() -> void:
	var l: Array = Z.angebote("s51"); ok("Serie: klein (verlängern), groß, abmelden", l.map(func(a: Dictionary) -> String: return a.art) == ["versicherung", "gross", "keine"] and l[0].aktiv and "verlängern" in l[0].titel, l.map(func(a: Dictionary) -> Array: return [a.titel, a.kosten]))
	bau([teil("zylinder", "70")]); l = Z.angebote("s51"); ok("70er: klein mit Warnung, Eintragen gesperrt mit Grund", l.size() == 4 and not l[0].legal_danach and l[0].grund != "" and not l[2].moeglich and l[2].grund != "", l[2]); G.state.money = 5000; Z.anmelden("s51", "gross"); l = Z.angebote("s51", "handy"); ok("groß angemeldet: Eintragen möglich", l[2].moeglich and l[2].legal_danach and l[2].kosten == Z.kosten("s51", "eintragung", "handy"), l[2])
	for a: Dictionary in l: ok("Angebot vollständig: " + a.titel, a.has_all(["art", "titel", "text", "kosten", "aktiv", "moeglich", "legal_danach", "grund"]) and a.text != "")
	ok("fremdes Moped: leer", Z.angebote("gibtsnicht").is_empty())

func t_tempo() -> void:
	bau([teil("zylinder", "70"), teil("auspuff", "resonanz")]); var st := BikeState.new(); st.speed = 80.0 / 3.6; Z.verstoss(st, {}); var ctx := {limit = 50, nacht = true, gehweg = true, gegenrichtung = true, wheelie_meter = 30.0, dt = 0.1}; var t := Time.get_ticks_usec()
	for i in 2000: Z.verstoss(st, ctx)
	var us := (Time.get_ticks_usec() - t) / 2000.0; ok("verstoss(): unter 0,3 ms je Aufruf", us < 300.0, "%.0f µs" % us); t = Time.get_ticks_usec(); for i in 500: Z.status("s51")
	us = (Time.get_ticks_usec() - t) / 500.0; ok("status(): unter 0,3 ms", us < 300.0, "%.0f µs" % us); bau([teil("vergaser", "21")]); t = Time.get_ticks_usec(); Z.status("s51"); us = Time.get_ticks_usec() - t; ok("nach Umbau einmal neu rechnen: unter 40 ms", us < 40000.0, "%.1f ms" % (us / 1000.0))
