extends SkeletonModifier3D
## Foot planting after the animation (runs as a SkeletonModifier3D, so after the AnimationPlayer):
## each foot is ray-cast onto the ground, the pelvis drops so the lower foot can reach, and the
## legs are solved with the ozz-animation two-bone IK (scripts/anim/ozz_ik.gd). The clip's own
## foot lift (steps, the swing leg) is kept on top of the ground height. Optional head look-at
## with the ozz aim IK.

const OzzIK := preload("res://scripts/anim/ozz_ik.gd")

## [hip, knee, ankle-or-"", shin length if no ankle bone]
var legs: Array = []
var hips_bone := ""
var ankle_height := 0.1          # ankle above the sole
var max_drop := 0.45
var max_rise := 0.2
var body: CollisionObject3D        # excluded from the ray
var ik_weight := 1.0               # the owner fades this (0 in the air)
var forward_axis := Vector3(0, 0, 1)
var facing: Node3D                 # the node whose +Z is "forward" (knees point that way)
var knee_axis := Vector3(1, 0, 0)
# look-at
var head_bone := ""
var look_target: Node3D
var look_weight := 0.0
var head_forward := Vector3(0, 0, 1)
var head_up := Vector3(0, 1, 0)

var _pel := 0.0
var _foot_off := [0.0, 0.0]
var _look := 0.0
var _ids := []

func configure(skel_legs: Array, hips: String, ankle_h: float, owner_body: CollisionObject3D) -> void:
	legs = skel_legs
	hips_bone = hips
	ankle_height = ankle_h
	body = owner_body

func _ready() -> void:
	_ids.clear()

func _resolve(skel: Skeleton3D) -> bool:
	if _ids.size() == legs.size():
		return true
	_ids.clear()
	for l in legs:
		var a := skel.find_bone(l[0])
		var b := skel.find_bone(l[1])
		var c := skel.find_bone(l[2]) if l[2] != "" else -1
		if a < 0 or b < 0:
			return false
		_ids.append([a, b, c, float(l[3])])
	return true

func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null or not _resolve(skel):
		return
	var dt := get_process_delta_time()
	var sg := skel.global_transform
	var sg_inv := sg.affine_inverse()
	var space := skel.get_world_3d().direct_space_state
	var root_y := body.global_position.y if body else sg.origin.y
	var offs := []
	var ends := []
	for i in _ids.size():
		var ids: Array = _ids[i]
		var E := _end_tf(skel, ids)
		var fw := sg * E.origin
		ends.append(fw)
		var q := PhysicsRayQueryParameters3D.create(fw + Vector3.UP * 0.7, fw + Vector3.DOWN * 0.9)
		if body:
			q.exclude = [body.get_rid()]
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		var want := 0.0
		if not hit.is_empty():
			var lift := maxf(fw.y - (root_y + ankle_height), 0.0)     # the clip's own foot lift
			var target_y: float = hit.position.y + ankle_height + lift
			want = clampf(target_y - fw.y, -max_drop, max_rise + 0.25)
		_foot_off[i] = lerpf(_foot_off[i], want * ik_weight, 1.0 - exp(-18.0 * dt))
		offs.append(_foot_off[i])
	# pelvis: drop for the lower foot, rise a little if both feet would sink
	var want_pel := clampf(offs.min() if offs.size() > 0 else 0.0, -max_drop, max_rise)
	_pel = lerpf(_pel, want_pel, 1.0 - exp(-10.0 * dt))
	var hb := skel.find_bone(hips_bone)
	if hb >= 0 and absf(_pel) > 0.0005:
		var parent := skel.get_bone_parent(hb)
		var pg := skel.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
		var delta_skel := sg_inv.basis * Vector3(0, _pel, 0)
		skel.set_bone_pose_position(hb, skel.get_bone_pose_position(hb) + pg.basis.inverse() * delta_skel)
	# legs
	var face_n: Node3D = facing if facing else body
	var fwd_skel := sg_inv.basis * (face_n.global_transform.basis * forward_axis if face_n else forward_axis)
	for i in _ids.size():
		var rest: float = float(offs[i]) - _pel
		if absf(rest) < 0.002 and absf(_pel) < 0.002:
			continue
		var ids: Array = _ids[i]
		var S := skel.get_bone_global_pose(ids[0])
		var M := skel.get_bone_global_pose(ids[1])
		var E := _end_tf(skel, ids)
		var target := E.origin + sg_inv.basis * Vector3(0, rest, 0)
		var r := OzzIK.two_bone(S, M, E, target, fwd_skel, knee_axis, 0.97, 0.0, ik_weight)
		skel.set_bone_pose_rotation(ids[0], skel.get_bone_pose_rotation(ids[0]) * (r[0] as Quaternion))
		skel.set_bone_pose_rotation(ids[1], skel.get_bone_pose_rotation(ids[1]) * (r[1] as Quaternion))
	# head look-at
	_look = lerpf(_look, look_weight if look_target else 0.0, 1.0 - exp(-4.0 * dt))
	if head_bone != "" and _look > 0.01 and look_target:
		var hd := skel.find_bone(head_bone)
		if hd >= 0:
			var H := skel.get_bone_global_pose(hd)
			var t := sg_inv * (look_target.global_position + Vector3.UP * 1.55)
			var pole := sg_inv.basis * Vector3.UP
			var qa := OzzIK.aim(H, t, head_forward, head_up, pole, _look * 0.75)
			skel.set_bone_pose_rotation(hd, skel.get_bone_pose_rotation(hd) * qa)

func _end_tf(skel: Skeleton3D, ids: Array) -> Transform3D:
	if ids[2] >= 0:
		return skel.get_bone_global_pose(ids[2])
	var M := skel.get_bone_global_pose(ids[1])
	return M * Transform3D(Basis(), Vector3(0, -float(ids[3]), 0))
