extends Node3D
## HIMMEL, WETTER, LICHT, BILDEINDRUCK. Baut WorldEnvironment, Sonne, Mond, Wolken, Nebel, Regen und die Nachbearbeitung.
##
## Fuer andere Module:
##   hour, weather, preset              aktueller Stand (lesen). Setzen ueber Events.time_changed / weather_changed / graphics_changed
##   zeitraffer                         Spielsekunden je echte Sekunde (Standard 30 -> ein Tag dauert 48 min); 0 = Uhr steht. Regel Game.regel("zeitraffer")
##   uhr_an(b)                          Uhr laufen lassen (sonst automatisch nur waehrend der Fahrt)
##   wetter_fest(art)                   Wetter fuer Missionen festhalten ("" = wieder frei); sofort(): Uebergaenge ueberspringen
##   sonne_richtung(), nacht, naesse, regen, wind    Vector3 zur Sonne, 0..1, 0..1, 0..1, m/s
##   attribute()                        gemeinsame CameraAttributesPractical (Belichtung + Schaerfentiefe)
##   blitz(richtung := zufall)          Blitz ausloesen; Signal blitz_schlag(entfernung_m)
##   static viewport_anwenden(vp, preset := "", skala := 1.0)     gleiche Kantenglaettung/Aufloesung fuer eigene SubViewports
##   static stufe(preset) -> Dictionary                           Werte der Qualitaetsstufe
##   Knoten der Gruppe "zt_viewport" (Viewport) bekommen die Stufe automatisch.
const Post := preload("res://scripts/fx/post.gd")
const WetterFx := preload("res://scripts/fx/wetter_fx.gd")
const Lichthof := preload("res://scripts/fx/lichthof.gd")
const Wolken := preload("res://scripts/world/sky_wolken.gd")
const Startklar := preload("res://scripts/core/startklar.gd")
const Umriss := preload("res://scripts/world/sky_umriss.gd")
signal blitz_schlag(entfernung: float)
const BREITE := deg_to_rad(48.806); const LAENGE := 8.862
const DEKL := deg_to_rad(9.6)                     ## Ende August: Aufgang 6:42, Untergang 20:12 (MESZ)
const KS := 0.394405
const NW := 128; const WM := 1024                 ## Kantenlaenge Wolkenrauschen und Wetterkarte (tools/bake_sky.py)

