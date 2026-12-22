class_name Blueprints
extends RefCounted
## Floors drawn after the way real buildings are planned, each type with a
## skeleton of its own, so two floors in a row never feel like the same
## map with other names (이드 2026-12-22: 식상한 맵이 반복적으로 안 나왔으면).
## The rule from 2026-12-13 stays: no big open hall with small rooms stuck
## to it. Wide spaces are divided into zones, and rooms join each other.
##
##  hotel     a corridor ring round the lift core, guest rooms outside
##  police    crossing corridors, a cell block with its own corridor
##  subway    layers: concourse, gates, platform, train cars, platform
##  arcade    a grid of small shops on parallel aisles
##  factory   long production bays joined at alternate ends (a snake)
##  lab       a square ring, the isolation lab sealed in the middle
##  museum    galleries opening into each other round a courtyard
##  prison    a cross: cell wings out of one guard post
##  sauna     two mirrored halves that only meet at the counter and back
##  cinema    auditoriums off a bent corridor
##  mart      departments of shelves, stock rooms behind
##  depot     rack zones with a loading dock down one side
##  parking   car park split round its stair core and ramp
##  office    department bays all round the lift core
##  dorm      a comb: one corridor, long teeth of tiny rooms
##  sewer     chambers joined by tunnels, nothing else between
##  bunker    one corridor that turns back on itself (S), rooms both sides
##
## Coordinates are meters: x to the right, d from the front wall into the
## building. A room is [name, x, d, w, h, floor, kind, via]; "via" names
## the rooms its door may come from ("" = any). Kinds: "corridor" and
## "zone" pass people on to all their neighbours, "side" is a normal room,
## "boss" one the boss may wait in, "stairs", "small".

const PLAN := 10

## id: [name on screen, theme it borrows room looks from, front (what the
## start yard looks out on), palettes, may be underground, above ground].
const TYPES := {
	"hotel": ["호텔", 0, "plaza", ["hotel_red", "hotel_blue"], false, true],
	"police": ["경찰서", 1, "carpark", ["civic_blue", "civic_grey"], false, true],
	"subway": ["지하철역", 2, "under", ["metro_green", "metro_orange"], true, false],
	"arcade": ["지하상가", 2, "under", ["metro_orange", "shop_warm"], true, false],
	"market": ["전통시장", 2, "alley", ["shop_warm", "brick"], false, true],
	"factory": ["공장", 2, "works", ["works_green", "works_rust"], true, true],
	"lab": ["연구소", 3, "garden", ["clinic_mint", "clinic_white"], true, true],
	"museum": ["박물관", 4, "plaza", ["museum_dark", "museum_sand"], false, true],
	"prison": ["교도소", 1, "works", ["civic_grey", "works_rust"], true, true],
	"sauna": ["찜질방", 0, "alley", ["sauna_clay", "sauna_blue"], true, true],
	"cinema": ["영화관", 4, "plaza", ["cinema_red", "cinema_navy"], true, true],
	"mart": ["대형 마트", 2, "carpark", ["shop_warm", "clinic_white"], true, true],
	"depot": ["물류센터", 2, "works", ["works_rust", "works_green"], false, true],
	"parking": ["주차장", 2, "under", ["park_green", "park_yellow"], true, false],
	"office": ["사무실", 1, "plaza", ["office_blue", "office_oak"], false, true],
	"dorm": ["고시원", 0, "alley", ["brick", "dorm_cream"], false, true],
	"sewer": ["하수도", 2, "under", ["sewer"], true, false],
	"bunker": ["방공호", 1, "under", ["bunker", "works_green"], true, false],
}

const SHOPS := ["옷가게", "분식집", "휴대폰 매장", "신발가게", "꽃집", "빵집", "안경점", "미용실", "문구점", "화장품점", "정육점", "과일가게", "국숫집", "이불집"]

static var _rm_list: Array = []
static var _w := 0.0


static func build(b: Dictionary, id: String, g: float) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	_rm_list = []
	var o := {"loops": 2 + int(roundf(1.5 * g)), "winding": false}
	match id:
		"hotel": _hotel(rng, g)
		"police": _police(rng, g)
		"subway": _subway(rng, g)
		"arcade", "market": _arcade(rng, g)
		"factory": _factory(rng, g, o)
		"lab": _lab(rng, g)
		"museum": _museum(rng, g, o)
		"prison": _prison(rng, g, o)
		"sauna": _sauna(rng, g, o)
		"cinema": _cinema(rng, g)
		"mart": _mart(rng, g)
		"depot": _depot(rng, g)
		"parking": _parking(rng, g)
		"office": _office(rng, g)
		"dorm": _dorm(rng, g)
		"sewer": _sewer(rng, g, o)
		"bunker": _bunker(rng, g, o)
	b["name"] = TYPES[id][0]
	b["variant"] = TYPES[id][0]
	_join(b, o)
	_rm_list = []


# --- Writing a plan -------------------------------------------------------------

static func _q(v: float) -> float:
	return RealPlans._q(v)


## The first room added is the entrance, the second the one it opens into.
static func _add(name: String, x: float, d: float, w: float, h: float, floor := "tile", kind := "side", via := "") -> void:
	if w < 0.05 or h < 0.05:
		return
	var x0 := _q(x)
	var d0 := _q(d)
	_rm_list.append([name, x0, d0, _q(x + w) - x0, _q(d + h) - d0, floor, kind, via])


## Rooms side by side from x to x + w, d to d + h: specs [name, share,
## floor, kind, via]; widths follow the shares.
static func _row(specs: Array, x: float, d: float, w: float, h: float) -> void:
	var sum := 0.0
	for s in specs:
		sum += float(s[1])
	var at := x
	for s in specs:
		var ww := w * float(s[1]) / sum
		_add(s[0], at, d, ww, h, s[2], s[3] if s.size() > 3 else "side", s[4] if s.size() > 4 else "")
		at += ww


## The same up the building: shares are heights.
static func _col(specs: Array, x: float, d: float, w: float, h: float) -> void:
	var sum := 0.0
	for s in specs:
		sum += float(s[1])
	var at := d
	for s in specs:
		var hh := h * float(s[1]) / sum
		_add(s[0], x, at, w, hh, s[2], s[3] if s.size() > 3 else "side", s[4] if s.size() > 4 else "")
		at += hh


