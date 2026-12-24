extends RefCounted
## Fuer Karten mit wenig Speicher (bis 3 GB, eingebaute Grafik): halbiert die Kantenlaenge der grossen Bilder in der Stadt, ein Viertel des Speichers bleibt.
## Die Bilder werden auf der Karte ausgetauscht, alle Materialien merken nichts davon. startklar.gd ruft halbieren() hinter dem Ladeschirm, voll() bringt die Originale zurueck.
const ORTE := ["res://assets/textures/", "res://assets/models/", "res://baked/ortho_array.dds", "res://baked/ground/layers_a.dds", "res://baked/ground/layers_n.dds", "res://baked/buildings_tex_alb.res", "res://baked/buildings_tex_nor.res", "res://baked/buildings_tex_orm.res"]
const AB := 1024                                             ## kleinere Kanten bleiben, wie sie sind
static var klein := {}                                       ## Pfad -> true

static func _suche(p: String, l: PackedStringArray) -> void:
	if not p.ends_with("/"): l.append(p); return
	for f in ResourceLoader.list_directory(p):
		if f.ends_with("/"): _suche(p + f, l)
		elif f.get_extension() in ["png", "jpg", "webp", "dds", "res"]: l.append(p + f)
## Bilder (alle Ebenen) einer Textur, um eine Verkleinerungsstufe kuerzer
static func _ebenen(t: Texture, halb: bool) -> Array[Image]:
	var l: Array[Image] = []; var n: int = t.get_layers() if t is TextureLayered else 1
	for i in n:
		var b: Image = t.get_layer_data(i) if t is TextureLayered else t.get_image()
		if b == null or b.is_empty(): return []
		if halb:
			if not b.has_mipmaps(): return []
			var o := b.get_mipmap_offset(1); b = Image.create_from_data(maxi(b.get_width() / 2, 1), maxi(b.get_height() / 2, 1), true, b.get_format(), b.get_data().slice(o))
			if b == null or b.is_empty(): return []
		l.append(b)
	return l
static func _tausche(t: Texture, l: Array[Image]) -> void:
	var R := RenderingServer
	R.texture_replace(t.get_rid(), R.texture_2d_layered_create(l, R.TEXTURE_LAYERED_2D_ARRAY) if t is TextureLayered else R.texture_2d_create(l[0]))
static func _passt(t: Resource) -> bool: return (t is Texture2D or t is TextureLayered and t.get_layered_type() == TextureLayered.LAYERED_TYPE_2D_ARRAY) and mini(t.get_width(), t.get_height()) >= AB and t.get_width() % 8 == 0 and t.get_height() % 8 == 0
## Alles, was gerade geladen ist. Ein Bild je Schritt, damit der Ladebalken weiterlaeuft. Gibt die Zahl der verkleinerten Bilder zurueck
static func halbieren(baum: SceneTree) -> int:
	var l := PackedStringArray(); var n := 0; for o: String in ORTE: _suche(o, l)
	for p in l:
		if klein.has(p) or not ResourceLoader.has_cached(p): continue
		var t := ResourceLoader.get_cached_ref(p); if t == null or not _passt(t): continue
		var e := _ebenen(t, true); if e.is_empty(): continue
		_tausche(t, e); klein[p] = true; n += 1; if n % 3 == 0: await baum.process_frame
	return n
## Wieder in voller Groesse (der Spieler waehlt von Hand eine hoehere Stufe)
static func voll(baum: SceneTree) -> void:
	for p: String in klein.keys():
		klein.erase(p); if not ResourceLoader.has_cached(p): continue
		var t := ResourceLoader.get_cached_ref(p); var neu := ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE); if t == null or neu == null: continue
		var e := _ebenen(neu, false); if not e.is_empty(): _tausche(t, e)
		await baum.process_frame
