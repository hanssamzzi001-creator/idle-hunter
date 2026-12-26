extends SceneTree
## Cuts one worn armour piece out of a free CC0 character model (the same
## models and cut boxes that drew the bag icons, tools/armor_art/parts.json),
## thins it to a phone budget, re-poses arm pieces from the model's A-pose
## to the hero's T-pose rest, splits it over the hero's bones and saves a
## small scene to assets/models/armor/<slot>_g<grade>.scn.
##
## godot --headless --path . -s res://tools/armor_pieces/extract.gd -- src=/dir/of/models items=helmet:0,vest:4
## Model files: see tools/armor_art/README.md (shared project folder).

const OUT := "res://assets/models/armor/"
const H := 1.85
## Triangle budget per side of the body.
const BUDGET := {"helmet": 1600, "vest": 2600, "shoulder": 700, "glove": 900, "knee": 600, "boots": 800}
## Per piece changes to the icon cut (tools/armor_art/parts.json):
## model, armcut (glove = last 27 cm of the source's left arm), skin (drop
## skin-coloured faces), top (vest top in the 1.85 m frame).
var _tint := Color(0, 0, 0, 0)
var _flat := false
var _smooth := false
# Colours a scan texture is cut down to (0 = keep): dirt specks and blotches
# read as torn paper; a few flat paint colours read as plates.
var _clean := 0

const OVERRIDE := {
	# A: the plate knight (OpenGameArt "Knight", CC0) in plain two-tone steel.
	"armor:5": {"smooth": true, "tint": Color(0.37, 0.375, 0.385)},
	"shoulder:5": {"smooth": true, "tint": Color(0.37, 0.375, 0.385)},
	"knee:5": {"front": 0.3, "tint": Color(0.37, 0.375, 0.385)},
	"boots:5": {"smooth": true, "tint": Color(0.37, 0.375, 0.385)},
	"hands:5": {"armcut": true, "smooth": true, "tint": Color(0.37, 0.375, 0.385)},
	# SS: the same knight in its own silver and gold.
	"armor:7": {"smooth": true},
	"shoulder:7": {"smooth": true},
	"knee:7": {"front": 0.3},
	"boots:7": {"smooth": true},
	"helmet:7": {"smooth": true},
	"hands:7": {"armcut": true, "smooth": true},
	"helmet:5": {"z": [-0.4, 0.4]},
	"knee:0": {"orange": true, "front": 0.3, "z": [0.0, 0.5]},
	# Back straps of the pads read as round blotches behind the knee.
	"knee:1": {"front": 0.3, "z": [0.0, 0.5]},
	"knee:2": {"front": 0.3, "z": [0.0, 0.5]},
	"knee:4": {"front": 0.3, "z": [0.0, 0.5]},
	# C, S, SSS: clean CC0 models (sf_*, octa_*), see FLAT.
	"hands:3": {"armcut": true},
	"hands:6": {"armcut": true},
	"hands:8": {"armcut": true},
	"shoulder:8": {"k": 0.6},
	"knee:3": {"front": 0.3},
	"knee:6": {"front": 0.3},
	"knee:8": {"front": 0.3},
	# The pad's side wing stood out past the leg.
	"hands:4": {"from": 2, "tint": Color(0.16, 0.165, 0.17)},
	"hands:0": {"dir": Vector3(0, 0, -1), "xmin": 0.0},
	"armor:0": {"skin": true, "top": 1.47},
}
## Clean modelled sources: cut with their own UVs and texture (no thinning
## or bake). pknight = flat palette; octa_* = OGA "Octaminator", sf_* = OGA
## "Sci-fi soldier" (CC0), repainted per grade (tools/armor_pieces/README.md).
const FLAT := ["pknight", "sf_c", "sf_s", "sf_sss", "octa_s", "octa_sss"]
const MAX_TEX := {"helmet": 256, "vest": 256, "shoulder": 128, "glove": 128, "knee": 128, "boots": 128}

var parts: Dictionary
var src_dir := ""
var mo_dir := "/tmp/mo"
var hero_bones := {}
var hero_v := PackedVector3Array()
var src_v := PackedVector3Array()


func _initialize() -> void:
	var items := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("src="):
			src_dir = a.substr(4)
		elif a.begins_with("mo="):
			mo_dir = a.substr(3)
		elif a.begins_with("items="):
			for it in a.substr(6).split(","):
				var p := it.split(":")
				items.append([p[0], int(p[1])])
	parts = JSON.parse_string(FileAccess.get_file_as_string("res://tools/armor_art/parts.json"))
	_hero_bones()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for it in items:
		_make(it[0], it[1])
	quit()


## Hero bone origins in the 1.85 m frame (the frame HeroLook._part uses).
func _hero_bones() -> void:
	var sc: Node = load("res://assets/models/hero.glb").instantiate()
	var skel: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
	var miny := 1e9
	var maxy := -1e9
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		var xf := _gx(mi, sc)
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var y: float = (xf * v).y
				miny = minf(miny, y)
				maxy = maxf(maxy, y)
	var k := H / (maxy - miny)
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		var xf := _gx(mi, sc)
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				hero_v.append(((xf * v) - Vector3(0, miny, 0)) * k)
	var sx := _gx(skel, sc)
	for i in skel.get_bone_count():
		var o: Vector3 = sx * skel.get_bone_global_rest(i).origin
		hero_bones[skel.get_bone_name(i).trim_prefix("mixamorig_")] = (o - Vector3(0, miny, 0)) * k
	sc.free()


