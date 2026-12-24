extends RefCounted
## Was die drei von der Spätschicht sagen. Hängt ab von: Zustand des Mopeds, Tuning, Uhrzeit, Geld, Vertrauen, Polizei draußen, Beifahrer.
##   zeile(wer, lage, s) -> String     eine Zeile (wiederholt sich erst, wenn alle dran waren); s = spaetschicht.gd
##   waehle(lage, s) -> [wer, lage]    wer etwas sagt und welche Lage am besten passt ("" = normale Ankunft)
## Lagen: tor_auf, tor_klemmt, erstes_mal, tschuess, tschuess_nacht, polizei, kaputt, muede, wie_neu, langsam, schnell, voll, serie, pleite, reich, morgen, nacht, spaet, fremd, freund, familie, beifahrer, angebot, gekauft, kein_geld, arbeit, fertig, gut_geschraubt, warten
const T := {
	toni = {
		tor_auf = ["Hupkonzert? Das kann nur einer sein. Komm rein!", "Tor geht auf! Bauch einziehen!", "Rein mit der Fuhre, bevor der Olaf wieder schimpft!"],
		tor_klemmt = ["Da steht was im Tor! Schieb mal weg.", "Stopp, stopp! Das Tor hat grad was gespürt."],
		erstes_mal = ["Willkommen in der Spätschicht! Oben Burger, unten Kolben. Ich bin der Toni."],
		tschuess = ["Fahr vorsichtig! Und wenn's kracht: Ich war's nicht.", "Drück aufs Gas, aber erst draußen!", "Bis bald! Bring das nächste Mal Kuchen mit."],
		tschuess_nacht = ["Leise raus, oben schläft das halbe Städtle.", "Licht an, Mund zu. Dich hat hier keiner gesehen."],
		polizei = ["Schnell runter! Bei uns sucht dich keiner.", "Blaulicht? Was für ein Blaulicht? Setz dich, trink was.", "Hier unten gibt's keinen Empfang. Und keine Polizei."],
		kaputt = ["Oha. Was hast du mit dem armen {teil} gemacht?", "Der Motor klingt wie eine Dose voller Schrauben. Das richten wir.", "{teil} ist hin. Halb so wild, ich hatte schon Schlimmeres. Gestern."],
		muede = ["{teil} macht's nicht mehr lang. Sagt mir mein Knie.", "Hörst du das Rasseln? Ich schon. Seit der Autobahnbrücke."],
		wie_neu = ["Alles sauber! Da könnte man vom Zylinder essen.", "Die läuft wie am ersten Tag. Also wie an MEINEM ersten Tag."],
		langsam = ["{kmh} km/h? Da überholt dich ja die Oma mit dem Rollator.", "Brav, brav. Aber da geht noch was. Da geht IMMER was."],
		schnell = ["{kmh} km/h! Ich hol mal kurz ein Taschentuch.", "Die geht {kmh}? Respekt. Und ich dachte, nur ich spinne."],
		voll = ["{ps} PS! Damit ziehst du den Kirchturm um.", "{ps} PS. Früher hatte mein erstes Auto weniger."],
		serie = ["Alles Serie? Das ist, als würdest du Pommes ohne Salz essen.", "Noch ganz original! Da juckt's mir in den Fingern."],
		pleite = ["Leerer Geldbeutel? Fahr ein paar Kurier-Runden, ich lauf nicht weg.", "Kein Geld ist keine Schande. Kein Drehmoment schon."],
		reich = ["{geld} € in der Tasche? Setz dich, lieber Freund, setz dich!", "Mit so viel Geld bauen wir ein Mondfahrzeug."],
		morgen = ["Morgen! Der Kaffee ist stark genug zum Entfetten.", "Schon wach? Ich hab noch gar nicht aufgehört."],
		nacht = ["Nachts laufen Motoren besser. Kühle Luft! Ist wissenschaftlich. Glaub ich.", "Jetzt wird's gemütlich. Fritteuse aus, Schrauber an."],
		spaet = ["Es ist {uhr} Uhr. Perfekt für einen neuen Zylinder!", "Um die Zeit kommen nur Leute mit guten Ideen."],
		fremd = ["Neu hier? Fass nix an, was heiß ist. Also gar nix.", "Ich bau die stärksten Motoren im Landkreis. Sagt jeder. Also ich."],
		freund = ["Da ist er ja! Ich hab grad von deinem Zylinder geträumt.", "Für dich hab ich den guten Kolben aufgehoben."],
		familie = ["Familie! Komm her, der Schraubenschlüssel liegt an deinem Platz.", "Der Kolben mit deinem Namen läuft wie Butter. Heiße Butter."],
		beifahrer = ["Zu zweit da? Dann hält einer die Lampe!", "Hallo ihr zwei! Setzt euch, aber nicht auf die Kupplung."],
		angebot = ["Pass auf, nur heute Nacht: {was}. Der Preis ist eigentlich zu schön.", "Ich hab da was unterm Tisch. {was}. Morgen ist es weg."],
		gekauft = ["Ha! Gute Wahl. Halt dich beim Anfahren fest.", "Sitzt! Wenn dich einer fragt: Das war schon immer drin."],
		kein_geld = ["Das reicht nicht ganz. Ich leg's dir zur Seite. Bis fünf.", "Knapp daneben! Der Olaf gibt keinen Kredit. Ich hab gefragt."],
		arbeit = ["Gib mir den Zehner. Nein, den anderen Zehner!", "Das ziehen wir an, bis es singt.", "Schau weg, jetzt kommt der große Hammer. Spaß!"],
		fertig = ["Fertig! Schöner kriegt das keiner hin. Nicht mal ich morgen.", "So. Das hält länger als mein Rücken."],
		gut_geschraubt = ["Sauber angezogen! Du klaust mir noch den Job.", "Das war genau richtig. Hast du heimlich geübt?"],
		warten = ["Na, was darf's sein? Mehr Hubraum? Noch mehr Hubraum?", "Ich erzähl dir mal vom schnellsten Moped der Welt. Meins.", "Weißt du, was fehlt? Musik und fünf Kubik."]},
	jessi = {
		tor_auf = ["Ist offen.", "Zweimal hupen. Du lernst schnell.", "Rein. Zieht."],
		tor_klemmt = ["Da liegt was im Tor. Merkt man, wenn man schaut.", "Tor geht nicht zu. Weg da."],
		erstes_mal = ["Aha. Leonie hat geplaudert. Na gut. Ich bin Jessi. Alles mit Strom gehört mir."],
		tschuess = ["Fahr. Ich hab zu tun.", "Bis dann. Kerze im Blick behalten.", "Mach nichts kaputt, was ich gerade eingestellt hab."],
		tschuess_nacht = ["Licht funktioniert. Mach es auch an.", "Gute Nacht. Oder guten Morgen. Je nachdem."],
		polizei = ["Sie stehen oben. Du sitzt unten. Problem gelöst.", "Motor aus, dann hört dich keiner.", "Ich hab nichts gesehen. Ich hab Schaltpläne gelesen."],
		kaputt = ["{teil} ist kaputt. Überrascht mich nicht.", "Ich seh's schon von hier. {teil}. Dauert nicht lang.", "Du bist SO damit gefahren? Mutig."],
		muede = ["{teil} hat noch ein paar Kilometer. Ein paar.", "Ich würd {teil} machen, bevor es am Waldrand passiert."],
		wie_neu = ["Nichts zu tun. Selten schön.", "Zündung passt, Gemisch passt. Ich bin fast stolz."],
		langsam = ["{kmh} km/h. Immerhin hält der Tacho durch.", "Langsam ist auch ein Tempo."],
		schnell = ["{kmh} km/h. Der Tacho geht übrigens nur bis 100.", "Bei {kmh} km/h solltest du wissen, wo die Bremse ist."],
		voll = ["{ps} PS. Und die Kabel sind noch von der Oma. Zeig mal her.", "{ps} PS. Viel Leistung. Hoffentlich auch viel Verstand."],
		serie = ["Original. Funktioniert. Kann man so lassen.", "Serie. Wenigstens hat noch keiner dran rumgebastelt."],
		pleite = ["{geld} €. Das reicht für eine Kerze. Vielleicht.", "Selber schrauben kostet nichts. Nur Nerven."],
		reich = ["{geld} €. Und dann kommst du mit DIESEM Rücklicht?", "Geld da. Dann machen wir es gleich richtig."],
		morgen = ["Morgen. Kaffee zuerst, dann Fragen.", "Du bist früh. Ich bin noch von gestern."],
		nacht = ["Nachts ist es ruhig. War es zumindest.", "Schicht vorbei, Lötkolben heiß."],
		spaet = ["{uhr} Uhr. Schläfst du auch mal?", "Um {uhr} Uhr zählt kein Mensch die Umdrehungen. Ich schon."],
		fremd = ["Hallo. Nichts verstellen. Danke.", "Wenn's nicht anspringt: Benzinhahn. Frag nicht, warum ich das sage."],
		freund = ["Ach, du. Gut.", "Ich hab dir einen Kaffee gemacht. Bild dir nichts ein."],
		familie = ["Du darfst mein Messgerät benutzen. Das darf sonst keiner.", "Schön, dass du da bist. So. Genug Gefühle."],
		beifahrer = ["Zu zweit auf der Bank. Reifendruck geprüft? Dachte ich mir.", "Hallo. Einer von euch hält mal kurz das Kabel."],
		angebot = ["Ich hätte gerade Zeit. {was}. Preis steht dran.", "{was}. Nur weil heute nichts los ist."],
		gekauft = ["Gut. Dauert nicht lang.", "Erledigt. Hörst du den Unterschied? Solltest du."],
		kein_geld = ["Reicht nicht. Ist aber bis fünf da.", "Zu wenig. Nächstes Mal."],
		arbeit = ["Kurz still halten. Du auch.", "Halbe Umdrehung zurück. Da ist es.", "Kabel sind wie Pommes. Nur nicht so lecker."],
		fertig = ["Läuft. Natürlich läuft es.", "Fertig. Kannst schauen, aber nicht anfassen."],
		gut_geschraubt = ["Sauber. Hätte ich auch so gemacht. Fast.", "Nicht schlecht. Das sag ich nicht oft."],
		warten = ["Nimm dir einen Hocker. Der wackelt, aber er hält.", "Wenn du nichts brauchst: Der Tresen oben sucht noch Leute.", "Gemisch zu fett riecht man. Zu mager hört man."]},
	olaf = {
		tor_auf = ["Pssst! Rein, schnell, und Licht aus!", "Hat dich einer gesehen? Rein mit dir.", "Einmal hupen hätt auch gereicht. Nein, hätt es nicht."],
		tor_klemmt = ["Das Tor! Weg vom Tor! Da kann ja jeder reinschauen!", "Bitte nicht im Eingang parken. Das fällt auf."],
		erstes_mal = ["Oben ist ein Lager. Nur ein Lager. Verstanden? Ich bin Olaf, ich leite die Nachtschicht."],
		tschuess = ["Raus, aber leise. Du warst Pommes kaufen, klar?", "Wenn einer fragt: Das ist ein Kühlraum.", "Erst schauen, dann rausfahren. Dann unschuldig gucken."],
		tschuess_nacht = ["Standgas! Nur Standgas, bis du an der Straße bist.", "Gute Nacht. Dieses Tor gibt es übrigens nicht."],
		polizei = ["Die stehen ECHT vor der Tür? Ganz ruhig. Ich bin ganz ruhig.", "Keiner atmet. Der Schuppen ist leer. Der war immer leer.", "Du bleibst hier, bis die weg sind. Es gibt Kaffee."],
		kaputt = ["{teil} ist durch. Auf die Bühne damit, dann schau ich.", "Damit fährst du mir nicht wieder rauf. {teil} muss gemacht werden.", "Der Schaden an {teil} ist laut. Laut ist schlecht."],
		muede = ["{teil} ist bald fällig. Ich mach mir da Sorgen. Ich mach mir immer Sorgen.", "Schau, {teil} hat Spiel. Heute noch wenig."],
		wie_neu = ["Alles fest, alles dicht. Heut schlaf ich gut.", "Kein Tropfen Öl auf meinem Boden. So mag ich das."],
		langsam = ["{kmh} km/h. Sehr gut. Unauffällig.", "Die ist schön leise und langsam. Lass sie bloß so."],
		schnell = ["{kmh} km/h? Das hab ich nicht gehört. Das will ich nicht hören.", "Mit {kmh} km/h merken das ALLE. Der Bürgermeister. Alle!"],
		voll = ["{ps} PS. Da brauchst du Bremsen. Und ich einen Tee.", "{ps} PS und die Gabel von früher? Das lassen wir so nicht."],
		serie = ["Endlich mal was Unauffälliges.", "Original mit Papieren? Dich mag ich."],
		pleite = ["Fahr was aus für uns. Leise. Dann reden wir übers Geld.", "Knapp bei Kasse? Ein loses Schutzblech kostet nichts, nur Zeit."],
		reich = ["{geld} €? Bitte nicht rumzeigen. Neue Reifen wären schlau.", "Leg das Geld in gute Bremsen. Das merkt keiner. Nur du."],
		morgen = ["Morgen. Um sechs kommt die Frühschicht, dann sind wir ein Lager.", "Früh dran. Die Lieferanten auch. Kopf einziehen."],
		nacht = ["Nachtschicht. Oben zwei Kunden, unten ein Moped. Läuft.", "Nachts ist alles halb so auffällig."],
		spaet = ["{uhr} Uhr und du knatterst durchs ganze Städtle. Na bravo.", "Um {uhr} Uhr darf hier offiziell nur die Fritteuse laufen."],
		fremd = ["Du warst nie hier, und ich heiße nicht Olaf. Gut?", "Schuhe abputzen. Und kein Wort oben am Tresen."],
		freund = ["Komm rein. Dein Kaffee steht beim Reifenstapel.", "Bei dir muss ich nicht mal zum Tor schauen. Hab ich aber."],
		familie = ["Dein Haken ist hinten links. Der mit deinem Namen. Ganz klein.", "Wenn ich mal Urlaub mach, machst du das Tor. Falls ich mal Urlaub mach."],
		beifahrer = ["Zu zweit? Das sind ja schon ZWEI Zeugen!", "Hallo zusammen. Bitte beide leise sein."],
		angebot = ["Heute Nacht ist wenig los. {was}. Sag's nicht weiter.", "{was}. Günstiger wird's nicht. Und leise ist es auch."],
		gekauft = ["Erledigt. Quittung gibt's keine. Hat's nie gegeben. Doch, gibt's oben.", "Gut so. Jetzt klappert nichts mehr. Ich hab genau hingehört."],
		kein_geld = ["Das reicht nicht. Ist nicht schlimm. Leise weinen, bitte.", "Fahr noch eine Runde für uns. Bis fünf gilt der Preis."],
		arbeit = ["Nicht hämmern! Ich sag's ja nur. Sanft klopfen.", "Das drück ich gerade. Und keiner hat's gesehen.", "Festhalten. Ruhig. Und leise."],
		fertig = ["So. Rund, fest und leise.", "Fertig. Sieht aus, als wär nie was gewesen. Genau so."],
		gut_geschraubt = ["Kein Quietschen, kein Krach. Du bist ein Naturtalent.", "Ordentlich. Und so schön leise."],
		warten = ["Setz dich aufs Sofa. Der linke Sitz ist aus einem Unfallwagen. Der rechte auch.", "Hörst du das? Nein? Eben. So muss das sein.", "Wenn oben die Glocke geht, sind wir ein Kühlraum."]}}
