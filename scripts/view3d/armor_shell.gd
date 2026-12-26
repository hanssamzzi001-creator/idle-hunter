class_name ArmorShell
extends RefCounted
## Armour plates grown out of the survivor's own skin: a patch of the body
## mesh, cut to a drawn outline, pushed out along the surface normal and
## given a bevelled rim. The plate copies the skin's bone weights, so it
## bends with the body in every pose: nothing floats, nothing pokes
## through, and every grade keeps human proportions.
##
## A plate is a Dictionary:
##   f      Callable(p: Vector3) -> float, signed distance in metres in the
##          bind (T) pose, < 0 inside the outline
##   t      thickness (m)
##   lift   gap off the skin (m), default 0.006
##   col    face colour, rim  edge colour (vertex colours; one material)
##   bevel  share of the thickness kept at the edge (0..1), default 0.45

const WELD := 10000.0

## Welded view of one surface, cached per mesh.
static var _cache := {}


static func _welded(src: ArrayMesh, si: int) -> Dictionary:
	var key := "%d:%d" % [src.get_instance_id(), si]
	if _cache.has(key):
		return _cache[key]
	var arr := src.surface_get_arrays(si)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bones = arr[Mesh.ARRAY_BONES]
	var weights = arr[Mesh.ARRAY_WEIGHTS]
	var nb: int = 4 if bones == null else int(bones.size() / v.size())
	var map := {}
	var wid := PackedInt32Array()
	wid.resize(v.size())
	var pos := PackedVector3Array()
	var first := PackedInt32Array()
	for i in v.size():
		var k := Vector3i(roundi(v[i].x * WELD), roundi(v[i].y * WELD), roundi(v[i].z * WELD))
		if not map.has(k):
			map[k] = pos.size()
			pos.append(v[i])
			first.append(i)
		wid[i] = map[k]
	var nrm := PackedVector3Array()
	nrm.resize(pos.size())
	var tris := PackedInt32Array()
	tris.resize(idx.size())
	for t in range(0, idx.size(), 3):
		var a := wid[idx[t]]
		var b := wid[idx[t + 1]]
		var c := wid[idx[t + 2]]
		tris[t] = a
		tris[t + 1] = b
		tris[t + 2] = c
		var fn := (pos[b] - pos[a]).cross(pos[c] - pos[a])
		nrm[a] -= fn
		nrm[b] -= fn
		nrm[c] -= fn
	for i in nrm.size():
		nrm[i] = nrm[i].normalized()
	# A smoothed copy of the skin (Taubin: no shrinking) for the plates to
	# sit on: the clothes have folds and straps a plate would copy. Never
	# below the real skin, so nothing pokes through.
	var adj := []
	adj.resize(pos.size())
	for i in pos.size():
		adj[i] = {}
	for t in range(0, tris.size(), 3):
		for e in 3:
			var a := tris[t + e]
			var b := tris[t + (e + 1) % 3]
			adj[a][b] = true
			adj[b][a] = true
	var sp := pos.duplicate()
	for it in 24:
		var k := 0.5 if it % 2 == 0 else -0.53
		var nx := PackedVector3Array()
		nx.resize(sp.size())
		for i in sp.size():
			var nb2: Dictionary = adj[i]
			if nb2.is_empty():
				nx[i] = sp[i]
				continue
			var m := Vector3.ZERO
			for j in nb2:
				m += sp[j]
			m /= nb2.size()
			nx[i] = sp[i] + (m - sp[i]) * k
		sp = nx
	for i in sp.size():
		var below := (pos[i] - sp[i]).dot(nrm[i])
		if below > 0.0:
			sp[i] += nrm[i] * below
	pos = sp
	var w := {"pos": pos, "nrm": nrm, "tris": tris, "first": first, "bones": bones, "weights": weights, "nb": nb}
	_cache[key] = w
	return w


