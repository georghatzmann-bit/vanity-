extends SceneTree
## KLANG-PRUEFUNG. Sucht alle Klangaufrufe im Spiel und prueft, ob es den Klang gibt. Aufruf:
##   godot --headless --path game --script res://dev/test_klang.gd
## Geprueft wird: jeder Name aus go/loop/play/stream/ton/klang/shot/lv/_voice/_far/_bed · jeder Alias · jede Tabelle in DEF hat eine Datei ·
## jede Klangdatei wird irgendwo gebraucht (nur Hinweis) · jeder Auspuff und Zylinder im Katalog findet einen Motorsatz · Schleifen aus play() enden
const AUFRUF := "(?:^|[^A-Za-z0-9_])(?:go|loop|play|stream|ton|_ton|klang|_klang|shot|lv|_voice|_far|_bed|_an_aus)\\("
const ORDNER := ["res://scripts"]
const EIGEN := ["scripts/shop/spaetschicht.gd"]                 ## laedt eigene Klaenge aus assets/models/wahrzeichen
var sfx: GDScript; var fehler := 0; var gebraucht := {}; var stellen := 0

func _initialize() -> void:
	await process_frame
	sfx = load("res://scripts/audio/sfx.gd"); var ea: GDScript = load("res://scripts/audio/engine_audio.gd"); var mo: GDScript = load("res://scripts/bike/engine.gd")
	var def: Dictionary = sfx.DEF; var alias: Dictionary = sfx.ALIAS
	# 1. Tabelle und Aliase
	for n: String in def:
		if _dateien(n) == 0: _f("DEF ohne Datei: " + n)
	for n: String in alias:
		if not def.has(alias[n]): _f("Alias ins Leere: %s -> %s" % [n, alias[n]])
	for n: String in sfx.DAUER: if not def.has(n): _f("DAUER ohne Klang: " + n)
	# 2. Aufrufe im Quelltext: jede Zeichenkette im ersten Argument muss ein Klang sein
	var re := RegEx.create_from_string(AUFRUF); var zk := RegEx.create_from_string("\"([a-z][a-z0-9_]*)\""); var namen := {}
	var auch: Array = ORDNER.duplicate()
	for a in OS.get_cmdline_user_args(): if a.begins_with("--auch="): auch.append(a.trim_prefix("--auch="))      # Gegenprobe mit einem Ordner voller falscher Aufrufe
	for o: String in auch: for f in _skripte(o):
		if "/audio/raum.gd" in f: continue
		var nr := 0
		for z in FileAccess.get_file_as_string(f).split("\n"):
			nr += 1; var q := z.strip_edges(); if q.begins_with("#") or q.begins_with("func ") or q.begins_with("static func "): continue
			for m in re.search_all(z):
				var vor := z.substr(maxi(0, m.get_start() - 24), mini(24, m.get_start()) + 1)
				if "anim" in vor.to_lower() or "tween" in vor.to_lower(): continue
				for t in zk.search_all(_erstes(z.substr(m.get_end()), 1 if "_an_aus" in m.get_string() else 0)):
					var n := t.get_string(1); if not _gibt(n) and not _klangname(z, n): continue
					stellen += 1; namen[n] = true; gebraucht[sfx.resolve(n)] = true
					if not _gibt(n): _f("%s:%d ruft unbekannten Klang \"%s\"" % [f.trim_prefix("res://"), nr, n])
	# 3. Namen, die aus Tabellen kommen (Hupen, Untergruende, Defekte, Triebwerke)
	for n: String in (load("res://scripts/audio/roll_audio.gd").HUPE as Dictionary).values() + (load("res://scripts/audio/roll_audio.gd").HUPE_SERIE as Dictionary).values() + ["rakete_loop", "rakete_start", "duese_loop", "duese_start", "nitro_loop", "nitro_start"]:
		gebraucht[sfx.resolve(n)] = true; if not def.has(sfx.resolve(n)): _f("Tabelle ruft unbekannten Klang " + n)
	# 4. Motorsaetze: jedes Moped mit jedem Auspuff und jedem Zylinder aus dem Katalog
	var kat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/parts.json")); var saetze := {}; var kombis := 0
	var teile: Array = []
	for x: Variant in (kat.parts if kat.has("parts") else []): teile.append(x)
	for b: String in mo._catalog().bikes:
		for aus: Dictionary in teile.filter(func(x: Dictionary) -> bool: return x.slot == "auspuff"):
			for zyl: Dictionary in teile.filter(func(x: Dictionary) -> bool: return x.slot == "zylinder"):
				kombis += 1
				for s: String in ea._namen({bike = b, parts = {auspuff = aus.id, zylinder = zyl.id}}):
					saetze[s] = true
	for s: String in saetze:
		# 0.2.2, zweiter Durchgang: Baender (band_*.res) statt der Schleifen auspuff_*.wav. Geprueft wird Datei, Nahttabelle und dass kein Loch zwischen zwei Drehzahlstufen liegt
		if not ResourceLoader.exists("res://assets/audio/motor/%s.%s" % [s, "res" if s.begins_with("band_") else "wav"]): _f("Motorsatz fehlt: " + s)
		if s.begins_with("band_"): _baender(s.trim_prefix("band_"))
		if s.begins_with("auspuff_") and not ea.T.LEVEL.has(s.trim_prefix("auspuff_")): _f("Pegel fehlt in engine_table.gd: " + s)
	_baender("eride")
	for s: String in ["leck", "klingeln", "lager"]: if not ResourceLoader.exists("res://assets/audio/motor/zusatz_%s.wav" % s): _f("Zusatzschleife fehlt: " + s)
	# 5. Jede Schleife, die mit play() angestossen werden kann, hat eine Dauer oder die Vorgabe .8 s
	var schleifen := 0
	for n: String in def: if sfx.is_looped(sfx.stream(n)): schleifen += 1
	var s: Node = sfx.new(); root.add_child(s); await process_frame                              # am laufenden Spieler: Hupen und Sirenen duerfen nicht ewig toenen
	for n: String in ["auto_hupe", "hupe_s51", "lkw_hupe"]: s.play(n, Vector3.ZERO); s._last.clear(); s.play(n)
	var liefen: int = s._enden.size(); var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1100: await process_frame
	var toenen := 0; for k in s.find_children("*", "AudioStreamPlayer3D", true, false): toenen += int(k.playing)
	if liefen != 6: _f("play() merkt sich Schleifen nicht: %d statt 6" % liefen)
	if not s._enden.is_empty() or toenen > 0: _f("Schleifen aus play() enden nicht: %d offen, %d Spieler toenen" % [s._enden.size(), toenen])
	# Parkplatz am Edeka und Tuerglocke im Laden: wird dort wirklich etwas gespielt?
	var cam := Camera3D.new(); root.add_child(cam); cam.make_current(); var amb: Node = load("res://scripts/audio/ambience.gd").new(); root.add_child(amb); amb.hour = 12.0
	var pp: Vector2 = amb.PARKPLATZ; cam.global_position = Vector3(pp.x, root.get_node("Geo").height(pp.x, pp.y) + 1.7, pp.y); s._last.clear()
	for i in 40: amb._markt = 0.0; await process_frame
	for n: String in ["einkaufswagen", "auto_tuer", "schiebetuer"]: if not s._last.has(n): _f("Parkplatz spielt nie: " + n)
	s._last.clear(); amb.hour = 3.0
	for i in 40: amb._markt = 0.0; await process_frame
	if s._last.has("einkaufswagen"): _f("Einkaufswagen mitten in der Nacht")
	var lf: Vector2 = amb.LUEFTER; cam.global_position = Vector3(lf.x + 6.0, root.get_node("Geo").height(lf.x, lf.y) + 1.7, lf.y); amb._scan = 0.0; await process_frame; await process_frame
	if not amb._luft.playing: _f("Lueftung am McDonald's laeuft nicht")
	amb.queue_free(); var laden: Node = load("res://scripts/shop/showroom.gd").new(); root.add_child(laden); s._last.clear(); laden.open()
	if not s._last.has("tuerglocke"): _f("Tuerglocke beim Oeffnen des Ladens fehlt")
	laden.queue_free()
	s.queue_free()
	# Musik: jedes Stueck hat eine Datei, einen Titel und einen Kuenstler (Namensnennung!), keins ist eine Schleife, jede Liste kennt nur echte Stuecke, jeder Sender hat mindestens zwei
	var mu: GDScript = load("res://scripts/audio/music.gd"); var listen: Array = [mu.MENUE, mu.WERKSTATT, mu.JAGD, mu.FAHRT]; var dran := {}
	for st: Array in mu.STATIONS.slice(1, mu.AUS): listen.append(st[1])
	for l: Array in listen:
		if l.size() < 2: _f("Musik: nur ein Stueck in " + str(l))
		for k: String in l:
			dran[k] = true; if not mu.TRACKS.has(k): _f("Musik unbekannt: " + k)
	var quellen := FileAccess.get_file_as_string("res://../docs/QUELLEN.md")
	for k: String in mu.TRACKS:
		var f := "res://assets/audio/musik/%s.ogg" % mu.TRACKS[k].file; var au: AudioStreamOggVorbis = load(f) if ResourceLoader.exists(f) else null
		if au == null: _f("Musikstueck fehlt: " + f)
		elif au.loop or au.get_length() < 60.0: _f("Musikstueck %s: Schleife %s, %.0f s" % [k, au.loop, au.get_length()])
		if not dran.has(k): _f("Musikstueck laeuft nirgends: " + k)
		if quellen != "" and not (mu.TRACKS[k].title as String) in quellen: _f("Musikstueck ohne Quelle in docs/QUELLEN.md: " + mu.TRACKS[k].title)
	# 6. Nicht gebraucht: nur Hinweis
	var leer: Array = []
	for n: String in def: if not gebraucht.has(n): leer.append(n)
	for n: String in sfx.fehlt: _f("beim Laden vermisst: " + n)
	print("Klaenge %d (davon Schleifen %d) · Aliase %d · gepruefte Aufrufe %d mit %d Namen · Motorsaetze %d fuer %d Kombinationen" % [def.size(), schleifen, alias.size(), stellen, namen.size(), saetze.size(), kombis])
	if not leer.is_empty(): print("Hinweis, nicht direkt aufgerufen: ", ", ".join(leer))
	print("ERGEBNIS: ", "alles angeschlossen" if fehler == 0 else "%d Fehler" % fehler); quit(1 if fehler else 0)

