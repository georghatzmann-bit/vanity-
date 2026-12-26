extends Node
## NEUE VERSION DA? Beim Start fragt das Spiel einmal im Hintergrund dieselbe Datei wie der Launcher (manifest.json auf GitHub) und liest daraus nur die Versionsnummer.
## main.gd legt den Knoten beim Start an. Das Laden wartet nie darauf: eigener Faden (net/holen.gd), nach FRIST Sekunden ist Schluss, ohne Internet passiert nichts. Geschickt wird nichts ueber den Spieler.
##   Fassung.neueste            "" = nichts Neueres bekannt, sonst z. B. "0.2.3"  ·  Fassung.meine() -> "0.2.2"  ·  neu_da(version) kommt hoechstens einmal
##   Fassung.streit(andere)     ein Satz, wenn zwei verschiedene Fassungen zusammen fahren wollen (andere = Paket.PROTO des anderen, 0 = sagt es nicht, also alt)
##   Fassung.oeffne_launcher()  startet den Launcher und beendet das Spiel (er kann es sonst nicht erneuern); findet es keinen, geht die Seite zum Laden auf
## Der Hinweis selbst ist ui/neuversion.gd. Startet der Launcher das Spiel, haengt er --launcher=PFAD an: Dann ist der Pfad bekannt (user://launcher.txt), und der Hinweis kommt beim Start nicht noch einmal.
signal neu_da(version: String)
const Paket := preload("res://scripts/net/paket.gd"); const Holen := preload("res://scripts/net/holen.gd")
const ADRESSE := "https://github.com/georghatzmann-bit/vanity-/releases/download/zweitakt/manifest.json"          ## basis/fest aus installer/paket.json
const SEITE := "https://github.com/georghatzmann-bit/vanity-/releases/tag/zweitakt"                                ## seite aus installer/paket.json
const NAME := "ZWEITAKT-Launcher.exe"
const MERK := "user://launcher.txt"
const FRIST := 6.0
const NEU := "Neue Version da. Bitte im Launcher aktualisieren."
const ALT := "Dein Freund hat eine ältere Version. Er muss sie im Launcher aktualisieren."
static var neueste := ""
var ergebnis := ""                               ## Tests und Protokoll: "" laeuft noch | "neu" | "gleich" | "nichts"
var _h: Holen; var _gezeigt := false; var _t := 0.0

static func meine() -> String: return str(ProjectSettings.get_setting("application/config/version", "0"))
## Ist a neuer als b? "0.2.10" ist neuer als "0.2.9", "0.3" neuer als "0.2.9"
static func neuer(a: String, b: String) -> bool:
	var x := a.split("."); var y := b.split(".")
	for i in maxi(x.size(), y.size()): var p := int(x[i]) if i < x.size() else 0; var q := int(y[i]) if i < y.size() else 0; if p != q: return p > q
	return false
