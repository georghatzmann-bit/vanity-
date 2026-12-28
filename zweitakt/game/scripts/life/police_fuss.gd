extends RefCounted
## POLIZEI UND SPIELER ZU FUSS (police.gd ruft das, scripts/bike/zufuss.gd ist der Spieler ohne Moped).
##   Kontrolle auf dem Moped: F = absteigen (steig_ab), dann weglaufen (reisst_aus) -> Verfolgung. Wer stehen bleibt, wird ganz normal kontrolliert.
##   Jagd zu Fuss: Die Wagen bleiben auf der Strasse, fahren an die naechste Stelle, bremsen immer und halten Abstand (jagen). Ein Beamter ruft.
##   Gestellt ist man nur, wenn man in Sicht stehen bleibt (gestellt). SUCHZEIT Sekunden ausser Sicht, und man ist weg. Niemand wird angefahren oder angefasst.
##   Das Moped (_fund): Kommt eine Streife waehrend oder kurz nach der Jagd daran vorbei, laesst sie es abholen, ebenso eins, das laenger ohne gueltiges Schild herumsteht. Es verschwindet nie vor den Augen des Spielers.
##   Danach steht es bei der Polizei (law/verwahrung.gd, zufuss.gd mitnehmen).
const Wagen := preload("res://scripts/life/police_wagen.gd")
const Verwahrt := preload("res://scripts/law/verwahrung.gd")
const Z := preload("res://scripts/law/zulassung.gd")
const SUCHZEIT := {locker = 35.0, normal = 55.0, hart = 75.0}
const NAH := 7.6                                 ## bis zur Wagenmitte, das sind rund 6 m bis zum Blech
const STEHT := 1.6; const ERGIBT := 6.0          ## s stehen bleiben: gleich neben der Streife, weiter weg (bis 26 m)
const FUND := 16.0; const NACHLAUF := 75.0       ## m · s nach der Jagd
const ABHOLEN := 14.0                            ## s, bis der Abschleppwagen da ist: So lange kann man es sich noch holen
const PARKT := 60.0                              ## s darf ein Moped ohne Schild stehen
const RUFE := ["Bleib bitte stehen!", "Halt, Polizei! Stehen bleiben!", "Lauf nicht weg, das bringt doch nichts!", "Bleib stehen, wir wollen nur reden!"]
var pol: Node3D
var nach := 0.0                                  ## s, in denen sie nach der Jagd noch nach dem Moped schauen
var vor := {}                                    ## Moped ist gemeldet: {grund, t, ort}
var _t := 0.0; var _seh := 0.0; var _park_t := 0.0; var _ruf_t := 0.0; var _ruf_i := 0; var _war := false; var _ort0 := Vector2.INF; var _tipp := false

func _init(p: Node3D) -> void: pol = p
static func figur() -> Node3D: var f: Variant = Game.get("fuss"); return f if f is Node3D and is_instance_valid(f) else null
func suchzeit() -> float: return float(SUCHZEIT.get(pol.haerte, 20.0)) if pol.fuss else float(pol.hw.suche)

func takt(dt: float) -> void:
	nach = maxf(0.0, nach - dt); _ruf_t -= dt; _t += dt
	var jagd: bool = pol.phase in [pol.Ph.VERFOLGUNG, pol.Ph.SUCHE]; var zf: bool = jagd and pol.fuss
	if zf and not _war:
		pol.jagd.sage("zu_fuss", pol._erster, 4.5, "", true)
		if not _tipp: _tipp = true; Events.toast.emit("Zu Fuß weg", "Lauf außer Sicht und bleib kurz dort. Bleibst du bei der Streife stehen, hat sie dich.", "info")
	_war = zf; if pol.phase == pol.Ph.KONTROLLE and pol._kschritt >= 2: var f := figur(); if f and f.get("kontrolle") == "Absteigen": f.kontrolle = "Weiter"          # bezahlt: weglaufen bringt nichts mehr
	if _t >= 0.25: var d := _t; _t = 0.0; _fund(d, jagd)

# ================================================================ Kontrolle
## F waehrend der Kontrolle: vom Moped steigen. false = geht hier nicht, dann heisst F weiter
func steig_ab(b: Node3D) -> bool:
	var f := figur(); if f == null or not is_same(b, Game.player) or pol._kschritt >= 2 or not f.has_method("geht_ab") or f.geht_ab() != "" or not f.absteigen(): return false
	b.set_input_enabled(true); f.kontrolle = ""; f.sperre = "Weiter"; _ort0 = pol._ort(b); return true
func beginnt(b: Node3D) -> void:
	nach = 0.0; vor = {}; _ort0 = pol._ort(b); var f := figur(); if f == null: return
	if is_same(b, f):
		f.sperre = "Weiter"; if bool(pol._grund.get("geflohen", false)) and not (f.halt as Array).has(pol): f.halt.append(pol)          # einmal weggelaufen reicht: jetzt bleibt er da
	elif f.get("kontrolle") != null: f.kontrolle = "Absteigen"
func frei() -> void:
	var f := figur(); if f == null: return
	if f.get("halt") is Array: (f.halt as Array).erase(pol)
	if f.get("sperre") != null: f.sperre = ""; f.kontrolle = ""
