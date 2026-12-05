class_name ArmAim
extends SkeletonModifier3D
## Points both arms straight at a spot in front of the chest after the
## animation has posed the body, so the two hands hold the rifle there
## whatever the base clip does. Fade it in and out with `influence`.

## Where the hands meet, in skeleton (model) units, relative to the chest
## bone, in the model's own frame (+Z is forward).
var grip_offset := Vector3(0, -10, 45)
var chest_bone := "mixamorig_Spine2"
var arms := [
	["mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_LeftHand"],
	["mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand"],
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
	if skel == null:
		return
	var chest := skel.find_bone(chest_bone)
	if chest < 0:
		return
	var target := skel.get_bone_global_pose(chest).origin + grip_offset
	for chain in arms:
		var arm := skel.find_bone(chain[0])
		var fore := skel.find_bone(chain[1])
		var hand := skel.find_bone(chain[2])
		if arm < 0 or fore < 0 or hand < 0:
			continue
		_point_bone(skel, arm, fore, target)
		_point_bone(skel, fore, hand, target)
