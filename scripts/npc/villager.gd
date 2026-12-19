extends CharacterBody3D
## One villager with a job (sweeping the plaza, fetching water from the well with a pot on the
## head, pounding grain in the yard, tending the fire) or just wandering and chatting, along the
## navmesh. Turns to greet Veer when he comes close; runs off if he swings his sword nearby; a sword
## hit knocks them down as a Jolt ragdoll. At night they go home and stay inside behind the door's
## mantra while the ghouls raid; in the morning they come out again.

const WALK_SPEED := 1.25
const FLEE_SPEED := 3.4

var spots: Array = []
var agent: NavigationAgent3D
var anim: AnimationPlayer
var model: Node3D
var _state := "idle"
var _wait := 0.0
var _player: Node3D
var _scare := 0.0
var _clip := ""
var _rng := RandomNumberGenerator.new()
var nav_ready := false
var ragdoll: PhysicalBoneSimulator3D
var _down := 0.0
const Ragdoll := preload("res://scripts/npc/ragdoll.gd")

## Village clothes: plain cottons, temple-saffron, indigo, madder red, turmeric.
const DHOTI := [Color(0.93, 0.9, 0.82), Color(0.88, 0.84, 0.72), Color(0.95, 0.93, 0.88), Color(0.8, 0.72, 0.55)]
const UPPER := [Color(0.85, 0.55, 0.18), Color(0.2, 0.3, 0.55), Color(0.62, 0.18, 0.14), Color(0.86, 0.7, 0.3), Color(0.35, 0.45, 0.3), Color(0.9, 0.88, 0.8)]
const TURBAN := [Color(0.85, 0.3, 0.1), Color(0.95, 0.92, 0.85), Color(0.75, 0.15, 0.2), Color(0.9, 0.65, 0.15)]
const SAREE := [[Color(0.7, 0.1, 0.2), Color(0.85, 0.6, 0.15)], [Color(0.15, 0.35, 0.3), Color(0.8, 0.55, 0.2)],
	[Color(0.2, 0.22, 0.5), Color(0.75, 0.2, 0.25)], [Color(0.85, 0.5, 0.1), Color(0.55, 0.1, 0.15)], [Color(0.55, 0.15, 0.4), Color(0.9, 0.75, 0.35)]]

var job := "wander"
var home_door := Vector3.ZERO
var home_out := Vector3.ZERO          # a step outside the door, facing out
var work_spot := Vector3.ZERO
var _act := "idle"                    # what to do on arrival
var _act_t := 0.0
var _walk_clip := "walk"
var _water_leg := 0
var _hold := "idle"            # the clip of what they're doing while standing
var _props := {}
var foot_ik: SkeletonModifier3D
const WELL := Vector3(9.5, 0, 6.0)
const FIRE := Vector3(-8.0, 0, 7.0)

func setup(glb: String, tex_prefix: String, tint: Color, s: float, spot_list: Array, rng_seed: int, task := {}) -> void:
	_rng.seed = rng_seed
	spots = spot_list
	job = task.get("job", "wander")
	home_door = task.get("door", Vector3.ZERO)
	home_out = task.get("out", home_door)
	work_spot = task.get("spot", Vector3.ZERO)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.6
	col.shape = cap
	col.position.y = 0.8
	col.name = "CollisionShape3D"
	add_child(col)
	model = load(glb).instantiate()
	model.scale = Vector3.ONE * s
	add_child(model)
	var albedo: Texture2D = load(tex_prefix + "_a.jpg")
	var normal: Texture2D = load(tex_prefix + "_n.jpg")
	var rough: Texture2D = load(tex_prefix + "_r.jpg")
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(si)
			if src == null or not (src.resource_name.ends_with("skin") or src.resource_name.ends_with("cloth")):
				continue
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = albedo
			mat.albedo_color = tint
			mat.normal_enabled = true
			mat.normal_texture = normal
			mat.roughness_texture = rough
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			mat.normal_scale = 1.35
			mat.rim_enabled = true
			mat.rim = 0.3
			mat.rim_tint = 0.4
			if src.resource_name.ends_with("skin"):
				# skin: light scattering under the surface so faces and arms read round, not flat
				mat.subsurf_scatter_enabled = true
				mat.subsurf_scatter_strength = 0.35
				mat.subsurf_scatter_skin_mode = true
				mat.metallic_specular = 0.35
			m.set_surface_override_material(si, mat)
	_dress(glb.get_file().get_basename())
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	ragdoll = Ragdoll.build(skel, s, 4, 1)
	add_to_group("villager")
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ["idle", "walk", "talk", "work", "guard", "scared", "run", "sweep", "carry", "pound", "draw"]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	anim.speed_scale = _rng.randf_range(0.9, 1.1)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.9
	agent.radius = 0.35
	agent.height = 1.7
	agent.avoidance_enabled = false
	add_child(agent)
	_build_props(skel)
	foot_ik = preload("res://scripts/anim/foot_ik.gd").new()
	foot_ik.name = "FootIK"
	skel.add_child(foot_ik)
	foot_ik.configure([["lhp", "lkn", "lan", 0.0], ["rhp", "rkn", "ran", 0.0]], "hips", 0.07, self)
	foot_ik.head_bone = "neck"
	_play("idle")
	_wait = _rng.randf_range(0.5, 6.0)