func _gx(n: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != root.get_parent():
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Skin tones (warm, not saturated like hi-vis orange or brown leather).
func _skin(c: Color) -> bool:
	if c.r < 0.3 or c.r <= c.g or c.g <= c.b:
		return false
	var gr := c.g / c.r
	var br := c.b / c.r
	return gr > 0.55 and gr < 0.88 and br > 0.38 and br < 0.8


func _make(slot: String, g: int) -> void:
	var key := "glove" if slot == "hands" else ("vest" if slot == "armor" else slot)
	var P: Dictionary = parts[key][OVERRIDE.get("%s:%d" % [slot, g], {}).get("from", g)]
	var mn: String = OVERRIDE.get("%s:%d" % [slot, g], {}).get("model", P["model"])
	var path := src_dir.path_join(mn if mn.ends_with(".gltf") else mn + ".glb")
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_error("cannot load " + path)
		return
	var root := doc.generate_scene(st)
	var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
	var xf := _gx(mi, root)
	var arr := mi.mesh.surface_get_arrays(0)
	var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
	var img: Image = mat.albedo_texture.get_image() if mat and mat.albedo_texture else null
	if img and img.is_compressed():
		img.decompress()
	var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var N: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var UV: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var wv := PackedVector3Array()
	wv.resize(V.size())
	var bb := AABB()
	for i in V.size():
		wv[i] = xf * V[i]
		bb = AABB(wv[i], Vector3.ZERO) if i == 0 else bb.expand(wv[i])
	var nb := xf.basis.orthonormalized()
	# Standalone props (garden gloves, gauntlet, gas mask) are not on a body.
	var standalone := not mn.begins_with("gg") and not mn.begins_with("gm") and mn != "gauntlet"
	var src_h := bb.size.y
	var x0 := -9.0
	var x1 := 9.0
	var y0 := -9.0
	var y1 := 9.0
	var z0 := -9.0
	var z1 := 9.0
	if P.has("x"):
		x0 = P["x"][0]; x1 = P["x"][1]
	if P.has("y"):
		y0 = P["y"][0]; y1 = P["y"][1]
	if P.has("z"):
		z0 = P["z"][0]; z1 = P["z"][1]
	var s0 := H / src_h if standalone else 1.0
	src_v = PackedVector3Array()
	if standalone:
		for i in range(0, wv.size(), 3):
			src_v.append(wv[i] * s0)
	var ov: Dictionary = OVERRIDE.get("%s:%d" % [slot, g], {})
	var armcut: bool = ov.get("armcut", false)
	# Tighter cut boxes than the icon's (source units, like parts.json).
	if ov.has("x"):
		x0 = ov["x"][0]; x1 = ov["x"][1]
	if ov.has("z"):
		z0 = ov["z"][0]; z1 = ov["z"][1]
	var arm := _src_arm() if armcut else []
	var paired := slot in ["shoulder", "hands", "knee", "boots"]
	if paired and standalone:
		x0 = maxf(x0, 0.0)
	if ov.has("xmin"):
		x0 = ov["xmin"]
	if slot == "shoulder" and standalone:
		# The cap only: the torso next to it belongs to the vest.
		x0 = maxf(x0, 0.17 * src_h / H)
	# Arm pieces: only the shoulder cap and the hand/forearm.
	# Faces, necks and bare arms come with helmet and vest cuts; boots and
	# gloves have tan leather that reads as skin.
	var drop_skin: bool = standalone and not mn in FLAT and (key in ["helmet", "shoulder"] or ov.get("skin", false))
	if key != "vest" and ov.has("top") and standalone:
		y1 = minf(y1, ov["top"] * src_h / H)
	if key == "vest" and standalone:
		# Up to the collar: the source's neck is not part of the vest.
		y1 = minf(y1, ov.get("top", 1.53) * src_h / H)
	# Trouser stripes beside a pad: keep only the pad's own colours.
	var drop_orange: bool = ov.get("orange", false)
	var front_only := false
	if key == "knee" and standalone:
		# The pad itself: a trouser tube cut there gaped at its top edge.
		y0 = maxf(y0, 0.4 * src_h / H)
		y1 = minf(y1, 0.6 * src_h / H)
		front_only = true
	var outer: bool = ov.get("outer", false)
	var oz := 0.0
	if outer:
		var zs := 0.0
		var zn := 0
		for i in range(0, wv.size(), 7):
			if wv[i].y > y0 and wv[i].y < y1:
				zs += wv[i].z
				zn += 1
		oz = zs / maxf(zn, 1)
	var keep := PackedInt32Array()
	# pknight keeps its parts apart: UV row = source object (Helmet,
	# BreastPlate, Shoulder-Plate, Gauntlets, cuisse, Shoes, Belt).
	var rows: Array = {"helmet": [0], "vest": [1, 6], "shoulder": [2], "glove": [3], "knee": [4], "boots": [5]}[key] if mn == "pknight" else []
	for t in range(0, I.size(), 3):
		var c: Vector3 = (wv[I[t]] + wv[I[t + 1]] + wv[I[t + 2]]) / 3.0
		if not rows.is_empty() and not int(((UV[I[t]] + UV[I[t + 1]] + UV[I[t + 2]]) / 3.0).y * 8.0) in rows:
			continue
		if armcut:
			var cn: Vector3 = c * s0
			var ta: float = (cn - arm[0]).dot(arm[1])
			if cn.x < 0.0 or ta < arm[2] - 0.27 or (cn - arm[0] - arm[1] * ta).length() > 0.12:
				continue
		elif c.x < x0 or c.x > x1 or c.y < y0 or c.y > y1 or c.z < z0 or c.z > z1:
			continue
		if outer:
			# Outer shell only: scans keep the body and inner layers under
			# the plates, which thinning folds through the surface.
			var on: Vector3 = (wv[I[t + 1]] - wv[I[t]]).cross(wv[I[t + 2]] - wv[I[t]])
			var rad := Vector3(c.x, 0.0, c.z - oz)
			if on.length() > 0.0 and rad.length() > 0.0 and on.normalized().dot(rad.normalized()) < 0.1:
				continue
		if front_only:
			var fn: Vector3 = (wv[I[t + 1]] - wv[I[t]]).cross(wv[I[t + 2]] - wv[I[t]])
			# Side and back faces are the straps that hung loose.
			# Godot winds front faces clockwise: this cross product points
			# inward, so the outward normal is its negative.
			if fn.length() > 0.0 and -fn.normalized().z < float(ov.get("front", 0.2)):
				continue
		if (drop_skin or drop_orange) and img:
			var uv: Vector2 = (UV[I[t]] + UV[I[t + 1]] + UV[I[t + 2]]) / 3.0
			var px := Vector2i(clampi(int(fposmod(uv.x, 1.0) * img.get_width()), 0, img.get_width() - 1), clampi(int(fposmod(uv.y, 1.0) * img.get_height()), 0, img.get_height() - 1))
			var tc := img.get_pixelv(px)
			if drop_skin and _skin(tc):
				continue
			if drop_orange and tc.r > 0.55 and tc.r - tc.b > 0.35 and tc.g < tc.r * 0.75:
				continue
		keep.append_array([I[t], I[t + 1], I[t + 2]])
	print(slot, g, " ", mn, " kept tris ", keep.size() / 3)
	# Compact and move to the 1.85 m frame.
	var remap := {}
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pu := PackedVector2Array()
	var pi := PackedInt32Array()
	var s := H / src_h if standalone else 1.0
	for idx in keep:
		if not remap.has(idx):
			remap[idx] = pv.size()
			pv.append(wv[idx] * s)
			pn.append((nb * N[idx]).normalized())
			pu.append(UV[idx])
		pi.append(remap[idx])
	root.free()
	# Thin it out with meshoptimizer (keeps UV seams; Godot's LOD welding
	# smeared the texture across them). simp.mjs needs `npm i meshoptimizer`
	# next to it: pass mo=<that folder>.
	var flat: bool = mn in FLAT
	if flat:
		_flat_piece(slot, g, P, pv, pn, pu, pi, img, standalone, OVERRIDE.get("%s:%d" % [slot, g], {}))
		return
	var budget: int = OVERRIDE.get("%s:%d" % [slot, g], {}).get("budget", BUDGET[key])
	var fin := "/tmp/ap_in.bin"
	var fout := "/tmp/ap_out.bin"
	var f := FileAccess.open(fin, FileAccess.WRITE)
	f.store_32(pv.size())
	f.store_32(pi.size())
	f.store_32(budget)
	for v in pv:
		f.store_float(v.x); f.store_float(v.y); f.store_float(v.z)
	for u in pu:
		f.store_float(u.x); f.store_float(u.y)
	for k in pi:
		f.store_32(k)
	f.close()
	var outp := []
	OS.execute("node", [mo_dir.path_join("simp.mjs"), fin, fout], outp, true)
	print("   ", "".join(outp).strip_edges())
	# Clustered meshes keep scan normals that no longer match their faces.
	_flat = "".join(outp).contains("cluster")
	var rb := FileAccess.get_file_as_bytes(fout)
	pi = rb.to_int32_array()
	print("   lod tris ", pi.size() / 3)
	# The source atlases are hundreds of tiny islands, so a shrunk copy
	# bleeds: unwrap the thin mesh afresh and bake the dense mesh's colours
	# onto it (nearest dense vertex).
	_smooth = OVERRIDE.get("%s:%d" % [slot, g], {}).get("smooth", false)
	_tint = OVERRIDE.get("%s:%d" % [slot, g], {}).get("tint", Color(0, 0, 0, 0))
	_clean = OVERRIDE.get("%s:%d" % [slot, g], {}).get("clean", 0)
	var baked := _bake(img, pv, pn, pu, pi, MAX_TEX[key], "%s_g%d" % [slot, g])
	pv = baked[0]
	pn = baked[1]
	pu = baked[2]
	pi = baked[3]
	var tex: Texture2D = baked[4]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = mat.roughness if mat else 0.8
	m.metallic = mat.metallic if mat else 0.0
	m.metallic_specular = 0.4
	var fit := _fit(slot, g, P, pv, standalone)
	pn = _smooth_normals(pv, pn, pi)
	_flat = false
	var out := Node3D.new()
	out.name = "%s_g%d" % [slot, g]
	for side in fit:
		_emit(out, side, pv, pn, pu, pi, m)
	var ps := PackedScene.new()
	_own(out, out)
	ps.pack(out)
	ResourceSaver.save(ps, OUT + "%s_g%d.scn" % [slot, g], ResourceSaver.FLAG_COMPRESS)
	out.free()


## Clean modelled sources (pknight: flat colour palette, low poly already
## thinned in Blender) keep their own UVs on the palette: no thinning and no
## bake, which mixed the gold and silver into blotches.
func _flat_piece(slot: String, g: int, P: Dictionary, pv: PackedVector3Array, pn: PackedVector3Array, pu: PackedVector2Array, pi: PackedInt32Array, img: Image, standalone: bool, ov: Dictionary) -> void:
	var pal := img.duplicate() as Image
	var tint: Color = ov.get("tint", Color(0, 0, 0, 0))
	if tint.a > 0.0:
		for y in pal.get_height():
			for x in pal.get_width():
				var c := pal.get_pixel(x, y)
				var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
				# Gold trim turns dark gunmetal, the plates bright steel.
				var gold := c.r - c.b > 0.3
				pal.set_pixel(x, y, Color(tint.r, tint.g, tint.b) * (0.75 if gold else 0.6 + 1.1 * l))
	var m := StandardMaterial3D.new()
	if P.get("model", "") == "pknight":
		m.albedo_texture = ImageTexture.create_from_image(pal)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	else:
		# A painted atlas: only the piece's own UV box, saved beside the
		# baked textures (imported, so it stays small in the pack).
		var u0 := Vector2(1, 1)
		var u1 := Vector2(0, 0)
		for u in pu:
			u0 = u0.min(u)
			u1 = u1.max(u)
		var W := pal.get_width()
		var H2 := pal.get_height()
		var r := Rect2i(Vector2i(maxi(int(u0.x * W) - 2, 0), maxi(int(u0.y * H2) - 2, 0)), Vector2i.ZERO)
		r.end = Vector2i(mini(int(ceil(u1.x * W)) + 2, W), mini(int(ceil(u1.y * H2)) + 2, H2))
		var crop := pal.get_region(r)
		var side: int = MAX_TEX["glove" if slot == "hands" else ("vest" if slot == "armor" else slot)] * 2
		var k := minf(1.0, float(side) / maxf(crop.get_width(), crop.get_height()))
		crop.resize(maxi(int(crop.get_width() * k), 4), maxi(int(crop.get_height() * k), 4), Image.INTERPOLATE_LANCZOS)
		for i in pu.size():
			pu[i] = Vector2((pu[i].x * W - r.position.x) / r.size.x, (pu[i].y * H2 - r.position.y) / r.size.y)
		var tp := OUT + "tex/%s_g%d.png" % [slot, g]
		crop.save_png(ProjectSettings.globalize_path(tp))
		m.albedo_texture = load(tp) if ResourceLoader.exists(tp) else ImageTexture.create_from_image(crop)
	m.roughness = 0.45 if P.get("model", "") == "pknight" else 0.6
	m.metallic = 0.25 if P.get("model", "") == "pknight" else 0.15
	m.metallic_specular = 0.6
	print("   flat tris ", pi.size() / 3)
	var fit := _fit(slot, g, P, pv, standalone)
	pn = _smooth_normals(pv, pn, pi)
	var out := Node3D.new()
	out.name = "%s_g%d" % [slot, g]
	for side in fit:
		_emit(out, side, pv, pn, pu, pi, m)
	var ps := PackedScene.new()
	_own(out, out)
	ps.pack(out)
	ResourceSaver.save(ps, OUT + "%s_g%d.scn" % [slot, g], ResourceSaver.FLAG_COMPRESS)
	out.free()


func _own(n: Node, owner: Node) -> void:
	for c in n.get_children():
		c.owner = owner
		_own(c, owner)


## New UV layout for the thinned mesh (xatlas via lightmap_unwrap) and a
## texture baked from the dense cut: returns [verts, normals, uvs, indices,
## texture].
func _bake(img: Image, dv: PackedVector3Array, dn: PackedVector3Array, du: PackedVector2Array, idx: PackedInt32Array, px: int, name: String) -> Array:
	# Dense colours on a hash grid.
	var cell := 0.02
	var grid := {}
	var cols := PackedColorArray()
	cols.resize(dv.size())
	var w := img.get_width()
	var h := img.get_height()
	for i in dv.size():
		var u := du[i]
		cols[i] = img.get_pixel(clampi(int(fposmod(u.x, 1.0) * w), 0, w - 1), clampi(int(fposmod(u.y, 1.0) * h), 0, h - 1))
		var k := Vector3i((dv[i] / cell).floor())
		if not grid.has(k):
			grid[k] = PackedInt32Array()
		grid[k].append(i)
	# Thin mesh, compacted, unwrapped.
	var remap := {}
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var ti := PackedInt32Array()
	var area := 0.0
	for k in range(0, idx.size(), 3):
		for j in 3:
			var o := idx[k + j]
			if not remap.has(o):
				remap[o] = tv.size()
				tv.append(dv[o])
				tn.append(dn[o])
			ti.append(remap[o])
		area += (dv[idx[k + 1]] - dv[idx[k]]).cross(dv[idx[k + 2]] - dv[idx[k]]).length() * 0.5
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = tv
	arr[Mesh.ARRAY_NORMAL] = tn
	arr[Mesh.ARRAY_INDEX] = ti
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var texel := sqrt(area / (px * px * 0.55))
	am.lightmap_unwrap(Transform3D.IDENTITY, texel)
	var ua := am.surface_get_arrays(0)
	var uv: PackedVector3Array = ua[Mesh.ARRAY_VERTEX]
	var un: PackedVector3Array = ua[Mesh.ARRAY_NORMAL]
	var u2: PackedVector2Array = ua[Mesh.ARRAY_TEX_UV2]
	var ui: PackedInt32Array = ua[Mesh.ARRAY_INDEX]
	var size := px
	var out := Image.create(size, size, false, Image.FORMAT_RGB8)
	var filled := PackedByteArray()
	filled.resize(size * size)
	for k in range(0, ui.size(), 3):
		var a := u2[ui[k]] * size
		var b := u2[ui[k + 1]] * size
		var c := u2[ui[k + 2]] * size
		var pa := uv[ui[k]]
		var pb := uv[ui[k + 1]]
		var pc := uv[ui[k + 2]]
		var lo := a.min(b).min(c).floor()
		var hi := a.max(b).max(c).ceil()
		var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(den) < 1e-9:
			continue
		for y in range(maxi(int(lo.y) - 1, 0), mini(int(hi.y) + 1, size)):
			for x in range(maxi(int(lo.x) - 1, 0), mini(int(hi.x) + 1, size)):
				var p := Vector2(x + 0.5, y + 0.5)
				var l1 := ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / den
				var l2 := ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / den
				var l3 := 1.0 - l1 - l2
				# A one-texel margin so seams do not show the background.
				if l1 < -0.08 or l2 < -0.08 or l3 < -0.08:
					continue
				var q := pa * clampf(l1, 0, 1) + pb * clampf(l2, 0, 1) + pc * clampf(l3, 0, 1)
				var ck := Vector3i((q / cell).floor())
				var best := -1
				var bd := 1e9
				for dz in [-2, -1, 0, 1, 2]:
					for dy in [-2, -1, 0, 1, 2]:
						for dx in [-2, -1, 0, 1, 2]:
							var lst = grid.get(ck + Vector3i(dx, dy, dz))
							if lst == null:
								continue
							for i in lst:
								var d := dv[i].distance_squared_to(q)
								if d < bd:
									bd = d
									best = i
				if best >= 0:
					out.set_pixel(x, y, cols[best])
					filled[y * size + x] = 1
	# Texels no triangle reached take the average colour, not black (they
	# showed as black specks through mip levels).
	var mean := Color(0, 0, 0)
	var nf := 0
	for y in range(0, size, 4):
		for x in range(0, size, 4):
			if filled[y * size + x] == 1:
				mean += out.get_pixel(x, y)
				nf += 1
	mean = mean / maxf(nf, 1)
	for y in size:
		for x in size:
			if filled[y * size + x] == 0:
				out.set_pixel(x, y, mean)
	# Grow the islands a few texels so mip levels do not pull in black.
	for it in 8:
		var nxt := filled.duplicate()
		for y in size:
			for x in size:
				if filled[y * size + x] == 1:
					continue
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var xx: int = x + d.x
					var yy: int = y + d.y
					if xx >= 0 and yy >= 0 and xx < size and yy < size and filled[yy * size + xx] == 1:
						out.set_pixel(x, y, out.get_pixel(xx, yy))
						nxt[y * size + x] = 1
						break
		filled = nxt
	if _clean > 0:
		_posterize(out, filled, _clean)
	# Recolour (keeps the shading; smooth: plate steel, scan blotches flattened): same cut, another finish for this grade.
	if _tint.a > 0.0:
		for y in size:
			for x in size:
				var c := out.get_pixel(x, y)
				var l := c.get_luminance()
				out.set_pixel(x, y, Color(_tint.r, _tint.g, _tint.b) * ((1.3 + 0.7 * l) if _smooth else (0.5 + 1.6 * l)))
	var tp := OUT + "tex/" + name + ".png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "tex/"))
	out.save_png(ProjectSettings.globalize_path(tp))
	_import_cfg(tp)
	var tex: Texture2D = load(tp) if ResourceLoader.exists(tp) else null
	return [uv, un, u2, ui, tex]


## k-means to k colours over the baked texels, then a majority filter that
## swallows lone specks: flat paint panels instead of scan dirt.
func _posterize(img: Image, filled: PackedByteArray, k: int) -> void:
	var size := img.get_width()
	var px := PackedColorArray()
	px.resize(size * size)
	for y in size:
		for x in size:
			px[y * size + x] = img.get_pixel(x, y)
	var cent: Array[Color] = []
	for i in k:
		# Start from luminance quantiles.
		cent.append(Color.WHITE * (float(i) + 0.5) / k)
	var sample := []
	for i in range(0, px.size(), 7):
		sample.append(px[i])
	cent.clear()
	sample.sort_custom(func(a, b): return a.get_luminance() < b.get_luminance())
	for i in k:
		cent.append(sample[int((float(i) + 0.5) / k * sample.size())])
	for it in 10:
		var sums: Array[Color] = []
		var cnt := PackedInt32Array()
		cnt.resize(k)
		for i in k:
			sums.append(Color(0, 0, 0, 0))
		for c in sample:
			var b := _nearest(cent, c)
			sums[b] += c
			cnt[b] += 1
		for i in k:
			if cnt[i] > 0:
				cent[i] = sums[i] / cnt[i]
	# Near-black paint read as holes in the plate (the body seemed to show
	# through): lifted to a dark gunmetal.
	for i in k:
		var l := cent[i].get_luminance()
		if l < 0.16:
			cent[i] = cent[i].lerp(Color(0.2, 0.21, 0.23), 0.75)
	var lab := PackedByteArray()
	lab.resize(px.size())
	for i in px.size():
		lab[i] = _nearest(cent, px[i])
	for _p in 3:
		var nl := lab.duplicate()
		for y in range(1, size - 1):
			for x in range(1, size - 1):
				var votes := PackedInt32Array()
				votes.resize(k)
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						votes[lab[(y + dy) * size + x + dx]] += 1
				var best := lab[y * size + x]
				for i in k:
					if votes[i] > votes[best]:
						best = i
				nl[y * size + x] = best
		lab = nl
	for y in size:
		for x in size:
			var c: Color = cent[lab[y * size + x]]
			c.a = 1.0
			img.set_pixel(x, y, c)


static func _nearest(cent: Array[Color], c: Color) -> int:
	var b := 0
	var bd := 1e9
	for i in cent.size():
		var d := Vector3(cent[i].r - c.r, cent[i].g - c.g, cent[i].b - c.b).length_squared()
		if d < bd:
			bd = d
			b = i
	return b


## Import as a lossy texture with mipmaps (small download, no shimmer).
func _import_cfg(tp: String) -> void:
	var ip := ProjectSettings.globalize_path(tp + ".import")
	if FileAccess.file_exists(ip):
		return
	var f := FileAccess.open(ip, FileAccess.WRITE)
	f.store_string('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="%s"\n\n[params]\n\ncompress/mode=1\ncompress/lossy_quality=0.8\nmipmaps/generate=true\ndetect_3d/compress_to=0\n' % tp)
	f.close()


## Crop the texture to the UVs the piece uses and shrink it.
func _crop_tex(img: Image, uv: PackedVector2Array, idx: PackedInt32Array, max_px: int, name: String) -> Texture2D:
	if img == null:
		return null
	var lo := Vector2(1, 1)
	var hi := Vector2(0, 0)
	var used := {}
	for i in idx:
		used[i] = true
	for i in used:
		var u := Vector2(clampf(uv[i].x, 0, 1), clampf(uv[i].y, 0, 1))
		lo = lo.min(u)
		hi = hi.max(u)
	var w := img.get_width()
	var h := img.get_height()
	var r := Rect2i(int(lo.x * w), int(lo.y * h), maxi(int((hi.x - lo.x) * w) + 2, 4), maxi(int((hi.y - lo.y) * h) + 2, 4)).intersection(Rect2i(0, 0, w, h))
	var sub := img.get_region(r)
	var sc := minf(1.0, float(max_px) / maxf(r.size.x, r.size.y))
	sub.resize(maxi(int(r.size.x * sc), 4), maxi(int(r.size.y * sc), 4), Image.INTERPOLATE_LANCZOS)
	sub.generate_mipmaps()
	for i in uv.size():
		uv[i] = Vector2((clampf(uv[i].x, 0, 1) * w - r.position.x) / r.size.x, (clampf(uv[i].y, 0, 1) * h - r.position.y) / r.size.y)
	# Saved beside the scenes and imported by the editor (run --import, then
	# this tool again so the scene links the imported texture).
	var tp := OUT + "tex/" + name + ".webp"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "tex/"))
	sub.clear_mipmaps()
	sub.save_webp(ProjectSettings.globalize_path(tp), true, 0.85)
	return load(tp) if ResourceLoader.exists(tp) else null


