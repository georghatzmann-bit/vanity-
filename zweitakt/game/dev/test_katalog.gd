extends "res://dev/test_physik.gd"
## Teilekatalog-Pruefstand: Daten, Spielwert und Fahrtests aller Mopeds. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_katalog.gd -- [--only=schema,dominanz] [--moped=star] [--liste]
## Rueckgabewert = Zahl der Fehler. --liste druckt je Moped den besten Aufbau.
const Motor := preload("res://scripts/bike/engine.gd")
var Halt: GDScript = load("res://scripts/bike/verschleiss.gd"); const Vierrad := preload("res://scripts/bike/vierrad.gd")
const KAUF := ["zylinder", "kolben", "kurbelwelle", "kopf", "gehaeuse", "zuendung", "kerze", "vergaser", "membran", "luftfilter", "kruemmer", "auspuff", "kupplung", "primaer", "getriebe", "ritzel", "kette"]
const LOOK := ["design", "deko", "unterlicht", "hupe"]                 ## hier zaehlt nur Geschmack
## Echte Eckdaten der Serie: [PS, Drehzahl, Nm]  (Werksangaben, siehe "daten" im Katalog)
const SERIE := {s51 = [3.7, 5500], s51e = [3.7, 5500], sr50 = [3.7, 5500], schwalbe = [3.7, 5500], s50 = [3.6, 5500], star = [3.4, 6500], habicht = [3.4, 5750]}
## Hoechstens so viel ist glaubwuerdig: [PS ohne Turbo, PS mit Turbo, km/h ohne Extra]
const GRENZE := {s51 = [62, 90, 205], s51e = [62, 90, 200], sr50 = [62, 90, 205], schwalbe = [62, 90, 200], s50 = [32, 49, 150], habicht = [32, 49, 150], star = [32, 49, 150]}      # der alte Motor geht nur bis 75 cm³ (24 PS); seit 26.12. gibt es als Reihe "voellig uebertrieben" den ganzen S51-Motor mit 70, 90 und 110 cm³ dafuer (Auftrag, bis 31 PS)
## Je Eigenschaft: +1 mehr ist besser, -1 weniger ist besser. Alles andere ist Geschmack und wird nicht verglichen.
const RICHTUNG := {n_welle = 1, nm_welle = 1, n_zuend = 1, kupplung_nm = 1, kette_nm = 1, schaltzeit = -1, grip = 1, grip_off = 1, grip_nass = 1, rollwid = -1, bremse_v = 1, bremse_h = 1, masse = -1, cda = -1, wendig = 1, bequem = 1, rad_traeg = -1,
	fw_v = 1, fw_h = 1, licht = 1, spiegel = 1, laden = 1, stil = 1, polizei = -1, schutz = 1, schraeg = 1, ab_h = 1, ab_v = 1, flammen = 1, kuehl = 1, hitze = -1, sprung_v = 1, nitro_x = 1, nitro_s = 1, rakete_n = 1, duese_n = 1, turbo_x = 1, zug_v = 1, zug_h = 1, prog = 1}
## Mopeds mit eigenen Teilen: Aufbauten zum Vergleichen und Grenzen [PS, km/h]
const NEUE := {
	fantic = [[], ["fa_dro_offen", "fa_aus_renn"], ["fa_dro_offen", "fa_aus_renn", "fa_ver_38", "fa_zue_renn", "fa_luf_renn", "fa_kup_verst", "fa_mem_carbon"], ["fa_dro_offen", "fa_aus_renn", "fa_ver_38", "fa_zue_renn", "fa_luf_renn", "fa_kup_verst", "fa_mem_carbon", "fa_zyl_144", "fa_kol_renn", "fa_kw_renn", "fa_rit_38"]],
	rieju = [[], ["rj_ecu_kit", "rj_aus_sport", "rj_luf_dauer"], ["rj_ecu_race", "rj_aus_race", "rj_krm_renn", "rj_luf_renn", "rj_kpf_nocke", "rj_kup_verst"], ["rj_ecu_race", "rj_aus_race", "rj_krm_renn", "rj_luf_renn", "rj_kpf_super", "rj_kw_verst", "rj_zyl_183", "rj_ver_duese", "rj_kup_kera"]],
	beta = [[], ["bt_dro_offen", "bt_aus_renn", "bt_ver_19"], ["bt_dro_offen", "bt_zyl_70", "bt_ver_21", "bt_aus_renn", "bt_zue_offen", "bt_luf_sport", "bt_kup_verst"], ["bt_dro_offen", "bt_zyl_88", "bt_ver_28", "bt_aus_88", "bt_zue_offen", "bt_luf_sport", "bt_mem_carbon", "bt_kup_verst"], ["bt_dro_offen", "bt_zyl_88r", "bt_ver_28", "bt_aus_88", "bt_zue_innen", "bt_mem_carbon", "bt_kup_verst", "bt_rit_13"]],
	eride = [[], ["er_kra_52", "er_akk_gross"], ["er_kra_48"], ["er_con_tc500", "er_mot_deckel"], ["er_con_x9000", "er_kue_lamellen", "er_mot_ryuga", "er_akk_pouch"], ["er_con_aetos", "er_kue_wasser", "er_mot_ryuga81", "er_pri_kette", "er_akk_96"]],      # ein staerkerer Akku lohnt sich erst mit staerkerem Controller
	jet = [[], ["jt_dro_offen", "jt_aus_street", "jt_ver_17", "jt_gew_4"], ["jt_dro_offen", "jt_zyl_70", "jt_ver_21", "jt_aus_renn", "jt_kup_sport", "jt_gew_29", "jt_rie_aramid"], ["jt_dro_offen", "jt_zyl_70", "jt_ver_21", "jt_aus_renn", "jt_kup_sport", "jt_gew_29", "jt_rie_aramid", "jt_zue_offen", "jt_mem_big", "jt_var_renn", "jt_fed_hart"],
		["jt_dro_offen", "jt_zyl_evo", "jt_kw_hpc", "jt_zue_innen", "jt_ver_24", "jt_mem_v", "jt_luf_carbon", "jt_aus_evo", "jt_kup_renn", "jt_gew_24", "jt_rie_breit", "jt_var_gross", "jt_fed_wandler", "jt_pri_renn", "jt_kue_gross"],      # die Reihe "voellig uebertrieben"
		["jt_dro_offen", "jt_zyl_95", "jt_kw_renn", "jt_zue_prog", "jt_ver_28", "jt_mem_doppel", "jt_luf_carbon", "jt_aus_95", "jt_kup_renn", "jt_gew_24", "jt_rie_breit", "jt_var_giga", "jt_fed_cnc", "jt_pri_renn2", "jt_kue_gross"]],
	ninja = [[], ["ni_aus_ohne", "bli_ohne", "ni_spi_fluegel", "ni_sit_hoecker"], ["ni_aus_sport", "ni_ecu_kit", "ni_luf_dauer", "ni_krm_sport", "ni_rit_15"],
		["ni_zyl_183", "ni_ecu_race", "ni_luf_race", "ni_krm_renn", "ni_aus_titan", "ni_kpf_port", "ni_kol_schmiede", "ni_kw_verst", "ni_ver_46", "ni_kup_anti", "ni_get_quick", "ni_kra_50"],
		["ni_zyl_450", "ni_ecu_race", "ni_luf_race", "ni_krm_renn", "ni_aus_titan", "ni_kpf_port", "ni_kol_schmiede", "ni_kw_renn", "ni_ver_46", "ni_kup_renn", "ni_get_renn", "ni_kra_36", "ni_kue_gross", "ni_ket_renn", "ni_schw_alu", "ni_rit_17"]],
	r125 = [[], ["yr_aus_sport", "yr_luf_dauer"], ["yr_krm_renn", "yr_aus_race", "yr_ecu_race", "yr_luf_renn"], ["yr_zyl_155", "yr_kpf_nocke", "yr_krm_renn", "yr_aus_race", "yr_ecu_race", "yr_luf_renn", "yr_kup_satz"],
		["yr_zyl_195", "yr_kpf_port", "yr_ecu_race", "yr_luf_renn", "yr_krm_renn", "yr_aus_titan", "yr_kw_verst", "yr_kup_kera", "yr_get_quick2", "yr_ket_verst", "yr_kue_zusatz"]]}
const NEUE_GRENZE := {fantic = [46.0, 160.0], rieju = [27.0, 140.0], beta = [28.0, 128.0], eride = [90.0, 175.0], ninja = [66.0, 200.0], jet = [33.0, 150.0], r125 = [26.0, 160.0]}      # hoeher als bis 0.2.1: Auftraggeber wollte am 26.12. je Fahrzeug eine Reihe "voellig uebertrieben" (95er Rennmotor, 450er Cross-Motor)
const HALB := {
	neu = ["zyl_70", "ver_21", "luf_sport", "aus_reso", "krm_32", "zue_vape", "kol_einring", "kup_5", "kw_verst", "geh_ueber", "ket_verst", "bre_scheibe", "rei_sport"],
	alt = ["zyl_75", "ver_21", "luf_sport", "aus_reso", "krm_32", "zue_vape", "kol_einring", "kup_5", "kw_verst", "geh_ueber", "ket_verst", "bre_scheibe", "rei_sport"]}
const VOLL := {
	neu = ["zyl_125", "ver_32", "luf_box", "aus_doppel", "krm_ti40", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "geh_weit", "kpf_sport", "krz_race", "get_5r", "ket_race", "bre_race", "rei_slick", "fel_gold"],
	alt = ["zyl_75", "ver_26", "luf_box", "aus_titan", "krm_ti34", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "geh_weit", "kpf_sport", "krz_race", "get_5r", "ket_race", "bre_race", "rei_slick", "fel_gold"],
	star = ["zyl_75", "ver_24", "luf_box", "aus_titan", "krm_ti34", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "geh_weit", "kpf_sport", "krz_race", "get_5r", "ket_race", "bre_race", "rei_slick", "fel_gold"]}
