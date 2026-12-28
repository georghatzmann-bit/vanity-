extends RefCounted
## PRUEFHILFE, nicht im Spiel: vier komplette Umbauten (Serie, etwas schneller, Wheelie, Vollgas), damit die Pruefstaende nicht jedes Teil einzeln nennen muessen.
## Im Spiel sucht man sich jedes Teil selbst aus (Wunsch zu 0.2.1).      paket(bike, art) -> [Teile-ids]
const U := preload("res://scripts/ui/umbau.gd")
const ARTEN := ["serie", "schneller", "wheelie", "vollgas"]
## je Slot der Wunsch, von links nach rechts; genommen wird das erste, das an dieses Moped passt ("" = dann lieber nichts)
const WUNSCH := {
	schneller = {zylinder = ["zyl_60"], vergaser = ["ver_19"], kruemmer = ["krm_32"], auspuff = ["aus_sport", "bt_aus_renn"], luftfilter = ["luf_sport"], zuendung = ["zue_elek"], kupplung = ["kup_4"], ritzel = ["rit_16", "rit_r19"], getriebe = ["get_4n", ""], drossel = ["bt_dro_offen"], kettenrad = [""], kette = ["er_ket_fuehrung", ""], akku = [""]},
	wheelie = {schwinge = [""], zylinder = ["zyl_90m", "zyl_m90"], kurbelwelle = ["kw_verst"], vergaser = ["ver_21"], kruemmer = ["krm_32l"], auspuff = ["aus_dreh"], luftfilter = ["luf_sport"], zuendung = ["zue_vape"], kupplung = ["kup_5"], getriebe = ["get_4k"], ritzel = ["rit_14", "rit_r16", "bt_rit_11"], drossel = ["bt_dro_offen"], kettenrad = ["er_kra_62"], akku = [""], kette = ["ket_verst"], kopf = ["kpf_sport"], membran = ["mem_gfk"], bremsen = ["bre_renn"]},
	vollgas = {zylinder = ["zyl_125", "zyl_90", "zyl_70r"], kurbelwelle = ["kw_renn"], gehaeuse = ["geh_weit"], zuendung = ["zue_race"], vergaser = ["ver_32", "ver_28", "ver_24"], kruemmer = ["krm_ti40", "krm_36"], auspuff = ["aus_gp", "aus_doppel", "aus_titan"], luftfilter = ["luf_box"], kupplung = ["kup_renn"], getriebe = ["get_6", "get_5r"], ritzel = ["rit_18", "rit_r21"], drossel = ["bt_dro_offen"], kettenrad = ["er_kra_48"], kette = ["ket_race"], kolben = ["kol_schmiede"], kopf = ["kpf_kuehl"], kerze = ["krz_race"], bremsen = ["bre_race"], reifen = ["rei_semi"], gabel = ["gab_sport", "gab_ssport"], daempfer = ["dae_sport"]},
}
## Mopeds mit eigenen Teilen: Stufe des Teils statt fester Name
const STUFE := {schneller = 1, wheelie = 3, vollgas = 6}
## Ninja: ihre Stufen (level) sind nur nach Preis geordnet, zusammen gab das Unsinn (Vollgas-Kruemmer am 150er). Darum hier feste Listen, gemessen mit Dyno:
## 150er 18 PS/118 km/h, 250er mit kurzem Ritzel 39 PS/136 km/h und hebt mit Gas, 450er 62 PS/184 km/h
## Yamaha: groesser als 195 ccm gibt es den Motor nicht. 155er 19 PS/130 km/h, 195er kurz 22 PS/135 km/h (kommt nur mit der Kupplung hoch), 195er lang 22 PS/139 km/h
## Jetforce: Gewichte und Feder muessen zum Motor passen, sonst schaltet der Riemen nicht hoch (2,9 g am 50er: 32 km/h). Gemessen 9,5 PS/90 km/h, 17 PS/112 km/h, 31 PS/140 km/h
const FEST := {jet = {
	schneller = ["jt_dro_offen", "jt_ver_17", "jt_luf_offen", "jt_aus_street", "jt_gew_5", "jt_fed_hart", "jt_var_sport", "jt_rie_aramid"],
	wheelie = ["jt_dro_offen", "jt_zyl_80", "jt_kw_lang", "jt_zue_offen", "jt_ver_21", "jt_mem_v", "jt_luf_carbon", "jt_aus_renn", "jt_kup_sport", "jt_gew_34", "jt_fed_cnc", "jt_var_renn", "jt_rie_breit", "jt_kue_gross", "jt_bre_vier"],
	vollgas = ["jt_dro_offen", "jt_zyl_95", "jt_kw_renn", "jt_zue_prog", "jt_ver_28", "jt_mem_doppel", "jt_luf_carbon", "jt_aus_95", "jt_kup_renn", "jt_gew_24", "jt_fed_wandler", "jt_var_giga", "jt_rie_breit", "jt_pri_renn2", "jt_kue_gross", "jt_bre_renn", "jt_fel_carbon"]}, ninja = {
	schneller = ["ni_zyl_150", "ni_ecu_kit", "ni_luf_race", "ni_krm_sport", "ni_aus_sport", "ni_kpf_port", "ni_kol_schmiede", "ni_kup_verst"],
	wheelie = ["ni_zyl_250", "ni_ecu_race", "ni_ver_46", "ni_luf_race", "ni_krm_renn", "ni_aus_titan", "ni_kpf_port", "ni_kup_anti", "ni_kue_gross", "ni_rit_15", "ni_ket_verst", "ni_bre_wave"],
	vollgas = ["ni_zyl_450", "ni_ecu_race", "ni_ver_46", "ni_luf_race", "ni_krm_renn", "ni_aus_titan", "ni_kpf_port", "ni_kol_schmiede", "ni_kw_renn", "ni_kup_renn", "ni_get_renn", "ni_kra_36", "ni_rit_17", "ni_ket_renn", "ni_schw_alu", "ni_kue_gross", "ni_bre_doppel", "ni_fel_carbon"]}, r125 = {
	schneller = ["yr_zyl_155", "yr_ecu_kit", "yr_luf_renn", "yr_krm_renn", "yr_aus_race", "yr_kpf_nocke", "yr_kup_satz"],
	wheelie = ["yr_zyl_195", "yr_ecu_race", "yr_luf_renn", "yr_krm_renn", "yr_aus_race", "yr_kpf_port", "yr_kw_verst", "yr_kup_kera", "yr_kue_zusatz", "yr_rit_13", "yr_ket_verst", "yr_bre_wave"],
	vollgas = ["yr_zyl_195", "yr_ecu_race", "yr_luf_renn", "yr_krm_renn", "yr_aus_akra", "yr_kpf_super", "yr_kw_verst", "yr_kup_kera", "yr_get_quick2", "yr_rit_15", "yr_ket_verst", "yr_kue_zusatz", "yr_fel_schmiede"]}}
