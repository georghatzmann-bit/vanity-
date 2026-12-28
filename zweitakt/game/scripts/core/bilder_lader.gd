extends ResourceFormatLoader
## BILDER IN PASSENDER GROESSE. Jedes grosse Bild liegt schon mit allen Verkleinerungen in der Datei. Auf Karten mit wenig Speicher werden die obersten einfach nicht
## gelesen: kein Umrechnen, ein Viertel der Daten je Ebene, das Laden geht schneller, und auf der Karte liegt nie erst das grosse Bild.
##   anmelden()            main.gd, gleich nach Startklar.anfang(). Bei Klasse 0 laedt Godot wie immer
##   umstellen(baum)       nach einem Stufenwechsel: tauscht im Hintergrund, was gerade geladen ist. Alle Materialien merken nichts davon
##   feld(pfad)            Texture2DArray aus einer .res mit meta "bilder" (Haeuser, Natur)
##   Gruppe "bilder"       Knoten mit bilder_neu(): gerufen, wenn sich die Klasse geaendert hat (wer selbst zwischen zwei Dateien waehlt)
##   klasse                0 = alles voll (hoch, ultra)  1 = mittel  2 = niedrig  3 = niedrig mit hoechstens 2 GB, oder das letzte Laden ging zweimal schief
## Schwankt die Automatik nur gerade unten, bleiben die Bilder gross (es zaehlt die hoechste Stufe, die zur Karte passt).
## Oberflaeche (assets/ui) und kleine Bilder bleiben immer, wie sie sind.
const Faeden := preload("res://scripts/core/faeden.gd")
const Startklar := preload("res://scripts/core/startklar.gd")
const FORMATE := {71: 17, 72: 17, 98: 22, 99: 22, 77: 19, 78: 19, 83: 21, 80: 20}          ## DXGI -> Image.Format
const GROSS := 4 << 20                      ## ab so vielen Bytes geht ein Bild einzeln auf die Karte, siehe _anstehen()
const BLOCK := {17: 8, 19: 16, 20: 8, 21: 16, 22: 16}                       ## Bytes je 4x4 Bildpunkte
## Anfang des Pfads -> laengste Kante je Ebene in Klasse 1, 2, 3 (0 = wie in der Datei). Der erste Treffer gilt
const REGELN := [
	["res://assets/ui/", 0, 0, 0],
	["res://baked/ortho_array.dds", 0, 1024, 512],
	["res://baked/ground/layers_", 0, 1024, 1024],                      # Strasse direkt vor dem Vorderrad
	["res://baked/ground/umland", 2048, 2048, 1024],
	["res://baked/ground/", 0, 2048, 2048],
	["res://baked/buildings_dach", 2048, 2048, 1024],
	["res://baked/buildings_tex", 0, 512, 512],
	["res://assets/models/natur/fern", 960, 960, 480],
	["res://assets/models/natur/", 0, 512, 512],
	["res://assets/models/mopeds/tex/material", 0, 0, 0],                # Lack, Chrom, Gummi: am eigenen Moped bleibt alles scharf
	["res://assets/models/mopeds/tex/dekor", 0, 2560, 2560],
	["res://assets/models/mopeds/", 0, 2048, 2048],
	["res://assets/models/kleinkram/schilder", 2048, 2048, 2048],              # die Schrift bleibt auch halb so gross klar lesbar (4096 -> 2048)
	["res://assets/models/kleinkram/namen", 2048, 2048, 2048],                 # Strassennamen
	["res://assets/models/kleinkram/", 0, 512, 512],
	["res://assets/models/wahrzeichen/shop_bilder", 2048, 2048, 1024],
	["res://assets/models/wahrzeichen/tex/schilder", 2048, 2048, 2048],
	["res://assets/models/wahrzeichen/", 0, 512, 512],
	["res://assets/models/mcd/druck", 0, 0, 0],                          # Schrift auf Bechern und Tafeln
	["res://assets/models/mcd/mcd_licht", 0, 0, 0],                      # gebackenes Licht
	["res://assets/models/mcd/", 0, 1024, 1024],
	["res://assets/models/autos/kennzeichen", 0, 0, 1024],
	["res://assets/models/autos/", 0, 1024, 1024],
	["res://assets/models/leute/", 1024, 1024, 1024],
	["res://assets/models/figuren/", 1024, 1024, 1024],
	["res://assets/models/", 0, 1024, 512],
	["res://assets/textures/", 0, 1024, 512],
	["res://baked/", 0, 1024, 512],
]
static var klasse := 0
static var karte_gb := 8                   ## Grafikspeicher in GB, geschaetzt
static var stand := {}                     ## Pfad -> so viele oberste Ebenen fehlen gerade
static var _sperre: Mutex                  ## entsteht in _an()
static var _tor: Mutex
static var _tor_bild := -9
static var _felder := {}                   ## Pfad der .res -> WeakRef auf das Feld
static var _ich: ResourceFormatLoader
static var _notfall := 0                   ## Klasse, unter die es in diesem Lauf nicht geht (abgesicherter Start)
static var _laeuft := false
static var fest: Variant = null            ## nur Pruefstaende: diese Klasse, egal was eingestellt ist