var teile := []; var alle := []
const Satz := preload("res://scripts/bike/motorsatz.gd")
var nach_id := {}
var mopeds := []
var rng := RandomNumberGenerator.new()

func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); game.state = game.new_state(); root.get_node("Geo").free(); rng.seed = 7
	for s in ["stunt", "crash", "toast"]: root.get_node("Events").connect(s, func(a = null, c = null, d = null): events.append([s, a, c, d]))
	alle = game.catalog.parts; teile = alle.filter(func(t: Dictionary) -> bool: return not t.has("groesse_von")); for t: Dictionary in alle: nach_id[t.id] = t          # weitere Groessen (Kolben 45 mm ...) haben dieselben Werte wie ihr Grundteil: fuer den Spielwert zaehlt jede Sorte einmal
	mopeds = Array(str(args.moped).split(",")) if args.has("moped") else SERIE.keys()               # Beta und E Ride haben eigene Teile: Abschnitt "neue" und test_strom.gd
	Eingabe.setup(); _terrain()
	_mesh(func(_x, z): return 0.0 if absf(z + 60.0) > 22.0 else 0.035 * (1.0 - cos((z + 38.0) / 1.9 * TAU)) * 0.5, 156, 164, -90, -30, 0.2, "asphalt")      # Flickenteppich: 3,5 cm Wellen
	await physics_frame
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b
	var all := ["schema", "texte", "voraussetzung", "serie", "nutzen", "dominanz", "kaufreihenfolge", "grenzen", "kombinationen", "kruemmer", "regler", "klang", "modelle", "neue", "echt", "ninja", "antritt", "teilgas", "fahren", "wheelie", "charakter", "turbo", "klemmer", "flammen", "luftdruck", "buegel", "tasten"]
	for n in (Array(str(args.only).split(",")) if args.has("only") else all): t0 = Time.get_ticks_msec(); print("\n== ", n); events.clear(); await call("p_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t0))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(fails)

# --- Hilfen ------------------------------------------------------------------------------------------------------------------
func passt(t: Dictionary, bk: String) -> bool: return bk in t.fits
func gruppe(bk: String) -> String: return "neu" if passt(nach_id.zyl_125, bk) else "alt"
func bau(bk: String, ids: Array) -> Dictionary:
	var c: Dictionary = game.stock_config(bk)
	for id: String in ids: if passt(nach_id[id], bk): c.parts[nach_id[id].slot] = id
	Satz.angleichen(c); return c
func voll(bk: String) -> Array: return VOLL.star if bk == "star" else VOLL[gruppe(bk)]
func mit(c: Dictionary, id: String) -> Dictionary: var d := c.duplicate(true); d.parts[nach_id[id].slot] = id; Satz.angleichen(d); return d
## Einbaubar, wenn Kolben und Kopf in der Groesse des Zylinders gleich mitgekauft werden (0.2.3: einzeln, prueft test_motorsatz.gd)
func einbaubar(c: Dictionary, id: String) -> bool: var d := mit(c, id); return (Motor.missing(d, str(d.parts[nach_id[id].slot])) as Array).is_empty()
func fahr(c: Dictionary, assist := 0.6) -> void: game.settings.assist = assist; game.settings.auto_shift = true; b.setup(c); b.assist = assist; b.motor.auto = true; b.hitze = 0.35
func im_slot(slot: String, bk: String) -> Array: return teile.filter(func(t): return t.slot == slot and passt(t, bk))
## Was der Fahrer merkt: gerichtete Werte + Messwerte in einem Aufbau
func merkmale(c: Dictionary) -> Dictionary:
	var p := Motor.params(c); var m := {}
	for k: String in RICHTUNG: m[k] = float(p[k]) * float(RICHTUNG[k])
	var unten := 0.0; var n := 1500.0; while n <= 5000.0: unten += Motor.full(p, n); n += 500.0
	var oben := 0.0; var ps := 0.0; n = 1500.0
	while n <= float(p.n_max): var t := Motor.full(p, n); ps = maxf(ps, t * n * 0.000142380); oben += maxf(t, 0.0) * n * 1e-5; n += 400.0
	var v := Dyno.vmax(p); m["=ps"] = ps; m["=unten"] = unten; m["=oben"] = oben; m["=vmax"] = v; m["=anzug"] = Dyno.pull(p, 0)
	var halt := 0.0; for x: Variant in c.get("parts", {}).values(): halt += Halt.haltbarkeit(str(x))             # laenger halten ist auch ein Gewinn (Iridium-Kerze)
	m["=haelt"] = halt * (0.5 + 0.5 * Halt.last_von(c))
	for bereich: Array in [["=zug_stadt", 3.0, 13.0], ["=zug_land", 13.0, maxf(v, 15.0)]]:                # beste Zugkraft ueber das Tempo: hier zaehlen die Gaenge
		var z := 0.0; var x: float = bereich[1]; var st: float = (bereich[2] - bereich[1]) / 12.0
		for i in 13:
			var f := 0.0
			if p.antrieb == "vario": z += Dyno.Vario.lage(p, x).z; x += st; continue                     # Roller: ein Riemen statt Gaenge
			for g: Variant in p.gaenge:
				var u := float(g) * float(p.end); var dreh := maxf(x / float(p.rad_h) * u * 9.5493, 2200.0)
				if dreh <= float(p.n_max): f = maxf(f, Dyno.force(p, Motor.full(p, dreh), u))
			z += f; x += st
		m[bereich[0]] = z
	return m
func besser(neu: Dictionary, alt: Dictionary) -> Array:               ## [Zahl besser, Zahl schlechter, Namen besser]
	var g := 0; var s := 0; var w := []
	for k: String in neu:
		var d := float(neu[k]) - float(alt[k]); var tol := maxf(absf(float(alt[k])) * 0.004, 1e-4)
		if d > tol: g += 1; w.append(k)
		elif d < -tol: s += 1
	return [g, s, w]

# --- Daten --------------------------------------------------------------------------------------------------------------------
func p_schema() -> void:
	var c: Dictionary = game.catalog; var bad := []; var slots := {}; var ids := {}; var gruppen := {}
	for s: Dictionary in c.slots:
		if slots.has(s.id): bad.append("Slot doppelt " + s.id)
		slots[s.id] = 0; gruppen[s.group] = int(gruppen.get(s.group, 0)) + 1
		for k in ["id", "name", "group", "desc", "sichtbar"]: if not s.has(k): bad.append("%s ohne %s" % [s.id, k])
	for t: Dictionary in alle:
		if ids.has(t.id): bad.append("doppelt " + t.id)
		ids[t.id] = 1
		if not slots.has(t.slot): bad.append(t.id + ": Slot " + t.slot); continue
		slots[t.slot] += 1
		for k in ["id", "slot", "name", "desc", "price", "fits", "visual", "level", "needs", "mods"]: if not t.has(k): bad.append("%s ohne %s" % [t.id, k])
		if float(t.price) < 0 or float(t.price) != floorf(float(t.price)): bad.append(t.id + ": Preis")
		if (t.fits as Array).is_empty(): bad.append(t.id + ": passt nirgends")
		for f in t.fits: if not c.bikes.has(f): bad.append(t.id + ": Moped " + f)
		for k: String in t.mods:
			var kk := k if Motor.DEF.has(k) else k.trim_suffix("_x").trim_suffix("_p")
			if not Motor.DEF.has(kk) and not (t.fits == ["rocks"] and (Vierrad.GRUND.has(kk) or Vierrad.GRUND.has(k) or k in ["lade_x", "laden"])): bad.append(t.id + ": Wert " + k)          # das Auto rechnet mit vierrad.gd, geprueft in test_rocks_teile.gd
			if k.ends_with("_x") and not Motor.SETZT.has(k) and (float(t.mods[k]) < 0.4 or float(t.mods[k]) > 4.0): bad.append("%s: %s = %s" % [t.id, k, t.mods[k]])
		if t.has("klang"): for k in ["laut", "hell", "knall"]: if not t.klang.has(k): bad.append(t.id + ": Klang")
		if t.slot == "auspuff" and not str(t.get("klang", {}).get("basis", "")) in ["stock", "sport", "resonanz", "doppel"]: bad.append(t.id + ": Klangbasis")
	for bk: String in c.bikes:
		var m: Dictionary = c.bikes[bk]
		for k in ["name", "year", "price", "desc", "base", "stock", "colors", "daten", "plus", "minus"]: if not m.has(k): bad.append("%s ohne %s" % [bk, k])
		for k in ["motor", "ps", "nm", "vmax", "gaenge", "gewicht", "radstand", "reifen", "bauzeit"]: if not m.daten.has(k): bad.append("%s: Daten ohne %s" % [bk, k])
		for k in ["lack", "lack2", "felge", "sitz"]: if not Color.html_is_valid(str(m.colors.get(k, ""))): bad.append("%s: Farbe %s" % [bk, k])
		for k: String in m.base: if not Motor.DEF.has(k) and not (bk == "rocks" and Vierrad.GRUND.has(k)): bad.append("%s: Wert %s" % [bk, k])
		for s: String in slots:
			var t: Dictionary = nach_id.get(m.stock.get(s, ""), {})
			if not m.stock.has(s) and im_slot(s, bk).is_empty() and (NEUE.has(bk) or s in ["drossel", "akku", "kettenrad", "variomatik", "gewichte", "gegenfeder", "riemen", "kuehlung", "motordeckel", "schwinge", "faltenbalg", "armaturen", "tankdeckel", "seitendeckel", "staender", "endtopf", "controller", "motor", "ladegeraet"]): continue                 # so ein Teil hat dieses Moped nicht
			if s == "membran" and t.is_empty(): continue            # ab Werk ohne Membran (Star, Habicht, S50)
			if t.is_empty() and not m.stock.has(s) and (bk == "rocks" or im_slot(s, bk).is_empty() and not im_slot(s, "rocks").is_empty()): continue          # Plaetze, die es nur am Auto gibt, und umgekehrt
			if t.is_empty() or t.slot != s or not passt(t, bk): bad.append("%s/%s Serie falsch" % [bk, s])
			elif float(t.price) > 0.0 or int(t.level) != 0 or not (t.needs as Array).is_empty(): bad.append("%s/%s Serie kostet oder braucht etwas" % [bk, s])
			if not NEUE.has(bk) and im_slot(s, bk).size() < 2 and s not in ["buegel", "verkleidung", "kotfluegel", "membran"]: bad.append("%s/%s keine Auswahl" % [bk, s])
		for s: String in m.stock: if not slots.has(s): bad.append("%s: Serie in unbekanntem Slot %s" % [bk, s])
	# Ein Teil fuer 0 € ist entweder irgendwo Serie oder ein "ohne"
	for t: Dictionary in alle: if float(t.price) == 0.0 and not t.visual == "ohne" and not t.has("groesse_von") and not c.bikes.values().any(func(m): return m.stock.get(t.slot) == t.id): bad.append(t.id + ": geschenkt")
	for t: Dictionary in alle: if float(t.price) == 0.0 and t.visual != "ohne" and not (t.fits as Array).all(func(f): return c.bikes[f].stock.get(t.slot) == t.id or int(t.level) == 0): bad.append(t.id + ": gratis, aber nicht Serie")
	ok("Aufbau der Datei", bad.is_empty(), "%s" % [bad.slice(0, 12)])
	ok("Umfang", alle.size() >= 200 and slots.size() >= 38 and c.bikes.size() == SERIE.size() + NEUE.size() + 1, "%d Teile, %d Slots in %d Gruppen, %d Mopeds" % [alle.size(), slots.size(), gruppen.size(), c.bikes.size()])
	var sicht := {}; for s: Dictionary in c.slots: if s.sichtbar: sicht[s.id] = 1
	ok("Sichtbare Teile", alle.filter(func(t): return sicht.has(t.slot)).size() >= 120, "%d" % alle.filter(func(t): return sicht.has(t.slot)).size())
	var preise: Array = SERIE.keys().map(func(k): return float(c.bikes[k].price)); preise.sort(); var steigt := preises_ok(preise)
	ok("Moped-Preise gestaffelt", steigt and preise[0] == 0.0, "%s" % [preise])
	var tun: Array = c.tuning; var tb := []
	for t: Dictionary in tun:
		for k in ["id", "name", "desc", "min", "max", "step", "default", "unit", "links", "rechts", "group", "risiko"]: if not t.has(k): tb.append(str(t.get("id")) + " ohne " + k)
		if not Motor.SETUP.has(t.id): tb.append(t.id + " unbekannt"); continue
		var g: Array = Motor.SETUP[t.id]; if absf(g[0] - t.min) + absf(g[1] - t.max) + absf(g[2] - t.default) > 1e-6: tb.append("%s: Grenzen anders als im Motor" % t.id)
	ok("Feineinstellung", tb.is_empty() and tun.size() == Motor.SETUP.size(), "%d Regler %s" % [tun.size(), tb])
func preises_ok(p: Array) -> bool:
	for i in range(1, p.size()): if p[i] <= p[i - 1]: return false
	return true

func p_texte() -> void:
	var bad := []; var namen := {}; var texte := {}; var alles := []
	for t: Dictionary in alle: alles.append([t.id, t.name, t.desc])
	for s: Dictionary in game.catalog.slots: alles.append(["slot " + s.id, s.name, s.desc])
	for bk in game.catalog.bikes: alles.append([bk, game.catalog.bikes[bk].name, game.catalog.bikes[bk].desc])
	for t: Dictionary in game.catalog.tuning: alles.append(["regler " + t.id, t.name, t.desc])
	var falsch := RegEx.create_from_string("(?i)\\b(fuer|ueber|koennen|groesser|zuendung|kruemmer|daempfer|naechste|waehrend|TODO|FIXME|lorem)|\\bSie haben\\b|\\bIhr Moped\\b|  ")
	for a: Array in alles:
		var d: String = a[2]
		if d.length() < 5 or d.length() > 190: bad.append("%s: Laenge %d" % [a[0], d.length()])
		if not d.right(1) in [".", "!", "?"]: bad.append(a[0] + ": Satzende")
		if falsch.search(d) or falsch.search(a[1]): bad.append(a[0] + ": Schreibweise")
		if texte.has(d) and not nach_id.get(a[0], {}).has("groesse_von"): bad.append("%s = %s" % [a[0], texte[d]])
		texte[d] = a[0]
		for satz in d.split(". "): if satz.split(" ").size() > 22: bad.append(a[0] + ": Satz zu lang")
	for t: Dictionary in alle:                                         # gleicher Name nur, wenn nie beide zur Auswahl stehen
		for u: Dictionary in namen.get(t.name, []): if (t.fits as Array).any(func(f): return f in u.fits): bad.append("Name doppelt: " + t.name)
		if not namen.has(t.name): namen[t.name] = []
		namen[t.name].append(t)
		if str(t.name).length() > 34: bad.append(t.id + ": Name zu lang")
	ok("Texte", bad.is_empty(), "%d Beschreibungen %s" % [alles.size(), bad.slice(0, 12)])

func p_voraussetzung() -> void:
	var bad := []; var tief := 0
	for bk in mopeds:
		for t: Dictionary in alle:
			if not passt(t, bk): continue
			for n: String in t.needs:
				if not nach_id.has(n): bad.append(t.id + " -> " + n); continue
				var q: Dictionary = nach_id[n]
				if q.slot == t.slot and int(q.level) >= int(t.level): bad.append("%s braucht gleichwertiges %s" % [t.id, n])
				if im_slot(q.slot, bk).filter(func(x): return int(x.level) >= int(q.level)).is_empty(): bad.append("%s: %s fuer %s nicht erfuellbar" % [bk, n, t.id])
			# so kaufen, wie der Laden es vorschlaegt, bis nichts mehr fehlt
			var c: Dictionary = game.stock_config(bk); var stapel := [t.id]; var schritte := 0
			while not stapel.is_empty() and schritte < 40:
				schritte += 1; var id: String = stapel.back(); var f: Variant = Motor.missing(c, id); var fehlt: Array = f if f is Array else []
				if fehlt.is_empty(): c.parts[nach_id[id].slot] = id; stapel.pop_back(); continue
				for x: Variant in fehlt: var xid: String = x if x is String else x.id; if not passt(nach_id[xid], bk): bad.append("%s: Vorschlag %s passt nicht (%s)" % [bk, xid, t.id])
				var naechstes: Variant = fehlt[0]; stapel.append(naechstes if naechstes is String else naechstes.id)
			tief = maxi(tief, schritte)
			if schritte >= 40: bad.append("%s: Kreis bei %s" % [bk, t.id])
			elif not (Motor.missing(c, t.id) as Array).is_empty(): bad.append("%s: %s am Ende nicht einbaubar" % [bk, t.id])
	ok("Voraussetzungen erfuellbar, keine Kreise", bad.is_empty(), "laengste Kette %d Kaeufe %s" % [tief, bad.slice(0, 10)])

# --- Werte ---------------------------------------------------------------------------------------------------------------------
## Beta und E Ride: jedes Teil bringt etwas, keins ist billiger und rundum besser, und alles bleibt glaubwuerdig
func p_neue() -> void:
	for bk: String in NEUE:
		var bauten: Array = NEUE[bk].map(func(l): return bau(bk, l)); var leer := []; var dom := []; var ps := 0.0; var v := 0.0; var merk := func(c: Dictionary) -> Dictionary: var m := merkmale(c); var p := Motor.params(c); m["=akku"] = float(p.akku_wh); m["=laden"] = float(p.lade_x); m["=stil"] = float(p.stil); return m
		for s: Dictionary in game.catalog.slots:
			if s.id in LOOK or im_slot(s.id, bk).size() < 2: continue
			var m := {}; for t: Dictionary in im_slot(s.id, bk): m[t.id] = bauten.map(func(c): return merk.call(mit(c, t.id)))
			var basis: String = game.catalog.bikes[bk].stock[s.id]
			for t: Dictionary in im_slot(s.id, bk):
				if t.id != basis and not t.visual == "ohne" and not range(bauten.size()).any(func(i): return besser(m[t.id][i], m[basis][i])[0] > 0): leer.append(t.id)
				for u: Dictionary in im_slot(s.id, bk):
					if float(t.price) >= float(u.price): continue
					if range(bauten.size()).all(func(i): var r := besser(m[t.id][i], m[u.id][i]); return r[1] == 0): dom.append("%s (%d) schlaegt %s (%d)" % [t.id, t.price, u.id, u.price])
		for c: Dictionary in bauten: var x := Dyno.stats(c); ps = maxf(ps, x.ps); v = maxf(v, x.vmax)
		ok(bk + ": jedes Teil bringt etwas", leer.is_empty(), "%s" % [leer]); ok(bk + ": keins billiger und rundum besser", dom.is_empty(), "%s" % [dom])
		var st := Dyno.stats(game.stock_config(bk)); var d: Dictionary = game.catalog.bikes[bk].daten
		ok(bk + ": Serie wie im Prospekt", absf(st.ps - float(d.ps)) < 0.4 and absf(st.vmax - float(d.vmax)) < 3.0 and absf(st.gewicht - float(d.gewicht)) < 1.5, "%.1f PS, %d km/h, %.1f kg" % [st.ps, st.vmax, st.gewicht])
		ok(bk + ": Grenzen", ps < NEUE_GRENZE[bk][0] and v < NEUE_GRENZE[bk][1], "hoechstens %.1f PS, %d km/h" % [ps, v])
func p_serie() -> void:
	for bk in mopeds:
		var s := Dyno.stats(game.stock_config(bk)); var e: Array = SERIE[bk]; var d: Dictionary = game.catalog.bikes[bk].daten
		ok(bk, absf(s.ps - e[0]) < 0.35 and absf(s.n_ps - e[1]) < 650 and s.vmax >= 56 and s.vmax <= 66 and absf(s.gewicht - float(d.gewicht)) < 1.5 and s.passung > 0.8,
			"%.1f PS @%d (echt %.1f @%d), %.1f Nm, Vmax %d, %.1f kg, 0-50 %.1f s, Passung %.2f, Hitze %.2f" % [s.ps, s.n_ps, e[0], e[1], s.nm, s.vmax, s.gewicht, s.t50, s.passung, s.hitze])

## Teile, die nur an bestimmten Zylindern etwas tun (Membran), werden an so einem Zylinder beurteilt
func _mit_nur(c: Dictionary, t: Dictionary) -> Dictionary:
	for z: String in t.get("nur_an", []): if nach_id.has(z) and passt(nach_id[z], c.bike): return mit(c, z)
	return c

## Jedes Teil, das Geld kostet, muss gegenueber der Serie in mindestens einem Aufbau etwas verbessern
func p_nutzen() -> void:
	var bad := []; var teuer := []; var einseitig := 0
	for bk in mopeds:
		var bauten := [game.stock_config(bk), bau(bk, HALB[gruppe(bk)]), bau(bk, voll(bk))]
		for s: Dictionary in game.catalog.slots:
			if s.id in LOOK or not game.catalog.bikes[bk].stock.has(s.id): continue                # drossel, akku, kettenrad gibt es nur an E Ride und Beta
			var basis: String = game.catalog.bikes[bk].stock[s.id]; var ref := bauten.map(func(c): return merkmale(mit(c, basis)))
			for t: Dictionary in im_slot(s.id, bk):
				if t.id == basis: continue
				var g := []; var nachteil := false
				for i in 3: var r := besser(merkmale(mit(_mit_nur(bauten[i], t), t.id)), ref[i] if not t.has("nur_an") else merkmale(mit(_mit_nur(bauten[i], t), basis))); g.append_array(r[2]); nachteil = nachteil or r[1] > 0
				if g.is_empty(): bad.append("%s/%s" % [bk, t.id])
				if not nachteil: einseitig += 1
	ok("Jedes Teil bringt etwas", bad.is_empty(), "%s   (ohne jeden Nachteil: %d)" % [bad, einseitig])

## Kein Teil darf rundum besser UND billiger sein als ein anderes im selben Slot
func p_dominanz() -> void:
	var bad := {}
	for bk in mopeds:
		var bauten := [game.stock_config(bk), bau(bk, HALB[gruppe(bk)]), bau(bk, voll(bk))]
		for s: Dictionary in game.catalog.slots:
			if s.id in LOOK: continue
			var l := im_slot(s.id, bk); var m := {}
			var an: Array = l.filter(func(q: Dictionary) -> bool: return q.has("nur_an")); var wo: Array = bauten if an.is_empty() else bauten.map(func(c: Dictionary) -> Dictionary: return _mit_nur(c, an[0]))
			for t: Dictionary in l: m[t.id] = wo.map(func(c): return merkmale(mit(c, t.id)))
			for a: Dictionary in l:
				for c: Dictionary in l:
					if a.id == c.id or float(a.price) >= float(c.price): continue
					var g := 0; var schlecht := 0
					for i in 3: var r := besser(m[a.id][i], m[c.id][i]); g += r[0]; schlecht += r[1]
					if schlecht == 0: var k := "%s (%d €) schlaegt %s (%d €)" % [a.id, a.price, c.id, c.price]; bad[k] = bad.get(k, "") + bk + " "
	for k in bad: print("      ", k, ": ", bad[k])
	ok("Kein Teil ist billiger und rundum besser", bad.is_empty(), "%d Faelle" % bad.size())

## Ist der Kauf sinnvoll? Nein, wenn die Abstimmungs-Tipps danach warnen (z. B. 40er Kruemmer am 50er) oder ein laengeres Ritzel kommt, obwohl der Motor nicht ausdreht
func sinnvoll(c: Dictionary, t: Dictionary) -> bool:
	var p := Motor.params(c)
	if t.slot == "ritzel" and int(t.mods.ritzel) > int(p.ritzel):
		var m := Motor.new(); m.setup(c, p); return Dyno.vmax(p) / float(p.rad_h) * float(p.gaenge.back()) * float(p.end) * 9.5493 * float(p.ritzel) / float(t.mods.ritzel) > m.n_peak * 0.99
	var warnt := func(x: Dictionary) -> int: return Motor.hinweise(Motor.params(x)).filter(func(h): return h.art != "ok").size()
	return warnt.call(mit(c, t.id)) <= warnt.call(c) and float(Motor.params(mit(c, t.id)).passung) > float(p.passung) + (0.01 if t.slot == "kruemmer" else -0.005)      # ein Kruemmer soll besser passen als der alte

## Zufaellige Karrieren: Jeder erlaubte und sinnvolle Kauf muss sich lohnen, und mit Verstand geht die Leistung bis oben
func p_kaufreihenfolge() -> void:
	var leer := {}; var kaeufe := 0; var unsinn := 0
	for bk in mopeds:
		for lauf in 14:
			var c: Dictionary = game.stock_config(bk); var m := merkmale(c)
			for schritt in 60:
				var l := teile.filter(func(t): return passt(t, bk) and t.slot not in LOOK and int(t.level) > int(nach_id[c.parts[t.slot]].level) and einbaubar(c, t.id))
				if l.is_empty(): break
				var t: Dictionary = l[rng.randi() % l.size()]
				if not sinnvoll(c, t): unsinn += 1; continue
				c = mit(c, t.id); var neu := merkmale(c); kaeufe += 1
				if besser(neu, m)[0] == 0: leer["%s:%s" % [bk, t.id]] = int(leer.get("%s:%s" % [bk, t.id], 0)) + 1
				m = neu
	ok("Zufaellige Kaufreihenfolgen: jeder Kauf bringt etwas", leer.is_empty(), "%d Kaeufe, %d unpassende uebersprungen, leer: %s" % [kaeufe, unsinn, leer])
	for bk in mopeds:                                                   # Karriere mit Verstand: immer das Teil mit dem meisten Schub je Euro
		var c: Dictionary = game.stock_config(bk); var geld := 0.0; var ps: float = Dyno.stats(c).ps; var weg := []; var klein := 9.0
		for schritt in 60:
			var best := {}; var wert := 0.0; var best_ps := ps
			for t: Dictionary in teile:
				if not t.slot in KAUF or not passt(t, bk) or int(t.level) <= int(nach_id[c.parts[t.slot]].level) or not einbaubar(c, t.id): continue
				var x := _ps(mit(c, t.id)); var w := (x - ps) / sqrt(maxf(float(t.price), 5.0))
				if x > ps + 0.02 and w > wert: wert = w; best = t; best_ps = x
			if best.is_empty():                                           # Zwischenschritt: ein Teil, das nur den Weg frei macht (Welle, Kupplung, Zuendung)
				for t: Dictionary in teile:
					if t.slot in ["kurbelwelle", "zuendung", "kupplung", "gehaeuse", "zylinder", "kruemmer"] and passt(t, bk) and int(t.level) > int(nach_id[c.parts[t.slot]].level) and einbaubar(c, t.id) and _ps(mit(c, t.id)) > ps * 0.82: best = t; best_ps = _ps(mit(c, t.id)); break
			if best.is_empty(): break
			c = mit(c, best.id); geld += float(best.price); klein = minf(klein, best_ps - ps); ps = best_ps; weg.append("%s %.1f" % [best.id, ps])
		var ziel: float = {neu = 26.0, alt = 14.0}[gruppe(bk)] * (0.9 if bk == "star" else 1.0)
		ok("Karriere " + bk, ps > ziel and geld < 40000 and weg.size() >= 12, "%d Kaeufe fuer %d € -> %.1f PS" % [weg.size(), geld, ps])
		if args.has("liste"): print("      ", " > ".join(weg))
func _ps(c: Dictionary) -> float:
	var p := Motor.params(c); var best := 0.0; var n := 3000.0
	while n <= float(p.n_max): best = maxf(best, minf(Motor.full(p, n), float(p.kupplung_nm)) * n * 0.000142380); n += 250.0
	return best

## Bester denkbarer Aufbau je Moped (Slot fuer Slot, bis nichts mehr besser wird) bleibt in glaubwuerdigen Grenzen und wird nie zu heiss
func p_grenzen() -> void:
	for bk in mopeds:
		var r := []
		for turbo in [false, true]:
			var c := {}; var ps := 0.0
			for start: Array in [voll(bk), voll(bk) + ["zyl_125gp", "aus_gp", "krm_ti40"], HALB[gruppe(bk)]]:
				var d: Dictionary = bau(bk, start); if turbo: d.parts.extra = "ext_turbo2"
				for runde in 3:
					for s: String in KAUF:
						if not d.parts.has(s): continue                   # Membran gibt es nur an einem Membranzylinder, sie kommt mit ihm
						var bestid: String = d.parts[s]; var bw := _ps(d)
						for t: Dictionary in im_slot(s, bk): var w := _ps(mit(d, t.id)); if w > bw + 0.01: bw = w; bestid = t.id
						d.parts[s] = bestid
				if _ps(d) > ps: ps = _ps(d); c = d
			ps = _ps(c); var h := Motor.heat(Motor.params(c)); var vm := 0.0
			for t: Dictionary in im_slot("ritzel", bk): vm = maxf(vm, Dyno.vmax(Motor.params(mit(c, t.id))) * 3.6)
			r.append([ps, vm, h, c.parts.duplicate()])
		var g: Array = GRENZE[bk]
		ok(bk, r[0][0] <= g[0] and r[1][0] <= g[1] and r[0][1] <= g[2] and r[0][0] > g[0] * 0.6 and maxf(r[0][2], r[1][2]) < 0.95, "%.1f PS, %d km/h, Hitze %.2f · mit Turbo %.1f PS, %d km/h, Hitze %.2f" % [r[0][0], r[0][1], r[0][2], r[1][0], r[1][1], r[1][2]])
		if args.has("liste"): print("      ", KAUF.map(func(s): return r[0][3][s]))
	var heiss := 0.0; var wer := ""                                      # beliebige Mischungen ohne Verstellen: nie klemmen
	for i in 1500:
		var bk: String = mopeds[rng.randi() % mopeds.size()]; var c: Dictionary = game.stock_config(bk)
		for s: Dictionary in game.catalog.slots: if rng.randf() < 0.6: var l := im_slot(s.id, bk); if l.size() > 0: c.parts[s.id] = l[rng.randi() % l.size()].id
		var h := Motor.heat(Motor.params(c)); if h > heiss: heiss = h; wer = "%s %s" % [bk, c.parts.extra]
	ok("Ohne Verstellen klemmt nichts", heiss < 0.95, "heissester von 1500 Zufallsbauten: %.2f (%s)" % [heiss, wer])

func p_kombinationen() -> void:
	var n := 0; var bad := []; var hoch := 0.0; var m := Motor.new()
	for bk in mopeds:
		var basen := [game.stock_config(bk), bau(bk, voll(bk))]; var schritt := 1 if bk == "s51" else 3
		for z: Dictionary in im_slot("zylinder", bk):
			for a: Dictionary in im_slot("auspuff", bk):
				for k: Dictionary in im_slot("kruemmer", bk):
					for v: Dictionary in im_slot("vergaser", bk):
						n += 1; if n % schritt: continue
						var c: Dictionary = basen[n % 2]; c.parts.zylinder = z.id; c.parts.auspuff = a.id; c.parts.kruemmer = k.id; c.parts.vergaser = v.id
						var p := Motor.params(c); var best := 0.0
						for i in range(1, 15): var t := Motor.net(p, i * 1000.0); if not is_finite(t): bad.append([z.id, a.id, k.id, v.id]); break
						else: best = maxf(best, t * i * 0.14238)
						hoch = maxf(hoch, best)
						if best < 1.5 or best > 90.0 or not is_finite(float(p.passung)) or float(p.passung) < 0.0 or float(p.passung) > 1.0: bad.append([bk, z.id, a.id, k.id, v.id, snappedf(best, 0.1)])
						if n % 97 == 0:                                       # Stichprobe laeuft wirklich: anfahren, schalten, Turbo dazu
							m.setup(c, p); m.gear = 1; m.running = true; var w := 0.0
							for i in 240: m.control(1.0 / 120.0, 1.0, 0.0, w, false, false); for j in 4: w += (m.step(1.0 / 480.0, w, 0.0, 13.0)) / 13.0 / 480.0
							if not is_finite(w) or w < 1.0: bad.append(["faehrt nicht", bk, z.id, a.id, k.id, v.id, w])
	ok("zylinder x auspuff x kruemmer x vergaser", bad.is_empty(), "%d Kombinationen, hoechstens %.1f PS %s" % [n, hoch, bad.slice(0, 6)])

## Kruemmer wirken mit Zylinder und Auspuff zusammen: laenger = frueher, passend = Bonus, falsch = Loch
func p_kruemmer() -> void:
	var c := bau("s51", ["zyl_70r", "ver_24", "luf_sport", "aus_reso2", "zue_vape", "kol_einring", "kup_5", "kw_voll", "geh_ueber"]); var o := {}
	for k: Dictionary in im_slot("kruemmer", "s51"): var s := Dyno.stats(mit(c, k.id)); o[k.id] = s; print("      %-11s %5.1f PS @%5d  Band %5d  Passung %.2f" % [k.id, s.ps, s.n_ps, Motor.params(mit(c, k.id)).res_da, s.passung])
	ok("passender Kruemmer bringt viel", o.krm_36.ps > o.krm_stock.ps * 1.2 and o.krm_ti34.ps > o.krm_stock.ps * 1.2, "36er %.1f gegen Serie %.1f PS" % [o.krm_36.ps, o.krm_stock.ps])
	ok("laenger schiebt das Band nach unten", o.krm_36l.n_ps < o.krm_36.n_ps, "%d statt %d" % [o.krm_36l.n_ps, o.krm_36.n_ps])
	var k50 := bau("s51", ["zyl_50s", "ver_19", "aus_sport"]); var duenn := merkmale(mit(k50, "krm_28k")); var dick := merkmale(mit(k50, "krm_ti40"))
	ok("zu dick am 50er = weniger Zug", dick["=unten"] < duenn["=unten"] * 0.97 and dick["=ps"] < duenn["=ps"], "unten %.1f gegen %.1f, oben %.1f gegen %.1f PS" % [dick["=unten"], duenn["=unten"], dick["=ps"], duenn["=ps"]])
	var loch := func(cfg: Dictionary) -> float:                          # tiefste Stelle vor der Spitze gegen die Spitze
		var p := Motor.params(cfg); var t := 1e9; var h := 0.0; for i in range(35, int(float(p.res_da) / 100.0)): var x := Motor.net(p, i * 100.0); h = maxf(h, x); t = minf(t, x)
		return t / h
	var gut: float = loch.call(mit(c, "krm_36")); var schlecht: float = loch.call(mit(mit(c, "krm_stock"), "zyl_63")); ok("falsche Paarung reisst ein Loch", gut > 0.3 and float(Motor.params(mit(mit(c, "krm_stock"), "zyl_63")).res_tief) > float(Motor.params(mit(c, "krm_36")).res_tief) * 1.4, "Tiefe %.2f gegen %.2f (Kurve %.2f / %.2f)" % [Motor.params(mit(mit(c, "krm_stock"), "zyl_63")).res_tief, Motor.params(mit(c, "krm_36")).res_tief, schlecht, gut])
	var sieger := {}                                                     # verschiedene Zylinder wollen verschiedene Kruemmer
	for z in ["zyl_stock", "zyl_63", "zyl_70", "zyl_70r", "zyl_90", "zyl_110", "zyl_125", "zyl_125gp"]:
		var bw := 0.0; var bi := ""; var a := {zyl_stock = "aus_stock", zyl_63 = "aus_dreh", zyl_70 = "aus_reso", zyl_70r = "aus_reso2", zyl_90 = "aus_reso2", zyl_110 = "aus_titan", zyl_125 = "aus_doppel", zyl_125gp = "aus_gp"}
		var bc := mit(mit(bau("s51", VOLL.neu), z), a[z]); for k: Dictionary in im_slot("kruemmer", "s51"): var w := _ps(mit(bc, k.id)); if w > bw: bw = w; bi = k.id
		sieger[z] = bi
	var arten := {}; for z in sieger: arten[sieger[z]] = 1
	ok("jeder Zylinder will seinen Kruemmer", arten.size() >= 4, "%s" % sieger)

func p_regler() -> void:
	var st := Motor.params(game.stock_config("s51")); var bad := []
	for quatsch: Variant in [{duese = 99}, {duese = NAN}, {duese = "viel"}, {foo = 3}, {druck_v = -5.0, feder_h = INF}, null, 7, {zuendung = null}]:
		var c: Dictionary = game.stock_config("s51"); c.setup = quatsch; var p := Motor.params(c)
		for k in p: if p[k] is float and not is_finite(p[k]): bad.append([quatsch, k])
		if float(p.s_duese) > 3.0 or float(p.s_druck_v) < 1.0: bad.append(quatsch)
	ok("Unsinn wird abgefangen", bad.is_empty(), str(bad))
	var w := func(bk: String, ids: Array, s: Dictionary) -> Dictionary: var c := bau(bk, ids); c.setup = s; return Dyno.stats(c)
	var a: Dictionary = w.call("s51", HALB.neu, {}); var mager: Dictionary = w.call("s51", HALB.neu, {duese = -2}); var fett: Dictionary = w.call("s51", HALB.neu, {duese = 3}); var zu: Dictionary = w.call("s51", HALB.neu, {duese = -3})
	ok("mager bringt Leistung und Hitze", mager.ps > a.ps * 1.01 and mager.ps < a.ps * 1.08 and mager.hitze > a.hitze + 0.2 and mager.hitze < 1.0 and zu.hitze > 1.0 and fett.hitze < a.hitze and fett.ps < a.ps, "fett %.1f PS/%.2f · normal %.1f/%.2f · mager %.1f/%.2f · zu mager %.1f/%.2f" % [fett.ps, fett.hitze, a.ps, a.hitze, mager.ps, mager.hitze, zu.ps, zu.hitze])
	var serie: Dictionary = w.call("s51", [], {duese = -3}); var ernst: Dictionary = w.call("s51", VOLL.neu, {duese = -3, zuendung = 3}); ok("zahmer Motor verzeiht mehr", serie.hitze < 1.0 and ernst.hitze > 1.0, "Serie ganz mager %.2f, Rennmotor mager + frueh %.2f" % [serie.hitze, ernst.hitze])
	var fr := bau("s51", HALB.neu); fr.setup = {zuendung = 4}; var sp := bau("s51", HALB.neu); sp.setup = {zuendung = -4}; var mf := merkmale(fr); var ms := merkmale(sp)
	ok("Zuendzeitpunkt: frueh = unten, spaet = oben", mf["=unten"] > ms["=unten"] * 1.05 and Motor.net(Motor.params(sp), 9500) > Motor.net(Motor.params(fr), 9500), "unten %.1f gegen %.1f Nm-Summe" % [mf["=unten"], ms["=unten"]])
	var weich := bau("s51", []); weich.setup = {druck_v = 1.2, druck_h = 1.5}; var hart := bau("s51", []); hart.setup = {druck_v = 2.4, druck_h = 2.8}; var pw := Motor.params(weich); var ph := Motor.params(hart)
	ok("Reifendruck", pw.haft_h > 1.01 and ph.haft_h < 0.985 and pw.haft_off_h > ph.haft_off_h * 1.1 and Dyno.vmax(ph) > Dyno.vmax(pw) and Dyno.vmax(ph) < Dyno.vmax(pw) * 1.06, "Haftung %.3f gegen %.3f, Vmax %.1f gegen %.1f" % [pw.haft_h, ph.haft_h, Dyno.vmax(pw) * 3.6, Dyno.vmax(ph) * 3.6])
	var fv := []; for x in [-5, 0, 5]: var c := bau("s51", []); c.setup = {feder_v = x, feder_h = x}; fahr(c); fv.append([b.wf.s0, b.wr.s0])
	ok("Federvorspannung aendert die Standhoehe", fv[0][0] > fv[2][0] + 0.008 and fv[0][1] > fv[2][1] + 0.008 and float(st.vor_v) > 0, "vorn %.0f/%.0f/%.0f mm, hinten %.0f/%.0f/%.0f mm eingefedert" % [fv[0][0] * 1000, fv[1][0] * 1000, fv[2][0] * 1000, fv[0][1] * 1000, fv[1][1] * 1000, fv[2][1] * 1000])
	var tipps := Dyno.hinweise(bau("s51", ["zyl_125", "kup_4"])); ok("Tipps in Klartext", tipps.size() >= 2 and tipps[0].text.length() > 20 and Dyno.hinweise(game.stock_config("s51"))[0].art == "ok", "%s" % [tipps.map(func(t): return t.text)])

func p_klang() -> void:
	var s := Motor.klang(game.stock_config("s51")); var c := bau("s51", ["aus_flammen", "luf_race", "krm_ti34"]); var k := Motor.klang(c)
	ok("Klang addiert sich", s.laut == 0.0 and s.basis == "stock" and k.laut > 8.0 and k.knall == 1.0 and k.basis == "doppel", "%s" % k)

## Hinweis, kein Fehler: fuer welche Teile fehlt im GLB noch das Bauteil? (Dann zeigt das Spiel die Serienform.)
func p_modelle() -> void:
	var sicht := {}; for s: Dictionary in game.catalog.slots: if s.sichtbar: sicht[s.id] = 1
	var satz := _knoten("res://assets/models/mopeds/teile.glb"); if satz.is_empty(): print("      Hinweis: Bausatz teile.glb gibt es noch nicht")
	for bk in mopeds:
		var da := _knoten("res://assets/models/mopeds/%s.glb" % bk)
		if da.is_empty(): print("      Hinweis: Modell fuer %s gibt es noch nicht" % bk); continue
		da.merge(satz)
		var fehlt := {}
		for t: Dictionary in teile:
			if not passt(t, bk) or not sicht.has(t.slot) or t.slot in ["design", "unterlicht"] or t.visual in ["ohne", "stock", ""]: continue
			var gesucht: String = t.slot + "__" + t.visual                    # auch mehrteilig (gabel__sport__l); schwarze/goldene Felgen sind nur Farbe
			if da.keys().any(func(x): return x == gesucht or x.begins_with(gesucht + "__")) or (t.slot == "felgen" and t.visual in ["schwarz", "gold"]): continue
			if not fehlt.has(t.slot): fehlt[t.slot] = {}
			fehlt[t.slot][t.visual] = 1
		print("      Hinweis %s: %s" % [bk, "alle Bauteile da" if fehlt.is_empty() else "ohne eigenes Bauteil: " + ", ".join(fehlt.keys().map(func(s): return "%s (%s)" % [s, ", ".join(fehlt[s].keys())]))])
	ok("Modell-Abgleich gelaufen", true)
func _knoten(pf: String) -> Dictionary:                               ## Knotennamen aus dem JSON-Teil eines GLB
	var o := {}; if not FileAccess.file_exists(pf): return o
	var f := FileAccess.open(pf, FileAccess.READ); f.seek(12); var n := f.get_32(); f.get_32(); var j: Variant = JSON.parse_string(f.get_buffer(n).get_string_from_utf8())
	if j is Dictionary: for x: Dictionary in j.get("nodes", []): o[str(x.get("name", "")).get_slice(".", 0)] = 1
	return o

# --- Fahren ----------------------------------------------------------------------------------------------------------------------
func _vmax(c: Dictionary, sek := 60.0, lehn := 0.0) -> Dictionary:
	fahr(c); await place(0, 3900); var d := {t50 = 0.0, vm = 0.0, x = 0.0}; b.drive = {gas = 1.0, hinten = lehn}
	await sim(sek, func(t):
		var v := kmh(); if v > 50.0 and d.t50 == 0.0: d.t50 = t
		d.vm = maxf(d.vm, v); d.x = maxf(d.x, absf(b.global_position.x)); return b.global_position.z < -3800 or b.st.crashed)
	return d

## Echte Werte: alle ueblichen Umbauten gegen die belegten Sollwerte (dev/echte_werte.gd). Zug gegen Gewicht im 1. Gang entscheidet, was vorn hochkommt
const Soll := preload("res://dev/echte_werte.gd")
func p_echt() -> void:
	for bk: String in (mopeds if args.has("moped") else Soll.SOLL.keys()):
		var bad := []; var zug := []; var letzter := 0.0
		for u: Array in Soll.SOLL[bk]:
			var c := bau(bk, u[1]); var s := Dyno.stats(c); var x: float = Dyno.hebt(c); letzter = x
			if absf(s.ps / u[2] - 1.0) > u[6] + 0.005: bad.append("%s: %.1f PS statt %.1f" % [u[0], s.ps, u[2]])
			if absf(s.nm / u[3] - 1.0) > 0.13: bad.append("%s: %.1f Nm statt %.1f" % [u[0], s.nm, u[3]])
			if (u[4][0] > 0 and s.vmax < u[4][0] * 0.92) or (u[4][1] > 0 and s.vmax > u[4][1] * 1.08): bad.append("%s: %d km/h statt %d bis %d" % [u[0], s.vmax, u[4][0], u[4][1]])
			if absf(x - u[5]) > 0.03: zug.append("%s: %.2f statt %.2f" % [u[0], x, u[5]])
		ok(bk + ": PS, Nm und Tempo wie in echt", bad.is_empty(), "%d Umbauten" % Soll.SOLL[bk].size() if bad.is_empty() else ", ".join(bad))
		ok(bk + ": Zug gegen Gewicht wie in der Tabelle", zug.is_empty(), "staerkster %.2f" % letzter if zug.is_empty() else ", ".join(zug))
		var d: Dictionary = game.catalog.bikes[bk].daten; var se := Dyno.stats(game.stock_config(bk)); ok(bk + ": Haendler zeigt dasselbe wie der Pruefstand", absf(se.gewicht - d.gewicht) < 0.6 and absf(se.ps / d.ps - 1.0) < 0.08 and absf(se.nm / d.nm - 1.0) < 0.08 and absf(se.vmax - d.vmax) < 5.0, "%.1f kg, %.1f PS, %.1f Nm, %d km/h" % [se.gewicht, se.ps, se.nm, se.vmax])
## Probe aufs Gewicht: ein Fahrzeug mit den Werten einer 125er mit 144 kg und 15 PS, nur hier im Test. Doppelt so viel PS wie ein 60er, trotzdem hebt Gas sie nie
const SCHWER := {ccm = 125, verd = 11.7, prim = 2.966, gaenge = [2.833, 1.875, 1.444, 1.208, 1.056, 0.962], ritzel = 16, kranz = 56, eta = 0.89, n_zuend = 10800, n_welle = 11200, kupplung_nm = 24, nm_welle = 24, kette_nm = 1500, carb = 28, kr_d = 32, aus_d = 32, res_gain = 0.0, schwung = 0.005, masse = 144, radstand = 1.33, rad_v = 0.293, rad_h = 0.3, sp_hoehe = 0.49, sp_hinten = 0.665, fahrer_hoehe = 1.0, fahrer_hinten = 0.565, cda = 0.45, lenkkopf = 23.8, bmep = 11.96, n_port = 12550, port_lo = 0.55, port_hi = 0.23}
func p_ninja() -> void:
	var bike: Dictionary = game.catalog.bikes.s51; var alt := [bike.base, bike.stock]; bike.base = SCHWER; bike.stock = {}; var c := {bike = "s51", parts = {}}; var s := Dyno.stats(c); var x: Array = Dyno._hebt(Motor.params(c))
	ok("125er mit 144 kg: Werte", absf(s.ps - 15.0) < 1.2 and absf(s.nm - 11.7) < 1.0 and absf(s.vmax - 111.0) < 9.0, "%.1f PS, %.1f Nm, %d km/h" % [s.ps, s.nm, s.vmax]); ok("Zug reicht nicht fuer das Gewicht", x[0] > 0.42 and x[0] < 0.51 and x[1] < 0.8 and Dyno.wheelie_stufe(c) == 0, "%.2f, zurueckgelehnt %.2f" % x)
	var w := []; var luft := 0.0                                         # beim Einkuppeln wird das Vorderrad kurz ganz leicht, das ist noch kein Wheelie
	for v in [0, 12, 25, 40]:
		fahr(c); await place(0, 0); if v > 0: launch(v / 3.6)
		var o := [0.0, 0.0]; await sim(4.0, func(t): b.drive = {gas = 1.0 if t > 0.2 else 0.0}; o[0] = maxf(o[0], 0.0 if b.st.contact_f else deg(b.st.pitch)); o[1] += 0.0 if b.st.contact_f else 1.0 / HZ; return b.st.crashed); w.append(snappedf(o[0], 0.1)); luft = maxf(luft, o[1])
	bike.base = alt[0]; bike.stock = alt[1]; ok("125er mit 144 kg: hebt mit Gas nie", w.max() < 6.0 and luft < 0.15 and not b.st.crashed, "%s Grad, laengstens %.2f s in der Luft" % [w, luft])

## Gefahren wie angezeigt: 0 auf 50 aus dem Stand mit Vollgas, vom Serienmoped bis 20 PS
func p_antritt() -> void:
	for bk: String in (mopeds if args.has("moped") else ["s51", "beta"]):
		var bad := []; var info := []
		for u: Array in Soll.SOLL[bk]:
			var s := Dyno.stats(bau(bk, u[1])); if s.vmax < 58 or s.ps > 24.0: continue                       # knapp ueber 50 ist die Zeit bis 50 nur noch Zufall, ganz starke haben das Vorderrad in der Luft
			fahr(bau(bk, u[1])); await place(0, 3900); b.drive = {gas = 1.0}; var t := await sim(26.0, func(_t): return kmh() >= 50.0 or b.st.crashed)
			info.append("%.1f/%.1f" % [t, s.t50]); if absf(t - s.t50) > maxf(0.6, s.t50 * 0.1): bad.append("%s: gefahren %.1f s, angezeigt %.1f s" % [u[0], t, s.t50])
		ok(bk + ": 0 auf 50 gefahren wie angezeigt", bad.is_empty() and not info.is_empty(), " ".join(info) if bad.is_empty() else ", ".join(bad))

## Wenig Gas (Gamepad) oder W im Takt: jeder Umbau kommt vom Fleck, und ein starker nicht schlechter als ein schwacher
func p_teilgas() -> void:
	for art: Array in [["40 % Gas", 0.4, 0.4, 12.0], ["50 % Gas", 0.5, 0.5, 20.0], ["W im Takt", 1.0, 0.0, 18.0]]:
		var v := []
		for i: int in [0, 4, 8, 11]:
			fahr(bau("s51", Soll.SOLL.s51[i][1])); await place(0, 3900); var m := [0.0]
			await sim(12.0, func(t): b.drive = {gas = art[1] if fmod(t, 0.5) < 0.25 else art[2]}; m[0] = maxf(m[0], kmh()); return b.st.crashed); v.append(snappedf(m[0], 1.0))
		ok("s51 mit %s" % art[0], v[0] >= art[3] and v[1] > v[0] and v[2] > v[1] * 0.9 and v[3] > v[1] * 0.9, "nach 12 s: Serie %d, 70 Sport %d, 90 Alu %d, 110 Reso %d km/h" % v)

func p_fahren() -> void:
	for bk in mopeds:
		var s := Dyno.stats(game.stock_config(bk)); var d := await _vmax(game.stock_config(bk), 62.0)
		ok(bk + ": Serie", absf(d.vm - s.vmax) < 5.0 and d.t50 > 6.0 and d.t50 < 24.0 and not b.st.crashed and d.x < 6.0, "Vmax %.0f km/h (gerechnet %d), 0-50 in %.1f s" % [d.vm, s.vmax, d.t50])
		var h := bau(bk, HALB[gruppe(bk)]); s = Dyno.stats(h); d = await _vmax(h, 45.0, -0.3)
		ok(bk + ": halb getunt", absf(d.vm - s.vmax) < 10.0 and d.t50 < 7.5 and not b.st.crashed, "%.1f PS, Vmax %.0f km/h (gerechnet %d), 0-50 in %.1f s" % [s.ps, d.vm, s.vmax, d.t50])
		var g := bau(bk, voll(bk)); s = Dyno.stats(g); d = await _vmax(g, 45.0, -0.6)
		ok(bk + ": voll", d.vm > s.vmax * 0.85 and d.t50 < 5.0 and not b.st.crashed, "%.1f PS, Vmax %.0f km/h (gerechnet %d), 0-50 in %.1f s" % [s.ps, d.vm, s.vmax, d.t50])
		for v: float in [30.0, 50.0]:
			fahr(game.stock_config(bk)); await place(0, 0); launch(v / 3.6); var o := {l = 0.0, r = 0.0, n = 0}
			await sim(3.2, func(t):
				b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.8, 0, 1), lenk = 1.0 if t > 0.3 else 0.0}; if t > 1.8: o.l += b.st.lean; o.r += -b._w.y; o.n += 1
				return b.st.crashed)
			var lean := deg(o.l / maxf(o.n, 1)); var rad: float = b._v.length() / maxf(o.r / maxf(o.n, 1), 0.01)
			# seit 26.12. lenkt er ruhig: voll eingeschlagen rund 34 Grad (scripts/bike/lenkung.gd), vorher bis 45. Darum ab 30 statt ab 34
			ok("%s: Kurve mit %d" % [bk, v], lean > 30 and lean < 52 and rad < v * v / 90.0 and not b.st.crashed, "Schraeglage %.0f°, Radius %.1f m" % [lean, rad])

