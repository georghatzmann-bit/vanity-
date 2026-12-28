extends "res://dev/test_physik.gd"
## SCHALTEN (0.2.3): misst jeden Gangwechsel der Automatik bei Vollgas (Zeit ohne Zug, Schlag beim Einkuppeln, Nicken) und ob sie beim Tempo halten hin und her schaltet
##   godot --headless --fixed-fps 60 --path . --script res://dev/test_schalten.gd -- [--moped=s51,ninja] [--zeig=1 (Verlauf aus dem 1. Gang)]
func liste() -> Array: return ["mess"]
func t_mess() -> void:
	for id: String in str(args.get("moped", "s51,beta,ninja,r125")).split(","):
		var teile := id.split("+"); await mount(teile[1] if teile.size() > 1 else "serie", teile[0]); await place(0, 0)
		var log := []; var z := [0, 0.0, 0.0, 0]
		z[1] = b._v.length(); z[3] = b.motor.gear; b.drive = {gas = 1.0}
		var sek := float(args.get("sek", "16"))
		await sim(sek, func(t):
			var v: float = b._v.length(); log.append([t, v, (v - z[1]) * HZ, b.motor.w * 9.55, b.motor.gear, b.motor.shifting, b.motor.clutch_pos, deg(b.st.pitch)]); z[1] = v; return false)
		var n := 0; var g: int = log[0][4]; var glatt := []
		for i in log.size(): glatt.append((log[maxi(i - 1, 0)][2] + log[i][2] + log[mini(i + 1, log.size() - 1)][2]) / 3.0)
		for i in log.size():
			if log[i][4] == g: continue
			var von := i; while von > 0 and log[von - 1][5] > 0.0: von -= 1
			var vor := 0.0; var nach := 0.0
			for k in range(maxi(von - 13, 0), maxi(von - 1, 0)): vor += glatt[k] / 12.0
			for k in range(mini(i + 40, log.size() - 1), mini(i + 60, log.size())): nach += glatt[k] / 20.0
			var tief := 9.0; var hoch := -9.0; var wied := -1.0; var ruck := 0.0; var pi := 99.0; var pa := -99.0
			for k in range(von, mini(i + 45, log.size())):
				tief = minf(tief, glatt[k]); pi = minf(pi, log[k][7]); pa = maxf(pa, log[k][7])
				if k > 2: ruck = maxf(ruck, absf(glatt[k] - glatt[k - 3]) * HZ / 3.0)
				if k < i: continue
				hoch = maxf(hoch, glatt[k])
				if wied < 0.0 and glatt[k] > nach * .8: wied = (k - von) / HZ
			print("   %s %d>%d bei %.1f km/h  %d>%d/min  Zug weg %.2f s  Schub vor %.2f nach %.2f, tiefster %.2f, Spitze %.2f, Ruck %.0f m/s3, Nicken %.1f Grad" % [id, g, log[i][4], log[i][1] * 3.6, log[von][3], log[mini(i + 6, log.size() - 1)][3], wied, vor, nach, tief, hoch, ruck, pa - pi])
			ok("%s %d>%d ohne Schlag" % [id, g, log[i][4]], hoch <= vor * 1.35 + .35 and wied >= 0.0 and wied < .34, "Spitze %.2f, vorher %.2f, wieder Zug nach %.2f s" % [hoch, vor, wied])
			if str(args.get("zeig", "")) == str(g): for k in range(maxi(von - 3, 0), mini(i + 40, log.size())): print("      %.3f v %.2f a %.2f n %d g%d sch %.2f kup %.2f nick %.1f" % log[k])
			g = log[i][4]
		var z60 := -1.0
		for q: Array in log:
			if q[1] * 3.6 >= float(args.get("bis", "40")): z60 = q[0]; break
		print("   %s 0 bis %s km/h in %.2f s, Ende %.1f km/h" % [id, args.get("bis", "40"), z60, log[-1][1] * 3.6])
		# Tempo halten mit Tippen: wie oft schaltet sie in 25 s?
		for ziel: float in ([22.0, 32.0, 42.0] if not args.has("zeig") else []):
			await place(0, 0); launch(ziel / 3.6); var w := [b.motor.gear, 0]; var fol := []
			await sim(12.0, func(_t): b.drive = {gas = 1.0 if kmh() < ziel else 0.0}; if b.motor.gear != w[0]: w[0] = b.motor.gear; w[1] += 1; fol.append(w[0]); return false)
			ok("%s pendelt nicht bei %d km/h" % [id, ziel], w[1] <= 2, str(fol))
			print("   %s Tempo %d halten: %d Gangwechsel in 12 s %s" % [id, ziel, w[1], fol])
