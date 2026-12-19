extends Node3D
## The village: houses scattered round a plaza with a big shade tree (layout baked by
## tools/bake_world.py into assets/world/village.json), packed-earth yards and dirt lanes lined with bushes,
## furniture in every house, one treasure chest, breakable pots/baskets/crates, lanterns at the
## doors and villagers, all set in the valley (scripts/world/*.gd).

const HOUSES := {
	"kerala": "res://assets/models/houses/kerala_tharavadu.glb",
	"chola": "res://assets/models/houses/chola_house.glb",
}
const PROP_DIR := "res://assets/models/props/"
const Furniture := preload("res://scripts/props/furniture.gd")
const Breakable := preload("res://scripts/props/breakable.gd")
const Chest := preload("res://scripts/props/chest.gd")

var land: Landscape
var flora: Node3D
var layout := {}
var _houses: Array[Node3D] = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 7
	_world()
	layout = JSON.parse_string(FileAccess.get_file_as_string(Landscape.WORLD_DIR + "village.json"))
	for h in layout["houses"]:
		_house(h["kind"], Vector3(h["x"], 0.0, h["z"]), h["yaw"], h["scale"])
	for l in layout["lanterns"]:
		_diya_row(Vector3(l[0], l[1], l[2]))
	_door_mantras()
	for l in layout.get("lamps", []):
		_lamp_post(Vector3(l[0], l[1], l[2]))
	_bushes(layout.get("bushes", []))
	for b in layout["breakables"]:
		_breakable(b[0], Vector3(b[1], b[2], b[3]), b[4])
	_plaza()
	Landscape.blog("village props done")
	await _interiors()
	var npcs := preload("res://scripts/npc/villagers.gd").new()
	npcs.name = "Villagers"
	add_child(npcs)
	npcs.setup(layout, _houses)
	Landscape.blog("villagers")
	var lair := preload("res://scripts/enemies/vetala_lair.gd").new()
	lair.name = "VetalaLair"
	add_child(lair)
	lair.spawn()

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
	flora = preload("res://scripts/world/flora.gd").new()
	flora.name = "Flora"
	add_child(flora)
	flora.setup(land)
	# the raja gopuram gate on the bluff above the big river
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
	_temple_lights.call_deferred()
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
	var day := preload("res://scripts/world/day_cycle.gd").new()
	day.name = "DayCycle"
	add_child(day)
	day.setup(env, sun)

# ---------------------------------------------------------------- houses and props

func _house(kind: String, pos: Vector3, face: float, s: float) -> void:
	var h: Node3D = load(HOUSES[kind]).instantiate()
	h.position = pos
	h.rotation.y = face
	h.scale = Vector3.ONE * s
	add_child(h)
	# real collision from the walls, floors, steps and pillars (the thousands of tiny roof tiles are skipped)
	for m in h.find_children("*", "MeshInstance3D", true, false):
		if "Tile" in m.name or "tile" in m.name:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the roof deck under them casts the shadow
			continue
		m.create_trimesh_collision()
	_houses.append(h)

func _prop(id: String, pos: Vector3, ry := 0.0, s := 1.0, solid := false) -> Node3D:
	var p: Node3D = load(PROP_DIR + id + ".glb").instantiate()
	p.position = pos
	p.rotation.y = ry
	p.scale = Vector3.ONE * s
	add_child(p)
	if solid:
		_solid(p)
	return p

func _solid(n: Node3D) -> void:
	var aabb := _bounds(n)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = aabb.size
	col.shape = box
	col.position = aabb.get_center()
	body.add_child(col)
	n.add_child(body)

func _breakable(kind: String, pos: Vector3, ry: float) -> void:
	var b: StaticBody3D = Breakable.new()
	b.position = pos
	b.rotation.y = ry
	add_child(b)
	var model: Node3D = Furniture.crate() if kind == "crate" else load(PROP_DIR + kind + ".glb").instantiate()
	if kind in ["ceramic_pot", "planter_pot_clay"]:
		model.scale = Vector3.ONE * rng.randf_range(1.1, 1.6)
	b.setup(model, kind)
	b.broken.connect(_on_broken)