## Qualitaetsstufen. aa: 0 aus, 1 FXAA, 2 SMAA, 3 TAA, 4 FSR2 (glaettet auch Leitungen und Laub am besten)
##   skala     Vorschlag fuer die innere Aufloesung, wenn der Spieler die Stufe von Hand waehlt (Automatik: startklar.gd bild)
##   weich     Schattenfilter. niedrig, mittel und hoch muessen gleich sein, siehe _schattenfilter(). halb = Halbschatten nach Abstand (teuer)
##   ao        Eckenschatten 0 aus, sonst Guete 1..4 (halbe Aufloesung). bild/kacheln = Wolkenbild in kacheln x kacheln Stuecken, jedes Bild eines
##   ssil      Licht, das von nahen Flaechen zurueckkommt (0 aus, 1 sparsam, 2 fein, nur ultra), halbe Aufloesung.  ssr = Spiegelung der nassen Strasse aus dem Bild (nur bei Naesse), Zahl der Schritte, unter 50 in halber Aufloesung
## Grundsatz: SDFGI und SSIL nur in "ultra". SSIL war auf "hoch" versucht: im Bild 2 von 255 Stufen Unterschied, das lohnt den geschaetzten 1 ms nicht. SSR auch in "hoch", halbe Groesse, nur solange die Strasse
## nass ist (GESCHAETZT knapp 1 ms auf einer RTX 3060 Ti bei 2560 x 1440, hier nicht messbar; echte Werte: Zeile [Leistung] im Protokoll), faellt als erster Schritt weg. Alle Stufen: gerichtetes Himmelslicht mit Haeusern und Bodenfarbe (sky_umriss.gd).
const STUFEN := {
	niedrig = {skala = .67, aa = 1, fsr = true, schatten = 2048, weite = 42.0, teile = 1, weich = 2, halb = 0.0, ao = 0, ssil = 0, ssr = 0, gi = 0, vol = Vector2i.ZERO, vol_weit = 0.0, wolken = 20.0, bild = 1024, kacheln = 10, fein = 1, strahl = 128, glanz = true, lod = 4.0, blur = 0, luft = true, regen = .45, atlas = 1024, aniso = 1},
	mittel = {skala = .77, aa = 4, fsr = false, schatten = 4096, weite = 110.0, teile = 2, weich = 2, halb = 0.0, ao = 1, ssil = 0, ssr = 0, gi = 0, vol = Vector2i.ZERO, vol_weit = 0.0, wolken = 36.0, bild = 1536, kacheln = 9, fein = 1, strahl = 128, glanz = true, lod = 2.0, blur = 5, luft = true, regen = .7, atlas = 2048, aniso = 2},
	hoch = {skala = .8, aa = 4, fsr = false, schatten = 4096, weite = 150.0, teile = 2, weich = 2, halb = 0.0, ao = 2, ssil = 0, ssr = 40, gi = 0, vol = Vector2i(64, 48), vol_weit = 120.0, wolken = 46.0, bild = 1536, kacheln = 8, fein = 2, strahl = 256, glanz = true, lod = 1.4, blur = 7, luft = true, regen = 1.0, atlas = 4096, aniso = 3},
	ultra = {skala = 1.0, aa = 4, fsr = false, schatten = 8192, weite = 260.0, teile = 4, weich = 4, halb = .53, ao = 3, ssil = 2, ssr = 64, gi = 2, vol = Vector2i(96, 64), vol_weit = 200.0, wolken = 72.0, bild = 2048, kacheln = 8, fein = 3, strahl = 256, glanz = true, lod = .8, blur = 12, luft = true, regen = 1.0, atlas = 4096, aniso = 4},
}
## Einzelne teure Dinge, die die Automatik der Reihe nach weglaesst, bevor sie eine ganze Stufe tiefer geht (core/regler.gd spar). Was am wenigsten auffaellt, zuerst.
const SPAREN := {
	niedrig = [{weite = 32.0, schatten = 1024, lod = 5.0, glanz = false}, {weite = 24.0, lod = 6.0, luft = false, wolken = 14.0, kacheln = 12}, {weite = 15.0, lod = 8.0, linse = false}],          # dazu kuerzen Natur, Haeuser, Kleinkram und Boden ihre Weiten: karg()
	mittel = [{blur = 0}, {weite = 75.0, lod = 2.8}, {ao = 0, wolken = 28.0}],
	hoch = [{vol = Vector2i.ZERO, ssr = 0}, {weite = 105.0, lod = 2.0}, {ao = 1, blur = 0}, {wolken = 32.0, kacheln = 9, strahl = 128, aniso = 2}],
	ultra = [],
}
## Wetter. bed Bedeckung, dichte, basis/dicke km, schleier, dunkel, dunst (Himmel), nebel (1/m), vol (Volumennebel), sonne/hell Lichtfaktoren, nass, regen, wind m/s, grau (Farbstimmung nass)
const WETTER := {
	klar = {bed = .33, dichte = 1.0, basis = 1.75, dicke = 1.10, schleier = .42, dunkel = .0, decke = .0, dunst = .0, nebel = .00015, vol = .00022, sonne = 1.0, hell = 1.0, nass = 0.0, regen = 0.0, wind = 2.6, grau = 0.0},
	wolkig = {bed = .63, dichte = 1.05, basis = 1.60, dicke = 1.45, schleier = .62, dunkel = .06, decke = .10, dunst = .05, nebel = .00024, vol = .0003, sonne = .95, hell = 1.05, nass = 0.0, regen = 0.0, wind = 4.4, grau = .22},
	regen = {bed = .95, dichte = 1.0, basis = 1.05, dicke = 1.2, schleier = .0, dunkel = .30, decke = .97, dunst = .22, nebel = .00080, vol = .0007, sonne = .03, hell = .94, nass = 1.0, regen = .72, wind = 6.0, grau = 1.0},
	nebel = {bed = .95, dichte = .8, basis = 1.0, dicke = .8, schleier = .3, dunkel = .0, decke = .6, dunst = .93, nebel = .0105, vol = .0050, sonne = .20, hell = 1.0, nass = .28, regen = 0.0, wind = .8, grau = .85},
	gewitter = {bed = 1.2, dichte = 1.5, basis = .95, dicke = 2.6, schleier = .0, dunkel = .62, decke = .80, dunst = .20, nebel = .0013, vol = .0011, sonne = .02, hell = .60, nass = 1.0, regen = 1.0, wind = 10.5, grau = 1.0},
}
## Himmelslicht in den Schatten: grau = Anteil Grau (1 = ohne Farbe), hell = Staerke, satt = Farbe des Himmels in Umgebung und Spiegelungen (sky_lib: nur im Rundbild, der sichtbare Himmel bleibt blau)
## hell_gl = Tagwert ohne Vulkan: dort gibt es keine Belichtungsautomatik, die Schatten wuerden sonst dunkler als frueher
## rund = Staerke des Rundbilds als Umgebungslicht, anteil = so viel davon kommt gerichtet aus dem Rundbild (oben blauer Himmel, ringsum Haeuser, unten Bodenfarbe), der Rest ueberall gleich und in warm (Licht, das zwischen den Waenden hin und her geht)
const FUELL := {grau = .97, grau_abend = .88, grau_nacht = .45, hell = 1.7, hell_abend = 2.0, hell_nacht = 1.9, hell_trueb = 2.4, hell_gl = 2.45, satt = .74, satt_abend = .80, satt_trueb = .30, anteil = .62, rund = .80, warm = Vector3(1.10, 1.0, .87)}
## Ferne: Streuung je Meter (rot, gruen, blau) bei klarem Wetter und ab wie vielen Metern sie beginnt. Staffelt Huegel und Haeuser (fx/post.gd LUFT)
const FERNE := {weg = Vector3(.00020, .00027, .00040), ab = 45.0}
var hour := 15.0; var weather := "klar"; var preset := "hoch"
var zeitraffer := 30.0
var nacht := 0.0; var naesse := 0.0; var regen := 0.0; var wind := Vector3(2.4, 0, .9)
var env := Environment.new(); var sonne: DirectionalLight3D; var mond: DirectionalLight3D
var post: Node; var wfx: Node3D; var hof: Node3D        ## Nachbearbeitung, Wetter, Lichtschein der Fahrzeuge
var hoehe := 45.0                                 ## Sonnenhoehe in Grad
var licht_himmel := Vector3(.3, .34, .42); var licht_boden := Vector3(.12, .11, .09)      ## Umgebungslicht (linear) fuer Rauch, Regen usw.
var schatten_hier := 1.0                          ## 1 = Sonne frei, 0 = Wolke davor (am Ort der Kamera)
var umriss := Umriss.new()                        ## was ringsum den Himmel verdeckt (nur Spiegelung und Umgebungslicht); umriss.boden = Farbe des Bodens hier
var _hz: Array[PackedFloat32Array] = []           ## Streutabellen dicht ueber dem Horizont, [Luft, Dunst]
var _w := {}; var _attr := CameraAttributesPractical.new(); var _we: WorldEnvironment
var _mat: ShaderMaterial; var _wolken: Node; var _tex := {}; var _werte := {}; var _neu := true; var _sky := Sky.new(); var _p: Dictionary = STUFEN.hoch
var _st: PackedFloat32Array; var _wb: PackedByteArray; var _nb: PackedByteArray; var _lb: PackedByteArray; var _lutkey := Vector4(-9, 0, 0, 0); var _lut := {}
var _s := Vector3.UP; var _m := Vector3.UP; var _zug := Vector2.ZERO; var _sek := 0.0; var _tick := 0.0; var _ev := false; var _fest := ""; var _uhr := -1
var _hell_h := -99.0; var _hell_i := 0.0; var _hell_z := 0; var _soft := false; var _gl := false; var _voll := false; var _sofort := 0; var _innen := 0.0; var _last := -1.0; var _wett_t := 600.0
var _bl := 0.0; var _bl_t := 7.0; var _bl_dir := Vector3(0, .3, -1); var _bl_n := 0; var _bl_w := 0.0; var _sonne_e := 0.0; var _grund := 60.0
var _gesetzt := false; var _schub := 0
const SONNE_HALT := 6.0                   ## so viele Grad (48 s) darf das Licht im Stand hinter der Sonne zurueckbleiben
var _kam_v := 0.0; var _kam_alt := Vector3.ZERO; var _dreh := 0.0          ## Tempo der Kamera, Wartezeit bis zum naechsten Dreh
static var _globals := false

func build(_world: Node) -> void:
	add_to_group("himmel"); process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args(); _soft = RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU; _gl = RenderingServer.get_rendering_device() == null; _voll = a.has("--voll") or a.has("--voll=1") or a.has("--licht_voll")          # licht_voll: nur Himmel und Licht wie auf der echten Karte, Boden klein (dev/licht_studio.gd)
	preset = str(Game.settings.get("preset", "hoch")); for s in a: if s.begins_with("--preset="): preset = s.get_slice("=", 1)
	zeitraffer = float(Game.regel("zeitraffer"))
	if not _globals:
		_globals = true
		for g in [["night", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0], ["wetness", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0], ["wind", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(1, 0, .35)], ["himmel_zeit", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4()], ["himmel_blitz", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, 1, 0, 0)], ["himmel_bild", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4()]]:
			if not ProjectSettings.has_setting("shader_globals/" + g[0]): RenderingServer.global_shader_parameter_add(g[0], g[1], g[2])
	_w = WETTER.klar.duplicate(); _laden(); _umgebung(); _lichter()
	post = Post.new(); post.name = "Nachbearbeitung"; add_child(post); post.setup(self, _we)
	wfx = WetterFx.new(); wfx.name = "Wetter"; add_child(wfx); wfx.setup(self); hof = Lichthof.new(); add_child(hof)
	Events.time_changed.connect(_on_time); Events.weather_changed.connect(_on_weather); Events.graphics_changed.connect(_on_preset)
	if Game.has_save() and not Game.in_menu: hour = float(Game.state.get("hour", 15.0)); weather = str(Game.state.get("weather", "klar"))
	_on_preset(preset); sofort(); _process(0.0)