static func _pick(a: Array, rng: RandomNumberGenerator) -> Variant:
	return a[rng.randi() % a.size()]


# --- Joining the rooms ------------------------------------------------------------

## Turns the room list into rooms with doors: a tree from the entrance
## (rooms hang off corridors and zones where they can, off other rooms
## where they must), wide openings between corridor and zone pieces, and a
## few extra doorways that close long loops.
static func _join(b: Dictionary, o: Dictionary) -> void:
	var rng: RandomNumberGenerator = b["rng"]
	var n := _rm_list.size()
	# Half of the floors are mirrored left to right.
	if rng.randf() < 0.5:
		var hi := -INF
		var lo := INF
		for r in _rm_list:
			lo = minf(lo, r[1])
			hi = maxf(hi, float(r[1]) + float(r[3]))
		for r in _rm_list:
			r[1] = _q(lo + hi - float(r[1]) - float(r[3]))
	# A sliver of ground beside the entrance reads as a mistake: the
	# entrance widens to meet its neighbours.
	var en: Array = _rm_list[0]
	var el: float = en[1]
	var er: float = el + float(en[3])
	for r in _rm_list.slice(1):
		if float(r[2]) >= float(en[2]) + float(en[4]) - 0.01:
			continue
		var rr: float = float(r[1]) + float(r[3])
		if rr <= el + 0.01 and el - rr < 2.3:
			en[3] = float(en[3]) + el - rr
			en[1] = rr
			el = rr
		elif float(r[1]) >= er - 0.01 and float(r[1]) - er < 2.3:
			er = r[1]
			en[3] = er - float(en[1])
	var rects: Array[Rect2] = []
	for r in _rm_list:
		var a := Vector2(RealPlans._m(r[1]), -RealPlans._m(float(r[2]) + float(r[4])))
		var c := Vector2(RealPlans._m(float(r[1]) + float(r[3])), -RealPlans._m(r[2]))
		rects.append(Rect2(a, c - a))
	var adj: Array = []
	for i in n:
		adj.append([])
	for i in range(1, n):
		for j in range(i + 1, n):
			var s := MapPlans._shared(rects[i], rects[j])
			if not s.is_empty() and float(s[3]) - float(s[2]) >= 140.0 and _may(i, j):
				adj[i].append(j)
				adj[j].append(i)
	# Cheapest way in: through corridors first, through rooms last. On a
	# winding floor (galleries, tunnels) every step costs a random amount,
	# so the way through is never the straight one.
	var cost := {1: 0.0}
	var parent := {1: -1}
	var done := {}
	while true:
		var cur := -1
		for i in cost:
			if not done.has(i) and (cur < 0 or cost[i] < cost[cur]):
				cur = i
		if cur < 0:
			break
		done[cur] = true
		for j in adj[cur]:
			if done.has(j):
				continue
			var step := 1.0 if _passes(cur) else 6.0
			if o["winding"]:
				step = rng.randf_range(0.2, 6.0)
			if not cost.has(j) or cost[cur] + step < cost[j]:
				cost[j] = cost[cur] + step
				parent[j] = cur
	# Rooms go in parents first.
	var idx := {}
	var e: Array = _rm_list[0]
	var h: Array = _rm_list[1]
	idx[1] = RealPlans._start(b, rects[0], e[0], rects[1], h[0], h[5], h[6])
	b["rooms"][0][2] = e[5]
	var queue: Array = [1]
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		for j in range(2, n):
			if parent.get(j, -2) != cur:
				continue
			var r: Array = _rm_list[j]
			idx[j] = RealPlans._room(b, rects[j], r[0], r[5], idx[cur], r[6], rng.randf_range(0.25, 0.75) if not _passes(j) else 0.5)
			queue.append(j)
			if r[6] == "boss":
				b["boss"].append(idx[j])
	for j in range(2, n):
		if not idx.has(j):
			push_warning("Blueprints: %s left out (no way in)" % _rm_list[j][0])
	# Corridor and zone pieces run into each other.
	var linked := {}
	for i in idx:
		for j in adj[i]:
			if j <= i or not idx.has(j) or not (_passes(i) and _passes(j)):
				continue
			var s := MapPlans._shared(rects[i], rects[j])
			var len: float = s[3] - s[2]
			var both_zones: bool = _rm_list[i][6] == "zone" and _rm_list[j][6] == "zone"
			# Zones keep a stub of wall on both sides: a wide gap, not one room.
			var w := MapGen._snap(clampf(len * 0.45, 140.0, 260.0)) if both_zones else -1.0
			RealPlans._link(b, idx[i], idx[j], w, 0.5)
			linked[Vector2i(i, j)] = true
	# Loops: doorways between neighbours that are far apart on the tree.
	var cands: Array = []
	for i in idx:
		for j in adj[i]:
			if j <= i or not idx.has(j) or parent[i] == j or parent[j] == i or linked.has(Vector2i(i, j)):
				continue
			if _rm_list[i][6] == "stairs" or _rm_list[j][6] == "stairs":
				continue
			var d := MazePlans._tree_dist(parent, i, j)
			if d >= 2:
				cands.append([d + rng.randf() * 3.0, i, j])
	cands.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	var used := {}
	var made := 0
	for c in cands:
		if made >= int(o["loops"]):
			break
		if used.has(c[1]) or used.has(c[2]):
			continue
		var before: int = (b["links"] as Array).size()
		RealPlans._link(b, idx[c[1]], idx[c[2]], 120.0, rng.randf_range(0.25, 0.75))
		if (b["links"] as Array).size() > before:
			used[c[1]] = true
			used[c[2]] = true
			made += 1


static func _passes(i: int) -> bool:
	return _rm_list[i][6] in ["corridor", "zone"]


## A door between two rooms is allowed when neither is picky about it.
static func _may(i: int, j: int) -> bool:
	for p in [[i, j], [j, i]]:
		var via: String = _rm_list[p[0]][7]
		if via == "":
			continue
		var ok := false
		for v in via.split("|"):
			if (_rm_list[p[1]][0] as String).begins_with(v):
				ok = true
		if not ok:
			return false
	return true


