extends SceneTree
## Packs the CC0 gun models ("Free CC0 Guns & Explosives Pack",
## 3dmodelscc0.itch.io) into one small mesh each for the survivor's hands:
## all parts merged, barrel turned to -Z, muzzle at the origin's front,
## the colour texture shrunk to 256 px (no normal/roughness maps).
##   godot --headless --path . -s res://tools/pack_guns.gd -- <src dir> [info]
## Writes res://assets/models/guns/<name>.res

const OUT := "res://assets/models/guns/"
## source file -> out name (all of them already lie along Z, muzzle at -Z)
const SRC := {
	"i_AK47.glb": "ak47", "i_M4A1.glb": "m4a1", "i_Makarov.glb": "makarov", "i_Luger.glb": "luger",
	"i_Grease_Gun.glb": "grease", "i_Suomi_KP.glb": "suomi", "i_Shotgun.glb": "pump", "i_Sniper.glb": "sniper",
}
## Loose spare magazines to leave out.
const SKIP := {"i_Makarov.glb": "Magazine", "i_Luger.glb": "Clip"}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0]
	var info := "info" in args
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for f in SRC:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(dir.path_join(f), st) != OK:
			print("fail ", f)
			continue
		var root := doc.generate_scene(st)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tex: Texture2D = null
		var n := 0
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var xf := _xf(m, root)
			# The pistols come with a spare magazine laid beside them.
			if m.name == SKIP.get(f, ""):
				continue
			if info:
				print("   ", m.name, " ", (xf * m.mesh.get_aabb()).position, (xf * m.mesh.get_aabb()).size)
			for s in m.mesh.get_surface_count():
				tool.append_from(m.mesh, s, xf)
				n += 1
				var mat := m.get_active_material(s) as BaseMaterial3D
				if mat and mat.albedo_texture and tex == null:
					tex = mat.albedo_texture
		var mesh := tool.commit()
		var box := mesh.get_aabb()
		print(f, " surfaces ", n, " aabb ", box.position, " size ", box.size, " tex ", tex.get_size() if tex else Vector2.ZERO)
		if info:
			continue
		# Longest axis = barrel. Rotate it onto Z, centre, keep raw scale;
		# the game scales by length and flips if needed.
		var sz := box.size
		var basis := Basis()
		if sz.x >= sz.y and sz.x >= sz.z:
			basis = Basis(Vector3.UP, PI / 2)  # X -> -Z
		elif sz.y > sz.z:
			basis = Basis(Vector3.RIGHT, -PI / 2)
		var centre := box.get_center()
		var t2 := SurfaceTool.new()
		t2.begin(Mesh.PRIMITIVE_TRIANGLES)
		t2.append_from(mesh, 0, Transform3D(basis, basis * -centre))
		var out := t2.commit()
		var mat := StandardMaterial3D.new()
		mat.roughness = 0.55
		mat.metallic = 0.35
		if tex:
			var img := tex.get_image()
			if img.is_compressed():
				img.decompress()
			img.resize(256, 256, Image.INTERPOLATE_LANCZOS)
			mat.albedo_texture = ImageTexture.create_from_image(img)
		out.surface_set_material(0, mat)
		ResourceSaver.save(out, OUT + SRC[f] + ".res", ResourceSaver.FLAG_COMPRESS)
		print("  -> ", SRC[f], " ", out.get_aabb().size)
	quit()


func _xf(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D()
	var c: Node = n
	while c and c != root:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t
