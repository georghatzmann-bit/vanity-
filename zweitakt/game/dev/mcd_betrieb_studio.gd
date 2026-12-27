extends SceneTree
## Voller Betrieb im echten Raum (Gaeste und Bedienung), mehrere Kameras: tools/run.sh 480x300 --script res://dev/mcd_betrieb_studio.gd -- --vor=120 --kam="x,y,h,zielx,ziely,zielh;..." --n=3 --takt=5 --platz=16 --rest=6 --seed=5 --aus=/tmp/r
## vor = so viele Sekunden vorher im Zeitraffer · n Bilder je Kamera, dazwischen takt Sekunden · kam "gast" folgt dem ersten gehenden Gast, "sie" folgt der Bedienung
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var m: Node = load("res://scripts/shop/mcd.gd").new(); root.add_child(m); m.lade_jetzt(); await process_frame
	for q: String in ["netz", "klang", "besuch"]: if m.get(q) is Node: (m.get(q) as Node).free(); m.set(q, null)
	var nz: Node = load("res://dev/mcd_netz_attrappe.gd").new(); m.netz = nz; m.add_child(nz); nz.gaeste = m.gaeste
	for n: Node in [m, m.gaeste, m.bedienung, nz]: n.set_process(false)
	if m.tuer: m.tuer.set_physics_process(false)
	var e := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.62, .70, .80); u.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; u.ambient_light_color = Color(.95, .96, 1.0); u.ambient_light_energy = float(a.get("licht", ".5")); u.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.environment = u; m.add_child(e)
	var st: Node = root.get_node_or_null("Game"); if st and st.state is Dictionary: st.state["hour"] = float(a.get("uhr", "12.5"))
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = float(a.get("fov", "62")); cam.global_position = m.welt(Vector2(2.2, 7.5), 1.6); cam.look_at(m.welt(Vector2(2.2, 12.0), 1.5)); cam.make_current(); seed(int(a.get("seed", "5"))); m.gaeste._rng.seed = int(a.get("seed", "5"))
	while not load("res://scripts/life/leute.gd").gaeste_bereit(): await process_frame
	for i in 2: m.bedienung._vorbereiten(); m.bedienung._pruef = 0.0; await create_timer(.3).timeout
	m.bedienung._vorbereiten()
	for q: Node3D in m.bedienung.kraefte: q.set_process(false)
	var lauf := func(sek: float) -> void:
		for q: Node3D in m.bedienung.kraefte: q.set_process(false)
		for i in int(sek * 30.0):
			if i % 15 == 0: m.wege._takt = -9999
			nz._process(1.0 / 30); m.gaeste._process(1.0 / 30); m.bedienung._process(1.0 / 30); if m.tuer: m.tuer._physics_process(1.0 / 30)
			for q: Node3D in m.bedienung.kraefte: q._process(1.0 / 30)
	lauf.call(float(a.get("vor", "90"))); var pl := int(a.get("platz", "0"))
	if pl > 0: nz.bestelle(163, pl, m.platz(pl).tisch, 20.0); m.bedienung.abgestellt.connect(func(n: int, _t: Node3D) -> void: nz.geliefert(n)); lauf.call(20.0 - float(a.get("rest", "6")))
	var k := 0
	for w: String in str(a.get("kam", "2.2,8.6,1.6,10,3,1.0")).split(";", false):
		for i in int(a.get("n", "1")):
			if w in ["geh", "tipp", "weg", "nimm", "stell", "steh", "paar", "zieh", "setz", "auf"]:          # wartet im Zeitraffer, bis einer das gerade tut
				var wer: RefCounted = null
				for j in 900:
					for g: RefCounted in m.gaeste.liste:
						if wer == null and not g.jetzt.is_empty() and g.fig and g.o.y > .6 and (g.jetzt[0] == w and g.z > .8 or w == "paar" and g.fest and g.partner and g.partner.fest and g.tun == "redet" and g.t > .8): wer = g
					if wer: break
					lauf.call(.2)
				if wer == null: print("keiner: ", w); continue
				var o2: Vector2 = wer.o; var r2: Vector2 = wer.r; var q2 := Vector2(r2.y, -r2.x); var best := Vector2.INF; var bl := -9.0
				for f2: Vector2 in [r2 * 1.5 + q2 * 1.3, r2 * 1.5 - q2 * 1.3, q2 * 2.0, -q2 * 2.0, -r2 * 1.4 + q2 * 1.4, -r2 * 1.4 - q2 * 1.4]: var l2: float = minf(m.wege.luft(o2 + f2), .5) - (.02 if f2.dot(r2) < 0 else 0.0) if m.innen(m.welt(o2 + f2, 1.0)) else -5.0; if l2 > bl: bl = l2; best = f2
				cam.global_position = m.welt(o2 + best, 1.5); cam.look_at(m.welt(o2, .95)); print(w, " ", wer.art, " ", wer.jetzt)
			elif w == "zwei":          # zweite Bestellung, solange sie unterwegs ist: der Kollege kommt
				nz.bestelle(164, int(a.get("platz2", "30")), m.platz(int(a.get("platz2", "30"))).tisch, 9.0)
				for j in 200:
					lauf.call(.1)
					if m.bedienung.kraefte.size() > 1 and m.bedienung.kraefte[1].visible and m.bedienung.ab(m.bedienung.kraefte[1].position).y < 8.2: break
				continue
			elif w == "koll":
				var q3: Node3D = m.bedienung.kraefte[1]; var o3: Vector2 = m.bedienung.ab(q3.position); var r3: Vector2 = q3.blick; cam.global_position = m.welt(o3 + r3 * 1.7 + Vector2(r3.y, -r3.x) * .8, 1.5); cam.look_at(m.welt(o3, 1.05)); print("koll ", q3.stand, " ", o3)
			elif w == "sie" or w == "gast":
				var o := Vector2(8, 4); var r := Vector2(0, -1)
				if w == "sie" and not m.bedienung.kraefte.is_empty(): o = m.bedienung.ab(m.bedienung.kraefte[0].position); r = m.bedienung.kraefte[0].blick
				if w == "gast": for g: RefCounted in m.gaeste.liste: if not g.fest: o = g.o; r = g.r; break
				cam.global_position = m.welt(o + r * 2.1 + Vector2(r.y, -r.x) * .9, 1.55); cam.look_at(m.welt(o, 1.0))
			else: var f := w.split_floats(","); cam.global_position = m.welt(Vector2(f[0], f[1]), f[2]); cam.look_at(m.welt(Vector2(f[3], f[4]), f[5]))
			m._zeigen(cam.global_position)
			for j in (5 if k == 0 else 2): await process_frame
			await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%02d.png" % [a.get("aus", "/tmp/r"), k]); k += 1; lauf.call(float(a.get("takt", "4")))
	for g: RefCounted in m.gaeste.liste: print(g.art, " ", g.jetzt, " ", g.tun, " ", g.o)
	quit()
