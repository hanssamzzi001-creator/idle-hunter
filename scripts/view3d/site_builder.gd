class_name SiteBuilder
extends RefCounted
## Everything outside the building's walls, drawn after real streets:
##  - the street in front of the site: sidewalk with tree pits, a curb,
##    a parking lane, two traffic lanes with the yellow centre line and a
##    crosswalk lined up with the way in, the far curb and sidewalk;
##  - parked, abandoned and burnt-out cars at the survivor's scale;
##  - streetlights (at night a pale pool under the ones still working),
##    bins, rubbish bags, boxes, tyres, litter and debris heaps;
##  - the camp line where the start yard meets the street: concrete
##    barriers and sandbags;
##  - the site's masonry fence (with broken bays) and, for a complex, its
##    yard walls drawn as fences with pillars instead of building walls;
##  - height: a plinth along the outer walls, entrance treads, curbs.
## Nothing here is walkable or blocks anything: it sits outside the floor
## the survivor can reach. All pieces go into a few merged meshes (one for
## coloured boxes, one for flat paint, a few for big flat areas), so the
## whole site costs about ten draw calls.

var v: BattleView3D
var pm := 1.0
var day := true
var rng := RandomNumberGenerator.new()
## Coloured solids: [size3, transform, color, round].
var solids: Array = []
## Shadow-only casters for fences (the flashlight stops at them).
var casters: Array = []
## Flat quads by material key: [Rect2, angle].
var flats := {}
## Night glows under working streetlights: [center, radius px].
var glows: Array = []
## Tree crowns: [center, size px].
var crowns: Array = []


func _init(view: BattleView3D) -> void:
	v = view
	pm = v._px_m()
	day = v._day
	rng.seed = hash([FloorMap.NAME, FloorMap.SIZE, "site"])


# --- Where things are ---------------------------------------------------------

## The room whose rect holds p, or -1 out in the open.
static func room_at(p: Vector2) -> int:
	for i in FloorMap.ROOMS.size():
		if FloorMap.ROOMS[i].has_point(p):
			return i
	return -1


static func _indoor(i: int) -> bool:
	return i >= 0 and not (i in FloorMap.OUTDOOR)


## A wall segment with no building on either side is a fence (a
## complex's yard walls); one with the open site on one side is an
## outer wall (1 = the open side is +normal, -1 = -normal, 0 = inside).
static func wall_kind(seg: Array) -> int:
	var a: Vector2 = seg[0]
	var b: Vector2 = seg[1]
	var m := (a + b) / 2.0
	var n := (b - a).normalized().orthogonal()
	var s1 := room_at(m + n * 10.0)
	var s2 := room_at(m - n * 10.0)
	if not _indoor(s1) and not _indoor(s2):
		return 2
	if s1 < 0:
		return 1
	if s2 < 0:
		return -1
	return 0


## Bottom of everything walkable: the start yard if there is one.
static func _front_y() -> float:
	var y := 0.0
	for r in FloorMap.ROOMS:
		y = maxf(y, r.end.y)
	if FloorMap.YARD.has_area():
		y = maxf(y, FloorMap.YARD.end.y)
	return y


## Sidewalk 2.5 m, parking lane 2.2 m, two lanes of 3.2 m, far sidewalk:
## [sidewalk top, curb, parking lane end, centre line, far curb, far end].
static func street_lines() -> Array:
	var top := _front_y() + 34.0
	var curb := top + 150.0
	var park := curb + 130.0
	var mid := park + 190.0
	var far := mid + 190.0
	return [top, curb, park, mid, far, far + 150.0]


## The band of the street (for the ground scatter to keep off).
static func street_band() -> Rect2:
	var s := street_lines()
	return Rect2(-2000.0, s[0] - 10.0, FloorMap.SIZE.x + 4000.0, s[5] - s[0] + 20.0)


# --- Emitters -----------------------------------------------------------------

## A box standing on the ground: field centre, field size (x, y), height,
## lifted by y0, turned by ang.
func box(c: Vector2, sz: Vector2, h: float, col: Color, ang := 0.0, y0 := 0.0) -> void:
	var g := v.ground(c)
	solids.append([Vector3(sz.x * pm, h, sz.y * pm), Transform3D(Basis(Vector3.UP, -ang), Vector3(g.x, y0 + h / 2.0, g.z)), col, false])