## Box of the body at one height band: x from points within xw of the
## centre line (or one leg), z from the central column.
func _slab(vs: PackedVector3Array, y0: float, y1: float, x0: float, x1: float, zc: float) -> AABB:
	var lo := Vector3(9, y0, 9)
	var hi := Vector3(-9, y1, -9)
	var mid := (x0 + x1) * 0.5
	for v in vs:
		if v.y < y0 or v.y > y1 or v.x < x0 or v.x > x1:
			continue
		lo.x = minf(lo.x, v.x)
		hi.x = maxf(hi.x, v.x)
		if absf(v.x - mid) < zc:
			lo.z = minf(lo.z, v.z)
			hi.z = maxf(hi.z, v.z)
	return AABB(lo, hi - lo)


## Body band each slot is fitted on: [y0, y1, x0, x1, z column half width].
const BANDS := {
	"helmet": [1.64, 1.72, -0.16, 0.16, 0.05],
	"armor": [1.2, 1.42, -0.24, 0.24, 0.1],
	"knee": [0.42, 0.56, 0.03, 0.3, 0.05],
	"boots": [0.0, 0.07, 0.02, 0.35, 0.04],
	"shoulder": [], "hands": [],
}


## Dominant direction of a point cloud (power iteration on the covariance).
func _axis(pts: Array) -> Array:
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= maxf(pts.size(), 1)
	var m := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	for p in pts:
		var d: Vector3 = p - c
		for i in 3:
			for j in 3:
				m[i][j] += d[i] * d[j]
	var v := Vector3(1, -1, 0).normalized()
	for it in 40:
		var nv := Vector3(m[0][0] * v.x + m[0][1] * v.y + m[0][2] * v.z, m[1][0] * v.x + m[1][1] * v.y + m[1][2] * v.z, m[2][0] * v.x + m[2][1] * v.y + m[2][2] * v.z)
		v = nv.normalized()
	return [c, v]


