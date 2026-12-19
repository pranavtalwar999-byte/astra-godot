class_name Landscape
extends Node3D
## The valley around the village: rolling grass hills, a northern highland that ends in a cliff,
## a river that drops off that cliff as a waterfall and winds south past the village, and a ring
## of mountains. Heights and normals are baked by tools/bake_world.py (numpy) into assets/world/*.bin
## and only loaded here, so the mesh, collision, water and foliage agree and start-up stays fast.
## Detail terrain is 512 x 512 m at 1 m; a coarse ring carries the mountains out to the horizon.
## River path, water level and village box must match the bake script and terrain shader.

const SIZE := 512
const HALF := 256
const N := SIZE + 1
const CHUNK := 64
const RING_HALF := 1536.0
const RING_STEP := 16.0
const GATE_Z := -80.0        # the raja gopuram, on the bluff above the big river
const FAR_Z := -201.0        # the temple complex on the north bank (temple_site.gd)
const VILLAGE_FLAT := Vector2(34.0, 46.0)   # this box is kept dead flat at y = 0 (houses sit there)
const WORLD_DIR := "res://assets/world/"

var heights := PackedFloat32Array()
var conf_z := -128.0         # where the tributary joins the big river (from heights.bin)
var terrain_mat: ShaderMaterial
var normals := PackedVector3Array()
var ring_n := 0
var ring_h := PackedFloat32Array()

## Draw the valley floor with the Terrain3D extension when it is installed (our chunk meshes
## otherwise). Collision stays our HeightMapShape3D either way.
const USE_TERRAIN3D := true

## Build everything. Call once, before anything that needs height_at().
func build() -> void:
	var t0 := Time.get_ticks_msec()
	_load_baked()
	var t1 := Time.get_ticks_msec()
	blog("baked loaded")
	_make_material()
	blog("material")
	var t3d_done := false
	if USE_TERRAIN3D:
		var tw := preload("res://scripts/world/terrain3d_world.gd").new()
		tw.name = "Terrain3DWorld"
		add_child(tw)
		t3d_done = tw.build(heights, N)
		blog("terrain3d " + str(t3d_done))
	if not t3d_done:
		_build_chunks()
		blog("chunks")
	_build_skirt()
	blog("skirt")
	_build_ring()
	blog("ring")
	_build_collision()
	blog("collision")
	print("landscape: heights %d ms, meshes %d ms, confluence z %.1f" % [t1 - t0, Time.get_ticks_msec() - t1, conf_z])

# ---------------------------------------------------------------- boot log (timings, flushed per line)

static var _log: FileAccess
static func blog(msg: String) -> void:
	if _log == null:
		_log = FileAccess.open("res://addons/godot_mcp/cache/boot_log.txt", FileAccess.WRITE)
	if _log:
		_log.store_line("%d %s" % [Time.get_ticks_msec(), msg])
		_log.flush()

# ---------------------------------------------------------------- shape of the land

static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _sd_box(x: float, z: float, b: Vector2) -> float:
	var dx := absf(x) - b.x
	var dz := absf(z) - b.y
	return Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length() + minf(maxf(dx, dz), 0.0)

static func river_x(z: float) -> float:
	return 62.0 + 14.0 * sin(z * 0.021 + 0.6) + 6.0 * sin(z * 0.057 + 1.3)

static func river_hw(z: float) -> float:
	return 6.0 + 1.5 * sin(z * 0.031 + 0.4)

## The big river: flows east -> west across the valley north of the village, well below it.
static func big_z(x: float) -> float:
	return -135.0 + 10.0 * sin(x * 0.012 + 0.5) + 5.0 * sin(x * 0.031 + 2.0)

static func big_hw(x: float) -> float:
	return 30.0 + 4.0 * sin(x * 0.02 + 1.0)

static func wl_big(x: float) -> float:
	return -7.0 + 0.001 * x

## Tributary (the river past the village) level: rises gently to the south.
func water_level(z: float) -> float:
	return wl_big(river_x(conf_z)) + (z - conf_z) * 0.022

# ---------------------------------------------------------------- queries

