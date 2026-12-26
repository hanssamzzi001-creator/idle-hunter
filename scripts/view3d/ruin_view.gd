class_name RuinView
extends RefCounted
## Draws a RuinMap floor. Everything of one material goes into one mesh, so
## a whole floor is about twenty draw calls however much lies on it:
##  - the ground: one quad, a painted mask blends road, grass, rubble and
##    paving into the base;
##  - walls, plates, heaps, cars, beams: flat-shaded batches by texture;
##  - props: one mesh, all models share one texture (assets/ruin/props.*);
##  - chunks and leaves: multimeshes;
##  - litter: flat pictures of small things (assets/ruin/litter.png).
##
## Textures and props: Poly Haven (CC0), see assets/ruin/LICENSES.md.

const DIR := "res://assets/ruin/"
## Real metres to the scene's.
const K := 0.68
const MARGIN := 900.0

var v: BattleView3D
var root: Node3D
var pm := 0.012
var spec: Dictionary
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var _batch := {}
var _chunks: Array = []
var _shade: Array = []  # soft dark patches: [point, size, yaw, strength]
var _foot: Array = []  # the dark seam along a wall: [left rim, right rim]
var _litter: Array = []  # flat pictures: [cell of the sheet, point, size, yaw, plate it lies on]
var lit := RandomNumberGenerator.new()  # its own, so litter moves nothing else
static var _models := {}
static var _leaf: ImageTexture
static var _shader: Shader


func _init(view: BattleView3D) -> void:
	v = view
	root = v._floor_root
	pm = v._px_m()
	spec = RuinMap.spec
	rng.seed = hash([spec["card"]["salt"], spec["card"]["shape"]])
	lit.seed = rng.seed + 1
	noise.frequency = 0.02
	noise.seed = rng.randi() % 1000


func build() -> void:
	_ground()
	for i in spec["floors"].size():
		_floor(spec["floors"][i], i)
	_lines()
	_spills()
	for w in spec["walls"]:
		_wall(w)
	for h in spec["heaps"]:
		_heap(h)
	for s in spec["slabs"]:
		_slab(s)
	for b in spec["beams"]:
		_beam(b)
	for b in spec["blocks"]:
		_block(b)
	for c in spec["cars"]:
		_car(c)
	for d in spec["drums"]:
		_drum(d["c"])
	_props()
	_trees()
	_strew()
	_commit()
	_scatter_chunks()
	_litter_mesh()
	_shades()


# --- Small tools --------------------------------------------------------------------

func g(p: Vector2, y := 0.0) -> Vector3:
	return v.ground(p) + Vector3(0, y, 0)


func turn(a: float) -> Basis:
	var d := v.ground(Vector2.from_angle(a) * 100.0) - v.ground(Vector2.ZERO)
	return Basis(Vector3.UP, atan2(-d.z, d.x))


static func tex(n: String) -> Texture2D:
	return load(DIR + n + ".jpg")


func _mat(t: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.roughness = 1.0
	m.metallic_specular = 0.1
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The batch for a texture ("" = plain colour). Flat ones cast no shadow.
func _st(t: String, flat := false) -> SurfaceTool:
	var key := t + ("|flat" if flat else "")
	if not _batch.has(key):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batch[key] = s
	return _batch[key]


func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, col: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	s.set_normal(n.normalized())
	s.set_color(col)
	s.set_uv(ua)
	s.add_vertex(a)
	s.set_uv(ub)
	s.add_vertex(b)
	s.set_uv(uc)
	s.add_vertex(c)


func _quad(s: SurfaceTool, p: Array, u: Array, col: Color) -> void:
	_tri(s, p[0], p[1], p[2], u[0], u[1], u[2], col)
	_tri(s, p[0], p[2], p[3], u[0], u[2], u[3], col)


## A quad with its first two corners in one colour and the others in another.
func _grad(s: SurfaceTool, p: Array, u: Array, foot: Color, head: Color) -> void:
	var n: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	for i in [0, 1, 2, 0, 2, 3]:
		s.set_normal(n)
		s.set_color(foot if i < 2 else head)
		s.set_uv(u[i])
		s.add_vertex(p[i])


## A box (no underside) into the batch of `t` ("name|flat": without shadow).
func _box(t: String, sz: Vector3, tf: Transform3D, col: Color, tile := 1.8) -> void:
	var s := _st(t)
	var h := sz / 2.0
	var c := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	var off := Vector2(tf.origin.x, tf.origin.z) * 0.37
	for f in [[4, 5, 6, 7, 0], [0, 1, 5, 4, 1], [2, 3, 7, 6, 1], [1, 2, 6, 5, 2], [3, 0, 4, 7, 2]]:
		var p: Array = []
		var u: Array = []
		for i in 4:
			var q: Vector3 = c[f[i]]
			p.append(tf * q)
			u.append((Vector2(q.x, q.z) if f[4] == 0 else (Vector2(q.x, -q.y) if f[4] == 1 else Vector2(q.z, -q.y))) / tile + off)
		_quad(s, p, u, col)


## A round post, `n` sided.
func _post(t: String, r: float, y0: float, y1: float, at: Vector3, col: Color, n := 10, r1 := -1.0) -> void:
	var s := _st(t)
	if r1 < 0.0:
		r1 = r
	var top := at + Vector3(0, y1, 0)
	for i in n:
		var a := Vector3(cos(TAU * i / n), 0, sin(TAU * i / n))
		var b := Vector3(cos(TAU * (i + 1) / n), 0, sin(TAU * (i + 1) / n))
		var u0 := float(i) / n * r * 6.3 / 1.8
		var u1 := float(i + 1) / n * r * 6.3 / 1.8
		_quad(s, [at + a * r + Vector3(0, y0, 0), at + b * r + Vector3(0, y0, 0), at + b * r1 + Vector3(0, y1, 0), at + a * r1 + Vector3(0, y1, 0)], [Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, -(y1 - y0) / 1.8), Vector2(u0, -(y1 - y0) / 1.8)], col)
		_tri(s, top, top + a * r1, top + b * r1, Vector2.ZERO, Vector2(a.x, a.z) * r1 / 1.8, Vector2(b.x, b.z) * r1 / 1.8, col)