## Job props: a broom, a water pot carried on the head, a pestle and a stone mortar.
func _build_props(skel: Skeleton3D) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.32, 0.2)
	wood.roughness = 0.85
	var straw := StandardMaterial3D.new()
	straw.albedo_color = Color(0.78, 0.66, 0.38)
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color(0.62, 0.3, 0.17)
	clay.roughness = 0.75
	var hand := BoneAttachment3D.new()
	hand.bone_name = "rha"
	skel.add_child(hand)
	var head := BoneAttachment3D.new()
	head.bone_name = "neck"
	skel.add_child(head)
	if job == "sweep":
		var broom := Node3D.new()
		_cyl_part(broom, 0.012, 1.05, Vector3(0, -0.42, 0), wood)
		_cyl_part(broom, 0.07, 0.35, Vector3(0, -1.05, 0), straw, 0.02)
		broom.position = Vector3(0, -0.06, 0)
		broom.rotation = Vector3(0.5, 0, 0)
		hand.add_child(broom)
		_props["broom"] = broom
	if job == "water":
		var pot := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.15
		sm.height = 0.26
		pot.mesh = sm
		pot.material_override = clay
		pot.position = Vector3(0, 0.36, 0.01)
		head.add_child(pot)
		pot.visible = false
		_props["pot"] = pot
	if job == "pound":
		var pestle := Node3D.new()
		_cyl_part(pestle, 0.025, 1.4, Vector3(0, -0.35, 0), wood)
		pestle.position = Vector3(0, -0.05, 0.02)
		pestle.rotation = Vector3(-0.2, 0, 0)
		hand.add_child(pestle)
		_props["pestle"] = pestle

func _cyl_part(parent: Node3D, r: float, h: float, at: Vector3, m: Material, bottom := -1.0) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r if bottom < 0.0 else bottom
	if bottom >= 0.0:
		c.top_radius = bottom
		c.bottom_radius = r
	c.height = h
	c.radial_segments = 8
	mi.mesh = c
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)

## Decide where to go next and what to do there, by job.
func _next_task() -> void:
	_walk_clip = "walk"
	match job:
		"sweep":
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(6.0, 14.0)
			_go(Vector3(cos(a) * r, 0, sin(a) * r), "sweep", _rng.randf_range(8.0, 14.0))
		"water":
			# well -> draw water -> home with the pot on the head -> set it down -> again
			if _water_leg == 0:
				_go(WELL + Vector3(-1.6, 0, _rng.randf_range(-0.6, 0.6)), "draw", 6.0)
				_set_pot(false)
			else:
				_walk_clip = "carry"
				_set_pot(true)
				_go(home_out, "idle", 3.0)
			_water_leg = 1 - _water_leg
		"pound":
			_go(work_spot, "pound", _rng.randf_range(14.0, 24.0))
		"fire":
			var a2 := _rng.randf() * TAU
			_go(FIRE + Vector3(cos(a2), 0, sin(a2)) * 1.9, "work", _rng.randf_range(12.0, 20.0))
		_:
			var r2 := _rng.randf()
			_go(spots[_rng.randi() % spots.size()], "talk" if r2 < 0.35 else ("work" if r2 < 0.5 else "idle"), _rng.randf_range(4.0, 11.0))

func _go(to: Vector3, act: String, dur: float) -> void:
	agent.target_position = to
	_act = act
	_act_t = dur
	_state = "walk"

func _set_pot(on: bool) -> void:
	if _props.has("pot"):
		_props["pot"].visible = on

func _night() -> float:
	var dc := get_tree().current_scene.get_node_or_null("DayCycle")
	return dc.night if dc else 0.0