# ------------------------------------------------------------------ welche Groesse
static func klasse_jetzt() -> int:
	if fest != null: return fest
	var s: Dictionary = Startklar._spiel().settings; var st := str((s.get("auto_stand", {}) as Dictionary).get("hoechste", "hoch")) if Startklar.auto() else str(s.get("preset", "hoch"))
	var eigen := RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU          # im Prozessor eingebaut: der gemeldete Speicher sagt nichts, es ist der vom Rechner
	var gb: int = Startklar.Regler.speicher_gb(RenderingServer.get_video_adapter_name(), Startklar.grafikspeicher() if eigen else 0); var k := 0; karte_gb = gb
	if st == "niedrig": k = 3 if gb <= 2 else 2
	elif st == "mittel" or gb <= 4: k = 1
	return maxi(k, _notfall)
static func anmelden() -> void:
	if Startklar.letztes_ende in ["start", "laden"]: _notfall = 3 if int(Startklar._spiel().settings.get("sicher_starts", 0)) >= 2 else 2
	klasse = klasse_jetzt(); _an()
	if klasse > 0: print("[Grafik] Bilder in Klasse %d (Grafikspeicher %s)" % [klasse, "%d MB" % Startklar.grafikspeicher() if Startklar.grafikspeicher() > 0 else "unbekannt"])
static func _an() -> void:
	if _sperre == null: _sperre = Mutex.new()
	if _tor == null: _tor = Mutex.new()
	if klasse > 0 and _ich == null: _ich = (load("res://scripts/core/bilder_lader.gd") as GDScript).new(); ResourceLoader.add_resource_format_loader(_ich, true)
static func abmelden() -> void:
	if _ich: ResourceLoader.remove_resource_format_loader(_ich); _ich = null
static func _kante(p: String, k: int) -> int:
	if k <= 0: return 0
	for r: Array in REGELN: if p.begins_with(r[0]): return r[k]
	return 0
## So viele Ebenen fallen oben weg. Kleiner als 4 Bildpunkte wird nichts
static func ebenen_weg(p: String, w: int, h: int, k: int) -> int:
	var g := _kante(p, k); var n := 0
	if g > 0: while maxi(w, h) >> n > g and mini(w, h) >> (n + 1) >= 16 and (w >> n) % 8 == 0 and (h >> n) % 8 == 0: n += 1
	return n

# ------------------------------------------------------------------ Dateien lesen
static func _laenge(w: int, h: int, f: int) -> int: return ((w + 3) >> 2) * ((h + 3) >> 2) * int(BLOCK[f])
## Laenge der Ebenen von..bis (ohne bis); bis = -1: bis hinunter zu 1x1
static func _strecke(w: int, h: int, f: int, von: int, bis: int) -> int:
	var s := 0; var i := 0
	while bis < 0 or i < bis:
		var a := maxi(w >> i, 1); var b := maxi(h >> i, 1); if i >= von: s += _laenge(a, b, f)
		if bis < 0 and a == 1 and b == 1: break
		i += 1
	return s