func _add(mesh: Mesh, m: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


func _commit() -> void:
	for key in _batch:
		var parts: PackedStringArray = str(key).split("|")
		_add((_batch[key] as SurfaceTool).commit(), _mat(tex(parts[0]) if parts[0] != "" else null), parts.size() == 1)
	_batch.clear()


# --- Ground --------------------------------------------------------------------------------

## Base texture and colour, by what the building stands on.
const BASES := {
	"road": ["forest_ground_04", "b4aea6"], "park": ["aerial_grass_rock", "a4ac94"], "lot": ["gravel_stones", "b8b2a8"],
	"square": ["forest_ground_04", "b0a89c"], "yard": ["forest_ground_04", "c0ac98"], "under": ["damaged_concrete_floor", "c0b8ac"],
}


## The colour of the dust a building turned to.
func _grit() -> Color:
	var c: Color = {"brick": Color("c8b0a2"), "stone": Color("c4beb2")}.get(RuinMap.KINDS[spec["card"]["kind"]][2][0], Color("c6c0b4"))
	return c.lerp(Color(RuinMap.KINDS[spec["card"]["kind"]][2][1]), 0.22).darkened(0.12)


func _ground() -> void:
	var sz: Vector2 = spec["size"]
	var st := 20.0
	var w := int((sz.x + MARGIN * 2) / st)
	var h := int((sz.y + MARGIN * 2) / st)
	var buf := PackedByteArray()
	buf.resize(w * h * 4)
	var org := Vector2(MARGIN, MARGIN)
	for q in spec["paint"]:
		var ch: int = q[0]
		if ch == 3:
			_shade.append([q[1], (q[2] as Vector2) * 2.6, q[3], 0.9])
			continue
		if ch == 4:
			ch = 3
		if q[1] is Vector2:
			var c: Vector2 = q[1] + org
			var r: Vector2 = q[2]
			var R := maxf(r.x, r.y) * 1.15
			var ca := cos(-float(q[3]))
			var sa := sin(-float(q[3]))
			for y in range(maxi(0, int((c.y - R) / st)), mini(h, int((c.y + R) / st) + 1)):
				for x in range(maxi(0, int((c.x - R) / st)), mini(w, int((c.x + R) / st) + 1)):
					var dx := x * st - c.x
					var dy := y * st - c.y
					var ex := (dx * ca - dy * sa) / r.x
					var ey := (dx * sa + dy * ca) / r.y
					var d := ex * ex + ey * ey
					if d < 1.32:
						var i := (y * w + x) * 4 + ch
						buf[i] = maxi(buf[i], int(minf((1.15 - sqrt(d)) * 2.2, 1.0) * 255.0 * float(q[4])))
		else:
			var pts: PackedVector2Array = q[1]
			var half: float = q[2]
			for k in pts.size() - 1:
				var a := pts[k] + org
				var b := pts[k + 1] + org
				var bb := Rect2(a, Vector2.ZERO).expand(b).grow(half + 20.0)
				for y in range(maxi(0, int(bb.position.y / st)), mini(h, int(bb.end.y / st) + 1)):
					for x in range(maxi(0, int(bb.position.x / st)), mini(w, int(bb.end.x / st) + 1)):
						var p := Vector2(x, y) * st
						var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
						if d < half + 20.0:
							var i := (y * w + x) * 4 + ch
							buf[i] = maxi(buf[i], int(minf((half + 20.0 - d) / 40.0, 1.0) * 255.0 * float(q[4])))
	var im := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, buf)
	if _shader == null:
		_shader = load("res://assets/shaders/ruin_ground.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("mask", ImageTexture.create_from_image(im))
	var base: Array = BASES[spec["site"]]
	m.set_shader_parameter("t_base", tex(base[0]))
	m.set_shader_parameter("c_base", Color(base[1]))
	m.set_shader_parameter("c_rub", _grit())
	m.set_shader_parameter("t_road", tex("aerial_asphalt_01"))
	m.set_shader_parameter("t_grass", tex("aerial_grass_rock"))
	m.set_shader_parameter("t_rub", tex("concrete_debris"))
	m.set_shader_parameter("t_pave", tex("concrete_pavers_02" if spec["site"] == "square" else "gravel_stones"))
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := [-org, Vector2(sz.x + MARGIN, -MARGIN), sz + org, Vector2(-MARGIN, sz.y + MARGIN)]
	var u := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		s.set_normal(Vector3.UP)
		s.set_uv(u[i])
		s.add_vertex(g(c[i], -0.01))
	_add(s.commit(), m, false)


## A piece of floor with torn edges.
func _floor(f: Dictionary, n_th: int) -> void:
	var src: PackedVector2Array = f["pts"]
	var pts := PackedVector2Array()
	for i in src.size():
		var a := src[i]
		var b := src[(i + 1) % src.size()]
		var n := maxi(1, int(a.distance_to(b) / 26.0))
		var o := (b - a).normalized().orthogonal()
		for k in n:
			var p := a.lerp(b, float(k) / n)
			pts.append(p + o * (noise.get_noise_2d(p.x * 3.0, p.y * 3.0) * 26.0 + rng.randf_range(-5.0, 5.0)))
	var ix := Geometry2D.triangulate_polygon(pts)
	if ix.is_empty():
		pts = src
		ix = Geometry2D.triangulate_polygon(pts)
	var y := 0.004 + 0.0015 * n_th
	var col := Color(f["col"])
	# The bare screed the covering has come off shows round it.
	var bare := PackedVector2Array()
	var mid := Vector2.ZERO
	for p in pts:
		mid += p / pts.size()
	for p in pts:
		bare.append(p + (p - mid).normalized() * (13.0 + 16.0 * noise.get_noise_2d(p.x * 5.0 + 90.0, p.y * 5.0)))
	_plate(bare, "dirty_concrete", Color("948c82"), y - 0.0008, 2.9, f["a"])
	_plate(pts, f["tex"], col, y, 2.4, f["a"], ix)
	# Pieces of the covering lying loose beside the edge.
	var s := _st(f["tex"], true)
	for i in range(0, pts.size(), 2):
		if lit.randf() < 0.45:
			continue
		var c := pts[i] + (pts[i] - mid).normalized() * lit.randf_range(-6.0, 40.0)
		var z := Vector2(lit.randf_range(6.0, 13.0), lit.randf_range(5.0, 9.0))
		var t := lit.randf() * TAU
		var q: Array = []
		var u: Array = []
		var o := Vector2(lit.randf(), lit.randf())
		for k in [Vector2(-1, -1), Vector2(1, -0.8), Vector2(0.8, 1), Vector2(-1, 0.7)]:
			q.append(g(c + (k * z).rotated(t), 0.013 + 0.012 * lit.randf()))
			u.append(o + k * z * pm / 2.4)
		_quad(s, q, u, col.darkened(lit.randf_range(-0.1, 0.25)))


## A flat piece of `t` with the outline `pts`.
func _plate(pts: PackedVector2Array, t: String, col: Color, y: float, tile: float, a: float, ix := PackedInt32Array()) -> void:
	if ix.is_empty():
		ix = Geometry2D.triangulate_polygon(pts)
	var s := _st(t, true)
	for i in range(0, ix.size(), 3):
		var p := [g(pts[ix[i]], y), g(pts[ix[i + 1]], y), g(pts[ix[i + 2]], y)]
		var u: Array = []
		for q in p:
			u.append(Vector2(q.x, q.z).rotated(-a) / tile)
		if (p[2] - p[0]).cross(p[1] - p[0]).y < 0.0:
			_tri(s, p[0], p[2], p[1], u[0], u[2], u[1], col)
		else:
			_tri(s, p[0], p[1], p[2], u[0], u[1], u[2], col)


## Grit over floors and ground: thick in the middle, thinning out unevenly.
func _spills() -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in spec["spills"]:
		var c: Vector2 = d["c"]
		var n := 14
		var rim: Array = []
		for i in n:
			var a := TAU * i / n
			rim.append(c + (Vector2.from_angle(a) * d["r"] * rng.randf_range(0.65, 1.3)).rotated(d["a"]))
		for i in n:
			for q in [[c, 1.0], [rim[i], 0.0], [rim[(i + 1) % n], 0.0]]:
				var p := g(q[0], 0.019)
				s.set_normal(Vector3.UP)
				s.set_color(Color(1, 1, 1, q[1]))
				s.set_uv(Vector2(p.x, p.z))
				s.add_vertex(p)
		for i in int(d["r"].x / 12.0):
			_chunks.append([c + (Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * d["r"]).rotated(d["a"]), rng.randf_range(0.05, 0.17), 0.0, rng.randf() < 0.12])
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/ruin_spill.gdshader")
	m.set_shader_parameter("tex", tex("concrete_debris"))
	m.set_shader_parameter("c_rub", _grit().lightened(0.04))
	m.render_priority = -2
	_add(s.commit(), m, false)


## Road markings and parking bays, worn away in places.
func _lines() -> void:
	for l in spec["lines"]:
		var pts: PackedVector2Array = l["pts"]
		var s := _st("dirty_concrete", true)
		for i in pts.size() - 1:
			if l["dash"] and (i % 2 == 1 or rng.randf() < 0.15):
				continue
			var a := pts[i]
			var b := pts[i + 1]
			if not l["dash"]:
				a = a.lerp(b, rng.randf_range(0.0, 0.25))
			if _buried((a + b) / 2.0):
				continue
			var d := (b - a).normalized().orthogonal() * 3.6
			_quad(s, [g(a - d, 0.002), g(a + d, 0.002), g(b + d, 0.002), g(b - d, 0.002)], [Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 1), Vector2(0, 1)], Color("d8cfb8"))


