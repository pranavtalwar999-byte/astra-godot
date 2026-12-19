extends Node3D
## Grass, trees and palms over the valley, all moving in one wind; drifting leaves and pollen
## around the camera, and the sound of the wind. Everything is instanced (MultiMesh), apart from
## the plaza's big shade tree (see big_tree()).

var land: Landscape
var rng := RandomNumberGenerator.new()
var grass_mat: ShaderMaterial
var wind_mats: Array[ShaderMaterial] = []
var wind := Vector4(0.9, -0.43, 0.6, 0.0)
var _t := 0.0
var _leaves: GPUParticles3D
var _motes: GPUParticles3D
var _wind_snd: AudioStreamPlayer
var _player: Node3D

# sprite rects of the grass atlas in 512 px space (x0, y0, x1, y1) and card heights (m)
const RECTS := [[20, 80, 160, 152], [178, 14, 242, 160], [268, 14, 346, 122], [350, 52, 486, 128], [20, 200, 102, 282], [142, 202, 236, 282], [272, 182, 366, 282], [398, 162, 482, 282], [18, 342, 92, 506], [118, 318, 202, 506], [212, 348, 302, 506], [352, 336, 442, 506]]
const HEIGHTS := [0.32, 0.6, 0.45, 0.3, 0.36, 0.34, 0.42, 0.5, 0.62, 0.7, 0.62, 0.66]

func setup(l: Landscape) -> void:
	land = l
	rng.seed = 2026
	var wn: Texture2D = load("res://assets/textures/wind_noise.png")
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/grass.gdshader")
	grass_mat.set_shader_parameter("atlas", load("res://assets/textures/foliage/grass_atlas.png"))
	grass_mat.set_shader_parameter("wind_noise", wn)
	grass_mat.set_shader_parameter("card_h", 0.85)
	wind_mats.append(grass_mat)
	Landscape.blog("flora start")
	_grass()
	Landscape.blog("grass")
	_trees()
	Landscape.blog("trees")
	_particles()
	_sound()
	Landscape.blog("flora done")

# ---------------------------------------------------------------- grass

func _card(st: SurfaceTool, k: int, at: Vector3, yaw: float, hs: float) -> void:
	var r: Array = RECTS[k]
	var h: float = HEIGHTS[k] * hs
	var w: float = h * float(r[2] - r[0]) / float(r[3] - r[1])
	var u0 := float(r[0]) / 512.0
	var u1 := float(r[2]) / 512.0
	var vt := float(r[1]) / 512.0
	var vb := float(r[3]) / 512.0
	for q in 2:
		var a := yaw + q * PI * 0.5
		var dx := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var p0 := at - dx
		var p1 := at + dx
		var p2 := at + dx + Vector3(0, h, 0)
		var p3 := at - dx + Vector3(0, h, 0)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(u0, vb)); st.add_vertex(p0)
		st.set_uv(Vector2(u1, vb)); st.add_vertex(p1)
		st.set_uv(Vector2(u1, vt)); st.add_vertex(p2)
		st.set_uv(Vector2(u0, vb)); st.add_vertex(p0)
		st.set_uv(Vector2(u1, vt)); st.add_vertex(p2)
		st.set_uv(Vector2(u0, vt)); st.add_vertex(p3)

func _clump_mesh(seed: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var k := 0 if r.randf() < 0.1 else r.randi_range(1, 11)
		var a := r.randf() * TAU
		var o := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.0, 0.32)
		_card(st, k, o, r.randf() * TAU, r.randf_range(0.85, 1.3))
	st.index()
	return st.commit()

## Grass placement is baked (tools/bake_world.py): each batch is a ready MultiMesh buffer.
func _grass() -> void:
	var clumps: Array[ArrayMesh] = []
	for s in 4:
		clumps.append(_clump_mesh(100 + s))
	var f := FileAccess.open(Landscape.WORLD_DIR + "grass.bin", FileAccess.READ)
	f.get_buffer(4)
	var batches := f.get_32()
	var total := 0
	for b in batches:
		var variant := f.get_32()
		var count := f.get_32()
		var centre := Vector3(f.get_float(), f.get_float(), f.get_float())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = clumps[variant & 3]
		mm.instance_count = count
		mm.buffer = f.get_buffer(count * 16 * 4).to_float32_array()
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = grass_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 80.0
		mi.visibility_range_end_margin = 8.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mi.position = centre
		add_child(mi)
		total += count
	print("grass clumps: ", total)