func _on_broken(at: Vector3) -> void:
	# now and then a coin rolls out of what you smashed
	if rng.randf() < 0.35:
		var c := preload("res://scripts/collectible.gd").new()
		c.item_id = "coin"
		c.item_name = "Gold coin"
		c.glow = Color(1.0, 0.82, 0.3)
		c.position = Vector3(at.x, maxf(at.y - 0.25, 0.05), at.z)
		add_child(c)

## A warm flame light that the day cycle turns on at dusk.
func _lamp_light(at: Vector3, energy: float, rng_m: float, flame_ball := false) -> OmniLight3D:
	var li := OmniLight3D.new()
	li.light_color = Color(1.0, 0.68, 0.32)
	li.omni_range = rng_m
	li.omni_attenuation = 1.4
	li.shadow_enabled = false
	li.distance_fade_enabled = true
	li.distance_fade_begin = 45.0
	li.distance_fade_length = 15.0
	li.set_meta("base", energy)
	li.set_meta("ph", rng.randf() * TAU)
	li.add_to_group("night_lamp")
	li.position = at
	add_child(li)
	if not flame_ball:
		return li
	var flame := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.09
	flame.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.75, 0.35)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.6, 0.2)
	fm.emission_energy_multiplier = 6.0
	flame.material_override = fm
	flame.position = at + Vector3(0, -0.1, 0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.add_to_group("lamp_flame")
	add_child(flame)
	return li

## A clay diya: a small terracotta bowl of oil with a teardrop flame (lit at dusk by the day cycle).
var _clay: StandardMaterial3D
var _flame_mat: StandardMaterial3D
func _diya(at: Vector3, s := 1.0) -> void:
	if _clay == null:
		_clay = StandardMaterial3D.new()
		_clay.albedo_color = Color(0.6, 0.29, 0.16)
		_clay.roughness = 0.8
		_flame_mat = StandardMaterial3D.new()
		_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_mat.albedo_color = Color(1.0, 0.78, 0.38)
		_flame_mat.emission_enabled = true
		_flame_mat.emission = Color(1.0, 0.55, 0.15)
		_flame_mat.emission_energy_multiplier = 7.0
	var bowl := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.06 * s
	c.bottom_radius = 0.035 * s
	c.height = 0.035 * s
	c.radial_segments = 12
	bowl.mesh = c
	bowl.material_override = _clay
	bowl.position = at + Vector3(0, 0.0175 * s, 0)
	add_child(bowl)
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.014 * s
	fm.height = 0.06 * s
	fm.radial_segments = 8
	fm.rings = 4
	flame.mesh = fm
	flame.material_override = _flame_mat
	flame.position = at + Vector3(0.025 * s, 0.065 * s, 0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.add_to_group("lamp_flame")
	add_child(flame)

## Three diyas on the ground beside a door, with one warm light for the group.
func _diya_row(at: Vector3) -> void:
	for k in 3:
		_diya(at + Vector3((k - 1) * 0.22, 0.0, rng.randf_range(-0.05, 0.05)))
	_lamp_light(at + Vector3(0, 0.35, 0), 1.2, 6.0, false)

## A protective mantra written on the ground before each door, glowing at night. Ghouls can't
## step past it (scripts/enemies/enemy.gd checks the "mantra_ward" group), so villagers hide inside.
const MANTRAS := ["ॐ नमः शिवाय", "ॐ दुं दुर्गायै नमः", "ॐ नमो नारायणाय", "ॐ हं हनुमते नमः"]
func _door_mantras() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Kohinoor Devanagari", "Devanagari Sangam MN", "Devanagari MT", "Noto Sans Devanagari", "Mangal"])
	var doors: Array = preload("res://scripts/npc/villagers.gd").doors_from(layout)
	for i in doors.size():
		var d: Dictionary = doors[i]
		var at: Vector3 = d["mid"] + d["out_dir"] * 1.9 + Vector3(0, 0.03, 0)
		var lab := Label3D.new()
		lab.text = MANTRAS[i % MANTRAS.size()]
		lab.font = font
		lab.font_size = 110
		lab.pixel_size = 0.0032
		lab.outline_size = 18
		lab.outline_modulate = Color(0.35, 0.08, 0.02, 0.9)
		lab.modulate = Color(1.0, 0.75, 0.35)
		lab.shaded = false
		lab.double_sided = false
		lab.no_depth_test = false
		lab.alpha_cut = Label3D.ALPHA_CUT_DISABLED
		# lie flat, readable for someone walking up to the door
		var dir: Vector3 = d["out_dir"]
		lab.basis = Basis.looking_at(Vector3.DOWN, -dir)
		lab.position = at
		lab.add_to_group("mantra_label")
		add_child(lab)
		# a white rice-flour kolam ring around it
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 1.25
		t.outer_radius = 1.32
		t.rings = 48
		t.ring_segments = 4
		ring.mesh = t
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(0.95, 0.93, 0.85)
		rm.emission_enabled = true
		rm.emission = Color(1.0, 0.7, 0.3)
		rm.emission_energy_multiplier = 0.0
		ring.material_override = rm
		ring.scale = Vector3(1, 0.05, 0.7)
		ring.basis = Basis.looking_at(-dir, Vector3.UP).scaled(Vector3(1, 0.05, 0.7))
		ring.position = at
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_to_group("mantra_ring")
		add_child(ring)
		var ward := Node3D.new()
		ward.name = "MantraWard%d" % i
		ward.position = at
		ward.set_meta("radius", 2.4)
		ward.add_to_group("mantra_ward")
		add_child(ward)

## A deepa stambha: a short granite lamp pillar along the lanes, a brass diya on top.
var _post_mat: StandardMaterial3D
func _lamp_post(at: Vector3) -> void:
	if _post_mat == null:
		_post_mat = _stone()
		_post_mat.albedo_color = Color(0.72, 0.68, 0.62)
	var body := StaticBody3D.new()
	add_child(body)
	_cyl(0.26, 0.25, at, _post_mat, body)
	_cyl(0.13, 1.45, at + Vector3(0, 0.25, 0), _post_mat, body)
	_cyl(0.24, 0.08, at + Vector3(0, 1.7, 0), _post_mat, body)
	_diya(at + Vector3(0, 1.74, 0), 1.8)
	_lamp_light(at + Vector3(0, 2.1, 0), 2.2, 9.0, false)

## Bushes, ferns and mossy rocks along the dirt paths and in clumps: one MultiMesh per model part.
func _bushes(list: Array) -> void:
	var by_kind := {}
	for b in list:
		if not by_kind.has(b[0]):
			by_kind[b[0]] = []
		by_kind[b[0]].append(b)
	for kind in by_kind:
		var src: Node3D = load(PROP_DIR + kind + ".glb").instantiate()
		add_child(src)
		var items: Array = by_kind[kind]
		for m in src.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = m
			var rel: Transform3D = src.global_transform.affine_inverse() * mi.global_transform
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mi.mesh
			mm.instance_count = items.size()
			for i in items.size():
				var it: Array = items[i]
				var sc: float = it[5] * (1.6 if kind != "rock_moss_set_02" else 0.7)
				var t := Transform3D(Basis(Vector3.UP, it[4]).scaled(Vector3.ONE * sc), Vector3(it[1], it[2] - 0.05, it[3]))
				mm.set_instance_transform(i, t * rel)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.name = "Bushes_" + kind
			mmi.visibility_range_end = 140.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == "rock_moss_set_02" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
		src.queue_free()

## Night lights for the gopuram, the bridge and the temple complex, so they read in the dark:
## diyas along both edges of the bridge deck, lamps on the courtyard floors.
func _temple_lights() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var ray := func(x: float, z: float, top: float):
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, top - 40.0, z)))
		return null if h.is_empty() else h.position
	_lamp_light(Vector3(0, 3.0, Landscape.GATE_Z), 2.5, 12.0)          # inside the gopuram passage
	var k := 0
	var z := -89.0
	while z > -173.0:
		for sx in [-1.0, 1.0]:
			var p = ray.call(sx * 2.7, z, 5.0)
			if p != null:
				_diya(p, 1.6)
				if k % 2 == 0:
					var bl := _lamp_light(p + Vector3(0, 0.6, 0), 2.4, 11.0)
					bl.distance_fade_begin = 160.0
			k += 1
		z -= 7.0
	# the temple complex: lamps on the open floors (not on roofs), a grid over the court
	var n := 0
	for gx in range(-30, 31, 10):
		for gz in range(-180, -255, -10):
			var p = ray.call(float(gx), float(gz), 40.0)
			if p != null and p.y < 3.5 and n < 22:
				_diya(p, 2.0)
				var li := _lamp_light(p + Vector3(0, 1.2, 0), 3.0, 14.0)
				li.distance_fade_begin = 220.0          # the temple should read from across the river
				n += 1
	# warm uplights washing the temple towers, so the silhouette reads from the bridge
	for spot in [[Vector3(-9, 0.6, -186), Vector3(-3, 22, -214)], [Vector3(9, 0.6, -186), Vector3(3, 22, -214)],
			[Vector3(0, 0.6, -184), Vector3(0, 30, -230)], [Vector3(-14, 0.6, -205), Vector3(-6, 14, -222)],
			[Vector3(14, 0.6, -205), Vector3(6, 14, -222)]]:
		var sl := SpotLight3D.new()
		sl.light_color = Color(1.0, 0.66, 0.36)
		sl.spot_range = 55.0
		sl.spot_angle = 28.0
		sl.spot_attenuation = 0.6
		sl.shadow_enabled = false
		sl.set_meta("base", 7.0)
		sl.set_meta("ph", rng.randf() * TAU)
		sl.add_to_group("night_lamp")
		add_child(sl)
		sl.look_at_from_position(spot[0], spot[1], Vector3.UP)

