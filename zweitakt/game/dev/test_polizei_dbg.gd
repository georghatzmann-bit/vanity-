extends "res://dev/test_polizei.gd"
var an := false; var gef := false
func _process(_d: float) -> bool:
	if pol and is_instance_valid(pol) and not gef:
		for w in pol.wagen:
			if is_nan(w.p.x) or is_nan(w.h.x) or is_nan(w.v) or is_nan(w._wunsch) or is_nan(w.lenk) or is_nan(w.s) or w.s < 0 or w.s > w.linie.n():
				gef = true; print("NAN: ", w.name, " p ", w.p, " h ", w.h, " v ", w.v, " a ", w.a, " wunsch ", w._wunsch, " lenk ", w.lenk, " gier ", w.gier, " s ", w.s, " fern ", w.fern, " wendet ", w.wendet, " rueck ", w.rueck, " versatz ", w.versatz, w._vz, " luft ", w.luft, " n ", w.linie.n(), " parken ", w.parken, " hub ", w._hub, " halt_s ", w._halt_s, " folge ", w.folge, " ids ", w.linie.ids.slice(0, 5), " p0 ", w.linie.p.slice(0, 4))
				quit(2)
	return false
