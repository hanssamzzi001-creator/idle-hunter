extends SceneTree
## Renders the bag gun icons (assets/ui/gear/<kind>_g0..8.png, 640x256,
## transparent) from GunKit, so the icons match the gun in the hero's hands.
## Needs a GPU context:
##   xvfb-run godot --path . --rendering-driver opengl3 -s res://tools/render_gun_icons.gd [-- kind=rifle]

const KINDS := ["rifle", "pistol", "smg", "shotgun", "lmg", "sniper", "flame", "gl"]
const SIZE := Vector2i(640, 256)


func _init() -> void:
	var only := ""
	var out := "res://assets/ui/gear"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("kind="):
			only = a.substr(5)
		if a.begins_with("out="):
			out = a.substr(4)
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	e.ambient_light_energy = 0.55
	we.environment = e
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	vp.add_child(key)
	key.look_at_from_position(Vector3(4, 5, 1), Vector3.ZERO)
	key.light_energy = 1.2
	var fill := DirectionalLight3D.new()
	vp.add_child(fill)
	fill.look_at_from_position(Vector3(3, -1, -3), Vector3.ZERO)
	fill.light_energy = 0.35
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	vp.add_child(cam)
	cam.current = true
	for kind in KINDS:
		if only != "" and kind != only:
			continue
		for g in 9:
			var gun := GunKit.build(kind, g)
			vp.add_child(gun)
			var bb := AABB()
			var first := true
			for n in gun.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				var b := mi.transform * mi.get_aabb()
				bb = b if first else bb.merge(b)
				first = false
			var c := bb.get_center()
			# Side view, muzzle to the right, turned a little to show the top.
			cam.size = maxf(bb.size.z * 1.04, bb.size.y * 2.5 * 1.08)
			cam.look_at_from_position(c + Vector3(4.0, 0.9, -0.5), c, Vector3.UP)
			for k in 4:
				await process_frame
			var img := vp.get_texture().get_image()
			img.save_png("%s/%s_g%d.png" % [out, kind, g])
			gun.queue_free()
			await process_frame
	quit()