func _stone() -> StandardMaterial3D:
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load("res://assets/textures/stone/granite_wall_a.jpg")
	stone.normal_enabled = true
	stone.normal_texture = load("res://assets/textures/stone/granite_wall_n.jpg")
	stone.uv1_triplanar = true
	stone.uv1_world_triplanar = true
	stone.uv1_scale = Vector3(0.5, 0.5, 0.5)
	stone.albedo_color = Color(0.95, 0.88, 0.78)
	return stone

func _cyl(r: float, h: float, at: Vector3, mat: Material, body: StaticBody3D) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r + 0.05
	c.height = h
	c.radial_segments = 28
	mi.mesh = c
	mi.material_override = mat
	mi.position = at + Vector3(0, h / 2.0, 0)
	add_child(mi)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = r
	cy.height = h
	cs.shape = cy
	cs.position = at + Vector3(0, h / 2.0, 0)
	body.add_child(cs)

func _bar(size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	add_child(mi)

## The plaza: a stone kattai (two-step platform) round a big shade tree, a well, a fire pit with stools.
func _plaza() -> void:
	var stone := _stone()
	var body := StaticBody3D.new()
	body.name = "PlazaStone"
	add_child(body)
	_cyl(4.6, 0.3, Vector3.ZERO, stone, body)
	_cyl(3.9, 0.6, Vector3.ZERO, stone, body)
	flora.big_tree(Vector3(0, 0.55, 0), 17.0)
	# well by the plaza's east edge
	var wp := Vector3(9.5, 0, 6.0)
	_cyl(1.1, 0.9, wp, stone, body)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.04, 0.05)
	_bar(Vector3(1.5, 0.02, 1.5), wp + Vector3(0, 0.9, 0), dark)
	var woodm := Furniture.wood()
	for sx in [-1.0, 1.0]:
		_bar(Vector3(0.12, 1.6, 0.12), wp + Vector3(sx * 1.05, 1.5, 0), woodm)
	_bar(Vector3(2.3, 0.12, 0.12), wp + Vector3(0, 2.25, 0), woodm)
	_prop("wooden_bucket_01", wp + Vector3(0.6, 0.9, 0.3), 0.3)
	# fire pit and stools on the south-west side
	_prop("stone_fire_pit", Vector3(-8.0, 0, 7.0), 0.4, 1.0, true)
	_prop("wooden_stool_01", Vector3(-9.6, 0, 8.4), 0.3)
	_prop("wooden_stool_01", Vector3(-6.4, 0, 8.6), 2.0)
	_prop("tree_stump_01", Vector3(-9.0, 0, 5.2), 1.0, 0.55)