# --- The buildings ----------------------------------------------------------------

static func _hotel(rng: RandomNumberGenerator, g: float) -> void:
	var u := 3.7
	var n := 4 + int(roundf(3.0 * g))
	var w := n * u + (0.0 if g > 0.3 else 2.0)
	u = w / n
	var c := 2.0
	var core := _q(rng.randf_range(4.2, 5.0))
	_add("호텔 로비", w / 2.0 - 2.6, 0, 5.2, 3.0, "marble", "entrance")
	_add("프런트", w / 2.0 - 3.0, 3.0, 6.0, 4.0, "marble")
	_add("짐 보관실", w / 2.0 - 2.6 - 2.6, 0, 2.6, 3.0, "carpet")
	_row([["식당", 3, "carpet", "boss"], ["주방", 2, "check"]], w / 2.0 + 2.6, 0, w / 2.0 - 2.6, 3.0 if w < 18.0 else 3.0)
	_add("카페", 0, 3.0, w / 2.0 - 3.0, 4.0, "wood")
	_add("연회장", w / 2.0 + 3.0, 3.0, w / 2.0 - 3.0, 4.0, "carpet", "boss")
	_add("복도 1", 0, 7.0, w, c, "carpet", "corridor")
	_add("복도 2", 0, 7.0 + c, c, core, "carpet", "corridor")
	_add("복도 3", w - c, 7.0 + c, c, core, "carpet", "corridor")
	_add("복도 4", 0, 7.0 + c + core, w, c, "carpet", "corridor")
	var specs: Array = [["린넨실", 2.6, "concrete"], ["엘리베이터 홀", 4, "marble", "side", "복도 1"], ["계단실", 3, "concrete", "stairs"]]
	if g > 0.5:
		specs.append(["세탁실", 3, "check"])
	_row(specs, c, 7.0 + c, w - 2.0 * c, core)
	var top := 7.0 + 2.0 * c + core
	for k in n:
		_add("%d호" % (201 + k), k * u, top, u, 5.2, "carpet", "boss" if k == 0 or k == n - 1 else "side", "복도")
	# Side wings of guest rooms once there is room for them.
	if g > 0.45:
		for sd in 2:
			for k in 2:
				var hh := (2.0 * c + core) / 2.0
				_add("%d호" % (211 + sd * 2 + k), -5.0 if sd == 0 else w, 7.0 + k * hh, 5.0, hh, "carpet", "side", "복도")


static func _police(rng: RandomNumberGenerator, g: float) -> void:
	var l := _q(lerpf(7.6, 11.0, g))
	var w := 2.0 * l + 2.0
	_add("경찰서 입구", l - 1.4, 0, 4.8, 2.6, "terrazzo", "entrance")
	_add("민원실", l - 2.6, 2.6, 7.2, 3.6, "terrazzo")
	_col([["교통계", 1, "tile"], ["탕비실", 0.8, "check"]], 0, 0, l - 2.6, 6.2)
	_col([["휴게실", 1, "wood"], ["장비실", 0.8, "concrete"]], l + 4.6, 0, l - 2.6, 6.2)
	_add("복도 1", 0, 6.2, w, 2.0, "terrazzo", "corridor")
	_add("복도 2", l, 8.2, 2.0, 12.0, "terrazzo", "corridor")
	# Left: detectives, interview rooms, the chief at the back.
	_add("형사과", 0, 8.2, l - 3.2, 6.0, "tile", "side", "복도 1")
	_add("조사실 1", l - 3.2, 8.2, 3.2, 3.0, "concrete", "side", "복도 2|형사과")
	_add("조사실 2", l - 3.2, 11.2, 3.2, 3.0, "concrete", "side", "복도 2|형사과")
	_row([["통신실", 1, "tile"], ["과학수사팀", 1, "check"]], 0, 14.2, l, 2.8)
	_row([["서장실", 1.3, "wood", "boss"], ["비서실", 1, "wood"]], 0, 17.0, l, 3.2)
	# Right: the cell block, cells either side of a locked corridor.
	var x := l + 2.0
	var n := maxi(2, int(l / 2.7))
	for k in n:
		var cw := l / n
		_add("유치장 %d" % (k + 1), x + k * cw, 8.2, cw, 3.0, "concrete", "side", "유치장 복도")
		_add("유치장 %d" % (n + k + 1), x + k * cw, 13.1, cw, 3.0, "concrete", "side", "유치장 복도")
	_add("유치장 복도", x, 11.2, l, 1.9, "concrete", "corridor")
	_row([["무기고", 1, "concrete", "boss"], ["증거 보관실", 1.2, "concrete", "boss"]], x, 16.1, l, 4.1)


static func _subway(rng: RandomNumberGenerator, g: float) -> void:
	var w := _q(lerpf(17.5, 26.0, g))
	var m := w / 2.0
	_add("역 출입구", m - 2.4, 0, 4.8, 2.8, "terrazzo", "entrance")
	_add("대합실", m - 4.0, 2.8, 8.0, 4.2, "terrazzo", "zone")
	_col([["역무실", 1, "tile"], ["편의점", 1.2, "tile"]], 0, 0, m - 4.0, 7.0)
	_col([["화장실", 1, "check"], ["관제실", 1.2, "tile"]], m + 4.0, 0, m - 4.0, 7.0)
	_add("개찰구 1", 0, 7.0, m, 3.0, "terrazzo", "zone", "대합실|승강장|개찰구|역무실|편의점")
	_add("개찰구 2", m, 7.0, m, 3.0, "terrazzo", "zone", "대합실|승강장|개찰구|화장실|관제실")
	var cars := 2 + int(roundf(1.4 * g))
	_row([["승강장 1", 1, "terrazzo", "zone"], ["승강장 2", 1, "terrazzo", "zone"]], 0, 10.0, w, 3.8)
	for k in cars:
		_add("%d호차" % (k + 1), w * k / cars, 13.8, w / cars, 3.0, "metal", "boss" if k == cars - 1 else "side")
	_row([["승강장 3", 1, "terrazzo", "zone"], ["승강장 4", 1, "terrazzo", "zone"]], 0, 16.8, w, 3.8)
	var back: Array = [["기계실", 1.2, "concrete", "boss"], ["전기실", 1, "concrete"], ["계단실", 0.8, "concrete", "stairs"], ["창고", 1, "concrete"]]
	if g < 0.4:
		back.remove_at(3)
	_row(back, 0, 20.6, w, 3.6)


