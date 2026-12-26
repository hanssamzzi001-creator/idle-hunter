class_name HeroLook
extends Node3D
## How the survivor looks at each growth tier. The tier comes from the
## worn gear grades (see tier_for), so better gear visibly turns a ragged
## survivor into a regular soldier, a special-ops operator, an exo-suit
## trooper and finally a glowing prototype.
##
## Everything is cheap for phones: one shader on the existing body mesh
## (texture recolour + rim light + panel lines), one outline pass, and a
## handful of low-poly parts riding the bones.

const NAMES := ["생존자", "정규군", "특수부대", "강화 외골격", "프로토타입"]

## Each tier is its own colour family and material, never one tint over
## everything (이드: same-colour gold/silver sets look bad):
## camo: cloth pattern (1 woodland blotch, 2 multicam, 3 digital, 4 hex)
## in colours c1..c4; gear: vest/pouch/helmet ramp and finish; irid: an
## oil-slick shift on the gear; rim / line: edge light and glowing seams;
## shell: added plates; accent: lenses, strobes, the ring.
const TIERS := [
	# 생존자: faded denim and worn brown leather, matte and dirty.
	{"camo": 1, "c": [Color("2c3a4e"), Color("3d4f66"), Color("26303d"), Color("4a5a6e")], "scale": 3.0,
		"gear": [Color("1e140c"), Color("7a5236")], "gear_recolor": 0.9, "irid": 0.0,
		"rough": [0.95, 0.85], "metal": 0.0,
		"rim": Color("ffffff"), "rim_amt": 0.1, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("5a3e2a"), "accent": Color("e0202a"), "glow": 1.0, "outline": Color("0b0b0c")},
	# 정규군: woodland camo, olive canvas webbing.
	{"camo": 1, "c": [Color("2f3a1e"), Color("556b2f"), Color("4a3524"), Color("141810")], "scale": 6.0,
		"gear": [Color("171c10"), Color("6b7448")], "gear_recolor": 0.9, "irid": 0.0,
		"rough": [0.9, 0.85], "metal": 0.0,
		"rim": Color("dfe9c4"), "rim_amt": 0.2, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("4b5634"), "accent": Color("9fe870"), "glow": 1.0, "outline": Color("0a0c07")},
	# 특수부대: desert multicam, coyote-brown plate carrier, orange NVG.
	{"camo": 2, "c": [Color("b49a72"), Color("8a6f4b"), Color("5d6b45"), Color("4a3a28")], "scale": 7.0,
		"gear": [Color("2a2016"), Color("9c7c56")], "gear_recolor": 0.92, "irid": 0.0,
		"rough": [0.85, 0.7], "metal": 0.0,
		"rim": Color("ff8a2a"), "rim_amt": 0.45, "line": Color("ff7a1a"), "line_amt": 0.0,
		"shell": Color("1b1c1f"), "accent": Color("ff8a2a"), "glow": 2.2, "outline": Color("000000")},
	# 강화 외골격: carbon-fibre under-suit, gloss crimson ceramic plates;
	# only the visor lights up.
	{"camo": 5, "c": [Color("111214"), Color("1e2024"), Color.BLACK, Color.BLACK], "scale": 6.0,
		"gear": [Color("3a0609"), Color("d02533")], "gear_recolor": 0.95, "irid": 0.0, "gear_mode": 0,
		"rough": [0.45, 0.15], "metal": 0.0,
		"rim": Color("ffffff"), "rim_amt": 0.15, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("c21f2d"), "accent": Color("33d6ff"), "glow": 2.0, "outline": Color("05070c")},
	# 프로토타입: black chrome armour with engraved gold scrollwork over a
	# fine carbon weave; gold-trimmed plates, a small white visor.
	{"camo": 5, "c": [Color("08080a"), Color("16161a"), Color.BLACK, Color.BLACK], "scale": 9.0,
		"gear": [Color("0e0f12"), Color("6c707a")], "gear_recolor": 0.97, "irid": 0.0, "gear_mode": 1,
		"rough": [0.4, 0.18], "metal": 0.45,
		"rim": Color("ffe2a0"), "rim_amt": 0.18, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("0c0c0e"), "accent": Color("e8c06a"), "glow": 1.2, "outline": Color("050403")},
]

const BODY_SHADER := preload("res://assets/shaders/hero_look.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")

## Outline thickness in screen pixels.
const OUTLINE_PX := 1.6

var tier := 0
var ch: Character3D
var _k := 1.0
var _mats: Array[ShaderMaterial] = []
var _nodes: Array[Node] = []
var _strobes: Array[StandardMaterial3D] = []
var _spin: Array[Node3D] = []
var _t := 0.0
var _core_col := Color(0.3, 0.3, 0.3)
static var _mean_cache := {}


## Tier from the worn gear: the average grade of the gun and the six
## armour parts (empty slots count as F), two grades per tier, SSS alone.
static func tier_for(grades: Array) -> int:
	if grades.is_empty():
		return 0
	var s := 0.0
	for g in grades:
		s += maxi(int(g), 0)
	var avg := s / grades.size()
	if avg >= 7.5:
		return 4
	return clampi(int(avg / 2.0), 0, 3)


func _init(character: Character3D, height_m: float) -> void:
	ch = character
	_k = (height_m / 1.85) / ch.model_scale


## The six armour slots, each dressed by its own worn grade.
const SLOTS := ["helmet", "shoulder", "armor", "hands", "knee", "boots"]


## Shape family of one piece: F/E scrap, D/C army, B/A special ops,
## S/SS exo ceramic, SSS prototype chrome (the same steps as tier_for).
static func piece_tier(g: int) -> int:
	if g < 0:
		return -1
	return 4 if g >= 8 else clampi(g / 2, 0, 3)


## t: the suit (body colours and finish) from the average grade.
## slots: worn grade per armour slot (-1 = none); each piece's shape comes
## from its own grade, so changing one piece changes that part of the body.
## Without slots every piece follows the suit (debug herotier=N).
func apply(t: int, slots := {}) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	if not slots.is_empty():
		# The suit under the armour follows the armour alone (not the gun),
		# so a full S set wears the dark under-suit, not camo.
		var gs := []
		for slot in SLOTS:
			gs.append(slots.get(slot, -1))
		tier = tier_for(gs)
	var d: Dictionary = TIERS[tier]
	_body(d)
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	_strobes.clear()
	_spin.clear()
	var hide := 0
	var shrink := 0
	var gear := 0
	_core_col = Color(0.3, 0.3, 0.3)
	for slot in SLOTS:
		var g: int = int(slots.get(slot, tier * 2)) if not slots.is_empty() else (8 if tier == 4 else tier * 2)
		if g >= 0 and _build_slot(slot, g):
			for r in GEAR_HIDES.get(slot, []):
				gear |= 1 << r
			if slot == "boots" and g in CALF_BOOTS:
				# The leg holster clip stuck out through the calf plates.
				gear |= 1 << Region.CALF
				# The calf itself stuck out through the tapered calf plate.
				shrink |= 1 << Region.CALF
			for r in HIDES[slot]:
				if r in SHRINK_ONLY and not (slot == "boots" and g in FULL_BOOTS):
					shrink |= 1 << r
				else:
					hide |= 1 << r
			if slot == "helmet" and g in FULL_FACE:
				hide |= 1 << Region.FACE
	# The torso under a chest piece stays as a dark, pulled-in under-suit:
	# cut away, the gaps of the plates looked into an empty shell; left as
	# it was, the model's own vest and pouches poked through the plates.
	var core := 0
	if hide & (1 << Region.TORSO):
		hide &= ~(1 << Region.TORSO)
		# The collar too: the shirt there poked out through the plates'
		# neck line and read as see-through armour.
		core = (1 << Region.TORSO) | (1 << Region.COLLAR)
	_drop_hidden(hide, core | gear)
	for m in _mats:
		var on_gear: bool = m.get_shader_parameter("is_gear") == true
		m.set_shader_parameter("hide_bits", hide | (gear if on_gear else 0))
		m.set_shader_parameter("shrink_bits", shrink)
		m.set_shader_parameter("core_bits", core)
		m.set_shader_parameter("core_col", _core_col)
		if m.next_pass is ShaderMaterial:
			(m.next_pass as ShaderMaterial).set_shader_parameter("hide_bits", hide | (gear if on_gear else 0))
			(m.next_pass as ShaderMaterial).set_shader_parameter("shrink_bits", shrink | core)


