extends Node3D
## The raja gopuram (your model, assets/models/temple/dravidian_raja_gopuram.glb) standing on the
## bluff at the north end of the village path. Its tunnel is the gate: behind it the ground drops
## to the big river, and a bridge will cross from here to the second temple on the north bank.

const MODEL := "res://assets/models/temple/dravidian_raja_gopuram.glb"
const SCALE := 1.25

func build(z: float) -> void:
	var g: Node3D = load(MODEL).instantiate()
	g.name = "RajaGopuram"
	g.scale = Vector3.ONE * SCALE
	g.position = Vector3(0, -0.05, z)
	add_child(g)
	# walk-through collision from the granite base and tunnel; the tiers above are out of reach
	for m in g.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if "Base" in m.name or "Tunnel" in m.name or "Reliefs" in m.name:
			m.create_trimesh_collision()