func cyl(c: Vector2, d: float, h: float, col: Color, y0 := 0.0) -> void:
	var g := v.ground(c)
	solids.append([Vector3(d * pm, h, d * pm), Transform3D(Basis(), Vector3(g.x, y0 + h / 2.0, g.z)), col, true])


func flat(key: String, r: Rect2, ang := 0.0) -> void:
	if not flats.has(key):
		flats[key] = []
	flats[key].append([r, ang])


## Night: colours go grey and dark, like the rest of the dark look.
func _c(hex: String) -> Color:
	var c := Color(hex)
	if day:
		# The sun is strong: keep paint and concrete a little dull.
		var l := c.get_luminance()
		c = Color(lerpf(c.r, l, 0.3), lerpf(c.g, l, 0.3), lerpf(c.b, l, 0.3))
		return Color(c.r * 0.78, c.g * 0.78, c.b * 0.78)
	var l := c.get_luminance() * 0.55 + 0.05
	return Color(l, l, l * 1.04)


# --- Build --------------------------------------------------------------------

func build() -> void:
	_fences()
	_plinth()
	_street()
	_camp_line()
	_entrance_steps()
	_site_fence()
	_yard_extras()
	_commit()


## A complex's yard walls: a masonry fence, pillars every 2 m, with a
## coping, and the broken bays filled with rubble.
func _fences() -> void:
	var wall := _c("c9bda8")
	var pillar := _c("a99a83")
	for seg in FloorMap.walls():
		if wall_kind(seg) != 2:
			continue
		_fence_run(seg[0], seg[1], wall, pillar, 0.42, false)


func _fence_run(a: Vector2, b: Vector2, wall: Color, pillar: Color, h: float, broken: bool) -> void:
	var len := a.distance_to(b)
	if len < 4.0:
		return
	var dir := (b - a) / len
	var ang := atan2(dir.y, dir.x)
	var n := maxi(1, int(len / 120.0))
	var step := len / n
	for k in n:
		var p0 := a + dir * step * k
		var p1 := p0 + dir * step
		var c := (p0 + p1) / 2.0
		if broken and rng.randf() < 0.18:
			# Knocked-down bay: a low stub and broken blocks.
			box(c, Vector2(step, 9.0), h * 0.25, wall, ang)
			for j in 3:
				var q := c + dir * rng.randf_range(-step / 3.0, step / 3.0) + dir.orthogonal() * rng.randf_range(-22.0, 22.0)
				box(q, Vector2(rng.randf_range(14, 26), rng.randf_range(10, 18)), rng.randf_range(0.05, 0.12), wall, rng.randf() * TAU)
			continue
		box(c, Vector2(step, 9.0), h, wall, ang)
		box(c, Vector2(step, 13.0), 0.03, pillar, ang, h)
		var g := v.ground(c)
		casters.append([Vector3(step * pm, 1.0, 10.0 * pm), Transform3D(Basis(Vector3.UP, -ang), Vector3(g.x, 0.5, g.z))])
	for k in n + 1:
		box(a + dir * step * k, Vector2(16.0, 16.0), h + 0.08, pillar, ang)


## Raised base along the building's outer walls: the ground floor sits
## a step above the site.
func _plinth() -> void:
	var col := _c("bdb3a2")
	var edge := _c("8f8676")
	for seg in FloorMap.walls():
		var k := wall_kind(seg)
		if k == 0 or k == 2:
			continue
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var len := a.distance_to(b)
		if len < 8.0:
			continue
		var dir := (b - a) / len
		var out := dir.orthogonal() * float(k)
		var c := (a + b) / 2.0 + out * 11.0
		if FloorMap.YARD.has_area() and FloorMap.YARD.grow(6.0).has_point(c):
			continue
		var ang := atan2(dir.y, dir.x)
		box(c, Vector2(len + 22.0, 16.0), 0.09, col, ang)
		box(c + out * 9.0, Vector2(len + 22.0, 3.0), 0.095, edge, ang)