## Ground height anywhere on the detail map (bilinear on the 1 m grid).
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, SIZE - 0.001)
	var fz := clampf(z + HALF, 0.0, SIZE - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := heights[j * N + i]
	var b := heights[j * N + i + 1]
	var c := heights[(j + 1) * N + i]
	var e := heights[(j + 1) * N + i + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, e, tx), tz)

func normal_at(x: float, z: float) -> Vector3:
	return Vector3(height_at(x - 1.0, z) - height_at(x + 1.0, z), 2.0, height_at(x, z - 1.0) - height_at(x, z + 1.0)).normalized()

func in_village(x: float, z: float, margin := 0.0) -> bool:
	return _sd_box(x, z, Vector2(30.0, 42.0)) < margin

# ---------------------------------------------------------------- build

func _load_baked() -> void:
	var f := FileAccess.open(WORLD_DIR + "heights.bin", FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "ASTH" or f.get_32() != N:
		push_error("assets/world/heights.bin missing or stale: run tools/bake_world.py")
		return
	conf_z = f.get_float()
	heights = f.get_buffer(N * N * 4).to_float32_array()
	var nf := f.get_buffer(N * N * 12).to_float32_array()
	normals.resize(N * N)
	for k in N * N:
		normals[k] = Vector3(nf[k * 3], nf[k * 3 + 1], nf[k * 3 + 2])
	var r := FileAccess.open(WORLD_DIR + "ring.bin", FileAccess.READ)
	r.get_buffer(4)
	ring_n = r.get_32()
	r.get_float()
	r.get_float()
	ring_h = r.get_buffer(ring_n * ring_n * 4).to_float32_array()

func _make_material() -> void:
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/terrain.gdshader")
	var T := "res://assets/textures/terrain/"
	# meadow ground = red earth with grass patches (bank_*); grass_a/n (the streaky lawn) is no longer used
	terrain_mat.set_shader_parameter("grass_a", load(T + "bank_a.jpg"))
	terrain_mat.set_shader_parameter("grass_n", load(T + "bank_n.jpg"))
	terrain_mat.set_shader_parameter("bank_a", load(T + "bank_a.jpg"))
	terrain_mat.set_shader_parameter("bank_n", load(T + "bank_n.jpg"))
	terrain_mat.set_shader_parameter("rock_a", load(T + "rock_a.jpg"))
	terrain_mat.set_shader_parameter("rock_n", load(T + "rock_n.jpg"))
	terrain_mat.set_shader_parameter("dirt_a", load("res://assets/textures/ground/red_mud_stones_a.jpg"))
	terrain_mat.set_shader_parameter("dirt_n", load("res://assets/textures/ground/red_mud_stones_n.jpg"))
	terrain_mat.set_shader_parameter("noise_tex", load("res://assets/textures/wind_noise.png"))
	# village floor: packed-earth yards and flagstone lanes, painted by tools/bake_world.py
	terrain_mat.set_shader_parameter("vmask", load(WORLD_DIR + "village_mask.png"))
	var vj = JSON.parse_string(FileAccess.get_file_as_string(WORLD_DIR + "village.json"))
	if vj is Dictionary:
		var r: Dictionary = vj["mask"]
		terrain_mat.set_shader_parameter("vmask_rect", Vector4(r["x0"], r["z0"], r["w"], r["h"]))
	terrain_mat.set_shader_parameter("flag_a", load("res://assets/textures/ground/flagstone_a.jpg"))
	terrain_mat.set_shader_parameter("flag_n", load("res://assets/textures/ground/flagstone_n.jpg"))
	terrain_mat.set_shader_parameter("conf_z", conf_z)
	terrain_mat.set_shader_parameter("conf_wl", wl_big(river_x(conf_z)))

func _grid_normal(i: int, j: int) -> Vector3:
	var l := heights[j * N + maxi(i - 1, 0)]
	var r := heights[j * N + mini(i + 1, SIZE)]
	var d := heights[maxi(j - 1, 0) * N + i]
	var u := heights[mini(j + 1, SIZE) * N + i]
	return Vector3(l - r, 2.0, d - u).normalized()

func _build_chunks() -> void:
	var C := CHUNK
	var idx := PackedInt32Array()
	for j in C:
		for i in C:
			var a := j * (C + 1) + i
			idx.append_array([a, a + 1, a + C + 1, a + 1, a + C + 2, a + C + 1])
	for cj in SIZE / C:
		for ci in SIZE / C:
			var v := PackedVector3Array()
			var nr := PackedVector3Array()
			v.resize((C + 1) * (C + 1))
			nr.resize((C + 1) * (C + 1))
			var k := 0
			for j in C + 1:
				var gj := cj * C + j
				for i in C + 1:
					var gi := ci * C + i
					v[k] = Vector3(gi - HALF, heights[gj * N + gi], gj - HALF)
					nr[k] = normals[gj * N + gi]
					k += 1
			_add_mesh(v, nr, idx, "Chunk_%d_%d" % [ci, cj], true)

## Thin vertical strips under the edge of the detail map, so the coarse ring never shows a crack.
func _build_skirt() -> void:
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var idx := PackedInt32Array()
	var edges := [[Vector2i(0, 0), Vector2i(1, 0)], [Vector2i(SIZE, 0), Vector2i(0, 1)], [Vector2i(SIZE, SIZE), Vector2i(-1, 0)], [Vector2i(0, SIZE), Vector2i(0, -1)]]
	for e in edges:
		var p: Vector2i = e[0]
		var step: Vector2i = e[1]
		for s in SIZE + 1:
			var g := p + step * s
			var y := heights[g.y * N + g.x]
			var base := v.size()
			v.append(Vector3(g.x - HALF, y, g.y - HALF))
			v.append(Vector3(g.x - HALF, y - 8.0, g.y - HALF))
			nr.append(Vector3.UP)
			nr.append(Vector3.UP)
			if s > 0:
				idx.append_array([base - 2, base, base - 1, base, base + 1, base - 1])
				idx.append_array([base - 2, base - 1, base, base, base - 1, base + 1])   # both faces
	_add_mesh(v, nr, idx, "Skirt", false)

func _build_ring() -> void:
	var n := ring_n
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	v.resize(n * n)
	nr.resize(n * n)
	var hs := ring_h
	for j in n:
		for i in n:
			v[j * n + i] = Vector3(-RING_HALF + i * RING_STEP, hs[j * n + i], -RING_HALF + j * RING_STEP)
	for j in n:
		for i in n:
			var l := hs[j * n + maxi(i - 1, 0)]
			var r := hs[j * n + mini(i + 1, n - 1)]
			var d := hs[maxi(j - 1, 0) * n + i]
			var u := hs[mini(j + 1, n - 1) * n + i]
			nr[j * n + i] = Vector3(l - r, 2.0 * RING_STEP, d - u).normalized()
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var x0 := -RING_HALF + i * RING_STEP
			var z0 := -RING_HALF + j * RING_STEP
			# skip cells covered by the detail map
			if x0 >= -HALF and x0 + RING_STEP <= HALF and z0 >= -HALF and z0 + RING_STEP <= HALF:
				continue
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var mi := _add_mesh(v, nr, idx, "Ring", true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _add_mesh(v: PackedVector3Array, nr: PackedVector3Array, idx: PackedInt32Array, nm: String, shadows: bool) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_INDEX] = idx
	# automatic LODs (meshoptimizer) so far chunks and their shadows cost little
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, terrain_mat)
	im.generate_lods(25.0, 60.0, [])
	var m := im.get_mesh()
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	var col := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = N
	hm.map_depth = N
	hm.map_data = heights
	col.shape = hm
	body.add_child(col)
	# invisible walls just inside the edge of the detail map
	for p in [[Vector3(1, 0, 0), -250.0], [Vector3(-1, 0, 0), -250.0], [Vector3(0, 0, 1), -250.0], [Vector3(0, 0, -1), -250.0]]:
		var wc := CollisionShape3D.new()
		var wb := WorldBoundaryShape3D.new()
		wb.plane = Plane(p[0], p[1])
		wc.shape = wb
		body.add_child(wc)
	add_child(body)