static var _dran := {}; static var _wert := {}; static var _wert_h := 0

static func zeile(wer: String, lage: String, s: Node) -> String:
	var a: Array = (T.get(wer, {}) as Dictionary).get(lage, []); if a.is_empty(): a = (T.get(wer, {}) as Dictionary).get("warten", []); lage = "warten"
	if a.is_empty(): return ""
	var k := wer + "/" + lage; var rest: Array = _dran.get(k, []); if rest.is_empty(): rest = range(a.size()); rest.shuffle(); if rest.size() > 1 and a[rest[0]] == _dran.get(k + "!", ""): rest.reverse()
	var t: String = a[rest.pop_front()]; _dran[k] = rest; _dran[k + "!"] = t; return _fuelle(t, s)
static func _fuelle(t: String, s: Node) -> String:
	if not t.contains("{"): return t
	var w := werte(s); t = t.format(w); return t.substr(0, 1).to_upper() + t.substr(1)

## Lage des Spielers auf einen Blick (auch für Tests)
static func werte(s: Node) -> Dictionary:
	var G: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game"); var z := {teil = "das Teil", kmh = 60, ps = "3,7", geld = int(G.state.get("money", 0)) if G.state is Dictionary else 0, uhr = 12, was = "Ein guter Preis", zust = 1.0, defekt = false, serie = true, wer = "toni"}
	if s and s.has_meta("was"): z.was = str(s.get_meta("was"))
	if s and s.has_method("stunde"): z.uhr = int(s.stunde())
	var p: Variant = G.player if is_instance_valid(G.player) else null; if p == null or not p.get("cfg") is Dictionary and not G.state is Dictionary: return z
	var c: Dictionary = G.config(); var h := hash([c.get("parts", {}), G.state.get("current", "")]); if h != _wert_h: _wert_h = h; _wert = (load("res://scripts/bike/dyno.gd") as GDScript).stats(c)
	var d := _wert; z.kmh = int(d.get("vmax", 60)); z.ps = str(snappedf(float(d.get("ps", 3.7)), .1)).replace(".", ",")
	var werk: Dictionary = G.catalog.get("bikes", {}).get(str(G.state.get("current", "s51")), {}).get("stock", {}); for k: String in c.get("parts", {}): if werk.get(k, c.parts[k]) != c.parts[k]: z.serie = false
	var v: Variant = p.get("verschleiss"); if v and v.has_method("teile"):
		for t: Dictionary in v.teile():
			var x := float(t.zustand) - (1.0 if not (t.defekt as Dictionary).is_empty() else 0.0); if x < float(z.zust): z.zust = x; z.teil = _der(str(t.name)); z.defekt = not (t.defekt as Dictionary).is_empty(); z.wer = str(t.wer)
	return z