## Under rubble or a floor.
func _buried(p: Vector2) -> bool:
	for q in spec["paint"]:
		if q[0] == 2 and q[1] is Vector2 and ((p - q[1]).rotated(-q[3]) / q[2]).length() < 1.15:
			return true
	for f in spec["floors"]:
		if Geometry2D.is_point_in_polygon(p, f["pts"]):
			return true
	return false


# --- Walls --------------------------------------------------------------------------------------

## How high one course of bricks is.
const COURSE := 0.07


## A wall broken off at the top, built of short upright pieces: bricks break
## off course by course, concrete in slanting bites that show the coarse core
## between two coats of plaster and the bars inside.
func _wall(w: Dictionary) -> void:
	var src: PackedVector2Array = w["pts"]
	var look: Array = RuinMap.KINDS[spec["card"]["kind"]][2] if w["outer"] else ["plaster", "b4a894"]
	var brick: bool = look[0] == "brick"
	var step := 13.0
	var pts := PackedVector2Array()
	for i in src.size() - 1:
		var n := maxi(1, int(src[i].distance_to(src[i + 1]) / step))
		for k in n:
			pts.append(src[i].lerp(src[i + 1], float(k) / n))
	pts.append(src[src.size() - 1])
	var N := pts.size()
	var H: float = w["h"]
	var hs := PackedFloat32Array()  # of the piece from i to i + 1
	var gap := PackedByteArray()  # a window opening
	var shift := rng.randf() * 11.0
	for i in N - 1:
		# Highest in the middle of a run, crumbling to both ends; window
		# openings along an outer wall.
		var e := minf(i + 0.5, N - 1.5 - i) * step
		var h := H * clampf(0.2 + e / 130.0, 0.0, 1.0)
		h *= 0.8 + 0.35 * noise.get_noise_2d(pts[i].x * 1.6, pts[i].y * 1.6) + rng.randf_range(-0.1, 0.1)
		var open: bool = w["outer"] and N > 18 and e > 40.0 and fposmod(i + shift, 11.0) < 4.0
		if open:
			h = H * 0.4
		h = clampf(h, 0.1, H)
		hs.append(snappedf(h, COURSE) if brick else h)
		gap.append(1 if open else 0)
	var th := 16.0 if w["outer"] else 11.0
	var L := PackedVector2Array()
	var R := PackedVector2Array()
	var foot := [PackedVector2Array(), PackedVector2Array()]
	for i in N:
		var d0 := (pts[i] - pts[maxi(i - 1, 0)]).normalized()
		var d1 := (pts[mini(i + 1, N - 1)] - pts[i]).normalized()
		if i == 0:
			d0 = d1
		if i == N - 1:
			d1 = d0
		var t := (d0 + d1).normalized()
		var o := t.orthogonal() * th / 2.0 / maxf(0.5, t.dot(d0))
		L.append(pts[i] + o * rng.randf_range(0.94, 1.06))
		R.append(pts[i] - o * rng.randf_range(0.94, 1.06))
		foot[0].append(pts[i] + o * (1.0 + 44.0 / th))
		foot[1].append(pts[i] - o * (1.0 + 44.0 / th))
	_foot.append(foot)
	var side := _st({"brick": "red_brick_plaster_patch_02", "stone": "broken_wall"}.get(look[0], "rebar_reinforced_concrete"))
	var core := _st("concrete_debris", true)
	var col := Color(look[1])
	var inner := col.lerp(Color("cfc6b6"), 0.45)
	var dark := Color("6a625a")
	var cap := col.darkened(0.12) if brick else Color(look[1]).lerp(Color("a89e90"), 0.75)
	var len := rng.randf() * 3.0
	var was := hs[0]
	for i in N - 1:
		var l2 := len + pts[i].distance_to(pts[i + 1]) * pm
		var h0 := hs[i]
		var h1 := hs[i]
		if not brick and not gap[i] and i < N - 2 and not gap[i + 1] and lit.randf() < 0.86:
			# Slanting bites with a sharp break now and then.
			h1 = hs[i + 1]
		# The pictures are drawn tall, for walls are seen from steeply above.
		for sd in [L, R]:
			var c: Color = col if sd == L else inner
			_grad(side, [g(sd[i]), g(sd[i + 1]), g(sd[i + 1], h1), g(sd[i], h0)], [Vector2(len, 0) / 1.6, Vector2(l2, 0) / 1.6, Vector2(l2 / 1.6, -h1 / 3.4), Vector2(len / 1.6, -h0 / 3.4)], c * dark, c)
		if brick:
			# The top course seen from above: two bricks side by side.
			_quad(side, [g(L[i], h0), g(L[i + 1], h1), g(R[i + 1], h1), g(R[i], h0)], [Vector2(len, 0.0) / 1.6, Vector2(l2, 0.0) / 1.6, Vector2(l2, 0.2) / 1.6, Vector2(len, 0.2) / 1.6], cap.darkened(rng.randf() * 0.2))
		else:
			var a := [L[i], L[i].lerp(R[i], 0.17), L[i].lerp(R[i], 0.83), R[i]]
			var b := [L[i + 1], L[i + 1].lerp(R[i + 1], 0.17), L[i + 1].lerp(R[i + 1], 0.83), R[i + 1]]
			var sink := 0.0 if gap[i] else 0.022
			for k in 3:
				var y0 := h0 - (sink if k == 1 else 0.0)
				var y1 := h1 - (sink if k == 1 else 0.0)
				_quad(core if k == 1 else side, [g(a[k], y0), g(b[k], y1), g(b[k + 1], y1), g(a[k + 1], y0)], [Vector2(len, 0.02 + k * 0.05), Vector2(l2, 0.02 + k * 0.05), Vector2(l2, 0.12 + k * 0.05), Vector2(len, 0.12 + k * 0.05)], cap if k == 1 else (col if k == 0 else inner).lightened(0.15))
		# The broken face between two pieces.
		if i > 0 and absf(h0 - was) > 0.005:
			var lo := minf(h0, was) - 0.03
			var hi := maxf(h0, was)
			_quad(side if brick else core, [g(L[i], lo), g(R[i], lo), g(R[i], hi), g(L[i], hi)], [Vector2(len, 0), Vector2(len + 0.12, 0), Vector2(len + 0.12, lo - hi), Vector2(len, lo - hi)], cap.darkened(0.25))
		len = l2
		was = h1
	for i in [0, N - 1]:
		var h := hs[mini(i, N - 2)]
		_grad(side if brick else core, [g(L[i]), g(R[i]), g(R[i], h), g(L[i], h)], [Vector2(0, 0), Vector2(0.12, 0), Vector2(0.12, -h / 1.6), Vector2(0, -h / 1.6)], cap * dark, cap)
	_wall_bits(pts, hs, gap, brick, th, H)
	for i in range(0, N - 1, 3):
		if rng.randf() < 0.2 + (1.0 - hs[i] / H) * 0.6:
			var o := (pts[mini(i + 1, N - 1)] - pts[maxi(i - 1, 0)]).normalized().orthogonal()
			_chunks.append([pts[i] + o * rng.randf_range(-36, 36), rng.randf_range(0.09, 0.26), 0.0, 2 if brick and rng.randf() < 0.7 else 0])


