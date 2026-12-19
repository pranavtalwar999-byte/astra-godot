extends Node3D
## Test village: your Kerala and Chola houses along a street, props in front of them, set in a valley
## with hills, a river and a waterfall (scripts/world/landscape.gd, water.gd, flora.gd).

const HOUSES := {
	"kerala": "res://assets/models/houses/kerala_tharavadu.glb",
	"chola": "res://assets/models/houses/chola_house.glb",
}
const PROP_DIR := "res://assets/models/props/"

var land: Landscape

func _ready() -> void:
	_world()
	# houses on both sides of the street, front door (+Z of the model) facing the street
	var i := 0
	for z in [-24.0, -8.0, 8.0, 24.0]:
		_house("kerala" if i % 2 == 0 else "chola", Vector3(-15.5, 0, z), PI / 2)
		_house("chola" if i % 2 == 0 else "kerala", Vector3(15.5, 0, z + 4.0), -PI / 2)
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
	_prop("shrub_03", Vector3(-17.5, 0, 0.0), 0.0, 1.3)
	_prop("fern_02", Vector3(-17.0, 0, 16.0), 0.0, 1.4)
	Landscape.blog("village props done")
	_place_relics()

func _world() -> void:
	land = Landscape.new()
	land.name = "Landscape"
	add_child(land)
	Landscape.blog("world start")
	land.build()
	var water := preload("res://scripts/world/water.gd").new()
	water.name = "Water"
	add_child(water)
	water.setup(land)
	Landscape.blog("water")
	var flora := preload("res://scripts/world/flora.gd").new()
	flora.name = "Flora"
	add_child(flora)
	flora.setup(land)
	# the raja gopuram gate on the bluff above the big river (scripts/world/temple.gd, the
	# procedural temple from the browser build, is kept but no longer placed)
	var gate := preload("res://scripts/world/gate.gd").new()
	gate.name = "Gate"
	add_child(gate)
	gate.build(Landscape.GATE_Z)
	Landscape.blog("gate")
	# the bridge over the big river and the temple complex on the far bank
	var site := preload("res://scripts/world/temple_site.gd").new()
	site.name = "TempleSite"
	add_child(site)
	site.build(water.water_mat)
	Landscape.blog("temple site")
	# see further down the valley: thinner haze, longer shadows
	var env: Environment = $WorldEnvironment.environment
	preload("res://scripts/world/sky.gd").apply(env, $Sun)
	env.fog_density = 0.0007
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.6
	# spare camera for screenshots / photo spots (make_current() + look_at_from_position() it from tools)
	var shot := Camera3D.new()
	shot.name = "ShotCam"
	shot.fov = 60.0
	add_child(shot)
	var sun: DirectionalLight3D = $Sun
	sun.directional_shadow_max_distance = 110.0

const HOUSE_SCALE := 1.35          # bigger than life so Veer and the camera fit through doors and rooms

func _house(kind: String, pos: Vector3, face: float) -> void:
	var h: Node3D = load(HOUSES[kind]).instantiate()
	h.position = pos
	h.rotation.y = face
	h.scale = Vector3.ONE * HOUSE_SCALE
	add_child(h)
	# real collision from the walls, floors, steps and pillars (the thousands of tiny roof tiles are skipped)
	for m in h.find_children("*", "MeshInstance3D", true, false):
		if "Tile" in m.name or "tile" in m.name:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the roof deck under them casts the shadow
			continue
		m.create_trimesh_collision()
	_houses.append(h)

var _houses: Array[Node3D] = []

## Two relics on the floor inside each house, found by casting down through the middle of the house.
func _place_relics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var n := 0
	for h in _houses:
		var b := _bounds(h)
		for off in [Vector3(-0.18, 0, -0.12), Vector3(0.2, 0, 0.1)]:
			var local := b.get_center() + Vector3(b.size.x * off.x, 0, b.size.z * off.z)
			var top := h.global_transform * Vector3(local.x, b.position.y + b.size.y * 0.55, local.z)
			var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 12.0)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var r := preload("res://scripts/collectible.gd").new()
			r.item_id = "relic"
			r.item_name = "Relic"
			r.position = hit.position + Vector3(0, 0.25, 0)
			add_child(r)
			n += 1
	print("relics placed: ", n)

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