## All plates of one suit as one mesh (one draw call).
static func build(src: ArrayMesh, si: int, plates: Array) -> ArrayMesh:
	var w := _welded(src, si)
	var st := {
		"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
		"b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array(),
	}
	for p in plates:
		_plate(w, p, st)
	var out := ArrayMesh.new()
	if st["i"].is_empty():
		return out
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = st["v"]
	arr[Mesh.ARRAY_NORMAL] = st["n"]
	arr[Mesh.ARRAY_COLOR] = st["c"]
	arr[Mesh.ARRAY_BONES] = st["b"]
	arr[Mesh.ARRAY_WEIGHTS] = st["w"]
	arr[Mesh.ARRAY_INDEX] = st["i"]
	var flags := 0
	if w["nb"] == 8:
		flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	return out


static func _plate(w: Dictionary, p: Dictionary, st: Dictionary) -> void:
	var f0: Callable = p["f"]
	# A small gap all round, so neighbouring plates read as separate pieces.
	var gap: float = p.get("gap", 0.005)
	var pos: PackedVector3Array = w["pos"]
	var nrm: PackedVector3Array = w["nrm"]
	var tris: PackedInt32Array = w["tris"]
	var t: float = p.get("t", 0.02)
	var lift: float = p.get("lift", 0.006)
	var bevel: float = p.get("bevel", 0.4)
	# Width of the chamfer round the edge, measured on the outline's own
	# distance field, so it is the same all the way round.
	var bw: float = p.get("bw", clampf(t * 0.45, 0.005, 0.012))
	var col: Color = p.get("col", Color.GRAY)
	var rim: Color = p.get("rim", col.darkened(0.5))
	var edge: Color = p.get("edge", col.lerp(Color(0.8, 0.77, 0.72), 0.2))
	# The skin is cut twice along the outline: at f = 0 (the edge) and at
	# f = -bw (where the chamfer starts). Both cuts put new corners exactly
	# on the line, so the edge and the chamfer crease are clean curves, not
	# the skin's triangle steps.
	var fv := {}
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var S := PackedInt32Array()
	var F := PackedFloat32Array()
	var local := {}
	var cuts := {}
	var get_f := func(i: int) -> float:
		if not fv.has(i):
			fv[i] = float(f0.call(pos[i])) + gap
		return fv[i]
	var vid := func(i: int) -> int:
		if not local.has(i):
			local[i] = P.size()
			P.append(pos[i])
			N.append(nrm[i])
			S.append(i)
			F.append(get_f.call(i))
		return local[i]
	# A polygon corner: [local id, f, edge end a, edge end b] (a == b for a
	# skin vertex, else it lies on the skin edge a-b).
	var cut_at := func(u: Array, v: Array, lv: float) -> Array:
		var ends := {}
		for e in [u[2], u[3], v[2], v[3]]:
			ends[e] = true
		var ks := ends.keys()
		var i: int = mini(ks[0], ks[1])
		var j: int = maxi(ks[0], ks[1])
		var key := Vector3i(i, j, roundi(lv * 100000.0))
		if not cuts.has(key):
			var fi: float = get_f.call(i)
			var fj: float = get_f.call(j)
			var k := (fi - lv) / (fi - fj)
			cuts[key] = P.size()
			P.append(pos[i].lerp(pos[j], k))
			N.append(nrm[i].lerp(nrm[j], k).normalized())
			S.append(i if k < 0.5 else j)
			F.append(lv)
		return [cuts[key], lv, i, j]
	# Split a convex polygon at f = lv: [below, above].
	var split := func(poly: Array, lv: float) -> Array:
		var lo := []
		var hi := []
		for e in poly.size():
			var u: Array = poly[e]
			var v: Array = poly[(e + 1) % poly.size()]
			if u[1] < lv:
				lo.append(u)
			else:
				hi.append(u)
			if (u[1] < lv) != (v[1] < lv) and absf(u[1] - lv) > 1e-7 and absf(v[1] - lv) > 1e-7:
				var c: Array = cut_at.call(u, v, lv)
				lo.append(c)
				hi.append(c)
			elif u[1] >= lv and absf(u[1] - lv) <= 1e-7:
				lo.append(u)
		return [lo, hi]
	var core := []
	var band := []
	for k in range(0, tris.size(), 3):
		var tri := [tris[k], tris[k + 1], tris[k + 2]]
		var inside := 0
		for e in 3:
			if get_f.call(tri[e]) < 0.0:
				inside += 1
		if inside == 0:
			continue
		var poly := []
		for e in 3:
			poly.append([vid.call(tri[e]), get_f.call(tri[e]), tri[e], tri[e]])
		var a: Array = split.call(poly, 0.0)
		if a[0].size() < 3:
			continue
		var b: Array = split.call(a[0], -bw)
		if b[0].size() >= 3:
			core.append(b[0])
		if b[1].size() >= 3:
			band.append(b[1])
	if core.is_empty() and band.is_empty():
		return
	# Panel seams: thin grooves cut along extra lines g(p) = 0 (each its
	# own SDF), split exactly like the outline so the line is crisp.
	var groove := []
	var sw: float = p.get("seam_w", 0.0017)
	var seams: Array = p.get("seams", [])
	for si in seams.size():
		var g: Callable = seams[si]
		var gv := {}
		var gval := func(id: int) -> float:
			if not gv.has(id):
				gv[id] = float(g.call(P[id]))
			return gv[id]
		var gsplit := func(poly: Array, lv: float, code: int) -> Array:
			var lo := []
			var hi := []
			for e in poly.size():
				var u: Array = poly[e]
				var v: Array = poly[(e + 1) % poly.size()]
				var gu: float = gval.call(u[0])
				var gw: float = gval.call(v[0])
				if gu < lv:
					lo.append(u)
				else:
					hi.append(u)
				if (gu < lv) != (gw < lv):
					var key := Vector3i(mini(u[0], v[0]), maxi(u[0], v[0]), code)
					if not cuts.has(key):
						var k := (gu - lv) / (gu - gw)
						cuts[key] = P.size()
						P.append(P[u[0]].lerp(P[v[0]], k))
						N.append(N[u[0]].lerp(N[v[0]], k).normalized())
						S.append(S[u[0]] if k < 0.5 else S[v[0]])
						F.append(lerpf(F[u[0]], F[v[0]], k))
						gv[cuts[key]] = lv
					var c := [cuts[key], 0.0, -1, -1]
					lo.append(c)
					hi.append(c)
			return [lo, hi]
		var code_a := -1000 - si * 2
		var code_b := -1001 - si * 2
		var nc := []
		var nb := []
		for group in [[core, nc], [band, nb]]:
			for poly in group[0]:
				var a: Array = gsplit.call(poly, -sw, code_a)
				if a[0].size() >= 3:
					group[1].append(a[0])
				if a[1].size() >= 3:
					var b: Array = gsplit.call(a[1], sw, code_b)
					if b[0].size() >= 3:
						groove.append(b[0])
					if b[1].size() >= 3:
						group[1].append(b[1])
		core = nc
		band = nb
	var sel := PackedInt32Array()
	var is_band := PackedByteArray()
	for gi in 3:
		var group: Array = [core, band, groove][gi]
		for poly in group:
			for e in range(1, poly.size() - 1):
				sel.append_array([poly[0][0], poly[e][0], poly[e + 1][0]])
				is_band.append(gi)
	# Edges used by one triangle only are the plate's outline.
	var ecount := {}
	var nbr := {}
	for k in range(0, sel.size(), 3):
		for e in 3:
			var a := sel[k + e]
			var b := sel[k + (e + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			ecount[key] = int(ecount.get(key, 0)) + 1
			if not nbr.has(a):
				nbr[a] = {}
			nbr[a][b] = true
	# Outer face: the skin pushed out, then smoothed along the normal only
	# (folds go, the outline and crease stay where they were cut).
	var off := PackedFloat32Array()
	off.resize(P.size())
	for i in P.size():
		off[i] = lift + t
	var on := N.duplicate()
	for it in int(p.get("smooth", 6)):
		var nx := off.duplicate()
		var nn := on.duplicate()
		for i in nbr:
			var sum := Vector3.ZERO
			var sn := Vector3.ZERO
			for j in nbr[i]:
				sum += P[j] + N[j] * off[j]
				sn += on[j]
			var cnt: float = nbr[i].size()
			var o: float = (sum / cnt - P[i]).dot(N[i])
			nx[i] = lerpf(off[i], o, 0.6)
			nn[i] = (on[i] + sn).normalized()
		off = nx
		on = nn
	var op := PackedVector3Array()
	op.resize(P.size())
	for i in P.size():
		var o := maxf(off[i], lift + t * 0.6)
		var prof := bevel + (1.0 - bevel) * clampf(-F[i] / bw, 0.0, 1.0)
		op[i] = P[i] + N[i] * (lift + (o - lift) * prof)
	var outer := {}
	for i in nbr:
		outer[i] = _vert(w, st, S[i], op[i], on[i], col)
	# Chamfer: its own vertices with normals from the chamfer faces only, so
	# the crease to the face stays sharp and the edge catches the light.
	var bn := {}
	for k in range(0, sel.size(), 3):
		if is_band[k / 3] != 1:
			continue
		var fn := (op[sel[k + 2]] - op[sel[k]]).cross(op[sel[k + 1]] - op[sel[k]])
		if fn.dot(on[sel[k]]) < 0.0:
			fn = -fn
		for e in 3:
			bn[sel[k + e]] = bn.get(sel[k + e], Vector3.ZERO) + fn
	var band_v := {}
	for i in bn:
		band_v[i] = _vert(w, st, S[i], op[i], (bn[i] as Vector3).normalized(), edge)
	var idx: PackedInt32Array = st["i"]
	for k in range(0, sel.size(), 3):
		var a := sel[k]
		var b := sel[k + 1]
		var c := sel[k + 2]
		# No inner face: it lies on the skin, out of sight (the material is
		# two-sided, so the outer face's back covers any glimpse under an
		# edge). Saves about a third of the armour's triangles.
		if is_band[k / 3] == 0:
			idx.append_array([outer[a], outer[b], outer[c]])
		elif is_band[k / 3] == 1:
			idx.append_array([band_v[a], band_v[b], band_v[c]])
		else:
			var gc := col.darkened(0.5).lerp(rim, 0.3)
			idx.append_array([_vert(w, st, S[a], op[a] - on[a] * 0.0022, on[a], gc), _vert(w, st, S[b], op[b] - on[b] * 0.0022, on[b], gc), _vert(w, st, S[c], op[c] - on[c] * 0.0022, on[c], gc)])
	# Rim walls along the outline, with their own flat normals and colour.
	for k in range(0, sel.size(), 3):
		for e in 3:
			var a := sel[k + e]
			var b := sel[k + (e + 1) % 3]
			if ecount[Vector2i(mini(a, b), maxi(a, b))] != 1:
				continue
			var oa: Vector3 = op[a]
			var ob: Vector3 = op[b]
			var ia: Vector3 = P[a] + N[a] * lift
			var ib: Vector3 = P[b] + N[b] * lift
			var side := (ob - oa).cross(N[a] + N[b]).normalized()
			var r0 := _vert(w, st, S[a], oa, side, rim)
			var r1 := _vert(w, st, S[b], ob, side, rim)
			var r2 := _vert(w, st, S[b], ib, side, rim)
			var r3 := _vert(w, st, S[a], ia, side, rim)
			idx.append_array([r0, r2, r1, r0, r3, r2])
	# Bolts / rivets / buckles: small hex studs on the outer face.
	var bolt_col: Color = p.get("bolt_col", col.darkened(0.25).lerp(Color(0.62, 0.62, 0.6), 0.35))
	var bolt_r: float = p.get("bolt_r", 0.0065)
	for bp in p.get("bolts", []):
		var best := -1
		var bd := INF
		for i in nbr:
			var q: Vector3 = P[i]
			# z = +-1: (x, y) on the front / back face; else a 3D point.
			var d := Vector2(q.x - bp.x, q.y - bp.y).length_squared() if absf(bp.z) >= 0.5 and signf(q.z) == signf(bp.z) else (INF if absf(bp.z) >= 0.5 else q.distance_squared_to(bp))
			if d < bd:
				bd = d
				best = i
		if best < 0 or bd > 0.0009:
			continue
		var n: Vector3 = on[best]
		var o: Vector3 = op[best] - n * 0.001
		var tx := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var ty := n.cross(tx)
		var top := _vert(w, st, S[best], o + n * bolt_r * 0.6, n, bolt_col.lightened(0.15))
		var ring := []
		for k in 6:
			var ang := TAU * k / 6.0
			var d := (tx * cos(ang) + ty * sin(ang))
			ring.append([_vert(w, st, S[best], o + d * bolt_r, d, bolt_col), _vert(w, st, S[best], o + d * bolt_r * 0.8 + n * bolt_r * 0.5, (d + n).normalized(), bolt_col)])
		for k in 6:
			var r0: Array = ring[k]
			var r1: Array = ring[(k + 1) % 6]
			idx.append_array([r0[0], r1[0], r1[1], r0[0], r1[1], r0[1], top, r0[1], r1[1]])
	st["i"] = idx


static func _vert(w: Dictionary, st: Dictionary, i: int, p: Vector3, n: Vector3, c: Color) -> int:
	var k: int = st["v"].size()
	st["v"].append(p)
	st["n"].append(n)
	st["c"].append(c)
	var nb: int = w["nb"]
	var src: int = w["first"][i]
	if w["bones"] != null:
		for j in nb:
			st["b"].append(w["bones"][src * nb + j])
			st["w"].append(w["weights"][src * nb + j])
	return k


## Material for a suit: vertex colours carry the paint; finish is shared.
static var _grain: NoiseTexture2D


static func material(rough := 0.55, metal := 0.15) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Fine grain (worn paint / moulded texture) instead of a plastic sheen.
	if _grain == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.08
		n.fractal_octaves = 3
		_grain = NoiseTexture2D.new()
		_grain.width = 128
		_grain.height = 128
		_grain.seamless = true
		_grain.noise = n
		var g := Gradient.new()
		g.set_color(0, Color(0.9, 0.9, 0.9))
		g.set_color(1, Color(1, 1, 1))
		_grain.color_ramp = g
	m.albedo_texture = _grain
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(3, 3, 3)
	m.roughness_texture = _grain
	return m


static var _webbing: ImageTexture


## Fabric for carriers and pads: rough, with sewn webbing rows (MOLLE)
## in a normal map, laid on by world-axis projection (no UVs needed).
static func fabric() -> StandardMaterial3D:
	var m := material(0.95, 0.0)
	if _webbing == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
		for y in 64:
			# Bands 16 px tall: a raised strap with a stitched groove.
			var k := y % 16
			var ny := 0.0
			if k == 0:
				ny = 0.7
			elif k == 11:
				ny = -0.7
			for x in 64:
				var nx := 0.0
				if x % 16 == 0 and k > 0 and k < 11:
					nx = 0.6
				var n := Vector3(nx, ny, 1.0).normalized()
				img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
		_webbing = ImageTexture.create_from_image(img)
	m.normal_enabled = true
	m.normal_texture = _webbing
	m.normal_scale = 0.8
	m.uv1_scale = Vector3(9, 9, 9)
	return m