static func streit(andere: int) -> String: return NEU if andere > Paket.PROTO else ALT
static func veraltet() -> bool: return neueste != "" and neuer(neueste, meine())
static func vom_launcher() -> bool: return Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--launcher"))
static func _arg(n: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with(n + "="): return a.trim_prefix(n + "=")
	return ""

func _ready() -> void:
	name = "fassung"; add_to_group("fassung"); process_mode = Node.PROCESS_MODE_ALWAYS; _merken(_arg("--launcher")); var wo := _arg("--fassung")
	if wo == "" and (OS.has_feature("editor") or DisplayServer.get_name() == "headless" or Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--selbsttest"))): ergebnis = "nichts"; return
	frage(wo if wo != "" else ADRESSE)
func frage(adresse: String) -> void:
	ergebnis = ""; if is_instance_valid(_h): _h.queue_free()
	_h = Holen.new(); _h.frist = FRIST; _h.umwege = 6; _h.grenze = 2 << 20; add_child(_h); _h.request_completed.connect(_antwort)
	if _h.request(adresse + "?t=%x" % (Time.get_ticks_usec() ^ randi()), ["User-Agent: ZWEITAKT", "Cache-Control: no-cache"]) != OK: _fertig("nichts")
func _antwort(r: int, code: int, _kopf: PackedStringArray, b: PackedByteArray) -> void:
	var v := lies(b.get_string_from_utf8()) if r == HTTPRequest.RESULT_SUCCESS and code == 200 else ""
	if v == "": _fertig("nichts"); return
	if not neuer(v, meine()): _fertig("gleich"); return
	neueste = v; _fertig("neu"); neu_da.emit(v)
func _fertig(was: String) -> void:
	ergebnis = was; if is_instance_valid(_h): _h.queue_free(); _h = null
	print("[Version] %s, im Netz: %s" % [meine(), {neu = neueste, gleich = "nichts Neueres"}.get(was, "nicht zu erfahren")])
## Nur die Nummer zaehlt, alles andere in der Datei geht das Spiel nichts an
static func lies(text: String) -> String:
	var j := JSON.new(); if text.length() < 2 or j.parse(text) != OK or not j.data is Dictionary: return ""
	var v: Variant = j.data.get("version"); var re := RegEx.create_from_string("^\\d{1,4}(\\.\\d{1,4}){1,3}$"); return v if v is String and re.search(v) else ""

## Den Hinweis erst zeigen, wenn das Hauptmenue wirklich da ist und niemand gerade etwas anderes offen hat. Einmal je Start
func _process(dt: float) -> void:
	if _gezeigt or ergebnis != "neu" or vom_launcher(): return
	_t -= dt; if _t > 0.0: return
	_t = .3; var u := get_tree().get_first_node_in_group("ui"); if u == null or u.get("_laden") != null or u.im_spiel or u.dialog_offen(): return
	var o: Control = u.oberster(); if o == null or o.name != "menue": return
	_gezeigt = true; u.oeffne("neuversion", {})

# ------------------------------------------------------------------ Launcher finden
static func _merken(p: String) -> void:
	if p == "" or not _gut(p): return
	var f := FileAccess.open(MERK, FileAccess.WRITE); if f: f.store_string(p)
## Nur unser Launcher wird je gestartet, auch als "ZWEITAKT-Launcher (1).exe" aus den Downloads
static func _gut(p: String) -> bool: return RegEx.create_from_string("^(?i)zweitakt-launcher ?(\\(\\d+\\))?\\.exe$").search(p.get_file()) != null and p.is_absolute_path() and FileAccess.file_exists(p)
## Wo er liegen kann, der Reihe nach: hat er selbst gesagt · ein Ordner ueber dem Spiel (so richtet er es ein) · daneben · sein ueblicher Ordner · Eintrag in Windows · Startmenue und Desktop · Downloads
static func launcher() -> String:
	var l: Array[String] = [_arg("--launcher")]; if FileAccess.file_exists(MERK): l.append(FileAccess.get_file_as_string(MERK).strip_edges())
	var hier := OS.get_executable_path().get_base_dir(); l.append_array([hier.get_base_dir().path_join(NAME), hier.path_join(NAME)])
	var lokal := OS.get_environment("LOCALAPPDATA").replace("\\", "/"); if lokal != "": l.append(lokal + "/Programs/ZweitaktHeimsheim/" + NAME)
	for p in l: if p != "" and _gut(p): return p
	if OS.get_name() == "Windows":
		var aus := []; OS.execute("reg", ["query", "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\ZweitaktHeimsheim", "/v", "InstallLocation"], aus)
		if aus.size(): var t := str(aus[0]).get_slice("REG_SZ", 1).get_slice("\n", 0).strip_edges(); if t != "" and _gut(t.replace("\\", "/").path_join(NAME)): return t.replace("\\", "/").path_join(NAME)
		for o: String in [OS.get_environment("APPDATA").replace("\\", "/") + "/Microsoft/Windows/Start Menu/Programs", OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)]: if FileAccess.file_exists(o.path_join("ZWEITAKT HEIMSHEIM.lnk")): return o.path_join("ZWEITAKT HEIMSHEIM.lnk")
	for o in [OS.SYSTEM_DIR_DOWNLOADS, OS.SYSTEM_DIR_DESKTOP]: var p := OS.get_system_dir(o).path_join(NAME); if _gut(p): return p
	return ""
## -> "launcher" (laeuft, das Spiel geht zu) oder "seite" (im Browser)
static func oeffne_launcher(baum: SceneTree = null) -> String:
	var p := launcher(); var an := false
	if p.ends_with(".lnk"): an = OS.shell_open(p) == OK
	elif p != "": an = OS.create_process(p, []) > 0
	if not an: OS.shell_open(SEITE); return "seite"
	if baum: _schluss(baum)
	return "launcher"
static func _schluss(baum: SceneTree) -> void: await baum.create_timer(.8, true, false, true).timeout; baum.root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