## {bilder: Array[Image], gross: Vector2i, weg: int, feld: bool} oder leer, wenn Godot das selbst lesen soll. n = -1: nach Klasse k, sonst genau so viele Ebenen weg
static func lies(p: String, name_: String, k: int, n := -1) -> Dictionary:
	var f := FileAccess.open(p, FileAccess.READ); if f == null: return {}
	var l: Array[Image] = []; var kopf := f.get_buffer(4).get_string_from_ascii()
	if kopf == "DDS ":
		var h := f.get_buffer(144); if h.size() < 144 or h.slice(80, 84).get_string_from_ascii() != "DX10": return {}
		var fo: int = FORMATE.get(h.decode_u32(124), -1); var ho := h.decode_u32(8); var br := h.decode_u32(12); var mi := h.decode_u32(24); var za := maxi(1, h.decode_u32(136)); if fo < 0 or mi < 2 or h.decode_u32(128) != 3 or h.decode_u32(132) & 4: return {}
		var ganz := _strecke(br, ho, fo, 0, -1)
		if n < 0: n = ebenen_weg(name_, br, ho, k); if n == 0 and ganz < GROSS: return {}
		var oben := _strecke(br, ho, fo, 0, n); if f.get_length() < 148 + ganz * za: return {}
		for i in za:
			f.seek(148 + ganz * i + oben); var b := Image.create_from_data(br >> n, ho >> n, true, fo, f.get_buffer(ganz - oben))
			if b == null or b.is_empty(): return {}
			l.append(b)
		return {bilder = l, gross = Vector2i(br, ho), weg = n, feld = za > 1}
	var za := 1; f.get_32()
	if kopf == "GSTL":
		za = f.get_32()
		if f.get_32() != 0: return {}
	elif kopf != "GST2": return {}
	f.seek(36); var gr := Vector2i.ZERO; var weg := n
	for i in za:
		var art := f.get_32(); var w := f.get_16(); var h := f.get_16(); var mi := f.get_32(); var fo := f.get_32()
		if i == 0:
			gr = Vector2i(w, h); if weg < 0: weg = ebenen_weg(name_, w, h, k); if weg == 0 and (art != 0 or not BLOCK.has(fo) or _strecke(w, h, fo, 0, -1) < GROSS): return {}
		var b: Image
		if art == 0:
			if not BLOCK.has(fo) or mi == 0: return {}
			var ganz := _strecke(w, h, fo, 0, -1); var oben := _strecke(w, h, fo, 0, weg); f.seek(f.get_position() + oben); b = Image.create_from_data(w >> weg, h >> weg, true, fo, f.get_buffer(ganz - oben))
		elif art == 2: b = _webp(f, mi, weg)
		if b == null or b.is_empty(): return {}
		l.append(b)
	return {bilder = l, gross = gr, weg = weg, feld = kopf == "GSTL"}
## Ungepackte Bilder: jede Ebene ist ein eigenes kleines Bild
static func _webp(f: FileAccess, mi: int, weg: int) -> Image:
	var aus: Image; var bytes := PackedByteArray(); var fo := -1; var g := Vector2i.ZERO
	for i in mi + 1:
		var n := f.get_32(); if i < weg and mi > 0: f.seek(f.get_position() + n); continue
		var b := Image.new(); if b.load_webp_from_buffer(f.get_buffer(n)) != OK: return null
		if mi == 0: for j in weg: b.shrink_x2()
		if fo < 0: fo = b.get_format(); g = b.get_size()
		elif b.get_format() != fo: b.convert(fo)
		if mi == 0: return b
		bytes.append_array(b.get_data())
	aus = Image.create_from_data(g.x, g.y, true, fo, bytes); return aus

# ------------------------------------------------------------------ Lader (laeuft auch in Nebenfaeden)
func _recognize_path(p: String, _t: StringName) -> bool: return klasse > 0 and (p.ends_with(".ctex") or p.ends_with(".ctexarray") or p.ends_with(".dds"))
func _get_recognized_extensions() -> PackedStringArray: return PackedStringArray(["ctex", "ctexarray", "dds"])
func _handles_type(_t: StringName) -> bool: return false
func _load(p: String, original: String, _faeden: bool, _merken: int) -> Variant:
	var name_ := original if original != "" else p; var d := lies(p, name_, klasse); if d.is_empty(): return null          # null: der naechste Lader ist dran, also Godot selbst
	var t: Texture
	var allein := _anstehen(d.bilder[0].get_data_size())
	if d.feld: t = Texture2DArray.new(); t.create_from_images(d.bilder)
	else: t = ImageTexture.create_from_image(d.bilder[0]); t.set_size_override(d.gross)
	if allein: _tor_bild = Engine.get_process_frames(); _tor.unlock()
	_merke(name_, d.weg); return t

## Grosse Bilder nacheinander, je eins in zwei Bildern. Sonst braucht jeder Ladefaden einen eigenen Zwischenpuffer von bis zu 128 MB, und den gibt Godot nie wieder her
static func _anstehen(bytes: int) -> bool:
	if bytes < GROSS or _tor == null: return false
	_tor.lock(); var e := Time.get_ticks_msec() + 40
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		while Engine.get_process_frames() - _tor_bild < 2 and Time.get_ticks_msec() < e: OS.delay_msec(1)
	return true
static func _merke(p: String, n: int) -> void:
	if _sperre == null: _sperre = Mutex.new()
	_sperre.lock(); stand[p] = n; _sperre.unlock()

## Texturfeld aus einer gebackenen .res
static func feld(p: String) -> Texture2DArray:
	var t := Texture2DArray.new(); var r: Resource = ResourceLoader.load_threaded_get(p) if ResourceLoader.load_threaded_get_status(p) in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_IN_PROGRESS] else load(p)
	t.create_from_images(_schmal(p, r.get_meta("bilder"), klasse)); _felder[p] = weakref(t); return t