func p_wheelie() -> void:
	for bk in mopeds:
		fahr(bau(bk, HALB[gruppe(bk)] + ["get_4k", "rit_14", "rit_r16"])); await place(0, 0); launch(20 / 3.6); var o := {t = 0.0, m = 0.0, d = 0.0}
		await sim(9.0, func(t):
			var bal: float = b.pitch_bal - b._w.dot(b._B.x) * 0.25; b.drive = {gas = 1.0 if t < 0.5 or bal > 0.05 else 0.0, kupplung = 1.0 if t < 0.5 else 0.0, bremse = 1.0 if bal < -0.10 and t > 0.6 else 0.0}      # balanciert mit W und S
			if b.st.wheelie: o.t += 1.0 / HZ; o.m = maxf(o.m, b.st.pitch); o.d += b._v.length() / HZ
			return b.st.crashed)
		ok(bk, o.t > 2.5 and not b.st.crashed, "%.1f s, %.0f m, hoechstens %.0f°" % [o.t, o.d, deg(o.m)])

## Die Mopeds muessen sich verschieden anfuehlen, nicht nur anders aussehen
func p_charakter() -> void:
	var w := {}; var l := {}; var st := {}; var br := {}
	for bk in mopeds:
		fahr(game.stock_config(bk)); await place(0, 0); launch(35 / 3.6); var o := {t = 0.0, s = 0.0}
		await sim(2.0, func(t):
			b.drive = {gas = 0.4, lenk = 1.0}; if deg(b.st.lean) > 30.0 and o.t == 0.0: o.t = t
			return o.t > 0.0)
		l[bk] = o.t
		fahr(bau(bk, HALB[gruppe(bk)])); await place(0, 0); launch(20 / 3.6)
		await sim(1.6, func(t): b.drive = {gas = 1.0, hinten = 1.0 if t > 0.25 else 0.0}; o.s = maxf(o.s, b.st.pitch); return b.st.crashed)
		st[bk] = deg(o.s)
		fahr(game.stock_config(bk)); await place(160, -20); launch(35 / 3.6); var a := {m = 0.0, y = 0.0, v = 0.0}
		await sim(9.0, func(_t):
			b.drive = {gas = clampf((35 / 3.6 - b._v.length()) * 0.8, 0, 1)}; if b.global_position.z < -40 and b.global_position.z > -80: a.m += pow((b._v.y - a.y) * HZ / 10.0, 2.0); a.v += 1.0
			a.y = b._v.y
			return b.st.crashed or b.global_position.z < -81)
		w[bk] = sqrt(a.m / maxf(a.v, 1.0)); br[bk] = Dyno.stats(game.stock_config(bk)).t50
		print("      %-9s Einlenken bis 30°: %.2f s   Wheelie-Winkel nach 1,6 s: %3.0f°   Stoesse auf Buckeln: %.2f g   0-50: %.1f s" % [bk, l[bk], st[bk], w[bk], br[bk]])
	var kante := {}
	for bk in mopeds:
		fahr(game.stock_config(bk)); await place(100, -28); launch(20 / 3.6); var o := {g = 0.0, v = []}
		await sim(5.0, func(_t):
			b.drive = {gas = 0.15}; o.v.append(-b._v.z); if o.v.size() > 3: o.v.pop_front(); o.g = maxf(o.g, (o.v[0] - o.v[-1]) * HZ / 2.0 / 9.81)
			return b.st.crashed or b.global_position.z < -46)
		kante[bk] = 99.0 if b.st.crashed else o.g
	print("      Bordstein 12 cm mit 20 km/h, haertester Schlag in g: ", ", ".join(kante.keys().map(func(k): return "%s %.1f" % [k, kante[k]])))
	var wiese := {}
	for bk in mopeds:
		fahr(game.stock_config(bk)); await place(370, -10); b.drive = {gas = 1.0}
		await sim(20.0, func(_t): return b.st.crashed or b.global_position.z < -250)
		wiese[bk] = -10.0 - b.global_position.z
	print("      Wiese, Strecke in 20 s aus dem Stand: ", ", ".join(wiese.keys().map(func(k): return "%s %.0f m" % [k, wiese[k]])))
	if mopeds.size() == 7:
		ok("Enduro ist auf der Wiese vorn (gleicher Motor wie die S51, 4 kg schwerer)", wiese.keys().all(func(k): return k == "s51e" or wiese[k] < wiese.s51e + 1.0), "%.0f m" % wiese.s51e)
		ok("SR50 schlaegt mit kleinen Raedern haerter an Kanten an", kante.values().all(func(v): return v < 5.0) and kante.sr50 > kante.s51 * 1.08, "%.2f gegen %.2f g" % [kante.sr50, kante.s51])
		ok("SR50 lenkt schneller ein als die Schwalbe", l.sr50 < l.schwalbe * 0.9, "%.2f gegen %.2f s" % [l.sr50, l.schwalbe])
		# Gleicher Motor, gleiche Uebersetzung, 2 kg und 1 cm Radstand Unterschied: nach den echten Werten steigen beide gleich gut
		var willig := {}
		for bk: String in ["s51", "schwalbe"]: willig[bk] = Dyno.hebt(bau(bk, HALB[gruppe(bk)]))
		ok("Schwalbe und S51 steigen fast gleich", absf(willig.schwalbe / willig.s51 - 1.0) < 0.05, "Zug gegen Gewicht %.2f gegen %.2f" % [willig.schwalbe, willig.s51])
		ok("Star ist unten der Schwaechste", br.star > br.s51 * 1.2, "%.1f gegen %.1f s" % [br.star, br.s51])
		ok("Schwalbe federt weicher als die Enduro", w.schwalbe < w.s51e * 0.75 and w.habicht < w.s51, "%.2f gegen %.2f g" % [w.schwalbe, w.s51e])