static var _pak := {}

static func paket(bike: String, art: String) -> Array:
	var k := bike + "|" + art; if _pak.has(k): return _pak[k]
	var o := []; var alle := {}
	for s: Dictionary in Game.catalog.get("slots", []): alle[str(s.id)] = true
	if art == "serie":
		for s: String in alle: var st := U.serienteil(s, bike); if st != "": o.append(st)
	elif FEST.has(bike): o = U.kette(Game.stock_config(bike), FEST[bike][art], func(_i: String) -> bool: return false)
	else:
		var w: Dictionary = WUNSCH[art]; var c := Game.stock_config(bike)
		for s: String in alle:
			var l := U.karten(s, bike); if l.size() < 2: continue
			var hit := ""
			for i: String in w.get(s, []): if i in l or i == "": hit = i if i != "" else "-"; break
			if hit == "-": continue
			if hit == "" and (w.has(s) or not (s in U.LEISTUNG or s in U.FAHREN or s in U.OHNE_WERTE.slice(0, 19))):                         # eigener Katalog dieses Mopeds: nach Stufe
				for i: String in l: if int(U.teil(i).get("level", 0)) <= int(STUFE[art]) and int(U.teil(i).get("level", 0)) > int(U.teil(hit).get("level", 0)): hit = i
			if hit != "" and hit != U.serienteil(s, bike): o.append(hit)
		o = U.kette(c, o, func(_i: String) -> bool: return false)
	if not o.is_empty(): _pak[k] = o
	return o
