extends Node3D
## The village temple, ported from the browser build: a Dravidian temple on a raised jagati at the
## north end of the street. Grand stair with yali-head balustrades, compound wall, a seven-tier
## gopuram over the gate with a barrel-vault crown and gold kalashas, a pillared mandapa,
## cloister colonnades, and the sanctum with its stepped vimana and a granite Shiva murti inside.
## All stone is merged into one mesh per material (few draw calls); collision is one static body.

const TZ0 := -78.0     # back of the platform
const TZ1 := -45.0     # front of the platform (the stair runs south from here)
const TX := 15.0       # half width
const TB := 0.0        # ground level
const TH := 2.4        # platform height

var _st := {}          # material name -> SurfaceTool
var _mats := {}
var _body: StaticBody3D

func build() -> void:
	_mats["sand"] = _stone(Color("#fff0dc"))
	_mats["sand2"] = _stone(Color("#e0c8a8"))
	_mats["jamb"] = _stone(Color("#d8c09c"))
	_mats["dark"] = _plain(Color("#2a211b"), 0.95, 0.0)
	_mats["gold"] = _plain(Color("#d9a441"), 0.35, 0.7)
	_body = StaticBody3D.new()
	_body.name = "TempleCollision"
	add_child(_body)
	_platform()
	_gopuram()
	_mandapa()
	_cloisters()
	_sanctum()
	_bulls()
	_lamps()
	for k in _st:
		var st: SurfaceTool = _st[k]
		var mi := MeshInstance3D.new()
		mi.name = "Temple_" + k
		mi.mesh = st.commit()
		mi.material_override = _mats[k]
		add_child(mi)

# ---------------------------------------------------------------- materials / primitives

func _stone(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load("res://assets/textures/stone/granite_wall_a.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/stone/granite_wall_n.jpg")
	m.normal_scale = 1.1
	m.roughness_texture = load("res://assets/textures/stone/granite_wall_r.jpg")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.42, 0.42, 0.42)
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _plain(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _add(mesh: Mesh, mat: String, xf: Transform3D) -> void:
	if not _st.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat] = st
	(_st[mat] as SurfaceTool).append_from(mesh, 0, xf)

func box(w: float, h: float, d: float, mat: String, x: float, y: float, z: float, solid := false, rot := Basis.IDENTITY) -> void:
	var b := BoxMesh.new()
	b.size = Vector3(w, h, d)
	_add(b, mat, Transform3D(rot, Vector3(x, y, z)))
	if solid:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(w, h, d)
		cs.shape = sh
		cs.transform = Transform3D(rot, Vector3(x, y, z))
		_body.add_child(cs)

func cyl(r_top: float, r_bot: float, h: float, segs: int, mat: String, xf: Transform3D) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	_add(c, mat, xf)

func sphere(r: float, mat: String, pos: Vector3, scale := Vector3.ONE, hemi := false) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 8
	s.is_hemisphere = hemi
	if hemi:
		s.height = r
	_add(s, mat, Transform3D(Basis.from_scale(scale), pos))