# --- Neue Teile -------------------------------------------------------------------------------------------------------------------
func p_turbo() -> void:
	var c := bau("s51", VOLL.neu + ["krm_ti40", "rit_18"]); var ohne := Dyno.stats(c); var t := mit(c, "ext_turbo2"); var ms := Dyno.stats(t)
	ok("Turbo bringt Leistung", ms.ps > ohne.ps * 1.15 and ms.ps < ohne.ps * 1.8, "%.1f -> %.1f PS" % [ohne.ps, ms.ps])
	fahr(t); await place(0, 3000); launch(80 / 3.6); b.drive = {gas = 0.0}; await sim(0.6, func(_t): return false); var v0: float = b.boost; b.drive = {gas = 1.0, hinten = -1.0}; var o := {t = 0.0, max = 0.0, zisch = 0.0}
	await sim(5.0, func(x):
		o.max = maxf(o.max, b.boost); if b.boost > 0.6 and o.t == 0.0: o.t = x
		return b.st.crashed)
	b.drive = {gas = 0.0}; await sim(0.5, func(_t): o.zisch = maxf(o.zisch, b.abblasen); return false)
	ok("Ladedruck kommt verzoegert und blaest ab", v0 < 0.15 and o.max > 0.8 and o.t > 0.35 and o.t < 4.0 and o.zisch > 0.5, "Start %.2f, nach %.2f s ueber 60 %%, hoechstens %.2f, Ventil %.2f" % [v0, o.t, o.max, o.zisch])

