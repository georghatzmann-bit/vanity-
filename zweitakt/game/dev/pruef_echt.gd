extends "res://dev/pruef_wheelie.gd"
## Messtabelle echte Werte: je Moped und Umbau Gewicht, PS, Nm, Tempo (Pruefstand und gefahren), 0-50, nur Gas und Shift in Grad. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/pruef_echt.gd -- --moped=s51 [--bau=60,70] [--nur=dyno|heben]
const Soll := preload("res://dev/echte_werte.gd")
func liste() -> Array: return ["echt"]
func t_echt() -> void:
	print("   Moped     Umbau                          |   kg    PS  (soll)    Nm  (soll) | km/h gerechnet gefahren (soll)  | 0-50   | Zug (soll) zurück | nur Gas          | Shift, W halten")
	for bk: String in (str(args.moped).split(",") if args.has("moped") else Soll.SOLL.keys()):
		for u: Array in Soll.SOLL[bk]:
			if args.has("bau") and not Array(str(args.bau).split(",")).any(func(x): return str(u[0]).begins_with(x)): continue
			await bau(bk, u[1]); var c: Dictionary = b.cfg; var s := Dyno.stats(c); var h: Array = Dyno._hebt(Motor.params(c)); var z := "   %-9s %-30s | %5.1f %5.1f (%4.1f) %5.1f (%4.1f) | %3d " % [bk, str(u[0]).left(30), s.gewicht, s.ps, u[2], s.nm, u[3], s.vmax]
			var vm := 0.0; var t50 := 0.0
			if not args.has("nur"):
				b.gas_hebt = false; await place(0, 3900); b.drive = {gas = 1.0}; var o := {v = 0.0, t = 0.0}
				await sim(50.0 if s.ps < 5.0 else 32.0, func(t):
					if kmh() > 50.0 and o.t == 0.0: o.t = t
					o.v = maxf(o.v, kmh()); return b.st.crashed or b.global_position.z < -3800)
				vm = o.v; t50 = o.t; b.gas_hebt = true
			z += "%5.1f (%s) | %4.1f/%4.1f | %.2f (%.2f) %.2f | " % [vm, "%d-%d" % [u[4][0], u[4][1]] if u[4][1] > 0 else str(u[4][0]), s.t50, t50, h[0], u[5], h[1]]
			if args.get("nur", "") != "dyno":
				var g := []; for v in [0.0, 12.0, 25.0]: await bau(bk, u[1]); var r := await lauf({art = "gas", v0 = v, dauer = 4.0}); g.append("%2.0f°%s" % [r.max, "x" if r.sturz else ""])
				var k := []; for v in [0.0, 8.0, 14.0]: await bau(bk, u[1]); var r := await lauf({v0 = v, dauer = 4.0}); k.append("%2.0f° %.1f s%s" % [r.max, r.lang, "x" if r.sturz else ""])
				z += "%s | %s" % ["/".join(g), "  ".join(k)]
			print(z)