# ---------------------------------------------------------------- Aufbau
func _bytes(n: String) -> PackedByteArray:
	var p := "res://baked/himmel_%s.bin" % n
	if not FileAccess.file_exists(p): push_warning("Himmel nicht gebacken: python3 tools/bake_sky.py"); return PackedByteArray()
	return FileAccess.get_file_as_bytes(p)
func _tex3(n: String, f: Image.Format, x: int, y: int, z: int, bpp: int, mips := false) -> Texture3D:
	var b := _bytes(n); if b.is_empty(): return null
	var l: Array[Image] = []; var o := 0; var q := Vector3i(x, y, z)
	while true:                                   # Verkleinerungen liegen fertig hinter der ersten Stufe
		var gr := q.x * q.y * bpp
		for i in q.z: l.append(Image.create_from_data(q.x, q.y, false, f, b.slice(o, o + gr))); o += gr
		if not mips or q.x == 1: break
		q /= 2
	var t := ImageTexture3D.new(); t.create(f, x, y, z, mips, l); return t
func _laden() -> void:
	_st = _bytes("sonne").to_float32_array(); _wb = _bytes("wetter"); _nb = _bytes("wolken"); _lb = _bytes("lut")
	_tex = {streuung = _tex3("streuung", Image.FORMAT_RGBAH, 32, 80, 56, 8), mie = _tex3("mie", Image.FORMAT_RGBAH, 32, 80, 56, 8), wolken = _tex3("wolken", Image.FORMAT_RG8, NW, NW, NW, 2, true), wolken_fein = _tex3("wolken_fein", Image.FORMAT_R8, 64, 64, 64, 1, true)}
	for k: String in ["wetter", "mond"]:
		var b := _bytes(k); if b.is_empty(): continue
		var g := WM if k == "wetter" else 256; var im := Image.create_from_data(g, g, false, Image.FORMAT_RGBA8, b); im.generate_mipmaps(); _tex["wetter" if k == "wetter" else "mond_tex"] = ImageTexture.create_from_image(im)
	_mat = ShaderMaterial.new(); for k: String in ["streuung", "mie", "wetter", "mond_tex"]: _mat.set_shader_parameter(k, _tex.get(k))
	umriss.setup(_mat); _horizont_laden()
	_wolken = Wolken.new(); _wolken.name = "Wolken"; add_child(_wolken); _wolken.setup(_tex, _mat)
func textur(n: String) -> Texture: return _tex.get(n)
func _exit_tree() -> void: umriss.ende()
## Eine Zeile (3 Grad ueber dem Horizont) aus den Streutabellen: 56 Sonnenhoehen x 32 Richtungen. Daraus kommt die Farbe der fernen Luft, passend zum Himmel dahinter
func _horizont_laden() -> void:
	for n: String in ["streuung", "mie"]:
		var o := PackedFloat32Array(); var f := FileAccess.open("res://baked/himmel_%s.bin" % n, FileAccess.READ)
		if f:
			for z in 56:
				f.seek((z * 80 + 14) * 32 * 8); var b := f.get_buffer(32 * 8)
				for i in 128: o.append(b.decode_half(i * 2))
		_hz.append(o)
static func _hg(c: float, g: float) -> float: return (1.0 - g * g) / (12.566 * pow(maxf(1.0 + g * g - 2.0 * g * c, 1e-4), 1.5))
## Farbe der Luft am Horizont. w = 0 zur Sonne hin, .5 quer, 1 von ihr weg. Gleiche Rechnung wie sky_grund luft()
func ferne_farbe(w: float) -> Vector3:
	if _hz.is_empty() or _hz[0].is_empty(): return Vector3.ONE * .2
	var se := hoehe / 90.0; var q := clampf((signf(se) * sqrt(absf(se)) + KS) / (1.0 + KS), 0.0, 1.0) * 55.0; var z := mini(int(q), 54); var fz := q - z; var x := pow(w, 1.0 / 1.6) * 31.0; var i := mini(int(x), 30); var fx := x - i
	var c := cos(w * PI) * cos(deg_to_rad(hoehe)) * .9986 + sin(deg_to_rad(hoehe)) * .052; var m := _hg(c, .76) * .92 + _hg(c, .93) * .08; var o := Vector3.ZERO
	for a in 4:
		var k := ((z + (a >> 1)) * 32 + i + (a & 1)) * 4; var g := (fx if a & 1 else 1.0 - fx) * (fz if a >> 1 else 1.0 - fz)
		o += (Vector3(_hz[0][k], _hz[0][k + 1], _hz[0][k + 2]) + Vector3(_hz[1][k], _hz[1][k + 1], _hz[1][k + 2]) * m) * g
	return o

func _umgebung() -> void:
	_sky.sky_material = _mat; env.background_mode = Environment.BG_SKY; env.sky = _sky; env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_agx_contrast = 1.22; env.tonemap_agx_white = 12.0
	env.fog_enabled = true; env.fog_mode = Environment.FOG_MODE_EXPONENTIAL; env.fog_aerial_perspective = 1.0; env.fog_sky_affect = 0.0; env.fog_height_density = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN; env.glow_normalized = false; env.glow_intensity = .50; env.glow_strength = .95; env.glow_bloom = .0; env.glow_hdr_threshold = 2.1; env.glow_hdr_scale = 1.6; env.glow_hdr_luminance_cap = 24.0
	for i in 7: env.set_glow_level(i, [0.0, .55, .75, .5, .32, .16, 0.0][i])
	env.ssao_radius = 1.4; env.ssao_intensity = 2.2; env.ssao_power = 1.35; env.ssao_detail = .5; env.ssao_horizon = .07; env.ssao_light_affect = .06; env.ssao_ao_channel_affect = .4
	env.ssil_radius = 4.5; env.ssil_intensity = .9; env.ssil_normal_rejection = 1.0
	env.ssr_max_steps = 56; env.ssr_fade_in = .1; env.ssr_fade_out = 2.0; env.ssr_depth_tolerance = .35
	env.volumetric_fog_anisotropy = .62; env.volumetric_fog_detail_spread = 2.2; env.volumetric_fog_sky_affect = 0.0; env.volumetric_fog_gi_inject = .3; env.volumetric_fog_temporal_reprojection_amount = .92
	env.sdfgi_use_occlusion = true; env.sdfgi_read_sky_light = true; env.sdfgi_bounce_feedback = .45; env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT; env.sdfgi_energy = 1.0; env.sdfgi_normal_bias = 1.1; env.sdfgi_probe_bias = 1.1
	env.adjustment_enabled = true
	_attr.auto_exposure_enabled = true; _attr.auto_exposure_scale = .20; _attr.auto_exposure_speed = 1.1
	_we = WorldEnvironment.new(); _we.environment = env; _we.camera_attributes = _attr; add_child(_we)
