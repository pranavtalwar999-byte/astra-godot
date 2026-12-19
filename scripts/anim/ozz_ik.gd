extends RefCounted
## GDScript port of ozz-animation's IK jobs (github.com/guillaumeblanc/ozz-animation, MIT):
##   two_bone()  <- src/animation/runtime/ik_two_bone_job.cc  (IKTwoBoneJob)
##   aim()       <- src/animation/runtime/ik_aim_job.cc       (IKAimJob, without the offset)
## Same maths, scalar instead of SIMD. All transforms are in one common space (skeleton space);
## the returned quaternions are LOCAL corrections: new_local_rotation = local_rotation * correction.

## start/mid/end: model-space transforms of the three joints (hip, knee, ankle).
## mid_axis: the knee's bend axis in the mid joint's local space. pole: where the knee points.
## soften (0..1): how much of the chain length is reached before the leg eases into straight.
## Returns [start_correction, mid_correction, reached].
static func two_bone(S: Transform3D, M: Transform3D, E: Transform3D, target: Vector3, pole: Vector3,
		mid_axis: Vector3, soften := 0.97, twist := 0.0, weight := 1.0) -> Array:
	if weight <= 0.0:
		return [Quaternion(), Quaternion(), false]
	var inv_s := S.affine_inverse()
	var inv_m := M.affine_inverse()
	# --- IKConstantSetup
	var start_ms := inv_m * S.origin
	var end_ms := inv_m * E.origin
	var mid_ss := inv_s * M.origin
	var end_ss := inv_s * E.origin
	var start_mid_ms := -start_ms
	var mid_end_ms := end_ms
	var start_mid_ss := mid_ss
	var mid_end_ss := end_ss - mid_ss
	var start_end_ss := end_ss
	var sm2 := start_mid_ss.length_squared()
	var me2 := mid_end_ss.length_squared()
	var se2 := start_end_ss.length_squared()
	# --- SoftenTarget
	var st_orig := inv_s * target
	var st_orig2 := st_orig.length_squared()
	var l1 := sqrt(sm2)
	var l2 := sqrt(me2)
	var lt := sqrt(st_orig2)
	var diff := absf(l1 - l2)
	var chain := l1 + l2
	var da := chain * clampf(soften, 0.0, 1.0)
	var ds := chain - da
	var st := st_orig
	var st2 := st_orig2
	if lt > da and lt > 0.0 and ds > 0.0:
		var alpha := (lt - da) / ds
		var op := alpha + 3.0
		var ratio := 81.0 / (op * op * op * op)          # 3^4 / (alpha+3)^4
		var st_len := da + ds - ds * ratio
		st2 = st_len * st_len
		st = st_orig * (st_len / lt)
	var reached := (not (lt > da)) and lt > diff
	# --- ComputeMidJoint
	var sum2 := sm2 + me2
	var half_rlen := 0.5 / maxf(sqrt(sm2 * me2), 1e-9)
	var cos_corr := clampf((sum2 - st2) * half_rlen, -1.0, 1.0)
	var cos_init := clampf((sum2 - se2) * half_rlen, -1.0, 1.0)
	var axis := mid_axis.normalized()
	var corrected := acos(cos_corr)
	var bent_ref := start_mid_ms.cross(axis)
	var initial := acos(cos_init)
	if bent_ref.dot(mid_end_ms) < 0.0:
		initial = -initial
	var q_mid := Quaternion(axis, corrected - initial)
	# --- ComputeStartJoint
	var pole_ss := inv_s.basis * pole
	var mid_end_final := inv_s.basis * (M.basis * (q_mid * mid_end_ms))
	var start_end_final := start_mid_ss + mid_end_final
	var q_start := _from_vectors(start_end_final, st)
	if st2 > 0.0:
		var ref_n := st.cross(pole_ss)
		var mid_axis_ss := inv_s.basis * (M.basis * axis)
		var joint_n := q_start * mid_axis_ss
		if ref_n.length_squared() > 1e-12 and joint_n.length_squared() > 1e-12:
			var c := clampf(ref_n.normalized().dot(joint_n.normalized()), -1.0, 1.0)
			var rot_axis := st.normalized()
			var rot_axis_f := -rot_axis if joint_n.dot(pole_ss) < 0.0 else rot_axis
			var rotate_plane := Quaternion(rot_axis_f, acos(c))
			if twist != 0.0:
				q_start = Quaternion(rot_axis, twist) * rotate_plane * q_start
			else:
				q_start = rotate_plane * q_start
	# --- WeightOutput
	if q_start.w < 0.0:
		q_start = -q_start
	if q_mid.w < 0.0:
		q_mid = -q_mid
	if weight < 1.0:
		q_start = Quaternion().slerp(q_start, weight)
		q_mid = Quaternion().slerp(q_mid, weight)
	return [q_start.normalized(), q_mid.normalized(), reached]

## Rotation taking direction a onto b (ozz SimdQuaternion::FromVectors).
static func _from_vectors(a: Vector3, b: Vector3) -> Quaternion:
	if a.length_squared() < 1e-12 or b.length_squared() < 1e-12:
		return Quaternion()
	var an := a.normalized()
	var bn := b.normalized()
	var d := an.dot(bn)
	if d < -0.999999:
		var ortho := Vector3.RIGHT.cross(an)
		if ortho.length_squared() < 1e-6:
			ortho = Vector3.UP.cross(an)
		return Quaternion(ortho.normalized(), PI)
	var c := an.cross(bn)
	return Quaternion(c.x, c.y, c.z, 1.0 + d).normalized()

## IKAimJob (no offset): local correction that turns `forward` (joint-local) towards `target`,
## keeping `up` (joint-local) towards `pole`. J is the joint's model-space transform.
static func aim(J: Transform3D, target: Vector3, forward: Vector3, up: Vector3, pole: Vector3, weight := 1.0) -> Quaternion:
	var inv := J.affine_inverse()
	var t := inv * target
	if t.length_squared() < 1e-8:
		return Quaternion()
	var q := _from_vectors(forward, t)
	var pole_js := inv.basis * pole
	var ref_n := t.cross(pole_js)
	var up_r := q * up
	var joint_n := t.cross(up_r)
	if ref_n.length_squared() > 1e-10 and joint_n.length_squared() > 1e-10:
		var c := clampf(ref_n.normalized().dot(joint_n.normalized()), -1.0, 1.0)
		var ax := t.normalized()
		if joint_n.cross(ref_n).dot(t) < 0.0:
			ax = -ax
		q = Quaternion(ax, acos(c)) * q
	if q.w < 0.0:
		q = -q
	return Quaternion().slerp(q, clampf(weight, 0.0, 1.0)).normalized()
