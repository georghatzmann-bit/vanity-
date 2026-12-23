extends SceneTree
func _initialize():
	var r := Node3D.new(); root.add_child(r)
	var c := Camera3D.new(); c.position = Vector3(0, 2, 6); r.add_child(c); c.look_at_from_position(Vector3(0,2,6), Vector3.ZERO)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-40, 40, 0); s.shadow_enabled = true; r.add_child(s)
	var e := WorldEnvironment.new(); var v := Environment.new(); v.background_mode = Environment.BG_SKY; v.sky = Sky.new(); v.sky.sky_material = PhysicalSkyMaterial.new(); v.tonemap_mode = Environment.TONE_MAPPER_AGX; v.ssao_enabled = true; v.ssil_enabled = true; v.ssr_enabled = true; v.glow_enabled = true; v.volumetric_fog_enabled = true; v.sdfgi_enabled = true
	e.environment = v; r.add_child(e)
	var m := MeshInstance3D.new(); m.mesh = TorusKnot() if false else SphereMesh.new(); m.position.y = 1; var mt := StandardMaterial3D.new(); mt.metallic = 1; mt.roughness = .1; m.material_override = mt; r.add_child(m)
	var p := MeshInstance3D.new(); p.mesh = PlaneMesh.new(); p.mesh.size = Vector2(40, 40); r.add_child(p)
	var t := Time.get_ticks_msec()
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]); print("ms/frame ", (Time.get_ticks_msec() - t) / 20.0, " ", RenderingServer.get_video_adapter_name()); quit()
func TorusKnot(): return null