static func _arcade(rng: RandomNumberGenerator, g: float) -> void:
	var a := 2.3
	var s := _q(rng.randf_range(3.3, 3.7))
	var aisles := 2 + int(g > 0.55)
	var w := aisles * (2.0 * s + a)
	var rows := 2 + int(roundf(1.0 * g))
	var names := RealPlans._shuffled_ints(SHOPS, rng)
	var k := 0
	var m := w / 2.0
	_add("상가 입구", m - 2.0, 0, 4.0, 2.6, "terrazzo", "entrance")
	_add("중앙 광장", m - s, 2.6, 2.0 * s, 3.6, "terrazzo", "zone")
	_col([[names[k], 1, "wood"], [names[k + 1], 1, "tile"]], 0, 0, m - s, 4.0)
	k += 2
	_col([["관리실", 1, "tile"], [names[k], 1, "wood"]], m + s, 0, m - s, 4.0)
	k += 1
	_add("통로 가", 0, 4.0, m - s, 2.2, "terrazzo", "corridor")
	_add("통로 나", m + s, 4.0, m - s, 2.2, "terrazzo", "corridor")
	var d := 6.2
	for part in 2:
		var h := rows * s
		for i in aisles:
			var x := i * (2.0 * s + a)
			_add("통로 %d" % (part * aisles + i + 1), x + s, d, a, h, "terrazzo", "corridor")
			for side in 2:
				var r := 0
				while r < rows:
					# Now and then one shop takes two bays.
					var two := 2 if r + 1 < rows and rng.randf() < 0.3 else 1
					_add(names[k % names.size()], x + (0.0 if side == 0 else s + a), d + r * s, s, s * two, _pick(["wood", "tile", "check", "carpet"], rng), "boss" if part == 1 and two == 2 else "side", "통로")
					k += 1
					r += two
		d += h
		if part == 0:
			_add("가운데 통로", 0, d, w, a, "terrazzo", "corridor")
			d += a
	_row([["창고", 1.2, "concrete", "boss"], ["화장실", 1, "check"], ["전기실", 1, "concrete"]], 0, d, w, 3.2)


static func _factory(rng: RandomNumberGenerator, g: float, o: Dictionary) -> void:
	var w := _q(lerpf(17.0, 26.0, g))
	var bays := 3 + int(g > 0.5)
	var h := 4.2
	var e := 3.6
	var m := w / 2.0
	o["loops"] = 1 + int(g > 0.5)
	_add("공장 정문", m - 2.0, 0, 4.0, 2.8, "concrete", "entrance")
	_add("작업 준비실", m - 3.4, 2.8, 6.8, 3.4, "concrete", "zone")
	_col([["사무실", 1, "tile"], ["탈의실", 1, "check"]], 0, 0, m - 3.4, 6.2)
	_col([["휴게실", 1, "wood"], ["공구실", 1, "concrete"]], m + 3.4, 0, m - 3.4, 6.2)
	var ends := ["도장실", "기계실", "검수실", "부품실", "보일러실"]
	var d := 6.2
	for k in bays:
		# The way up to the next bay is at the far end each time, the room
		# at the other end is a dead end.
		var left := k % 2 == 0
		var x0 := e if left else 0.0
		var prev := "작업 준비실" if k == 0 else "%d라인" % k
		var bay := (w - e) / 2.0
		_add(ends[k], 0.0 if left else w - e, d, e, h, "concrete", "boss" if k > 0 else "side", "%d라인" % (k + 1))
		# Half bays: only the one at the turning end meets the bay before.
		var turn_a := not left if k > 0 else true
		var out := "|출하장|포장실|발전기실" if k == bays - 1 else ""
		_add("%d라인 가" % (k + 1), x0, d, bay, h, "metal", "zone", "%d라인|%s" % [k + 1, ("작업 준비실" if k == 0 else (prev + " 가" if turn_a else "없음"))] + "|%d라인 가|%s" % [k + 2, ends[k]] + out)
		_add("%d라인 나" % (k + 1), x0 + bay, d, bay, h, "metal", "zone", "%d라인|%s" % [k + 1, ("작업 준비실" if k == 0 else (prev + " 나" if not turn_a else "없음"))] + "|%d라인 나|%s" % [k + 2, ends[k]] + out)
		d += h
	_row([["출하장", 1.4, "concrete", "boss"], ["포장실", 1, "concrete", "boss"], ["발전기실", 1, "concrete"]], 0, d, w, 4.0)