## The source's left arm as a line (A-pose): [shoulder point, unit direction
## pointing to the hand, fingertip distance along it].
func _src_arm() -> Array:
	var pts := []
	for v in src_v:
		if v.x > 0.3 and v.y > 0.85 and v.y < 1.42:
			pts.append(v)
	var cd := _axis(pts)
	var c: Vector3 = cd[0]
	var d: Vector3 = cd[1]
	if d.x < 0:
		d = -d
	var lo := 1e9
	var hi := -1e9
	for p in pts:
		var t: float = (p - c).dot(d)
		lo = minf(lo, t)
		hi = maxf(hi, t)
	var tip := -1e9
	for v in src_v:
		if v.x > 0.25:
			var t: float = (v - c).dot(d)
			if (v - c - d * t).length() < 0.09:
				tip = maxf(tip, t)
	return [c, d, tip]


## How the cut piece sits on the hero: a list of [bone, Transform3D from the
## piece's 1.85 m frame into that bone's frame (origin at the bone, model
## axes), split rule]. Each axis is scaled so the source body's band (head,
## chest, knee, foot) matches the hero's, a little larger so the piece sits
## on the outside.
func _fit(slot: String, g: int, P: Dictionary, pv: PackedVector3Array, standalone: bool) -> Array:
	var res := []
	if not BANDS.has(slot):
		return res
	if slot == "shoulder" or slot == "hands":
		return _fit_arm(slot, OVERRIDE.get("%s:%d" % [slot, g], {}), pv)
	if slot == "helmet" and not standalone:
		# A loose face prop (gas mask): its own width over the face, front
		# a little ahead of the nose.
		var pb := AABB(pv[0], Vector3.ZERO)
		for v in pv:
			pb = pb.expand(v)
		var k := 0.23 / pb.size.x
		var pc := pb.get_center()
		var o := Vector3(0.0, 1.835, 0.2) - Vector3(pc.x, pb.end.y, pb.end.z) * k
		print("   prop helmet ", pb, " scale ", k)
		res.append(["Head", Transform3D(Basis.from_scale(Vector3.ONE * k), o).translated(-hero_bones["Head"]), null])
		return res
	var ov: Dictionary = OVERRIDE.get("%s:%d" % [slot, g], {})
	if ov.has("box"):
		# Not built like a person (octa: robot torso, tentacle legs): the
		# band slabs measured the wrong parts, so the piece's own bounds go
		# onto a box on the hero instead.
		var pb := AABB(pv[0], Vector3.ZERO)
		for v in pv:
			pb = pb.expand(v)
		var tb: AABB = ov["box"]
		var bsc := tb.size / pb.size
		var bt := Transform3D(Basis.from_scale(bsc), tb.get_center() - pb.get_center() * bsc)
		print("   box ", slot, " ", pb, " -> ", tb)
		match slot:
			"helmet":
				res.append(["Head", bt.translated(-hero_bones["Head"]), null])
			"armor":
				res.append(["Spine2", bt.translated(-hero_bones["Spine2"]), ["y>", 1.2]])
				res.append(["Spine1", bt.translated(-hero_bones["Spine1"]), ["y<=", 1.34]])
		return res
	var b: Array = BANDS[slot]
	var hs := _slab(hero_v, b[0], b[1], b[2], b[3], b[4])
	var ss := _slab(src_v, b[0], b[1], b[2], b[3], b[4])
	var grow := 1.06
	var sc := Vector3(hs.size.x / ss.size.x, 0, hs.size.z / ss.size.z) * grow
	sc.y = (sc.x + sc.z) * 0.5 / grow
	var sc_c := ss.get_center()
	var hc := hs.get_center()
	print("   fit ", slot, " hero ", hs, " src ", ss, " scale ", sc)
	var t := Transform3D(Basis.from_scale(sc), hc - sc_c * sc)
	if slot == "armor":
		# A bulky source chest scales down and its collar lands below the
		# hero's shoulders (a gap under the chin): stretch it up to them.
		var top := -9.0
		for v in pv:
			top = maxf(top, (t * v).y)
		if top < 1.53:
			sc.y *= (1.53 - hc.y) / maxf(top - hc.y, 0.01)
			t = Transform3D(Basis.from_scale(sc), hc - sc_c * sc)
	if slot == "knee" and pv.size() > 0:
		# The pad on the knee's centre line: the band centre sat it a few
		# cm to the outside, its wing standing past the leg.
		var mx := 0.0
		for v in pv:
			mx += (t * v).x
		mx /= pv.size()
		t.origin.x += hero_bones["LeftLeg"].x - mx
	match slot:
		"helmet":
			res.append(["Head", t.translated(-hero_bones["Head"]), null])
		"armor" when P.get("model", "") in FLAT:
			# A smooth plate: the two halves overlap by 14 cm, so bending
			# the spine slides one over the other instead of opening a gap.
			res.append(["Spine2", t.translated(-hero_bones["Spine2"]), ["y>", 1.2]])
			res.append(["Spine1", t.translated(-hero_bones["Spine1"]), ["y<=", 1.34]])
		"armor":
			res.append(["Spine2", t.translated(-hero_bones["Spine2"]), ["y>", 1.27]])
			res.append(["Spine1", t.translated(-hero_bones["Spine1"]), ["y<=", 1.27]])
		"boots":
			# Tall boots: the shaft rides the shin, the shoe the foot. On the
			# foot bone alone the shaft swung back off the leg whenever the
			# ankle bent, and the hero's own shoe showed in front of it.
			var mf := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * t
			for side in [["Left", t], ["Right", mf]]:
				res.append([side[0] + "Leg", side[1].translated(-hero_bones[side[0] + "Leg"]), ["y>", 0.14]])
				res.append([side[0] + "Foot", side[1].translated(-hero_bones[side[0] + "Foot"]), ["y<=", 0.17]])
		"knee":
			var bone := "Leg"
			res.append(["Left" + bone, t.translated(-hero_bones["Left" + bone]), null])
			var m := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * t
			res.append(["Right" + bone, m.translated(-hero_bones["Right" + bone]), null])
	return res


