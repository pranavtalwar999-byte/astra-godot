extends CharacterBody3D
## A ghoul / preta / the Vetala: guards its spot, chases Veer when he comes close, swings at him,
## flinches when cut, and dies as a Jolt ragdoll. The boss shows its name and health on the HUD.

const Ragdoll := preload("res://scripts/npc/ragdoll.gd")
const HitFx := preload("res://scripts/vfx/hit_fx.gd")
## impact time of each attack clip (the browser clips' measured peak, seconds)
const ATTACKS := {"attack": 1.15, "attack2": 0.65, "slash": 1.35}

var title := ""
var boss := false
var hp := 4.0
var max_hp := 4.0
var damage := 12.0
var reach := 1.9
var speed := 2.8
var aggro := 20.0
var home := Vector3.ZERO
var model: Node3D
var anim: AnimationPlayer
var ragdoll: PhysicalBoneSimulator3D
var _player: Node3D
var _state := "idle"
var _t := 0.0
var _cool := 0.0
var _clip := ""
var _atk := ""
var _hit_done := false
var _scale := 1.0
var _rng := RandomNumberGenerator.new()
var _ward_cd := 0.0
var raider := false
var _roam_t := 0.0

func setup(kind: String, s: float, opts := {}) -> void:
	_scale = s
	_rng.randomize()
	boss = opts.get("boss", false)
	title = opts.get("title", "")
	max_hp = opts.get("hp", 4.0)
	hp = max_hp
	damage = opts.get("damage", 12.0)
	speed = opts.get("speed", 2.8)
	aggro = opts.get("aggro", 20.0)
	reach = 1.4 * s + 0.5
	var dir := "res://assets/characters/enemies/"
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32 * s
	cap.height = 1.75 * s
	cs.shape = cap
	cs.position.y = 0.875 * s
	add_child(cs)
	model = load(dir + kind + ".glb").instantiate()
	model.scale = Vector3.ONE * s
	add_child(model)
	var tex := dir + kind
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(tex + "_a.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load(tex + "_n.jpg")
	mat.roughness_texture = load(tex + "_r.jpg")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.albedo_color = opts.get("tint", Color(1, 1, 1))
	mat.rim_enabled = true
	mat.rim = 0.5
	mat.rim_tint = 0.2
	var rag := StandardMaterial3D.new()
	rag.albedo_texture = load("res://assets/textures/cloth/cloth_a.jpg")
	rag.albedo_color = opts.get("rags", Color(0.22, 0.17, 0.13))
	rag.normal_enabled = true
	rag.normal_texture = load("res://assets/textures/cloth/cloth_n.jpg")
	rag.uv1_scale = Vector3(3, 3, 1)
	rag.cull_mode = BaseMaterial3D.CULL_DISABLED
	for m in model.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = rag if m.name == "rags" else mat
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	# glowing eyes on the neck bone
	var meta = JSON.parse_string(FileAccess.get_file_as_string(dir + kind + ".json"))
	var eye_col: Color = opts.get("eyes", Color(0.45, 1.0, 0.85))
	if meta is Dictionary:
		var att := BoneAttachment3D.new()
		att.bone_name = "neck"
		skel.add_child(att)
		for e in meta["eyes"]:
			var eye := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.014
			sm.height = 0.028
			eye.mesh = sm
			var em := StandardMaterial3D.new()
			em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			em.albedo_color = eye_col
			em.emission_enabled = true
			em.emission = eye_col
			em.emission_energy_multiplier = 8.0
			eye.material_override = em
			eye.position = Vector3(e[0], e[1], e[2] + 0.006)
			att.add_child(eye)
	if boss:
		var aura := OmniLight3D.new()
		aura.light_color = Color(0.35, 1.0, 0.78)
		aura.light_energy = 2.2
		aura.omni_range = 7.0 * s / 2.3
		aura.position = Vector3(0, 0.9 * s, -0.4)
		add_child(aura)
	ragdoll = Ragdoll.build(skel, s, 8, 1)
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ["idle", "walk", "run"]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	add_to_group("enemy")
	_play("idle")
	anim.seek(_rng.randf() * 2.0)

func _ready() -> void:
	home = global_position
	_player = get_tree().get_first_node_in_group("player")

func _play(c: String, blend := 0.25, sp := 1.0) -> void:
	if c == _clip:
		return
	_clip = c
	anim.play(c, blend, sp)

func hit(dmg: float, from: Vector3) -> void:
	if _state == "dead":
		return
	hp -= dmg
	var away := global_position - from
	away.y = 0
	away = away.normalized()
	if hp <= 0.0:
		_die(away)
		return
	if not boss or _rng.randf() < 0.3:
		_state = "hurt"
		_t = 0.0
		_clip = ""
		_play("hurt", 0.08, 2.2)
		velocity = away * (4.0 if not boss else 1.0)
	_mat_flash()

func _mat_flash() -> void:
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mt := (m as MeshInstance3D).material_override as StandardMaterial3D
		if mt:
			mt.emission_enabled = true
			mt.emission = Color(1.0, 0.35, 0.2)
			mt.emission_energy_multiplier = 1.4
			var tw := create_tween()
			tw.tween_property(mt, "emission_energy_multiplier", 0.0, 0.25)

func _die(away: Vector3) -> void:
	_state = "dead"
	remove_from_group("enemy")
	$CollisionShape3D.disabled = true
	anim.stop()
	Ragdoll.start(ragdoll, (away * 7.0 + Vector3.UP * 3.0) * (_scale * 1.5 if boss else 1.0))
	HitFx.sparks(get_tree().current_scene, global_position + Vector3.UP * _scale, Vector3.UP, Color(0.4, 1.0, 0.8), 60)
	if boss:
		Game.boss(title, 0.0, false)
		Game.collect("vetala_ash", "The Vetala is ash")
	get_tree().create_timer(14.0).timeout.connect(queue_free)

func _physics_process(dt: float) -> void:
	if _state == "dead":
		return
	_t += dt
	_cool -= dt
	if not is_on_floor():
		velocity.y -= 12.0 * dt
	else:
		velocity.y = -0.5
	var to_p := Vector3.ZERO
	var dist := 1e9
	if _player and Game.hp > 0.0:
		to_p = _player.global_position - global_position
		to_p.y = 0
		dist = to_p.length()
	if boss:
		Game.boss(title, hp / max_hp, dist < 38.0)
	var hv := Vector3.ZERO
	match _state:
		"idle":
			_play("idle")
			if dist < aggro:
				_state = "chase"
		"chase":
			if dist > aggro * 2.2 or global_position.distance_to(home) > 45.0:
				_state = "home"
			elif dist < reach and _cool <= 0.0:
				_state = "attack"
				_t = 0.0
				_hit_done = false
				_atk = ATTACKS.keys()[_rng.randi() % ATTACKS.size()]
				_clip = ""
				_play(_atk, 0.15, 1.0)
			else:
				hv = to_p.normalized() * speed
				_play("run" if dist > 5.0 or not boss else "walk", 0.25, 1.0 if not boss else 0.8)
				_face(to_p, dt * 6.0)
		"attack":
			_face(to_p, dt * 3.0)
			var peak: float = ATTACKS[_atk]
			if not _hit_done and _t >= peak:
				_hit_done = true
				var fwd := Vector3(sin(rotation.y), 0, cos(rotation.y))
				if dist < reach * 1.25 and to_p.normalized().dot(fwd) > 0.3:
					if _player.has_method("take_hit"):
						_player.take_hit(damage, global_position)
			if _t >= anim.current_animation_length * 0.92 or _t > peak + 0.9:
				_state = "chase"
				_cool = _rng.randf_range(0.6, 1.4) * (1.5 if boss else 1.0)
		"hurt":
			velocity.x = move_toward(velocity.x, 0, dt * 14.0)
			velocity.z = move_toward(velocity.z, 0, dt * 14.0)
			hv = Vector3(velocity.x, 0, velocity.z)
			if _t > 0.45:
				_state = "chase"
		"home":
			var d := home - global_position
			d.y = 0
			if d.length() < 1.0:
				_state = "idle"
			else:
				hv = d.normalized() * speed * 0.6
				_play("walk")
				_face(d, dt * 4.0)
			if dist < aggro * 0.7:
				_state = "chase"
	# door mantras: a ghoul that reaches one is thrown back with a flash of saffron light
	_ward_cd -= dt
	for w in get_tree().get_nodes_in_group("mantra_ward"):
		var wn := w as Node3D
		var off := global_position - wn.global_position
		off.y = 0
		var r: float = wn.get_meta("radius", 2.4) + 0.3 * _scale
		if off.length() < r:
			var out := off.normalized() if off.length() > 0.01 else Vector3.FORWARD
			hv = out * 6.0
			if _ward_cd <= 0.0:
				_ward_cd = 1.0
				HitFx.sparks(get_tree().current_scene, wn.global_position + Vector3.UP * 0.4, Vector3.UP + out, Color(1.0, 0.65, 0.2), 30)
				if _state != "attack":
					_state = "hurt"
					_t = 0.0
					_clip = ""
					_play("hurt", 0.08, 2.0)
				if raider:
					home = global_position + out * 6.0
	# raiders prowl between doors when there is nobody to chase
	if raider and _state == "idle":
		_roam_t -= dt
		if _roam_t <= 0.0:
			_roam_t = _rng.randf_range(6.0, 12.0)
			var a := _rng.randf() * TAU
			home = Vector3(cos(a), 0, sin(a)) * _rng.randf_range(12.0, 30.0)
			_state = "home"
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()

## Dawn: a raider burns away in the first light.
func burn() -> void:
	if _state == "dead":
		return
	_state = "dead"
	remove_from_group("enemy")
	HitFx.sparks(get_tree().current_scene, global_position + Vector3.UP, Vector3.UP, Color(1.0, 0.6, 0.2), 50)
	var tw := create_tween()
	tw.tween_property(model, "scale", model.scale * Vector3(1.1, 0.02, 1.1), 0.8)
	tw.tween_callback(queue_free)

func _face(d: Vector3, k: float) -> void:
	if Vector2(d.x, d.z).length() < 0.01:
		return
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), clampf(k, 0.0, 1.0))