# ---------------------------------------------------------------- inside the houses

## Room spots in house-local coordinates (before scale): [x, z, turn, what]
const ROOM_SPOTS := [
	[0.0, -3.05, 0.0, "shelf"], [-2.45, -1.6, PI / 2, "charpai"], [2.3, -2.95, 0.3, "sacks"],
	[0.2, -1.3, 0.0, "mat"], [1.9, -0.6, 0.0, "table"], [-2.4, 0.15, 0.6, "stool"],
	[2.45, -1.6, 0.0, "pots"], [-1.0, -2.9, 0.0, "elephant"], [1.0, 0.2, 0.0, "basket"],
]

func _interiors() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var chest_i: int = int(layout.get("chest_house", 0))
	var placed := 0
	for hi in _houses.size():
		var h := _houses[hi]
		var spots := ROOM_SPOTS.duplicate()
		spots.shuffle()
		var n := rng.randi_range(4, 6)
		if hi == chest_i:
			spots.insert(0, [2.35, -2.9, -0.2, "chest"])
			n += 1
		for k in mini(n, spots.size()):
			var sp: Array = spots[k]
			var at = _floor(space, h, sp[0], sp[1])
			if at == null:
				continue
			var node := _furniture(sp[3])
			if node == null:
				continue
			node.position = at
			node.rotation.y = h.rotation.y + float(sp[2])
			placed += 1
		# a relic in every house, on the floor in the middle of the room
		var rp = _floor(space, h, -0.6, -1.9)
		if rp != null:
			var r := preload("res://scripts/collectible.gd").new()
			r.item_id = "relic"
			r.item_name = "Relic"
			r.position = rp + Vector3(0, 0.25, 0)
			add_child(r)
	print("furniture placed: ", placed, ", chest in house ", chest_i)
	_cull_small_things()