## Loose bricks and bent bars on a broken top, sills and what is left of the
## frames in the windows, and litter at the foot.
func _wall_bits(pts: PackedVector2Array, hs: PackedFloat32Array, gap: PackedByteArray, brick: bool, th: float, H: float) -> void:
	var N := pts.size()
	var i := 0
	while i < N - 1:
		var d := pts[i + 1] - pts[i]
		var b := turn(d.angle())
		if gap[i]:
			var j := i
			while j < N - 1 and gap[j]:
				j += 1
			var a := pts[i]
			var e := pts[j]
			var m := (a + e) / 2.0
			var y := hs[i]
			var fb := turn((e - a).angle())
			var l := a.distance_to(e) * pm
			_box("dirty_concrete", Vector3(l, 0.035, (th + 7.0) * pm), Transform3D(fb, g(m, y + 0.017)), Color("cfc8bc"))
			var wood := Color("d8d2c4") if not brick else Color("8c7a68")
			for k in [0.04, 0.5, 0.96]:
				var up := lit.randf_range(0.05, H * 0.5) * (0.6 if k == 0.5 else 1.0)
				_box("wood_planks_dirt|flat", Vector3(0.035, up, 0.035), Transform3D(fb * Basis(Vector3.BACK, lit.randf_range(-0.12, 0.12)), g(a.lerp(e, k), y + 0.03 + up / 2.0)), wood)
			_box("wood_planks_dirt|flat", Vector3(l * 0.94, 0.03, 0.035), Transform3D(fb, g(m, y + 0.05)), wood)
			var o := (e - a).normalized().orthogonal() * (1.0 if lit.randf() < 0.5 else -1.0)
			_litter.append([GLASS, m + o * lit.randf_range(34.0, 52.0), lit.randf_range(70.0, 105.0), lit.randf() * TAU])
			i = j
			continue
		if brick and lit.randf() < 0.3:
			_chunks.append([pts[i].lerp(pts[i + 1], 0.5), 0.13, hs[i], 2])
		elif not brick and lit.randf() < 0.16:
			for k in 2:
				var up := lit.randf_range(0.08, 0.24)
				_box("|flat", Vector3(0.018, up, 0.018), Transform3D(b * Basis(Vector3.RIGHT, lit.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, lit.randf_range(-0.5, 0.5)), g(pts[i].lerp(pts[i + 1], k * 0.8), hs[i] + up * 0.42)), Color("6e4632"))
		if lit.randf() < 0.13:
			var o := d.normalized().orthogonal() * (1.0 if lit.randf() < 0.5 else -1.0)
			_litter.append([(BRICKS if lit.randf() < 0.5 else FEW) if brick else (LUMPS if lit.randf() < 0.45 else SHARDS), pts[i] + o * lit.randf_range(26.0, 50.0), lit.randf_range(70.0, 105.0), lit.randf() * TAU])
		i += 1


# --- Rubble -----------------------------------------------------------------------------------------

func _heap(h: Dictionary) -> void:
	var s := _st("rubble")
	var seg := 20
	var rings := 5
	var P: Array = []
	var c: Vector2 = h["c"]
	var r2: Vector2 = h["r"]
	for r in rings + 1:
		var row: Array = []
		for k in seg:
			var a := TAU * k / seg
			var f := float(r) / rings
			var wob := 1.0 + 0.5 * noise.get_noise_2d(c.x + cos(a) * 90.0, c.y + sin(a) * 90.0)
			var q := c + (Vector2.from_angle(a) * f * wob * r2).rotated(h["a"])
			var y: float = h["h"] * pow(maxf(0.0, 1.0 - f * f), 0.8) * (0.8 + 0.8 * noise.get_noise_2d(q.x * 1.5, q.y * 1.5))
			row.append(g(q, maxf(y, 0.0) if r < rings else -0.03))
		P.append(row)
	var col := Color("5c5852") if spec["site"] == "under" and not Rect2(Vector2.ZERO, spec["size"]).grow(-60.0).has_point(c) else Color("b8aea0")
	# Smooth over the facets, so the painted rubble makes the shape.
	var nor: Array = []
	for r in rings + 1:
		var row: Array = []
		for k in seg:
			var a: Vector3 = P[mini(r + 1, rings)][k] - P[maxi(r - 1, 0)][k]
			var b: Vector3 = P[r][(k + 1) % seg] - P[r][(k + seg - 1) % seg]
			var n := b.cross(a)
			row.append(Vector3.UP if r == 0 or n.length_squared() < 1e-12 else (n if n.y > 0.0 else -n).normalized())
		nor.append(row)
	for r in rings:
		for k in seg:
			var k2 := (k + 1) % seg
			for q in [[r, k], [r + 1, k], [r + 1, k2], [r, k], [r + 1, k2], [r, k2]]:
				var t: Vector3 = P[q[0]][q[1]]
				s.set_normal(nor[q[0]][q[1]])
				s.set_color(col.darkened(0.22 * q[0] / rings))
				s.set_uv(Vector2(t.x, t.z) / 1.7)
				s.add_vertex(t)
	var brick: bool = RuinMap.KINDS[spec["card"]["kind"]][2][0] == "brick"
	for i in int(r2.length() / 6.5):
		var a := rng.randf() * TAU
		var f := sqrt(rng.randf()) * 1.15
		_chunks.append([c + (Vector2.from_angle(a) * f * r2).rotated(h["a"]), rng.randf_range(0.12, 0.42) * (1.2 - f * 0.5), h["h"] * maxf(0.0, 1.0 - f * f) * 0.8, _piece(brick)])
	for i in 3:
		var a := lit.randf() * TAU
		_litter.append([(BRICKS if brick else (LUMPS if i == 0 else SHARDS)) if i < 2 else BOARDS, c + (Vector2.from_angle(a) * r2 * 1.08).rotated(h["a"]), lit.randf_range(85.0, 120.0), lit.randf() * TAU])


## What a lump in a heap is: 0 concrete, 1 red concrete, 2 a brick, 3 a board,
## 4 a bar.
func _piece(brick: bool) -> int:
	var r := rng.randf()
	if r < (0.42 if brick else 0.06):
		return 2
	return 3 if r > 0.93 else (4 if r > 0.86 and not brick else 0)


