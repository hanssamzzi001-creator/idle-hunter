class_name ArmorBase
extends RefCounted
## The survivor model with its own vest, back panel and helmet taken off,
## plus a clean closed "proxy" torso and head for armour to grow from.
##
## The model's torso is not a body: the vest (front half) and a thin back
## panel are separate pieces with open sides, so anything grown from them
## showed a hole through the flanks. The proxy is a lofted ring surface
## fitted to the vest and back panel, skinned by copying the weights of the
## nearest original vertex.

static var _cache := {}


## Connected pieces of one surface: per-vertex piece id + per-piece AABB.
static func _pieces(arr: Array) -> Dictionary:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var map := {}
	var wid := PackedInt32Array()
	wid.resize(v.size())
	var n := 0
	for i in v.size():
		var k := Vector3i(roundi(v[i].x * 10000), roundi(v[i].y * 10000), roundi(v[i].z * 10000))
		if not map.has(k):
			map[k] = n
			n += 1
		wid[i] = map[k]
	var par := PackedInt32Array()
	par.resize(n)
	for i in n:
		par[i] = i
	for t in range(0, idx.size(), 3):
		for e in 3:
			var a := wid[idx[t + e]]
			var b := wid[idx[t + (e + 1) % 3]]
			while par[a] != a:
				a = par[a]
			while par[b] != b:
				b = par[b]
			if a != b:
				par[a] = b
	var piece := PackedInt32Array()
	piece.resize(v.size())
	var boxes := {}
	for i in v.size():
		var r := wid[i]
		while par[r] != r:
			r = par[r]
		piece[i] = r
		if boxes.has(r):
			boxes[r] = (boxes[r] as AABB).expand(v[i])
		else:
			boxes[r] = AABB(v[i], Vector3.ZERO)
	return {"piece": piece, "box": boxes}


## What a piece of surface 0 (clothes) is, from where it sits.
static func _kind0(b: AABB) -> String:
	var c := b.get_center()
	if b.size.y > 0.3 and c.y > 1.25 and c.y < 1.4 and b.size.x < 0.45 and b.position.z > -0.09:
		return "vest"
	if b.end.z < -0.06 and c.y > 1.1 and c.y < 1.4 and b.size.x < 0.3:
		return "back"
	if c.y > 1.68 and b.size.x > 0.15:
		return "helmet"
	# The model's own knee pads: hidden, every suit draws its own.
	if c.y > 0.3 and c.y < 0.6 and b.size.x < 0.2 and b.position.z > 0.0:
		return "knee"
	if b.position.y > 1.53:
		return "face"
	# The collar and shoulder straps of the old kit: the new torso has a neck.
	if b.position.y > 1.4 and b.position.y < 1.45 and b.size.x > 0.25:
		return "drop"
	return "keep"


