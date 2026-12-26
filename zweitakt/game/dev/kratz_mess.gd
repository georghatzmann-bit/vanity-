extends "res://dev/test_physik.gd"
## Kratzen ueber 90 Grad, Takt fuer Takt: S51 70er, Vollgas gehalten (Fund: das Moped sprang in 0,2 s 38 cm hoch). Aufruf: --fixed-fps 60 --script res://dev/kratz_mess.gd -- [--neig=2 (Grad, + = bergauf)] [--v=16] [--ab=88] [--n=70] [--moped=s51] [--kante=0.11 (Bordstein, m) --bei=24 (Meter nach dem Start)] [--kurz (nur das Ergebnis)]
const TEILE := ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape", "kw_verst"]
func liste() -> Array: return ["kratz"]
func t_kratz() -> void:
	var id := str(args.get("moped", "s51")); var c: Dictionary = game.stock_config(id)
	if id == "s51": for x: String in TEILE: c.parts[game.part(x).slot] = x
	game.settings.assist = .6; b.setup(c); b.assist = .6; b.motor.auto = true
	var ne := deg_to_rad(float(args.get("neig", "0"))); if ne != 0.0: _box(Vector3(30, 1, 600), Vector3(200, 20.0 - 0.5, 0), Vector3(ne, 0, 0))
	if args.has("kante"): var kh := float(args.kante); var kz := 3000.0 - float(args.get("bei", "24")); _box(Vector3(30, 1, 400), Vector3(0, kh - 0.5, kz - 200.0) if kh > 0.0 else Vector3(0, -kh - 0.5, kz + 200.0))      # negativ = Bordstein hinunter: der Start liegt auf dem Gehweg
	for i in 30: await process_frame
	var o := {vy = 0.0, hoch = 0.0, luft = 0, tief = 0.0, unten = 999.0, wechsel = 0}; var wv := 0
	await place(200.0 if ne != 0.0 else 0.0, 250.0 if ne != 0.0 else 3000.0, 0.0, 20.0 - 250.0 * tan(ne) + .1 if ne != 0.0 else maxf(-float(args.get("kante", "0")), 0.0)); launch(float(args.get("v", "16")) / 3.6); var n := 0; var y0 := 0.0
	var ab := float(args.get("ab", "90")); var m := int(args.get("n", "70"))
	while n < m:
		await physics_frame; var t: float = Engine.get_physics_frames() / 60.0; if y0 == 0.0: y0 = t
		t -= y0; b.drive = {gas = 1.0, kupplung = 1.0 if t < .55 else 0.0}
		if t > 14.0: break
		var pi := deg(b.st.pitch); if pi > 70.0 and not b.st.crashed: o.vy = maxf(o.vy, b._v.y); o.hoch = maxf(o.hoch, _frei(b.wr) - b.wr.heb); o.luft += int(not b.wr.contact); o.tief = maxf(o.tief, b.wr.heb - _frei(b.wr)); o.wechsel += int(b._wh != 1 and wv == 1); wv = b._wh
		if b.st.crashed: break
		if pi < ab and n == 0: continue
		n += 1; if not args.has("kurz"): print("%.2f s %5.1f Grad y %.3f vy %5.2f | heb %.3f (soll %.3f) s %.3f Nf %5.0f cont %d nah %d stufe %.2f cn %.2f | hit %.2f shp %d | scr %d wh %d hoehe %.3f %s" % [t, deg(b.st.pitch), b._x.y, b._v.y, b.wr.heb, b.heck.heb(b.st.pitch), b.wr.s, b.wr.Nf, int(b.wr.contact), b.wr.nah, b.wr.stufe_t, b.wr.cn.y, (b.linear_velocity - b._v_set).length(), b.get_contact_count(), int(b.scrape), b._wh, _frei(b.wr), "STURZ " + b.crash.reason if b.st.crashed else ""])
	print("Kante %s m bei %s m: steigt hoechstens mit %.2f m/s, %.0f cm ueber dem Heck, %d Takte ohne Boden, Heck hoechstens %.0f cm im Boden, Wheelie %d-mal abgebrochen, Ende bei %.1f s und %.0f Grad: %s" % [args.get("kante", "0"), args.get("bei", "-"), o.vy, o.hoch * 100.0, o.luft, o.tief * 100.0, o.wechsel, Engine.get_physics_frames() / 60.0 - y0, deg(b.st.pitch), "STURZ " + b.crash.reason if b.st.crashed else "heil"])