func _street() -> void:
	var s := street_lines()
	var x0 := -1200.0
	var x1 := FloorMap.SIZE.x + 1200.0
	var cross_x := FloorMap.ENTRANCE.x if FloorMap.ENTRANCE != Vector2.INF else FloorMap.SIZE.x / 2.0
	# Surfaces.
	flat("walk", Rect2(x0, s[0], x1 - x0, s[1] - s[0]))
	flat("walk", Rect2(x0, s[4], x1 - x0, s[5] - s[4]))
	flat("road", Rect2(x0, s[1], x1 - x0, s[4] - s[1]))
	# Curbs: a low kerb stone on both sides.
	var curb := _c("cfc8ba")
	for cy in [s[1], s[4]]:
		box(Vector2((x0 + x1) / 2.0, float(cy)), Vector2(x1 - x0, 10.0), 0.07, curb)
	# Centre line (double yellow), parking lane edge (white), crosswalk.
	flat("yellow", Rect2(x0, s[3] - 9.0, x1 - x0, 5.0))
	flat("yellow", Rect2(x0, s[3] + 4.0, x1 - x0, 5.0))
	var x := x0
	while x < x1:
		if absf(x - cross_x) > 190.0:
			flat("paint", Rect2(x, s[2] - 2.0, 120.0, 4.0))
			flat("paint", Rect2(x, (s[3] + s[4]) / 2.0 - 2.0, 120.0, 4.0))
		x += 220.0
	var y: float = s[1] + 16.0
	while y + 26.0 < s[4] - 10.0:
		flat("paint", Rect2(cross_x - 130.0, y, 260.0, 26.0))
		y += 52.0
	for sx in [-1.0, 1.0]:
		flat("paint", Rect2(cross_x + sx * 175.0 - 3.0, s[1] + 4.0, 6.0, s[4] - s[1] - 8.0))
	# Manholes, cracks, oil stains.
	for k in 10:
		var p := Vector2(rng.randf_range(x0 + 400.0, x1 - 400.0), rng.randf_range(s[1] + 30.0, s[4] - 30.0))
		if k < 3:
			cyl(p, 46.0, 0.008, _c("4a4846"))
		else:
			flat("stain", Rect2(p, Vector2(rng.randf_range(60, 150), rng.randf_range(30, 70))), rng.randf() * TAU)
	# Sidewalk: tree pits with crowns, streetlights by the curb.
	var lx := x0 + rng.randf_range(0.0, 300.0)
	var n := 0
	while lx < x1:
		var p := Vector2(lx, s[1] - 26.0)
		n += 1
		var works := rng.randf() < 0.6
		_streetlight(p, works)
		var tp := Vector2(lx + 420.0, s[1] - 40.0)
		if absf(tp.x - cross_x) > 200.0:
			flat("pit", Rect2(tp - Vector2(36, 36), Vector2(72, 72)))
			box(tp, Vector2(76.0, 76.0), 0.03, _c("8a8274"))
			crowns.append([tp, rng.randf_range(150.0, 200.0)])
		lx += 840.0
	# Far side: a low wall and shop fronts' shutters (dark boxes).
	var far_wall := _c("b3a995")
	box(Vector2((x0 + x1) / 2.0, s[5] + 6.0), Vector2(x1 - x0, 12.0), 0.35, far_wall)
	# Cars: parked along the curb, abandoned across the lanes, one crash.
	var colors := ["d9d7d1", "9098a0", "3a4658", "6c3030", "bcae90", "2f3b31", "dfe0dc", "57606a"]
	x = x0 + rng.randf_range(100.0, 300.0)
	while x < x1:
		if absf(x - cross_x) < 260.0:
			x += 300.0
			continue
		if rng.randf() < 0.55:
			var burnt := rng.randf() < 0.15
			_car(Vector2(x, (s[1] + s[2]) / 2.0 + rng.randf_range(-6, 6)), rng.randf_range(-0.05, 0.05), "2b2725" if burnt else colors[rng.randi() % colors.size()], burnt)
		x += rng.randf_range(250.0, 330.0)
	var wrecks := 5 + rng.randi() % 3
	var taken: Array = []
	for k in wrecks * 3:
		if taken.size() >= wrecks:
			break
		var p := Vector2(rng.randf_range(x0 + 300.0, x1 - 300.0), rng.randf_range(s[2] + 70.0, s[4] - 70.0))
		if absf(p.x - cross_x) < 150.0 and k > 0:
			continue
		var near := false
		for q in taken:
			if (q as Vector2).distance_to(p) < 420.0:
				near = true
		if near:
			continue
		taken.append(p)
		var ang := rng.randf_range(-0.7, 0.7) + (PI if rng.randf() < 0.3 else 0.0)
		var burnt := rng.randf() < 0.3
		_car(p, ang, "2b2725" if burnt else colors[rng.randi() % colors.size()], burnt)
		if taken.size() == 1:
			# A crash: a second car nosed into the first.
			var dir := Vector2(cos(ang), sin(ang))
			_car(p + dir * 200.0 + dir.orthogonal() * 70.0, ang + 1.1, colors[rng.randi() % colors.size()], false)
			_debris(p + dir * 120.0, 4)
	# Rubbish along the sidewalk.
	for k in 18:
		var p := Vector2(rng.randf_range(x0 + 300.0, x1 - 300.0), rng.randf_range(s[0] + 20.0, s[1] - 20.0))
		match k % 6:
			0:
				# Bins: a pair of wheelie bins.
				box(p, Vector2(34, 30), 0.42, _c("3f6a45"))
				box(p + Vector2(38, 0), Vector2(34, 30), 0.42, _c("596066"))
				box(p, Vector2(36, 32), 0.03, _c("2e4f34"), 0.0, 0.42)
			1, 2:
				for j in 3:
					var q := p + Vector2(rng.randf_range(-24, 24), rng.randf_range(-14, 14))
					box(q, Vector2(rng.randf_range(16, 24), rng.randf_range(14, 20)), rng.randf_range(0.08, 0.14), _c("1f2123" if j % 2 == 0 else "3b4a5a"), rng.randf() * TAU)
			3:
				box(p, Vector2(40, 30), 0.16, _c("a88b62"), rng.randf() * TAU)
				box(p + Vector2(30, 14), Vector2(30, 26), 0.12, _c("b8996c"), rng.randf() * TAU)
			4:
				for j in 3:
					cyl(p + Vector2(j * 6, 0), 34.0, 0.07, _c("232323"), j * 0.07)
			_:
				_debris(p, 6)
		for j in 3:
			flat("litter", Rect2(p + Vector2(rng.randf_range(-80, 80), rng.randf_range(-30, 30)), Vector2(rng.randf_range(8, 18), rng.randf_range(6, 12))), rng.randf() * TAU)


