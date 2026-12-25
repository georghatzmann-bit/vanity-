extends RefCounted
## DIE LEITUNG: ein eigener Faden, der nichts tut als Pakete annehmen, stempeln und weiterreichen. Haengt das Spiel des Gastgebers einen Moment (Nachladen, Fenster ziehen), merken die anderen untereinander nichts davon.
##   starte(peer) · sende(p, Bytes, sicher) · eigener(nr, Bytes) = mein Zustand an alle, so oft wie es der Plan sagt · hole() -> [[peer, Inhalt, Ankunft ms], ...] (Hauptfaden, jedes Bild)
##   setze({peer -> nr}, plan aus verteiler.gd) · tor(p) -> ENetPacketPeer · ping(p) · verlust(p) · nachlauf(s) = noch zu Ende senden, dann von selbst zu · schluss() sofort · fertig()
## Inhalt: Dictionary = gepruefter Zustand (Paket.entpacke, id = Spielernummer) · Bytes = alles andere, ungeprueft · KOMMT, GEHT, FLUT, MUELL
## Anschluss und Listen gehoeren dem Faden. Wer sonst an peer will, nimmt vorher sperre (sperre.lock() ... sperre.unlock()).
const Paket := preload("res://scripts/net/paket.gd")
const KOMMT := 1
const GEHT := 2
const FLUT := 3
const MUELL := 4
const FLUT_N := 140                          ## Pakete je Sekunde und Spieler
const FLUT_B := 65536
const TOT := 60000                           ## so lange (ms) darf das eigene Spiel stehen (Stadt laden), bevor der Faden aufhoert und die anderen es merken
const LEBT := 500                            ## ms: so oft sagt jeder auch ohne Fahrt "bin noch da"
var sperre := Mutex.new()
var peer: ENetMultiplayerPeer
var wirt := false
var raus := 0; var bytes := 0; var rate := 0.0          ## rate = Byte je Sekunde samt Umschlag, gemessen
var gehoert := {}                            ## peer -> ms: letztes Lebenszeichen (still(p) lesen)
var _post: Array = []; var _leute := {}; var _plan := {}; var _zu := {}; var _flut := {}; var _da := {}; var _th: Thread; var _aus := false; var _haupt := 0; var _bis := 0; var _lebt_t := 0; var _rate_t := 0; var _zuletzt := {}

func starte(p: ENetMultiplayerPeer) -> void:
	peer = p; wirt = p.get_unique_id() == 1; _haupt = Time.get_ticks_msec(); _rate_t = _haupt
	p.peer_connected.connect(_kommt); p.peer_disconnected.connect(_geht); if not wirt and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: _da[1] = true; gehoert[1] = _haupt
	_th = Thread.new(); _th.start(_faden, Thread.PRIORITY_HIGH)
func _kommt(p: int) -> void: _da[p] = true; gehoert[p] = Time.get_ticks_msec(); _post.append([p, KOMMT, 0.0])
func _geht(p: int) -> void: _da.erase(p); _flut.erase(p); _leute.erase(p); _plan.erase(p); gehoert.erase(p); _post.append([p, GEHT, 0.0])

# ------------------------------------------------------------------ Hauptfaden
func hole() -> Array: sperre.lock(); var l := _post; _post = []; _haupt = Time.get_ticks_msec(); sperre.unlock(); return l
func setze(leute: Dictionary, plan: Dictionary) -> void: sperre.lock(); _leute = leute.duplicate(); _plan = plan; sperre.unlock()
func steht() -> bool: return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
func tor(p: int) -> ENetPacketPeer: return peer.get_peer(p) if peer and _da.has(p) and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED else null
func sende(p: int, b: PackedByteArray, sicher: bool) -> bool: sperre.lock(); var ok := _gib(p, b, sicher); sperre.unlock(); return ok
func eigener(nr: int, b: PackedByteArray) -> void:
	sperre.lock()
	if wirt: for q: int in _leute: _reiche(q, nr, b, Paket.stempel(b))
	else: _gib(1, b, false)
	sperre.unlock()
func geduld(p: int, versuche: int, unten: int, oben: int) -> void:
	sperre.lock(); var q := tor(p); if q: q.set_timeout(versuche, unten, oben)
	sperre.unlock()
