extends RefCounted
## Village household things, built from simple shapes (and the Poly Haven props we already have):
## a rope charpai, a low wooden table, a woven mat, a wall shelf with pots, grain sacks.

static func _mat(c: Color, rough := 0.85, tex := "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if tex != "":
		m.albedo_texture = load(tex)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.4, 1.4, 1.4)
	return m

static func _box(p: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	p.add_child(mi)

static func wood() -> StandardMaterial3D:
	return _mat(Color(0.55, 0.38, 0.25), 0.8, "res://assets/textures/wood/planks_a.jpg")

## Rope cot: 1.9 x 0.9 m, legs 0.42 m, woven jute top.
static func charpai() -> Node3D:
	var n := Node3D.new()
	var w := wood()
	var rope := _mat(Color(0.78, 0.66, 0.45), 0.95)
	for x in [-0.88, 0.88]:
		for z in [-0.4, 0.4]:
			_box(n, Vector3(0.07, 0.42, 0.07), Vector3(x, 0.21, z), w)
	_box(n, Vector3(1.86, 0.06, 0.06), Vector3(0, 0.4, -0.42), w)
	_box(n, Vector3(1.86, 0.06, 0.06), Vector3(0, 0.4, 0.42), w)
	_box(n, Vector3(0.06, 0.06, 0.9), Vector3(-0.9, 0.4, 0), w)
	_box(n, Vector3(0.06, 0.06, 0.9), Vector3(0.9, 0.4, 0), w)
	_box(n, Vector3(1.76, 0.025, 0.8), Vector3(0, 0.41, 0), rope)
	_box(n, Vector3(0.5, 0.08, 0.32), Vector3(-0.62, 0.47, 0), _mat(Color(0.75, 0.25, 0.18), 0.9))   # pillow
	return n

static func low_table() -> Node3D:
	var n := Node3D.new()
	var w := wood()
	_box(n, Vector3(0.9, 0.05, 0.6), Vector3(0, 0.33, 0), w)
	for x in [-0.38, 0.38]:
		for z in [-0.24, 0.24]:
			_box(n, Vector3(0.05, 0.31, 0.05), Vector3(x, 0.155, z), w)
	return n

static func mat(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var cols := [Color(0.72, 0.6, 0.35), Color(0.6, 0.2, 0.15), Color(0.2, 0.35, 0.3)]
	_box(n, Vector3(1.6, 0.015, 1.0), Vector3(0, 0.008, 0), _mat(cols[rng.randi() % 3], 0.95))
	for i in 3:
		_box(n, Vector3(1.6, 0.017, 0.06), Vector3(0, 0.009, -0.35 + i * 0.35), _mat(Color(0.85, 0.75, 0.45), 0.95))
	return n

static func shelf() -> Node3D:
	var n := Node3D.new()
	var w := wood()
	for y in [0.5, 1.1, 1.7]:
		_box(n, Vector3(1.2, 0.04, 0.35), Vector3(0, y, 0), w)
	for x in [-0.58, 0.58]:
		_box(n, Vector3(0.05, 1.8, 0.35), Vector3(x, 0.9, 0), w)
	var clay := _mat(Color(0.62, 0.32, 0.2), 0.9)
	for i in 3:
		var pot := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.11
		s.height = 0.2
		pot.mesh = s
		pot.material_override = clay
		pot.position = Vector3(-0.35 + i * 0.35, 1.22, 0)
		n.add_child(pot)
	return n

static func sacks() -> Node3D:
	var n := Node3D.new()
	var jute := _mat(Color(0.7, 0.58, 0.38), 1.0)
	for i in 3:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.28
		s.height = 0.7
		mi.mesh = s
		mi.material_override = jute
		mi.position = Vector3(-0.35 + i * 0.35, 0.32, (i % 2) * 0.12)
		mi.scale = Vector3(1, 0.9, 0.85)
		n.add_child(mi)
	return n

## A wooden crate (breakable stock in the lanes).
static func crate() -> Node3D:
	var n := Node3D.new()
	var w := wood()
	_box(n, Vector3(0.7, 0.6, 0.7), Vector3(0, 0.3, 0), w)
	var dark := _mat(Color(0.32, 0.22, 0.14), 0.9)
	for y in [0.05, 0.55]:
		_box(n, Vector3(0.72, 0.06, 0.72), Vector3(0, y, 0), dark)
	return n