func _streetlight(p: Vector2, works: bool) -> void:
	var metal := _c("5d6166")
	cyl(p, 9.0, 2.9, metal)
	cyl(p, 16.0, 0.12, metal)
	# Arm reaching over the road, the lamp head at its end.
	box(p + Vector2(0, 30), Vector2(6, 60), 0.05, metal, 0.0, 2.85)
	box(p + Vector2(0, 58), Vector2(16, 30), 0.06, _c("e8e4d8") if works else _c("6a6c70"), 0.0, 2.8)
	if works:
		glows.append([p + Vector2(0, 60), 190.0])


## A car 1.8 x 4.5 m at the survivor's scale (225 x 90 px), long side
## along ang: body, glass cabin, windscreen; burnt ones without glass.
func _car(c: Vector2, ang: float, hex: String, burnt: bool) -> void:
	var body := _c(hex)
	var dir := Vector2(cos(ang), sin(ang))
	box(c, Vector2(225, 90), 0.34, body, ang, 0.06)
	box(c, Vector2(229, 94), 0.06, _c("1b1b1c"), ang)
	var cab := c - dir * 12.0
	if burnt:
		box(cab, Vector2(110, 80), 0.2, _c("3a3532"), ang, 0.4)
		box(cab, Vector2(96, 66), 0.02, _c("151412"), ang, 0.6)
	else:
		box(cab, Vector2(116, 80), 0.24, _c("2a3138"), ang, 0.4)
		box(cab, Vector2(86, 72), 0.02, body, ang, 0.64)
	# Lights: pale at the front, dark red at the back.
	for sgn in [-1.0, 1.0]:
		var side: Vector2 = dir.orthogonal() * 30.0 * sgn
		box(c + dir * 110.0 + side, Vector2(6, 18), 0.06, _c("efeadb"), ang, 0.26)
		box(c - dir * 110.0 + side, Vector2(6, 18), 0.06, _c("5a1c1c"), ang, 0.26)