static func _schmal(p: String, b: Array, k: int) -> Array[Image]:
	var l: Array[Image] = []; var n := 0; if b.size() > 0 and (b[0] as Image).has_mipmaps(): n = ebenen_weg(p, b[0].get_width(), b[0].get_height(), k)
	for i: Image in b: l.append(i if n == 0 else Image.create_from_data(i.get_width() >> n, i.get_height() >> n, true, i.get_format(), i.get_data().slice(i.get_mipmap_offset(n))))
	_merke(p, n); return l

# ------------------------------------------------------------------ Stufenwechsel
static func _suche(p: String, l: PackedStringArray) -> void:
	if not p.ends_with("/"): l.append(p); return
	for f in ResourceLoader.list_directory(p):
		if f.ends_with("/"): _suche(p + f, l)
		elif f.get_extension() in ["png", "jpg", "webp", "dds"]: l.append(p + f)
## Wo liegt das gepackte Bild? (die .import-Datei steht auch im fertigen Spiel)
static func _quelle(p: String) -> String:
	if p.ends_with(".dds"): return p
	var c := ConfigFile.new(); if c.load(p + ".import") != OK: return ""
	for k in ["path.bptc", "path.s3tc", "path"]: if c.has_section_key("remap", k) and FileAccess.file_exists(c.get_value("remap", k)): return c.get_value("remap", k)
	return ""
## Nach einem Wechsel der Stufe: alles, was gerade geladen ist, auf die neue Groesse bringen. Lesen im Nebenfaden, getauscht wird ein Bild je Bild. Gibt die Zahl der getauschten zurueck
static func umstellen(baum: SceneTree) -> int:
	var neu := klasse_jetzt(); if neu == klasse or _laeuft: return 0
	_laeuft = true; var n := 0; klasse = neu; _an(); var l := PackedStringArray()
	for o in ["res://assets/models/", "res://assets/textures/", "res://baked/ortho_array.dds", "res://baked/ground/"]: _suche(o, l)
	l.append_array(PackedStringArray(_felder.keys()))
	for p in l:
		var t: Texture = _felder[p].get_ref() if _felder.has(p) else (ResourceLoader.get_cached_ref(p) as Texture if ResourceLoader.has_cached(p) else null); if t == null or klasse != neu: continue
		var erg := {}; var a := WorkerThreadPool.add_task(_neu_lesen.bind(p, neu, int(stand.get(p, 0)), erg), false, "Bilder umstellen")
		while not WorkerThreadPool.is_task_completed(a): await baum.process_frame
		Faeden.warte(a); if not erg.has("rid"): continue
		RenderingServer.texture_replace(t.get_rid(), erg.rid); if not erg.feld: RenderingServer.texture_set_size_override(t.get_rid(), erg.gross.x, erg.gross.y)
		stand[p] = erg.weg; n += 1; await baum.process_frame
	baum.call_group("bilder", "bilder_neu"); _laeuft = false; print("[Grafik] Bilder umgestellt auf Klasse %d: %d getauscht" % [neu, n]); return (n + await umstellen(baum)) if klasse_jetzt() != klasse else n
static func _neu_lesen(p: String, k: int, alt: int, erg: Dictionary) -> void:
	var d := {}
	if _felder.has(p):
		var r := ResourceLoader.load(p); if r == null: return          # nicht CACHE_MODE_IGNORE: das gibt im Nebenfaden ab dem zweiten Mal nichts zurueck (Godot 4.7.2)
		var b: Array = r.get_meta("bilder"); var g := ebenen_weg(p, b[0].get_width(), b[0].get_height(), k); if g == alt: return
		d = {bilder = _schmal(p, b, k), feld = true, weg = g, gross = Vector2i.ZERO}
	else:
		var q := _quelle(p); if q == "": return
		var g := _groesse(q); if g == Vector2i.ZERO: return
		var n := ebenen_weg(p, g.x, g.y, k); if n == alt: return
		d = lies(q, p, k, n); if d.is_empty(): return
	var R := RenderingServer; erg.rid = R.texture_2d_layered_create(d.bilder, R.TEXTURE_LAYERED_2D_ARRAY) if d.feld else R.texture_2d_create(d.bilder[0]); erg.feld = d.feld; erg.weg = d.weg; erg.gross = d.gross
static func _groesse(q: String) -> Vector2i:
	var f := FileAccess.open(q, FileAccess.READ); if f == null: return Vector2i.ZERO
	if q.ends_with(".dds"): var h := f.get_buffer(20); return Vector2i(h.decode_u32(16), h.decode_u32(12))
	f.seek(40); var w := f.get_16(); return Vector2i(w, f.get_16())