func _body(d: Dictionary) -> void:
	if _mats.is_empty():
		for mi in ch._meshes:
			_tag_legs(mi)
			for s in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
				var m := ShaderMaterial.new()
				m.shader = BODY_SHADER
				if src:
					m.set_shader_parameter("albedo_tex", src.albedo_texture)
					# body1 = vest, pouches and helmet; body = the clothes.
					if src.albedo_texture and "body1" in src.albedo_texture.resource_path:
						m.set_shader_parameter("is_gear", true)
					if src.normal_enabled and src.normal_texture:
						m.set_shader_parameter("normal_tex", src.normal_texture)
						m.set_shader_parameter("has_normal", true)
				var o := ShaderMaterial.new()
				o.shader = OUTLINE_SHADER
				# About 1.5 cm of world space, in the mesh's own units.
				o.set_shader_parameter("width_px", OUTLINE_PX)
				m.next_pass = o
				mi.set_surface_override_material(s, m)
				_mats.append(m)
	for m in _mats:
		var c: Array = d["c"]
		m.set_shader_parameter("camo", d["camo"])
		m.set_shader_parameter("c1", c[0])
		m.set_shader_parameter("c2", c[1])
		m.set_shader_parameter("c3", c[2])
		m.set_shader_parameter("c4", c[3])
		m.set_shader_parameter("camo_scale", d["scale"])
		m.set_shader_parameter("gear_dark", d["gear"][0])
		m.set_shader_parameter("gear_light", d["gear"][1])
		m.set_shader_parameter("gear_recolor", d["gear_recolor"])
		m.set_shader_parameter("irid", d["irid"])
		m.set_shader_parameter("gear_mode", d.get("gear_mode", 0))
		m.set_shader_parameter("rough_cloth", d["rough"][0])
		m.set_shader_parameter("rough_gear", d["rough"][1])
		m.set_shader_parameter("metal_gear", d["metal"])
		m.set_shader_parameter("rim_col", d["rim"])
		m.set_shader_parameter("rim_amount", d["rim_amt"])
		m.set_shader_parameter("line_col", d["line"])
		m.set_shader_parameter("line_amount", d["line_amt"])
		(m.next_pass as ShaderMaterial).set_shader_parameter("col", d["outline"])


## Writes into vertex colour red how much each vertex rides the thighs and
## shins, for the shader (gear there gets the trouser camo). Done once per
## mesh; the colour channel is unused by the hero's materials.
## Body regions a worn piece can cover (vertex colour green = region / 10;
## the shader pulls a covered region in under the piece, see hide_bits).
enum Region { NONE, HEAD_TOP, FACE, TORSO, UPPER_ARM, FOREARM, KNEE, FOOT, HAND, COLLAR, CALF }
## Which regions each slot covers (by grade: full-face helmets cover the face).
const HIDES := {
	"helmet": [Region.HEAD_TOP], "armor": [Region.TORSO], "shoulder": [],
	"hands": [Region.HAND], "knee": [Region.KNEE], "boots": [Region.FOOT],
}
const FULL_FACE := [3, 5, 6, 7, 8]
## Covered regions that stay drawn (pulled in) because the piece has gaps.
const SHRINK_ONLY := [Region.KNEE, Region.FOOT]
## Plate sabatons (A, SS) that close over the whole foot: the hero's own shoe
## goes, else its toe showed in front of the plate.
const FULL_BOOTS := [3, 5, 6, 7, 8]
## The model's own straps, hoses and pouches (gear surface) dropped under a
## piece although the cloth there stays: left in, they lay over the plates
## and the armour read as see-through.
## Boots whose calf plates close the shaft (ArmorDress._boots).
const CALF_BOOTS := [3, 6, 8]
const GEAR_HIDES := {
	"armor": [Region.COLLAR, Region.UPPER_ARM], "shoulder": [Region.UPPER_ARM, Region.COLLAR],
	# The hero's own knee-pad straps came out behind the knee as round
	# blotches once the knee was pulled in under a worn pad.
	"knee": [Region.KNEE],
}


static func _region(bone: String, y: float) -> int:
	# y: rest height in the 1.85 m frame.
	if bone.ends_with("Head") or bone.ends_with("HeadTop_End"):
		return Region.HEAD_TOP if y > 1.69 else Region.FACE
	if bone.ends_with("Neck"):
		return Region.NONE
	if (bone.contains("Spine") or bone.ends_with("Shoulder")) and y > 1.5:
		return Region.COLLAR
	if bone.contains("Spine") or bone.ends_with("Shoulder") or (bone.ends_with("Hips") and y > 0.98):
		return Region.TORSO
	if bone.ends_with("Arm") and not bone.ends_with("ForeArm"):
		return Region.UPPER_ARM
	if bone.contains("Hand"):
		return Region.HAND
	if bone.ends_with("ForeArm"):
		return Region.FOREARM
	if bone.ends_with("Leg") and not bone.ends_with("UpLeg"):
		return Region.FOOT if y < 0.12 else Region.KNEE if y > 0.36 else Region.CALF
	if bone.ends_with("UpLeg") and y < 0.6:
		return Region.KNEE
	if bone.ends_with("Foot") or bone.contains("Toe"):
		# The whole shoe, tongue and laces too (they poked out over plate
		# sabatons).
		return Region.FOOT
	return Region.NONE