## Sekunden seit dem letzten Lebenszeichen, INF = nicht verbunden
func still(p: int) -> float: sperre.lock(); var w := (Time.get_ticks_msec() - int(gehoert[p])) * .001 if gehoert.has(p) else INF; sperre.unlock(); return w
func ping(p: int) -> int: sperre.lock(); var q := tor(p); var w := int(q.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if q else 0; sperre.unlock(); return w
func verlust(p: int) -> float: sperre.lock(); var q := tor(p); var w := q.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / float(ENetPacketPeer.PACKET_LOSS_SCALE) if q else 0.0; sperre.unlock(); return clampf(w, 0.0, 1.0)
func adresse(p: int) -> String: sperre.lock(); var q := tor(p); var w := q.get_remote_address() if q else ""; sperre.unlock(); return w
## [Adresse, Port] der Gegenseite
func ziel(p := 1) -> Array: sperre.lock(); var q := tor(p); var w := [q.get_remote_address(), q.get_remote_port()] if q else []; sperre.unlock(); return w
func trenne(p: int, still := false) -> void:
	sperre.lock(); if tor(p): peer.disconnect_peer(p, still); if still: _da.erase(p); _leute.erase(p); _flut.erase(p); gehoert.erase(p)
	sperre.unlock()
## Letzte Nachrichten noch zustellen, dann macht der Faden selbst zu
func nachlauf(s: float) -> void: sperre.lock(); _bis = Time.get_ticks_msec() + int(s * 1000.0); sperre.unlock()
func fertig() -> bool:
	if _th == null: return true
	if _th.is_alive(): return false
	_th.wait_to_finish(); _th = null; return true
func schluss() -> void:
	_aus = true; if _th: _th.wait_to_finish(); _th = null
	if peer: peer.close(); peer = null
	_post = []

# ------------------------------------------------------------------ Faden (immer mit gehaltener sperre)
func _faden() -> void:
	while not _aus:
		var t := Time.get_ticks_msec(); sperre.lock(); var n := 0
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED or _bis > 0 and t > _bis: sperre.unlock(); break
		if t - _haupt < TOT or _bis > 0:
			peer.poll(); n = _empfang()
			if t - _lebt_t > LEBT: _lebt_t = t; for q: int in (_leute if wirt else _da): _gib(q, PackedByteArray([Paket.T_LEBT, 0]), false)
			if n > 0 and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: peer.host.flush()
			if t - _rate_t > 2000 and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED: var h := peer.host; var s := h.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) + 28.0 * h.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS); rate = s * 1000.0 / (t - _rate_t); _rate_t = t
		var viele := wirt and _leute.size() > 3; sperre.unlock(); OS.delay_usec(8000 if viele else 2000)          # ab fuenf Leuten sammelt ein kurzer Takt mehrere Zustaende in ein Datagramm, das spart ein Drittel
	if _bis > 0: sperre.lock(); peer.close(); sperre.unlock()
func _empfang() -> int:
	var n := 0; var jetzt := Time.get_ticks_usec() * .001; var ms := int(jetzt)
	while n < 2000 and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and peer.get_available_packet_count() > 0:
		n += 1; var p := peer.get_packet_peer(); var b := peer.get_packet(); var g := b.size(); gehoert[p] = ms
		if wirt:
			var f: Array = _flut.get_or_add(p, [jetzt, 0.0, 0.0]); var se := minf((jetzt - f[0]) * .001, 9.0); f[0] = jetzt; f[1] = maxf(0.0, f[1] - se * FLUT_N) + 1.0; f[2] = maxf(0.0, f[2] - se * FLUT_B) + g          # Eimer mit Loch: nach einem Funkloch darf alles auf einmal kommen
			if f[1] > FLUT_N * 2.5 or f[2] > FLUT_B * 2.5 or g > 8192:
				if f.size() == 3: f.append(true); _post.append([p, FLUT, jetzt])
				continue
		if g == 2 and b[0] == Paket.T_LEBT: continue
		if not Paket.gross(g) or b[0] != Paket.T_ZUSTAND: _post.append([p, b, jetzt]); continue
		var d := Paket.entpacke(b); if d.is_empty(): _post.append([p, MUELL, jetzt]); continue
		if wirt and not _leute.has(p): continue                                                   # sein "hallo" ist noch nicht gelesen (das eigene Spiel haengt gerade): Fahrdaten sind dann kein Muell, nur zu frueh
		if wirt:
			var nr: int = _leute[p]; b[1] = nr; d.id = nr; var z := int(d.zeit)
			for q: int in _leute: if q != p: _reiche(q, nr, b, z)
		_post.append([p, d, jetzt])
	if _post.size() > 6000: _post = _post.filter(func(x: Array) -> bool: return not x[1] is Dictionary)          # das eigene Spiel steht seit Langem: alte Fahrdaten braucht niemand mehr
	return n
## Zustand von nr an q, aber nicht oefter, als der Plan sagt. Gemessen am Stempel des Absenders, nicht an der Ankunft
func _reiche(q: int, nr: int, b: PackedByteArray, z: int) -> void:
	var ms: float = (_plan[q] as Dictionary).get(nr, 66) if _plan.has(q) else 66; var k := q * 16 + nr; var e: int = z - _zuletzt.get(k, -100000); if e >= 0 and e < ms - 9.0: return
	_zuletzt[k] = z; _gib(q, b, false)
func _gib(p: int, b: PackedByteArray, sicher: bool) -> bool:
	var q := tor(p); if q == null or q.get_state() != ENetPacketPeer.STATE_CONNECTED: return false
	peer.set_target_peer(p); peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sicher else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED; peer.put_packet(b); raus += 1; bytes += b.size(); return true