func p_klemmer() -> void:
	var c := bau("s51", HALB.neu); c.setup = {duese = -3, zuendung = 2}; events.clear(); game.settings.erase("pannen")
	fahr(c); await place(0, 3900); b.hitze = 0.6; b.drive = {gas = 1.0}; var o := {t = 0.0, warn = 0.0, aus = 0.0, v = 0.0, h = 0.0}
	await sim(300.0, func(t):                          # 0.2.2: echte Temperaturen (waerme.gd), warm gefahren, Klemmer nach gut einer Minute Vollgas statt nach 16 s
		o.h = maxf(o.h, b.hitze); if o.warn == 0.0 and events.any(func(e): return e[0] == "toast" and e[3] == "warn"): o.warn = t
		if b.klemmer > 0.0 and o.t == 0.0: o.t = t; o.v = kmh()
		if b.klemmer > 0.0: o.aus += 1.0 / HZ
		return o.t > 0.0 and b.klemmer <= 0.0 or b.st.crashed or b.global_position.z < -3800)
	ok("zu mager: Vorwarnung, dann Klemmer", o.t > 10.0 and o.warn > 0.0 and o.warn < o.t - 1.5 and not b.st.crashed, "gewarnt nach %.0f s, geklemmt nach %.0f s bei %.0f km/h, Hitze %.2f" % [o.warn, o.t, o.v, o.h])
	ok("kuehlt ab, danach laeuft er wieder", o.aus > 15.0 and o.aus < 40.0 and b.motor.running, "%.1f s aus, noch %.0f km/h" % [o.aus, kmh()])
	await sim(5.0, func(_t): return b.st.crashed); ok("zieht wieder an", kmh() > 30.0 and not b.st.crashed, "%.0f km/h" % kmh())
	game.settings.pannen = false; fahr(c); await place(0, 3900); b.drive = {gas = 1.0}; b.hitze = 0.95; await sim(40.0, func(_t): return b.klemmer > 0.0)
	ok("abschaltbar", b.klemmer == 0.0 and b.motor.running, "Hitze %.2f" % b.hitze); game.settings.erase("pannen")
	fahr(bau("s51", VOLL.neu)); await place(0, 3900); b.drive = {gas = 1.0, hinten = -0.6}; b.hitze = 0.6; await sim(45.0, func(_t): return b.klemmer > 0.0 or b.global_position.z < -3800); ok("Rennmotor ohne Verstellen haelt", b.klemmer == 0.0 and b.hitze < 0.95, "Hitze %.2f" % b.hitze)

