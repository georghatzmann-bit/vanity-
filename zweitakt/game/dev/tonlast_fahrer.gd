extends "res://scripts/core/selbsttest.gd"
## Nur der Autopilot aus dem Selbsttest, ohne dessen Pruefungen (fuer test_tonlast.gd)
func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS; _alt = Game.player.global_position; _faehrt = true; _weiter()
