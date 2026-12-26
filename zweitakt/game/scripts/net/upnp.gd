extends RefCounted
## PORTFREIGABE per UPnP, im eigenen Faden (die Suche dauert ein paar Sekunden, das Loeschen bei einem stummen Router auch). Hier wartet nie jemand darauf:
## oeffne und schliesse legen nur einen Auftrag hin, ein Faden arbeitet sie der Reihe nach ab und hoert dann auf.
##   signal fertig(ok, ip, grund)   grund: "" | "kein_router" | "verboten" | "cgnat"
##   oeffne(port) · schliesse() · lass() = nicht mehr gebraucht · ruht() -> bool: kein Faden mehr unterwegs · Ergebnis kommt im Hauptthread an
##   ende()  nur fuer den langsamen Weg hinaus (Pruefstaende mit quit()): wartet auf alle Faeden. Das Spiel selbst geht ueber core/schluss.gd zu und wartet hoechstens kurz
signal fertig(ok: bool, ip: String, grund: String)
const Code := preload("res://scripts/net/code.gd")
static var stumm := 0                      ## nur core/endeprobe.gd: ein Router, der sich so viele ms Zeit laesst
static var _leben: Array = []              ## haelt fest, wessen Faden noch laeuft: Wird das Objekt vorher vergessen, rechnet er sonst ins Leere
var _th: Thread; var _m := Mutex.new(); var _plan: Array = []; var _laeuft := false; var _egal := false
var _u: UPNP; var _offen := 0              ## gehoeren dem Faden: Router und freigegebener Anschluss
func oeffne(port: int) -> void: _egal = false; _auftrag(port)
func schliesse() -> void:
	_egal = true; _m.lock(); _plan.clear(); var noetig := _laeuft or _offen > 0; _m.unlock(); if noetig: _auftrag(0)
func lass() -> void: schliesse()
func ruht() -> bool:
	_m.lock(); var l := _laeuft; _m.unlock(); if l: return false
	if _th and _th.is_started(): _th.wait_to_finish()          # ist schon draussen, das kostet nichts
	_leben.erase(self); return true
func ende() -> void:
	schliesse(); if not self in _leben: _leben.append(self)
	for u: RefCounted in _leben.duplicate(): u._warte()
	_leben.clear()
func _warte() -> void: if _th and _th.is_started(): _th.wait_to_finish()
func _auftrag(port: int) -> void:
	_m.lock(); _plan.append(port); var los := not _laeuft; _laeuft = true; _m.unlock(); if not los: return
	_warte(); if not self in _leben: _leben.append(self)
	_th = Thread.new(); _th.start(_arbeite)
	for u: RefCounted in _leben.duplicate(): if u != self: u.ruht()
func _arbeite() -> void:
	while true:
		_m.lock(); if _plan.is_empty(): _laeuft = false; _m.unlock(); return
		var port: int = _plan.pop_front(); _m.unlock()
		if port > 0: _suche(port)
		else: _loesche()
func _loesche() -> void:
	if stumm > 0: OS.delay_msec(stumm)
	if _offen > 0 and _u: _u.delete_port_mapping(_offen, "UDP")
	_offen = 0; _u = null
func _suche(port: int) -> void:
	if stumm > 0: OS.delay_msec(300); _offen = port; return
	var u := UPNP.new(); var r := u.discover(2200, 2, "InternetGatewayDevice"); if _egal: return          # inzwischen ist die Runde vorbei
	if r != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway(): _melde.call_deferred(false, "", "kein_router"); return
	var ip := u.query_external_address(); var m := u.add_port_mapping(port, port, "Zweitakt Heimsheim", "UDP", 14400)
	if m != UPNP.UPNP_RESULT_SUCCESS: m = u.add_port_mapping(port, port, "Zweitakt Heimsheim", "UDP", 0)         # manche Router koennen nur "fuer immer"
	if m != UPNP.UPNP_RESULT_SUCCESS: _melde.call_deferred(false, ip, "verboten"); return
	if Code.art(ip) != "netz": u.delete_port_mapping(port, "UDP"); _melde.call_deferred(false, ip, "cgnat"); return      # der Anbieter teilt sich eine Adresse mit vielen
	_u = u; _offen = port; _melde.call_deferred(true, ip, "")
func _melde(ok: bool, ip: String, grund: String) -> void: if not _egal: fertig.emit(ok, ip, grund)
