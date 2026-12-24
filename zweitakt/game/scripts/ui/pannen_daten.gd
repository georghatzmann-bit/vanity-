extends RefCounted
## data/defekte.json einmal lesen (wer repariert welches Teil, Ersatzpreise): Pan.daten().teile[slot] = [Preis, "toni"|"jessi"|"olaf"]
static var _d := {}
static func daten() -> Dictionary:
	if _d.is_empty(): var x: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/defekte.json")); _d = x if x is Dictionary else {teile = {}}
	return _d
