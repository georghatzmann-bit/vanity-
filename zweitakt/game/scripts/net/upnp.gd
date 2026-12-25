extends RefCounted
## PORTFREIGABE per UPnP, im eigenen Thread (die Suche dauert ein paar Sekunden).
##   signal fertig(ok, ip, grund)   grund: "" | "kein_router" | "verboten" | "cgnat"
##   lass() = nicht mehr gebraucht, ohne zu warten · ruht() -> bool: kein Faden mehr unterwegs
##   oeffne(port) · schliesse() · Ergebnis kommt im Hauptthread an
signal fertig(ok: bool, ip: String, grund: String)
const Code := preload("res://scripts/net/code.gd")
var _th: Thread; var _u: UPNP; var _port := 0; var _offen := false
func oeffne(port: int) -> void:
	_warte(); _port = port; _th = Thread.new(); _th.start(_suche.bind(port))
func _suche(port: int) -> void:
	var u := UPNP.new(); var r := u.discover(2200, 2, "InternetGatewayDevice")
	if r != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway(): _melde.call_deferred(null, false, "", "kein_router"); return
	var ip := u.query_external_address(); var m := u.add_port_mapping(port, port, "Zweitakt Heimsheim", "UDP", 14400)
	if m != UPNP.UPNP_RESULT_SUCCESS: m = u.add_port_mapping(port, port, "Zweitakt Heimsheim", "UDP", 0)         # manche Router koennen nur "fuer immer"
	if m != UPNP.UPNP_RESULT_SUCCESS: _melde.call_deferred(null, false, ip, "verboten"); return
	if Code.art(ip) != "netz": u.delete_port_mapping(port, "UDP"); _melde.call_deferred(null, false, ip, "cgnat"); return      # der Anbieter teilt sich eine Adresse mit vielen
	_melde.call_deferred(u, true, ip, "")
func _melde(u: UPNP, ok: bool, ip: String, grund: String) -> void: 
	_u = u; _offen = ok; if _egal: schliesse()
	else: fertig.emit(ok, ip, grund)
var _egal := false
func ruht() -> bool:
	if _th and _th.is_started() and not _th.is_alive(): _th.wait_to_finish()
	return _th == null or not _th.is_started()
func lass() -> void: _egal = true; if ruht(): schliesse()
func _warte() -> void: if _th and _th.is_started(): _th.wait_to_finish()
func schliesse() -> void:
	_warte(); if _offen and _u: var u := _u; var p := _port; _th = Thread.new(); _th.start(func() -> void: u.delete_port_mapping(p, "UDP"))
	_offen = false; _u = null
func ende() -> void: schliesse(); _warte()
