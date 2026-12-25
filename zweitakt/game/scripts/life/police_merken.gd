extends RefCounted
## FAHNDUNG: Wer abgehauen ist und in den naechsten zehn Minuten noch genauso aussieht, wird wiedererkannt.
## Verglichen wird, was ein Polizist sieht: Moped (Typ und Farbe), Jacke, Hose, Helm.
## Umziehen, umlackieren, anderes Moped oder abstellen und zu Fuss weg: dann passt die Beschreibung nicht mehr.
const DAUER := 600.0
var bis := 0.0; var bild := {}; var akte: Array[Dictionary] = []; var grund := {}
var _t := 0.0; var _blick := 0.0; var _passt := 0.0; var _schild := false

static func _hol(d: Variant, k: String, sonst: Variant = "") -> Variant: return d.get(k, sonst) if d is Dictionary else sonst
## So sieht er gerade aus. Fehlende Angaben bleiben leer
static func aussehen(b: Node3D) -> Dictionary:
	var s: Dictionary = Game.state; var o := {moped = str(s.get("current", "")), farbe = "", jacke = "", hose = "", helm = str(s.get("helm", "")), schild = ""}
	var cfg: Variant = b.get("cfg") if b else null
	if not cfg is Dictionary: cfg = _hol(s.get("bikes"), o.moped, {})
	o.farbe = str(_hol(cfg, "colors", "")); o.schild = "" if str(_hol(_hol(cfg, "parts", {}), "kennzeichen", "")).ends_with("_ohne") else str(_hol(_hol(cfg, "kennzeichen", {}), "text", ""))
	var f: Variant = s.get("figur")                               # Kleidung (rider.gd aussehen): Jacke, Hose, Helm
	if f is Dictionary: o.jacke = str(f.get("jacke", "")); o.hose = str(f.get("hose", "")); o.helm = "%s %s %s" % [f.get("helm_art", o.helm), f.get("helm", ""), f.get("helm2", "")]
	return o

func merken(b: Node3D, liste: Array, g: Dictionary) -> void: bild = aussehen(b); bis = DAUER; akte.assign(liste.duplicate(true)); grund = g.duplicate(); _blick = 0.0
func vergessen() -> void: bis = 0.0; bild = {}; akte.clear(); grund = {}; _blick = 0.0
func aktiv() -> bool: return bis > 0.0
## Wie gut passt die Beschreibung? 0..1
static func gleich(x: Dictionary, y: Dictionary) -> float:
	if x.is_empty() or y.is_empty(): return 0.0
	var g := 0.0
	if x.moped == y.moped: g += 0.45 if x.farbe == y.farbe else 0.2
	if x.jacke == y.jacke and x.hose == y.hose: g += 0.35
	if x.helm == y.helm: g += 0.2
	return g
## 10-mal je Sekunde. sieht/d = eine Streife hat ihn im Blick, so weit weg. true = erkannt
func schau(b: Node3D, sieht: bool, d: float, dt: float) -> bool:
	if bis <= 0.0: return false
	bis -= dt
	if bis <= 0.0: vergessen(); return false
	if not sieht or d > 38.0 or b == null: _blick = maxf(0.0, _blick - dt * 0.5); return false
	_t -= dt
	if _t <= 0.0: _t = 1.0; var a := aussehen(b); _passt = gleich(bild, a); _schild = str(a.schild) != "" and a.schild == bild.schild
	if _passt < 0.75 and not (d < 12.0 and _schild): _blick = 0.0; return false                      # ganz nah liest er das Kennzeichen
	_blick += dt * (1.6 if d < 16.0 else 1.0); return _blick > 1.6
