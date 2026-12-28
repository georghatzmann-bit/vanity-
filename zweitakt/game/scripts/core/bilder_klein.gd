extends RefCounted
## Nur noch fuer Pruefstaende: erzwingt kleine Bilder oder holt die grossen zurueck. Im Spiel macht das core/bilder_lader.gd von selbst, gleich beim Laden.
const Lader := preload("res://scripts/core/bilder_lader.gd")
static func halbieren(baum: SceneTree) -> int: Lader.fest = 2; return await Lader.umstellen(baum)
static func voll(baum: SceneTree) -> void: Lader.fest = 0; await Lader.umstellen(baum)