## Surface of revolution from (radius, height) pairs.
func lathe(profile: Array, segs: int, mat: String, pos: Vector3, s := 1.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		for k in segs:
			var t0 := float(k) / segs * TAU
			var t1 := float(k + 1) / segs * TAU
			var p := [Vector3(cos(t0) * a.x, a.y, sin(t0) * a.x), Vector3(cos(t1) * a.x, a.y, sin(t1) * a.x),
				Vector3(cos(t1) * b.x, b.y, sin(t1) * b.x), Vector3(cos(t0) * b.x, b.y, sin(t0) * b.x)]
			for j in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(p[j] * s)
	st.generate_normals()
	_add(st.commit(), mat, Transform3D(Basis.IDENTITY, pos))

func _v2(arr: Array) -> Array:
	var out := []
	for p in arr:
		out.append(Vector2(p[0], p[1]))
	return out

# ---------------------------------------------------------------- parts

func _platform() -> void:
	var cz := (TZ0 + TZ1) / 2.0
	box(TX * 2, TH + 3, TZ1 - TZ0, "sand2", 0, TB + TH / 2 - 1.5, cz, true)
	# moulded base bands around the jagati
	box(TX * 2 + 0.3, 0.25, TZ1 - TZ0 + 0.3, "sand", 0, TB + 0.35, cz)
	box(TX * 2 + 0.2, 0.18, TZ1 - TZ0 + 0.2, "sand", 0, TB + TH - 0.1, cz)
	# grand stair: six 0.4 m steps (Veer's step-up climbs 0.42)
	for k in 6:
		var top := TB + TH - 0.4 * (k + 1)
		box(10, top - TB + 2, 1, "sand", 0, (top + TB - 2) / 2, TZ1 + k + 0.5, true)
		box(10.04, 0.07, 0.14, "sand2", 0, top - 0.035, TZ1 + k + 1.0)
	# balustrades with a sloping coping and yali-head terminals
	var z0 := TZ1
	var z1 := TZ1 + 6.2
	var L := Vector2(z1 - z0, TH).length()
	var ang := atan2(TH, z1 - z0)
	for sx in [-1.0, 1.0]:
		var x: float = sx * 5.25
		for k in 6:
			var top := TB + TH - 0.4 * (k + 1) + 0.95
			box(0.55, top - TB + 2, 1.02, "sand2", x, (top + TB - 2) / 2, TZ1 + k + 0.5, true)
		box(0.7, 0.22, L + 0.3, "sand", x, TB + TH / 2 + 1.05, (z0 + z1) / 2, false, Basis(Vector3.RIGHT, ang))
		box(0.9, 1.3, 1, "sand2", x, TB + 0.65, z1 + 0.2, true)
		box(1, 0.16, 1.1, "sand", x, TB + 1.36, z1 + 0.2)
		sphere(0.38, "sand", Vector3(x, TB + 1.75, z1 + 0.3), Vector3(0.9, 1, 1.25))
		for e in [-0.18, 0.18]:
			sphere(0.06, "dark", Vector3(x + e, TB + 1.85, z1 + 0.72))
	# compound wall (front gap for the gopuram)
	var wy := TB + TH
	box(0.8, 1.4, TZ1 - TZ0, "sand", -TX + 0.4, wy + 0.7, cz, true)
	box(0.8, 1.4, TZ1 - TZ0, "sand", TX - 0.4, wy + 0.7, cz, true)
	box(TX * 2, 1.4, 0.8, "sand", 0, wy + 0.7, TZ0 + 0.4, true)
	for sx in [-1.0, 1.0]:
		box(TX - 6.0, 1.4, 0.8, "sand", sx * (TX + 6.0) / 2, wy + 0.7, TZ1 - 0.4, true)
		# coping on the walls
		box(0.95, 0.14, TZ1 - TZ0, "sand2", sx * (TX - 0.4), wy + 1.45, cz)
	box(TX * 2, 0.14, 0.95, "sand2", 0, wy + 1.45, TZ0 + 0.4)
	# courtyard paving slab (darker granite)
	box(TX * 2 - 1.6, 0.06, TZ1 - TZ0 - 1.6, "jamb", 0, wy + 0.03, cz)

func _gopuram() -> void:
	var wy := TB + TH
	var gz := TZ1 - 1.5
	for sx in [-1.0, 1.0]:
		var cx: float = sx * 3.55
		box(3.5, 5, 5.2, "sand", cx, wy + 2.5, gz, true)
		box(3.8, 0.35, 5.5, "sand2", cx, wy + 0.18, gz)
		box(3.7, 0.18, 5.4, "sand", cx, wy + 0.48, gz)
		box(3.7, 0.2, 5.4, "sand2", cx, wy + 4.9, gz)
		for fz in [-1.0, 1.0]:
			for k in [-1.35, -0.45, 0.45, 1.35]:
				box(0.16, 3.9, 0.1, "sand2", cx + k, wy + 2.6, gz + fz * 2.62)
		box(0.95, 1.9, 0.22, "dark", cx, wy + 2.6, gz + 2.55)       # niche
		box(1.15, 0.16, 0.3, "sand2", cx, wy + 3.62, gz + 2.62)
		box(1.15, 0.12, 0.3, "sand2", cx, wy + 1.6, gz + 2.62)
		# stepped door jambs
		box(0.35, 4.4, 5.2, "jamb", sx * 1.62, wy + 2.2, gz)
		box(0.22, 4.2, 0.3, "sand2", sx * 1.42, wy + 2.1, gz + 2.5)
		box(0.16, 4.0, 0.3, "jamb", sx * 1.28, wy + 2.0, gz + 2.58)
	box(3.6, 0.7, 5.3, "jamb", 0, wy + 4.55, gz)          # lintel
	box(3.9, 0.22, 5.5, "sand2", 0, wy + 4.1, gz)
	box(10.6, 0.9, 5.4, "sand", 0, wy + 5.45, gz)
	box(11.2, 0.22, 5.9, "sand2", 0, wy + 5.95, gz)
	box(11.0, 0.12, 5.7, "sand", 0, wy + 5.02, gz)
	var y := wy + 6.06
	const NT := 7
	const TH1 := 1.62
	for i in NT:
		var w := 10.2 - i * 1.18
		var d := 4.9 - i * 0.42
		var h := TH1 * (1.0 - i * 0.035)
		box(w - 0.3, h * 0.74, d - 0.3, "sand2" if i % 2 else "sand", 0, y + h * 0.37, gz)
		# pilasters on the long faces
		var np := maxi(4, roundi(w / 0.85))
		for k in np + 1:
			var x := -w / 2 + 0.2 + k * (w - 0.4) / np
			for fz in [-1.0, 1.0]:
				box(0.11, h * 0.66, 0.12, "sand2", x, y + h * 0.37, gz + fz * (d / 2 - 0.12))
		# niches
		for j in [0, 1, 3, 4]:
			var x2: float = (j - 2) * (w / 5.5)
			for fz in [-1.0, 1.0]:
				box(0.5, h * 0.55, 0.12, "dark", x2, y + h * 0.36, gz + fz * (d / 2 - 0.1))
				box(0.62, 0.08, 0.18, "sand", x2, y + h * 0.67, gz + fz * (d / 2 - 0.06))
		# kapota cornice
		box(w + 0.36, 0.12, d + 0.36, "sand2", 0, y + h * 0.76, gz)
		box(w + 0.54, 0.16, d + 0.54, "sand", 0, y + h * 0.86, gz)
		box(w + 0.44, 0.07, d + 0.44, "sand2", 0, y + h * 0.96, gz)
		# parapet of miniature shrines: domed kutas at the corners, barrel shalas along the faces
		var py := y + h
		for cx2 in [-1.0, 1.0]:
			for cz2 in [-1.0, 1.0]:
				box(0.5, 0.32, 0.5, "sand", cx2 * (w / 2 - 0.2), py + 0.16, gz + cz2 * (d / 2 - 0.2))
				sphere(0.26, "sand2", Vector3(cx2 * (w / 2 - 0.2), py + 0.32, gz + cz2 * (d / 2 - 0.2)), Vector3.ONE, true)
		for k in range(1, 4):
			var x3 := -w / 2 + k * w / 4
			for fz in [-1.0, 1.0]:
				box(0.7, 0.26, 0.34, "sand", x3, py + 0.13, gz + fz * (d / 2 - 0.2))
				cyl(0.2, 0.2, 0.7, 10, "sand2", Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x3, py + 0.26, gz + fz * (d / 2 - 0.2))))
		y += h
	# crown: barrel vault (shala shikhara) with gables and a row of gold kalashas
	var tw := 10.2 - NT * 1.18 + 0.4
	var R := 1.05
	box(tw + 0.2, 0.35, 2.4, "sand2", 0, y + 0.18, gz)
	cyl(R, R, tw, 18, "sand", Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, y + 0.35, gz)))
	for sx in [-1.0, 1.0]:
		var tor := TorusMesh.new()
		tor.inner_radius = R * 0.72
		tor.outer_radius = R * 0.98
		_add(tor, "sand2", Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(sx * (tw / 2 + 0.02), y + 0.35, gz)))
		box(0.06, R * 1.0, R * 1.1, "dark", sx * (tw / 2 + 0.03), y + 0.55, gz)
	var KAL := _v2([[0.001, 0], [0.2, 0], [0.24, 0.06], [0.14, 0.14], [0.2, 0.2], [0.24, 0.32], [0.2, 0.44], [0.09, 0.5], [0.12, 0.56], [0.05, 0.62], [0.06, 0.78], [0.02, 0.92], [0.001, 1]])
	for j in 7:
		lathe(KAL, 12, "gold", Vector3((j - 3) * (tw / 7.6), y + 0.35 + R - 0.08, gz), 0.95)