func attribute() -> CameraAttributesPractical: return _attr

func _lichter() -> void:
	sonne = DirectionalLight3D.new(); sonne.name = "Sonne"; mond = DirectionalLight3D.new(); mond.name = "Mond"
	for l: DirectionalLight3D in [sonne, mond]:
		l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY; l.shadow_enabled = true; l.directional_shadow_blend_splits = true; l.directional_shadow_fade_start = .82; l.directional_shadow_pancake_size = 45.0
		l.shadow_bias = .035; l.shadow_normal_bias = 1.1; l.shadow_transmittance_bias = .05; l.light_bake_mode = Light3D.BAKE_DYNAMIC; add_child(l)
	mond.light_specular = .9; mond.shadow_blur = 1.6

# ---------------------------------------------------------------- Qualitaet
static func stufe(n: String) -> Dictionary: return STUFEN.get(n, STUFEN.hoch)
## Stufe samt allem, was die Automatik gerade weglaesst
static func werte(n: String) -> Dictionary:
	var p: Dictionary = stufe(n).duplicate(); if bool(Game.settings.get("stufe_auto", false)): for i in mini(Startklar.spar, SPAREN.get(n, []).size()): p.merge(SPAREN[n][i], true)
	p.weite = float(p.weite) * Startklar.schatten; return p
static func viewport_anwenden(vp: Viewport, n := "", faktor := 1.0) -> void:
	if n == "": n = str(Game.settings.get("preset", "hoch"))
	var p := werte(n); var s := clampf(Startklar.innen() * faktor, .33, 1.5); var aa: int = p.aa; var cpu := RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU and not (OS.get_cmdline_user_args().has("--voll") or OS.get_cmdline_user_args().has("--voll=1"))
	if cpu: aa = mini(aa, 2)
	vp.msaa_3d = Viewport.MSAA_DISABLED; vp.use_taa = aa == 3; vp.screen_space_aa = {1: Viewport.SCREEN_SPACE_AA_FXAA, 2: Viewport.SCREEN_SPACE_AA_SMAA}.get(aa, Viewport.SCREEN_SPACE_AA_DISABLED); vp.use_debanding = true
	# Nachschaerfen von FSR 2 (0 = am staerksten): Unter voller Aufloesung wurden aus duennen Latten und Staeben in der Ferne harte Punkte. Gemessen gegen ein doppelt so feines Vorbild:
	# .9 statt .3 gibt 11 % ruhigere Kanten bei gleichem Fehler und kostet keine Rechenzeit
	vp.scaling_3d_scale = s; vp.fsr_sharpness = clampf(remap(s, .8, 1.0, .9, .4), .4, .9) if aa == 4 else .35; vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if aa == 4 and s <= 1.0 else (Viewport.SCALING_3D_MODE_FSR if s < .99 else Viewport.SCALING_3D_MODE_BILINEAR)
	vp.texture_mipmap_bias = -.5 if cpu and p.aa == 4 else (-.25 if aa == 2 else 0.0)      # ohne FSR2 fehlt dessen Nachschaerfen der Bodentexturen: vorn wirkte alles weich
	vp.positional_shadow_atlas_size = p.atlas; vp.positional_shadow_atlas_16_bits = true; vp.mesh_lod_threshold = p.lod
	if not cpu: vp.anisotropic_filtering_level = [Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X][p.aniso]

## graphics_changed. Schickt die Automatik der Stadt eine kleinere Stufe (Prozessor am Anschlag), bleiben Himmel, Licht und Bild bei ihrer eigenen.
func _on_preset(n: String) -> void:
	if Startklar.nur_welt: return
	preset = n if STUFEN.has(n) else "hoch"; umstellen()
## Wie viele Sparschritte gerade auf "niedrig" gelten (0 = keiner). Die Stadt liest das (nature, props, buildings, ground, landmarks, parkend: Gruppe "spart", Funktion sparen())
static func karg() -> int: return Startklar.spar if bool(Game.settings.get("stufe_auto", false)) and str(Game.settings.get("preset", "")) == "niedrig" else 0
var _karg := 0
var _spar_nr := 0
## Die Stadt zieht nach: ein Teil je Bild, damit das Umstellen selbst nicht haengt
func _stadt_sparen() -> void:
	_spar_nr += 1; var nr := _spar_nr
	for n in get_tree().get_nodes_in_group("spart"):
		if nr != _spar_nr or not is_inside_tree(): return
		if is_instance_valid(n): n.call("sparen"); await get_tree().process_frame
## Setzt nur, was sich wirklich aendert: Die Automatik ruft das mitten in der Fahrt, da darf nichts haengen
func umstellen() -> void:
	var alt := _p; _p = werte(preset); var R := RenderingServer; var neu := not _gesetzt; _gesetzt = true
	if _soft and not _voll: _p.merge({gi = 0, ssil = 0, ssr = 0, vol = Vector2i(32, 32) if _p.vol != Vector2i.ZERO else Vector2i.ZERO, wolken = 26.0, bild = 1024, kacheln = 8, schatten = mini(_p.schatten, 4096), weich = mini(_p.weich, 2), halb = 0.0, strahl = 128, fein = 1}, true)
	var anders := func(l: Array) -> bool: return neu or l.any(func(k: String) -> bool: return alt.get(k) != _p.get(k))
	if anders.call(["strahl", "aa"]):
		_mat.shader = load("res://shaders/sky_sparsam.gdshader" if _p.aa == 1 else "res://shaders/sky_haupt.gdshader"); _mat.set_shader_parameter("kante", float(_p.strahl)); _sky.radiance_size = Sky.RADIANCE_SIZE_256 if _p.strahl == 256 else Sky.RADIANCE_SIZE_128; _sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if not _soft else Sky.PROCESS_MODE_QUALITY
	if anders.call(["bild", "kacheln", "wolken", "fein"]): _wolken.stufe(_p.bild, _p.kacheln, _p.wolken, _p.fein)
	if anders.call(["schatten"]): R.directional_shadow_atlas_set_size(_p.schatten, true)
	_schattenfilter(int(_p.weich))
	if anders.call(["weite", "teile", "halb"]):
		for l: DirectionalLight3D in [sonne, mond]:
			var w: float = _p.weite; l.directional_shadow_mode = {1: DirectionalLight3D.SHADOW_ORTHOGONAL, 4: DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS}.get(int(_p.teile), DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
			l.directional_shadow_max_distance = w; l.directional_shadow_split_1 = (8.5 / w) if _p.teile == 4 else (20.0 / w); l.directional_shadow_split_2 = 26.0 / w; l.directional_shadow_split_3 = 78.0 / w
			l.directional_shadow_blend_splits = _p.aa != 1; l.light_angular_distance = _p.halb; l.shadow_blur = 1.0 if _p.halb > 0.0 else 1.25
	if anders.call(["ao", "ssil", "ssr"]):
		env.ssao_enabled = _p.ao > 0; env.ssil_enabled = _p.ssil > 0; if _p.ssr > 0: env.ssr_max_steps = _p.ssr; R.environment_set_ssr_half_size(_p.ssr < 50)
		env.ssao_light_affect = .13 if _p.ssil else .19; env.ssao_intensity = 2.5 if _p.ssil else 2.7          # ohne SSIL traegt der Eckenschatten auch in der Sonne ein wenig: Autos und Zaeune stehen fester
		R.environment_set_ssao_quality(maxi(int(_p.ao) - 1, 0) as RenderingServer.EnvironmentSSAOQuality, true, .5, 2, 60.0, 260.0 if _p.ao > 2 else 140.0); R.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM if _p.ssil > 1 else RenderingServer.ENV_SSIL_QUALITY_LOW, true, .5, 3, 60.0, 220.0 if _p.ssil > 1 else 140.0)
	if anders.call(["gi"]):
		env.sdfgi_enabled = _p.gi > 0
		if _p.gi > 0: env.sdfgi_cascades = 4 if _p.gi == 1 else 5; env.sdfgi_min_cell_size = .32; R.gi_set_use_half_resolution(true); R.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_16); R.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_15_FRAMES); R.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_4_FRAMES)
	env.glow_enabled = _p.glanz; var v: Vector2i = _p.vol; env.volumetric_fog_enabled = v != Vector2i.ZERO and _innen < .5
	if v != Vector2i.ZERO and anders.call(["vol", "vol_weit"]): R.environment_set_volumetric_fog_volume_size(v.x, v.y); R.environment_set_volumetric_fog_filter_active(true); env.volumetric_fog_length = _p.vol_weit
	schaerfe()
	if post: post.stufe(_p)
	if wfx: wfx.stufe(_p)
	if hof: hof.an = _p.glanz
	_last = -1.0; _lutkey.x = -9.0
	if karg() != _karg: _karg = karg(); _stadt_sparen()
