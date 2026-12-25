extends SceneTree
func _initialize():
	for a in OS.get_cmdline_user_args():
		var doc := GLTFDocument.new(); var st := GLTFState.new()
		if doc.append_from_file(a, st) != OK: print("fail ", a); continue
		var root := doc.generate_scene(st)
		var tris := 0; var bb := AABB(); var first := true; var info := []
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var arr = mi.mesh.surface_get_arrays(s)
				var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				tris += ix.size() / 3
				var m = mi.mesh.surface_get_material(s)
				var tex = m.albedo_texture if m is BaseMaterial3D else null
				info.append("%s s%d tris%d tex%s skin%s" % [mi.name, s, ix.size()/3, tex.get_size() if tex else "none", mi.skin != null])
				for v in arr[Mesh.ARRAY_VERTEX]:
					var p: Vector3 = gx(mi, root) * v
					if first: bb = AABB(p, Vector3.ZERO); first = false
					else: bb = bb.expand(p)
		print(a.get_file(), " tris ", tris, " bb ", bb.position, " ", bb.end)
		for i in info: print("   ", i)
		root.queue_free()
	quit()

func gx(n: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != root.get_parent():
		if n is Node3D: t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
