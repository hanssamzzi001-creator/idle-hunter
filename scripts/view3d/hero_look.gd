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

## dark/light: the body texture is remapped onto this ramp.
## rim: edge light seen from above. line: glowing panel seams.
## accent: lenses, strobes, ring.
const TIERS := [
	{"dark": Color("1a1b1d"), "light": Color("a9a69c"), "recolor": 0.0, "contrast": 1.0, "rough": 0.85, "metal": 0.0,
		"rim": Color("ffffff"), "rim_amt": 0.12, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("4a4b43"), "accent": Color("d8d2c0"), "glow": 0.0, "outline": Color("0b0b0c")},
	{"dark": Color("181c12"), "light": Color("8d9466"), "recolor": 0.8, "contrast": 1.15, "rough": 0.8, "metal": 0.0,
		"rim": Color("e8efd0"), "rim_amt": 0.25, "line": Color.BLACK, "line_amt": 0.0,
		"shell": Color("4b5634"), "accent": Color("9fe870"), "glow": 0.6, "outline": Color("0a0c07")},
	{"dark": Color("08090b"), "light": Color("5c616b"), "recolor": 0.9, "contrast": 1.3, "rough": 0.6, "metal": 0.1,
		"rim": Color("ff8a2a"), "rim_amt": 0.55, "line": Color("ff7a1a"), "line_amt": 0.0,
		"shell": Color("16181c"), "accent": Color("ff8a2a"), "glow": 2.2, "outline": Color("000000")},
	{"dark": Color("0d1116"), "light": Color("7d8a9c"), "recolor": 0.92, "contrast": 1.35, "rough": 0.4, "metal": 0.55,
		"rim": Color("33d6ff"), "rim_amt": 0.85, "line": Color("33d6ff"), "line_amt": 1.6,
		"shell": Color("2a3140"), "accent": Color("33d6ff"), "glow": 2.6, "outline": Color("02060a")},
	{"dark": Color("7f838c"), "light": Color("f6f4ef"), "recolor": 0.95, "contrast": 1.2, "rough": 0.3, "metal": 0.45,
		"rim": Color("dff4ff"), "rim_amt": 1.0, "line": Color("bfeaff"), "line_amt": 1.8,
		"shell": Color("eceae4"), "accent": Color("e6f8ff"), "glow": 3.0, "outline": Color("1a2a38")},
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


func apply(t: int) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	var d: Dictionary = TIERS[tier]
	_body(d)
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	_strobes.clear()
	_spin.clear()
	_build_parts(d)


func _body(d: Dictionary) -> void:
	if _mats.is_empty():
		for mi in ch._meshes:
			for s in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
				var m := ShaderMaterial.new()
				m.shader = BODY_SHADER
				if src:
					m.set_shader_parameter("albedo_tex", src.albedo_texture)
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
		m.set_shader_parameter("dark_col", d["dark"])
		m.set_shader_parameter("light_col", d["light"])
		m.set_shader_parameter("recolor", d["recolor"])
		m.set_shader_parameter("contrast", d["contrast"])
		m.set_shader_parameter("rough", d["rough"])
		m.set_shader_parameter("metal", d["metal"])
		m.set_shader_parameter("rim_col", d["rim"])
		m.set_shader_parameter("rim_amount", d["rim_amt"])
		m.set_shader_parameter("line_col", d["line"])
		m.set_shader_parameter("line_amount", d["line_amt"])
		(m.next_pass as ShaderMaterial).set_shader_parameter("col", d["outline"])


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


func _build_parts(d: Dictionary) -> void:
	var shell := _mat(d["shell"], 0.55 if tier < 3 else 0.3, 0.0 if tier < 3 else 0.6)
	var accent: Color = d["accent"]
	var glow := _glow(accent, d["glow"])
	match tier:
		0, 1:
			# Survivor / regular army: the model's own helmet and kit, only
			# recoloured by the body shader.
			pass
		2:
			# Special ops: flip-down quad night vision with orange lenses
			# and a blinking IR strobe on the back of the helmet.
			var h := _part("mixamorig_Head", Vector3(0, 0.115, 0.15))
			if h:
				var nv := Node3D.new()
				nv.rotation = Vector3(-0.2, 0, 0)
				h.add_child(nv)
				_box(Vector3(0.13, 0.04, 0.04), shell, Vector3(0, 0.0, 0.0), nv)
				for x in [-0.05, -0.018, 0.018, 0.05]:
					var tube := _cyl(0.016, 0.06, shell, Vector3(x, -0.005, 0.04), nv, Vector3(PI / 2, 0, 0))
					_cyl(0.013, 0.01, glow, Vector3(0, 0.031, 0), tube)
				var sm := _glow(accent, 0.2)
				_strobes.append(sm)
				_box(Vector3(0.03, 0.022, 0.026), sm, Vector3(0, 0.08, -0.22), h)
			for arm in ["mixamorig_LeftArm", "mixamorig_RightArm"]:
				var a := _part(arm, Vector3(0, 0.045, 0))
				if a:
					_box(Vector3(0.07, 0.008, 0.015), glow, Vector3(0, 0.0, 0.05), a)
		3:
			# Exo-suit: cyan visor slit and crest, slim lit shoulder guards,
			# a glowing power core on the back.
			var h := _part("mixamorig_Head", Vector3(0, 0.1, 0.0))
			if h:
				_box(Vector3(0.15, 0.022, 0.02), glow, Vector3(0, 0.0, 0.125), h)
				_box(Vector3(0.016, 0.012, 0.2), glow, Vector3(0, 0.11, -0.01), h)
			for arm in ["mixamorig_LeftArm", "mixamorig_RightArm"]:
				var a := _part(arm, Vector3(0, 0.05, 0))
				if a:
					_box(Vector3(0.12, 0.035, 0.13), shell, Vector3.ZERO, a, Vector3(0, 0, 0.2))
					_box(Vector3(0.11, 0.01, 0.016), glow, Vector3(0, 0.022, 0.06), a, Vector3(0, 0, 0.2))
			var back := _part("mixamorig_Spine2", Vector3(0, 0.02, -0.2))
			if back:
				_box(Vector3(0.28, 0.34, 0.06), shell, Vector3.ZERO, back)
				_cyl(0.06, 0.05, glow, Vector3(0, 0.05, -0.04), back, Vector3(PI / 2, 0, 0))
				for x in [-0.1, 0.1]:
					_box(Vector3(0.035, 0.24, 0.04), glow, Vector3(x, -0.02, -0.03), back)
		4:
			# Prototype: wide white visor, rounded shoulder shells, a
			# floating halo ring and motes of light.
			var h := _part("mixamorig_Head", Vector3(0, 0.1, 0.0))
			if h:
				_sphere(0.075, 0.05, glow, Vector3(0, 0.0, 0.11), h, Vector3(1.3, 0.6, 0.6))
				_box(Vector3(0.018, 0.014, 0.2), glow, Vector3(0, 0.11, -0.01), h)
			for arm in ["mixamorig_LeftArm", "mixamorig_RightArm"]:
				var a := _part(arm, Vector3(0, 0.05, 0))
				if a:
					_sphere(0.08, 0.07, shell, Vector3.ZERO, a, Vector3(1.0, 0.7, 1.1))
					_box(Vector3(0.1, 0.01, 0.016), glow, Vector3(0, 0.03, 0.05), a)
			var back := _part("mixamorig_Spine2", Vector3(0, 0.12, -0.24))
			if back:
				var ring := Node3D.new()
				back.add_child(ring)
				ring.rotation = Vector3(PI / 2 - 0.35, 0, 0)
				var tm := TorusMesh.new()
				tm.inner_radius = 0.2
				tm.outer_radius = 0.222
				tm.rings = 32
				tm.ring_segments = 6
				_mesh(tm, glow, Vector3.ZERO, ring)
				var spinner := Node3D.new()
				ring.add_child(spinner)
				_spin.append(spinner)
				for i in 3:
					var ang := TAU * i / 3.0
					_box(Vector3(0.05, 0.02, 0.02), glow, Vector3(cos(ang), 0, sin(ang)) * 0.27, spinner, Vector3(0, -ang, 0))
			_motes(accent)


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
