extends RefCounted
## Alle Spruchtexte rund um Kontrolle, Maengelkarte, Funk, Rathaus und Pruefstelle. Nur Text, keine Logik.
##   hole(topf, werte := {}) -> String     zufaelliger Text, nie zweimal derselbe hintereinander. {platzhalter} werden ersetzt.
##   anzahl() -> int
## Ton: kurz und einfach, freundlich, nie beleidigend. Rathaus, Pruefstelle und Fristen sagen nur, was ist: keine Sprueche (0.2.2). Alle Figuren sind erfunden und haben keine Namen.
const T := {
	# --- Streife ---------------------------------------------------------------------------------------------------------------
	anhalten = [
		"Bitte rechts ranfahren.", "Du auf dem Moped: bitte einmal rechts ran.", "Bitte anhalten. Dauert nicht lange, versprochen.",
		"Rechts ran, bitte. Und nicht erst hinterm Ortsschild.", "Einmal anhalten, bitte. Wir wollen nur mal gucken."],
	kontrolle_hallo = [
		"Guten Tag. Schönes Moped. Hört man auch schon seit drei Straßen.", "Hallo. Wir machen es kurz, versprochen.",
		"Servus. Motor aus, bitte. Sonst versteht hier keiner was.", "Guten Tag, allgemeine Verkehrskontrolle. Heute ist hier sonst nichts los.",
		"Hallo. Die Papiere, bitte. Die vom Moped, nicht die vom Döner.", "Guten Tag. Ganz in Ruhe, wir haben Zeit.",
		"Hallo. Keine Sorge, wir beißen nicht. Wir schreiben nur.", "Guten Tag. Mein Kollege hatte früher auch so eine. Deshalb schauen wir jetzt ganz genau hin."],
	# Warum halten sie dich an? Ein einfacher Satz, immer der Hauptgrund.
	kontrolle_gruss = ["Guten Tag.", "Hallo.", "Servus. Motor aus, bitte.", "Guten Tag. Es dauert nicht lange."],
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
		"Vorbildlich. Sag das bloß nicht deinen Freunden.", "Passt alles. Gute Fahrt.",
		"Keine Mängel. Das schreiben wir uns in den Kalender.", "Alles eingetragen, alles angemeldet. Respekt, bei dem Papierkram."],
	kontrolle_tschuess = [
		"So, das war's. Fahr vorsichtig.", "Gute Fahrt. Und wir meinen: fahren, nicht fliegen.", "Schönen Tag noch. Die Mängelkarte ist kein Autogramm, bitte nicht einrahmen.",
		"Bis zum nächsten Mal. Oder besser nicht.", "Danke fürs Anhalten. Das machen nicht alle.", "Weiterfahren, bitte. Beide Räder dürfen mit.",
		"Alles Gute. Der Kugelschreiber bleibt hier.", "Tschüss. Wir hören dich ja noch."],
	verwarnung = [
		"Diesmal bleibt es bei einer Verwarnung. Kostet nichts, wirkt hoffentlich trotzdem.", "Heute mal ohne Rechnung. Wir haben gute Laune, das nutzt sich ab.",
		"Mündliche Verwarnung. Stell dir einfach einen strengen Blick dazu vor."],
	# --- Maengelkarte: je Verstoss ----------------------------------------------------------------------------------------------
	karte_kennzeichen = [
		"Kennzeichen: fehlt. Nur der Halter ist da.", "Kein Kennzeichen am Fahrzeug. „Hatte ich gestern noch“ ist keine Nummer.",
		"Hinten fehlt ein Blech. 101 mal 130 Millimeter, große Wirkung."],
	karte_blinker = [
		"Blinker: keine. Handzeichen haben wir gesehen, das Winken war aber nett.", "Beide Blinker fehlen. Rechts abbiegen war trotzdem gut geraten.",
		"Ohne Blinker unterwegs. Wohin du willst, bleibt dein Geheimnis."],
	karte_spiegel = [
		"Kein Spiegel dran. Wir waren schon eine Weile hinter dir.", "Spiegel fehlt. Hinten passiert auch manchmal was.", "Ohne Spiegel. Umdrehen zählt nicht."],
	karte_ruecklicht = [
		"Rücklicht fehlt. Von hinten sieht man dich nicht.", "Hinten kein Licht dran. Nachts ist das schlecht.", "Kein Rücklicht. Nicht erlaubt."],
	karte_lesbar = [
		"Kennzeichen schlecht zu lesen. Wir mussten den Kopf schief legen.", "Schild sitzt sehr versteckt. Suchen spielen wir nur in der Pause."],
	karte_anmeldung = [
		"Fahrzeug ist nicht angemeldet. Das Rathaus kennt es nur vom Hören.", "Keine Versicherung, keine Anmeldung. Dafür sehr viel Selbstvertrauen.",
		"Moped steht in keiner Liste. Offiziell sitzt du gerade auf nichts."],
	karte_ablauf = [
		"Kennzeichen abgelaufen. Verlängern geht im Rathaus.", "Falsche Farbe auf dem Schild. Die war letztes Jahr dran.",
		"Gültigkeit vorbei. Das Moped hat es nicht gemerkt, wir schon."],
	karte_umbau = [
		"Umbau nicht eingetragen. Serie war das jedenfalls mal.", "Es sind Teile verbaut, von denen in den Papieren nichts steht.",
		"Mehr Leistung, als im Schein steht."],
	karte_tempo = [
		"Zu schnell gewesen. Das Ortsschild ist kein Startschuss.", "Geschwindigkeit: sportlich. Straße: Tempo {limit}.",
		"{wert} km/h zu viel. Gemessen, nicht geschätzt."],
	karte_licht = [
		"Ohne Licht gefahren. Nachts. Mutig, aber dunkel.", "Beleuchtung war aus. Der Schalter sitzt am Lenker.",
		"Kein Licht. Wir haben dich trotzdem gefunden, das ist unser Beruf."],
	karte_wheelie = [
		"Vorderrad war {wert} Meter lang in der Luft.", "Fahren auf einem Rad. Zugelassen ist das Fahrzeug für zwei.",
		"Wheelie auf der Straße. Haltung: gut. Ort: schlecht."],
	karte_gehweg = [
		"Auf dem Gehweg gefahren. Der heißt so, weil man dort geht.", "Gehweg benutzt. Da gehen Leute.",
		"Abkürzung über den Gehweg. War leider unsere Seite."],
	karte_gegenrichtung = [
		"Falsche Richtung in der Einbahnstraße. Alle anderen waren dagegen.", "Entgegen der Fahrtrichtung unterwegs. Der Pfeil war keine Empfehlung.",
		"Einbahnstraße von hinten gelesen."],
	karte_sirene = [
		"Sirene benutzt. Wir haben uns kurz selbst Platz gemacht.", "Martinshorn am Moped. Das dürfen nur wir.",
		"Signalton nur für Einsätze. Hunger zählt nicht als Einsatz."],
	karte_unterlicht = [
		"Bunte Beleuchtung während der Fahrt. Im Stand sehr hübsch.", "Unterlicht an. Beim Fahren ist das verboten.",
		"Leuchtet wie eine Kirmes. Kirmes bitte nur parkend."],
	karte_flucht = [
		"Beim ersten Mal nicht angehalten. Beim zweiten Mal dann doch, danke.", "Weitergefahren trotz Kelle. Die Kelle war rot, groß und beleuchtet.",
		"Kleine Rundfahrt mit uns gemacht. Der Sprit geht auf dich."],
	karte_stoppie = ["Hinterrad in der Luft. Es soll beim Bremsen dabei sein.", "Nur vorne gefahren. Hinten war Luft."],
	karte_drift = ["Quer durch die Kurve. Schräg geparkt wird bei uns im Stand.", "Reifen auf der Straße verteilt. Die gehört der Gemeinde."],
	karte_gegenspur = ["Auf der Gegenspur gefahren. Da kommen die anderen her.", "Linke Seite benutzt. Wir sind hier nicht in England."],
	karte_wiese = ["Quer über die Wiese. Die gehört jemandem.", "Abkürzung durchs Gras. Die Straße war daneben."],
	karte_rot = ["Rote Ampel. Rot ist das obere.", "Bei Rot gefahren. Grün wäre gleich gekommen."],
	karte_vorfahrt = ["Vorfahrt genommen. Das war knapp.", "Vorfahrt missachtet. Der andere hat gebremst, zum Glück für beide."],
	karte_laut = ["Sehr laut im Ort. Es gab schon Anrufe.", "Lautstärke: Volksfest. Datum: kein Volksfest."],
	karte_gefaehrdet = ["Jemand musste zur Seite springen. Das hätte schiefgehen können.", "Zu knapp an Leuten vorbei. Leute brauchen Platz."],
	karte_rempler = ["Auto angefahren. Das geht auf dich.", "Fremdes Blech berührt. Das macht man nicht."],
	karte_unfallflucht = ["Nach dem Unfall einfach weitergefahren. Anhalten kostet weniger.", "Erst gerempelt, dann gerannt. Beides steht jetzt hier."],
	karte_slalom = ["Schlangenlinien gefahren. Die Straße war gerade.", "Hin und her gefahren. Geradeaus wäre kürzer."],
	karte_umgedreht = ["Vor uns umgedreht. Das macht neugierig.", "Kehrt gemacht, als wir kamen. Wir haben es persönlich genommen."],
	karte_beleidigung = ["Uns angehupt und Faxen gemacht. Wir haben kurz gelacht.", "Gruß an die Streife. Die Streife grüßt zurück, mit Rechnung."],
	karte_boeller = ["Hier hat es geknallt. Bitte nur an Silvester.", "Böller gezündet. Die Tauben sind noch unterwegs."],
	karte_wieder = ["Vorhin abgehauen. Schön, dass du wieder da bist.", "Beim letzten Mal ging es dir zu schnell. Jetzt haben wir Zeit."],
	karte_sonst = ["Kleinigkeit gefunden. Kleinigkeiten kosten auch.", "So fährt man nicht. Steht jetzt auch auf der Karte."],
	karte_fuss = [
		"Bitte beheben und nicht wieder vorführen.", "Diese Karte ersetzt weder Bremsen noch Verstand.", "Zum Aufheben. Oder zum Unterlegen, wenn der Ständer wackelt.",
		"Du hast ein paar Stunden Zeit, das in Ordnung zu bringen.", "Durchschlag für dich, Original für uns, Sorgen für keinen."],
	# --- Funk -------------------------------------------------------------------------------------------------------------------
	funk_streife = [
		"Zentrale, hier Streife. Marktplatz ruhig. Sehr ruhig. Verdächtig ruhig.", "Fahren eine Runde durchs Dorf. Zweite Runde, um genau zu sein.",
		"Hier Streife. Schlosshof ist leer.", "Kurze Pause am Bäcker. Dienstlich.",
		"Zentrale, Parkverbot am Marktplatz kontrolliert. Es wird geparkt.", "Haben ein Moped gehört. Gesehen haben wir es nicht, war wohl schneller als der Schall.",
		"Streife an Zentrale: Nichts los. Wir bleiben dran.", "Baustelle steht noch. Keiner da.", "Traktor vor uns. Rechnen mit Ankunft morgen."],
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
	rathaus_klein = ["Dein Kennzeichen: {text}.", "Angemeldet. Dein Kennzeichen ist {text}."],
	rathaus_gross = ["Dein großes Kennzeichen: {text}. Umbauten musst du noch eintragen lassen.", "Angemeldet als Motorrad: {text}. Umbauten musst du noch eintragen lassen."],
	rathaus_verlaengert = ["Verlängert.", "Dein Kennzeichen gilt wieder."],
	rathaus_abmelden = ["Abgemeldet. Auf der Straße fährst du jetzt ohne Kennzeichen.", "Abgemeldet. Hält dich die Polizei an, wird es teuer."],
	geld_fehlt = ["Das kostet {preis} €. Du hast {geld} €.", "Dir fehlen noch {fehlt} €."],
	tuev_ok = ["Alles eingetragen.", "Eingetragen. Deine Umbauten stehen jetzt in den Papieren."],
	tuev_nein = ["{teil} kann man nicht eintragen. Bau es vorher ab.", "Für „{teil}“ gibt es keine Zulassung. Bau es vorher ab."],
	tuev_zu_stark = ["Für das kleine Kennzeichen ist dein Moped zu stark. Nimm das große.", "Mit {ps} PS brauchst du das große Kennzeichen."],
	# --- Fristen, Raten, Entscheidung --------------------------------------------------------------------------------------------
	ablauf_bald = ["Dein Kennzeichen für {moped} gilt noch {tage} Tage."],
	ablauf_jetzt = ["Dein Kennzeichen für {moped} ist abgelaufen. Verlängern kannst du es im Rathaus oder per Handy."],
	raten = ["Du zahlst jetzt {bezahlt} €. Für die restlichen {offen} € geht von jeder Einnahme ein Viertel ab."],
	raten_fertig = ["Alle Bußgelder sind bezahlt."],
	legal = ["Angemeldet und alles eingetragen.", "Dein Moped ist legal.", "Alles in Ordnung. Du bekommst den vollen Lohn."],
	illegal = ["Nicht legal. Bei einer Kontrolle kostet das Geld.", "Ohne Papiere. Dafür sind die Wetten höher.", "Dein Moped ist gerade nicht legal."],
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
	return preload("res://scripts/bike/fahrzeug.gd").text(str(l[i]).format(werte))