## ACHTUNG: Schon der Aufruf (auch mit demselben Wert) laesst Godot 4.7 ALLE uebersetzten Shader wegwerfen, danach haengt jedes Ding beim ersten Auftauchen. Darum nur, wenn sich
## der Wert aendert. niedrig, mittel und hoch haben denselben; nur wer "ultra" von Hand waehlt, wechselt ihn, dann wird alles noch einmal vorgezeichnet.
static var _filter := -1
static func _schattenfilter(w: int) -> void:
	if _filter < 0: _filter = int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2))
	if w == _filter: return
	_filter = w; RenderingServer.directional_soft_shadow_filter_set_quality(w as RenderingServer.ShadowQuality); RenderingServer.positional_soft_shadow_filter_set_quality(maxi(w - 1, 1) as RenderingServer.ShadowQuality); Startklar.nochmal()
## Nur die innere Aufloesung (Automatik, alle paar Sekunden ein kleines Stueck)
func schaerfe() -> void:
	viewport_anwenden(get_viewport(), preset)
	for n2 in get_tree().get_nodes_in_group("zt_viewport"): if n2 is Viewport: viewport_anwenden(n2, preset)

# ---------------------------------------------------------------- Zeit und Wetter
func _on_time(h: float) -> void:
	if _ev: return
	if absf(h - hour) > .25: sofort()
	hour = fposmod(h, 24.0); _last = -1.0
func _on_weather(k: String) -> void:
	if _ev or not WETTER.has(k): return
	if _fest != "" and k != _fest: return
	if _soft or Game.in_menu or Engine.get_process_frames() < 120: sofort()
	weather = k; _last = -1.0; _wett_t = randf_range(420.0, 1100.0)
func wetter_fest(k: String) -> void:
	_fest = ""; if k != "": _on_weather(k); _melden_wetter(k)
	_fest = k
func uhr_an(b: bool) -> void: _uhr = 1 if b else 0
func sofort() -> void: _sofort = 3; _neu = true
func sonne_richtung() -> Vector3: return _s
func wind_vektor() -> Vector3: return wind
func _melden_wetter(k: String) -> void:
	_ev = true; if Game.state.has("weather"): Game.state.weather = k
	Events.weather_changed.emit(k); _ev = false

static func sonnenstand(h: float) -> Vector3:
	var w := deg_to_rad((h - 2.0 - 12.0) * 15.0 + LAENGE - .3)          # MESZ -> wahre Ortszeit
	return _richtung(w, DEKL)
static func _richtung(w: float, dekl: float) -> Vector3:
	var y := sin(BREITE) * sin(dekl) + cos(BREITE) * cos(dekl) * cos(w); var o := -cos(dekl) * sin(w); var n := cos(BREITE) * sin(dekl) - sin(BREITE) * cos(dekl) * cos(w)
	return Vector3(o, y, -n).normalized()
func _tab(z: int, e: float) -> Color:
	var q := (signf(e) * sqrt(absf(e) / 90.0) + KS) / (1.0 + KS); var x := clampf(q, 0.0, 1.0) * 255.0; var i := mini(int(x), 254); var f := x - i; var o := (z * 256 + i) * 4
	return Color(lerpf(_st[o], _st[o + 4], f), lerpf(_st[o + 1], _st[o + 5], f), lerpf(_st[o + 2], _st[o + 6], f))
## Belichtung: Kamera macht bei wenig Licht auf (Werte: Sonnenhoehe Grad -> Faktor)
const OFFEN := [[-12.0, 95.0], [-8.0, 60.0], [-5.0, 26.0], [-2.5, 9.5], [0.0, 4.4], [3.0, 2.75], [7.0, 1.95], [14.0, 1.42], [28.0, 1.08], [45.0, 1.0], [90.0, .96]]
static func _kurve(t: Array, x: float) -> float:
	for i in t.size() - 1: if x < t[i + 1][0]: return lerpf(t[i][1], t[i + 1][1], clampf((x - t[i][0]) / (t[i + 1][0] - t[i][0]), 0.0, 1.0))
	return t[-1][1]
## Bedeckung vor der Sonne (gleiche Formel wie in shaders/sky_wolken form() und post.gd schatten())
func wolkenschatten(p: Vector3, ruhe := Vector3.ZERO) -> float:
	var d := ruhe if ruhe != Vector3.ZERO else _s; if _wb.is_empty() or d.y < .02: return 1.0
	var k := minf(1.0 / d.y, 9.0); var q := Vector2(p.x, p.z) * .001 + _zug + Vector2(d.x, d.z) * k * (float(_w.basis) + .08 * float(_w.dicke) - .4); var u := q / 36.0 * float(WM); var ix := floori(u.x); var iy := floori(u.y); var c := 0.0; var hg := 0.0
	for j in 2: for i in 2: var o := (((iy + j) & (WM - 1)) * WM + ((ix + i) & (WM - 1))) * 4; var ge := absf(1 - i - (u.x - ix)) * absf(1 - j - (u.y - iy)); c += _wb[o] * ge; hg += _wb[o + 1] * ge
	var b: float = _w.bed; var t := (c / 255.0 - 1.0 + b) / maxf(b, .3) - pow(.08 / maxf(hg / 255.0, .05), 1.7); if t < -.60: return 1.0
	var v := Vector3(q.x / 5.2, (float(_w.basis) + .08 * float(_w.dicke)) / 3.4, q.y / 5.2) * float(NW) - Vector3.ONE * .5; var x := floori(v.x); var y := floori(v.y); var z := floori(v.z); var n := 0.0
	for a in 8:
		var i := a & 1; var j := (a >> 1) & 1; var l := a >> 2; var o := ((((z + l) & (NW - 1)) * NW + ((y + j) & (NW - 1))) * NW + ((x + i) & (NW - 1))) * 2
		n += (_nb[o] * .4 + _nb[o + 1] * .6) / 255.0 * absf(1 - i - (v.x - x)) * absf(1 - j - (v.y - y)) * absf(1 - l - (v.z - z))
	return 1.0 - smoothstep(.02, .34, (t + (n - .56) * 1.50) * float(_w.dichte)) * .94