func p_flammen() -> void:
	var r := {}
	for id in ["aus_stock", "aus_flammen", "aus_doppel"]:
		fahr(mit(bau("s51", VOLL.neu), id)); await place(0, 3000); launch(60 / 3.6); var o := {f = 0.0, n = 0, an = false, still = 0.0}; b.drive = {gas = 0.9, hinten = -0.6}
		b.motor.auto = false; await sim(1.0, func(t):
			if t > 0.3: o.still = maxf(o.still, b.flamme)
			return false)
		for i in 3:
			b.drive = {gas = 0.0}; await sim(0.9, func(_t):
				o.f = maxf(o.f, b.flamme); if b.flamme > 0.4 * o.f and b.flamme > 0.1 and not o.an: o.n += 1
				o.an = b.flamme > 0.1; return false)
			b.drive = {gas = 0.9, hinten = -0.6}; await sim(0.8, func(_t): return false)
		r[id] = o
	ok("Flammen nur mit passendem Auspuff", r.aus_stock.f == 0.0 and r.aus_flammen.f > 0.7 and r.aus_flammen.n >= 3 and r.aus_doppel.f > 0.15 and r.aus_doppel.f < 0.7, "Serie %.2f, Flammenrohr %.2f (%d Stoesse), Doppel-Reso %.2f" % [r.aus_stock.f, r.aus_flammen.f, r.aus_flammen.n, r.aus_doppel.f])