## An upper floor that came down: a plate with a torn edge and its bars.
func _slab(d: Dictionary) -> void:
	var frame: bool = d.get("frame", false)
	var t := "dirty_concrete" if d["tex"] == 0 else str(RuinMap.KINDS[spec["card"]["kind"]][1][0][0])
	var col := Color("cfc6b8") if d["tex"] == 0 else Color(RuinMap.KINDS[spec["card"]["kind"]][1][0][1])
	var sz: Vector2 = d["sz"] * pm
	var pts := PackedVector2Array()
	var cs := [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
	for i in 4:
		for k in 5:
			var p: Vector2 = cs[i].lerp(cs[(i + 1) % 4], k / 5.0) * sz
			pts.append(p * (1.0 - (0.17 if i in [0, 1] and not frame else 0.05) * rng.randf()))
	var ix := Geometry2D.triangulate_polygon(pts)
	var b := turn(d["a"]) * Basis(Vector3.RIGHT, d["tilt"].x) * Basis(Vector3.BACK, d["tilt"].y)
	var o := g(d["c"], d["lift"])
	var th := 0.34 if frame else 0.13
	var s := _st(t)
	for i in range(0, ix.size(), 3):
		var p: Array = []
		var u: Array = []
		for j in 3:
			var q := pts[ix[i + j]]
			p.append(o + b * Vector3(q.x, th, q.y))
			u.append(q / 1.7 + d["c"] * 0.01)
		_tri(s, p[0], p[1], p[2], u[0], u[1], u[2], col)
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		var u0 := (p.x + p.y) / 1.7
		var u1 := (q.x + q.y) / 1.7
		_quad(_st("dirty_concrete"), [o + b * Vector3(p.x, th, p.y), o + b * Vector3(q.x, th, q.y), o + b * Vector3(q.x, -0.25, q.y), o + b * Vector3(p.x, -0.25, p.y)], [Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 0.2), Vector2(u0, 0.2)], Color("a89e90"))
	if not frame:
		# It cracked as it fell, and rubble landed on it.
		var brick: bool = RuinMap.KINDS[spec["card"]["kind"]][2][0] == "brick"
		for i in maxi(3, int(sz.x * sz.y / 0.9)):
			var q := Vector2(lit.randf_range(-0.31, 0.31), lit.randf_range(-0.31, 0.31)) * sz
			var what: int = CRACK if i % 2 == 0 else (FEW if brick else SHARDS)
			var z := minf(minf(sz.x, sz.y) * 0.36, lit.randf_range(0.75, 1.5) if what == CRACK else lit.randf_range(0.7, 1.0)) / pm
			_litter.append([what, d["c"], z, lit.randf() * TAU, Transform3D(b, o + b * Vector3(q.x, th + 0.006, q.y))])
	if frame:
		# A tower's face, lying on its back: rows of window holes.
		var nx := maxi(2, int(sz.x / 0.95))
		var ny := maxi(2, int(sz.y / 0.95))
		for x in nx:
			for y in ny:
				var q := Vector2((x + 0.5) / nx - 0.5, (y + 0.5) / ny - 0.5) * sz * 0.9
				var broken := rng.randf() < 0.45
				_box("", Vector3(0.62, 0.02, 0.42), Transform3D(b, o + b * Vector3(q.x, th + 0.006, q.y)), Color("24221f") if broken else Color("5a6a70"))
				_box("dirty_concrete", Vector3(0.7, 0.06, 0.06), Transform3D(b, o + b * Vector3(q.x, th + 0.02, q.y + 0.25)), Color("a89c8c"))
				if not broken:
					_box("", Vector3(0.03, 0.03, 0.42), Transform3D(b, o + b * Vector3(q.x, th + 0.015, q.y)), Color("b4ac9c"))
	for i in 6:
		var l := rng.randf_range(0.15, 0.4)
		_box("", Vector3(0.022, 0.022, l), Transform3D(b * Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)), o + b * Vector3(lerpf(-0.42, 0.42, i / 5.0) * sz.x, th * 0.5, -sz.y * 0.42 - l * 0.4)), Color("6a4030"))
	for i in 10:
		_chunks.append([d["c"] + (Vector2(rng.randf_range(-0.62, 0.62), rng.randf_range(-0.62, 0.62)) * d["sz"]).rotated(d["a"]), rng.randf_range(0.08, 0.22), 0.0, false])


## A roof beam on the floor: a rusted I-section.
func _beam(d: Dictionary) -> void:
	var l: float = d["l"] * pm
	var tf := Transform3D(turn(d["a"]) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05)), g(d["c"], 0.1))
	var col := Color("8a5a40")
	for y in [-0.08, 0.08]:
		_box("dirty_concrete", Vector3(l, 0.025, 0.17), tf * Transform3D(Basis(), Vector3(0, y, 0)), col)
	_box("dirty_concrete", Vector3(l, 0.15, 0.03), tf, col.darkened(0.25))


## Columns and the fountain.
func _block(d: Dictionary) -> void:
	var o := g(d["c"])
	var r: float = d["r"] * pm
	if d.has("fountain"):
		_post("dirty_concrete", r, 0.0, 0.3, o, Color("c0b6a4"), 20)
		_post("", r * 0.88, 0.0, 0.306, o, Color("44605e"), 20)
		_post("dirty_concrete", r * 0.26, 0.3, 0.66, o, Color("b4aa98"), 12)
		_post("dirty_concrete", r * 0.18, 0.62, 0.74, o, Color("b4aa98"), 12, r * 0.44)
		return
	_box("dirty_concrete", Vector3(r * 1.7, d["h"], r * 1.7), Transform3D(turn(d["c"].x), o + Vector3(0, d["h"] / 2.0, 0)), Color("b4ac9e"))
	for i in 4:
		_chunks.append([d["c"] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(30, 60), rng.randf_range(0.1, 0.24), 0.0, false])


## Which sixth of the floor a point lies in. Things cut up this way are
## skipped by the camera when that part is off the screen (a screen shows
## about a sixth of the floor).
func _part(p: Vector2) -> int:
	var s: Vector2 = spec["size"]
	return clampi(int(p.x / s.x * 2.0), 0, 1) + 2 * clampi(int(p.y / s.y * 3.0), 0, 2)


func _scatter_chunks() -> void:
	var dark := 0.35 if spec["site"] == "under" else 0.0
	var m := _mat(tex("dirty_concrete"))
	# None through a drum.
	_chunks = _chunks.filter(func(c: Array) -> bool:
		for d in spec["drums"]:
			if (d["c"] as Vector2).distance_to(c[0]) < 34.0:
				return false
		return true)
	for n in 9:
		# Broken lumps, and straight-edged things: bricks, boards, bars.
		var box := n >= 6
		var list := _chunks.filter(func(c: Array) -> bool: return (int(c[3]) >= 2) == box and (_part(c[0]) >> 1 == n - 6 if box else _part(c[0]) == n))
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _chunk_mesh(41, 0.03 if box else 0.2)
		mm.instance_count = list.size()
		for i in list.size():
			var c: Array = list[i]
			var k: float = c[1]
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
			var z := Vector3(k * rng.randf_range(0.8, 1.7), k * rng.randf_range(0.7, 1.2), k)
			var col := Color("c4bcae") if int(c[3]) == 0 else Color("8c6656")
			match int(c[3]):
				2:
					z = Vector3(0.16 if rng.randf() < 0.6 else 0.09, 0.1, 0.078)
					col = [Color("a8644c"), Color("8c5644"), Color("b88468"), Color("9c6c5c")][rng.randi() % 4]
				3:
					z = Vector3(rng.randf_range(0.3, 0.75), 0.035, rng.randf_range(0.05, 0.09))
					col = Color("a08a70")
				4:
					z = Vector3(rng.randf_range(0.3, 0.7), 0.03, 0.02)
					col = Color("6e4632")
			mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(z), g(c[0], c[2])))
			mm.set_instance_color(i, col.darkened(dark + rng.randf() * 0.22))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		if box:
			# Too thin for a shadow anyone would miss.
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


