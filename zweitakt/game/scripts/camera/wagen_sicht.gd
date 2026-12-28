extends RefCounted
## KAMERA FUER DAS AUTO (Opel Rocks). camera_rig.gd fragt hier nach, sobald das Fahrzeug vier Raeder hat: weiter weg als beim Moped, dazu zwei eigene Ansichten.
##   SITZ wie in camera_rig.gd · NAMEN andere Namen · innen(rig, x, st, g, dt) durch die Augen des Fahrers · haube(rig, x, st, g, dt) vor der Scheibe
const SITZ := {
	verfolger = {abst = 5.10, hoehe = 2.25, ziel = 1.10, schau = 1.38, fov = .80, gier = 0.0, vor = 1.0, roll = .5, luft = .30, tempo = .55, w = [.0, .0, .0, .0], s = [.0, .0, .0, .0]},
	nah = {abst = 3.75, hoehe = 1.92, ziel = 1.05, schau = 1.30, fov = .88, gier = 0.0, vor = .9, roll = .5, luft = .30, tempo = .35, w = [.0, .0, .0, .0], s = [.0, .0, .0, .0]},
	tief = {abst = 3.20, hoehe = .42, ziel = .62, schau = .74, fov = .90, gier = .62, vor = .35, roll = .5, luft = .16, tempo = .35, w = [.0, .0, .0, .0], s = [.0, .0, .0, .0]},
	seite = {abst = 4.30, hoehe = 1.05, ziel = .84, schau = .84, fov = .68, gier = -1.42, vor = 0.0, roll = 0.0, luft = .24, tempo = .35, w = [.0, .0, .0, .0], s = [.0, .0, .0, .0]}}
const NAMEN := {verfolger = "Verfolger", nah = "Nah dran", tief = "Tief am Hinterrad", seite = "Von der Seite", lenker = "Auf der Haube", helm = "Von innen", kino = "Kino"}
const SAETZE := {verfolger = "Hinter dem Auto.", tief = "Knapp über dem Boden, dicht am Hinterrad.", seite = "Fährt neben dir her.", lenker = "Vor der Scheibe, die Straße ganz nah.", helm = "Am Steuer: Lenkrad und Anzeige im Blick."}          ## Einstellungen, wenn du gerade das Auto faehrst
const AUGE := Vector3(-.24, 1.215, .46)          ## Augen des Fahrers, wenn das Modell keinen Marker cam_fp hat
const HAUBE := Vector3(0, 1.02, -.99)            ## vor der Scheibe, knapp ueber der Haube
const NICK := -.115                              ## rad: der Blick geht leicht nach unten, dann sind Lenkrad und Anzeige unten im Bild
const KURVE := .34                               ## rad: so weit schaut er beim Lenken in die Kurve

static func ist(b: Variant) -> bool: return b is Node and is_instance_valid(b) and (b as Node).get("raeder") is Array

