extends SceneTree
## Armour concept sheets: renders the survivor in a concept suit at bag
## framing (front, side, back). xvfb-run godot -s res://tools/armor_concepts/render.gd -- concept=a grade=0 out=/tmp/ac

var hero: Character3D
var cam: Camera3D
var pivot: Node3D


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d


func _init() -> void:
	var vp := root
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("ff00ff") if "magenta" in OS.get_cmdline_user_args() else Color("16181d")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("50545c")
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child.call_deferred(env)
	cam = Camera3D.new()
	cam.fov = 30.0
	vp.add_child.call_deferred(cam)
	var key := DirectionalLight3D.new()
	key.light_color = Color("fff0dc")
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-35, -30, 0)
	vp.add_child.call_deferred(key)
	var fill := OmniLight3D.new()
	fill.light_color = Color("9fb8ff")
	fill.light_energy = 0.8
	fill.omni_range = 6.0
	fill.position = Vector3(1.8, 1.2, 1.6)
	vp.add_child.call_deferred(fill)
	var rim := OmniLight3D.new()
	rim.light_energy = 3.0
	rim.light_color = Color("ffd0a0")
	rim.omni_range = 4.0
	rim.position = Vector3(-0.6, 1.6, -1.4)
	vp.add_child.call_deferred(rim)
	pivot = Node3D.new()
	vp.add_child.call_deferred(pivot)
	hero = Character3D.new(load("res://assets/models/hero.glb"), 1.25)
	pivot.add_child(hero)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	hero.play(_arg("anim", "idle"), 0.0, 0.0)
	var concept := _arg("concept", "a")
	var grade := int(_arg("grade", "0"))
	ArmorConcepts.dress(hero, concept, grade)
	var tris := 0
	for n in hero.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.visible and mi.mesh:
			for si in mi.mesh.get_surface_count():
				var a := mi.mesh.surface_get_arrays(si)
				tris += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	print("TRIS ", concept, grade, " ", tris)
	for i in 4:
		await process_frame
	var out := _arg("out", "/tmp/ac")
	DirAccess.make_dir_recursive_absolute(out)
	if "battle" in OS.get_cmdline_user_args():
		# The game's camera: orthographic, almost straight down.
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 8.6 * 1280.0 / 720.0
		cam.look_at_from_position(Vector3(0, 14.2, 4.3), Vector3.ZERO)
		var floor := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(30, 30)
		floor.mesh = pm
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color("6f675c")
		floor.material_override = fm
		root.add_child(floor)
		hero.play("shoot", 0.0, 0.0)
		for i in 6:
			await process_frame
		for k in [["b1", -0.6], ["b2", 2.4]]:
			pivot.rotation.y = k[1]
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s%d_%s.png" % [out, concept, grade, k[0]])
		quit()
		return
	var eye := Vector3(0, 0.78, 3.55)
	var at := Vector3(0, 0.6, 0)
	if "zoom" in OS.get_cmdline_user_args():
		eye = Vector3(0, 1.3, 1.7)
		at = Vector3(0, 1.05, 0)
	cam.transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	var yaws := {"front": 0.35, "side": 1.57, "back": PI + 0.35}
	for k in yaws:
		pivot.rotation.y = yaws[k]
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s%d_%s.png" % [out, concept, grade, k])
	quit()