static func _chunk_mesh(sd: int, rough: float) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = sd
	var c: Array = []
	for i in 8:
		c.append(Vector3((i & 1) - 0.5, ((i >> 1) & 1) * 0.55, ((i >> 2) & 1) - 0.5) + Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-0.6, 0.6), r.randf_range(-1.0, 1.0)) * rough)
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in [[2, 3, 7, 6], [0, 1, 3, 2], [4, 6, 7, 5], [0, 2, 6, 4], [1, 5, 7, 3]]:
		for i in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = c[f[i]]
			s.set_color(Color.WHITE)
			s.set_uv(Vector2(p.x + p.y, p.z + p.y) * 0.4)
			s.add_vertex(p)
	s.generate_normals()
	return s.commit()


# --- Things ---------------------------------------------------------------------------------------------

## Share of a prop's size its shadow box takes. Kept under the seat of a sofa,
## the floor of a crate and so on, or they would lie in its shadow.
const CASTS := {
	"lamp": Vector3(0.12, 0.96, 0.12), "trashbag": Vector3(0.55, 0.45, 0.55), "tank": Vector3(0.6, 0.7, 0.6), "pot": Vector3(0.6, 0.5, 0.6),
	"pcrate": Vector3(0.9, 0.12, 0.9), "bed": Vector3(0.9, 0.2, 0.9), "sofa": Vector3(0.85, 0.35, 0.8), "planter": Vector3(0.9, 0.55, 0.9),
	"covered_car": Vector3(0.8, 0.45, 0.85), "barrier": Vector3(0.92, 0.9, 0.35), "schooldesk": Vector3(0.8, 0.6, 0.6), "trashcan": Vector3(0.8, 0.8, 0.8),
}


func _props() -> void:
	if _models.is_empty():
		var sc := (load(DIR + "props.glb") as PackedScene).instantiate()
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			_models[str(mi.name)] = (mi as MeshInstance3D).mesh
		sc.free()
	var parts := {}
	var casts := {}
	for p in spec["props"]:
		var mesh: Mesh = _models.get(p["m"])
		if mesh == null:
			continue
		var n := _part(p["p"])
		if not parts.has(n):
			parts[n] = SurfaceTool.new()
			parts[n].begin(Mesh.PRIMITIVE_TRIANGLES)
		var s: SurfaceTool = parts[n]
		var b := turn(p["yaw"]) * Basis.from_scale(Vector3.ONE * K * float(p["s"]))
		# A plain box inside it throws the shadow: half the triangles.
		var bb := mesh.get_aabb()
		if p["m"] != "tyre" and p["m"] != "rim":
			var w: Vector3 = CASTS.get(p["m"], Vector3(0.9, 0.93, 0.9))
			var box := BoxMesh.new()
			box.size = bb.size * w
			if not casts.has(n):
				casts[n] = SurfaceTool.new()
				casts[n].begin(Mesh.PRIMITIVE_TRIANGLES)
			casts[n].append_from(box, 0, Transform3D(b, g(p["p"])) * Transform3D(Basis(), Vector3(0, bb.size.y * w.y / 2.0, 0)))
		if p["m"] == "tyre" or p["m"] == "rim":
			# Lying flat.
			s.append_from(mesh, 0, Transform3D(b * Basis(Vector3.RIGHT, PI / 2.0), g(p["p"], 0.06)) * Transform3D(Basis(), Vector3(0, -mesh.get_aabb().size.y / 2.0, 0)))
		else:
			s.append_from(mesh, 0, Transform3D(b, g(p["p"])))
		if p["m"] == "desk":
			# What was on it when they left.
			var top := g(p["p"], bb.end.y * K * float(p["s"]) + 0.004)
			for x in [-0.26, 0.24]:
				if lit.randf() < 0.8:
					_litter.append([[PAPERS, PAPERS, BOOKS, TINS][lit.randi() % 4], p["p"], lit.randf_range(46.0, 54.0), lit.randf() * TAU, Transform3D(turn(p["yaw"]), top) * Transform3D(Basis(), Vector3(bb.size.x * K * float(p["s"]) * x, 0, 0))])
		if float(p["b"]) > 20.0:
			_shade.append([p["p"], Vector2(p["b"], p["b"]) * 2.7, 0.0, 0.5])
	var m := _mat(tex("props"))
	m.vertex_color_use_as_albedo = false
	m.cull_mode = BaseMaterial3D.CULL_BACK
	for n in parts:
		_add(parts[n].commit(), m, false)
	for n in casts:
		_add(casts[n].commit(), m).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## Loft: rings of [x, half width, y bottom, y top, tumble] along the length.
func _loft(tf: Transform3D, rings: Array, t: String, col: Color) -> void:
	var s := _st(t)
	var P: Array = []
	for r in rings:
		var x: float = r[0]
		var w: float = r[1]
		var tw: float = w * float(r[4])
		var mid := lerpf(r[2], r[3], 0.7)
		P.append([Vector3(x, r[2], -w), Vector3(x, mid, -w), Vector3(x, r[3], -tw), Vector3(x, r[3], tw), Vector3(x, mid, w), Vector3(x, r[2], w)])
	for i in P.size() - 1:
		for k in 5:
			var q := [P[i][k], P[i + 1][k], P[i + 1][k + 1], P[i][k + 1]]
			var u: Array = []
			var pp: Array = []
			for z in q:
				u.append(Vector2(z.x, z.z + z.y) * 0.5)
				pp.append(tf * z)
			_quad(s, pp, u, col)
	for e in [P[0], P[P.size() - 1]]:
		for f in [[0, 1, 4], [0, 4, 5], [1, 2, 3], [1, 3, 4]]:
			_tri(s, tf * e[f[0]], tf * e[f[1]], tf * e[f[2]], Vector2.ZERO, Vector2(0.2, 0), Vector2(0.2, 0.2), col)


func _car(c: Dictionary) -> void:
	var tf := Transform3D(turn(c["yaw"]), g(c["p"]))
	var burnt: bool = c["burnt"]
	var paint := Color(c["col"]).lightened(0.12)
	if c["kind"] != "car":
		_long(tf, c, paint)
		return
	if burnt:
		paint = Color("6a5248")
	var glass := Color("2a343a") if not burnt else Color("120f0d")
	_loft(tf, [[-1.5, 0.46, 0.16, 0.4, 0.8], [-1.42, 0.56, 0.14, 0.5, 0.9], [-0.95, 0.61, 0.12, 0.56, 0.92], [0.55, 0.61, 0.12, 0.56, 0.92], [1.3, 0.58, 0.14, 0.47, 0.88], [1.5, 0.47, 0.17, 0.36, 0.8]], "dirty_concrete", paint)
	_loft(tf, [[-1.12, 0.5, 0.52, 0.56, 0.95], [-0.72, 0.52, 0.52, 0.82, 0.8], [0.12, 0.52, 0.52, 0.83, 0.8], [0.66, 0.5, 0.5, 0.55, 0.95]], "", glass)
	_loft(tf, [[-0.7, 0.42, 0.8, 0.86, 0.92], [-0.6, 0.43, 0.8, 0.88, 0.92], [0.02, 0.43, 0.8, 0.885, 0.92], [0.12, 0.42, 0.8, 0.86, 0.92]], "dirty_concrete", paint)
	for x in [-0.95, 0.95]:
		for z in [-0.56, 0.56]:
			_box("", Vector3(0.42, 0.4, 0.15), tf * Transform3D(Basis(), Vector3(x, 0.2, z)), Color("1a1a1a"))
	# Seams of the bonnet and the boot, mirrors, bumpers.
	var seam := paint.darkened(0.55)
	for x in [[0.74, 1.0], [-1.16, 0.9]]:
		_box("", Vector3(0.022, 0.012, x[1]), tf * Transform3D(Basis(), Vector3(x[0], 0.548, 0)), seam)
	for z in [-1.0, 1.0]:
		_box("", Vector3(0.62, 0.012, 0.02), tf * Transform3D(Basis(Vector3.BACK, -0.09), Vector3(1.03, 0.522, z * 0.45)), seam)
		_box("dirty_concrete", Vector3(0.1, 0.07, 0.13), tf * Transform3D(Basis(), Vector3(0.44, 0.6, z * 0.66)), paint.darkened(0.2))
	for x in [-1.5, 1.5]:
		_box("dirty_concrete", Vector3(0.09, 0.12, 1.0), tf * Transform3D(Basis(), Vector3(x, 0.24, 0)), Color("55524e"))
	# The windscreen, starred by a blow, and glass on the bonnet.
	_litter.append([GLASS, c["p"], 44.0, lit.randf() * TAU, tf * Transform3D(Basis(Vector3.BACK, -0.48), Vector3(0.42, 0.7, lit.randf_range(-0.2, 0.2)))])
	_litter.append([GLASS, c["p"], 52.0, lit.randf() * TAU, tf * Transform3D(Basis(Vector3.BACK, -0.09), Vector3(0.98, 0.55, lit.randf_range(-0.15, 0.15)))])
	if not burnt:
		for z in [-0.42, 0.42]:
			_box("", Vector3(0.1, 0.09, 0.2), tf * Transform3D(Basis(), Vector3(1.42, 0.36, z)), Color("d8d4c4"))
			_box("", Vector3(0.06, 0.08, 0.2), tf * Transform3D(Basis(), Vector3(-1.46, 0.38, z)), Color("8c2420"))
	_shade.append([c["p"], Vector2(280, 128), c["yaw"], 0.75])