## Arm pieces: turn the source's hanging left arm out to the hero's T-pose
## arm (+x), fingertips on the hero's fingertips; shoulder caps keep the
## source's shoulder-to-cap offset. Left side and its mirror.
func _fit_arm(slot: String, ov: Dictionary, pv: PackedVector3Array) -> Array:
	var c: Vector3
	var d: Vector3
	var tip := -1e9
	if ov.has("dir"):
		# A loose prop (garden glove, gauntlet): fingers along dir.
		d = ov["dir"]
		c = Vector3.ZERO
		for v in pv:
			c += v
		c /= pv.size()
		for v in pv:
			tip = maxf(tip, (v - c).dot(d))
	else:
		var arm := _src_arm()
		c = arm[0]
		d = arm[1]
		tip = arm[2]
	var hs: Vector3 = hero_bones["LeftArm"]
	var hero_tip := Vector3(0.89, 1.43, -0.04)
	var hero_dir := (hero_tip - hs).normalized()
	var q := Quaternion(d, hero_dir)
	var R := Basis(q)
	# k: a source whose arms are far bulkier than a person's (octa).
	var grow := 1.12 * float(ov.get("k", 1.0))
	var t := Transform3D(R.scaled_local(Vector3.ONE * grow), Vector3.ZERO)
	# Fingertip onto the hero's fingertip.
	var src_tip := c + d * tip
	t.origin = hero_tip - t.basis * src_tip
	if slot == "shoulder":
		# Arm root onto the hero's shoulder instead.
		var src_root := c + d * ((Vector3(0.2, 1.45, 0) - c).dot(d))
		t.origin = hs - t.basis * src_root
	print("   arm dir ", d, " tip ", tip)
	var res := []
	var mirror := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	if slot == "shoulder":
		res.append(["LeftArm", t.translated(-hero_bones["LeftArm"]), null])
		res.append(["RightArm", (mirror * t).translated(-hero_bones["RightArm"]), null])
	else:
		var wrist: float = hero_bones["LeftHand"].x - 0.01
		res.append(["LeftHand", t.translated(-hero_bones["LeftHand"]), ["x>", wrist]])
		res.append(["LeftForeArm", t.translated(-hero_bones["LeftForeArm"]), ["x<=", wrist]])
		res.append(["RightHand", (mirror * t).translated(-hero_bones["RightHand"]), ["x<", -wrist]])
		res.append(["RightForeArm", (mirror * t).translated(-hero_bones["RightForeArm"]), ["x>=", -wrist]])
	return res


