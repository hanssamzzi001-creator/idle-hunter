class_name FxKit
extends RefCounted
## Small, cheap battle effects drawn with camera-facing quads and flat floor
## quads (no particle systems: they cost a lot on phones in the web build).
## Textures are made once at start from code, so nothing is downloaded.
##  - blood splat on the floor: dark, irregular, with a spray of drops on
##    the side the bullet went, soaking in (darker) as it dries,
##  - hit spray: a red mist puff and a few drops thrown out of the body,
##  - muzzle flash: a four-point star facing the camera, a new turn and size
##    each shot, with a thin grey smoke puff after it.

const SPLAT_N := 128
const SPLATS := 4

static var _splats: Array[ImageTexture] = []
static var _star: ImageTexture
static var _puff: ImageTexture
static var _drop: ImageTexture


static func _rng(seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return r


## Blood splat seen from above: a lumpy pool, a few satellite drops and
## streaks thrown along +x (turned to the shot direction when placed).
static func splat(i: int) -> ImageTexture:
	if _splats.is_empty():
		for k in SPLATS:
			_splats.append(_make_splat(k))
	return _splats[i % SPLATS]


static func _make_splat(k: int) -> ImageTexture:
	var n := SPLAT_N
	var r := _rng(7919 * (k + 1))
	var noise := FastNoiseLite.new()
	noise.seed = k * 31 + 5
	noise.frequency = 0.06
	var a := PackedFloat32Array()
	a.resize(n * n)
	var c := Vector2(n * 0.42, n * 0.5)
	var rad := n * 0.2
	# Main pool: a circle with a noisy edge.
	for y in n:
		for x in n:
			var p := Vector2(x, y)
			var d := p.distance_to(c) / rad + noise.get_noise_2d(x, y) * 0.55
			a[y * n + x] = clampf((1.0 - d) * 4.0, 0.0, 1.0)
	# Drops and streaks thrown forward (+x) and a few round about.
	for j in 26:
		var ang := r.randf_range(-0.7, 0.7) if j < 18 else r.randf() * TAU
		var dist := r.randf_range(rad * 0.9, n * 0.5)
		var at := c + Vector2.from_angle(ang) * dist
		var dr := r.randf_range(1.2, 4.2) * (1.0 - dist / (n * 0.6))
		var stretch := r.randf_range(1.0, 2.6) if j < 18 else 1.0
		var dir := Vector2.from_angle(ang)
		for y in range(maxi(0, int(at.y - dr * stretch - 2)), mini(n, int(at.y + dr * stretch + 3))):
			for x in range(maxi(0, int(at.x - dr * stretch - 2)), mini(n, int(at.x + dr * stretch + 3))):
				var q := Vector2(x, y) - at
				var along := q.dot(dir) / stretch
				var across := q.dot(dir.orthogonal())
				var dd := Vector2(along, across).length() / maxf(dr, 0.6)
				a[y * n + x] = maxf(a[y * n + x], clampf((1.0 - dd) * 3.0, 0.0, 1.0))
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var v := a[y * n + x]
			# Thicker blood is darker; thin edges are a lighter, redder film.
			var col := Color(0.42, 0.02, 0.03).lerp(Color(0.22, 0.0, 0.01), v)
			img.set_pixel(x, y, Color(col, v * 0.92))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Four-point muzzle star with a hot white core (additive).
static func star() -> ImageTexture:
	if _star == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5) / (n / 2.0)
				var l := p.length()
				var ax := minf(absf(p.x), absf(p.y))
				var rays := clampf(1.0 - ax * 7.0, 0.0, 1.0) * clampf(1.0 - l, 0.0, 1.0)
				var diag := clampf(1.0 - absf(absf(p.x) - absf(p.y)) * 9.0, 0.0, 1.0) * clampf(1.0 - l * 1.6, 0.0, 1.0) * 0.5
				var core := clampf(1.0 - l * 2.6, 0.0, 1.0)
				var v := clampf(maxf(rays, diag) + core, 0.0, 1.0)
				var col := Color(1.0, 0.55, 0.15).lerp(Color(1.0, 0.95, 0.8), clampf(core * 1.5 + rays * 0.3, 0.0, 1.0))
				img.set_pixel(x, y, Color(col.r * v, col.g * v, col.b * v, v))
		img.generate_mipmaps()
		_star = ImageTexture.create_from_image(img)
	return _star


## Soft round puff (smoke, blood mist).
static func puff() -> ImageTexture:
	if _puff == null:
		var n := 48
		var noise := FastNoiseLite.new()
		noise.frequency = 0.12
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var l := Vector2(x - n / 2.0, y - n / 2.0).length() / (n / 2.0)
				var v := clampf((1.0 - l) * 1.5 + noise.get_noise_2d(x, y) * 0.5 - 0.2, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, v * v))
		img.generate_mipmaps()
		_puff = ImageTexture.create_from_image(img)
	return _puff


## Small hard-edged drop (blood droplets in the air).
static func drop() -> ImageTexture:
	if _drop == null:
		var n := 16
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var l := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5).length() / (n / 2.0)
				img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - l) * 3.0, 0.0, 1.0)))
		_drop = ImageTexture.create_from_image(img)
	return _drop


## Camera-facing material. add = additive light (fire), else alpha.
static func billboard_mat(tex: Texture2D, col: Color, add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.albedo_color = col
	m.vertex_color_use_as_albedo = false
	m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Flat on the floor, lit by the room (so it sits in the scene's light).
static func floor_mat(tex: Texture2D, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	m.roughness = 0.35
	# The sun's wall shadow is a hard dark band along the walls; shadowed
	# blood went near-black there with the band's straight edges.
	m.disable_receive_shadows = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# A faint red glow of its own, only where the floor is dark (night,
	# flooded sewer): there the dark red read as dirt. In daylight the glow
	# made it look like fresh red paint.
	m.emission_enabled = glow
	m.emission_texture = tex
	m.emission = Color(0.55, 0.03, 0.03)
	m.emission_energy_multiplier = 0.45
	return m


static func quad(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	return q
