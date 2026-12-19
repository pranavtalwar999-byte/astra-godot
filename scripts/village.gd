extends Node3D
## Test village: red-earth ground, your Kerala and Chola houses along a street, props in front of them.

const HOUSES := {
	"kerala": "res://assets/models/houses/kerala_tharavadu.glb",
	"chola": "res://assets/models/houses/chola_house.glb",
}
const PROP_DIR := "res://assets/models/props/"

func _ready() -> void:
	_ground()
	# houses on both sides of the street, front door (+Z of the model) facing the street
	var i := 0
	for z in [-24.0, -8.0, 8.0, 24.0]:
		_house("kerala" if i % 2 == 0 else "chola", Vector3(-12.9, 0, z), PI / 2)
		_house("chola" if i % 2 == 0 else "kerala", Vector3(12.9, 0, z + 4.0), -PI / 2)
		i += 1
	# props in front of each house and along the street
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var kit := ["ceramic_pot", "planter_pot_clay", "brass_pot_01", "wicker_basket_01", "wooden_bucket_01", "wicker_basket_02"]
	for z in [-24.0, -8.0, 8.0, 24.0]:
		for side in [-1.0, 1.0]:
			var fx: float = side * 7.6
			var zz: float = z + (4.0 if side > 0 else 0.0)
			_prop(kit[rng.randi() % kit.size()], Vector3(fx, 0, zz - 2.7), rng.randf() * TAU)
			_prop(kit[rng.randi() % kit.size()], Vector3(fx, 0, zz + 2.8), rng.randf() * TAU)
			_prop("brass_diya_lantern", Vector3(fx, 0, zz - 1.45), 0.0)
			_prop("brass_diya_lantern", Vector3(fx, 0, zz + 1.45), 0.0)
	_prop("stone_fire_pit", Vector3(-3.0, 0, 16.0), 0.4, 1.0, true)
	_prop("tree_stump_01", Vector3(-4.4, 0, 17.3), 1.0, 0.55)
	_prop("tree_stump_01", Vector3(-1.6, 0, 14.6), 3.0, 0.55)
	_prop("wooden_stool_01", Vector3(4.0, 0, -2.0), 0.3)
	_prop("bananas", Vector3(4.0, 0.44, -2.0), 1.0)
	_prop("rock_moss_set_02", Vector3(20.0, -0.1, -10.0), 0.0, 1.2, true)
	_prop("shrub_03", Vector3(-17.5, 0, 0.0), 0.0, 1.3)
	_prop("fern_02", Vector3(-17.0, 0, 16.0), 0.0, 1.4)

func _ground() -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	col.shape = box
	col.position.y = -0.5
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/ground/red_mud_stones_a.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/ground/red_mud_stones_n.jpg")
	mat.roughness_texture = load("res://assets/textures/ground/red_mud_stones_r.jpg")
	mat.uv1_scale = Vector3(120, 120, 1)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)

func _house(kind: String, pos: Vector3, face: float) -> void:
	var h: Node3D = load(HOUSES[kind]).instantiate()
	h.position = pos
	h.rotation.y = face
	add_child(h)
	# a collision box around the house (footprint from the model's own bounds)
	var aabb := _bounds(h)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(aabb.size.x - 0.3, aabb.size.y, aabb.size.z - 0.3)
	col.shape = box
	col.position = aabb.get_center()
	body.add_child(col)
	h.add_child(body)

func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (n.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out

func _prop(id: String, pos: Vector3, ry := 0.0, s := 1.0, solid := false) -> void:
	var p: Node3D = load(PROP_DIR + id + ".glb").instantiate()
	p.position = pos
	p.rotation.y = ry
	p.scale = Vector3.ONE * s
	add_child(p)
	if solid:
		var aabb := _bounds(p)
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = aabb.size
		col.shape = box
		col.position = aabb.get_center()
		body.add_child(col)
		p.add_child(body)