## Kopf im Auto: federt kaum, neigt sich beim Bremsen vor und in der Kurve nach aussen. Umsehen wie im Helm, nach hinten dreht sich der Kopf ueber die Schulter zur Mitte
static func innen(k: Node, x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var m: Node3D = k.bike.visual.marker("cam_fp") if k.bike.get("visual") else null
	var lo: Vector3 = k.bike.global_transform.affine_inverse() * m.global_position if m else AUGE; var neu: bool = k._neu; var a: Vector3 = x.basis.inverse() * k._acc
	var ziel := Vector3(clampf(-a.x * .0042, -.045, .045), clampf(-a.y * .0022, -.03, .03), clampf(-a.z * .0060, -.06, .06)); var e := x.basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
	if neu: k._kopf = ziel; k._kopfv = Vector3.ZERO; k._hb = Basis.from_euler(Vector3(e.x + NICK, e.y, e.z), EULER_ORDER_YXZ); k._fov = k._weit(true)
	for i in 3: var r: Vector2 = k._feder(k._kopf[i], k._kopfv[i], ziel[i], 2.4, .62, g); k._kopf[i] = clampf(r.x, -.08, .08); k._kopfv[i] = r.y
	var ruhig := bool(Game.settings.get("ruhiger_horizont", false)); var um := bool(st.crashed) or bool(st.airborne) and absf(e.x) > .6 or absf(e.z) > .7
	var sp := absf(float(st.speed)); var lenk := clampf(float(st.steer), -.6, .6); var kurve := -clampf(lenk * lerpf(.9, .45, clampf(sp / 14.0, 0.0, 1.0)), -KURVE, KURVE) * (0.0 if bool(st.get("rueckwaerts")) else 1.0)
	var b := Basis.from_euler(Vector3((e.x if um else e.x * (.45 if ruhig else .75)) + NICK + k._kopfv.y * .02, e.y + kurve, e.z if um else e.z * (.25 if ruhig else .8)), EULER_ORDER_YXZ); k._nachdrehen(b, 13.0, g)
	var dreh: float = clampf(k._frei.x, -2.5, 2.5) * (1.0 - k._rueck) - 2.72 * smoothstep(0.0, 1.0, k._rueck); lo += Vector3(.14 if dreh < 0.0 else -.10, .02, -.05) * smoothstep(1.0, 2.4, absf(dreh))
	k.cam.global_transform = Transform3D(k._hb * Basis(Vector3.UP, dreh) * Basis(Vector3.RIGHT, -k._frei.y * .7), x * (lo + k._kopf) + k._ruhig(x, .4)); k._fov = lerpf(k._fov, k._weit(true) + 4.0 * clampf(sp / 28.0, 0.0, 1.0), 1.0 - exp(-dt * 3.0)); k.cam.fov = k._fov; k.cam.near = .03; k._tiefe(0, 0, 0, 0, 0)

static func haube(k: Node, x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var neu: bool = k._neu; var a: Vector3 = x.basis.inverse() * k._acc; var ziel := Vector3(0, clampf(-a.y * .0008, -.015, .015), 0); if neu: k._kopf = ziel; k._kopfv = Vector3.ZERO; k._hb = x.basis.orthonormalized(); k._fov = k._weit(true) + 4.0
	for i in 3: var r: Vector2 = k._feder(k._kopf[i], k._kopfv[i], ziel[i], 5.5, .5, g); k._kopf[i] = clampf(r.x, -.03, .03); k._kopfv[i] = r.y
	k._nachdrehen(x.basis.orthonormalized() * Basis.from_euler(Vector3(-.075, -clampf(float(st.steer), -.6, .6) * .22, 0)), 18.0, g); var sp := absf(float(st.speed)); var hh: Basis = k._hb; var e := hh.get_euler(EULER_ORDER_YXZ)
	if absf(e.x) < 1.1 and not bool(st.crashed): hh = Basis.from_euler(Vector3(e.x, e.y, e.z * (.2 if bool(Game.settings.get("ruhiger_horizont", false)) else .7)), EULER_ORDER_YXZ)
	var dreh: float = k._frei.x * (1.0 - k._rueck) + PI * smoothstep(0.0, 1.0, k._rueck); var w := smoothstep(.7, 1.9, absf(wrapf(dreh, -PI, PI))); var lo := HAUBE.lerp(Vector3(0, 1.80, .35), w)          # beim Umschauen aufs Dach, sonst steckt sie in der Scheibe
	k.cam.global_transform = Transform3D(hh * Basis(Vector3.UP, dreh) * Basis(Vector3.RIGHT, -k._frei.y * .8 - .10 * w), x * (lo + k._kopf) + k._ruhig(x, .5)); k._fov = lerpf(k._fov, k._weit(true) + 2.0 + 6.0 * clampf(sp / 28.0, 0.0, 1.0), 1.0 - exp(-dt * 3.0)); k.cam.fov = k._fov; k.cam.near = .035; k._tiefe(0, 0, 0, 0, 0)
