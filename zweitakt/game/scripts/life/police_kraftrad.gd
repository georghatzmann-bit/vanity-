extends "res://scripts/life/police_wagen.gd"
## MOTORRADSTREIFE (ab Stufe 4): faehrt wie der Streifenwagen (police_wagen.gd), ist aber schmal, wendet auf der Stelle und kommt auch durch enge Gassen flott.
## Im Einsatz faehrt sie auch Fusswege und Pfade (langsam), Treppen und Wiesen nicht: Dort bist du sie los. Sie stellt sich nie quer.
func _init() -> void:
	super(); RADSTAND = 1.45; SPUR = 0.12; HALB = 0.42; BUG = 1.80; HECK = 0.38; LENK_MAX = 0.70; BUG_L = 1.1; LEISTUNG = 170.0; DUENN = 0.58; DANEBEN = 1.55; UE_BREIT = 1.9; UE_RAND = 0.5; ENG = 1.4; krad = true; set_meta("krad", true)
func _formen() -> void:
	for f: Array in [[Vector3(.62, .95, 1.95), Vector3(0, .62, 0)], [Vector3(.56, .75, .7), Vector3(0, 1.35, .15)]]:
		var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = f[0]; c.shape = b; c.position = f[1]; add_child(c)