# ---------------------------------------------------------------- Laufend
func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d(); var cp := cam.global_position if cam else Vector3(0, 60, 900); var pause := get_tree().paused; if pause and _sofort <= 0: dt = 0.0
	if dt > 0.0: _kam_v = lerpf(_kam_v, minf(cp.distance_to(_kam_alt) / dt, 40.0), 1.0 - exp(-dt * 5.0)); _kam_alt = cp; _dreh -= dt
	_sek += dt; var lauf := _uhr == 1 or (_uhr < 0 and not Game.in_menu)
	if lauf and not pause and zeitraffer > 0.0:
		var alt := hour; hour = fposmod(hour + dt * zeitraffer / 3600.0, 24.0); _tick += dt
		if _tick > 1.0 or absf(hour - alt) > .05:
			_tick = 0.0; _ev = true; if Game.state.has("hour"): Game.state.hour = hour
			Events.time_changed.emit(hour); _ev = false
		_wett_t -= dt
		if _wett_t <= 0.0:
			_wett_t = randf_range(420.0, 1100.0)
			if _fest == "" and str(Game.regel("wetter")) == "wechselt": _naechstes_wetter()
	var k := 1.0 if _sofort > 0 else 1.0 - exp(-dt * .16); var ziel: Dictionary = WETTER[weather]
	for n: String in ziel: _w[n] = lerpf(_w[n], ziel[n], k * (.35 if n == "nass" and float(ziel.nass) < float(_w.nass) and _sofort <= 0 else 1.0))
	naesse = _w.nass; regen = _w.regen * (1.0 - _innen); wind = Vector3(.94, 0, .34) * float(_w.wind) * (1.0 + .25 * sin(_sek * .13) + .16 * sin(_sek * .41 + 1.0))
	_zug += Vector2(wind.x, wind.z) * dt * .0022 * (1.0 + 2.0 / maxf(float(_w.wind), 1.0))
	var ug := cp.y < -30.0; _innen = move_toward(_innen, 1.0 if ug else 0.0, 1.0 if _sofort > 0 or ug != (_innen > .5) else dt * 2.0)
	_gewitter(dt)
	RenderingServer.global_shader_parameter_set("himmel_blitz", Vector4(_bl_dir.x, _bl_dir.y, _bl_dir.z, _bl))
	RenderingServer.global_shader_parameter_set("wind", Vector3(wind.x, 0, wind.z) * .28); RenderingServer.global_shader_parameter_set("wetness", naesse)
	var g := Geo.height(cp.x, cp.z); _grund = lerpf(_grund, g, 1.0 if _sofort > 0 else 1.0 - exp(-dt * .7))
	var s := wolkenschatten(cp); schatten_hier = lerpf(schatten_hier, s, 1.0 if _sofort > 0 else 1.0 - exp(-dt * 1.6))
	_last -= dt
	if _last <= 0.0 or _sofort > 0: _last = .45; _stimmung(cp)
	var ver := _zug + Vector2(cp.x, cp.z) * .001
	if _neu: _neu = false; _wolken.voll(_werte, ver)
	else: _wolken.bild(_werte, ver, _innen > .5)
	RenderingServer.global_shader_parameter_set("himmel_zeit", Vector4(ver.x, ver.y, fmod(_sek, 4000.0), _wolken.anteil))
	_licht_energie(); if post: post.bild(dt, cam)
	if wfx: wfx.bild(dt, cam)
	if hof: hof.bild(cam, nacht)
	_attr.auto_exposure_speed = clampf(.6 / maxf(get_process_delta_time(), .004), 1.1, 60.0) if _hell_z > 0 else 1.1;      # Tempo mal Bildzeit muss unter 1 bleiben, sonst schwingt es ueber
	_hell_z = maxi(0, _hell_z - 1)
	if _sofort > 0: _sofort -= 1

func _naechstes_wetter() -> void:
	var g := {klar = [["klar", 3.0], ["wolkig", 4.0]], wolkig = [["klar", 5.0], ["regen", 2.0], ["wolkig", 1.0]], regen = [["wolkig", 5.0], ["gewitter", 1.6], ["klar", 1.5]], gewitter = [["regen", 4.0], ["wolkig", 2.0]], nebel = [["klar", 4.0], ["wolkig", 2.0]]}.get(weather, [["klar", 1.0]]) as Array
	if hour > 4.0 and hour < 7.5 and weather in ["klar", "wolkig"]: g = g + [["nebel", 2.0]]
	var su := 0.0; for e in g: su += e[1]
	var r := randf() * su; var w := "klar"
	for e in g: r -= e[1]; w = e[0]; if r <= 0.0: break
	weather = w; _melden_wetter(w)

