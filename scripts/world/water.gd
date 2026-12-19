extends Node3D
## Water: the big river that flows east -> west below the gopuram bluff, and the tributary that
## runs north past the village and joins it. Ribbon meshes follow each river's centre line with
## UV.y = metres downstream, so the water shader's flow and foam move the right way.

var land: Landscape
var water_mat: ShaderMaterial
var _snd: Array[AudioStreamPlayer3D] = []
var _paths: Array[PackedVector3Array] = []     # centreline samples per river, for the sounds

func setup(l: Landscape) -> void:
	land = l
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	water_mat.set_shader_parameter("noise_tex", load("res://assets/textures/wind_noise.png"))
	water_mat.set_shader_parameter("wave_n1", _wave_tex(3, 0.012))
	water_mat.set_shader_parameter("wave_n2", _wave_tex(9, 0.03))
	water_mat.set_shader_parameter("flow_speed", 1.2)
	water_mat.render_priority = 1
	_big_river()
	_tributary()
	_sounds()

func _wave_tex(seed_: int, freq: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = 6.0
	t.noise = n
	return t

## Build a ribbon from cross-sections: each entry [centre (x, z), tangent, half width, level, churn].
func _ribbon(sections: Array, nm: String) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nr := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var path := PackedVector3Array()
	const COLS := 10
	var along := 0.0
	for s in sections.size():
		var c: Vector2 = sections[s][0]
		var t: Vector2 = sections[s][1]
		var half: float = sections[s][2]
		var y: float = sections[s][3]
		var churn: float = sections[s][4]
		if s > 0:
			along += c.distance_to(sections[s - 1][0])
		var side := Vector2(t.y, -t.x)
		for k in COLS + 1:
			var o := lerpf(-half, half, float(k) / COLS)
			var q := c + side * o
			v.append(Vector3(q.x, y, q.y))
			nr.append(Vector3.UP)
			uv.append(Vector2(o, along))
			col.append(Color(churn, 0, 0))
		if s % 6 == 0:
			path.append(Vector3(c.x, y, c.y))
		if s > 0:
			var a := (s - 1) * (COLS + 1)
			for k in COLS:
				var i := a + k
				idx.append_array([i, i + 1, i + COLS + 1, i + 1, i + COLS + 2, i + COLS + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_paths.append(path)

func _big_river() -> void:
	# flows from east (x = +262) to west, so sections go from +x to -x
	var secs := []
	var x := 262.0
	while x >= -262.0:
		var dz := Landscape.big_z(x - 0.5) - Landscape.big_z(x + 0.5)
		var tng := Vector2(-1.0, dz).normalized()
		secs.append([Vector2(x, Landscape.big_z(x)), tng, Landscape.big_hw(x) + 3.0, Landscape.wl_big(x), 0.0])
		x -= 2.0
	_ribbon(secs, "BigRiver")

func _tributary() -> void:
	# flows north: from the south edge down to where it meets the big river
	var secs := []
	var z := 262.0
	var z_end := land.conf_z + 6.0
	while z >= z_end:
		var dx := Landscape.river_x(z - 0.5) - Landscape.river_x(z + 0.5)
		var tng := Vector2(dx, -1.0).normalized()
		# a little white water where it tumbles into the big river
		var churn := clampf(1.0 - (z - land.conf_z) / 30.0, 0.0, 1.0) * 0.5
		secs.append([Vector2(Landscape.river_x(z), z), tng, Landscape.river_hw(z) + 2.5, land.water_level(z), churn])
		z -= 1.5
	_ribbon(secs, "Tributary")

func _sounds() -> void:
	var specs := [[-2.0, 28.0, 200.0], [-6.0, 7.0, 90.0]]   # big river: broad low roar; tributary: babble
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		var st: AudioStreamOggVorbis = load("res://assets/audio/ambience/river.ogg" if i == 1 else "res://assets/audio/ambience/waterfall.ogg")
		st.loop = true
		p.stream = st
		p.volume_db = specs[i][0]
		p.unit_size = specs[i][1]
		p.max_distance = specs[i][2]
		p.pitch_scale = 0.8 if i == 0 else 1.0
		p.autoplay = true
		add_child(p)
		_snd.append(p)

## Each river's sound sits on the bit of that river nearest the listener.
func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := cam.global_position
	for i in mini(_snd.size(), _paths.size()):
		var best := Vector3.ZERO
		var bd := INF
		for p in _paths[i]:
			var d := p.distance_squared_to(c)
			if d < bd:
				bd = d
				best = p
		_snd[i].global_position = best