static func _lab(rng: RandomNumberGenerator, g: float) -> void:
	var s := _q(lerpf(17.6, 25.0, g))
	var o := _q(rng.randf_range(4.4, 5.0))
	var c := 1.9
	var m := s / 2.0
	_add("연구동 입구", m - 2.0, 0, 4.0, 2.4, "tile", "entrance")
	_add("보안 검색실", m - 2.6, 2.4, 5.2, o - 2.4 + 0.6, "tile")
	_row([["안내실", 1, "tile"], ["화장실", 0.8, "check"]], 0, 0, m - 2.6, o + 0.6)
	_row([["탈의실", 0.8, "check"], ["사무실", 1, "wood"]], m + 2.6, 0, m - 2.6, o + 0.6)
	var f := o + 0.6
	var inner := s - 2.0 * o - 2.0 * c
	var hh := inner + 2.0 * c
	_add("복도 1", o, f, s - 2.0 * o, c, "tile", "corridor")
	_add("복도 2", o, f + c, c, inner, "tile", "corridor")
	_add("복도 3", s - o - c, f + c, c, inner, "tile", "corridor")
	_add("복도 4", o, f + c + inner, s - 2.0 * o, c, "tile", "corridor")
	if inner >= 8.0:
		_row([["제독실", 1, "check", "side", "복도|격리"], ["관찰실", 1.3, "tile", "side", "복도|격리"]], o + c, f + c, inner, 2.8)
		_row([["격리 실험실 1", 1, "clean", "boss", "제독실|관찰실|격리"], ["격리 실험실 2", 1, "clean", "boss", "제독실|관찰실|격리"]], o + c, f + c + 2.8, inner, inner - 2.8)
	else:
		_add("격리 실험실", o + c, f + c, inner, inner, "clean", "boss")
	var n := 2 + int(g > 0.4)
	var ln := ["시약실", "배양실", "분석실", "냉동 보관실", "세포 실험실", "무균 실험실", "동물 실험실", "표본실"]
	ln = RealPlans._shuffled_ints(ln, rng)
	var li: Array = []
	var ri: Array = []
	for k in n:
		li.append([ln[k], rng.randf_range(0.9, 1.2), "tile"])
		ri.append([ln[(k + n) % ln.size()], rng.randf_range(0.9, 1.2), "tile"])
	_col(li, 0, f, o, hh)
	_col(ri, s - o, f, o, hh)
	var top: Array = [["서버실", 1, "tile"], ["소장실", 1.2, "wood", "boss"], ["계단실", 0.8, "concrete", "stairs"], ["기계실", 1, "concrete"]]
	if g > 0.5:
		top.append(["회의실", 1.2, "wood"])
	_row(top, 0, f + hh, s, 4.4)


static func _museum(rng: RandomNumberGenerator, g: float, o: Dictionary) -> void:
	o["winding"] = true
	o["loops"] = 1 + int(g > 0.5)
	var cols := 3 + int(g > 0.55)
	var rows := 3 + int(g > 0.8)
	var xs := [0.0]
	for k in cols:
		xs.append(float(xs[k]) + _q(rng.randf_range(5.6, 7.0)))
	var ds := [2.8]
	for k in rows:
		ds.append(float(ds[k]) + _q(rng.randf_range(5.4, 6.4)))
	var mid := cols / 2 if cols % 2 == 1 or rng.randf() < 0.5 else cols / 2 - 1
	var mx: float = (float(xs[mid]) + float(xs[mid + 1])) / 2.0
	_add("박물관 입구", mx - 2.6, 0, 5.2, 2.8, "marble", "entrance")
	_add("중앙 전시실", xs[mid], ds[0], float(xs[mid + 1]) - float(xs[mid]), float(ds[1]) - float(ds[0]), "marble")
	var courts := {Vector2i(mid, 1): true}
	if cols == 4 and rng.randf() < 0.6:
		courts[Vector2i(cols - 1 - mid, 1)] = true
	# A corner left out: the outline steps.
	if rng.randf() < 0.6:
		courts[Vector2i(_pick([0, cols - 1], rng), rows - 1)] = true
	var no := 1
	var halls := RealPlans._shuffled_ints(["공룡 전시실", "도자기 전시실", "그림 전시실", "조각 전시실", "유물 전시실", "무기 전시실", "광물 전시실", "민속 전시실", "특별 전시실"], rng)
	for r in rows:
		for c in cols:
			if courts.has(Vector2i(c, r)) or (r == 0 and c == mid):
				continue
			var nm: String = halls[no % halls.size()] if no <= halls.size() else "전시실 %d" % no
			var x: float = xs[c]
			var d: float = ds[r]
			var w: float = float(xs[c + 1]) - x
			var h: float = float(ds[r + 1]) - d
			if rng.randf() < 0.28 and r > 0:
				# A gallery cut in two: a store or an office beside a small room.
				_add(nm, x, d, w, h * 0.55, _pick(["wood", "marble"], rng), "boss")
				_add(_pick(["수장고", "학예실", "기념품점", "상영실"], rng) + ("" if no < 5 else " %d" % no), x, d + h * 0.55, w, h * 0.45, "tile")
			else:
				_add(nm, x, d, w, h, _pick(["wood", "marble", "carpet"], rng), "boss" if r > 0 else "side")
			no += 1


static func _prison(rng: RandomNumberGenerator, g: float, o: Dictionary) -> void:
	var n := 3 + int(roundf(2.0 * g))
	var cw := 2.6
	var cd := 3.0
	var c := 2.2
	var hub := 2.0 * cd + c
	var arm := n * cw
	var down := maxi(2, n - 1) * cw
	o["loops"] = 1
	var hx := -hub / 2.0
	_add("교도소 정문", -2.0, 0, 4.0, 2.8, "concrete", "entrance")
	_add("검문소", -2.4, 2.8, 4.8, 3.0, "concrete")
	_add("면회실", -2.4 - 4.0, 1.4, 4.0, 4.4, "tile", "side", "검문소")
	_add("교도관실", 2.4, 1.4, 4.0, 4.4, "tile", "side", "검문소")
	var d0 := 5.8
	_add("복도 1", -c / 2.0, d0, c, down, "concrete", "corridor")
	var rooms := [["물품 보관실", "신체 검사실", "세탁실", "작업실"], ["의무실", "주방", "식당", "교육실"]]
	for sd in 2:
		var k := 0
		var at := 0.0
		while at < down - 0.1:
			var hh := minf(cw * 2.0, down - at)
			if down - at - hh < cw and down - at - hh > 0.1:
				hh = down - at
			_add(rooms[sd][k % 4], -c / 2.0 - 4.4 if sd == 0 else c / 2.0, d0 + at, 4.4, hh, "tile", "side", "복도 1")
			at += hh
			k += 1
	var h0 := d0 + down
	_add("중앙 감시소", hx, h0, hub, hub, "concrete", "zone")
	var hm := h0 + hub / 2.0
	var no := 1
	# Left, right and far arms: cells both sides of a narrow corridor.
	for side in 2:
		var x := hx - arm if side == 0 else -hx
		var nm := "%s동 복도" % ["가", "나"][side]
		_add(nm, x, hm - c / 2.0, arm, c, "concrete", "corridor", "중앙|감방")
		for k in n:
			for s2 in 2:
				_add("감방 %d" % (100 * (side + 1) + no), x + k * cw, hm + c / 2.0 if s2 == 0 else hm - c / 2.0 - cd, cw, cd, "concrete", "side", nm)
				no += 1
	no = 1
	var top := h0 + hub
	_add("다동 복도", -c / 2.0, top, c, arm, "concrete", "corridor", "중앙|감방|독방")
	for k in n:
		for s2 in 2:
			_add("감방 %d" % (300 + no), c / 2.0 if s2 == 0 else -c / 2.0 - cd, top + k * cw, cd, cw, "concrete", "side", "다동 복도")
			no += 1
	_add("독방", -c / 2.0 - cd, top + arm, 2.0 * cd + c, 4.0, "concrete", "boss", "다동 복도")


