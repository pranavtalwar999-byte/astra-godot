extends Node3D
## Across the big river: your stone bridge (god_of_war_temple_bridge.glb, three spans with piers
## going down to the river bed) runs from behind the raja gopuram to the north bank, where your
## temple complex (dravidian_temple_complex.glb) stands with its own gateway facing the bridge.
## A stepped temple tank sits under the complex's little bridge.

const BRIDGE := "res://assets/models/temple/god_of_war_temple_bridge.glb"
const COMPLEX := "res://assets/models/temple/dravidian_temple_complex.glb"
const BRIDGE_SCALE := 1.2
const SPAN := 24.2 * BRIDGE_SCALE      # abutment to abutment
const DECK := 2.25                       # deck height in the bridge model
const START_Z := -87.0                   # just behind the gopuram
const SPANS := 3
const DECK_Y := 0.3
const RIVER_BED := -12.5
const COMPLEX_SCALE := 1.4
const COMPLEX_FRONT := 25.53             # gateway front in the complex model (+z)
const TANK_CENTRE := Vector3(0, -0.9, -197.0)
const TANK_HALF := Vector2(12.0, 7.5)

func build(water_mat: Material) -> void:
	_bridge()
	_complex()
	_tank(water_mat)

func _bridge() -> void:
	# the stairs at each end come down to the model's base: put that on the ground (y 0) so the ends
	# meet the gopuram and the temple court instead of dipping into a trench
	var base_y := 0.0
	var pier_mat: StandardMaterial3D
	for i in SPANS:
		var b: Node3D = load(BRIDGE).instantiate()
		b.name = "BridgeSpan%d" % i
		b.scale = Vector3.ONE * BRIDGE_SCALE
		b.position = Vector3(0, base_y, START_Z - SPAN * (i + 0.5))
		add_child(b)
		for m in b.find_children("*", "MeshInstance3D", true, false):
			if "Basalt" in m.name:
				if pier_mat == null and m.mesh.get_surface_count() > 0:
					var src: Material = m.get_active_material(0)
					pier_mat = (src.duplicate() if src is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
					pier_mat.uv1_triplanar = true
					pier_mat.uv1_world_triplanar = true
					pier_mat.uv1_scale = Vector3(0.18, 0.18, 0.18)
				m.create_trimesh_collision()
			elif "Guardians" in m.name:
				m.create_trimesh_collision()
	# piers: the spans' feet carried down into the river (joints between spans, and mid-span)
	var body := StaticBody3D.new()
	add_child(body)
	for j in SPANS * 2 + 1:
		var z := START_Z - SPAN * 0.5 * j
		var joint := j % 2 == 0
		var depth := 7.0 if joint else 3.6
		if j == 0 or j == SPANS * 2:
			depth = 3.7
		var h := base_y - RIVER_BED
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(12.6, h, depth)
		mi.mesh = bm
		mi.material_override = pier_mat
		mi.position = Vector3(0, RIVER_BED + h * 0.5, z)
		add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bm.size
		cs.shape = sh
		cs.position = mi.position
		body.add_child(cs)

func _complex() -> void:
	var c: Node3D = load(COMPLEX).instantiate()
	c.name = "TempleComplex"
	c.scale = Vector3.ONE * COMPLEX_SCALE
	var end_z := START_Z - SPAN * SPANS
	c.position = Vector3(0, -0.02, end_z - 2.0 - COMPLEX_FRONT * COMPLEX_SCALE)
	add_child(c)
	for m in c.find_children("*", "MeshInstance3D", true, false):
		if "Basalt" in m.name or "Granite" in m.name:
			m.create_trimesh_collision()

func _tank(water_mat: Material) -> void:
	# a still quad (vertex colour 0 = no churn/foam in the water shader, UVs in metres)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := TANK_HALF.x + 0.3
	var hz := TANK_HALF.y + 0.3
	var P := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	for k in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = P[k]
		st.set_color(Color(0, 0, 0))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(p.x, p.z))
		st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.name = "TempleTank"
	mi.mesh = st.commit()
	mi.material_override = water_mat
	mi.position = TANK_CENTRE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
