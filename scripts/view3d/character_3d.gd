class_name Character3D
extends Node3D
## A skinned Mixamo character (packed by tools/convert_mixamo.gd) with
## smooth cross-fades between its clips. Scaled so it stands a given
## height in meters, whatever units the source model used.

## Clips that repeat; everything else plays once and holds the last frame.
const LOOPING := ["idle", "shoot", "crouch", "cwalk", "walk", "run", "crawl", "attack", "bite"]

var anim: AnimationPlayer
var model: Node3D
var model_scale := 1.0
## Standing height in meters.
var height := 1.0
var current := ""
var _meshes: Array[MeshInstance3D] = []
var _overlay: StandardMaterial3D


func _init(scene: PackedScene, height_m: float) -> void:
	height = height_m
	model = scene.instantiate() as Node3D
	add_child(model)
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var top := 0.0
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		_meshes.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var box := mi.get_aabb()
		top = maxf(top, box.end.y)
	model_scale = height_m / maxf(top, 0.01)
	model.scale = Vector3.ONE * model_scale
	if anim:
		for clip_name in anim.get_animation_list():
			var a := anim.get_animation(clip_name)
			a.loop_mode = Animation.LOOP_LINEAR if clip_name in LOOPING else Animation.LOOP_NONE


func play(clip: String, blend := 0.25, speed := 1.0) -> void:
	if anim == null:
		return
	anim.speed_scale = speed
	if clip == current:
		return
	current = clip
	anim.play(clip, blend)


## Restart a one-shot clip even if it is already the current one.
func replay(clip: String, blend := 0.1, speed := 1.0) -> void:
	current = ""
	play(clip, blend, speed)


## Multiplies every surface colour (boss variants).
func tint(color: Color) -> void:
	for mi in _meshes:
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as BaseMaterial3D
			m.albedo_color = src.albedo_color * color
			mi.set_surface_override_material(s, m)


## One material for every surface (zombie silhouettes).
func override_material(m: Material) -> void:
	for mi in _meshes:
		mi.material_override = m


## White flash on hit; amount 0..1.
func set_flash(amount: float) -> void:
	if _overlay == null:
		if amount <= 0.0:
			return
		_overlay = StandardMaterial3D.new()
		_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for mi in _meshes:
			mi.material_overlay = _overlay
	_overlay.albedo_color = Color(1, 1, 1, clampf(amount, 0.0, 1.0) * 0.45)


func bone_attachment(bone: String) -> BoneAttachment3D:
	var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null or skel.find_bone(bone) < 0:
		return null
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skel.add_child(ba)
	return ba