func _debris(c: Vector2, n: int) -> void:
	var col := _c("8d857a")
	for j in n:
		var q := c + Vector2(rng.randf_range(-40, 40), rng.randf_range(-24, 24))
		box(q, Vector2(rng.randf_range(10, 30), rng.randf_range(8, 22)), rng.randf_range(0.04, 0.16), col.darkened(rng.randf() * 0.3), rng.randf() * TAU)


## Where the start yard meets the street: jersey barriers across the
## front and sandbag walls down the sides (the camp's line).
func _camp_line() -> void:
	var y := FloorMap.YARD
	if not y.has_area():
		return
	var conc := _c("aaa498")
	var stripe := _c("8a8478")
	var x := y.position.x + 10.0
	while x + 110.0 <= y.end.x:
		var c := Vector2(x + 55.0, y.end.y + 20.0)
		var tilt := rng.randf_range(-0.06, 0.06)
		box(c, Vector2(112, 30), 0.13, conc, tilt)
		box(c, Vector2(108, 18), 0.18, conc, tilt, 0.13)
		box(c, Vector2(108, 32), 0.012, stripe, tilt, 0.06)
		x += 118.0
	var bag := _c("8f8566")
	for side in [y.position.x - 18.0, y.end.x + 18.0]:
		var yy := y.position.y + 30.0
		while yy < y.end.y + 30.0:
			for layer in 3:
				var off := 12.0 if layer % 2 == 1 else 0.0
				var q := Vector2(float(side), yy + off)
				if q.y < y.end.y + 34.0:
					box(q, Vector2(28, 22), 0.07, bag.darkened(rng.randf() * 0.12), rng.randf_range(-0.1, 0.1), layer * 0.07)
			yy += 24.0


## Treads in front of the front door: the ground floor sits higher.
func _entrance_steps() -> void:
	if FloorMap.ENTRANCE == Vector2.INF or not FloorMap.OUTDOOR.is_empty():
		return
	var e := FloorMap.ENTRANCE
	var light := _c("d6d0c4")
	var dark := _c("9e978a")
	for k in 3:
		var y := e.y + 6.0 + k * 16.0
		box(Vector2(e.x, y + 8.0), Vector2(150.0 + k * 20.0, 16.0), 0.045 - k * 0.015, light if k % 2 == 0 else dark)
	# Low side walls of the landing.
	for sgn in [-1.0, 1.0]:
		box(Vector2(e.x + sgn * 98.0, e.y + 28.0), Vector2(14.0, 50.0), 0.22, dark)


## The site's masonry fence: round the building and its yard, open where
## the start yard meets the street. Not for a complex (its yard has its
## own fence).
func _site_fence() -> void:
	if not FloorMap.OUTDOOR.is_empty():
		_complex_front()
		return
	var b := Rect2()
	var first := true
	for r in FloorMap.ROOMS:
		b = r if first else b.merge(r)
		first = false
	var top := b.position.y - 70.0
	var left := b.position.x - 70.0
	var right := b.end.x + 70.0
	var bottom: float = street_lines()[0] - 14.0
	var wall := _c("c4b7a1")
	var pillar := _c("a3947e")
	_fence_run(Vector2(left, top), Vector2(right, top), wall, pillar, 0.36, true)
	_fence_run(Vector2(left, top), Vector2(left, bottom), wall, pillar, 0.36, true)
	_fence_run(Vector2(right, top), Vector2(right, bottom), wall, pillar, 0.36, true)
	var y := FloorMap.YARD
	if y.has_area():
		_fence_run(Vector2(left, bottom), Vector2(y.position.x - 40.0, bottom), wall, pillar, 0.36, true)
		_fence_run(Vector2(y.end.x + 40.0, bottom), Vector2(right, bottom), wall, pillar, 0.36, true)
	else:
		_fence_run(Vector2(left, bottom), Vector2(right, bottom), wall, pillar, 0.36, true)