static func _sauna(rng: RandomNumberGenerator, g: float, o: Dictionary) -> void:
	var l := _q(lerpf(7.0, 10.4, g))  # one side
	var c := _q(lerpf(4.6, 6.0, g))  # the middle
	o["loops"] = 1 + int(g > 0.4)
	var w := 2.0 * l + c
	_add("찜질방 입구", l + c / 2.0 - 2.0, 0, 4.0, 2.6, "terrazzo", "entrance")
	_add("카운터", l, 2.6, c, 4.0, "wood", "zone")
	_row([["신발장", 1, "wood"], ["매점", 1.2, "wood"]], 0, 0, l, 3.0)
	_add("미용실", l + c, 0, l, 3.0, "tile")
	for sd in 2:
		var t: String = ["남", "여"][sd]
		var x := 0.0 if sd == 0 else l + c
		var near := l - 3.0 if sd == 0 else x
		var far := 0.0 if sd == 0 else x + 3.0
		_add("%s 탈의실" % t, x, 3.0, l, 4.2, "wood", "side", "카운터|신발장|매점|미용실|%s" % t)
		_add("%s탕" % t, x, 7.2, l, 5.8, "bath", "boss", t)
		_add("%s 사우나" % t, far, 13.0, l - 3.0, 3.0, "wood", "side", "%s탕|수면" % t)
		_add("%s 세신실" % t, near, 13.0, 3.0, 3.0, "bath", "side", "%s탕" % t)
	_col([["찜질 마당 1", 1, "wood", "zone", "카운터|찜질|황토|식당"], ["찜질 마당 2", 1, "wood", "zone", "찜질|황토|식당|수면"]], l, 6.6, c, 9.4)
	_row([["황토방", 1, "clay", "side", "찜질|수면|숯"], ["숯가마방", 1, "clay", "boss", "찜질|황토|얼음"], ["얼음방", 1, "bath", "side", "찜질|숯|식당"]], l - 3.0, 16.0, c + 6.0, 3.2)
	_add("수면실", 0, 16.0, l - 3.0, 5.4, "wood", "boss")
	_add("식당", l + c + 3.0, 16.0, l - 3.0, 5.4, "tile")
	_row([["보일러실", 1, "concrete", "boss", "수면|기계|황토|숯|얼음"], ["기계실", 1, "concrete"]], l - 3.0, 19.2, c + 6.0, 2.8)


static func _cinema(rng: RandomNumberGenerator, g: float) -> void:
	var n := 2 + int(g > 0.45)
	var a := _q(rng.randf_range(6.4, 7.2))
	var c := 2.2
	var w := n * a + c + (2.0 if n == 2 else 0.0)
	a = (w - c) / n
	var m := w / 2.0
	_add("영화관 입구", m - 2.8, 0, 5.6, 2.6, "marble", "entrance")
	_add("매표소", m - 3.2, 2.6, 6.4, 3.6, "carpet", "zone")
	_col([["오락실", 1.2, "carpet"], ["화장실", 1, "check"]], 0, 0, m - 3.2, 6.2)
	_col([["매점", 1.2, "carpet"], ["사무실", 1, "tile"]], m + 3.2, 0, m - 3.2, 6.2)
	_add("복도 1", 0, 6.2, w, c, "carpet", "corridor")
	for k in n:
		_add("상영관 %d" % (k + 1), c + k * a, 6.2 + c, a, 6.8, "carpet", "boss" if k > 0 else "side", "복도")
	_add("복도 2", 0, 6.2 + c, c, 6.8, "carpet", "corridor")
	var d := 6.2 + c + 6.8
	_add("복도 3", 0, d, w, c, "carpet", "corridor")
	d += c
	var specs: Array = []
	for k in n - 1:
		specs.append(["상영관 %d" % (n + k + 1), 6.6, "carpet", "boss"])
	specs.append(["영사실", 3.4, "concrete"])
	specs.append(["계단실", 3.0, "concrete", "stairs"])
	if n == 2:
		specs.append(["창고", 3.4, "concrete"])
	_row(specs, 0, d, w, 6.0)


static func _mart(rng: RandomNumberGenerator, g: float) -> void:
	var w := _q(lerpf(18.0, 26.0, g))
	var cols := 3
	var rows := 2 + int(g > 0.5)
	var m := w / 2.0
	_add("마트 입구", m - 2.6, 0, 5.2, 2.6, "tile", "entrance")
	_add("계산대", m - 3.6, 2.6, 7.2, 4.0, "tile", "zone")
	_col([["고객 센터", 1, "tile"], ["약국", 1.3, "tile"]], 0, 0, m - 3.6, 6.6)
	_col([["빵집", 1, "wood"], ["카페", 1.3, "wood"]], m + 3.6, 0, m - 3.6, 6.6)
	var names := RealPlans._shuffled_ints(["식품 매장", "생활용품 매장", "가전 매장", "의류 매장", "완구 매장", "주류 매장", "냉동식품 매장", "침구 매장", "문구 매장"], rng)
	var d := 6.6
	var h := _q(rng.randf_range(5.6, 6.2))
	for r in rows:
		var shares: Array = []
		for k in cols:
			shares.append([names[r * cols + k], rng.randf_range(0.85, 1.2), "carpet" if names[r * cols + k].begins_with("침구") or names[r * cols + k].begins_with("의류") else "tile", "zone"])
		_row(shares, 0, d, w, h)
		d += h
	var back: Array = [["냉장 창고", 1, "metal", "boss"], ["창고", 1.4, "concrete", "boss"], ["직원 휴게실", 1, "wood"], ["하역장", 1.2, "concrete", "boss"]]
	if rng.randf() < 0.5:
		back.reverse()
	_row(back, 0, d, w, 4.2)