func _pillar(x: float, y: float, z: float) -> void:
	var P := _v2([[0.001, 0], [0.44, 0], [0.44, 0.28], [0.35, 0.33], [0.35, 0.52], [0.4, 0.57], [0.31, 0.63], [0.31, 1.38], [0.37, 1.43], [0.37, 1.62], [0.29, 1.67], [0.29, 2.55], [0.35, 2.6], [0.35, 2.82], [0.27, 2.9], [0.27, 3.36], [0.36, 3.5], [0.46, 3.68], [0.46, 4.0], [0.001, 4.0]])
	lathe(P, 8, "sand", Vector3(x, y, z))
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.4
	c.height = 4.0
	cs.shape = c
	cs.position = Vector3(x, y + 2.0, z)
	_body.add_child(cs)

func _mandapa() -> void:
	var wy := TB + TH
	for ix in range(-2, 3):
		if ix == 0:
			continue
		for iz in [-52.0, -56.0, -60.0]:
			_pillar(ix * 2.6, wy, iz)
	box(14, 0.5, 11, "sand2", 0, wy + 4.25, -56)
	box(14.6, 0.16, 11.6, "sand", 0, wy + 4.55, -56)
	# parapet of little shalas on the mandapa roof
	for x in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		for fz in [-1.0, 1.0]:
			box(1.0, 0.3, 0.4, "sand", x, wy + 4.78, -56 + fz * 5.3)