## A complex's gate: tall posts at the opening and a sliding gate
## pushed aside; low hedges along its front fence.
func _complex_front() -> void:
	var e := FloorMap.ENTRANCE
	if e == Vector2.INF:
		return
	var post := _c("8c8372")
	for sgn in [-1.0, 1.0]:
		box(e + Vector2(sgn * 52.0, -4.0), Vector2(22, 22), 0.7, post)
	var metal := _c("4c5156")
	# The leaf slid open along the fence line, beside the opening.
	var leaf_c := e + Vector2(95.0, -2.0)
	box(leaf_c, Vector2(96, 6), 0.03, metal, 0.0, 0.55)
	box(leaf_c, Vector2(96, 6), 0.03, metal, 0.0, 0.05)
	for k in 7:
		box(leaf_c + Vector2(-45.0 + k * 15.0, 0), Vector2(3, 5), 0.55, metal, 0.0, 0.03)


## Complex yard extras: tree crowns over the planters, and flower beds
## with shrubs in the pockets between the building front and the yard.
func _yard_extras() -> void:
	for f in FloorMap.FURNITURE:
		if f.size() > 3 and f[3] == "tree":
			var r: Rect2 = f[1]
			crowns.append([r.get_center(), r.size.x * 1.9])
	if FloorMap.OUTDOOR.is_empty() or FloorMap.ROOMS.size() < 2:
		return
	for yi in FloorMap.OUTDOOR:
		if int(yi) == 0:
			continue
		var yard: Rect2 = FloorMap.ROOMS[int(yi)]
		var x := yard.position.x + 10.0
		var run_from := -1.0
		while x <= yard.end.x:
			var open := x < yard.end.x - 10.0 and room_at(Vector2(x, yard.position.y - 12.0)) < 0
			if open and run_from < 0.0:
				run_from = x
			elif not open and run_from >= 0.0:
				_bed(run_from, x - 10.0, yard.position.y)
				run_from = -1.0
			x += 10.0


func _bed(x0: float, x1: float, bottom: float) -> void:
	if x1 - x0 < 30.0:
		return
	var top := bottom - 12.0
	while top > bottom - 600.0 and room_at(Vector2((x0 + x1) / 2.0, top - 10.0)) < 0:
		top -= 10.0
	var r := Rect2(x0 + 8.0, top + 8.0, x1 - x0 - 16.0, bottom - top - 16.0)
	if r.size.y < 20.0:
		return
	flat("grass", r)
	box(Vector2(r.get_center().x, r.end.y - 3.0), Vector2(r.size.x, 6.0), 0.1, _c("b5ad9e"))
	var n := int(r.size.x * r.size.y / 9000.0) + 1
	for k in mini(n, 10):
		var p := Vector2(rng.randf_range(r.position.x + 20, r.end.x - 20), rng.randf_range(r.position.y + 20, r.end.y - 20))
		var sz := rng.randf_range(40.0, 70.0)
		cyl(p, sz, 0.22, _c("4f6a37").darkened(rng.randf() * 0.25))


# --- Meshes -------------------------------------------------------------------