## Scan normals are noisy and split at every UV seam: shading looked
## crumpled and seams showed as dotted lines. Area-weighted face normals,
## shared by every vertex at the same spot, each face turned to agree with
## the scan's own normals.
func _smooth_normals(pv: PackedVector3Array, pn: PackedVector3Array, pi: PackedInt32Array) -> PackedVector3Array:
	var key := {}
	var acc := {}
	for i in pv.size():
		var k := Vector3i((pv[i] * 1000.0).round())
		key[i] = k
		if not acc.has(k):
			acc[k] = Vector3.ZERO
	for t in range(0, pi.size(), 3):
		var a := pv[pi[t]]
		var fnv := (pv[pi[t + 1]] - a).cross(pv[pi[t + 2]] - a)
		if fnv.dot(pn[pi[t]] + pn[pi[t + 1]] + pn[pi[t + 2]]) < 0.0:
			fnv = -fnv
		for j in 3:
			acc[key[pi[t + j]]] += fnv
	var out := PackedVector3Array()
	out.resize(pv.size())
	for i in pv.size():
		var v: Vector3 = acc[key[i]]
		out[i] = v.normalized() if v.length() > 0.0 else pn[i]
	return out


func _emit(out: Node3D, side: Array, pv: PackedVector3Array, pn: PackedVector3Array, pu: PackedVector2Array, pi: PackedInt32Array, m: Material) -> void:
	var bone: String = side[0]
	var t: Transform3D = side[1]
	var rule = side[2]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(m)
	var mirror := t.basis.determinant() < 0
	var n := 0
	for k in range(0, pi.size(), 3):
		var tri := [pi[k], pi[k + 1], pi[k + 2]]
		if mirror:
			tri = [pi[k], pi[k + 2], pi[k + 1]]
		if rule != null:
			# Split by the triangle's height in the hero frame (before the
			# bone offset): t.origin holds -bone, so add it back.
			var c: Vector3 = (pv[tri[0]] + pv[tri[1]] + pv[tri[2]]) / 3.0
			var hp: Vector3 = (t * c) + hero_bones[bone]
			var axis: float = hp.y if rule[0].begins_with("y") else hp.x
			var op: String = rule[0].substr(1)
			var ok: bool = (op == ">" and axis > rule[1]) or (op == "<=" and axis <= rule[1]) or (op == "<" and axis < rule[1]) or (op == ">=" and axis >= rule[1])
			if not ok:
				continue
		for i in tri:
			if not _flat:
				st.set_normal((t.basis * pn[i]).normalized())
			st.set_uv(pu[i])
			st.add_vertex(t * pv[i])
		n += 1
	if n == 0:
		return
	st.index()
	if _flat:
		st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = bone
	mi.mesh = st.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	out.add_child(mi)
