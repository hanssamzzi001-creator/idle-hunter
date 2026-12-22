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
		_fit_hips()
		for clip_name in anim.get_animation_list():
			var a := anim.get_animation(clip_name)
			a.loop_mode = Animation.LOOP_LINEAR if clip_name in LOOPING else Animation.LOOP_NONE


## The survivor's clips came from Mixamo at another scale than its skin:
## the hips stood 2.05 high in "idle" against 0.95 in the model, so the
## whole body floated about 60 % of its height above the floor. Scale the
## hips' position keys to the skin (judged on "idle"; a set that already
## matches, like the zombies', is left alone). The clips are shared by every
## instance, so this runs once per clip.
func _fit_hips() -> void:
	var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null or not anim.has_animation("idle"):
		return
	var hips := skel.find_bone("mixamorig_Hips")
	if hips < 0:
		return
	var rest_y := skel.get_bone_rest(hips).origin.y
	var idle := anim.get_animation("idle")
	var key_y := 0.0
	for t in idle.get_track_count():
		if idle.track_get_type(t) == Animation.TYPE_POSITION_3D and str(idle.track_get_path(t)).ends_with("Hips"):
			key_y = (idle.track_get_key_value(t, 0) as Vector3).y
	if key_y <= 0.0:
		return
	var f := rest_y / key_y
	if f > 0.8 and f < 1.25:
		return
	for clip_name in anim.get_animation_list():
		var a := anim.get_animation(clip_name)
		if a.has_meta("hips_fit"):
			continue
		a.set_meta("hips_fit", f)
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with("Hips"):
				for k in a.track_get_key_count(t):
					a.track_set_key_value(t, k, (a.track_get_key_value(t, k) as Vector3) * f)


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
