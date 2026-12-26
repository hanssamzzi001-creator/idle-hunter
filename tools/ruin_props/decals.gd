extends SceneTree
## Shoots small litter from straight above onto one sheet of 4 x 4 pictures
## with a clear ground. decals.py then adds the drawn ones and the shadows.
##
## godot --path . --rendering-driver opengl3 --script tools/ruin_props/decals.gd -- MODELS_DIR TEX_DIR OUT.png
## MODELS_DIR: one folder per Poly Haven model (NAME/NAME.gltf, 1k).
## TEX_DIR: the output of textures.py.

const CELL := 1.4
var r := RandomNumberGenerator.new()
var stage := Node3D.new()
var dir := ""
var texdir := ""
var kept := {}


func _init() -> void:
	r.seed = 5
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	texdir = a[1]
	var vp := SubViewport.new()
	vp.size = Vector2i(2048, 2048)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(stage)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = CELL * 4.0
	cam.position = Vector3(0, 10, 0)
	cam.rotation = Vector3(-PI / 2.0, 0, 0)
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.05, -0.8, 0)
	sun.light_energy = 0.5
	sun.shadow_enabled = true
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.42
	vp.add_child(env)
	_fill()
	_shoot(vp, a[2])


func _shoot(vp: SubViewport, out: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	quit()


## A point in cell `c`, `f` of the way to its rim at most, thinning outwards.
func spot(c: int, f := 0.78) -> Vector3:
	var p := Vector2.from_angle(r.randf() * TAU) * pow(r.randf(), 0.62) * CELL * 0.5 * f
	return Vector3((c % 4 - 1.5) * CELL + p.x, 0, (int(c / 4.0) - 1.5) * CELL + p.y)


func model(n: String) -> Dictionary:
	if not kept.has(n):
		var d := GLTFDocument.new()
		var s := GLTFState.new()
		d.append_from_file("%s/%s/%s.gltf" % [dir, n, n], s)
		var sc := d.generate_scene(s)
		var l := {}
		for m in sc.find_children("*", "MeshInstance3D", true, false):
			l[str(m.name)] = m
		kept[n] = l
	return kept[n]


## Puts a part of a model down at `at`, its middle on the spot.
func put(n: String, part: String, at: Vector3, b: Basis, tint := Color.WHITE) -> void:
	for k in model(n):
		if not k.contains(part):
			continue
		var src: MeshInstance3D = kept[n][k]
		var m := MeshInstance3D.new()
		m.mesh = src.mesh
		for i in src.mesh.get_surface_count():
			var mt := src.mesh.surface_get_material(i).duplicate() as BaseMaterial3D
			mt.albedo_color = tint
			mt.metallic = 0.0
			mt.metallic_texture = null
			mt.roughness = 1.0
			m.set_surface_override_material(i, mt)
		var bb := src.mesh.get_aabb()
		m.transform = Transform3D(b, at - b * bb.get_center() + Vector3(0, 0.08, 0))
		stage.add_child(m)


func mat(t: String, col: Color, k := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if t != "":
		m.albedo_texture = ImageTexture.create_from_image(Image.load_from_file("%s/%s.jpg" % [texdir, t]))
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * k
		m.uv1_offset = Vector3(r.randf(), r.randf(), r.randf())
	m.albedo_color = col
	m.roughness = 1.0
	return m


## A block with knocked-off corners.
func lump(sz: Vector3, at: Vector3, b: Basis, m: Material, rough := 0.12) -> void:
	var pts := PackedVector3Array()
	for i in 8:
		var c := Vector3((i & 1) - 0.5, ((i >> 1) & 1) - 0.5, ((i >> 2) & 1) - 0.5) * sz
		for ax in 3:
			var q := c
			q[ax] -= signf(c[ax]) * minf(sz[ax] * 0.45, r.randf_range(0.02, 1.0) * rough * sz[sz.max_axis_index()])
			pts.append(q)
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	# The hull's faces, from a plain search: 24 points only.
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		for j in range(i + 1, 24):
			for k in range(j + 1, 24):
				var n := (pts[j] - pts[i]).cross(pts[k] - pts[i])
				if n.length_squared() < 1e-14:
					continue
				n = n.normalized()
				var lo := 0.0
				var hi := 0.0
				for p in pts:
					var d := n.dot(p - pts[i])
					lo = minf(lo, d)
					hi = maxf(hi, d)
				if lo < -1e-5 and hi > 1e-5:
					continue
				if hi > 1e-5:
					n = -n
				var tri := [i, k, j] if (pts[k] - pts[i]).cross(pts[j] - pts[i]).dot(n) < 0.0 else [i, j, k]
				for q in tri:
					s.set_normal(n)
					s.add_vertex(pts[q])
	var mi := MeshInstance3D.new()
	mi.mesh = s.commit()
	mi.material_override = m
	mi.transform = Transform3D(b, at)
	stage.add_child(mi)


func yaw(tilt := 0.0) -> Basis:
	return Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(-tilt, tilt)) * Basis(Vector3.BACK, r.randf_range(-tilt, tilt))


## Tiny crumbs that tie a cell together.
func crumbs(c: int, n: int, t: String, cols: Array, k := 0.045) -> void:
	for i in n:
		var z := r.randf_range(0.25, 1.0) * k
		lump(Vector3(z * r.randf_range(0.8, 1.8), z, z), spot(c, 0.95), yaw(0.5), mat(t, cols[r.randi() % cols.size()]), 0.3)


func _fill() -> void:
	var reds := [Color("b06a50"), Color("9a5a46"), Color("c08468"), Color("8a5444"), Color("b89a88")]
	var greys := [Color("c4c0b8"), Color("a8a49c"), Color("908c86"), Color("b8b2a6")]
	# 0, 1: bricks, many and few.
	for c in 2:
		for i in [26, 12][c]:
			var whole := r.randf() < 0.55
			lump(Vector3(0.21 if whole else r.randf_range(0.07, 0.14), 0.065, 0.1), spot(c, 0.72) + Vector3(0, r.randf() * 0.12 * (1 - c), 0), yaw(0.3), mat("dirty_concrete", reds[r.randi() % 5], 2.0), 0.07 if whole else 0.2)
		crumbs(c, 60, "dirty_concrete", reds + greys)
	# 2: broken concrete with bars.
	for i in 22:
		var z := r.randf_range(0.05, 0.19)
		lump(Vector3(z * r.randf_range(0.9, 1.8), z * 0.45, z), spot(2, 0.7), yaw(0.35), mat("dirty_concrete", greys[r.randi() % 4], 1.1), 0.42)
	for i in 5:
		lump(Vector3(r.randf_range(0.3, 0.7), 0.014, 0.014), spot(2, 0.4) + Vector3(0, 0.1, 0), yaw(0.05), mat("dirty_concrete", Color("7a4a34"), 3.0), 0.01)
	crumbs(2, 70, "dirty_concrete", greys)
	# 3: snapped boards.
	for i in 9:
		lump(Vector3(r.randf_range(0.25, 0.8), 0.022, r.randf_range(0.05, 0.1)), spot(3, 0.42) + Vector3(0, i * 0.02, 0), yaw(0.04), mat("wood_planks_dirt", [Color("c8b49c"), Color("a89480"), Color("7c6c5c"), Color("c4bcac")][r.randi() % 4], 1.4), 0.05)
	for i in 30:
		lump(Vector3(r.randf_range(0.05, 0.16), 0.01, 0.014), spot(3, 0.9), yaw(0.1), mat("wood_planks_dirt", Color("c0ac94"), 1.4), 0.1)
	# 5: papers.
	for i in 13:
		var k: String = ["a4_a", "a4_b", "a4_c", "yellow_sheet", "a4_a", "note_sheet"][r.randi() % 6]
		put("office_notepads", k, spot(5, 0.68) + Vector3(0, i * 0.012, 0), yaw(0.12), (Color("a89c88") if k == "yellow_sheet" else Color("c8c0b0")).darkened(r.randf() * 0.35))
	for i in 5:
		put("postcard_set_01", "postcard_%02d" % (1 + r.randi() % 14), spot(5, 0.75) + Vector3(0, 0.2, 0), yaw(0.1), Color("8c8478"))
	# 6: books, lying about, some open.
	for i in 11:
		put("book_encyclopedia_set_01", "book%02d" % (1 + r.randi() % 14), spot(6, 0.66) + Vector3(0, i * 0.03, 0), yaw() * Basis(Vector3.BACK, PI / 2.0) * Basis.from_scale(Vector3.ONE * 1.15), [Color("fff0e0"), Color("d06048"), Color("70a0c0"), Color("80b078"), Color("e0c080")][r.randi() % 5] * 1.7)
	for i in 3:
		put("office_notepads", "a4_b", spot(6, 0.7), yaw(0.1), Color("b8b0a0"))
	put("binder_notebook", "binder_notebook", spot(6, 0.4) + Vector3(0, 0.6, 0), yaw())
	# 7: tins and bottles.
	for i in 6:
		put("can_rusted", "can", spot(7, 0.7), yaw() * Basis(Vector3.RIGHT, PI / 2.0 if i < 4 else 0.0))
	for i in 5:
		put("wine_bottles_01", ["bordeaux", "alsace", "burgundy", "champagne", "alsace"][i], spot(7, 0.6), yaw() * Basis(Vector3.RIGHT, PI / 2.0), Color("5c7050"))
	crumbs(7, 26, "dirty_concrete", greys, 0.03)
	# 8: a crushed cardboard box and sheets of it.
	for i in 2:
		put("cardboard_box_01", "card", spot(8, 0.42), yaw() * Basis.from_scale(Vector3(1, 0.3, 1)), Color("b8a890"))
	for i in 5:
		lump(Vector3(r.randf_range(0.2, 0.42), 0.008, r.randf_range(0.12, 0.3)), spot(8, 0.55), yaw(0.08), mat("dirty_concrete", Color("b8966c"), 0.9), 0.06)
	# 9: a chair on its side.
	put("painted_wooden_chair_01", "chair", spot(9, 0.05), yaw() * Basis(Vector3.BACK, PI / 2.0), Color("a89c90"))
	for i in 5:
		lump(Vector3(r.randf_range(0.2, 0.4), 0.02, 0.03), spot(9, 0.8), yaw(0.05), mat("wood_planks_dirt", Color("b89c80"), 1.4), 0.05)
	# 10: fallen branches.
	for i in 3:
		put("dry_branches_medium_01", ["_a", "_b", "_c"][i], spot(10, 0.25) + Vector3(0, i * 0.02, 0), yaw() * Basis.from_scale(Vector3.ONE * 0.8), Color("c8b8a0"))
	# 11: smaller concrete, and a length of pipe torn out with it.
	put("modular_industrial_pipes_01", "pipe01", spot(11, 0.3) + Vector3(0, 0.05, 0), yaw() * Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(0.4, 0.8, 0.4)), Color("c8a890"))
	for i in 34:
		var z := r.randf_range(0.03, 0.13)
		lump(Vector3(z * r.randf_range(0.9, 2.0), z * 0.5, z), spot(11, 0.85), yaw(0.4), mat("dirty_concrete", greys[r.randi() % 4], 1.4), 0.45)
	crumbs(11, 60, "dirty_concrete", greys)
	# 12: a manhole.
	put("water_manhole_cover", "water_manhole", Vector3(-1.5 * CELL, 0, 1.5 * CELL), Basis.from_scale(Vector3.ONE * 1.75), Color("c8c0b8"))
	# 4 and 13..15 are drawn by decals.py: glass, cracks, a burn, leaves.
