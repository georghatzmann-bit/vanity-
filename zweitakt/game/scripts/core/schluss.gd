extends RefCounted
## BEENDEN: "Beenden", das X und Alt+F4 kommen alle hier an (main.gd _notification). Reihenfolge:
##   1. Spielstand und Einstellungen auf die Platte, zurueckgelesen und geprueft (Game.sichern_fertig)     2. Merker "sauber beendet" (startklar.gd)
##   3. Fenster weg, Ton aus     4. Freunden Tschuess sagen, Freigabe am Router loeschen: hoechstens GRUSS ms, und nur, wenn man online war     5. Ende
## Die Stadt wird NICHT abgebaut: Das sind 14.000 Knoten, Hintergrundaufgaben und 700 MB, die Windows beim Prozessende ohnehin mit einem Schlag zuruecknimmt.
## Ein zweiter Faden passt auf: Haengt nach HART ms noch etwas, macht er Schluss. Solange der Spielstand geschrieben wird, haelt er still, hoechstens aber SCHREIBEN ms (dann gilt der
## Stand davor: geschrieben wird in eine Zwischendatei, halb fertig kommt nie an die richtige Stelle).
const GRUSS := 650
const HART := 1200
const SCHREIBEN := 8000
static var laeuft := false
static var _sicher := false
static var _ab := 0
static var _waechter: Thread

static func los(main: Node) -> void:
	if laeuft: return
	laeuft = true; (load("res://scripts/core/einmal.gd") as GDScript).zu(); _ab = Time.get_ticks_msec(); _waechter = Thread.new(); _waechter.start(_wache, Thread.PRIORITY_HIGH)
	var S := load("res://scripts/core/startklar.gd") as GDScript; var g: Node = main.get_node("/root/Game"); var z := PackedInt32Array()
	if main.bike: main._remember()
	g.save()                                                            # auch ohne Moped (Laden, Menue): vorher hing das am if darueber und wurde dort uebersprungen
	S.schirm_merken(); g.save_settings()
	# Schreiben im Nebenfaden: Laesst sich die Platte Zeit (Virenscanner), geht das Fenster trotzdem gleich zu
	var th := Thread.new(); th.start(g.sichern_fertig); while th.is_alive() and _ms() < 150: OS.delay_msec(1)
	if th.is_alive(): _fenster_weg()
	th.wait_to_finish(); S.ort(""); _sicher = true; z.append(_ms())
	_fenster_weg(); z.append(_weg_ms)
	var net: Node = main.mod.get("net")
	if net and net.has_method("abschied"): net.abschied(); while _ms() < z[1] + GRUSS and not net.abschied_fertig(): OS.delay_msec(4)
	z.append(_ms()); print("[Ende] zeiten gesichert %d, Fenster weg %d, fertig %d ms" % [z[0], z[1], z[2]]); _aus()
	main.get_tree().quit()                                              # kommt nur, wenn das Betriebssystem das harte Ende verweigert

static func _ms() -> int: return Time.get_ticks_msec() - _ab
static func _aus() -> void: OS.kill(OS.get_process_id())          # Windows: TerminateProcess mit Rueckgabe 0
static func _wache() -> void:
	while _ms() < (HART if _sicher else SCHREIBEN): OS.delay_msec(10)
	print("[Ende] zeiten: der Waechter macht Schluss nach %d ms (gesichert: %s)" % [_ms(), _sicher]); _aus()

static var _weg := false; static var _weg_ms := 0
## Das Hauptfenster laesst sich in Godot nicht verstecken. Ein winziger Ausschnitt ausserhalb des Bilds macht es sofort unsichtbar (Windows zeichnet nur den Ausschnitt), das
## Minimieren gibt dem naechsten Fenster den Fokus.
static func _fenster_weg() -> void:
	if _weg: return
	_weg = true; _weg_ms = _ms(); AudioServer.set_bus_mute(0, true); if DisplayServer.get_name() == "headless": return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; DisplayServer.window_set_mouse_passthrough(PackedVector2Array([Vector2(-9, -9), Vector2(-8, -9), Vector2(-8, -8)])); DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED); _weg_ms = _ms()
