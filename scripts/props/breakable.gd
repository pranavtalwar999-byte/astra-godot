extends StaticBody3D
## A pot, basket, bucket or crate that breaks when Veer's sword hits it: the model disappears and
## its pieces fly off as small rigid bodies (Jolt), tumble, and fade away. Some drop a coin.

signal broken(at: Vector3)

@export var hp := 1.0
var visual: Node3D
var shards := 9
var shard_mat: Material
var shard_size := Vector3(0.14, 0.1, 0.03)

func setup(model: Node3D, kind: String) -> void:
	visual = model
	add_child(model)
	add_to_group("breakable")
	var aabb := _bounds(model)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(aabb.size.x, aabb.size.z) * 0.45
	sh.height = maxf(aabb.size.y, 0.2)
	cs.shape = sh
	cs.position = Vector3(0, aabb.get_center().y, 0)
	add_child(cs)
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mm: MeshInstance3D = m
		shard_mat = mm.material_override if mm.material_override else mm.get_active_material(0)
		break
	match kind:
		"crate":
			shards = 10
			shard_size = Vector3(0.55, 0.08, 0.12)
			hp = 2.0
		"wicker_basket_01", "wicker_basket_02":
			shards = 7
			shard_size = Vector3(0.2, 0.12, 0.05)
		"wooden_bucket_01":
			shards = 8
			shard_size = Vector3(0.08, 0.35, 0.03)

func hit(dmg: float, from: Vector3) -> void:
	hp -= dmg
	if visual:
		var s0: Vector3 = visual.get_meta("s0", visual.scale)
		visual.set_meta("s0", s0)
		var tw := create_tween()
		tw.tween_property(visual, "scale", s0 * Vector3(1.12, 0.88, 1.12), 0.05)
		tw.tween_property(visual, "scale", s0, 0.08)
	if hp > 0.0:
		return
	_shatter(from)

func _shatter(from: Vector3) -> void:
	var c := global_position + Vector3(0, 0.35, 0)
	var root := get_tree().current_scene
	for i in shards:
		var rb := RigidBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = shard_size * randf_range(0.7, 1.25)
		mi.mesh = bm
		mi.material_override = shard_mat
		rb.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bm.size
		cs.shape = sh
		rb.add_child(cs)
		rb.mass = 0.3
		root.add_child(rb)
		rb.global_position = c + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.3), randf_range(-0.2, 0.2))
		rb.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var away := (c - from)
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
		rb.apply_central_impulse((away * randf_range(0.6, 1.6) + Vector3(randf_range(-0.6, 0.6), randf_range(0.8, 1.8), randf_range(-0.6, 0.6))) * rb.mass * 3.0)
		rb.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.05)
		_fade_later(rb, randf_range(3.5, 5.0))
	_dust(c, root)
	broken.emit(c)
	queue_free()

func _fade_later(n: Node3D, t: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(t)
	tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.6)
	tw.tween_callback(n.queue_free)

func _dust(at: Vector3, root: Node) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, -1.0, 0)
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.7
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/foliage/mist.png")
	m.albedo_color = Color(0.65, 0.45, 0.32, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.7))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	root.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)

static func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		var a: AABB = (n.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb() if n.is_inside_tree() else mi.transform * mi.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out