## A bus, or a shipping container.
func _long(tf: Transform3D, c: Dictionary, paint: Color) -> void:
	var l: float = c["box"].x * pm / 2.0
	var w: float = c["box"].y * pm / 2.0
	_shade.append([c["p"], c["box"] * 1.25, c["yaw"], 0.8])
	if c["kind"] == "box":
		_box("dirty_concrete", Vector3(l * 2.0, 1.2, w * 2.0), tf * Transform3D(Basis(), Vector3(0, 0.6, 0)), paint)
		for i in 26:
			var x := lerpf(-l + 0.08, l - 0.08, i / 25.0)
			_box("", Vector3(0.05, 0.02, w * 1.9), tf * Transform3D(Basis(), Vector3(x, 1.205, 0)), paint.darkened(0.38))
			for z in [-1.0, 1.0]:
				_box("", Vector3(0.05, 1.1, 0.02), tf * Transform3D(Basis(), Vector3(x, 0.6, z * w)), paint.darkened(0.38))
		return
	var h := 1.15
	_loft(tf, [[-l, w * 0.86, 0.12, h * 0.9, 0.8], [-l + 0.12, w, 0.1, h, 0.84], [l - 0.12, w, 0.1, h, 0.84], [l, w * 0.86, 0.12, h * 0.9, 0.8]], "dirty_concrete", paint)
	var trim := paint.darkened(0.3)
	for i in 12:
		_box("", Vector3(0.04, 0.02, w * 1.6), tf * Transform3D(Basis(), Vector3(lerpf(-l + 0.2, l - 0.2, i / 11.0), h + 0.01, 0)), trim)
	for x in [-0.5, 0.45]:
		_box("dirty_concrete", Vector3(0.62, 0.12, w * 0.95), tf * Transform3D(Basis(), Vector3(x * l, h + 0.05, 0)), trim)
		for k in 4:
			_box("", Vector3(0.05, 0.02, w * 0.75), tf * Transform3D(Basis(), Vector3(x * l - 0.21 + k * 0.14, h + 0.12, 0)), Color("1a1e20"))
	for z in [-1.0, 1.0]:
		for i in 6:
			_box("", Vector3(l * 0.22, 0.34, 0.03), tf * Transform3D(Basis(), Vector3(lerpf(-l * 0.8, l * 0.8, i / 5.0), 0.72, z * (w + 0.004))), Color("1a1e20"))


func _drum(p: Vector2) -> void:
	var o := g(p)
	var col := Color("7a4a34")
	_post("dirty_concrete", 0.2, 0.0, 0.52, o, col, 12)
	_post("", 0.17, 0.0, 0.526, o, Color("16110e"), 12)
	for y in [0.17, 0.35]:
		_post("dirty_concrete", 0.212, y - 0.012, y + 0.012, o, col.lightened(0.15), 12)
	_shade.append([p, Vector2(70, 70), 0.0, 0.6])
	if FloorMap.LIGHT == "moon":
		v.add_drum_fire(o + Vector3(0, 0.5, 0))