# ---------------------------------------------------------------- trees

func _tube(st: SurfaceTool, pts: Array, r0: float, r1: float, sides: int, h_norm: float) -> void:
	# pts: Array[Vector3] along the limb; radius tapers r0 -> r1
	var rings := []
	var vlen := 0.0
	for i in pts.size():
		var p: Vector3 = pts[i]
		var t := float(i) / (pts.size() - 1)
		var dir: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(dir).normalized()
		var r := lerpf(r0, r1, t)
		if i > 0:
			vlen += p.distance_to(pts[i - 1])
		var ring := []
		for s in sides + 1:
			var a := float(s) / sides * TAU
			var n := side * cos(a) + up * sin(a)
			ring.append([p + n * r, n, Vector2(float(s) / sides, vlen / (TAU * maxf(r0, 0.05)) * 0.5)])
		rings.append(ring)
	for i in rings.size() - 1:
		for s in sides:
			var q := [rings[i][s], rings[i][s + 1], rings[i + 1][s + 1], rings[i + 1][s]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[k][1])
				st.set_uv(q[k][2])
				st.add_vertex(q[k][0])

func _limb(from: Vector3, to: Vector3, bend: Vector3, segs: int) -> Array:
	var pts := []
	for i in segs + 1:
		var t := float(i) / segs
		pts.append(from.lerp(to, t) + bend * sin(t * PI))
	return pts

func _leaf_card(st: SurfaceTool, c: Vector3, size: float, basis: Basis, shade: float, reach: float) -> void:
	var a := basis.x * size * 0.5
	var b := basis.y * size * 0.5
	var col := Color(shade, shade * rng.randf_range(0.95, 1.05), shade * rng.randf_range(0.8, 0.95), reach)
	var P := [c - a - b, c + a - b, c + a + b, c - a + b]
	var U := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var nrm := (c - Vector3(0, c.y * 0.6, 0)).normalized()   # rounded canopy lighting
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		st.set_normal(nrm)
		st.set_uv(U[k])
		st.add_vertex(P[k])

func _broadleaf_mesh(seed: int, H: float) -> ArrayMesh:
	rng.seed = seed
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
	var top := Vector3(0, H * 0.55, 0) + lean
	var trunk_r := H * 0.035
	_tube(bark, _limb(Vector3(0, -0.3, 0), top, lean * 0.3, 6), trunk_r * 1.25, trunk_r * 0.75, 8, H)
	var crowns := [top + Vector3(0, H * 0.28, 0)]
	var nb := rng.randi_range(4, 6)
	for b in nb:
		var a := float(b) / nb * TAU + rng.randf_range(-0.4, 0.4)
		var start := Vector3(0, H * rng.randf_range(0.38, 0.55), 0) + lean * 0.8
		var out := Vector3(cos(a), 0, sin(a)) * H * rng.randf_range(0.22, 0.34)
		var end := start + out + Vector3(0, H * rng.randf_range(0.18, 0.32), 0)
		_tube(bark, _limb(start, end, Vector3(0, H * 0.05, 0), 4), trunk_r * 0.55, trunk_r * 0.2, 6, H)
		crowns.append(end)
	_tube(bark, _limb(top, crowns[0], Vector3.ZERO, 3), trunk_r * 0.7, trunk_r * 0.25, 6, H)
	for c in crowns:
		var R := H * rng.randf_range(0.17, 0.24)
		for i in 26:
			var u := rng.randf() * TAU
			var v := acos(rng.randf_range(-0.5, 1.0))
			var rr := pow(rng.randf(), 0.4)
			var off := Vector3(cos(u) * sin(v), cos(v) * 0.75, sin(u) * sin(v)) * R * rr
			var p: Vector3 = c + off
			var bs := Basis.from_euler(Vector3(rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(-1.2, 1.2)))
			var shade := 0.55 + 0.45 * (cos(v) * 0.5 + 0.5) * (0.6 + 0.4 * rr)
			var reach := clampf(Vector2(p.x, p.z).length() / (H * 0.5) + 0.3, 0.0, 1.0)
			_leaf_card(leaves, p, H * rng.randf_range(0.17, 0.24), bs, shade, reach)
	bark.generate_tangents()
	var m := bark.commit()
	leaves.commit(m)
	return m

