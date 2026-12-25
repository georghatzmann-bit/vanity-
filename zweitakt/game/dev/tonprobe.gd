extends SceneTree
## Haerteprobe fuer die Schranke in scripts/audio/waechter.gd. Nicht einzeln starten, sondern mit dev/tonprobe.sh (haelt den Tonfaden absichtlich an).
## 220 Toene bekommen in jedem Bild eine neue Lautstaerke. --ohne: ohne Tonwaechter, dann MUSS das Programm abstuerzen, sonst taugt die Probe nichts
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var sek := 60.0
	for x in a: if x.begins_with("--sek="): sek = float(x.get_slice("=", 1))
	Engine.max_fps = 144
	if not a.has("--ohne"): root.add_child.call_deferred(load("res://scripts/audio/waechter.gd").new())
	var w := AudioStreamWAV.new(); var d := PackedByteArray(); d.resize(22050); w.format = AudioStreamWAV.FORMAT_8_BITS; w.data = d; w.mix_rate = 22050; w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = 22050
	var p: Array[AudioStreamPlayer] = []
	for i in 220: var t := AudioStreamPlayer.new(); t.stream = w; root.add_child.call_deferred(t); t.play.call_deferred(); p.append(t)
	await process_frame; await process_frame; var k := 0; var ende := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < ende:
		k += 1; for t in p: t.volume_db = -10.0 + 5.0 * sin(k * .1)
		await process_frame
	print("[tonprobe] OHNE ABSTURZ, %d Bilder" % k); quit()