func _cloth(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/cloth/cloth_a.jpg")
	m.albedo_color = c
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/cloth/cloth_n.jpg")
	m.normal_scale = 0.8
	m.uv1_scale = Vector3(3, 3, 1)
	m.roughness = 0.92
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.rim_enabled = true
	m.rim = 0.3
	m.rim_tint = 0.6
	return m

## Pick this villager's outfit: which garments show and in what colours.
func _dress(kind: String) -> void:
	var pick := func(a: Array): return a[_rng.randi() % a.size()]
	var show := {}
	var col := {}
	match kind:
		"villm":
			show = {"dhoti": true, "kurta": _rng.randf() < 0.45, "pagri": _rng.randf() < 0.55}
			show["ang"] = not show["kurta"]
			col = {"dhoti": pick.call(DHOTI), "kurta": pick.call(UPPER), "ang": pick.call(UPPER), "pagri": pick.call(TURBAN)}
		"sage":
			show = {"dhoti": true, "ang": true, "kurta": false, "pagri": false}
			col = {"dhoti": Color(0.88, 0.48, 0.12), "ang": Color(0.8, 0.38, 0.08)}
		"villf":
			var sa: Array = pick.call(SAREE)
			show = {"choli": true, "pallu": true, "lehnga": true}
			col = {"lehnga": sa[0], "pallu": sa[0].lerp(sa[1], 0.25), "choli": sa[1]}
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var n: String = mi.name
		if show.has(n):
			mi.visible = show[n]
			if col.has(n):
				(mi as MeshInstance3D).material_override = _cloth(col[n])

## Struck by Veer's sword: fall as a ragdoll, then get up and run off.
func hit(_dmg: float, from: Vector3) -> void:
	if _down > 0.0:
		return
	var push := global_position - from
	push.y = 0
	push = push.normalized() * 9.0 + Vector3.UP * 3.0
	$CollisionShape3D.disabled = true
	Ragdoll.start(ragdoll, push)
	_down = 2.6
	_state = "down"

func _get_up() -> void:
	var hp := Ragdoll.hips_position(ragdoll)
	global_position = Vector3(hp.x, global_position.y, hp.z)
	$CollisionShape3D.disabled = false
	_play("hurt", 0.0)
	var tw := create_tween()
	tw.tween_property(ragdoll, "influence", 0.0, 0.6)
	tw.tween_callback(func(): Ragdoll.stop(ragdoll))
	_scare = 4.0
	var away := global_position - (_player.global_position if _player else global_position + Vector3.FORWARD)
	away.y = 0
	agent.target_position = global_position + away.normalized() * 12.0
	_state = "flee"

func _play(clip: String, blend := 0.35) -> void:
	if clip == _clip:
		return
	_clip = clip
	anim.play(clip, blend)

func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player")

## Veer swung his sword at `at`: anyone close runs off for a bit.
func alarm(at: Vector3) -> void:
	if _state == "down":
		return
	if global_position.distance_to(at) < 7.0:
		_scare = 2.5
		var away := (global_position - at)
		away.y = 0
		agent.target_position = global_position + away.normalized() * 8.0
		_state = "flee"

func _physics_process(dt: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * dt
	else:
		velocity.y = -0.5
	var hv := Vector3.ZERO
	var near_player := _player != null and global_position.distance_to(_player.global_position) < 2.6
	_scare = maxf(0.0, _scare - dt)
	# nightfall: go home and stay in behind the door's mantra until morning
	var nt := _night()
	if nt > 0.6 and nav_ready and not _state in ["home", "inside", "down"]:
		_set_pot(false)
		agent.target_position = home_door
		_state = "home"
	elif nt < 0.25 and _state == "inside":
		visible = true
		$CollisionShape3D.disabled = false
		global_position = home_out
		_state = "idle"
		_wait = _rng.randf_range(1.0, 5.0)
	if foot_ik:
		foot_ik.look_target = _player if near_player or (_player and global_position.distance_to(_player.global_position) < 5.0) else null
		foot_ik.look_weight = 1.0
	match _state:
		"inside":
			velocity = Vector3.ZERO
			return
		"home":
			if agent.is_navigation_finished() or Vector2(global_position.x - home_door.x, global_position.z - home_door.z).length() < 1.1:
				visible = false
				$CollisionShape3D.disabled = true
				_state = "inside"
				return
			var nx := agent.get_next_path_position() - global_position
			nx.y = 0
			if nx.length() > 0.05:
				var raid := nt > 0.85
				hv = nx.normalized() * (FLEE_SPEED if raid else WALK_SPEED * 1.4)
				_face(global_position + nx, dt * 6.0)
				_play("run" if raid else "walk")
		"down":
			_down -= dt
			velocity = Vector3.ZERO
			if _down <= 0.0:
				_get_up()
			return
		"idle", "talk", "work":
			_wait -= dt
			if near_player and _scare <= 0.0 and not _hold in ["pound", "draw", "sweep"]:
				_face(_player.global_position, dt * 4.0)
				_play("talk")
			elif not near_player:
				_play(_hold)
			if _wait <= 0.0 and nav_ready and not near_player:
				_next_task()
		"walk", "flee":
			if agent.is_navigation_finished() or (_state == "flee" and _scare <= 0.0):
				var was_flee := _state == "flee"
				_state = "idle" if was_flee else ("talk" if _act == "talk" else "work" if _act != "idle" else "idle")
				_hold = "idle" if was_flee else _act
				_play(_hold)
				_wait = 2.0 if was_flee else _act_t
				if job == "water" and _act == "idle":
					_set_pot(false)
				if _act == "draw":
					_face(WELL, 1.0)
				elif _act == "work" and job == "fire":
					_face(FIRE, 1.0)
			else:
				var nxt := agent.get_next_path_position()
				var d := nxt - global_position
				d.y = 0
				if d.length() > 0.05:
					var sp := FLEE_SPEED if _state == "flee" else WALK_SPEED
					hv = d.normalized() * sp
					_face(global_position + d, dt * 6.0)
				_play("run" if _state == "flee" else _walk_clip)
				anim.speed_scale = 1.0
	if _state != "walk" and _state != "flee":
		anim.speed_scale = 1.0
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()

func _face(at: Vector3, k: float) -> void:
	var d := at - global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	var yaw := atan2(d.x, d.z)       # the model faces +z
	rotation.y = lerp_angle(rotation.y, yaw, clampf(k, 0.0, 1.0))