func _palm_mesh(seed: int, H: float) -> ArrayMesh:
	rng.seed = seed
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fr := SurfaceTool.new()
	fr.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean := Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(-1.6, 1.6))
	var pts := []
	for i in 11:
		var t := float(i) / 10.0
		pts.append(Vector3(0, H * t - 0.3 * (1.0 - t), 0) + lean * t * t)
	_tube(bark, pts, 0.24, 0.15, 9, H)
	var crown: Vector3 = pts[10]
	var nf := 12
	for f in nf:
		var a := float(f) / nf * TAU + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var L := rng.randf_range(3.4, 4.4)
		var lift := rng.randf_range(0.1, 0.9)
		var prev := []
		for s in 9:
			var t := float(s) / 8.0
			var p := crown + dir * L * t + Vector3(0, lift * t * L * 0.5 - t * t * L * 0.75, 0)
			var wdt := 0.55 * sin(PI * (0.1 + t * 0.9)) + 0.08
			var twist := side.rotated(dir, 0.35 * t)
			var cur := [p - twist * wdt, p + twist * wdt, t]
			if s > 0:
				var q := [prev[0], prev[1], cur[1], cur[0]]
				var uv := [Vector2(0, prev[2]), Vector2(1, prev[2]), Vector2(1, t), Vector2(0, t)]
				for k in [0, 1, 2, 0, 2, 3]:
					var uvk: Vector2 = uv[k]
					var reach := clampf(0.3 + uvk.y, 0.0, 1.0)
					var sh := 0.7 + 0.3 * uvk.y
					fr.set_color(Color(sh, sh, sh * 0.9, reach))
					fr.set_normal(Vector3.UP)
					fr.set_uv(uv[k])
					fr.add_vertex(q[k])
			prev = cur
	bark.generate_tangents()
	var m := bark.commit()
	fr.commit(m)
	return m

## Banana plant: a soft pseudo-stem with a crown of long paddle leaves (folded along the midrib,
## arching out and drooping, the oldest ones low and brown), like the groves behind Kerala houses.
func _banana_mesh(seed: int, H: float) -> ArrayMesh:
	rng.seed = seed
	var stem := SurfaceTool.new()
	stem.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lv := SurfaceTool.new()
	lv.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
	var pts := []
	for i in 7:
		var t := float(i) / 6.0
		pts.append(Vector3(0, H * t - 0.2 * (1.0 - t), 0) + lean * t * t)
	_tube(stem, pts, 0.17, 0.1, 9, H)
	var crown: Vector3 = pts[6]
	var nl := rng.randi_range(8, 11)
	for l in nl:
		var age := float(l) / (nl - 1)            # 0 = young (upright), 1 = old (drooping)
		var a := l * 2.4 + rng.randf_range(-0.3, 0.3)   # golden-angle spiral
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var L := rng.randf_range(1.9, 2.5) * (1.0 - age * 0.15)
		var elev := lerpf(1.25, -0.15, age) + rng.randf_range(-0.15, 0.15)
		var droop := lerpf(0.35, 1.6, age)
		var base := crown + Vector3(0, -age * 0.45, 0) + dir * 0.12
		var dry := age > 0.85 and rng.randf() < 0.6
		var tint := Color(0.62, 0.5, 0.3) if dry else Color(rng.randf_range(0.9, 1.05), rng.randf_range(0.95, 1.08), rng.randf_range(0.85, 1.0))
		# petiole: a short bare stalk before the blade
		var stalk := base + (dir * cos(elev) + Vector3.UP * sin(elev)) * 0.45
		_tube(stem, [base, base.lerp(stalk, 0.5), stalk], 0.035, 0.025, 4, H)
		var prev := []
		const SEG := 10
		for s in SEG + 1:
			var t := float(s) / SEG
			var e := elev - droop * t * t
			var p := stalk + (dir * cos(elev) * L * t) + Vector3(0, (sin(elev) * L * t) - droop * L * 0.35 * t * t, 0)
			var wdt := 0.3 * sin(PI * (0.06 + t * 0.92)) + 0.03
			var fold := 0.08 * (1.0 - t * 0.5)        # V-fold along the midrib
			var twist := side.rotated(dir, rng.randf_range(-0.08, 0.08) + 0.25 * t * (1.0 if l % 2 == 0 else -1.0))
			var row := [p - twist * wdt - Vector3(0, fold, 0), p, p + twist * wdt - Vector3(0, fold, 0), t]
			if s > 0:
				for half in 2:
					var q := [prev[half], prev[half + 1], row[half + 1], row[half]]
					var u0 := 0.0 if half == 0 else 0.5
					var u1 := 0.5 if half == 0 else 1.0
					var uv := [Vector2(u0, prev[3]), Vector2(u1, prev[3]), Vector2(u1, t), Vector2(u0, t)]
					for k in [0, 1, 2, 0, 2, 3]:
						var uvk: Vector2 = uv[k]
						var sh := 0.75 + 0.25 * uvk.y
						lv.set_color(Color(tint.r * sh, tint.g * sh, tint.b * sh, clampf(0.25 + uvk.y, 0.0, 1.0)))
						lv.set_normal(Vector3.UP)
						lv.set_uv(uvk)
						lv.add_vertex(q[k])
			prev = row
	stem.generate_tangents()
	var m := stem.commit()
	lv.commit(m)
	return m