## Furniture, pots, lamps and other small props: drawn only within 55 m and without sun shadows
## (they sit indoors or in house shade anyway). Cuts hundreds of draw calls.
func _cull_small_things() -> void:
	var skip := ["Landscape", "Water", "Flora", "Gate", "TempleSite", "Villagers", "VetalaLair", "Player", "PlazaStone"]
	for c in get_children():
		if not (c is Node3D) or c.name in skip or (c as Node3D) in _houses:
			continue
		var list: Array = c.find_children("*", "GeometryInstance3D", true, false)
		if c is GeometryInstance3D:
			list.append(c)
		for g in list:
			var gi := g as GeometryInstance3D
			if gi is MultiMeshInstance3D:
				continue
			if gi.visibility_range_end == 0.0:
				gi.visibility_range_end = 55.0
				gi.visibility_range_end_margin = 5.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Floor point under house-local (x, z): ray down from just under the ceiling.
func _floor(space: PhysicsDirectSpaceState3D, h: Node3D, x: float, z: float):
	var top := h.global_transform * Vector3(x, 2.2, z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 3.5))
	if hit.is_empty():
		return null
	return hit.position

func _furniture(what: String) -> Node3D:
	var n: Node3D
	match what:
		"shelf": n = Furniture.shelf()
		"charpai": n = Furniture.charpai()
		"sacks": n = Furniture.sacks()
		"mat": n = Furniture.mat(rng)
		"table":
			n = Furniture.low_table()
			var pot: Node3D = load(PROP_DIR + ["brass_pot_01", "brass_vase_03", "wooden_bowl_01"][rng.randi() % 3] + ".glb").instantiate()
			pot.position.y = 0.36
			n.add_child(pot)
		"stool": n = load(PROP_DIR + "wooden_stool_01.glb").instantiate()
		"pots":
			n = Node3D.new()
			for i in 2:
				var p: Node3D = load(PROP_DIR + ["ceramic_pot", "brass_pot_02", "planter_pot_clay"][rng.randi() % 3] + ".glb").instantiate()
				p.position = Vector3(0, 0, -0.3 + i * 0.6)
				n.add_child(p)
		"elephant": n = load(PROP_DIR + "carved_wooden_elephant.glb").instantiate()
		"basket":
			n = load(PROP_DIR + "wicker_basket_01.glb").instantiate()
			var f: Node3D = load(PROP_DIR + "bananas.glb").instantiate()
			f.position.y = 0.15
			n.add_child(f)
		"chest":
			var c: StaticBody3D = Chest.new()
			c.name = "TreasureChest"
			add_child(c)
			c.build()
			return c
	if n == null:
		return null
	add_child(n)
	if what in ["charpai", "table", "shelf", "sacks"]:
		_solid(n)
	return n

func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (n.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out