func _cloister_col(x: float, z: float) -> void:
	var wy := TB + TH
	box(0.62, 0.3, 0.62, "sand2", x, wy + 0.15, z)
	box(0.44, 1.1, 0.44, "sand", x, wy + 0.85, z, true)
	cyl(0.25, 0.25, 0.5, 8, "sand2", Transform3D(Basis.IDENTITY, Vector3(x, wy + 1.65, z)))
	box(0.42, 1.05, 0.42, "sand", x, wy + 2.42, z, true)
	lathe(_v2([[0.001, 0], [0.22, 0], [0.3, 0.08], [0.32, 0.16], [0.24, 0.24], [0.001, 0.24]]), 10, "sand2", Vector3(x, wy + 2.95, z))
	box(0.5, 0.14, 0.5, "sand", x, wy + 3.25, z)
	box(1.1, 0.16, 0.3, "sand2", x, wy + 3.4, z)
	box(0.3, 0.16, 1.1, "sand2", x, wy + 3.4, z)

func _cloisters() -> void:
	var wy := TB + TH
	const H := 3.6
	for sx in [-1.0, 1.0]:
		var z := -75.0
		while z <= -49.0:
			_cloister_col(sx * 12.4, z)
			z += 2.6
		box(2.5, 0.34, 28.6, "sand", sx * 13.45, wy + H + 0.15, -62)
		box(2.8, 0.14, 28.9, "sand2", sx * 13.45, wy + H + 0.38, -62)
		box(2.66, 0.1, 28.8, "sand", sx * 13.45, wy + H - 0.04, -62)
		var zz := -74.0
		while zz <= -50.0:
			cyl(0.32, 0.32, 0.9, 10, "sand2", Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(sx * 12.35, wy + H + 0.45, zz)))
			zz += 4.0
	var x := -9.6
	while x <= 9.6:
		if absf(x) > 1.0:
			_cloister_col(x, -76.2)
		x += 2.4
	box(24.8, 0.34, 2.6, "sand", 0, wy + H + 0.15, -77.1)
	box(25.1, 0.14, 2.9, "sand2", 0, wy + H + 0.38, -77.1)

