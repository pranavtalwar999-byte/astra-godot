extends RefCounted
## Jolt ragdoll for the 13-bone characters (villagers, ghouls, the Vetala): one capsule per limb
## segment, cone-twist joints, built at runtime under the Skeleton3D's PhysicalBoneSimulator3D.
## start(): go limp (keep the hit impulse); recover(): blend back to the animation via `influence`.

## bone -> [child bone that ends the segment (or ""), radius, extra length]
const SEGMENTS := {
	"hips": ["", 0.15, 0.0], "spine": ["neck", 0.15, 0.0], "neck": ["", 0.11, 0.0],
	"lsh": ["lel", 0.055, 0.0], "lel": ["lha", 0.048, 0.0], "rsh": ["rel", 0.055, 0.0], "rel": ["rha", 0.048, 0.0],
	"lhp": ["lkn", 0.075, 0.0], "lkn": ["", 0.06, 0.0], "rhp": ["rkn", 0.075, 0.0], "rkn": ["", 0.06, 0.0],
}

static func build(skel: Skeleton3D, scale: float, layer := 1, mask := 1) -> PhysicalBoneSimulator3D:
	var sim := PhysicalBoneSimulator3D.new()
	sim.name = "Ragdoll"
	skel.add_child(sim)
	var bones: Array[PhysicalBone3D] = []
	for bname in SEGMENTS:
		var bi := skel.find_bone(bname)
		if bi < 0:
			continue
		var seg: Array = SEGMENTS[bname]
		var r: float = seg[1]
		var length := 0.4
		var up := false
		if seg[0] != "":
			var ci := skel.find_bone(seg[0])
			length = skel.get_bone_rest(ci).origin.length()
			up = skel.get_bone_rest(ci).origin.y > 0.0
		match bname:
			"hips": length = 0.22; up = true
			"neck": length = 0.26; up = true
			"lkn", "rkn": length = 0.46
		if bname in ["spine"]:
			up = true
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bname
		pb.bone_name = bname
		pb.collision_layer = layer
		pb.collision_mask = mask
		pb.mass = 4.0 if bname in ["hips", "spine"] else 1.5
		pb.linear_damp = 0.4
		pb.angular_damp = 2.0
		pb.friction = 0.9
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = r
		cap.height = maxf(length, r * 2.0 + 0.02)
		cs.shape = cap
		pb.add_child(cs)
		# the segment runs from the joint along the bone's -Y (limbs) or +Y (hips, spine, neck)
		var half := length * 0.5 * (1.0 if up else -1.0)
		pb.body_offset = Transform3D(Basis(), Vector3(0, -half, 0))
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_constraints/swing_span", 55.0 if not bname in ["lkn", "rkn", "lel", "rel"] else 10.0)
		pb.set("joint_constraints/twist_span", 25.0)
		if bname in ["lkn", "rkn", "lel", "rel"]:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
			pb.set("joint_constraints/angular_limit_enabled", true)
			pb.set("joint_constraints/angular_limit_upper", 0.0 if bname.ends_with("kn") else 140.0)
			pb.set("joint_constraints/angular_limit_lower", -140.0 if bname.ends_with("kn") else 0.0)
		sim.add_child(pb)
		bones.append(pb)
	for a in bones:
		for b in bones:
			if a != b:
				a.add_collision_exception_with(b)
	return sim

static func start(sim: PhysicalBoneSimulator3D, impulse: Vector3) -> void:
	sim.influence = 1.0
	sim.active = true
	sim.physical_bones_start_simulation()
	for c in sim.get_children():
		if c is PhysicalBone3D:
			var pb: PhysicalBone3D = c
			var k := 1.0 if pb.bone_name in ["spine", "hips"] else 0.5
			pb.apply_central_impulse(impulse * k)

## Where the pelvis ended up (to move the character body there before recovering).
static func hips_position(sim: PhysicalBoneSimulator3D) -> Vector3:
	var pb := sim.get_node_or_null("PB_hips") as PhysicalBone3D
	return pb.global_position if pb else Vector3.ZERO

static func stop(sim: PhysicalBoneSimulator3D) -> void:
	sim.physical_bones_stop_simulation()
	sim.influence = 0.0