func _f(t: String) -> void: fehler += 1; print("FEHLER  ", t)
## In dieser Zeile ist n als Klangname gemeint: direktes erstes Argument, kein Schluessel, kein Vergleich
func _klangname(z: String, n: String) -> bool:
	for a: String in [".ton(\"", "Stil.ton(\"", "Sfx.go(\"", "Sfx.loop(\"", "Sfx.play(\"", "sfx.play(\"", "_ton(\"", "shot(\"", "_klang(\"", "lv(\"", "_voice(\"", "_far(\"", "_bed(\""]: if (a + n + "\"") in z: return true
	return false
func _gibt(n: String) -> bool: return sfx.DEF.has(n) or sfx.ALIAS.has(n) or _dateien(n) > 0
func _erstes(a: String, ueber := 0) -> String:                  # Argument Nr. ueber + 1, bis zum Komma auf gleicher Ebene
	var t := 0; var k := false; var ab := 0
	for i in a.length():
		var c := a[i]
		if c == "\"": k = not k
		elif k: continue
		elif c in "([{": t += 1
		elif c in ")]}":
			if t == 0: return a.substr(ab, i - ab)
			t -= 1
		elif c == "," and t == 0:
			if ueber <= 0: return a.substr(ab, i - ab)
			ueber -= 1; ab = i + 1
	return a.substr(ab)