const DER := {kerze = "die ", zuendkerze = "die ", kolben = "der ", zylinder = "der ", kurbelwelle = "die ", vergaser = "der ", luftfilter = "der ", kruemmer = "der ", auspuff = "der ", kupplung = "die ", getriebe = "das ", ritzel = "das ", kette = "die ", reifen = "der ", gabel = "die ", lenker = "der ", zuendung = "die ", tacho = "der ", membran = "die ", zylinderkopf = "der ", motorgehaeuse = "das ", scheinwerfer = "der ", ruecklicht = "das ", kennzeichen = "das "}
static func _der(n: String) -> String: var k := n.to_lower().replace("ü", "ue").replace("ä", "ae").replace("ö", "oe"); return (DER[k] + n) if DER.has(k) else "das Teil hier (%s)" % n

static func waehle(lage: String, s: Node) -> Array:
	var N := ["toni", "jessi", "olaf"]; var w: String = N.pick_random(); if lage == "tor_auf": return ["olaf" if randf() < .5 else w, lage]
	if lage == "erstes_mal": return ["olaf", lage]
	if lage == "tor_klemmt": return ["olaf" if randf() < .6 else w, lage]
	var h := float(s.stunde()) if s and s.has_method("stunde") else 12.0; if lage == "tschuess": return [w, "tschuess_nacht" if h >= 22.0 or h < 5.0 else "tschuess"]
	if lage != "": return [w, lage]
	if s and s.has_method("gesucht") and s.gesucht(): return ["olaf" if randf() < .6 else w, "polizei"]
	var z := werte(s); if z.defekt: return [z.wer, "kaputt"]
	var L: Array = [[w, "warten", 1.0]]; var sp: Node = (Engine.get_main_loop() as SceneTree).get_first_node_in_group("spaet"); var st := int(sp.stufe(w)) if sp else 0
	L.append([w, ["fremd", "fremd", "freund", "freund", "familie"][clampi(st, 0, 4)], 1.6]); if s and s.has_method("mit_beifahrer") and s.mit_beifahrer(): L.append([w, "beifahrer", 3.0])
	if float(z.zust) < .55: L.append([z.wer, "muede", 3.0])
	elif float(z.zust) > .93: L.append([w, "wie_neu", .8])
	if z.serie: L.append([w, "serie", 1.2])
	elif int(z.kmh) >= 90: L.append([w, "schnell", 1.6])
	if int(z.kmh) < 66: L.append([w, "langsam", .8])
	if float(str(z.ps).replace(",", ".")) >= 12.0: L.append([w, "voll", 1.6])
	if int(z.geld) < 40: L.append([w, "pleite", 1.4])
	elif int(z.geld) > 1500: L.append([w, "reich", 1.4])
	if h >= 5.0 and h < 9.0: L.append([w, "morgen", 1.6])
	elif h >= 23.5 or h < 5.0: L.append([w, "spaet", 1.8])
	elif h >= 20.0: L.append([w, "nacht", 1.6])
	var sum := 0.0; for e: Array in L: sum += float(e[2])
	var r := randf() * sum; for e: Array in L: r -= float(e[2]); if r <= 0.0: return [e[0], e[1]]
	return [w, "warten"]
