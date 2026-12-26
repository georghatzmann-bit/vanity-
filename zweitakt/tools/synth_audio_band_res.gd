extends SceneTree
## Macht aus den gebauten band_*.wav (tools/synth_audio_band.py, rund 10 MB je Satz) fertige, klein gepackte Klangdateien band_*.res (rund 2 MB) fuer das Spiel.
## Aufruf: godot --headless --path game --script ../tools/synth_audio_band_res.gd -- <Ordner mit band_*.wav> [Zielordner]
func _init() -> void:
	var a := OS.get_cmdline_user_args(); var von := a[0]; var nach := a[1] if a.size() > 1 else "res://assets/audio/motor"; var n := 0
	for f in DirAccess.get_files_at(von):
		if not (f.begins_with("band_") and f.ends_with(".wav")): continue
		var w := AudioStreamWAV.load_from_file(von.path_join(f), {"compress/mode": 2, "edit/trim": false, "edit/normalize": false, "edit/loop_mode": 1}); var z := nach.path_join(f.get_basename() + ".res")
		if FileAccess.file_exists(z): DirAccess.remove_absolute(ProjectSettings.globalize_path(z))          # neu anlegen, nie an Ort und Stelle: Dateien koennen Hardlinks sein
		var e := ResourceSaver.save(w, z); n += 1; print("%s: %d Werte/s, %.2f MB, Fehler %d" % [z.get_file(), w.mix_rate, w.data.size() / 1e6, e])
	print("fertig: ", n); quit()
