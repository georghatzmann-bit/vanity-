extends "res://scripts/net/net.gd"
## Nur fuer Pruefstaende: eine Runde, in die man immer sofort hineinkommt. Kein Netz, kein Gastgeber (test_startwahl.gd)
func join(ziel: String) -> bool: await get_tree().process_frame; online = true; gastgeber = false; _mein_code = ziel; return true