static func prepare(src: ArrayMesh) -> Dictionary:
	var key := src.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	var out := ArrayMesh.new()
	var fit := PackedVector3Array()  # vest + back panel points (torso fit)
	var near_p := PackedVector3Array()  # points to borrow bone weights from
	var near_b := PackedInt32Array()
	var near_w := PackedFloat32Array()
	var nb := 4
	var limb_pts := PackedVector3Array()  # clothes + knee pads, for the smooth limb tubes
	var boot_idx := PackedInt32Array()  # the boots (gear surface), for toe caps and ankle guards
	var boot_arr := []
	var face_arr := []  # mask, goggles, headset: surface 4, dropped under closed helmets
	var face := PackedInt32Array()
	var knee := PackedInt32Array()  # the model's knee pads: drawn in trouser cloth on surface 2 (the trousers have holes under them)
	var skin_idx := PackedInt32Array()  # surface 0 triangles armour grows from (keeps the helmet dome)
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		nb = bones.size() / v.size()
		var pc := _pieces(arr)
		var piece: PackedInt32Array = pc["piece"]
		var kind := {}
		for r in pc["box"]:
			var b: AABB = pc["box"][r]
			if si == 0:
				kind[r] = _kind0(b)
			else:
				# Gear surface: keep only the gloves and the boots.
				kind[r] = "keep" if (absf(b.get_center().x) > 0.6 or b.end.y < 0.2) else "gear"
		for i in v.size():
			var k: String = kind[piece[i]]
			if k == "vest" or k == "back":
				fit.append(v[i])
			if si == 0 and (k == "keep" or k == "knee"):
				limb_pts.append(v[i])
			if si == 0 and k != "gear" and i % 2 == 0:
				near_p.append(v[i])
				for j in nb:
					near_b.append(bones[i * nb + j])
					near_w.append(wts[i * nb + j])
		var keep := PackedInt32Array()
		if si == 0:
			face_arr = arr.duplicate()
		for t in range(0, idx.size(), 3):
			var k: String = kind[piece[idx[t]]]
			if k == "keep":
				keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			elif k == "face":
				face.append_array([idx[t], idx[t + 1], idx[t + 2]])
			elif k == "knee":
				knee.append_array([idx[t], idx[t + 1], idx[t + 2]])
			if si == 0 and (k == "keep" or k == "helmet" or k == "face" or k == "knee"):
				skin_idx.append_array([idx[t], idx[t + 1], idx[t + 2]])
			if si == 1 and k == "keep" and v[idx[t]].y < 0.25 and absf(v[idx[t]].x) < 0.4:
				boot_idx.append_array([idx[t], idx[t + 1], idx[t + 2]])
		if si == 1:
			boot_arr = arr.duplicate()
		arr[Mesh.ARRAY_INDEX] = keep
		var flags := src.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		out.surface_set_material(si, src.surface_get_material(si))
	var proxy := _torso(fit, near_p, near_b, near_w, nb)
	# The undersuit torso (and the knees) show as their own surface (2).
	var pa := proxy.surface_get_arrays(0)
	var s2 := []
	s2.resize(Mesh.ARRAY_MAX)
	var f0 := face_arr
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
		s2[k] = pa[k].duplicate()
	var remap := {}
	for i in knee:
		if not remap.has(i):
			remap[i] = s2[Mesh.ARRAY_VERTEX].size()
			s2[Mesh.ARRAY_VERTEX].append(f0[Mesh.ARRAY_VERTEX][i])
			s2[Mesh.ARRAY_NORMAL].append(f0[Mesh.ARRAY_NORMAL][i])
			for j in nb:
				s2[Mesh.ARRAY_BONES].append(f0[Mesh.ARRAY_BONES][i * nb + j])
				s2[Mesh.ARRAY_WEIGHTS].append(f0[Mesh.ARRAY_WEIGHTS][i * nb + j])
		s2[Mesh.ARRAY_INDEX].append(remap[i])
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s2, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if nb == 8 else 0)
	# Armour grows from one closed surface: clothes (no vest) + proxy torso.
	var a0 := out.surface_get_arrays(0)
	var m := []
	m.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
		m[k] = a0[k].duplicate()
	m[Mesh.ARRAY_INDEX] = skin_idx
	var off := 0
	if not boot_arr.is_empty():
		off = m[Mesh.ARRAY_VERTEX].size()
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			m[k].append_array(boot_arr[k])
		for i in boot_idx:
			m[Mesh.ARRAY_INDEX].append(i + off)
	var skin := ArrayMesh.new()
	skin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if nb == 8 else 0)
	# Head: a balaclava skull (the model has no head under its helmet) and
	# a smooth larger shell that every helmet is cut from.
	var skull := _ellipsoid(Vector3(0, 1.672, 0.012), Vector3(0.088, 0.098, 0.096), near_p, near_b, near_w, nb)
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, skull.surface_get_arrays(0), [], {}, skull.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	face_arr[Mesh.ARRAY_INDEX] = face
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, face_arr, [], {}, src.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	out.surface_set_material(4, src.surface_get_material(0))
	var closed := ArrayMesh.new()
	for i in 4:
		closed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out.surface_get_arrays(i), [], {}, out.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		closed.surface_set_material(i, out.surface_get_material(i))
	var head := _ellipsoid(Vector3(0, 1.675, 0.012), Vector3(0.104, 0.108, 0.112), near_p, near_b, near_w, nb, 40, 28)
	# Smooth tubes round the legs and arms: limb plates grow from these, not
	# from the creased trousers (plates copied every fold and the old knee
	# pad's lumps, and their edges tore along the creases).
	var lv := PackedVector3Array()
	var ln := PackedVector3Array()
	var li := PackedInt32Array()
	for side in [-1.0, 1.0]:
		_tube(limb_pts, 1, 0.13, 0.93, side, lv, ln, li)
		_tube(limb_pts, 0, 0.185, 0.67, side, lv, ln, li)
	var limb := _skinned(lv, ln, li, near_p, near_b, near_w, nb)
	var d := {"body": out, "closed": closed, "skin": skin, "torso": proxy, "head": head, "limb": limb}
	_cache[key] = d
	return d