static func _depot(rng: RandomNumberGenerator, g: float) -> void:
	var w := _q(lerpf(14.0, 21.0, g))
	var m := w / 2.0
	_add("물류센터 입구", m - 2.2, 0, 4.4, 2.8, "concrete", "entrance")
	_add("접수 구역", m - 3.0, 2.8, 6.0, 3.2, "concrete", "zone")
	_col([["사무소", 1, "tile"], ["휴게실", 1, "wood"]], 0, 0, m - 3.0, 6.0)
	_col([["탈의실", 1, "check"], ["관제실", 1, "tile"]], m + 3.0, 0, m - 3.0, 6.0)
	var rows := 2 + int(g > 0.45)
	var h := _q(rng.randf_range(5.4, 6.0))
	var d := 6.0
	var letter := 0
	for r in rows:
		# The dividing walls shift from row to row.
		var cut := rng.randf_range(0.38, 0.46) if r % 2 == 0 else rng.randf_range(0.54, 0.62)
		_row([["적재 %s구역" % "ABCDEFGH"[letter], cut, "concrete", "zone"], ["적재 %s구역" % "ABCDEFGH"[letter + 1], 1.0 - cut, "concrete", "zone"]], 0, d, w, h)
		letter += 2
		d += h
	# The loading dock runs down the side in bays.
	var dock_h := rows * h
	_col([["하역장 1", 1, "concrete", "zone"], ["하역장 2", 1, "concrete", "zone"]] if rows == 2 else [["하역장 1", 1, "concrete", "zone"], ["하역장 2", 1, "concrete", "zone"], ["하역장 3", 1, "concrete", "zone"]], w, 6.0, 4.6, dock_h)
	_row([["냉동 창고", 1.2, "metal", "boss"], ["포장실", 1, "concrete", "boss"], ["분류실", 1.2, "concrete", "boss"], ["기계실", 0.9, "concrete"]], 0, d, w + (4.6 if rng.randf() < 0.5 else 0.0), 4.0)


static func _parking(rng: RandomNumberGenerator, g: float) -> void:
	# Four parking zones round a core of stairs, lift and plant rooms.
	var z := _q(lerpf(7.6, 10.2, g))
	var c := 4.2
	var h := 8.6
	var w := 2.0 * z + c
	_add("주차장 계단", z + c / 2.0 - 2.0, 0, 4.0, 2.8, "concrete", "entrance")
	_add("주차 관리실", z, 2.8, c, 3.2, "tile")
	_add("A구역", 0, 2.0, z, h, "epoxy", "zone")
	_add("B구역", z + c, 2.0, z, h, "epoxy", "zone")
	var d := 2.0 + h
	_col([["엘리베이터 홀", 1, "tile", "side", "A|B|주차"], ["전기실", 1.0, "concrete", "side", "A|B"]], z, 6.0, c, d - 6.0)
	_add("가운데 차로 1", 0, d, w / 2.0, 3.6, "epoxy", "zone")
	_add("가운데 차로 2", w / 2.0, d, w / 2.0, 3.6, "epoxy", "zone")
	d += 3.6
	_add("C구역", 0, d, z, h, "epoxy", "zone")
	_add("D구역", z + c, d, z, h, "epoxy", "zone")
	_col([["기계실", 1.1, "concrete", "boss"], ["물탱크실", 1, "concrete", "boss"], ["환풍기실", 0.8, "concrete"]], z, d, c, h)


static func _office(rng: RandomNumberGenerator, g: float) -> void:
	var a := _q(lerpf(5.0, 6.6, g))  # depth of a department bay
	var cw := _q(lerpf(8.0, 11.0, g))
	var ch := _q(lerpf(5.4, 6.6, g))
	var c := 1.8
	var w := 2.0 * a + 2.0 * c + cw
	var m := w / 2.0
	_add("로비 입구", m - 2.6, 0, 5.2, 2.4, "marble", "entrance")
	_add("안내 데스크", m - 3.0, 2.4, 6.0, a - 1.4, "marble")
	var teams := RealPlans._shuffled_ints(["영업팀 사무실", "개발팀 사무실", "디자인팀 사무실", "총무팀 사무실", "인사팀 사무실", "재무팀 사무실", "홍보팀 사무실"], rng)
	var f := a + 1.0
	_row([[teams[0], 1, "carpet"]], 0, 0, m - 3.0, f)
	_row([[teams[1], 1, "carpet"]], m + 3.0, 0, m - 3.0, f)
	_add("복도 1", a, f, w - 2.0 * a, c, "carpet", "corridor")
	_add("복도 2", a, f + c, c, ch, "carpet", "corridor")
	_add("복도 3", w - a - c, f + c, c, ch, "carpet", "corridor")
	_add("복도 4", a, f + c + ch, w - 2.0 * a, c, "carpet", "corridor")
	var x := a + c
	_row([["계단실", 3, "concrete", "stairs"], ["엘리베이터 홀", cw - 3.0, "marble"]], x, f + c, cw, ch / 2.0)
	_row([["화장실", 3.2, "check"], ["탕비실", cw - 3.2, "wood"]], x, f + c + ch / 2.0, cw, ch / 2.0)
	var hh := ch + 2.0 * c
	_col([[teams[2], 1.1, "carpet"], ["회의실 1", 0.9, "wood"]], 0, f, a, hh)
	_col([["회의실 2", 0.9, "wood"], [teams[3], 1.1, "carpet"]], w - a, f, a, hh)
	var top: Array = [["자료실", 1, "tile"], ["사장실", 1.5, "wood", "boss"], ["임원실", 1.1, "wood", "boss"], ["서버실", 0.9, "tile"]]
	if g > 0.4:
		top.append([teams[4], 1.4, "carpet", "boss"])
	if rng.randf() < 0.5:
		top.reverse()
	_row(top, 0, f + hh, w, a - 0.6)


