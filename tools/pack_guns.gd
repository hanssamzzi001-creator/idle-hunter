extends SceneTree
## Packs the CC0 gun models ("Free CC0 Guns & Explosives Pack",
## 3dmodelscc0.itch.io) into one small mesh each for the survivor's hands:
## all parts merged in place (they already lie along Z, muzzle at -Z), the
## colour texture shrunk to 256 px (no normal/roughness maps).
##   godot --headless --path . -s res://tools/pack_guns.gd -- <src dir> [info]
## Writes res://assets/models/guns/<name>.res

const OUT := "res://assets/models/guns/"
## [source file, out name, parts left out]
const JOBS := [
	["i_AK47.glb", "ak47", []],
	["i_AK47.glb", "ak47_nomag", ["Magazine"]],  # for drum / custom magazines
	["i_M4A1.glb", "m4a1", []],
	["i_M4A1.glb", "m4a1_nomag", ["Magazine"]],
	["i_Makarov.glb", "makarov", ["Magazine"]],  # spare magazine laid beside it
	["i_Luger.glb", "luger", ["Clip"]],
	["i_Grease_Gun.glb", "grease", []],
	["i_Suomi_KP.glb", "suomi", []],
	["i_Shotgun.glb", "pump", []],
	["i_Sniper.glb", "sniper", []],
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0]
	var info := "info" in args
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for j in JOBS:
		_pack(dir.path_join(j[0]), j[1], j[2], info)
	quit()


func _pack(path: String, out_name: String, skip: Array, info: bool) -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		print("fail ", path)
		return
	var root := doc.generate_scene(st)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tex: Texture2D = null
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := _xf(m, root)
		if info:
			print("   ", m.name, " ", (xf * m.mesh.get_aabb()).position, (xf * m.mesh.get_aabb()).size)
		if str(m.name) in skip:
			continue
		for s in m.mesh.get_surface_count():
			tool.append_from(m.mesh, s, xf)
			var mat := m.get_active_material(s) as BaseMaterial3D
			if mat and mat.albedo_texture and tex == null:
				tex = mat.albedo_texture
	var mesh := tool.commit()
	print(out_name, " aabb ", mesh.get_aabb())
	if info:
		return
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.55
	mat.metallic = 0.35
	if tex:
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		mat.albedo_texture = ImageTexture.create_from_image(img)
	mesh.surface_set_material(0, mat)
	ResourceSaver.save(mesh, OUT + out_name + ".res", ResourceSaver.FLAG_COMPRESS)
	root.free()


func _xf(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D()
	var c: Node = n
	while c and c != root:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t