## Lofted torso: one ring every 2 cm from the belt to the neck, each ring a
## rounded rectangle (superellipse) fitted to the vest's width and depth.
static func _torso(fit: PackedVector3Array, np: PackedVector3Array, nbn: PackedInt32Array, nw: PackedFloat32Array, nb: int) -> ArrayMesh:
	var y0 := 1.0
	var y1 := 1.6
	var rings := 31
	var seg := 28
	var prof := []
	for r in rings:
		var y := lerpf(y0, y1, float(r) / (rings - 1))
		var xm := 0.0
		var zf := -1.0
		var zb := 1.0
		for p in fit:
			if absf(p.y - y) < 0.03 and absf(p.x) < 0.21:
				xm = maxf(xm, absf(p.x))
				zf = maxf(zf, p.z)
				zb = minf(zb, p.z)
		if zf < zb:
			xm = 0.16
			zf = 0.12
			zb = -0.12
		prof.append([y, xm, zf, zb])
	# Smooth the profile along the height (the vest has pouch bumps).
	for it in 3:
		var nx := []
		for r in rings:
			var a: Array = prof[maxi(r - 1, 0)]
			var b: Array = prof[r]
			var c: Array = prof[mini(r + 1, rings - 1)]
			nx.append([b[0], (a[1] + 2 * b[1] + c[1]) / 4.0, (a[2] + 2 * b[2] + c[2]) / 4.0, (a[3] + 2 * b[3] + c[3]) / 4.0])
		prof = nx
	# Pulled in 1.5 cm (the vest is gear over the body) and tapered at the
	# top into the shoulders and neck.
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	for r in rings:
		var pr: Array = prof[r]
		var top := smoothstep(1.44, 1.53, pr[0])
		var neck := smoothstep(1.52, 1.575, pr[0])
		var hx: float = lerpf(lerpf(pr[1] - 0.015, 0.12, top), 0.062, neck)
		var zc: float = (pr[2] + pr[3]) * 0.5
		var hz: float = lerpf(lerpf((pr[2] - pr[3]) * 0.5 - 0.015, 0.075, top), 0.062, neck)
		zc = lerpf(zc, 0.005, neck)
		for s in seg:
			var a := TAU * s / seg
			var ca := cos(a)
			var sa := sin(a)
			# Superellipse, exponent 2.6: a chest, not a tube.
			var e := 2.0 / 2.6
			var x := hx * signf(sa) * pow(absf(sa), e)
			var z := zc + hz * signf(ca) * pow(absf(ca), e)
			v.append(Vector3(x, pr[0], z))
			nrm.append(Vector3(x / (hx * hx), 0, (z - zc) / (hz * hz)).normalized())
	var idx := PackedInt32Array()
	for r in rings - 1:
		for s in seg:
			var a := r * seg + s
			var b := r * seg + (s + 1) % seg
			var c := a + seg
			var d := b + seg
			idx.append_array([a, c, b, b, c, d])
	return _skinned(v, nrm, idx, np, nbn, nw, nb)


static func _ellipsoid(c: Vector3, r: Vector3, np: PackedVector3Array, nbn: PackedInt32Array, nw: PackedFloat32Array, nb: int, seg := 24, rings := 16) -> ArrayMesh:
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	for j in rings + 1:
		var th := PI * j / rings
		for i in seg:
			var ph := TAU * i / seg
			var d := Vector3(sin(th) * sin(ph), cos(th), sin(th) * cos(ph))
			v.append(c + d * r)
			nrm.append((d / r).normalized())
	var idx := PackedInt32Array()
	for j in rings:
		for i in seg:
			var a := j * seg + i
			var b := j * seg + (i + 1) % seg
			idx.append_array([a, b, a + seg, b, b + seg, a + seg])
	return _skinned(v, nrm, idx, np, nbn, nw, nb)