func _sanctum() -> void:
	var wy := TB + TH
	var sz := -68.0
	box(8, 4.6, 0.8, "sand", 0, wy + 2.3, sz - 4, true)
	box(0.8, 4.6, 8, "sand", -4, wy + 2.3, sz, true)
	box(0.8, 4.6, 8, "sand", 4, wy + 2.3, sz, true)
	box(2.8, 4.6, 0.8, "sand", -2.6, wy + 2.3, sz + 4, true)
	box(2.8, 4.6, 0.8, "sand", 2.6, wy + 2.3, sz + 4, true)
	box(2.4, 0.9, 0.8, "jamb", 0, wy + 4.15, sz + 4)          # lintel over the sanctum door
	box(8.6, 0.6, 8.6, "sand2", 0, wy + 4.9, sz)
	# moulded bands round the sanctum walls
	for yy in [0.3, 1.2, 4.3]:
		box(8.3, 0.14, 8.3, "sand2", 0, wy + yy, sz)
	# vimana: stepped tiers, an octagonal neck and the shikhara dome with a gold finial
	var vy := wy + 5.2
	for i in 4:
		var w := 7.6 - i * 1.5
		box(w, 1.2, w, "sand2" if i % 2 else "sand", 0, vy + 0.6, sz)
		box(w + 0.3, 0.12, w + 0.3, "sand2", 0, vy + 1.15, sz)
		for cx2 in [-1.0, 1.0]:
			for cz2 in [-1.0, 1.0]:
				sphere(0.22, "sand2", Vector3(cx2 * (w / 2 - 0.2), vy + 1.22, sz + cz2 * (w / 2 - 0.2)), Vector3.ONE, true)
		vy += 1.2
	cyl(1.1, 1.2, 0.6, 8, "sand", Transform3D(Basis.IDENTITY, Vector3(0, vy + 0.3, sz)))
	sphere(1.5, "sand", Vector3(0, vy + 0.6, sz), Vector3(1, 1, 1), true)
	lathe(_v2([[0.001, 0], [0.3, 0], [0.36, 0.1], [0.22, 0.24], [0.3, 0.36], [0.34, 0.55], [0.26, 0.74], [0.12, 0.84], [0.16, 0.92], [0.06, 1.0], [0.07, 1.25], [0.02, 1.5], [0.001, 1.6]]), 12, "gold", Vector3(0, vy + 2.0, sz))
	# pedestal and the murti
	box(1.6, 1.0, 1.6, "sand2", 0, wy + 0.5, sz, true)
	var murti: Node3D = load("res://assets/models/statues/shiva.glb").instantiate()
	murti.scale = Vector3.ONE * 1.7
	murti.position = Vector3(0, wy + 1.0 + 0.85, sz)
	add_child(murti)
	var mm := StandardMaterial3D.new()
	mm.albedo_texture = load("res://assets/models/statues/shiva_a.jpg")
	mm.normal_enabled = true
	mm.normal_texture = load("res://assets/models/statues/shiva_n.jpg")
	mm.roughness = 0.55
	mm.albedo_color = Color(0.9, 0.85, 0.8)
	for m in murti.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mm

func _bulls() -> void:
	# Nandi silhouettes on plinths either side of the stair foot, facing the sanctum
	for sx in [-7.0, 7.0]:
		var z := TZ1 + 3.0
		box(1.8, 0.4, 2.6, "sand", sx, TB + 0.2, z, true)
		box(1.4, 0.9, 2.2, "sand2", sx, TB + 0.85, z)
		box(0.7, 0.7, 0.9, "sand2", sx, TB + 1.35, z - 1.2)
		sphere(0.42, "sand2", Vector3(sx, TB + 1.4, z + 0.3), Vector3(1.4, 0.9, 1.6))
		box(0.5, 0.35, 0.5, "sand2", sx, TB + 1.8, z - 0.45)      # the hump
		for hx in [-0.25, 0.25]:
			cyl(0.02, 0.06, 0.35, 6, "dark", Transform3D(Basis(Vector3.BACK, hx * 2.0), Vector3(sx + hx, TB + 1.85, z - 1.45)))

func _lamps() -> void:
	# brass diyas along the stair and at the sanctum door; two warm lights only (the light budget is small)
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.albedo_color = Color(1.0, 0.62, 0.25)
	flame.emission_enabled = true
	flame.emission = Color(1.0, 0.55, 0.2)
	flame.emission_energy_multiplier = 6.0
	_mats["flame"] = flame
	for sx in [-1.0, 1.0]:
		for t in [0.12, 0.5, 0.88]:
			var zz: float = TZ1 + 6.2 * t
			var yy: float = TB + TH - TH * t + 1.27
			lathe(_v2([[0.001, 0], [0.12, 0], [0.06, 0.05], [0.04, 0.28], [0.1, 0.32], [0.13, 0.36], [0.001, 0.36]]), 10, "gold", Vector3(sx * 5.25, yy, zz))
			sphere(0.05, "flame", Vector3(sx * 5.25, yy + 0.45, zz), Vector3(1, 1.6, 1))
		sphere(0.06, "flame", Vector3(sx * 1.0, TB + TH + 0.5, -63.6), Vector3(1, 1.6, 1))
		lathe(_v2([[0.001, 0], [0.16, 0], [0.08, 0.06], [0.05, 0.4], [0.13, 0.45], [0.001, 0.45]]), 10, "gold", Vector3(sx * 1.0, TB + TH, -63.6))
	var door := OmniLight3D.new()
	door.light_color = Color(1.0, 0.62, 0.3)
	door.light_energy = 2.2
	door.omni_range = 7.0
	door.position = Vector3(0, TB + TH + 1.2, -64.5)
	add_child(door)
	var inner := OmniLight3D.new()
	inner.light_color = Color(1.0, 0.7, 0.4)
	inner.light_energy = 1.4
	inner.omni_range = 5.0
	inner.shadow_enabled = false
	inner.position = Vector3(0, TB + TH + 2.2, -66.5)
	add_child(inner)
