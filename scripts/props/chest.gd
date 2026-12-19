extends StaticBody3D
## The village's one treasure chest (hidden in a random house): teak box with brass bands and a
## lock. Walk up, press E, the lid swings open with a warm glow and you get its treasure.

var _lid: Node3D
var _near := false
var _opened := false
var _glow: OmniLight3D

func build() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/textures/wood/planks_a.jpg")
	wood.normal_enabled = true
	wood.normal_texture = load("res://assets/textures/wood/planks_n.jpg")
	wood.albedo_color = Color(0.62, 0.4, 0.26)
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3(1.6, 1.6, 1.6)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.78, 0.56, 0.24)
	brass.metallic = 0.9
	brass.roughness = 0.32
	var W := 1.0
	var D := 0.6
	var H := 0.5
	_box(Vector3(W, H, D), Vector3(0, H / 2, 0), wood, self)
	for x in [-0.42, 0.0, 0.42]:
		_box(Vector3(0.06, H + 0.01, D + 0.02), Vector3(x, H / 2, 0), brass, self)
	_lid = Node3D.new()
	_lid.position = Vector3(0, H, -D / 2)          # hinge along the back edge
	add_child(_lid)
	var top := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = D / 2
	cyl.bottom_radius = D / 2
	cyl.height = W
	cyl.radial_segments = 16
	top.mesh = cyl
	top.material_override = wood
	top.rotation = Vector3(0, 0, PI / 2)
	top.scale = Vector3(1, 1, 0.55)
	top.position = Vector3(0, 0.02, D / 2)
	_lid.add_child(top)
	for x in [-0.42, 0.0, 0.42]:
		var band := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = D / 2
		t.outer_radius = D / 2 + 0.025
		band.mesh = t
		band.material_override = brass
		band.rotation = Vector3(0, 0, PI / 2)
		band.scale = Vector3(1, 0.06 / 0.025, 0.55)
		band.position = Vector3(x, 0.02, D / 2)
		_lid.add_child(band)
	_box(Vector3(0.14, 0.16, 0.05), Vector3(0, H - 0.06, D / 2 + 0.02), brass, self)   # lock
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W, H + 0.3, D)
	cs.shape = sh
	cs.position = Vector3(0, (H + 0.3) / 2, 0)
	add_child(cs)
	var area := Area3D.new()
	var ac := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.8
	ac.shape = sp
	area.add_child(ac)
	add_child(area)
	area.body_entered.connect(func(b): if b.is_in_group("player"): _set_near(true))
	area.body_exited.connect(func(b): if b.is_in_group("player"): _set_near(false))

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

func _set_near(v: bool) -> void:
	_near = v
	if not _opened:
		Game.show_prompt("E — Open the chest" if v else "", self)

func _process(_dt: float) -> void:
	if _near and not _opened and Input.is_key_pressed(KEY_E):
		_opened = true
		Game.show_prompt("", self)
		var tw := create_tween()
		tw.tween_property(_lid, "rotation:x", -1.9, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_glow = OmniLight3D.new()
		_glow.light_color = Color(1.0, 0.72, 0.3)
		_glow.light_energy = 0.0
		_glow.omni_range = 4.0
		_glow.position = Vector3(0, 0.7, 0)
		add_child(_glow)
		var tl := create_tween()
		tl.tween_property(_glow, "light_energy", 3.0, 0.4)
		tl.tween_property(_glow, "light_energy", 0.6, 1.5)
		for i in 25:
			Game.inventory["coin"] = Game.inventory.get("coin", 0) + 1
		Game.collect("astra_shard", "Astra shard and 25 gold coins")