static func _dorm(rng: RandomNumberGenerator, g: float) -> void:
	var rw := 2.5
	var rd := 3.1
	var c := 1.8
	var teeth := 2 + int(g > 0.4)
	var n := 3 + int(roundf(2.0 * g))
	var gap := 1.6  # light wells between the teeth
	var tw := 2.0 * rd + c
	var w := teeth * tw + (teeth - 1) * gap
	var m := w / 2.0
	_add("고시원 입구", m - 1.8, 0, 3.6, 2.4, "terrazzo", "entrance")
	_add("총무실", m - 2.4, 2.4, 4.8, 2.6, "tile")
	_col([["공용 주방", 1, "check"], ["세탁실", 0.9, "check"]], m - 2.4 - 4.2, 0, 4.2, 5.0)
	_col([["휴게실", 1, "wood"], ["화장실", 0.9, "check"]], m + 2.4, 0, 4.2, 5.0)
	_add("복도 1", 0, 5.0, w, c, "lino", "corridor")
	var no := 1
	for t in teeth:
		var x := t * (tw + gap)
		var k_n := n - (1 if t % 2 == 1 and n > 3 else 0)
		_add("복도 %d" % (t + 2), x + rd, 5.0 + c, c, k_n * rw, "lino", "corridor")
		for k in k_n:
			for s in 2:
				_add("원룸 %d" % (300 + no), x if s == 0 else x + rd + c, 5.0 + c + k * rw, rd, rw, "lino", "boss" if k == k_n - 1 else "side", "복도 %d" % (t + 2))
				no += 1
		_add("샤워실 %d" % (t + 1) if t % 2 == 0 else "계단실", x + (0.0 if t % 2 == 0 else rd - 0.6), 5.0 + c + k_n * rw, tw if t % 2 == 0 else c + 1.2, 3.0, "check" if t % 2 == 0 else "concrete", "side" if t % 2 == 0 else "stairs")


static func _sewer(rng: RandomNumberGenerator, g: float, o: Dictionary) -> void:
	o["winding"] = true
	o["loops"] = 0
	var cols := 3
	var rows := 3 + int(g > 0.5)
	var r := _q(lerpf(4.6, 5.4, g))
	var gapx := _q(lerpf(2.6, 4.0, g))
	var gapd := _q(lerpf(2.4, 2.8, g))
	var t := 2.4
	var names := RealPlans._shuffled_ints(["침사지", "펌프실", "저류조", "분기점", "정화조", "여과실", "배수장", "점검실", "밸브실", "집수정", "수문실", "약품실"], rng)
	var px := r + gapx
	var pd := r + gapd
	_add("맨홀 통로", px + r / 2.0 - 1.8, 0, 3.6, 2.6, "concrete", "entrance")
	_add(names[0], px, 2.6, r, r, "wetstone", "zone")
	var k := 1
	for d in rows:
		for c in cols:
			if d == 0 and c == 1:
				continue
			_add(names[k], c * px, 2.6 + d * pd, r, r, "wetstone", "zone" if d < rows - 1 else "boss")
			k += 1
	# Tunnels: every chamber keeps a way on; a few are bricked up.
	var shut := {}
	for i in 1 + int(g > 0.5):
		shut[Vector2i(rng.randi() % 2, 1 + rng.randi() % (rows - 1))] = true
	var no := 1
	for d in rows:
		for c in cols:
			if c < cols - 1 and not shut.has(Vector2i(c, d)):
				_add("수로 %d" % no, c * px + r, 2.6 + d * pd + (r - t) * rng.randf_range(0.2, 0.8), gapx, t, "wetstone", "corridor")
				no += 1
			if d < rows - 1:
				_add("수로 %d" % no, c * px + (r - t) * rng.randf_range(0.2, 0.8), 2.6 + d * pd + r, t, gapd, "wetstone", "corridor")
				no += 1


static func _bunker(rng: RandomNumberGenerator, g: float, o: Dictionary) -> void:
	# The corridor climbs in an S: every blast door shows only the next bend.
	o["loops"] = 1 + int(g > 0.6)
	var w := _q(lerpf(16.5, 25.0, g))
	var c := 2.0
	var r := _q(rng.randf_range(3.9, 4.4))
	var m := w / 2.0
	_add("방공호 입구", m - 2.0, 0, 4.0, 2.6, "concrete", "entrance")
	_add("기밀실", m - 2.4, 2.6, 4.8, 2.6, "metal")
	_row([["제독실", 1, "check"], ["경비실", 1, "tile"]], 0, 0, m - 2.4, 5.2)
	_row([["무기고", 1, "concrete", "boss"], ["장비실", 1, "concrete"]], m + 2.4, 0, m - 2.4, 5.2)
	var bands := 2 + int(g > 0.35)
	var pool := RealPlans._shuffled_ints(["생활관 1", "생활관 2", "작전 회의실", "통신실", "의무실", "식량 창고", "식당", "탄약고", "물탱크실", "생활관 3", "세탁실", "지휘관실"], rng)
	var k := 0
	var d := 5.2
	var n := 3 + int(g > 0.5)
	for band in bands:
		_add("통로 %d" % (band * 2 + 1), 0, d, w, c, "metal", "corridor", "통로|기밀|방" if band == 0 else "")
		d += c
		if band == bands - 1:
			break
		# Rooms between two corridors, the link up at alternate ends.
		var left := band % 2 == 1
		_add("통로 %d" % (band * 2 + 2), 0.0 if left else w - c, d, c, r, "metal", "corridor")
		var specs: Array = []
		for j in n:
			var nm: String = pool[k % pool.size()]
			k += 1
			specs.append([nm, rng.randf_range(0.85, 1.25), "concrete" if nm.contains("창고") or nm.contains("탄약") or nm.contains("탱크") else "tile", "side"])
		_row(specs, c if left else 0.0, d, w - c, r)
		d += r
	_row([["발전기실", 1.1, "concrete", "boss"], ["상황실", 1.4, "tile", "boss"], [pool[k % pool.size()], 1, "tile"], ["계단실", 0.8, "concrete", "stairs"]], 0, d, w, 4.2)