## Trees and low bushes: sprays of leaves in one multimesh.
func _trees() -> void:
	if spec["trees"].is_empty():
		return
	var tf: Array = []
	var col: Array = []
	for t in spec["trees"]:
		var o := g(t["p"])
		var k: float = t["s"]
		var hue := rng.randf_range(-0.1, 0.1)
		_post("", 0.12 * k, 0.0, 1.1 * k, o, Color("5c4a3a"), 6, 0.07 * k)
		_shade.append([t["p"], Vector2(200, 200) * k, 0.0, 0.55])
		for i in 34:
			var d := Vector3(rng.randfn(), absf(rng.randfn()) * 0.7, rng.randfn()).normalized() * rng.randf_range(0.45, 1.0)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI / 2 + rng.randf_range(-0.6, 0.6))
			tf.append(Transform3D(b.scaled(Vector3.ONE * k * rng.randf_range(0.85, 1.35)), o + Vector3(d.x * 0.95, 1.0 + d.y * 0.7, d.z * 0.95) * k))
			col.append(Color(1.0 + hue, 1.0, 1.0 - hue * 0.5).darkened(0.45 * (1.0 - d.y)))
		# A bush or two at its foot.
		for j in 2:
			var bp: Vector2 = t["p"] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(70, 120) * k
			for i in 5:
				var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI / 2 + rng.randf_range(-0.5, 0.5))
				tf.append(Transform3D(b.scaled(Vector3.ONE * rng.randf_range(0.35, 0.55)), g(bp + Vector2(rng.randf_range(-16, 16), rng.randf_range(-16, 16)), rng.randf_range(0.08, 0.25))))
				col.append(Color(0.9, 0.85, 0.7).darkened(rng.randf() * 0.3))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(0.8, 0.8)
	mm.mesh = q
	mm.instance_count = tf.size()
	for i in tf.size():
		mm.set_instance_transform(i, tf[i])
		mm.set_instance_color(i, col[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := _mat(_leaf_texture())
	m.albedo_color = Color("d8d4b0")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	mi.material_override = m
	root.add_child(mi)


## A spray of leaves, drawn once.
static func _leaf_texture() -> ImageTexture:
	if _leaf:
		return _leaf
	var r := RandomNumberGenerator.new()
	r.seed = 9
	var im := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	im.fill(Color(0.3, 0.32, 0.18, 0))
	for i in 70:
		var c := Vector2(64, 64) + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * 48.0
		var a := (c - Vector2(64, 64)).angle() + r.randf_range(-0.8, 0.8)
		var k := r.randf_range(0.65, 1.15)
		var col := Color(0.4 * k, 0.43 * k, 0.22 * k)
		for y in range(-13, 14):
			for x in range(-13, 14):
				var q := Vector2(x, y).rotated(-a)
				if absf(q.x) < 12.0 and absf(q.y) < 4.2 * (1.0 - absf(q.x) / 12.0):
					var p := Vector2i(c) + Vector2i(x, y)
					if Rect2i(0, 0, 128, 128).has_point(p):
						im.set_pixelv(p, col.darkened(0.25) if absf(q.y) < 0.6 else col)
	im.generate_mipmaps()
	_leaf = ImageTexture.create_from_image(im)
	return _leaf


## The pictures on litter.png, by cell.
enum { BRICKS, FEW, LUMPS, BOARDS, GLASS, PAPERS, BOOKS, TINS, CARD, CHAIR, TWIGS, SHARDS, MANHOLE, CRACK, BURN, LEAVES }
## What lies about indoors.
const ROOM := {
	"home": [CHAIR, BOARDS, CARD, TINS, PAPERS, BOOKS], "apart": [CHAIR, CARD, TINS, PAPERS, BOOKS, LUMPS], "school": [PAPERS, PAPERS, BOOKS, CHAIR, BOOKS],
	"clinic": [PAPERS, GLASS, CARD, TINS, LUMPS], "office": [PAPERS, PAPERS, CHAIR, CARD, GLASS], "shop": [TINS, CARD, TINS, GLASS, PAPERS],
	"works": [SHARDS, BOARDS, TINS, SHARDS, CARD], "library": [BOOKS, BOOKS, PAPERS, BOARDS, CHAIR], "police": [PAPERS, SHARDS, GLASS, CHAIR, PAPERS],
	"hotel": [CHAIR, GLASS, TINS, BOARDS, CARD],
}


## Strews litter where it would end up: goods on the floors, cracks and burns
## on the road, leaves and twigs under trees.
func _strew() -> void:
	var room: Array = ROOM[spec["card"]["kind"]]
	for f in spec["floors"]:
		var bb := Rect2(f["pts"][0], Vector2.ZERO)
		for p in f["pts"]:
			bb = bb.expand(p)
		for i in int(bb.get_area() / 24000.0):
			var p := bb.position + Vector2(lit.randf(), lit.randf()) * bb.size
			if Geometry2D.is_point_in_polygon(p, f["pts"]):
				var what: int = room[lit.randi() % room.size()] if lit.randf() < 0.75 else [CRACK, FEW, LUMPS][lit.randi() % 3]
				_litter.append([what, p, lit.randf_range(68.0, 90.0), lit.randf() * TAU])
	var sz: Vector2 = spec["size"]
	var under: bool = spec["site"] == "under"
	for i in int(sz.x * sz.y / 65000.0):
		var p := Vector2(lit.randf(), lit.randf()) * sz
		var what: int = [FEW, LUMPS, BOARDS, CARD, TINS, FEW, SHARDS, PAPERS][lit.randi() % 8] if under or lit.randf() < 0.7 else (LEAVES if lit.randf() < 0.6 else TWIGS)
		_litter.append([what, p, lit.randf_range(68.0, 95.0), lit.randf() * TAU])
	for l in spec["lines"]:
		var pts: PackedVector2Array = l["pts"]
		for i in pts.size() - 1:
			if lit.randf() < 0.3 and not _buried(pts[i]):
				_litter.append([CRACK, pts[i] + Vector2(lit.randf_range(-70, 70), lit.randf_range(-70, 70)), lit.randf_range(120.0, 200.0), lit.randf() * TAU])
		if l["dash"] and pts.size() > 6:
			for k in [0.3, 0.7]:
				var i := int(pts.size() * k)
				var at := pts[i] + (pts[i + 1] - pts[i]).normalized().orthogonal() * 42.0
				if not _buried(at):
					_litter.append([MANHOLE, at, 46.0, lit.randf() * TAU])
	for c in spec["cars"]:
		if c["burnt"]:
			_litter.append([BURN, c["p"], 250.0, lit.randf() * TAU])
		_litter.append([GLASS, c["p"] + Vector2.from_angle(lit.randf() * TAU) * 62.0, 90.0, lit.randf() * TAU])
	for d in spec["drums"]:
		_litter.append([BURN, d["c"], 120.0, lit.randf() * TAU])
	for t in spec["trees"]:
		for i in 3:
			_litter.append([TWIGS if i == 0 else LEAVES, t["p"] + Vector2.from_angle(lit.randf() * TAU) * lit.randf_range(60.0, 130.0) * float(t["s"]), lit.randf_range(90.0, 140.0), lit.randf() * TAU])
	for b in spec["beams"]:
		_litter.append([LUMPS, b["c"], 120.0, lit.randf() * TAU])


## One mesh per third of the floor, lying just over floors and grit and under
## everything that stands.
func _litter_mesh() -> void:
	var m := _mat(load(DIR + "litter.png"))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = -1
	var parts := {}
	for d in _litter:
		var n := _part(d[1]) >> 1
		if not parts.has(n):
			parts[n] = SurfaceTool.new()
			parts[n].begin(Mesh.PRIMITIVE_TRIANGLES)
		var o := Vector2(int(d[0]) % 4, int(d[0]) / 4) / 4.0
		var h: float = d[2] / 2.0
		# Half of them in mirror image, so they repeat less.
		var side := -1.0 if lit.randf() < 0.5 and d[0] != MANHOLE else 1.0
		var p: Array = []
		var u: Array = []
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var at: Vector2 = ((q as Vector2) * h).rotated(d[3])
			# On the ground, or on a plate that lies aslant.
			p.append(g(d[1] + at, 0.0205) if d.size() < 5 else d[4] * Vector3(at.x * pm, 0, at.y * pm))
			u.append(o + (Vector2(q.x * side, q.y) * 0.49 + Vector2(0.5, 0.5)) / 4.0)
		_quad(parts[n], p, u, (Color("a89e90") if d[0] == PAPERS or d[0] == CARD else Color("dcd4c8")).darkened(lit.randf() * 0.25))
	for n in parts:
		_add(parts[n].commit(), m, false)


## Soft dark patches under heavy things, so they sit on the ground, and the
## burn mark of a crater.
func _shades() -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in _shade:
		var h: Vector2 = d[1] / 2.0
		var p: Array = []
		for q in [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)]:
			p.append(g(d[0] + (q as Vector2).rotated(d[2]), 0.02))
		_quad(s, p, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Color(0, 0, 0, d[3]))
	# Dirt gathers along the foot of a wall.
	for f in _foot:
		for i in f[0].size() - 1:
			_quad(s, [g(f[0][i], 0.02), g(f[0][i + 1], 0.02), g(f[1][i + 1], 0.02), g(f[1][i], 0.02)], [Vector2(0.5, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(0.5, 1)], Color(0, 0, 0, 0.55))
	var m := _mat(v._radial_texture())
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_add(s.commit(), m, false)


## Standing water: round pools with an uneven shore.
static func puddles(view: BattleView3D, m: Material) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := FastNoiseLite.new()
	n.frequency = 0.012
	for r in FloorMap.WATER:
		var c := r.get_center()
		var pts: Array = []
		for i in 32:
			var d := Vector2.from_angle(TAU * i / 32.0)
			pts.append(c + d * r.size / 2.0 * (1.0 + 0.45 * n.get_noise_2d(c.x + d.x * 120.0, c.y + d.y * 120.0)))
		for i in 32:
			for p in [c, pts[i], pts[(i + 1) % 32]]:
				s.set_normal(Vector3.UP)
				s.set_tangent(Plane(1, 0, 0, 1))
				s.set_uv(p * 0.005)
				s.add_vertex(view.ground(p) + Vector3(0, 0.022, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = s.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view._floor_root.add_child(mi)