## Alles, was nur langsam wandert (zweimal je Sekunde reicht)
func _stimmung(cp: Vector3) -> void:
	_s = sonnenstand(hour); hoehe = rad_to_deg(asin(_s.y)); _m = _richtung(deg_to_rad((hour - .25) * 15.0), deg_to_rad(4.0)); nacht = 1.0 - smoothstep(-5.5, 2.2, hoehe)
	RenderingServer.global_shader_parameter_set("night", clampf(maxf(nacht, .85 * smoothstep(.55, 1.0, float(_w.dunkel) * 1.5) * (1.0 - smoothstep(8.0, 25.0, hoehe))), 0.0, 1.0) if _innen < .5 else 1.0)
	var hell: float = _w.hell; var offen := _kurve(OFFEN, hoehe) * 7.2 * hell; var wb := Vector3(.985, 1.0, 1.045)
	var d := _tab(0, hoehe); var c := _tab(1, hoehe); var a := _tab(2, hoehe); var kraft := wb * offen; var bed: float = clampf((float(_w.bed) - .55) / .6, 0.0, 1.0)
	# Direktes Licht: in Godot-Einheiten = Bestrahlung / PI, Farbe getrennt von der Staerke
	var L := Vector3(d.r, d.g, d.b) * kraft / PI; var e := maxf(L.x, maxf(L.y, L.z)); _sonne_e = e * float(_w.sonne) * smoothstep(-1.4, .3, hoehe); sonne.light_color = Color(L.x / maxf(e, 1e-5), L.y / maxf(e, 1e-5), L.z / maxf(e, 1e-5)).linear_to_srgb()
	var himmel := Vector3(a.r, a.g, a.b) * kraft; var mk := Vector3(.60, .76, 1.0) * nacht * smoothstep(-.02, .22, _m.y) * .15 * lerpf(1.0, .12, bed)
	himmel += mk * .22 + Vector3(.0035, .0045, .0072) * nacht; var grau := (himmel.x + himmel.y + himmel.z) / 3.0
	if umriss.takt(cp, L * float(_w.sonne), himmel, _s, nacht, _sofort > 0): _schub = -1
	var bodenl := (umriss.boden * (L * maxf(_s.y, 0.0) * float(_w.sonne) + himmel) + Vector3(.020, .016, .010) * nacht * .6)
	var sw := Vector3(c.r, c.g, c.b) * kraft / PI * 1.25 * (1.0 - .93 * smoothstep(.12, .75, float(_w.decke))); var hz := _horizont(kraft)
	var dunst: Vector3 = hz.lerp(Vector3.ONE * (hz.x + hz.y + hz.z) / 3.0 * Vector3(.975, 1.0, 1.03), maxf(.55 + .35 * float(_w.dunst), .94 * float(_w.decke))) * lerpf(1.0, 1.0 - .55 * float(_w.dunkel), 1.0); dunst = dunst.lerp(Vector3(.022, .020, .018), nacht * .8)
	_schub = (_schub + 1) % 3; var schub := _sofort > 0 or _schub == 0 or absf(float(_w.bed) - float(WETTER[weather].bed)) > .004 or absf(float(_w.dunst) - float(WETTER[weather].dunst)) > .004          # jede Aenderung laesst das Spiegelbild des Himmels neu rechnen: bei ruhigem Wetter reicht alle 1,4 s
	var P := func(n: String, v: Variant) -> void: _werte[n] = v; if schub: _mat.set_shader_parameter(n, v)
	P.call("sonne", _s); P.call("mond", _m); P.call("kraft", kraft * lerpf(1.0, .55, bed * float(_w.dunkel))); P.call("sonne_wolke", sw); P.call("mondlicht", mk); P.call("himmel_mittel", himmel.lerp(Vector3.ONE * grau, .25)); P.call("boden", bodenl); P.call("dunst_farbe", dunst); P.call("dunst", _w.dunst); P.call("nacht", nacht)
	P.call("bedeckung", _w.bed); P.call("dichte", _w.dichte); P.call("basis", _w.basis); P.call("dicke", _w.dicke); P.call("schleier", _w.schleier); P.call("wolken_dunkel", _w.dunkel); P.call("decke", _w.decke); P.call("sterne_an", smoothstep(.45, 1.0, nacht) * (1.0 - bed)); P.call("kam_hoehe", .40 + clampf(cp.y, 0.0, 400.0) * .001)
	# Fuellicht: Schatten bleiben lesbar und grau. Der blaue Himmel allein machte Asphalt und Mauern im Schatten dunkelblau (Blau/Rot 1,8, auf den Fotos 0,9 bis 1,2);
	# im Ort kommt das Licht aber auch von hellen Waenden und Strassen zurueck. Abends bleibt ein Rest Blau (Gegensatz zur warmen Sonne), nachts alles wie bisher.
	var tief := clampf(1.0 - absf(hoehe - 5.0) / 11.0, 0.0, 1.0); var truebe := float(_w.decke) * (1.0 - nacht); var fh := lerpf(lerpf(lerpf(FUELL.hell, FUELL.hell_abend, tief), FUELL.hell_trueb, truebe), FUELL.hell_nacht, nacht); if _gl: fh = maxf(fh, lerpf(FUELL.hell_gl, FUELL.hell_nacht, nacht))
	P.call("fuell_satt", lerpf(lerpf(lerpf(FUELL.satt, FUELL.satt_abend, tief), FUELL.satt_trueb, truebe), 1.0, nacht))
	var f: Vector3 = himmel.lerp(Vector3.ONE * grau, lerpf(lerpf(lerpf(FUELL.grau, FUELL.grau_abend, tief), FUELL.grau_nacht, nacht), .97, float(_w.decke))) * (FUELL.warm as Vector3).lerp(Vector3(1.02, 1.02, .93), tief).lerp(Vector3.ONE, maxf(nacht, float(_w.decke))) * fh + Vector3(.0088, .0122, .0205) * nacht; f = f.lerp(Vector3(.05, .047, .043), _innen); var fe := lerpf(FUELL.rund, maxf(f.x, maxf(f.y, f.z)), 1.0 if _gl else maxf(nacht, _innen)); env.ambient_light_color = Color(f.x / fe, f.y / fe, f.z / fe).linear_to_srgb(); env.ambient_light_energy = fe; env.ambient_light_sky_contribution = lerpf(lerpf(FUELL.anteil, .48, 1.0 if _gl else maxf(nacht, float(_w.decke) * .6)), 0.0, _innen)
	licht_himmel = f * (.8 * 1.9 / fh) + Vector3.ONE * .002; licht_boden = bodenl * 2.2
	# Nebel
	var morgen := exp(-pow((hour - 6.9) / 1.25, 2.0)) + .45 * exp(-pow((hour - 20.6) / 1.1, 2.0)); var dn: float = _w.nebel; env.fog_enabled = _innen < .5; env.fog_density = dn * (1.0 + morgen * .9) * lerpf(.35, 1.0, smoothstep(.0002, .0008, dn)); env.fog_light_color = Color(dunst.x, dunst.y, dunst.z).linear_to_srgb(); env.fog_light_energy = 1.0; env.fog_aerial_perspective = lerpf(1.0, .35, float(_w.dunst)); env.fog_sun_scatter = .035 * float(_w.sonne) * (1.0 - nacht)
	var vol: float = (float(_w.vol) + .0016 * morgen * (1.0 if weather in ["klar", "wolkig"] else .3)) * (1.0 + 1.2 * nacht); env.volumetric_fog_density = 0.0; env.volumetric_fog_ambient_inject = .9; env.volumetric_fog_albedo = Color(.93, .95, 1.0); env.volumetric_fog_enabled = _p.vol != Vector2i.ZERO and _innen < .5
	if wfx: wfx.nebel(vol, morgen, _grund, float(_w.nebel))
	if post: post.luft_werte({sonne = _s, morgen = morgen, grund = _grund, basis = _w.basis, dicke = _w.dicke, bed = _w.bed, dichte = _w.dichte, farbe = dunst, licht = L * float(_w.sonne) / maxf(float(_w.sonne), .001) * float(_w.sonne), himmel = himmel, nebel = _w.nebel, nacht = nacht, grau = _w.grau, innen = _innen, regen = _w.regen,
		fern = (FERNE.weg as Vector3) * (1.0 + 1.6 * float(_w.dunst) + .5 * morgen) * (1.0 - nacht * .5), ab = FERNE.ab, hz = [0.0, .5, 1.0].map(func(w: float) -> Vector3: return (ferne_farbe(w) * kraft * (1.0 - .4 * float(_w.dunkel))).lerp(dunst, clampf(float(_w.decke) + nacht * .8, 0.0, 1.0)))})
	env.ssr_enabled = _p.ssr > 0 and naesse > .12
	_belichtung(); _farben()
