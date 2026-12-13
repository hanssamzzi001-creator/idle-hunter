class_name MazePlans
extends RefCounted
## Room-to-room floors (이드 chose 2026-12-13 "방과 방이 이어진 미로형"):
## no big hall in the middle. The footprint is cut into rooms by binary
## space partition (some cuts leave a narrow corridor), then joined by a
## spanning tree grown from the entrance (doors), plus a few long loops
## between rooms far apart on that tree (doorways), so there are two or
## three ways round and no single open field. Corners and sometimes a
## light well are left out, so the outline is not a box.
##
## References: cyclic generation in Unexplored (a level built around a
## loop with two arcs, minor cycles added after), and top-down level
## design notes (dense rooms and corridors suit stealth and ambushes,
## cover near character height, readable walls).

## Largest room, as a share of the footprint.
const BIG_SHARE := 0.12  # 15% at most once corners are left out
## Shortest shared wall that gets a door or a doorway (before scale).
const MIN_WALL := 176.0

## Per theme: [entrance, root, corridor, floor, corridor floor,
## big room names, middle, small].
const PROGRAM := {
	0: ["공동 현관", "거실", "복도", "wood", "wood",
			["거실", "안방", "주방"], ["침실", "아이방", "손님방", "드레스룸"], ["욕실", "다용도실", "세탁실", "작은방"]],
	1: ["로비", "사무실", "복도", "tile", "tile",
			["사무실", "회의실", "업무 공간"], ["임원실", "상담실", "자료실", "서버실"], ["탕비실", "화장실", "인쇄실", "비품실"]],
	2: ["출입구", "창고", "통로", "concrete", "concrete",
			["창고", "포장실", "검수실"], ["냉장 창고", "사무실", "휴게실"], ["공구실", "부품실", "기계실"]],
	3: ["로비", "진료실", "복도", "tile", "tile",
			["병실", "회복실", "중환자실"], ["처치실", "검사실", "진료실", "간호사실"], ["약제실", "린넨실", "오물실", "1인실", "화장실"]],
	4: ["중앙 현관", "교무실", "복도", "wood", "wood",
			["%d학년 %d반", "음악실", "과학실", "도서실"], ["교무실", "컴퓨터실", "방송실", "행정실"], ["보건실", "화장실", "상담실", "창고"]],
}