## Laeuft er gerade davon? (angehalten oder schon in der Kontrolle)
func reisst_aus(b: Node3D) -> bool:
	if not pol.fuss: return false
	if pol.phase == pol.Ph.KONTROLLE: return (figur() == null or (figur().halt as Array).is_empty()) and pol._ort(b).distance_to(_ort0) > 5.5
	if pol.anruf.zu_fuss: var w0: float = pol._ort(b).distance_to(_ort0); return w0 > 13.0 or w0 > 6.0 and pol.ausser_sicht > 2.5          # wurde zu Fuss angehalten, das Moped steht irgendwo
	var f := figur(); var m: Vector3 = f.moped_ort() if f and f.has_method("moped_ort") else b.global_position
	var d: float = pol._ort(b).distance_to(Vector2(m.x, m.z)); return d > 12.0 or d > 5.0 and pol.ausser_sicht > 2.5
## Aus der Kontrolle gelaufen: Der Beamte muss erst wieder einsteigen, das ist der Vorsprung
func ausgerissen() -> void:
	var o: Node = pol._optik(pol._erster); if o: o.einsteigen()
	frei(); if Game.player and Game.player.has_method("set_input_enabled"): Game.player.set_input_enabled(true)
	Events.say.emit("Streife", "Hey! Hiergeblieben!", 3.0); _ruf_t = 6.0; pol._grund.erase("geflohen"); pol._verfolgen()
## Steht er in Sicht still, ist er gestellt: gleich neben dem Wagen schnell, weiter weg nach ein paar Sekunden
func gestellt(b: Node3D) -> bool:
	if not pol.sieht or float(pol._halt_t) < STEHT: return false
	var weit := NAH if float(pol._halt_t) < ERGIBT else 26.0
	for w: Wagen in pol.wagen: if w.sonder and absf(w.v) < 0.6 and bool(w.get_meta("sieht")) and pol._ort(b).distance_to(w.mitte()) < weit: return true
	return false

# ================================================================ Jagd
func jagen(w: Wagen, b: Node3D) -> void:
	w.folge = {}; w.ueber = 0; if w.steht_quer or not w.quer.is_empty(): pol.jagd.loesen(w)
	w.set_meta("wartet", false); w.set_meta("aussteigen", false)
	if pol.phase == pol.Ph.SUCHE and pol.jagd.fuehren(w, b): w.tempo_max = minf(w.tempo_max, 12.0); return
	var weiss: bool = pol.ausser_sicht < 0.8; var ziel: Vector2 = pol._ort(b) if weiss else pol.letzte.pos; var rel := ziel - w.mitte(); var d := rel.length(); var vorn := w.h.dot(rel); var da := bool(w.get_meta("sieht"))
	w.stil = pol.stil_jagd(w) if d > 70.0 else Wagen.STIL.suche
	if da and d < 40.0 and _ruf_t <= 0.0: _ruf_t = randf_range(5.0, 7.5); _ruf_i += 1; Events.say.emit("Streife", RUFE[_ruf_i % RUFE.size()], 2.5)
	# Auf gleicher Hoehe oder nah genug: stehen bleiben und rufen. Zur Seite weg kommt der Wagen ohnehin nicht
	if d < 9.0 or d < 26.0 and vorn < 3.0 and vorn > -7.0: w.tempo_max = 0.0; return
	w.tempo_max = 99.0 if d > 90.0 else clampf((vorn if vorn > 0.0 and d < 30.0 else d) * 0.32, 2.5, 13.0)
	pol._route(w, ziel, Vector2.ZERO, true)

# ================================================================ Das stehen gelassene Moped
func _ohne_schild() -> bool:
	var id := str(Game.state.get("current", "")); if not Z.hat(id) or pol.haerte != "hart" and float(Z.daten(id).get("karte_bis", 0.0)) > Z._jetzt(): return false
	return Z.maengel(id).any(func(x: Dictionary) -> bool: return x.id in ["kennzeichen", "gefaelscht", "anmeldung"])
func _fund(d: float, jagd: bool) -> void:
	var f := figur()
	if f == null or f.get("aktiv") != true or f.get("abgestellt") != true or pol.haerte == "aus" or Game.in_menu or Verwahrt.da() or is_instance_valid(Game.player) and Game.player.is_in_group("unantastbar"): _park_t = 0.0; _seh = 0.0; vor = {}; return
	var m: Vector3 = f.moped_ort(); var q := Vector2(m.x, m.z); var weg := f.global_position.distance_to(m); _park_t += d
	if not vor.is_empty() and (vor.ort as Vector2).distance_to(q) > 3.0: vor = {}                   # steht inzwischen woanders
	if not vor.is_empty():
		vor.t = float(vor.t) - d; if float(vor.t) <= 0.0 and weg > 14.0 and pol.phase != pol.Ph.KONTROLLE and not pol._sichtbar(q, true): var g: String = vor.grund; vor = {}; nach = 0.0; f.mitnehmen(g, pol.haerte); pol.merken.vergessen()          # sie haben es jetzt, danach sucht keiner mehr
		return
	var grund := "jagd" if jagd or nach > 0.0 else "schild" if _park_t > PARKT and weg > 25.0 and pol.phase == pol.Ph.STREIFE else ""
	if grund == "" or weg < 10.0: _seh = 0.0; return
	var da: Wagen = null
	for w: Wagen in pol.wagen: if w.mitte().distance_to(q) < FUND and (w.fern or pol.freier_strahl(w, Game.player)): da = w; break
	_seh = _seh + d if da else maxf(0.0, _seh - d * 0.5)
	if _seh < 0.9 or da == null: return
	_seh = 0.0; if grund == "schild" and not _ohne_schild(): _park_t = 0.0; return
	vor = {grund = grund, t = ABHOLEN, ort = q}; pol.jagd.sage("moped_da" if grund == "jagd" else "moped_ohne", da, 4.5, pol.jagd.d.name_bei(q, Vector2.RIGHT), true)