func _horizont(kraft: Vector3) -> Vector3:
	var a := _tab(2, hoehe); return Vector3(a.r, a.g, a.b) * kraft * 1.75 + Vector3(.006, .006, .008) * nacht

func _licht_energie() -> void:
	var fl := _bl > .01 and _sonne_e * schatten_hier < .4
	if fl: sonne.visible = true; sonne.light_energy = _bl * 3.2; sonne.light_color = Color(.80, .87, 1.0); _zeige(sonne, Vector3(_bl_dir.x, maxf(_bl_dir.y, .35), _bl_dir.z).normalized()); mond.visible = false; _last = minf(_last, 0.0); return
	var e := _sonne_e * lerpf(.035, 1.0, schatten_hier) * (1.0 - _innen); sonne.visible = e > .004; sonne.light_energy = e; sonne.light_specular = 1.0 - smoothstep(.45, .95, float(_w.decke)); if sonne.visible: _zeige(sonne, Vector3(_s.x, maxf(_s.y, .012), _s.z).normalized())
	var me := .19 * smoothstep(.55, 1.0, nacht) * smoothstep(-.02, .20, _m.y) * lerpf(1.0, .10, clampf((float(_w.bed) - .55) / .6, 0.0, 1.0)) * (1.0 - _innen); mond.visible = me > .003 and not sonne.visible; mond.light_energy = me; mond.light_color = Color(.70, .82, 1.0); if mond.visible: _zeige(mond, _m)
func _zeige(l: DirectionalLight3D, d: Vector3) -> void:
	if l.has_meta("d") and _sofort <= 0:
		# Jeder Dreh rueckt einen Baumschatten um gut 2 cm und rastert alle Schattenkanten neu. Beim Fahren sieht das keiner, im Stand zuckten die Schatten einmal je Sekunde.
		# Darum haelt das Licht still, solange die Kamera steht (hoechstens SONNE_HALT Grad lang), und holt beim Fahren in kleinen Schritten auf. Grosse Spruenge (Uhr gestellt, Blitz) sofort.
		var alt: Vector3 = l.get_meta("d"); var w := rad_to_deg(alt.angle_to(d)); if w < .057: return
		if w < SONNE_HALT * 1.5:
			if _dreh > 0.0 or _kam_v < 2.0 and w < SONNE_HALT: return
			_dreh = .3; d = alt.slerp(d, minf(1.0, maxf(.12, zeitraffer * .0025) / w)).normalized()
	l.set_meta("d", d); l.global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP if absf(d.y) < .98 else Vector3.RIGHT), Vector3.ZERO)

func _belichtung() -> void:
	# schmales Fenster: Tunnel, Wald und Schnee gleichen sich aus, aber Nacht bleibt Nacht
	var mitte := lerpf(lerpf(.195, .212, clampf(1.0 - absf(hoehe - 5.0) / 11.0, 0.0, 1.0)), .064, nacht) * lerpf(1.0, .97, float(_w.decke) * (1.0 - nacht)); if _innen > .5: mitte = .16
	var sprung := absf(wrapf(hour - _hell_h, -12.0, 12.0)) > .2 or absf(_innen - _hell_i) > .4 or _sofort > 0; _hell_h = hour; _hell_i = _innen      # nach Schlafen, Laden, Tunnel: das Auge sofort anpassen statt sekundenlang ueberstrahlen
	if sprung: _hell_z = 14
	_attr.auto_exposure_scale = mitte * lerpf(1.62, 1.2, nacht); _attr.auto_exposure_min_sensitivity = mitte * .78 / .00125; _attr.auto_exposure_max_sensitivity = mitte * lerpf(1.12, 1.45, nacht) / .00125
	env.tonemap_exposure = 1.0

func _farben() -> void:
	if Startklar.mobil(): env.tonemap_exposure = lerpf(1.28, .92, nacht)          # "mobile" kann nicht selbst belichten: fester Wert, am McDonalds bei Tag und Nacht verglichen
	var gold := clampf(1.0 - absf(hoehe - 5.0) / 11.0, 0.0, 1.0) * (1.0 - nacht) * (1.0 - float(_w.grau)); var g := Vector4(0, gold, nacht, float(_w.grau) * (1.0 - nacht)); g.x = maxf(0.0, 1.0 - g.y - g.z - g.w); if _innen > .5: g = Vector4(1, 0, 0, 0)
	g = (g * 8.0).round() / 8.0; if g == _lutkey or _lb.is_empty(): return
	_lutkey = g; if _lut.has(g): env.adjustment_color_correction = _lut[g]; return
	WorkerThreadPool.add_task(_lut_bauen.bind(g))
func _lut_bauen(g: Vector4) -> void:
	var n := 24 * 24 * 24 * 3; var o := PackedByteArray(); o.resize(n); var s := g.x + g.y + g.z + g.w
	for i in n: o[i] = int((_lb[i] * g.x + _lb[i + n] * g.y + _lb[i + 2 * n] * g.z + _lb[i + 3 * n] * g.w) / s + .5)
	_lut_fertig.call_deferred(g, o)
func _lut_fertig(g: Vector4, o: PackedByteArray) -> void:
	var l: Array[Image] = []; for i in 24: l.append(Image.create_from_data(24, 24, false, Image.FORMAT_RGB8, o.slice(i * 1728, (i + 1) * 1728)))
	var t := ImageTexture3D.new(); t.create(Image.FORMAT_RGB8, 24, 24, 24, false, l); _lut[g] = t; if g == _lutkey: env.adjustment_color_correction = t

# ---------------------------------------------------------------- Gewitter
func _gewitter(dt: float) -> void:
	if weather == "gewitter" and _innen < .5:
		_bl_t -= dt; if _bl_t <= 0.0: blitz(); _bl_t = randf_range(5.0, 15.0)
	if _bl_n > 0:
		_bl_w -= dt; if _bl_w <= 0.0: _bl_n -= 1; _bl = randf_range(.65, 1.0); _bl_w = randf_range(.05, .22)
	_bl = maxf(0.0, _bl - dt * (_bl * 9.0 + 1.2)); if _bl < .01: _bl = 0.0
func blitz(d := Vector3.ZERO) -> void:
	var w := randf() * TAU; _bl_dir = d.normalized() if d != Vector3.ZERO else Vector3(cos(w), randf_range(.12, .45), sin(w)).normalized(); _bl = 1.0; _bl_n = randi_range(1, 3); _bl_w = randf_range(.06, .16)
	var weit := randf_range(500.0, 5200.0); if wfx: wfx.blitzstrahl(_bl_dir, weit)
	blitz_schlag.emit(weit)
	var am := get_tree().get_first_node_in_group("ambience"); if am and am.has_method("donner"): am.donner(weit)
