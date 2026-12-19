extends Node3D
## Bakes a navigation mesh over the village (Recast, through Godot's NavigationServer) from the
## static colliders - terrain, houses, the plaza platform, the well - then spawns villagers at the
## baked npc_spots and lets them wander.

const KINDS := [
	["res://assets/characters/villagers/villm.glb", "res://assets/characters/villagers/villm"],
	["res://assets/characters/villagers/villf.glb", "res://assets/characters/villagers/villf"],
]
const SAGE := ["res://assets/characters/villagers/sage.glb", "res://assets/characters/villagers/sage"]
const TINTS := [Color(1, 1, 1), Color(0.92, 0.86, 0.8), Color(1.0, 0.92, 0.85), Color(0.86, 0.9, 0.95), Color(0.95, 0.85, 0.9)]
const COUNT := 14

func _ready() -> void:
	add_to_group("villagers")

var region: NavigationRegion3D
var people: Array[Node] = []

func setup(layout: Dictionary, _houses: Array) -> void:
	var spots: Array = []
	for p in layout["npc_spots"]:
		spots.append(Vector3(p[0], p[1], p[2]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var Villager := preload("res://scripts/npc/villager.gd")
	var doors := doors_from(layout)
	var men_jobs := ["sweep", "fire", "pound", "wander", "sweep", "wander"]
	var women_jobs := ["water", "pound", "water", "wander", "water", "wander"]
	for i in COUNT:
		var v: CharacterBody3D = Villager.new()
		v.name = "Villager%d" % i
		add_child(v)
		var k: Array = SAGE if i == 0 else KINDS[i % 2]
		var s := rng.randf_range(0.94, 1.04) if k != SAGE else 1.0
		var d: Dictionary = doors[i % doors.size()]
		var job: String = "fire" if k == SAGE else (women_jobs[(i / 2) % women_jobs.size()] if i % 2 == 1 else men_jobs[(i / 2) % men_jobs.size()])
		var side: Vector3 = (d["out_dir"] as Vector3).cross(Vector3.UP) * 2.6
		var spot: Vector3 = d["out"] + side + d["out_dir"] * 1.5
		if job == "pound":
			_mortar(spot + d["out_dir"] * 0.55)
		v.setup(k[0], k[1], TINTS[rng.randi() % TINTS.size()], s, spots, 1000 + i,
			{"job": job, "door": d["in"], "out": d["out"], "spot": spot})
		var at: Vector3 = spots[(i * 7) % spots.size()]
		v.global_position = at + Vector3(rng.randf_range(-1.5, 1.5), 0.3, rng.randf_range(-1.5, 1.5))
		v.rotation.y = rng.randf() * TAU
		people.append(v)
	_bake_nav.call_deferred()

## Each house's door: the point between its two door lanterns; "in" a step inside, "out" a step out.
static func doors_from(layout: Dictionary) -> Array:
	var out := []
	var houses: Array = layout["houses"]
	var lan: Array = layout["lanterns"]
	for i in houses.size():
		if 2 * i + 1 >= lan.size():
			break
		var a := Vector3(lan[2 * i][0], 0.0, lan[2 * i][2])
		var b := Vector3(lan[2 * i + 1][0], 0.0, lan[2 * i + 1][2])
		var mid := (a + b) * 0.5
		var c := Vector3(houses[i]["x"], 0.0, houses[i]["z"])
		var dir := (mid - c)
		dir.y = 0
		dir = dir.normalized()
		out.append({"mid": mid, "in": mid - dir * 1.2, "out": mid + dir * 1.4, "out_dir": dir, "house": i})
	return out

func _mortar(at: Vector3) -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.45, 0.43, 0.4)
	stone.roughness = 0.95
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.22
	c.bottom_radius = 0.17
	c.height = 0.38
	mi.mesh = c
	mi.material_override = stone
	mi.position = at + Vector3(0, 0.19, 0)
	add_child(mi)

func _bake_nav() -> void:
	await get_tree().physics_frame
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.4
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 35.0
	nm.region_min_size = 4.0
	nm.filter_baking_aabb = AABB(Vector3(-85, -4, -82), Vector3(170, 14, 160))
	region = NavigationRegion3D.new()
	region.name = "VillageNav"
	add_child(region)
	region.navigation_mesh = nm
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, get_parent())
	var t1 := Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data_async(nm, src, func():
		region.navigation_mesh = nm
		print("village navmesh: parse %d ms, bake %d ms, %d polys" % [t1 - t0, Time.get_ticks_msec() - t1, nm.get_polygon_count()])
		await get_tree().create_timer(0.5).timeout
		for p in people:
			p.nav_ready = true)

func alarm(at: Vector3) -> void:
	for p in people:
		p.alarm(at)
