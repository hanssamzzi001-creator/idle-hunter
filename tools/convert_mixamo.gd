extends SceneTree
## Packs a Mixamo character and its animation FBX files into one GLB.
## Run from the repo root:
##   godot --headless -s res://tools/convert_mixamo.gd -- <out.glb> <skin.fbx> <name>=<anim.fbx> ...
## Name suffixes: "!" keeps the hips' sideways motion (deaths, falls);
## everything else is made in place. Textures are shrunk to 1024 px for phones.
## Raw Mixamo FBX files must not be redistributed, so only the packed GLB
## goes into the repository.

const MAX_TEX := 1024


func _load(path: String) -> Node:
	var doc := FBXDocument.new()
	var state := FBXState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("Cannot read %s (%d)" % [path, err])
		return null
	return doc.generate_scene(state)


func _in_place(anim: Animation, keep_motion: bool) -> void:
	for i in anim.get_track_count():
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		if not str(anim.track_get_path(i)).ends_with("Hips"):
			continue
		if keep_motion:
			continue
		var first: Vector3 = anim.track_get_key_value(i, 0)
		for k in anim.track_get_key_count(i):
			var v: Vector3 = anim.track_get_key_value(i, k)
			anim.track_set_key_value(i, k, Vector3(first.x, v.y, first.z))


func _shrink_textures(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null:
				continue
			for p in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "emission_texture", "ao_texture"]:
				var tex := mat.get(p) as Texture2D
				if tex == null:
					continue
				var img := tex.get_image()
				if img == null:
					continue
				if img.is_compressed():
					img.decompress()
				if img.get_width() > MAX_TEX or img.get_height() > MAX_TEX:
					var f := float(MAX_TEX) / maxf(img.get_width(), img.get_height())
					img.resize(int(img.get_width() * f), int(img.get_height() * f), Image.INTERPOLATE_LANCZOS)
				mat.set(p, ImageTexture.create_from_image(img))


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("usage: <out.glb> <skin.fbx> name=anim.fbx ...")
		quit(1)
		return
	var out := args[0]
	var root := _load(args[1])
	var player: AnimationPlayer = root.get_node("AnimationPlayer")
	var lib := AnimationLibrary.new()
	for pair in args.slice(2):
		var parts := pair.split("=")
		var anim_name := parts[0]
		var keep := anim_name.ends_with("!")
		anim_name = anim_name.trim_suffix("!")
		var src := _load(parts[1])
		var src_player: AnimationPlayer = src.get_node("AnimationPlayer")
		var anim := src_player.get_animation("mixamo_com").duplicate(true) as Animation
		_in_place(anim, keep)
		lib.add_animation(anim_name, anim)
		src.free()
		print("  + ", anim_name, " (", snappedf(anim.length, 0.01), "s)")
	for lib_name in player.get_animation_library_list():
		player.remove_animation_library(lib_name)
	player.add_animation_library("", lib)
	_shrink_textures(root)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, out)
	print("wrote ", out, " err=", err)
	root.free()
	quit(err)