func _commit() -> void:
	if OS.get_cmdline_user_args().has("perf"):
		print("SITE solids ", solids.size(), " casters ", casters.size(), " flats ", flats.size(), " crowns ", crowns.size())
	var root: Node3D = v._floor_root
	var layer := BattleView3D.room_layer(FloorMap.START)
	# Coloured solids in one mesh.
	if not solids.is_empty():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s in solids:
			st.set_color(s[2])
			var mesh: Mesh
			if s[3]:
				var cm := CylinderMesh.new()
				cm.top_radius = minf(s[0].x, s[0].z) / 2.0
				cm.bottom_radius = cm.top_radius
				cm.height = s[0].y
				cm.radial_segments = 10
				cm.rings = 1
				mesh = cm
			else:
				var bm := BoxMesh.new()
				bm.size = s[0]
				mesh = bm
			_append_colored(st, mesh, s[1], s[2])
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.9
		if not day:
			m.emission_enabled = true
			m.emission = Color(0.05, 0.05, 0.055)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.layers = layer
		root.add_child(mi)
	if not casters.is_empty():
		var sc := v._merged(casters, v._wall_top, root)
		sc.set_meta("shadow_only", true)
	# Flat areas and paint.
	var tex_walk := v._floor_texture("tile")
	var tex_road := _asphalt_texture()
	var blot := v._blot_texture()
	var mats := {
		"walk": [v._room_mat(tex_walk, _c("b4ab9a")), -0.006, 1.0],
		"road": [v._room_mat(tex_road, _c("6f6e6c") if day else Color(0.2, 0.2, 0.22)), -0.008, 3.0],
		"paint": [v._room_mat(null, _c("e9e6dc")), -0.004, 0.0],
		"yellow": [v._room_mat(null, _c("d9b13c")), -0.004, 0.0],
		"stain": [v._room_mat(blot, Color(0.1, 0.09, 0.08, 0.7)), -0.005, 0.0],
		"litter": [v._room_mat(null, _c("ddd8cc")), -0.003, 0.0],
		"pit": [v._room_mat(blot, _c("4a3f30")), -0.002, 0.0],
		"grass": [v._room_mat(v._floor_texture("concrete"), _c("6f7d4a")), 0.004, 1.5],
	}
	for key in flats:
		var spec: Array = mats[key]
		var m: StandardMaterial3D = spec[0]
		m.emission_energy_multiplier = 0.08 if not day else 0.0
		if key in ["stain", "pit"]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in flats[key]:
			v._quad(st, q[0], q[1], spec[1], spec[2])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.layers = layer
		mi.set_meta("flat", true)
		root.add_child(mi)
	# Tree crowns, see-through blots high up.
	if not crowns.is_empty():
		var crown := v._room_mat(blot, _c("3e4c2d") if day else Color(0.08, 0.1, 0.07))
		crown.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for c in crowns:
			var p: Vector2 = c[0]
			var cs: float = c[1]
			v._quad(st, Rect2(p - Vector2(cs, cs) / 2.0, Vector2(cs, cs)), rng.randf() * TAU, 2.2, 0.0)
			v._quad(st, Rect2(p - Vector2(cs, cs) * 0.3 + Vector2(16, -12), Vector2(cs, cs) * 0.6), rng.randf() * TAU, 2.3, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = crown
		mi.layers = layer
		mi.set_meta("flat", true)
		root.add_child(mi)
	# Night: pale pools of light under the working lamps (additive, no
	# real lights).
	if not day and not glows.is_empty():
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.albedo_texture = v._radial_texture()
		gm.albedo_color = Color(0.5, 0.48, 0.42, 0.5)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for g in glows:
			var r: float = g[1]
			v._quad(st, Rect2((g[0] as Vector2) - Vector2(r, r), Vector2(r, r) * 2.0), 0.0, 0.002, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = gm
		mi.layers = layer
		mi.set_meta("flat", true)
		root.add_child(mi)


## Mesh surface 0 into st with a transform and one vertex colour.
func _append_colored(st: SurfaceTool, mesh: Mesh, xf: Transform3D, col: Color) -> void:
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	if idx.is_empty():
		for k in verts.size():
			st.set_color(col)
			st.set_normal((nb * norms[k]).normalized())
			st.add_vertex(xf * verts[k])
		return
	for k in idx:
		st.set_color(col)
		st.set_normal((nb * norms[k]).normalized())
		st.add_vertex(xf * verts[k])


## Dark asphalt with fine grain and patched cracks.
func _asphalt_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for y in n:
		for x in n:
			var c := 0.5 + r.randf_range(-0.06, 0.06)
			img.set_pixel(x, y, Color(c, c, c))
	for k in 5:
		var x := r.randi() % n
		var y := r.randi() % n
		for j in 18:
			x = (x + (1 if r.randf() < 0.7 else 0)) % n
			y = (y + r.randi_range(-1, 1) + n) % n
			img.set_pixel(x, y, Color(0.3, 0.3, 0.3))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