static func _skinned(v: PackedVector3Array, nrm: PackedVector3Array, idx: PackedInt32Array, np: PackedVector3Array, nbn: PackedInt32Array, nw: PackedFloat32Array, nb: int) -> ArrayMesh:
	var bones := PackedInt32Array()
	var wts := PackedFloat32Array()
	for p in v:
		var best := 0
		var bd := INF
		for j in np.size():
			var dd := p.distance_squared_to(np[j])
			if dd < bd:
				bd = dd
				best = j
		for k in nb:
			bones.append(nbn[best * nb + k])
			wts.append(nw[best * nb + k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = wts
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if nb == 8 else 0)
	return m


## A smooth tube fitted round one limb: rings every 2 cm along `axis`
## (1 = y for a leg, 0 = x for an arm in the T-pose), each ring the outer
## hull of the clothes in 24 directions, smoothed round and along.
static func _tube(pts: PackedVector3Array, axis: int, a0: float, a1: float, side: float, v: PackedVector3Array, nrm: PackedVector3Array, idx: PackedInt32Array) -> void:
	var seg := 24
	var rings := int((a1 - a0) / 0.02) + 1
	var prof := []
	for r in rings:
		var a := lerpf(a0, a1, float(r) / (rings - 1))
		var sl := []
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in pts:
			var on: float = p.y if axis == 1 else p.x * side
			if absf(on - a) > 0.015:
				continue
			if axis == 1 and p.x * side < 0.015:
				continue
			if axis == 0 and (p.x * side < 0.0 or p.y < 1.33 or p.y > 1.53 or absf(p.z) > 0.11):
				continue
			# Ring plane coords: leg (x, z), arm (y, z).
			var q := Vector2(p.x if axis == 1 else p.y, p.z)
			sl.append(q)
			lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
			hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
		var c := (lo + hi) * 0.5
		var rad := PackedFloat32Array()
		rad.resize(seg)
		for q in sl:
			var d: Vector2 = q - c
			var ang := fposmod(atan2(d.x, d.y), TAU)
			var b := int(round(ang / TAU * seg)) % seg
			rad[b] = maxf(rad[b], d.length())
		prof.append([a, c, rad, sl.size() > 6])
	# Fill empty rings/bins from neighbours, then smooth.
	for r in rings:
		if not prof[r][3]:
			var k := r - 1 if r > 0 else r + 1
			while k >= 0 and k < rings and not prof[k][3]:
				k += 1
			if k < rings:
				prof[r][1] = prof[k][1]
				prof[r][2] = (prof[k][2] as PackedFloat32Array).duplicate()
	for it in 3:
		for r in rings:
			var rad: PackedFloat32Array = prof[r][2]
			var nx := rad.duplicate()
			for b in seg:
				var l := rad[(b + seg - 1) % seg]
				var m := rad[b]
				var h := rad[(b + 1) % seg]
				nx[b] = maxf(m, (l + 2.0 * m + h) / 4.0)
				if m <= 0.0:
					nx[b] = maxf(l, h)
			prof[r][2] = nx
	for it in 4:
		var nxt := []
		for r in rings:
			var a: Array = prof[maxi(r - 1, 0)]
			var b: Array = prof[r]
			var c: Array = prof[mini(r + 1, rings - 1)]
			var rad := PackedFloat32Array()
			rad.resize(seg)
			for k in seg:
				rad[k] = (a[2][k] + 2.0 * b[2][k] + c[2][k]) / 4.0
			nxt.append([b[0], (a[1] + 2.0 * b[1] + c[1]) / 4.0, rad, true])
		prof = nxt
	var base := v.size()
	for r in rings:
		var pr: Array = prof[r]
		for k in seg:
			var ang := TAU * k / seg
			var dir := Vector2(sin(ang), cos(ang))
			var q: Vector2 = pr[1] + dir * (pr[2][k] + 0.003)
			if axis == 1:
				v.append(Vector3(q.x, pr[0], q.y))
				nrm.append(Vector3(dir.x, 0, dir.y))
			else:
				v.append(Vector3(pr[0] * side, q.x, q.y))
				nrm.append(Vector3(0, dir.x, dir.y))
	# Winding: outward faces, whichever way the ring runs.
	var flip := axis == 0 and side > 0.0
	if axis == 1:
		flip = false
	for r in rings - 1:
		for k in seg:
			var a := base + r * seg + k
			var b := base + r * seg + (k + 1) % seg
			var c := a + seg
			var d := b + seg
			if flip:
				idx.append_array([a, b, c, b, d, c])
			else:
				idx.append_array([a, c, b, b, c, d])
