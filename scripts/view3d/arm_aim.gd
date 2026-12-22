class_name ArmAim
extends SkeletonModifier3D
## Puts both hands on the gun after the animation has posed the body:
## a two-bone reach for each arm (shoulder -> elbow -> hand) to a grip
## point on the gun, with the elbows bent down and out. The right hand
## takes the pistol grip, the left the fore grip. Fade with `influence`.

## Grip points on the gun (children of the gun node, so they follow it).
var right_grip: Node3D
var left_grip: Node3D
## The gun node (child of a BoneAttachment3D on chest_bone; the grips are
## its children). Grip targets are rebuilt from this frame's chest pose:
## the attachment only follows the bone after the modifiers ran, so its
## global transform is a frame late (hands slipped off when the body moved
## fast, as when kneeling down to fire).
var gun: Node3D
var chest_bone := "mixamorig_Spine2"
var debug := "posedebug" in OS.get_cmdline_user_args()
## Hand grip shape (tuned by eye on the hero rig).
const FINGER_ACROSS := 1.0
const FINGER_UP := -0.3
const CURL := 1.2
const CURL_AXIS := Vector3(1, 0, 0)
## [upper arm, forearm, hand, side (-1 left / +1 right of the body), grip]
var arms := [
	["mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_LeftHand", 1.0, "left"],
	["mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand", -1.0, "right"],
]


func _point_bone(skel: Skeleton3D, bone: int, child: int, target: Vector3) -> void:
	var g := skel.get_bone_global_pose(bone)
	var cur := skel.get_bone_global_pose(child).origin - g.origin
	var want := target - g.origin
	if cur.length() < 0.0001 or want.length() < 0.0001:
		return
	var q := Quaternion(cur.normalized(), want.normalized())
	var new_global := Basis(q) * g.basis
	var parent := skel.get_bone_parent(bone)
	var parent_basis := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	skel.set_bone_pose_rotation(bone, (parent_basis.inverse() * new_global).get_rotation_quaternion())


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null or right_grip == null or left_grip == null:
		return
	if not right_grip.is_inside_tree() or not left_grip.is_inside_tree():
		return
	var chest := skel.find_bone(chest_bone)
	if chest < 0:
		return
	var to_skel := skel.global_transform.affine_inverse()
	var chest_basis := skel.get_bone_global_pose(chest).basis.orthonormalized()
	for pass_i in 2:
		_solve(skel, to_skel, chest_basis, pass_i == 1)


func _solve(skel: Skeleton3D, to_skel: Transform3D, chest_basis: Basis, grip: bool) -> void:
	for chain in arms:
		var arm := skel.find_bone(chain[0])
		var fore := skel.find_bone(chain[1])
		var hand := skel.find_bone(chain[2])
		if arm < 0 or fore < 0 or hand < 0:
			continue
		var g: Node3D = right_grip if chain[4] == "right" else left_grip
		var gt := _grip_xform(skel, g, to_skel)
		var target: Vector3 = gt.origin
		var root := skel.get_bone_global_pose(arm).origin
		var a := root.distance_to(skel.get_bone_global_pose(fore).origin)
		var b := skel.get_bone_global_pose(fore).origin.distance_to(skel.get_bone_global_pose(hand).origin)
		if chain[4] == "left" and root.distance_to(target) > (a + b) * 0.98:
			# Out of the support arm's reach (aiming off to the right):
			# the hand slides back along the gun toward the right hand,
			# as a shooter's would, instead of floating in the air.
			var rt := _grip_xform(skel, right_grip, to_skel).origin
			for i in 12:
				var p := target.lerp(rt, (i + 1) / 16.0)
				target = p
				if root.distance_to(p) <= (a + b) * 0.98:
					break
		var to_t := target - root
		var d := clampf(to_t.length(), absf(a - b) + 0.001, a + b - 0.001)
		var dir := to_t.normalized()
		# Elbow bends down and out to its own side of the body.
		var pole: Vector3 = chest_basis * Vector3(float(chain[3]) * 0.6, -1.0, -0.2)
		pole = (pole - dir * pole.dot(dir)).normalized()
		var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
		var elbow := root + dir * (a * cos_a) + pole * (a * sqrt(1.0 - cos_a * cos_a))
		_point_bone(skel, arm, fore, elbow)
		_point_bone(skel, fore, hand, root + dir * d)
		if grip and debug:
			var got := skel.get_bone_global_pose(hand).origin
			if got.distance_to(target) > 0.05 * (a + b):
				print("ARMAIM %s miss %.3f reach %.3f/%.3f elbow_err %.3f" % [chain[4], got.distance_to(target) / (a + b), to_t.length() / (a + b), d / (a + b), skel.get_bone_global_pose(fore).origin.distance_to(elbow) / (a + b)])
		if grip:
			_grip_hand(skel, hand, chain, gt.basis)


## A grip's transform in skeleton space for this frame's pose.
func _grip_xform(skel: Skeleton3D, g: Node3D, to_skel: Transform3D) -> Transform3D:
	if gun != null and gun.get_parent() is BoneAttachment3D:
		var bone := skel.find_bone((gun.get_parent() as BoneAttachment3D).bone_name)
		if bone >= 0:
			return skel.get_bone_global_pose(bone) * gun.transform * g.transform
	return to_skel * g.global_transform


## Turns the hand so its fingers wrap across the gun (not along the
## forearm, palm open past the gun) and curls the fingers round it.
func _grip_hand(skel: Skeleton3D, hand: int, chain: Array, grip_basis: Basis) -> void:
	var side := String(chain[4])
	var pre := "mixamorig_LeftHand" if side == "left" else "mixamorig_RightHand"
	var mid := skel.find_bone(pre + "Middle1")
	if mid < 0:
		return
	var gb := grip_basis.orthonormalized()
	# Gun axes in skeleton space: x = gun's right, y = up, -z = barrel.
	var across := gb.x * (FINGER_ACROSS if side == "left" else -FINGER_ACROSS)
	var hp := skel.get_bone_global_pose(hand).origin
	_point_bone(skel, hand, mid, hp + (across + gb.y * FINGER_UP).normalized())
	for f in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
		for j in [1, 2, 3]:
			var b := skel.find_bone(pre + f + str(j))
			if b < 0:
				continue
			var amt := CURL * (0.5 if f == "Thumb" else 1.0)
			var r := skel.get_bone_pose_rotation(b)
			skel.set_bone_pose_rotation(b, r * Quaternion(CURL_AXIS, amt))