func _tag_legs(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null or mi.skin == null or mesh.has_meta("legs_tagged"):
		return
	var leg := {}
	var names := []
	for i in mi.skin.get_bind_count():
		var n := String(mi.skin.get_bind_name(i))
		names.append(n)
		if n.ends_with("UpLeg") or n.ends_with("Leg"):
			leg[i] = true
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nv: int = verts.size()
		var per := bones.size() / maxi(nv, 1)
		var miny := 1e9
		var maxy := -1e9
		for v in verts:
			miny = minf(miny, v.y)
			maxy = maxf(maxy, v.y)
		var ky := 1.85 / maxf(maxy - miny, 0.001)
		var cols := PackedColorArray()
		cols.resize(nv)
		for v in nv:
			var lw := 0.0
			var top := 0
			var topw := -1.0
			for k in per:
				var b := bones[v * per + k]
				var wk := w[v * per + k]
				if leg.has(b):
					lw += wk
				if wk > topw:
					topw = wk
					top = b
			var reg := _region(names[top] if top < names.size() else "", (verts[v].y - miny) * ky)
			cols[v] = Color(lw, reg / 10.0, 0, 1)
		arr[Mesh.ARRAY_COLOR] = cols
		var flags := mesh.surface_get_format(s) & ~Mesh.ARRAY_FORMAT_COLOR
		flags &= ~(Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_INDEX)
		if per == 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		out.surface_set_material(s, mesh.surface_get_material(s))
	out.set_meta("legs_tagged", true)
	mi.mesh = out


## Body meshes without the triangles a worn piece covers, by hide mask
## (shared: every hero has the same model). Keeps the fully dressed hero
## lighter than the bare one; the shader discards the rest of a region.
static var _trimmed := {}


func _drop_hidden(hide: int, gear_hide: int = 0) -> void:
	gear_hide |= hide
	for mi in ch._meshes:
		var full: ArrayMesh = mi.get_meta("full_mesh") if mi.has_meta("full_mesh") else mi.mesh
		if not mi.has_meta("full_mesh"):
			mi.set_meta("full_mesh", full)
		if gear_hide == 0:
			mi.mesh = full
			continue
		var key := "%d:%d:%d" % [full.get_instance_id(), hide, gear_hide]
		if not _trimmed.has(key):
			_trimmed[key] = _trim(full, hide, gear_hide)
		mi.mesh = _trimmed[key]


## gear_hide applies to the vest/pouch surface ("body1"): under a chest
## piece its triangles are discarded anyway (see core_bits), so they go.
static func _trim(full: ArrayMesh, hide: int, gear_hide: int) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in full.get_surface_count():
		var arr := full.surface_get_arrays(s)
		var sm := full.surface_get_material(s) as BaseMaterial3D
		var mask := hide
		if sm and sm.albedo_texture and "body1" in sm.albedo_texture.resource_path:
			mask = gear_hide
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var gone := PackedByteArray()
		gone.resize(cols.size())
		for v in cols.size():
			var reg := int(cols[v].g * 10.0 + 0.5)
			gone[v] = 1 if reg > 0 and (mask >> reg) & 1 == 1 else 0
		var keep := PackedInt32Array()
		keep.resize(idx.size())
		var n := 0
		for t in range(0, idx.size(), 3):
			if gone[idx[t]] == 1 and gone[idx[t + 1]] == 1 and gone[idx[t + 2]] == 1:
				continue
			keep[n] = idx[t]
			keep[n + 1] = idx[t + 1]
			keep[n + 2] = idx[t + 2]
			n += 3
		if n == 0:
			n = 3
		keep.resize(n)
		arr[Mesh.ARRAY_INDEX] = keep
		var flags := full.surface_get_format(s) & ~(Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_INDEX | Mesh.ARRAY_FORMAT_COLOR)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		out.surface_set_material(s, full.surface_get_material(s))
	return out


## Hit flash for the shader body (Character3D.set_flash uses an overlay).
func set_flash(amount: float) -> void:
	for m in _mats:
		m.set_shader_parameter("flash", clampf(amount, 0.0, 1.0) * 0.6)


func _process(delta: float) -> void:
	_t += delta
	var blink := 1.0 if fmod(_t, 1.1) < 0.12 else 0.0
	for m in _strobes:
		m.emission_energy_multiplier = 0.2 + 5.0 * blink
	for n in _spin:
		n.rotate_y(delta * 0.8)


# --- parts --------------------------------------------------------------

func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


## A node riding a bone, offset in meters (full-size person) in the
## model's rest frame: +Y up, +Z the body's front.
func _part(bone: String, offset_m: Vector3) -> Node3D:
	var ba := ch.bone_attachment(bone)
	if ba == null:
		return null
	var skel := ba.get_parent() as Skeleton3D
	var rest := skel.get_bone_global_rest(skel.find_bone(bone))
	var node := Node3D.new()
	node.basis = rest.basis.inverse().scaled(Vector3.ONE * _k)
	node.position = rest.basis.inverse() * (offset_m * _k)
	ba.add_child(node)
	_nodes.append(ba)
	return node


func _mesh(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _box(size: Vector3, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(b, m, pos, parent, rot)


func _sphere(r: float, h: float, m: Material, pos: Vector3, parent: Node3D, scl := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 16
	s.rings = 8
	return _mesh(s, m, pos, parent, Vector3.ZERO, scl)


func _cyl(r: float, h: float, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 10
	return _mesh(c, m, pos, parent, rot)


## Colours of each grade's kit, matching the bag icons (assets/ui/gear/
## *_g0..8): F site worker, E firefighter, D army digital camo, C hazmat
## suit, B tactical olive/coyote, A steel plate + gold-visor helmet, S white
## and pink exo, SS gilded knight, SSS white and teal exo.
func _kit(g: int) -> Dictionary:
	match g:
		0:
			return {"main": _mat(Color("e8661c"), 0.8), "trim": _mat(Color("d9dcd6"), 0.35, 0.3),
				"dark": _mat(Color("1d1f22"), 0.85), "skin": _mat(Color("7a4a2a"), 0.8), "acc": _mat(Color("6fcfa8"), 0.85),
				"hat": _mat(Color("f2f2ee"), 0.4), "shoe": _mat(Color("b07a44"), 0.8)}
		1:
			return {"main": _mat(Color("15171b"), 0.7), "trim": _mat(Color("d6e84a"), 0.45),
				"dark": _mat(Color("22305e"), 0.85), "skin": _mat(Color("c01c14"), 0.3), "acc": _mat(Color("e0a830"), 0.25, 0.5),
				"hat": _mat(Color("c01c14"), 0.3), "shoe": _mat(Color("15171b"), 0.5)}
		2:
			return {"main": _mat(Color("6c7560"), 0.9), "trim": _mat(Color("3d4434"), 0.9),
				"dark": _mat(Color("1d1f1a"), 0.8), "skin": _mat(Color("8c9480"), 0.9), "acc": _mat(Color("4a5240"), 0.9),
				"hat": _mat(Color("6c7560"), 0.9), "shoe": _mat(Color("4d5636"), 0.85)}
		3:
			return {"main": _mat(Color("eceae4"), 0.6), "trim": _mat(Color("f06a1a"), 0.55),
				"dark": _mat(Color("202224"), 0.5), "skin": _mat(Color("9a9ea4"), 0.5), "acc": _mat(Color("d02020"), 0.4),
				"hat": _mat(Color("2a2c2e"), 0.5), "shoe": _mat(Color("eceae4"), 0.6)}
		4:
			return {"main": _mat(Color("8a7450"), 0.85), "trim": _mat(Color("4e5634"), 0.85),
				"dark": _mat(Color("1b1c1f"), 0.6), "skin": _mat(Color("e0742a"), 0.5), "acc": _mat(Color("5c6440"), 0.85),
				"hat": _mat(Color("6e7046"), 0.8), "shoe": _mat(Color("b8956a"), 0.85)}
		5:
			return {"main": _mat(Color("b8bcc2"), 0.25, 0.7), "trim": _mat(Color("c49a45"), 0.3, 0.6),
				"dark": _mat(Color("3a3c40"), 0.4, 0.5), "skin": _mat(Color("6a4428"), 0.8), "acc": _mat(Color("d8a640"), 0.12, 0.8),
				"hat": _mat(Color("f0f0ec"), 0.35), "shoe": _mat(Color("b8bcc2"), 0.25, 0.7)}
		6:
			return {"main": _mat(Color("eeeae8"), 0.3), "trim": _mat(Color("e0607e"), 0.35),
				"dark": _mat(Color("26232a"), 0.4), "skin": _mat(Color("8a8088"), 0.4), "acc": _mat(Color("101014"), 0.1),
				"hat": _mat(Color("eeeae8"), 0.3), "shoe": _mat(Color("eeeae8"), 0.3)}
		7:
			return {"main": _mat(Color("8c9096"), 0.28, 0.75), "trim": _mat(Color("d0a24a"), 0.25, 0.7),
				"dark": _mat(Color("2a2d33"), 0.35, 0.6), "skin": _mat(Color("1f3fa8"), 0.6), "acc": _mat(Color("0c0c0e"), 0.2),
				"hat": _mat(Color("4a4e56"), 0.25, 0.7), "shoe": _mat(Color("8c9096"), 0.28, 0.75)}
	return {"main": _mat(Color("f4f6f6"), 0.22), "trim": _glow(Color("27d3cf"), 1.3),
		"dark": _mat(Color("16181c"), 0.4), "skin": _mat(Color("2aa8a4"), 0.35), "acc": _mat(Color("1fb8b4"), 0.1, 0.3),
		"hat": _mat(Color("f4f6f6"), 0.22), "shoe": _mat(Color("f4f6f6"), 0.22)}


## Hemisphere (helmet dome, pauldron).
func _dome(r: float, m: Material, pos: Vector3, parent: Node3D, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var d := SphereMesh.new()
	d.radius = r
	d.height = r
	d.is_hemisphere = true
	d.radial_segments = 18
	d.rings = 6
	return _mesh(d, m, pos, parent, rot, scl)


## Open elliptic tube round the torso or a limb (no caps, so the neck and
## the top-down view stay clear).
func _tube(rx: float, rz: float, h: float, m: Material, pos: Vector3, parent: Node3D, top := 1.0, rot := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 16
	c.cap_top = false
	c.cap_bottom = false
	return _mesh(c, m, pos, parent, rot, Vector3(rx, h, rz))


const PIECE_DIR := "res://assets/models/armor/"


## Worn piece cut from the CC0 model its bag icon was drawn from
## (tools/armor_pieces/extract.gd): one mesh per bone it rides.
## Mean colour of a piece's texture (cached): the under-suit seen through
## the vest's gaps takes it, so the gaps read as more of the vest.
static func _mean_col(t: Texture2D, tint: Color) -> Color:
	if t == null:
		return tint
	var key := t.get_instance_id()
	if _mean_cache.has(key):
		return _mean_cache[key]
	var img := t.get_image()
	var c := Color(0.3, 0.3, 0.3)
	if img:
		if img.is_compressed():
			img.decompress()
		img.resize(1, 1, Image.INTERPOLATE_BILINEAR)
		c = img.get_pixel(0, 0) * tint
	_mean_cache[key] = c
	return c


func _worn_piece(slot: String, g: int) -> bool:
	var path := PIECE_DIR + "%s_g%d.scn" % [slot, g]
	if not ResourceLoader.exists(path):
		return false
	var root: Node = (load(path) as PackedScene).instantiate()
	for c in root.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		var p := _part("mixamorig_" + mi.name, Vector3.ZERO)
		if p == null:
			continue
		root.remove_child(mi)
		mi.owner = null
		if slot == "shoulder":
			var inward := 1.0 if mi.name.begins_with("Left") else -1.0
			mi.mesh = _despike(mi.mesh, g, inward)
		elif slot == "armor" and g in [3, 6, 8] and mi.name == "Spine1":
			# The soldier torso's lower edge is ragged; it opened above the
			# belt as teeth when crouching. Cut it level (the waist guard
			# of ArmorDress covers the line).
			mi.mesh = _despike(mi.mesh, 100 + g, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
		if src and slot == "armor":
			_core_col = _mean_col(src.albedo_texture, src.albedo_color)
		if src:
			# Two-sided: thinning can flip a few faces, and the cut edges
			# show the inside. No outline pass: the cut meshes' normals are
			# too noisy for the pushed-out hull (it streaked them black).
			var m := src.duplicate() as BaseMaterial3D
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			# Scan normals are noisy: shiny metal mirrored the backdrop in
			# shards across the plate. Satin instead.
			m.metallic = minf(m.metallic, 0.25)
			m.roughness = maxf(m.roughness, 0.55)
			mi.material_override = m
		p.add_child(mi)
		if slot == "shoulder" and g in [5, 7]:
			# The knight pauldron's flanges showed as thin blades; ArmorDress
			# draws a domed pauldron in its place.
			mi.visible = false
		if slot == "armor" and g == 0:
			# Drawn clean by ArmorDress (the scan was torn); the cut still
			# sets the under-suit colour and hides the hero's own vest.
			mi.visible = false
		if slot == "helmet" and g in [6, 8]:
			# The soldier's helmet is cut for a bigger head: smaller, so it
			# sits on the neck like a helmet, not a bucket.
			mi.scale = Vector3.ONE * 0.86
			mi.position.y += 0.012
		if slot == "helmet" and g == 5:
			mi.add_child(_helmet_extra(g))
			if g == 5:
				# Only the shell above is shown (see _helmet_extra).
				mi.mesh = null
	root.free()
	return true


## Shoulder cuts kept thin sliver triangles at the flange tips; they stood
## up behind the neck as spikes. Drops triangles much longer than wide,
## and the soldier pad's inner tips.
static var _despiked := {}


static func _despike(mesh: Mesh, g: int, inward: float) -> Mesh:
	var am := mesh as ArrayMesh
	if am == null:
		return mesh
	var key := am.get_instance_id()
	if _despiked.has(key):
		return _despiked[key]
	var out := ArrayMesh.new()
	for si in am.get_surface_count():
		var arr := am.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(si, am.surface_get_material(si))
			continue
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var a := v[idx[t]]
			var b := v[idx[t + 1]]
			var c := v[idx[t + 2]]
			var mid := (a + b + c) / 3.0
			if g >= 100:
				if minf(a.y, minf(b.y, c.y)) > -0.19:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
				continue
			# The soldier's pad reached in over the collar as spikes (arm
			# frame: +x out along the arm).
			if (g == 3 or g == 6) and mid.x * inward < -0.06:
				continue
			var longest := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
			var area := (b - a).cross(c - a).length() * 0.5
			# Height over the longest edge: a sliver is under a tenth of it.
			if longest > 0.03 and area * 2.0 / longest < longest * 0.1:
				continue
			keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, am.surface_get_material(si))
	_despiked[key] = out
	return out


## What the cut helmet lacks next to its bag icon: A's gold visor dome (the
## scan's glass was a separate see-through part) and SS's gold crest.
func _helmet_extra(g: int) -> MeshInstance3D:
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("c49a45")
	# Not full metal: with no sky to reflect, metal renders black.
	gold.metallic = 0.35
	gold.roughness = 0.3
	gold.metallic_specular = 0.7
	var x := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	sm.radial_segments = 20
	sm.rings = 10
	x.mesh = sm
	if g == 5:
		# The scan's bubble was see-through glass with a loose rim: a clean
		# white shell instead, the gold visor bulging out of its face.
		var shell := StandardMaterial3D.new()
		shell.albedo_color = Color("e9e6df")
		shell.roughness = 0.55
		x.material_override = shell
		x.scale = Vector3(1.28, 1.2, 1.38)
		x.position = Vector3(0, 0.1, 0.02)
		# Icon: a big gold dome visor framed by a white rim, ear discs.
		var v := MeshInstance3D.new()
		v.mesh = sm
		v.material_override = gold
		v.scale = Vector3(0.9, 0.8, 0.78)
		v.position = Vector3(0, 0.004, 0.034)
		v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		x.add_child(v)
		var tm := TorusMesh.new()
		tm.inner_radius = 0.084
		tm.outer_radius = 0.1
		tm.rings = 20
		tm.ring_segments = 6
		var rim := MeshInstance3D.new()
		rim.mesh = tm
		rim.material_override = shell
		rim.rotation = Vector3(PI / 2 - 0.2, 0, 0)
		rim.scale = Vector3(0.92, 1.0, 0.8)
		rim.position = Vector3(0, 0.006, 0.05)
		x.add_child(rim)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.028
		cm.bottom_radius = 0.032
		cm.height = 0.022
		cm.radial_segments = 12
		cm.rings = 1
		for sx in [-1.0, 1.0]:
			var e := MeshInstance3D.new()
			e.mesh = cm
			e.material_override = shell
			e.rotation = Vector3(0, 0, PI / 2)
			e.position = Vector3(sx * 0.097, -0.01, -0.005)
			x.add_child(e)
		return x
	# SS: a rounded gold ridge along the crown, half sunk into the shell.
	x.scale = Vector3(0.16, 0.38, 1.05)
	x.position = Vector3(0, 0.215, 0.04)
	x.material_override = gold
	x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return x


## One armour piece as its grade's kit (the same item the bag icon shows).
## Returns true when the piece was cut from its model (it then covers its
## body region, which the shader pulls in).
func _build_slot(slot: String, g: int) -> bool:
	g = clampi(g, 0, 8)
	if _worn_piece(slot, g):
		ArmorDress.new(self).add(slot, g)
		return true
	var k := _kit(g)
	var main: Material = k["main"]
	var trim: Material = k["trim"]
	var dark: Material = k["dark"]
	match slot:
		"helmet":
			_helmet(g, k)
		"armor":
			# Torso shell: chest half on Spine2, belly half on Spine1, so the
			# vest bends with the body (crouch, aim).
			var up := _part("mixamorig_Spine2", Vector3(0, 0.02, 0.03))
			var lo := _part("mixamorig_Spine1", Vector3(0, -0.06, 0.035))
			if up == null or lo == null:
				return false
			_vest(g, k, up, lo)
		"shoulder":
			for sx in [-1.0, 1.0]:
				var a := _part("mixamorig_Spine2", Vector3(0.215 * sx, 0.15, -0.025))
				if a:
					_pauldron(g, k, a, sx)
		"hands":
			for fa in [["mixamorig_LeftForeArm", "mixamorig_LeftHand", 1.0], ["mixamorig_RightForeArm", "mixamorig_RightHand", -1.0]]:
				var sx: float = fa[2]
				var f := _part(fa[0], Vector3(0.17 * sx, 0.0, 0.0))
				var hd := _part(fa[1], Vector3(0.06 * sx, -0.01, 0.0))
				if f and hd:
					_glove(g, k, f, hd, sx)
		"knee":
			for leg in ["mixamorig_LeftLeg", "mixamorig_RightLeg"]:
				var kn := _part(leg, Vector3(0, 0.0, 0.0))
				if kn:
					_kneepiece(g, k, kn)
		"boots":
			for foot in ["mixamorig_LeftFoot", "mixamorig_RightFoot"]:
				var b := _part(foot, Vector3(0, 0.0, 0.0))
				if b:
					_boot(g, k, b)
	return false


func _helmet(g: int, k: Dictionary) -> void:
	var h := _part("mixamorig_Head", Vector3(0, 0.16, 0.0))
	if h == null:
		return
	var hat: Material = k["hat"]
	var trim: Material = k["trim"]
	var dark: Material = k["dark"]
	var acc: Material = k["acc"]
	var dome_at := Vector3(0, -0.03, -0.02)
	var dome_s := Vector3(1.0, 0.95, 1.16)
	match g:
		0:
			# White site hard hat: full brim, peak, centre ridge.
			_dome(0.165, hat, dome_at, h, Vector3(1.0, 1.0, 1.12))
			_cyl(0.205, 0.016, hat, dome_at + Vector3(0, 0.0, 0.015), h)
			_box(Vector3(0.03, 0.03, 0.3), hat, Vector3(0, 0.14, -0.02), h)
		1:
			# Fire helmet: red dome, long rear brim, gold face shield.
			_dome(0.165, hat, dome_at, h, dome_s)
			_box(Vector3(0.3, 0.014, 0.16), hat, Vector3(0, -0.06, -0.2), h, Vector3(-0.35, 0, 0))
			_box(Vector3(0.05, 0.07, 0.03), acc, Vector3(0, 0.08, 0.17), h, Vector3(-0.4, 0, 0))
			_sphere(0.12, 0.24, acc, Vector3(0, -0.07, 0.12), h, Vector3(1.15, 0.65, 0.5))
		2:
			# Army digital-camo helmet with NVG mount and cover band.
			_dome(0.162, hat, dome_at, h, Vector3(1.0, 0.88, 1.14))
			_cyl(0.168, 0.025, k["trim"], dome_at + Vector3(0, 0.03, 0), h)
			_box(Vector3(0.06, 0.05, 0.03), dark, Vector3(0, 0.05, 0.18), h, Vector3(-0.3, 0, 0))
			for x in [-0.16, 0.16]:
				_box(Vector3(0.015, 0.03, 0.12), dark, Vector3(x, 0.0, 0), h)
		3:
			# Hazmat: black hood and gas mask, two round lenses, filter.
			_dome(0.17, hat, dome_at, h, Vector3(1.0, 1.05, 1.16))
			_sphere(0.11, 0.22, hat, Vector3(0, -0.11, 0.1), h, Vector3(1.0, 0.95, 0.75))
			for x in [-0.045, 0.045]:
				_cyl(0.03, 0.02, _mat(Color("3a4048"), 0.1, 0.4), Vector3(x, -0.06, 0.18), h, Vector3(PI / 2, 0, 0))
			_cyl(0.035, 0.05, dark, Vector3(0, -0.17, 0.19), h, Vector3(PI / 2 + 0.4, 0, 0))
		4:
			# Tactical high-cut: olive shell, side rails, NVG shroud, cups.
			_dome(0.158, hat, dome_at, h, Vector3(1.0, 0.82, 1.14))
			for x in [-0.15, 0.15]:
				_box(Vector3(0.014, 0.03, 0.15), k["trim"], Vector3(x, -0.01, 0), h)
				_cyl(0.05, 0.045, dark, Vector3(x * 1.02, -0.08, 0), h, Vector3(0, 0, PI / 2))
			_box(Vector3(0.07, 0.04, 0.035), dark, Vector3(0, 0.03, 0.17), h, Vector3(-0.3, 0, 0))
			_box(Vector3(0.05, 0.03, 0.04), k["main"], Vector3(0, 0.08, -0.15), h)
		5:
			# White space helmet with a big gold visor.
			_dome(0.175, hat, dome_at, h, Vector3(1.05, 1.05, 1.16))
			_tube(0.175, 0.2, 0.12, hat, Vector3(0, -0.09, -0.02), h)
			_sphere(0.13, 0.26, acc, Vector3(0, -0.06, 0.1), h, Vector3(1.0, 0.85, 0.62))
			_box(Vector3(0.36, 0.03, 0.04), _mat(Color("dadad4"), 0.5), Vector3(0, 0.03, 0.12), h)
		6:
			# White exo helmet, black visor, pink seams.
			_dome(0.17, hat, dome_at, h, Vector3(1.0, 1.0, 1.18))
			_tube(0.17, 0.195, 0.13, hat, Vector3(0, -0.095, -0.02), h, 0.95)
			_sphere(0.115, 0.23, acc, Vector3(0, -0.06, 0.12), h, Vector3(1.0, 0.55, 0.55))
			_box(Vector3(0.02, 0.025, 0.32), trim, Vector3(0, 0.15, -0.02), h)
			for x in [-0.17, 0.17]:
				_box(Vector3(0.012, 0.11, 0.03), trim, Vector3(x, -0.08, 0.08), h)
		7:
			# Gunmetal knight helm, black eye slot, tall gold crest.
			_dome(0.172, hat, dome_at, h, Vector3(1.0, 1.05, 1.16))
			_tube(0.172, 0.198, 0.14, hat, Vector3(0, -0.1, -0.02), h, 0.95)
			_box(Vector3(0.2, 0.025, 0.03), acc, Vector3(0, -0.05, 0.19), h)
			_box(Vector3(0.025, 0.12, 0.32), trim, Vector3(0, 0.17, -0.05), h, Vector3(-0.2, 0, 0))
			_box(Vector3(0.03, 0.14, 0.03), trim, Vector3(0, -0.1, 0.19), h)
		8:
			# Smooth white exo helmet, teal visor band.
			_dome(0.17, hat, dome_at, h, Vector3(1.0, 1.05, 1.2))
			_tube(0.17, 0.2, 0.14, hat, Vector3(0, -0.1, -0.02), h, 0.92)
			_sphere(0.12, 0.24, k["acc"], Vector3(0, -0.06, 0.11), h, Vector3(1.05, 0.5, 0.6))
			_box(Vector3(0.012, 0.012, 0.3), trim, Vector3(0.05, 0.13, -0.02), h)
			_box(Vector3(0.012, 0.012, 0.3), trim, Vector3(-0.05, 0.13, -0.02), h)


func _vest(g: int, k: Dictionary, up: Node3D, lo: Node3D) -> void:
	var main: Material = k["main"]
	var trim: Material = k["trim"]
	var dark: Material = k["dark"]
	var skin: Material = k["skin"]
	var acc: Material = k["acc"]
	var top_rx := 0.245
	var top_rz := 0.225
	match g:
		0:
			# Orange hi-vis vest with silver reflective bands.
			_tube(top_rx, top_rz, 0.3, main, Vector3(0, -0.02, 0), up, 0.85)
			_tube(0.23, 0.205, 0.24, main, Vector3.ZERO, lo)
			for y in [-0.05, 0.06]:
				_tube(0.233, 0.208, 0.03, trim, Vector3(0, y, 0), lo)
			for x in [-0.09, 0.09]:
				_box(Vector3(0.035, 0.3, 0.02), trim, Vector3(x, -0.03, 0.225), up)
		1:
			# Navy shirt under a black plate carrier with stripes.
			_tube(top_rx - 0.005, top_rz - 0.005, 0.28, dark, Vector3(0, -0.02, 0), up, 0.85)
			_tube(0.225, 0.2, 0.24, dark, Vector3.ZERO, lo)
			_box(Vector3(0.32, 0.26, 0.06), main, Vector3(0, -0.06, 0.225), up)
			_box(Vector3(0.3, 0.26, 0.05), main, Vector3(0, -0.04, -0.215), up)
			for x in [-0.09, 0.0, 0.09]:
				_box(Vector3(0.07, 0.1, 0.05), main, Vector3(x, -0.03, 0.26), lo)
			_box(Vector3(0.32, 0.025, 0.065), trim, Vector3(0, -0.15, 0.228), up)
		2, 4:
			# Plate carrier: digital camo (D) or coyote over olive (B),
			# magazine pouches, cummerbund.
			var under: Material = main if g == 2 else acc
			_tube(top_rx, top_rz, 0.28, under, Vector3(0, -0.02, 0), up, 0.85)
			_tube(0.235, 0.21, 0.22, main, Vector3(0, 0.0, 0), lo)
			_box(Vector3(0.3, 0.27, 0.07), main, Vector3(0, -0.05, 0.23), up)
			_box(Vector3(0.3, 0.27, 0.06), main, Vector3(0, -0.04, -0.22), up)
			for x in [-0.1, -0.033, 0.033, 0.1]:
				_box(Vector3(0.058, 0.11, 0.05), trim, Vector3(x, -0.02, 0.27), lo)
			if g == 4:
				_box(Vector3(0.12, 0.06, 0.04), trim, Vector3(0.0, 0.03, 0.27), up)
				_box(Vector3(0.24, 0.04, 0.03), dark, Vector3(0, 0.08, 0.27), up)
		3:
			# Hazmat suit: white chest, control box, orange shoulder bands.
			_tube(top_rx + 0.005, top_rz, 0.3, main, Vector3(0, -0.02, 0), up, 0.85)
			_tube(0.235, 0.21, 0.26, main, Vector3.ZERO, lo)
			_box(Vector3(0.14, 0.1, 0.05), k["skin"], Vector3(0, -0.06, 0.235), up)
			for x in [-0.035, 0.035]:
				_cyl(0.016, 0.02, k["acc"], Vector3(x, -0.06, 0.265), up, Vector3(PI / 2, 0, 0))
			for sx in [-1.0, 1.0]:
				_box(Vector3(0.06, 0.035, 0.42), trim, Vector3(0.13 * sx, 0.12, 0.0), up)
			_tube(0.238, 0.213, 0.04, dark, Vector3(0, -0.12, 0), lo)
		5:
			# Steel cuirass with a ridge and overlapping fauld lames.
			_sphere(0.25, 0.5, main, Vector3(0, -0.04, 0.03), up, Vector3(1.0, 0.75, 0.88))
			_box(Vector3(0.02, 0.3, 0.03), main, Vector3(0, -0.04, 0.235), up, Vector3(0.12, 0, 0))
			for i in 4:
				_tube(0.235 + i * 0.008, 0.21 + i * 0.008, 0.06, main if i % 2 == 0 else k["dark"], Vector3(0, 0.02 - i * 0.055, 0), lo, 0.95)
			_tube(0.21, 0.19, 0.02, trim, Vector3(0, 0.1, 0.03), up, 0.9)
		6:
			# White exo chest plates with pink edges over a dark suit.
			_tube(top_rx - 0.01, top_rz - 0.01, 0.28, dark, Vector3(0, -0.02, 0), up, 0.85)
			_tube(0.22, 0.2, 0.24, dark, Vector3.ZERO, lo)
			for sx in [-1.0, 1.0]:
				_box(Vector3(0.15, 0.2, 0.06), main, Vector3(0.075 * sx, -0.02, 0.22), up, Vector3(0, 0.25 * sx, 0.12 * sx))
				_box(Vector3(0.012, 0.2, 0.062), trim, Vector3(0.148 * sx, -0.02, 0.2), up, Vector3(0, 0.25 * sx, 0.12 * sx))
			for i in 3:
				_box(Vector3(0.2 - i * 0.03, 0.045, 0.05), main, Vector3(0, 0.02 - i * 0.06, 0.215), lo)
			_box(Vector3(0.3, 0.3, 0.05), main, Vector3(0, -0.04, -0.22), up)
		7:
			# Gilded knight: steel cuirass, blue tabard with a gold sun.
			_sphere(0.25, 0.5, main, Vector3(0, -0.04, 0.03), up, Vector3(1.0, 0.75, 0.88))
			_box(Vector3(0.2, 0.42, 0.02), skin, Vector3(0, -0.12, 0.25), up)
			_box(Vector3(0.2, 0.2, 0.02), skin, Vector3(0, -0.06, 0.225), lo)
			var sun := _cyl(0.05, 0.012, trim, Vector3(0, -0.06, 0.262), up, Vector3(PI / 2, 0, 0))
			for i in 8:
				var a := TAU * i / 8.0
				_box(Vector3(0.012, 0.05, 0.01), trim, Vector3(cos(a), sin(a), 0) * 0.07 + Vector3(0, -0.06, 0.262), up, Vector3(0, 0, a - PI / 2))
			_tube(0.212, 0.192, 0.025, trim, Vector3(0, 0.1, 0.03), up, 0.9)
			for x in [-0.11, 0.11]:
				_box(Vector3(0.012, 0.42, 0.024), trim, Vector3(x, -0.12, 0.252), up)
			for i in 3:
				_tube(0.235 + i * 0.008, 0.21 + i * 0.008, 0.06, main, Vector3(0, 0.0 - i * 0.06, 0), lo, 0.95)
		8:
			# Sculpted white exo shell with teal light lines.
			_tube(top_rx, top_rz, 0.3, main, Vector3(0, -0.02, 0), up, 0.8)
			_tube(0.225, 0.2, 0.24, main, Vector3.ZERO, lo, 1.02)
			_sphere(0.2, 0.4, main, Vector3(0, -0.02, 0.1), up, Vector3(1.0, 0.7, 0.7))
			for sx in [-1.0, 1.0]:
				_box(Vector3(0.012, 0.22, 0.012), trim, Vector3(0.09 * sx, -0.04, 0.235), up, Vector3(0, 0, 0.3 * sx))
			_box(Vector3(0.16, 0.012, 0.012), trim, Vector3(0, -0.06, 0.228), lo)
			_tube(0.228, 0.203, 0.03, dark, Vector3(0, -0.1, 0), lo)


func _pauldron(g: int, k: Dictionary, a: Node3D, sx: float) -> void:
	var main: Material = k["main"]
	var trim: Material = k["trim"]
	var dark: Material = k["dark"]
	var tilt := Vector3(0, 0, -0.35 * sx)
	match g:
		0:
			# Brown leather pauldron: three stitched layers, rivets.
			var leather: Material = k["skin"]
			for i in 3:
				_dome(0.1 - i * 0.008, leather, Vector3(0.025 * i * sx, -0.03 * i, 0), a, Vector3(1.0, 0.45, 1.05), tilt * (1.0 + i * 0.4))
			for z in [-0.05, 0.05]:
				_sphere(0.012, 0.024, trim, Vector3(0.0, 0.045, z), a)
		1:
			# Black turnout sleeve top with a yellow-silver band.
			_dome(0.1, main, Vector3.ZERO, a, Vector3(1.0, 0.6, 1.05), tilt)
			_tube(0.085, 0.085, 0.035, trim, Vector3(0.05 * sx, -0.06, 0), a, 1.0, Vector3(0, 0, PI / 2))
		2, 4:
			# Padded camo / olive shoulder pad with a strap.
			_dome(0.1, k["main"] if g == 2 else k["acc"], Vector3.ZERO, a, Vector3(1.0, 0.55, 1.05), tilt)
			_box(Vector3(0.04, 0.012, 0.18), dark, Vector3(-0.02 * sx, 0.04, 0), a, tilt)
			if g == 4:
				_box(Vector3(0.06, 0.006, 0.05), k["trim"], Vector3(0.025 * sx, 0.035, 0.03), a, tilt)
		3:
			# Puffy white suit shoulder with an orange joint ring.
			_dome(0.11, main, Vector3.ZERO, a, Vector3(1.0, 0.75, 1.05), tilt)
			_tube(0.088, 0.088, 0.04, trim, Vector3(0.06 * sx, -0.06, 0), a, 1.0, Vector3(0, 0, PI / 2))
		5:
			# Steel pauldron: three lames, gold edges.
			for i in 3:
				_dome(0.11 - i * 0.008, main, Vector3(0.03 * i * sx, -0.035 * i, 0), a, Vector3(1.0, 0.5, 1.1), tilt * (1.0 + i * 0.35))
				_tube(0.105 - i * 0.008, 0.115 - i * 0.008, 0.012, trim, Vector3(0.03 * i * sx, -0.035 * i, 0), a, 1.0, tilt * (1.0 + i * 0.35))
		6:
			# Angular white plate, pink edge, dark joint under it.
			_dome(0.085, dark, Vector3(0.02 * sx, -0.03, 0), a, Vector3(1.0, 0.8, 1.0), tilt)
			_box(Vector3(0.16, 0.035, 0.18), main, Vector3(0.01 * sx, 0.02, 0), a, tilt)
			_box(Vector3(0.162, 0.012, 0.03), trim, Vector3(0.01 * sx, 0.02, 0.08), a, tilt)
		7:
			# Big gilded pauldron with a raised gold rim and boss.
			_dome(0.125, trim, Vector3.ZERO, a, Vector3(1.0, 0.6, 1.1), tilt)
			_dome(0.09, main, Vector3(0.0, 0.005, 0), a, Vector3(1.0, 0.75, 1.1), tilt)
			_sphere(0.022, 0.044, trim, Vector3(0.0, 0.07, 0), a)
		8:
			# Smooth white cap with a teal light seam.
			_dome(0.11, main, Vector3.ZERO, a, Vector3(1.0, 0.6, 1.1), tilt)
			_tube(0.1, 0.115, 0.012, trim, Vector3(0, 0.02, 0), a, 1.0, tilt)


func _glove(g: int, k: Dictionary, f: Node3D, hd: Node3D, sx: float) -> void:
	# f: on the forearm near the wrist; hd: on the back of the hand. The
	# forearm runs along x in the rest pose.
	var main: Material = k["main"]
	var trim: Material = k["trim"]
	var dark: Material = k["dark"]
	var along := Vector3(0, 0, PI / 2)
	var hand := Vector3(0.12, 0.06, 0.11)
	match g:
		0:
			# Garden gloves: mint knit back, grey dipped palm, cuff.
			_box(hand, k["acc"], Vector3.ZERO, hd)
			_box(Vector3(0.12, 0.025, 0.112), _mat(Color("6e7072"), 0.9), Vector3(0, -0.028, 0), hd)
			_tube(0.06, 0.06, 0.06, k["acc"], Vector3(0.06 * sx, 0, 0), f, 1.0, along)
		1:
			# Black firefighter gloves, yellow-silver cuff stripe.
			_box(hand, main, Vector3.ZERO, hd)
			_tube(0.065, 0.065, 0.09, main, Vector3(0.05 * sx, 0, 0), f, 1.0, along)
			_tube(0.068, 0.068, 0.025, trim, Vector3(0.03 * sx, 0, 0), f, 1.0, along)
		2:
			# Black combat gloves, camo sleeve cuff.
			_box(hand, dark, Vector3.ZERO, hd)
			_tube(0.068, 0.068, 0.1, main, Vector3(0.0, 0, 0), f, 1.0, along)
		3:
			# Puffy white suit gloves and cuff.
			_box(hand + Vector3(0.01, 0.02, 0.01), main, Vector3.ZERO, hd)
			_tube(0.075, 0.075, 0.12, main, Vector3(0.04 * sx, 0, 0), f, 1.0, along)
			_tube(0.078, 0.078, 0.02, k["trim"], Vector3(0.1 * sx, 0, 0), f, 1.0, along)
		4:
			# Black glove under an orange forearm guard.
			_box(hand, dark, Vector3.ZERO, hd)
			_box(Vector3(0.2, 0.05, 0.1), k["skin"], Vector3(0.0, 0.05, 0), f)
			_box(Vector3(0.05, 0.03, 0.1), dark, Vector3(0.0, 0.08, 0), f)
		5:
			# Steel gauntlet: lamed back of hand, brown leather cuff.
			for i in 3:
				_box(Vector3(0.045, 0.065, 0.115), k["main"], Vector3((-0.03 + i * 0.035) * sx, 0.004 * i, 0), hd)
			_tube(0.075, 0.075, 0.08, k["skin"], Vector3(0.06 * sx, 0, 0), f, 1.15, along)
		6:
			# White forearm plate with a pink line, black glove.
			_box(hand, dark, Vector3.ZERO, hd)
			_box(Vector3(0.07, 0.03, 0.09), main, Vector3(0, 0.035, 0), hd)
			_box(Vector3(0.22, 0.075, 0.1), main, Vector3(-0.02 * sx, 0.01, 0), f)
			_box(Vector3(0.222, 0.012, 0.102), trim, Vector3(-0.02 * sx, -0.01, 0), f)
		7:
			# Gold-and-steel gauntlet with a flared gold cuff.
			_box(hand, k["main"], Vector3.ZERO, hd)
			_box(Vector3(0.05, 0.03, 0.1), trim, Vector3(0.02 * sx, 0.035, 0), hd)
			_tube(0.068, 0.068, 0.16, k["main"], Vector3(-0.02 * sx, 0, 0), f, 1.0, along)
			_tube(0.072, 0.09, 0.05, trim, Vector3(0.06 * sx, 0, 0), f, 1.0, Vector3(0, 0, -PI / 2 * sx))
		8:
			# White armoured hand and forearm with a teal seam.
			_box(hand, dark, Vector3.ZERO, hd)
			_box(Vector3(0.09, 0.035, 0.1), main, Vector3(0, 0.03, 0), hd)
			_tube(0.07, 0.07, 0.2, main, Vector3(-0.02 * sx, 0, 0), f, 0.9, along)
			_box(Vector3(0.18, 0.012, 0.012), trim, Vector3(-0.02 * sx, 0.07, 0), f)


func _kneepiece(g: int, k: Dictionary, kn: Node3D) -> void:
	# Knee joint at the bone origin; shin runs down -y, front is +z.
	var main: Material = k["main"]
	var trim: Material = k["trim"]
	var dark: Material = k["dark"]
	var shin := Vector3(0, -0.14, 0.01)
	var pad := Vector3(0, 0.0, 0.11)
	match g:
		0:
			# Orange work trousers, black knee patch.
			_tube(0.1, 0.11, 0.28, main, shin, kn, 1.0)
			_box(Vector3(0.12, 0.12, 0.03), dark, pad, kn)
		1:
			# Black turnout trousers with a reflective band.
			_tube(0.1, 0.11, 0.28, main, shin, kn, 1.0)
			_tube(0.103, 0.113, 0.04, trim, shin + Vector3(0, -0.07, 0), kn)
			_tube(0.104, 0.114, 0.012, _mat(Color("c8ccd0"), 0.3, 0.4), shin + Vector3(0, -0.07, 0), kn)
		2:
			# Digital-camo trousers, rounded camo knee pad.
			_tube(0.1, 0.11, 0.26, main, shin, kn)
			_sphere(0.075, 0.15, k["skin"], pad, kn, Vector3(1.0, 1.1, 0.55))
		3:
			# White suit leg with a big orange knee pad.
			_tube(0.105, 0.115, 0.28, main, shin, kn)
			_sphere(0.08, 0.16, trim, pad, kn, Vector3(1.0, 1.25, 0.6))
		4:
			# Olive hard-cap knee pad with straps.
			_sphere(0.075, 0.15, k["acc"], pad, kn, Vector3(1.0, 1.15, 0.55))
			for y in [0.05, -0.05]:
				_tube(0.1, 0.11, 0.02, dark, Vector3(0, y, 0.01), kn)
		5:
			# Steel knee cop and greave.
			_sphere(0.075, 0.15, main, pad, kn, Vector3(1.05, 1.0, 0.6))
			_tube(0.1, 0.11, 0.24, main, shin + Vector3(0, -0.04, 0), kn, 0.9)
			_tube(0.102, 0.112, 0.015, trim, Vector3(0, -0.06, 0.01), kn)
		6:
			# White knee and shin plates, pink edges.
			_box(Vector3(0.12, 0.12, 0.05), main, pad, kn, Vector3(0, 0, PI / 4))
			_box(Vector3(0.1, 0.22, 0.04), main, Vector3(0, -0.17, 0.1), kn)
			_box(Vector3(0.102, 0.012, 0.042), trim, Vector3(0, -0.06, 0.1), kn)
		7:
			# Gold sun knee cop on a steel greave.
			_tube(0.1, 0.11, 0.26, main, shin + Vector3(0, -0.03, 0), kn, 0.9)
			_sphere(0.08, 0.16, trim, pad, kn, Vector3(1.05, 1.0, 0.6))
			_box(Vector3(0.02, 0.22, 0.03), trim, Vector3(0, -0.17, 0.105), kn)
		8:
			# White leg shell with a teal stripe.
			_tube(0.1, 0.115, 0.3, main, shin, kn, 0.92)
			_sphere(0.07, 0.14, main, pad, kn, Vector3(1.0, 1.05, 0.6))
			_box(Vector3(0.012, 0.24, 0.012), trim, Vector3(0, -0.16, 0.12), kn)


func _boot(g: int, k: Dictionary, b: Node3D) -> void:
	# Foot bone at the ankle; toes +z, sole -y.
	var shoe: Material = k["shoe"]
	var trim: Material = k["trim"]
	var dark: Material = k["dark"]
	var foot_size := Vector3(0.13, 0.1, 0.27)
	var foot_at := Vector3(0, -0.075, 0.06)
	match g:
		0:
			# Tan leather work boots, padded collar.
			_box(foot_size, shoe, foot_at, b)
			_tube(0.08, 0.08, 0.08, shoe, Vector3(0, 0.0, -0.01), b)
			_tube(0.085, 0.085, 0.025, _mat(Color("d6b480"), 0.8), Vector3(0, 0.045, -0.01), b)
		1:
			# Black rubber boots, blue cuff.
			_box(foot_size, shoe, foot_at, b)
			_tube(0.085, 0.085, 0.18, shoe, Vector3(0, 0.06, -0.01), b)
			_tube(0.088, 0.088, 0.03, k["dark"], Vector3(0, 0.15, -0.01), b)
		2:
			# Olive combat boots, high laced shaft.
			_box(foot_size, shoe, foot_at, b)
			_tube(0.082, 0.082, 0.16, shoe, Vector3(0, 0.05, -0.01), b)
			_box(Vector3(0.135, 0.02, 0.28), dark, foot_at + Vector3(0, -0.045, 0), b)
		3:
			# Chunky white suit boots, orange band.
			_box(foot_size + Vector3(0.02, 0.02, 0.01), shoe, foot_at, b)
			_tube(0.09, 0.09, 0.16, shoe, Vector3(0, 0.05, -0.01), b)
			_tube(0.093, 0.093, 0.03, trim, Vector3(0, 0.0, -0.01), b)
		4:
			# Tan desert boots.
			_box(foot_size, shoe, foot_at, b)
			_tube(0.082, 0.082, 0.15, shoe, Vector3(0, 0.045, -0.01), b)
			_box(Vector3(0.135, 0.02, 0.28), _mat(Color("6a5434"), 0.8), foot_at + Vector3(0, -0.045, 0), b)
		5:
			# Steel sabatons: lames over the toes, gold bands.
			_tube(0.088, 0.088, 0.16, shoe, Vector3(0, 0.05, -0.01), b, 0.95)
			for i in 4:
				_box(Vector3(0.13, 0.09 - i * 0.012, 0.07), shoe, foot_at + Vector3(0, -0.005 * i, -0.08 + i * 0.065), b)
			_tube(0.091, 0.091, 0.02, trim, Vector3(0, 0.0, -0.01), b)
		6:
			# White exo boots, black band, pink trim.
			_box(foot_size, shoe, foot_at, b)
			_tube(0.088, 0.088, 0.16, shoe, Vector3(0, 0.05, -0.01), b)
			_tube(0.091, 0.091, 0.04, dark, Vector3(0, 0.01, -0.01), b)
			_box(Vector3(0.132, 0.012, 0.272), trim, foot_at + Vector3(0, -0.04, 0), b)
		7:
			# Steel boots with gold bands and toe cap.
			_box(foot_size, shoe, foot_at, b)
			_tube(0.088, 0.088, 0.17, shoe, Vector3(0, 0.055, -0.01), b, 0.95)
			for y in [0.0, 0.1]:
				_tube(0.091, 0.091, 0.02, trim, Vector3(0, y, -0.01), b)
			_box(Vector3(0.12, 0.08, 0.05), trim, foot_at + Vector3(0, 0.005, 0.12), b)
		8:
			# Smooth white exo boots, teal light line.
			_box(foot_size, shoe, foot_at, b)
			_tube(0.088, 0.088, 0.17, shoe, Vector3(0, 0.055, -0.01), b, 0.92)
			_tube(0.09, 0.09, 0.012, trim, Vector3(0, 0.03, -0.01), b)
			_box(Vector3(0.132, 0.03, 0.272), dark, foot_at + Vector3(0, -0.04, 0), b)


## Rising specks of light around the body (top tier only).
func _motes(c: Color) -> void:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.38 * ch.height / 1.11
	p.emission_ring_inner_radius = 0.25 * ch.height / 1.11
	p.emission_ring_height = 0.05
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.6
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.02)
	var m := _glow(c, 3.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	p.position = Vector3(0, 0.1, 0)
	add_child(p)
	_nodes.append(p)


## The ring at the feet in the tier's colour (thin and plain at first,
## brighter with a turning outer dash ring from the exo-suit up).
func make_ring() -> Node3D:
	var d: Dictionary = TIERS[tier]
	var root := Node3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.21
	tm.outer_radius = 0.24 if tier < 2 else 0.25
	tm.rings = 40
	tm.ring_segments = 6
	var c: Color = Color("e0202a") if tier == 0 else d["accent"]
	_mesh(tm, _glow(c, 1.0 if tier < 2 else d["glow"] * 0.6), Vector3(0, 0.02, 0), root, Vector3.ZERO, Vector3(1, 0.15, 1))
	if tier >= 3:
		var spinner := Node3D.new()
		root.add_child(spinner)
		_spin.append(spinner)
		for i in 12:
			var a := TAU * i / 12.0
			_box(Vector3(0.05, 0.005, 0.012), _glow(c, d["glow"] * 0.5), Vector3(cos(a), 0.02, sin(a)) * 0.29, spinner, Vector3(0, -a, 0))
	return root