func _tree_mats(leaf_tex: String, H: float, bark_tint: Color, flutter: float) -> Array:
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/foliage_bark.gdshader")
	bm.set_shader_parameter("bark_a", load("res://assets/textures/foliage/bark_a.jpg"))
	bm.set_shader_parameter("bark_n", load("res://assets/textures/foliage/bark_n.jpg"))
	bm.set_shader_parameter("tree_h", H)
	bm.set_shader_parameter("tint", bark_tint)
	bm.set_shader_parameter("wind_noise", load("res://assets/textures/wind_noise.png"))
	var lm := ShaderMaterial.new()
	lm.shader = load("res://shaders/foliage_leaf.gdshader")
	lm.set_shader_parameter("leaf_tex", load(leaf_tex))
	lm.set_shader_parameter("tree_h", H)
	lm.set_shader_parameter("flutter_amt", flutter)
	lm.set_shader_parameter("wind_noise", load("res://assets/textures/wind_noise.png"))
	wind_mats.append(bm)
	wind_mats.append(lm)
	return [bm, lm]

func _trees() -> void:
	var kinds := []
	for i in 3:
		var H: float = [9.0, 11.5, 13.5][i]
		var m := _broadleaf_mesh(500 + i, H)
		Landscape.blog("broadleaf %d" % i)
		var mats := _tree_mats("res://assets/textures/foliage/leaf_cluster.png", H, Color(0.85, 0.8, 0.75), 0.1)
		m.surface_set_material(0, mats[0])
		m.surface_set_material(1, mats[1])
		kinds.append(m)
	for i in 2:
		var H: float = [8.0, 10.5][i]
		var m := _palm_mesh(700 + i, H)
		Landscape.blog("palm %d" % i)
		var mats := _tree_mats("res://assets/textures/foliage/palm_frond.png", H, Color(0.95, 0.9, 0.8), 0.07)
		m.surface_set_material(0, mats[0])
		m.surface_set_material(1, mats[1])
		kinds.append(m)
	for i in 2:
		var H: float = [2.8, 3.5][i]
		var m := _banana_mesh(900 + i, H)
		var mats := _tree_mats("res://assets/textures/foliage/banana_leaf.png", H + 2.0, Color(0.62, 0.72, 0.42), 0.09)
		m.surface_set_material(0, mats[0])
		m.surface_set_material(1, mats[1])
		kinds.append(m)
	var f := FileAccess.open(Landscape.WORLD_DIR + "trees.bin", FileAccess.READ)
	f.get_buffer(4)
	var ncell := f.get_32()
	var n := 0
	for c in ncell:
		var k := f.get_32()
		var count := f.get_32()
		var centre := Vector3(f.get_float(), f.get_float(), f.get_float())
		var data := f.get_buffer(count * 12 * 4).to_float32_array()
		if count == 0 or k >= kinds.size():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[k]
		mm.instance_count = count
		mm.buffer = data
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = centre
		# trees and palms cast shadows; the small banana plants skip it (a lot of draw calls for little)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k < 5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 420.0      # beyond this the haze has them anyway
		add_child(mi)
		n += count
	# trunk colliders: one static body, a cylinder per tree
	var body := StaticBody3D.new()
	body.name = "TreeTrunks"
	add_child(body)
	var nc := f.get_32()
	var cd := f.get_buffer(nc * 4 * 4).to_float32_array()
	for i in nc:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = cd[i * 4 + 3]
		cyl.height = 4.0
		cs.shape = cyl
		cs.position = Vector3(cd[i * 4], cd[i * 4 + 1], cd[i * 4 + 2])
		body.add_child(cs)
	print("trees: ", n)

