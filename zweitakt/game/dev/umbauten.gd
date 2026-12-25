extends RefCounted
## PRUEFHILFE, nicht im Spiel: vier komplette Umbauten (Serie, etwas schneller, Wheelie, Vollgas), damit die Pruefstaende nicht jedes Teil einzeln nennen muessen.
## Im Spiel sucht man sich jedes Teil selbst aus (Wunsch zu 0.2.1).      paket(bike, art) -> [Teile-ids]
const U := preload("res://scripts/ui/umbau.gd")
const ARTEN := ["serie", "schneller", "wheelie", "vollgas"]
## je Slot der Wunsch, von links nach rechts; genommen wird das erste, das an dieses Moped passt ("" = dann lieber nichts)
const WUNSCH := {
	schneller = {zylinder = ["zyl_60"], vergaser = ["ver_19"], kruemmer = ["krm_32"], auspuff = ["aus_sport", "bt_aus_renn"], luftfilter = ["luf_sport"], zuendung = ["zue_elek"], kupplung = ["kup_4"], ritzel = ["rit_16", "rit_r19"], getriebe = ["get_4n", ""], drossel = ["bt_dro_offen"], kettenrad = [""], kette = ["er_ket_fuehrung", ""], akku = [""]},
	wheelie = {zylinder = ["zyl_77"], kurbelwelle = ["kw_verst"], vergaser = ["ver_21"], kruemmer = ["krm_32l"], auspuff = ["aus_dreh"], luftfilter = ["luf_sport"], zuendung = ["zue_vape"], kupplung = ["kup_5"], getriebe = ["get_4k"], ritzel = ["rit_14", "rit_r16", "bt_rit_11"], drossel = ["bt_dro_offen"], kettenrad = ["er_kra_62"], akku = [""], kette = ["ket_verst"], kopf = ["kpf_sport"], membran = ["mem_gfk"], bremsen = ["bre_renn"]},
	vollgas = {zylinder = ["zyl_125", "zyl_90", "zyl_70r"], kurbelwelle = ["kw_renn"], gehaeuse = ["geh_weit"], zuendung = ["zue_race"], vergaser = ["ver_32", "ver_28", "ver_24"], kruemmer = ["krm_ti40", "krm_36"], auspuff = ["aus_gp", "aus_doppel", "aus_titan"], luftfilter = ["luf_box"], kupplung = ["kup_renn"], getriebe = ["get_6", "get_5r"], ritzel = ["rit_18", "rit_r21"], drossel = ["bt_dro_offen"], kettenrad = ["er_kra_48"], kette = ["ket_race"], kolben = ["kol_schmiede"], kopf = ["kpf_kuehl"], kerze = ["krz_race"], bremsen = ["bre_race"], reifen = ["rei_semi"], gabel = ["gab_sport", "gab_ssport"], daempfer = ["dae_sport"]},
}
## Mopeds mit eigenen Teilen: Stufe des Teils statt fester Name
const STUFE := {schneller = 1, wheelie = 3, vollgas = 6}
static var _pak := {}

static func paket(bike: String, art: String) -> Array:
	var k := bike + "|" + art; if _pak.has(k): return _pak[k]
	var o := []; var alle := {}
	for s: Dictionary in Game.catalog.get("slots", []): alle[str(s.id)] = true
	if art == "serie":
		for s: String in alle: var st := U.serienteil(s, bike); if st != "": o.append(st)
	else:
		var w: Dictionary = WUNSCH[art]; var c := Game.stock_config(bike)
		for s: String in alle:
			var l := U.karten(s, bike); if l.size() < 2: continue
			var hit := ""
			for i: String in w.get(s, []): if i in l or i == "": hit = i if i != "" else "-"; break
			if hit == "-": continue
			if hit == "" and (w.has(s) or not U.GRUPPEN.any(func(g: Dictionary) -> bool: return s in g.slots)):                         # eigener Katalog dieses Mopeds: nach Stufe
				for i: String in l: if int(U.teil(i).get("level", 0)) <= int(STUFE[art]) and int(U.teil(i).get("level", 0)) > int(U.teil(hit).get("level", 0)): hit = i
			if hit != "" and hit != U.serienteil(s, bike): o.append(hit)
		o = U.kette(c, o, func(_i: String) -> bool: return false)
	if not o.is_empty(): _pak[k] = o
	return o
