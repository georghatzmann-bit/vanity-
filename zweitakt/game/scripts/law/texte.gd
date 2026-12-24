extends RefCounted
## Alle Spruchtexte rund um Kontrolle, Maengelkarte, Funk, Rathaus und Pruefstelle. Nur Text, keine Logik.
##   hole(topf, werte := {}) -> String     zufaelliger Text, nie zweimal derselbe hintereinander. {platzhalter} werden ersetzt.
##   anzahl() -> int
## Ton: trocken, freundlich, nie beleidigend. Alle Figuren sind erfunden und haben keine Namen.
const T := {
	# --- Streife ---------------------------------------------------------------------------------------------------------------
	anhalten = [
		"Bitte rechts ranfahren.", "Du auf dem Moped: bitte einmal rechts ran.", "Bitte anhalten. Dauert nicht lange, versprochen.",
		"Rechts ran, bitte. Und nicht erst hinterm Ortsschild.", "Einmal anhalten, bitte. Wir wollen nur mal gucken."],
	kontrolle_hallo = [
		"Guten Tag. Schönes Moped. Hört man auch schon seit drei Straßen.", "Hallo. Wir machen es kurz, versprochen.",
		"Servus. Motor aus, bitte. Sonst versteht hier keiner was.", "Guten Tag, allgemeine Verkehrskontrolle. Heute ist hier sonst nichts los.",
		"Hallo. Die Papiere, bitte. Die vom Moped, nicht die vom Döner.", "Guten Tag. Bleib ruhig sitzen, das Moped kippelt schon genug.",
		"Hallo. Keine Sorge, wir beißen nicht. Wir schreiben nur.", "Guten Tag. Mein Kollege hatte früher auch so eine. Deshalb schauen wir jetzt ganz genau hin."],
	# Warum halten sie dich an? Ein einfacher Satz, immer der Hauptgrund.
	kontrolle_gruss = ["Guten Tag.", "Hallo.", "Servus. Motor aus, bitte.", "Guten Tag. Bleib ruhig sitzen."],
	grund_tempo = ["Du warst mit {kmh} in der {limit}er-Zone."], grund_tempo_ort = ["Du warst mit {kmh} unterwegs. Erlaubt sind hier {limit}."],
	grund_wheelie = ["Du bist auf dem Hinterrad gefahren. Mitten auf der Straße."], grund_stoppie = ["Dein Hinterrad war in der Luft. Das geht hier nicht."], grund_drift = ["Du bist quer durch die Kurve gerutscht."],
	grund_gegenspur = ["Du warst auf der Gegenspur."], grund_gegenrichtung = ["Du bist falsch herum in die Einbahnstraße gefahren."], grund_gehweg = ["Du bist auf dem Gehweg gefahren."], grund_wiese = ["Du bist quer über die Wiese gefahren."],
	grund_rot = ["Du bist bei Rot gefahren."], grund_vorfahrt = ["Du hast einem Auto die Vorfahrt genommen."], grund_laut = ["Dein Moped war sehr laut. Das hört das ganze Dorf."], grund_gefaehrdet = ["Das war knapp. Da musste jemand zur Seite springen."],
	grund_licht = ["Du fährst im Dunkeln ohne Licht."], grund_unterlicht = ["Dein buntes Licht unten ist an. Während der Fahrt geht das nicht."], grund_sirene = ["Du hast eine Sirene am Moped. Das dürfen nur wir."],
	grund_rempler = ["Du hast ein Auto angefahren."], grund_unfallflucht = ["Du hast ein Auto angefahren und bist einfach weitergefahren."], grund_flucht = ["Du hast nicht angehalten."],
	grund_kennzeichen = ["Dein Kennzeichen fehlt."], grund_anmeldung = ["Wir finden dein Moped in keiner Liste."], grund_ablauf = ["Dein Kennzeichen ist abgelaufen."], grund_umbau = ["Dein Moped klingt nicht mehr nach Serie."],
	grund_blinker = ["An deinem Moped fehlen die Blinker."], grund_spiegel = ["An deinem Moped fehlt der Spiegel."], grund_ruecklicht = ["Dein Rücklicht fehlt."], grund_lesbar = ["Dein Kennzeichen kann man kaum lesen."],
	grund_routine = ["Nur eine kurze Kontrolle. Du hast nichts falsch gemacht."], grund_sonst = ["Wir wollten kurz mit dir reden."],
	# Ermahnung im Vorbeifahren (Lichthupe). Danach hast du ein paar Sekunden, um es besser zu machen.
	mahn_tempo = ["Langsamer, bitte. Hier ist {limit}.", "Fahr bitte langsamer. Erlaubt sind {limit}."], mahn_wheelie = ["Beide Räder auf die Straße, bitte."], mahn_stoppie = ["Hinterrad bitte unten lassen."], mahn_drift = ["Nicht so wild, bitte."],
	mahn_gegenspur = ["Bitte rechts fahren."], mahn_gegenrichtung = ["Das ist eine Einbahnstraße. Bitte umdrehen."], mahn_gehweg = ["Runter vom Gehweg, bitte."], mahn_wiese = ["Bitte auf der Straße bleiben."], mahn_rot = ["Rot heißt anhalten. Das war deine Warnung."],
	mahn_vorfahrt = ["Pass auf die Vorfahrt auf, bitte."], mahn_laut = ["Etwas leiser, bitte. Hier wohnen Leute."], mahn_gefaehrdet = ["Pass bitte auf die Leute auf."], mahn_licht = ["Mach bitte dein Licht an."], mahn_unterlicht = ["Mach bitte das bunte Licht aus."],
	mahn_sirene = ["Die Sirene lässt du bitte aus."], mahn_rempler = ["Vorsicht mit den Autos, bitte."], mahn_sonst = ["Fahr bitte vorsichtig."],
	kontrolle_sauber = [
		"Alles in Ordnung. Wir sind fast ein bisschen enttäuscht.", "Licht geht, Kennzeichen dran, Papiere da. So macht das keinen Spaß. Gute Fahrt!",
		"Nichts zu finden. Und wir haben wirklich gesucht.", "Alles sauber. Du darfst weiter, und wir dürfen Kaffee trinken.",
		"Vorbildlich. Sag das bloß nicht deinen Freunden.", "Passt alles. Schöne Grüße an den Vergaser.",
		"Keine Mängel. Das schreiben wir uns in den Kalender.", "Alles eingetragen, alles angemeldet. Respekt, bei dem Papierkram."],
	kontrolle_tschuess = [
		"So, das war's. Fahr vorsichtig.", "Gute Fahrt. Und wir meinen: fahren, nicht fliegen.", "Schönen Tag noch. Die Mängelkarte ist kein Autogramm, bitte nicht einrahmen.",
		"Bis zum nächsten Mal. Oder besser nicht.", "Danke fürs Anhalten. Das machen nicht alle.", "Weiterfahren, bitte. Beide Räder dürfen mit.",
		"Alles Gute. Der Kugelschreiber bleibt hier.", "Tschüss. Und grüß den Auspuff, den hören wir ja noch."],
	verwarnung = [
		"Diesmal bleibt es bei einer Verwarnung. Kostet nichts, wirkt hoffentlich trotzdem.", "Heute mal ohne Rechnung. Wir haben gute Laune, das nutzt sich ab.",
		"Mündliche Verwarnung. Stell dir einfach einen strengen Blick dazu vor."],
	# --- Maengelkarte: je Verstoss ----------------------------------------------------------------------------------------------
	karte_kennzeichen = [
		"Kennzeichen: fehlt. Der Halter ist da, er wirkt einsam.", "Kein Kennzeichen am Fahrzeug. „Hatte ich gestern noch“ ist keine Nummer.",
		"Hinten fehlt ein Blech. 101 mal 130 Millimeter, große Wirkung."],
	karte_blinker = [
		"Blinker: keine. Handzeichen haben wir gesehen, das Winken war aber nett.", "Beide Blinker fehlen. Rechts abbiegen war trotzdem gut geraten.",
		"Ohne Blinker unterwegs. Wohin du willst, bleibt dein Geheimnis."],
	karte_spiegel = [
		"Kein Spiegel dran. Wir waren schon eine Weile hinter dir.", "Spiegel fehlt. Hinten passiert auch manchmal was.", "Ohne Spiegel. Dafür mit steifem Nacken."],
	karte_ruecklicht = [
		"Rücklicht fehlt. Von hinten bist du ein Gerücht.", "Hinten kein Licht dran. Glühwürmchen machen es besser.", "Kein Rücklicht. Schlicht, schick, nicht erlaubt."],
	karte_lesbar = [
		"Kennzeichen schlecht zu lesen. Wir mussten den Kopf schief legen.", "Schild sitzt sehr versteckt. Suchen spielen wir nur in der Pause."],
	karte_anmeldung = [
		"Fahrzeug ist nicht angemeldet. Das Rathaus kennt es nur vom Hören.", "Keine Versicherung, keine Anmeldung. Dafür sehr viel Selbstvertrauen.",
		"Moped steht in keiner Liste. Offiziell sitzt du gerade auf nichts."],
	karte_ablauf = [
		"Kennzeichen abgelaufen. Hält länger als Milch, aber nicht ewig.", "Falsche Farbe auf dem Schild. Dieses Jahr trägt man etwas anderes.",
		"Gültigkeit vorbei. Das Moped hat es nicht gemerkt, wir schon."],
	karte_umbau = [
		"Umbau nicht eingetragen. Serie war das jedenfalls mal.", "Es sind Teile verbaut, von denen in den Papieren nichts steht. Die Papiere waren überrascht.",
		"Mehr Leistung als im Schein. Der Schein ist blass geworden."],
	karte_tempo = [
		"Zu schnell gewesen. Das Ortsschild ist kein Startschuss.", "Geschwindigkeit: sportlich. Straße: Tempo {limit}.",
		"{wert} km/h zu viel. Die Schnecke am Feldrand hat uns das bestätigt."],
	karte_licht = [
		"Ohne Licht gefahren. Nachts. Mutig, aber dunkel.", "Beleuchtung war aus. Der Schalter ist umsonst und sofort lieferbar.",
		"Kein Licht. Wir haben dich trotzdem gefunden, das ist unser Beruf."],
	karte_wheelie = [
		"Vorderrad war {wert} Meter lang nicht bei der Arbeit.", "Fahren auf einem Rad. Zugelassen ist das Fahrzeug für zwei.",
		"Wheelie auf der Straße. Haltung: gut. Ort: schlecht."],
	karte_gehweg = [
		"Auf dem Gehweg gefahren. Der heißt so, weil man dort geht.", "Gehweg benutzt. Eine Oma mit Rollator hatte Vorfahrt.",
		"Abkürzung über den Gehweg. War leider unsere Seite."],
	karte_gegenrichtung = [
		"Falsche Richtung in der Einbahnstraße. Alle anderen waren dagegen.", "Entgegen der Fahrtrichtung unterwegs. Der Pfeil war keine Empfehlung.",
		"Einbahnstraße von hinten gelesen."],
	karte_sirene = [
		"Sirene benutzt. Wir haben uns kurz selbst Platz gemacht.", "Martinshorn am Moped. Das ist unser Lied.",
		"Signalton nur für Einsätze. Hunger zählt nicht als Einsatz."],
	karte_unterlicht = [
		"Bunte Beleuchtung während der Fahrt. Im Stand sehr hübsch.", "Unterlicht an. Der Asphalt fand es schön, wir müssen es trotzdem aufschreiben.",
		"Leuchtet wie eine Kirmes. Kirmes bitte nur parkend."],
	karte_flucht = [
		"Beim ersten Mal nicht angehalten. Beim zweiten Mal dann doch, danke.", "Weitergefahren trotz Kelle. Die Kelle war rot, groß und beleuchtet.",
		"Kleine Rundfahrt mit uns gemacht. Der Sprit geht auf dich."],
	karte_stoppie = ["Hinterrad in der Luft. Es soll beim Bremsen dabei sein.", "Nur vorne gefahren. Das Hinterrad fühlt sich ausgeladen."],
	karte_drift = ["Quer durch die Kurve. Schräg geparkt wird bei uns im Stand.", "Reifen auf der Straße verteilt. Die gehört der Gemeinde."],
	karte_gegenspur = ["Auf der Gegenspur gefahren. Da kommen die anderen her.", "Linke Seite benutzt. Wir sind hier nicht in England."],
	karte_wiese = ["Quer über die Wiese. Die Kühe haben sich beschwert.", "Abkürzung durchs Gras. Das Gras wusste nichts davon."],
	karte_rot = ["Rote Ampel. Rot ist das obere.", "Bei Rot gefahren. Grün wäre gleich gekommen."],
	karte_vorfahrt = ["Vorfahrt genommen. Bitte wieder zurückgeben.", "Vorfahrt missachtet. Der andere hat gebremst, zum Glück für beide."],
	karte_laut = ["Sehr laut im Ort. Drei Hunde und eine Oma sind wach.", "Lautstärke: Volksfest. Datum: kein Volksfest."],
	karte_gefaehrdet = ["Jemand musste zur Seite springen. Er kann das jetzt, wollte es aber nie lernen.", "Zu knapp an Leuten vorbei. Leute brauchen Platz."],
	karte_rempler = ["Auto angefahren. Es stand da. Oder es fuhr. Jedenfalls war es im Recht.", "Fremdes Blech berührt. Das macht man nicht."],
	karte_unfallflucht = ["Nach dem Unfall einfach weitergefahren. Anhalten kostet weniger.", "Erst gerempelt, dann gerannt. Beides steht jetzt hier."],
	karte_sonst = ["Sonstiges. Steht so auch auf der Karte.", "Kleinigkeit gefunden. Kleinigkeiten kosten auch.", "Mangel ohne eigenen Namen. Wir nennen ihn einfach Punkt sieben."],
	karte_fuss = [
		"Bitte beheben und nicht wieder vorführen.", "Diese Karte ersetzt weder Bremsen noch Verstand.", "Zum Aufheben. Oder zum Unterlegen, wenn der Ständer wackelt.",
		"Du hast ein paar Stunden Zeit, das in Ordnung zu bringen.", "Durchschlag für dich, Original für uns, Sorgen für keinen."],
	# --- Funk -------------------------------------------------------------------------------------------------------------------
	funk_streife = [
		"Zentrale, hier Streife. Marktplatz ruhig. Sehr ruhig. Verdächtig ruhig.", "Fahren eine Runde durchs Dorf. Zweite Runde, um genau zu sein.",
		"Hier Streife. Eine Katze sitzt auf dem Schlosshof. Die hat da Hausrecht.", "Kurze Pause am Bäcker. Dienstlich.",
		"Zentrale, Parkverbot am Marktplatz kontrolliert. Es wird geparkt.", "Haben ein Moped gehört. Gesehen haben wir es nicht, war wohl schneller als der Schall.",
		"Streife an Zentrale: Nichts los. Wir bleiben dran.", "Eine Ente quert die Straße. Wir sichern ab.", "Traktor vor uns. Rechnen mit Ankunft morgen."],
	funk_verdacht = [
		"Schau mal, das Moped da vorn. War das schon immer so laut?", "Moment. Serie klingt anders.", "Siehst du ein Kennzeichen? Ich auch nicht.",
		"Fehlt da hinten nicht was?", "Das schauen wir uns mal genauer an."],
	funk_fahrweise = [
		"Schau mal, wie der fährt.", "Da hat es aber jemand eilig. In Heimsheim. Wohin denn?", "Den behalten wir mal im Auge.", "Hast du das gesehen? Ich auch.", "Moment. Das schauen wir uns genauer an."],
	funk_verfolgung = [
		"Zentrale, Moped hält nicht an. Wir fahren hinterher. Gemütlich, aber bestimmt.", "Moped biegt ab. Biegt nochmal ab. Mir wird schlecht.",
		"Fahrzeug flüchtet Richtung Feldweg. Wir haben gestern erst gewaschen.", "Moped ist klein und wendig. Wir sind beides nicht.",
		"Bleiben dran. Der Kaffee leider nicht.", "Zentrale, das Moped kennt hier jede Gasse. Wir kennen den Bäcker."],
	funk_verloren = [
		"Zentrale, Moped ist weg. Es riecht nur noch nach Zweitakt.", "Sichtkontakt verloren. Der Feldweg hat gewonnen.", "Wir brechen ab. Irgendwann muss auch ein Moped tanken.",
		"Weg. Schreib auf: blauer Rauch, Richtung unbekannt.", "Verloren. Wir waren nah dran, sagen wir im Bericht."],
	# --- Rathaus und Pruefstelle ------------------------------------------------------------------------------------------------
	rathaus_hallo = [
		"Rathaus Heimsheim, guten Tag. Nummer gezogen? Ach so, du bist ja allein hier.", "Willkommen beim Amt. Anmelden, abmelden oder nur mal gucken?",
		"Guten Tag. Formular A, B oder C? War ein Scherz. Es gibt nur D.", "Hallo. Moped anmelden? Dafür brauchen wir dich, das Moped und etwas Geld.",
		"Bitte leise, der Stempel schläft."],
	rathaus_klein = [
		"So, kleines Kennzeichen: {text}. Bitte gerade anschrauben.", "{text}, frisch geprägt. Damit bist du offiziell unterwegs.",
		"Stempel drauf, Schild dazu: {text}. Gilt für Serie, nicht für Raketen.", "Fertig. {text}. Zwei Schrauben, mehr Amt braucht es nicht."],
	rathaus_gross = [
		"Großes Kennzeichen: {text}. Dein Moped ist jetzt erwachsen.", "{text}. Passt kaum hinten dran, aber Vorschrift ist Vorschrift.",
		"Angemeldet als Motorrad: {text}. Umbauten bitte noch eintragen lassen.", "So, {text}. Jetzt darf es auch mehr als 50 Kubik haben. Mit Eintrag, versteht sich."],
	rathaus_verlaengert = ["Verlängert. Neue Farbe, altes Moped.", "Wieder gültig. Bis zum nächsten Stempel!", "Erledigt. Das ging schneller als die Schlange beim Bäcker."],
	rathaus_abmelden = [
		"Abgemeldet. Ab jetzt ist es ein sehr teurer Stuhl.", "Schild zurück, Haken dran. Auf der Straße fährt es jetzt auf eigenes Risiko.",
		"Abgemeldet. Wir haben nichts gehört. Dich dagegen schon.", "Erledigt. Falls du es dir anders überlegst: Wir haben bis zwölf offen."],
	geld_fehlt = [
		"Das kostet {preis} €. Du hast {geld} €. Das Amt kann rechnen.", "Es fehlen {fehlt} €. Knöpfe nehmen wir leider nicht.",
		"Dafür reicht dein Geld nicht ganz. {preis} € wären es.", "{preis} €, bitte. Oh. Dann bis später."],
	tuev_ok = [
		"Eingetragen. Der Prüfer hat nur einmal geseufzt.", "Alles eingetragen. Der Stempel war größer als der Zylinder.",
		"Bestanden. Probefahrt gemacht, danach nochmal Probefahrt. Nur zur Sicherheit.", "Eingetragen. Jetzt steht schwarz auf weiß, was jeder schon hört.",
		"Fertig. Die Papiere sind jetzt dicker als der Sattel.", "Geprüft und eingetragen. Der Prüfer will wissen, ob du es verkaufst."],
	tuev_nein = [
		"So nicht. Dieses Teil kann man nicht eintragen: {teil}. Bitte vorher abbauen.", "{teil}? Dafür gibt es kein Formular. Und es gibt für fast alles ein Formular.",
		"Der Prüfer hat das Teil „{teil}“ gesehen und erst mal Pause gemacht. Bitte abbauen.", "„{teil}“ und Eintragung, das wird nichts. Schön gebaut, aber nein."],
	tuev_zu_stark = [
		"Für das kleine Kennzeichen ist dein Moped zu stark. Melde es groß an.", "{ps} PS am kleinen Schild? Netter Versuch. Bitte groß anmelden.",
		"Kleines Schild, großer Motor. Das passt nicht zusammen. Nimm das große."],
	haendler_anmelden = [
		"Anmelden machen wir gleich mit. Du bezahlst, ich unterschreibe, das Moped wartet.", "Schild dazu? Oder fährst du lieber leise raus?",
		"Papiere kann ich mitmachen. Ohne geht auch, aber dann hast du das nicht von mir."],
	handy_anmelden = [
		"Anmelden per Handy: kostet mehr, spart aber Hose anziehen.", "Online-Amt. Foto vom Moped hochladen. Nein, nicht vom Wheelie.", "Eilig? Geht per Handy. Der Express-Stempel kostet extra."],
	# --- Fristen, Raten, Entscheidung --------------------------------------------------------------------------------------------
	ablauf_bald = ["Dein Kennzeichen für {moped} gilt noch {tage} Tage.", "{moped}: Noch {tage} Tage gültig. Das Rathaus freut sich auf dich.", "Kleine Erinnerung: {moped} läuft in {tage} Tagen ab. Also das Schild, nicht das Moped."],
	ablauf_jetzt = ["Dein Kennzeichen für {moped} ist abgelaufen. Verlängern geht am Rathaus oder per Handy.", "{moped} ist nicht mehr gültig angemeldet. Fährt natürlich trotzdem.", "Abgelaufen: {moped}. Entscheide selbst, ob dich das stört."],
	raten = [
		"Du zahlst jetzt {bezahlt} €. Den Rest von {offen} € stotterst du ab: Von jeder Einnahme geht ein Viertel weg.", "Geld reicht nicht? Kein Drama. {bezahlt} € sofort, {offen} € in Raten von deinen Einnahmen.",
		"{offen} € bleiben offen. Ein Viertel von jedem Lohn geht ans Amt, bis alles bezahlt ist."],
	raten_fertig = ["Letzte Rate bezahlt. Das Amt und du, ihr seid quitt.", "Alles abbezahlt. Dein Geld gehört wieder dir.", "Schulden: null. Fühlt sich fast an wie ein neuer Vergaser."],
	legal = ["Angemeldet und alles eingetragen. Du kannst der Streife winken.", "Legal unterwegs. Die Streife langweilt sich mit dir.", "Alles in Ordnung. Beste Löhne, ruhiger Puls."],
	illegal = ["Nicht legal. Spart Geld, kostet Nerven.", "Ohne Papiere unterwegs. Höhere Wetten, höherer Puls.", "Fährt genauso gut. Darf halt keiner sehen.", "Deine Entscheidung. Die Feldwege kennst du ja."],
}

static var _letzter := {}

static func anzahl() -> int:
	var n := 0; for k: String in T: n += (T[k] as Array).size()
	return n

static func hole(topf: String, werte := {}) -> String:
	var l: Array = T.get(topf, [])
	if l.is_empty(): return ""
	var i := randi() % l.size()
	if l.size() > 1 and i == int(_letzter.get(topf, -1)): i = (i + 1 + randi() % (l.size() - 1)) % l.size()
	_letzter[topf] = i
	return str(l[i]).format(werte)