func _dateien(n: String) -> int:
	var c := 0
	for d: String in sfx.DIRS: for e: String in [".wav", ".ogg"]:
		if ResourceLoader.exists(d + n + e): c += 1
		if ResourceLoader.exists("%s%s_1%s" % [d, n, e]): c += 1
	return c
func _skripte(o: String) -> Array[String]:
	var l: Array[String] = []; var d := DirAccess.open(o); if d == null: return l
	for f in d.get_files(): if f.ends_with(".gd") and not (o + "/" + f).trim_prefix("res://") in EIGEN: l.append(o + "/" + f)
	for u in d.get_directories(): l.append_array(_skripte(o + "/" + u))
	return l

func _baender(n: String) -> void:
	var tab: Dictionary = load("res://scripts/audio/motor_table.gd").SATZ; if not tab.has(n): _f("Motorsatz ohne Nahttabelle: " + n); return
	var w: AudioStreamWAV = load("res://assets/audio/motor/band_%s.res" % n); var lang := int(w.get_length() * w.mix_rate) if w else 0
	if lang < int(tab[n].park): _f("Motorsatz %s ist kuerzer als seine Tabelle (%d < %d): neu bauen" % [n, lang, tab[n].park])
	for kl in 3:
		var r: Array = tab[n].b.filter(func(z: Array) -> bool: return z[0] == kl).map(func(z: Array) -> float: return float(z[1])); r.sort()
		if r.size() < 6: _f("Motorsatz %s: nur %d Stufen in Last %d" % [n, r.size(), kl])
		for i in range(1, r.size()): if r[i] / r[i - 1] > 1.45: _f("Motorsatz %s, Last %d: Loch zwischen %d und %d U/min" % [n, kl, r[i - 1], r[i]])