# ---------------------------------------------------------------- wind in the air

func _particles() -> void:
	_leaves = _air(40, 9.0, Vector3(26, 7, 26), 0.16, "res://assets/textures/foliage/leaf_single.png", false)
	_motes = _air(260, 7.0, Vector3(20, 5, 20), 0.035, "res://assets/textures/foliage/mist.png", true)
	add_child(_leaves)
	add_child(_motes)

func _air(amount: int, life: float, box: Vector3, size: float, tex: String, glow: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 40, 120))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = Vector3(wind.x, 0.05, wind.y)
	pm.spread = 20.0
	pm.initial_velocity_min = 1.5 if glow else 3.0
	pm.initial_velocity_max = 3.0 if glow else 5.5
	pm.gravity = Vector3(0, -0.05 if glow else -0.5, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2 if glow else 2.0
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.2
	pm.angular_velocity_min = -220.0
	pm.angular_velocity_max = 220.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.15, Color(1, 1, 1, 1))
	g.add_point(0.8, Color(1, 1, 1, 1))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size * (1.0 if glow else 1.6))
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if not glow else BaseMaterial3D.TRANSPARENCY_ALPHA
	m.alpha_scissor_threshold = 0.4
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(1.0, 0.85, 0.55, 0.55)
	else:
		m.albedo_color = Color(0.85, 0.75, 0.5)
	q.material = m
	p.draw_pass_1 = q
	return p

func _sound() -> void:
	_wind_snd = AudioStreamPlayer.new()
	var s: AudioStreamOggVorbis = load("res://assets/audio/ambience/wind.ogg")
	s.loop = true
	_wind_snd.stream = s
	_wind_snd.volume_db = -20.0
	_wind_snd.autoplay = true
	add_child(_wind_snd)

func _process(dt: float) -> void:
	_t += dt
	# slow swells with quicker gusts on top, direction wandering ±15°
	var strength := 0.55 + 0.25 * sin(_t * 0.11) + 0.18 * sin(_t * 0.37 + 1.3) + 0.08 * sin(_t * 1.1)
	strength = clampf(strength, 0.15, 1.2)
	var ang := -0.45 + 0.26 * sin(_t * 0.05)
	wind = Vector4(cos(ang), sin(ang), strength, 0.0)
	for m in wind_mats:
		m.set_shader_parameter("wind", wind)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player:
		grass_mat.set_shader_parameter("player_pos", _player.global_position)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var c := cam.global_position
		var up := c + Vector3(-wind.x, 0, -wind.y) * 8.0   # emit upwind so things blow past you
		_leaves.global_position = up
		_motes.global_position = up + Vector3(0, -1.0, 0)
		var height_boost := clampf((c.y - 5.0) / 40.0, 0.0, 1.0)
		_wind_snd.volume_db = lerpf(-30.0, -12.0, clampf(strength * 0.8 + height_boost * 0.4, 0.0, 1.0))
	(_leaves.process_material as ParticleProcessMaterial).direction = Vector3(wind.x, 0.05, wind.y)
	(_motes.process_material as ParticleProcessMaterial).direction = Vector3(wind.x, 0.05, wind.y)
	_leaves.speed_scale = 0.6 + strength * 0.7

## The village's big shade tree (a banyan-like broadleaf) at `pos`, with a trunk collider.
func big_tree(pos: Vector3, H: float) -> void:
	var m := _broadleaf_mesh(4242, H)
	var mats := _tree_mats("res://assets/textures/foliage/leaf_cluster.png", H, Color(0.8, 0.74, 0.68), 0.06)
	m.surface_set_material(0, mats[0])
	m.surface_set_material(1, mats[1])
	var mi := MeshInstance3D.new()
	mi.name = "PlazaTree"
	mi.mesh = m
	mi.position = pos
	mi.scale = Vector3(1.35, 1.0, 1.35)       # wider crown, thicker trunk
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = H * 0.035 * 1.25 * 1.35 + 0.1
	cyl.height = 6.0
	cs.shape = cyl
	body.position = pos + Vector3(0, 3.0, 0)
	body.add_child(cs)
	add_child(body)