static func build(b: Dictionary, theme: int, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var prog: Array = PROGRAM[theme]
	var wm := RealPlans._q(17.0 + 12.0 * g + rng.randf_range(-1.0, 1.5))
	var hm := RealPlans._q(15.0 + 11.0 * g + rng.randf_range(-1.0, 1.5))
	var foot := Rect2(0.0, -RealPlans._m(hm), RealPlans._m(wm), RealPlans._m(hm))
	var st := {"big": false, "corr": 0, "max_corr": 1 + int(roundf(2.0 * g)), "total": wm * hm}
	var leaves: Array = []  # [rect, corridor?]
	_split(foot, leaves, rng, st, 0)
	var n := leaves.size()
	var adj := _adjacency(leaves)
	# Root: the room on the front wall nearest the middle, wide enough
	# for the entrance under it.
	var root := -1
	var best := INF
	for i in n:
		var r: Rect2 = leaves[i][0]
		if absf(r.end.y) < 1.0 and r.size.x >= RealPlans._m(4.4) and not leaves[i][1]:
			var d := absf(r.get_center().x - foot.get_center().x) + rng.randf() * 120.0
			if d < best:
				best = d
				root = i
	if root < 0:
		# No wide room on the front: the widest one there.
		var wbest := 0.0
		for i in n:
			var r: Rect2 = leaves[i][0]
			if absf(r.end.y) < 1.0 and r.size.x > wbest:
				wbest = r.size.x
				root = i
	var gone := {}
	# Leave out a corner or two (the outline steps) and maybe a light well.
	var corners := [foot.position, Vector2(foot.end.x, foot.position.y)]
	if rng.randf() < 0.5:
		corners.append(Vector2(foot.position.x, foot.end.y))
		corners.append(foot.end)
	corners = RealPlans._shuffled_ints(corners, rng)
	var cut := 0
	for c in corners:
		if cut >= 1 + int(rng.randf() < 0.6) or n - gone.size() <= 10:
			break
		for i in n:
			var r: Rect2 = leaves[i][0]
			if i == root or leaves[i][1] or gone.has(i):
				continue
			if r.grow(1.0).has_point(c) and r.get_area() / (RealPlans.M * RealPlans.M) <= 40.0:
				gone[i] = true
				if _connected(adj, gone, root, n):
					cut += 1
				else:
					gone.erase(i)
				break
	if rng.randf() < 0.45:
		for i in RealPlans._shuffled_ints(range(n), rng):
			var r: Rect2 = leaves[i][0]
			if i == root or leaves[i][1] or gone.has(i) or not foot.grow(-20.0).encloses(r):
				continue
			var a := r.get_area() / (RealPlans.M * RealPlans.M)
			if a >= 14.0 and a <= 40.0:
				gone[i] = true
				if _connected(adj, gone, root, n):
					b["well"] = true
					break
				gone.erase(i)
	# Spanning tree from the root: a growing tree (mostly depth first, so
	# the way winds from room to room); a corridor opens to all its
	# neighbours, as corridors do.
	var parent := {root: -1}
	var stack: Array = [root]
	while not stack.is_empty():
		var k := stack.size() - 1 if rng.randf() < 0.75 else rng.randi() % stack.size()
		var cur: int = stack[k]
		var open: Array = []
		for j in adj[cur]:
			if not parent.has(j) and not gone.has(j):
				open.append(j)
		if open.is_empty():
			stack.remove_at(k)
			continue
		if leaves[cur][1]:
			for j in open:
				parent[j] = cur
				stack.append(j)
		else:
			var j: int = open[rng.randi() % open.size()]
			parent[j] = cur
			stack.append(j)
	# Rooms in breadth-first order, so a parent always exists first.
	var er: Rect2 = leaves[root][0]
	var ex := MapGen._snap(clampf(foot.get_center().x, er.position.x + RealPlans._m(2.2), er.end.x - RealPlans._m(2.2)))
	var ew := minf(RealPlans._m(3.6), MapGen._snap(er.size.x - 40.0))
	ex = MapGen._snap(clampf(ex, er.position.x + ew / 2.0 + 10.0, er.end.x - ew / 2.0 - 10.0))
	var ent := Rect2(ex - ew / 2.0, 0.0, ew, RealPlans._m(3.0))
	var idx := {}
	var names := _namer(prog, rng)
	idx[root] = RealPlans._start(b, ent, prog[0], er, prog[1], prog[3], "side")
	var queue: Array = [root]
	var depth := {root: 0}
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		for j in parent:
			if parent[j] != cur:
				continue
			var r: Rect2 = leaves[j][0]
			var corr: bool = leaves[j][1]
			var nm: String = prog[2] if corr else names.call(r)
			var kind := "corridor" if corr else ("stairs" if nm == "계단실" else "side")
			idx[j] = RealPlans._room(b, r, nm, prog[4] if corr else _floor_for(nm, prog[3]), idx[cur], kind, rng.randf_range(0.25, 0.75))
			depth[j] = depth[cur] + 1
			queue.append(j)
	# One stair core on the outside wall, if a small room is there.
	for j in parent:
		var r: Rect2 = leaves[j][0]
		var a := r.get_area() / (RealPlans.M * RealPlans.M)
		var edge := absf(r.position.x - foot.position.x) < 1.0 or absf(r.end.x - foot.end.x) < 1.0 or absf(r.position.y - foot.position.y) < 1.0
		if j != root and not (j in parent.values()) and not leaves[j][1] and edge and a >= 10.0 and a <= 22.0 and minf(r.size.x, r.size.y) >= RealPlans._m(2.8):
			var room: Array = b["rooms"][idx[j]]
			room[1] = "계단실"
			room[2] = "concrete"
			b["kinds"][idx[j]] = "stairs"
			break
	# Loops: doorways between neighbours far apart on the tree.
	var cands: Array = []
	for i in parent:
		for j in adj[i]:
			if j <= i or not parent.has(j) or parent[i] == j or parent[j] == i:
				continue
			var d := _tree_dist(parent, i, j)
			if d >= 4:
				cands.append([d + rng.randf() * 2.0, i, j])
	cands.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	var loops := 2 + int(roundf(2.0 * g))
	var used := {}
	for c in cands:
		if used.size() >= loops:
			break
		var i: int = c[1]
		var j: int = c[2]
		if used.has(i) or used.has(j):
			continue
		var before: int = (b["links"] as Array).size()
		RealPlans._link(b, idx[i], idx[j], 120.0, rng.randf_range(0.2, 0.8))
		if (b["links"] as Array).size() > before:
			used[i] = true
			used[j] = true
	b["loops"] = used.size() / 2
	# The boss waits in a proper room (not a corridor or a closet).
	for j in parent:
		var r: Rect2 = leaves[j][0]
		if j != root and not leaves[j][1] and r.get_area() / (RealPlans.M * RealPlans.M) >= 18.0:
			b["boss"].append(idx[j])


## Recursive cut. A cut across a long side may leave a 2 m corridor.
static func _split(r: Rect2, out: Array, rng: RandomNumberGenerator, st: Dictionary, depth: int) -> void:
	var wm := r.size.x / RealPlans.M
	var hm := r.size.y / RealPlans.M
	var a := wm * hm
	if wm <= 7.0 and hm <= 7.0 and a <= BIG_SHARE * float(st["total"]):
		if a < 36.0 or rng.randf() < 0.5 or minf(wm, hm) < 6.0:
			out.append([r, false])
			return
	# One bigger room per floor (a classroom, a ward), capped.
	if not st["big"] and a <= BIG_SHARE * float(st["total"]) and minf(wm, hm) >= 5.5 and maxf(wm, hm) <= 11.0 and rng.randf() < 0.3:
		st["big"] = true
		out.append([r, false])
		return
	var across_x := wm >= hm  # cut across the long side
	var long := wm if across_x else hm
	var corr := 2.0
	var with_corr: bool = long >= 11.0 and minf(wm, hm) >= 6.0 and int(st["corr"]) < int(st["max_corr"]) and rng.randf() < 0.45
	var room_for := long - (corr if with_corr else 0.0)
	var t := RealPlans._q(room_for * rng.randf_range(0.38, 0.62))
	t = clampf(t, 2.8, room_for - 2.8)
	if room_for < 5.6:
		if with_corr:
			st["corr"] = int(st["corr"])
		out.append([r, false])
		return
	var p0 := RealPlans._m(t)
	var p1 := RealPlans._m(t + (corr if with_corr else 0.0))
	if across_x:
		_split(Rect2(r.position.x, r.position.y, p0, r.size.y), out, rng, st, depth + 1)
		if with_corr:
			out.append([Rect2(r.position.x + p0, r.position.y, p1 - p0, r.size.y), true])
			st["corr"] = int(st["corr"]) + 1
		_split(Rect2(r.position.x + p1, r.position.y, r.size.x - p1, r.size.y), out, rng, st, depth + 1)
	else:
		_split(Rect2(r.position.x, r.position.y, r.size.x, p0), out, rng, st, depth + 1)
		if with_corr:
			out.append([Rect2(r.position.x, r.position.y + p0, r.size.x, p1 - p0), true])
			st["corr"] = int(st["corr"]) + 1
		_split(Rect2(r.position.x, r.position.y + p1, r.size.x, r.size.y - p1), out, rng, st, depth + 1)


static func _adjacency(leaves: Array) -> Array:
	var adj: Array = []
	for i in leaves.size():
		adj.append([])
	for i in leaves.size():
		for j in range(i + 1, leaves.size()):
			var s := MapPlans._shared(leaves[i][0], leaves[j][0])
			if not s.is_empty() and float(s[3]) - float(s[2]) >= MIN_WALL:
				adj[i].append(j)
				adj[j].append(i)
	return adj


static func _connected(adj: Array, gone: Dictionary, root: int, n: int) -> bool:
	var seen := {root: true}
	var q: Array = [root]
	while not q.is_empty():
		var c: int = q.pop_back()
		for j in adj[c]:
			if not seen.has(j) and not gone.has(j):
				seen[j] = true
				q.append(j)
	return seen.size() == n - gone.size()


static func _tree_dist(parent: Dictionary, a: int, c: int) -> int:
	var up := {}
	var k := a
	var d := 0
	while k >= 0:
		up[k] = d
		d += 1
		k = parent[k]
	k = c
	d = 0
	while not up.has(k):
		d += 1
		k = parent[k]
		if k < 0:
			return 0
	return d + int(up[k])


## Names by size: big rooms, middle rooms, closets; classrooms numbered.
static func _namer(prog: Array, rng: RandomNumberGenerator) -> Callable:
	var counts := {}
	var cls := [1, 1]
	return func(r: Rect2) -> String:
		var a := r.get_area() / (RealPlans.M * RealPlans.M)
		var pool: Array = prog[5] if a >= 28.0 else (prog[6] if a >= 13.0 else prog[7])
		var nm: String = pool[rng.randi() % pool.size()]
		if nm.contains("%d"):
			nm = nm % [cls[0], cls[1]]
			cls[1] += 1
			if cls[1] > 4:
				cls[1] = 1
				cls[0] += 1
			return nm
		counts[nm] = int(counts.get(nm, 0)) + 1
		return nm if counts[nm] == 1 else "%s %d" % [nm, counts[nm]]


static func _floor_for(name: String, base: String) -> String:
	for k in ["화장실", "욕실", "주방", "탕비실", "세탁실", "다용도실", "처치실", "검사실", "약제실"]:
		if name.contains(k):
			return "tile"
	for k in ["창고", "기계실", "공구실", "부품실", "서버실", "계단실"]:
		if name.contains(k):
			return "concrete"
	return base