func p_luftdruck() -> void:
	var v := {}
	for d: float in [1.3, 2.8]:
		var c := bau("s51", HALB.neu); c.setup = {druck_v = d * 0.8, druck_h = d}; fahr(c); await place(370, -10); b.drive = {gas = 1.0}; var o := {m = 0.0}
		await sim(12.0, func(_t): o.m = maxf(o.m, kmh()); return b.st.crashed or b.global_position.z < -240); v[d] = o.m
	ok("Wenig Luft hilft auf der Wiese", v[1.3] > v[2.8], "%.0f gegen %.0f km/h" % [v[1.3], v[2.8]])

func p_buegel() -> void:
	var r := {}
	for id in ["bue_ohne", "bue_chrom"]:
		for v in range(16, 40):
			fahr(bau("s51", [id]), 0.6); await place(300, -52); launch(v / 3.6); await sim(1.6, func(_t): return b.st.crashed)
			if b.st.crashed: r[id] = v; b.crash.recover(b); break
	ok("Sturzbuegel haelt mehr aus", int(r.get("bue_chrom", 99)) > int(r.get("bue_ohne", 99)), "Abflug an der Wand ab %s statt %s km/h" % [r.get("bue_chrom", ">39"), r.get("bue_ohne", ">39")])

func p_tasten() -> void:
	var joy := {}; var doppelt := []; var key := {}
	for a: String in Eingabe.DEFAULT:
		if not Eingabe.NAMES.has(a): doppelt.append("ohne Namen: " + a)
		for s: String in Eingabe.DEFAULT[a]:
			var m := joy if s.begins_with("joy") or s.begins_with("axis") else key
			if m.has(s): doppelt.append("%s: %s und %s" % [s, m[s], a])
			m[s] = a
	ok("Handy-Taste da, nichts doppelt belegt", doppelt.is_empty() and InputMap.has_action("handy") and Eingabe.label("handy") == "T" and Eingabe.label("handy", true) == "Kreuz ↑", "%s, Schalten %s/%s" % [doppelt, Eingabe.label("runter", true), Eingabe.label("hoch", true)])
