extends CharacterBody3D
## Veer: third-person controller. WASD to move, Shift to sprint, Space to jump,
## mouse to look, left click = 5-hit sword combo, right click = heavy, F = kick, Shift tap = dash,
## C = roll (both dodge with i-frames and cancel a swing), E to collect, Esc to free the mouse.

@export var run_speed := 5.6        # matches the mocap stride (see browser CLAUDE.md)
@export var sprint_speed := 7.0
@export var accel := 10.0
@export var jump_velocity := 5.2
@export var mouse_sens := 0.0025
@export var hip_lift := 0.22        # Mixamo grounded the clips at the old ankle height; lift the model so the soles touch
@export var step_height := 0.42     # climb house steps and plinth edges up to this high

@onready var cam_pivot: Node3D = $CamPivot
@onready var spring: SpringArm3D = $CamPivot/SpringArm3D
@onready var model: Node3D = $Model

const RUN_CLIP_SPEED := 3.6         # stance-foot speed of the clips at playback 1.0 (m/s)
const SPRINT_CLIP_SPEED := 4.58
const LOOPS := ["combat_idle", "ss_idle", "run", "sprint", "run_back", "strafe_l", "strafe_r", "block_idle", "kneel_idle"]
const COMBO := ["high_attack", "cross_slash", "low_attack", "spin_attack", "power_slash"]
const HEAVY := "down_slash"
const KICK := "roundhouse"
const ATTACK_CLIPS := ["high_attack", "cross_slash", "low_attack", "spin_attack", "power_slash", "down_slash", "roundhouse"]
## per-clip: playback speed, hit reach, damage
const ATK := {
	"high_attack": [1.2, 1.5, 1.0], "cross_slash": [1.2, 1.6, 1.0], "low_attack": [1.25, 1.5, 1.0],
	"spin_attack": [1.15, 2.2, 1.5], "power_slash": [1.05, 1.9, 2.5], "down_slash": [1.0, 1.8, 3.0], "roundhouse": [1.2, 1.5, 1.0],
}
const JUMPS := ["jump", "run_jump"]

var ap: AnimationPlayer
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var yaw := 0.0
var pitch := -0.2
var cur := ""
var attacking := false
var combo_i := 0
var queued := false
var jump_held := false
var air_clip := ""
var land_t := 0.0
var atk_clip := ""
var atk_t := 0.0
var impact := {}            # clip -> measured impact time (fastest hand / foot), like the browser build
var dodging := 0.0
var dodge_dir := Vector3.ZERO
var iframe := 0.0
var stagger := 0.0
var _shift_t := -1.0
var _ghost_cd := 0.0
var foot_ik: SkeletonModifier3D

func _ready() -> void:
	add_to_group("player")
	model.position.y = hip_lift
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/characters/veer/veer_a.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/characters/veer/veer_n.jpg")
	mat.roughness_texture = load("res://assets/characters/veer/veer_r.jpg")
	for m in model.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_attach_sword()
	ap = model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in LOOPS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	for n in JUMPS:
		if ap.has_animation(n):
			_flatten_hips(ap.get_animation(n))
	ap.animation_finished.connect(_on_anim_finished)
	for n in ["hit", "hit_big", "roll", "dodge_back", "death", "get_up"] + ATTACK_CLIPS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_NONE
	_measure_impacts()
	_setup_foot_ik()
	spring.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	play("combat_idle")

## The jump clips lift the hips themselves; physics already lifts the body, so keep the hips at the clip's start height.
func _flatten_hips(a: Animation) -> void:
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with("mixamorigHips"):
			if a.track_get_key_count(t) == 0:
				return
			var y0: float = a.track_get_key_value(t, 0).y
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				a.track_set_key_value(t, k, Vector3(v.x, min(v.y, y0), v.z))

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * mouse_sens
		pitch = clamp(pitch - e.relative.y * mouse_sens, -1.1, 0.45)
	elif e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseButton and e.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif e.button_index == MOUSE_BUTTON_LEFT:
			attack()
		elif e.button_index == MOUSE_BUTTON_RIGHT and not attacking and is_on_floor() and dodging <= 0.0:
			_start_attack(HEAVY)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_C:
			_dodge(true)
		elif e.keycode == KEY_F and not attacking and is_on_floor() and dodging <= 0.0:
			_start_attack(KICK)

func play(n: String, blend := 0.18, speed := 1.0) -> void:
	if cur != n:
		ap.play(n, blend)
		cur = n
	ap.speed_scale = speed

func attack() -> void:
	if not is_on_floor() or dodging > 0.0 or stagger > 0.0:
		return
	if attacking:
		queued = true          # pressed during a swing: chain the next hit
		return
	combo_i = 0
	_start_attack(COMBO[0])

func _start_attack(clip: String) -> void:
	attacking = true
	atk_clip = clip
	atk_t = 0.0
	cur = ""
	play(clip, 0.08, ATK[clip][0])
	_swing(clip)

func _on_anim_finished(n: String) -> void:
	if n == atk_clip and attacking:
		if queued and n in COMBO and combo_i < COMBO.size() - 1:
			queued = false
			combo_i += 1
			_start_attack(COMBO[combo_i])
		else:
			attacking = false
			queued = false
			combo_i = 0
			atk_clip = ""
	elif n in ["hit", "hit_big"]:
		stagger = 0.0

## Find each attack's impact moment: the frame where the right hand (or foot, for kicks) moves fastest.
func _measure_impacts() -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for clip in ATTACK_CLIPS:
		if not ap.has_animation(clip):
			continue
		var bone := skel.find_bone("mixamorigRightFoot" if clip in ["roundhouse", "kick"] else "mixamorigRightHand")
		var a := ap.get_animation(clip)
		ap.play(clip)
		var best := 0.0
		var best_t := a.length * 0.4
		var prev := Vector3.ZERO
		var t := 0.0
		var k := 0
		while t < a.length * 0.85:
			ap.seek(t, true)
			var p := skel.get_bone_global_pose(bone).origin
			if k > 0:
				var v := (p - prev).length()
				if v > best and t > a.length * 0.15:
					best = v
					best_t = t
			prev = p
			t += 1.0 / 30.0
			k += 1
		impact[clip] = best_t
	ap.stop()

func _setup_foot_ik() -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	foot_ik = preload("res://scripts/anim/foot_ik.gd").new()
	foot_ik.name = "FootIK"
	skel.add_child(foot_ik)
	foot_ik.configure([["mixamorigLeftUpLeg", "mixamorigLeftLeg", "mixamorigLeftFoot", 0.0],
		["mixamorigRightUpLeg", "mixamorigRightLeg", "mixamorigRightFoot", 0.0]], "mixamorigHips", 0.1, self)
	foot_ik.forward_axis = Vector3(0, 0, 1)
	foot_ik.facing = model

## Dash (Shift tap) / roll (C): a burst along the input (or backwards), i-frames, afterimages.
## Works out of a swing too: dodging cancels the attack.
func _dodge(roll: bool) -> void:
	if dodging > 0.0 or not is_on_floor():
		return
	if attacking and atk_t < 0.18:
		return                     # the very start of a swing is committed
	attacking = false
	queued = false
	combo_i = 0
	atk_clip = ""
	trail.emitting = false
	var inp := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if inp.length() > 0.0:
		dodge_dir = (Basis(Vector3.UP, yaw) * Vector3(inp.x, 0.0, inp.y)).normalized()
	else:
		dodge_dir = -Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y))
	var clip := "roll" if roll or inp.length() > 0.0 else "dodge_back"
	if clip == "roll":
		model.rotation.y = atan2(dodge_dir.x, dodge_dir.z)
	dodging = 0.55 if clip == "roll" else 0.38
	iframe = 0.42 if clip == "roll" else 0.3
	cur = ""
	play(clip, 0.06, 1.35 if clip == "roll" else 1.5)
	var cam := spring.get_child(0) as Camera3D
	if cam:
		var tw := create_tween()
		tw.tween_property(cam, "fov", cam.fov + 8.0, 0.08)
		tw.tween_property(cam, "fov", cam.fov, 0.35)
	_ghost()

## Purple afterimage of Veer's current pose, fading over 0.4 s (the browser build's ghost()).
func _ghost() -> void:
	if _ghost_cd > 0.0:
		return
	_ghost_cd = 0.05
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.skin == null or not (mi.mesh is ArrayMesh):
			continue                   # only the skinned body: the sword and the trail are not baked
		var baked := mi.bake_mesh_from_current_skeleton_pose()
		if baked == null:
			continue
		var g := MeshInstance3D.new()
		g.mesh = baked
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.no_depth_test = false
		gm.albedo_color = Color(0.6, 0.48, 1.0, 0.32)
		g.material_override = gm
		get_tree().current_scene.add_child(g)
		g.global_transform = mi.global_transform
		var tw := g.create_tween()
		tw.tween_property(gm, "albedo_color:a", 0.0, 0.4)
		tw.tween_callback(g.queue_free)

func _physics_process(dt: float) -> void:
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	atk_t += dt
	iframe = maxf(0.0, iframe - dt)
	_ghost_cd -= dt
	stagger = maxf(0.0, stagger - dt)
	if foot_ik:
		var want := 1.0 if is_on_floor() and dodging <= 0.0 else 0.0
		foot_ik.ik_weight = lerpf(foot_ik.ik_weight, want, 1.0 - exp(-12.0 * dt))
	if dodging > 0.0:
		dodging -= dt
		var k := clampf(dodging / 0.45, 0.0, 1.0)
		var sp := 11.0 * k + 2.0
		velocity.x = dodge_dir.x * sp
		velocity.z = dodge_dir.z * sp
		if not is_on_floor():
			velocity.y -= gravity * dt
		move_and_slide()
		if dodging > 0.12:
			_ghost()
		return
	var inp := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	var dir := Vector3.ZERO
	if inp.length() > 0.0:
		dir = (Basis(Vector3.UP, yaw) * Vector3(inp.x, 0.0, inp.y)).normalized()
	# Shift: a tap dashes, holding it sprints
	var shift := Input.is_key_pressed(KEY_SHIFT)
	if shift and _shift_t < 0.0:
		_shift_t = 0.0
		_dodge(false)
		if dodging > 0.0:
			return
	elif shift:
		_shift_t += dt
	else:
		_shift_t = -1.0
	var sprint := shift and _shift_t > 0.25
	var target := 0.0
	if stagger > 0.0:
		dir = Vector3.ZERO
	if dir != Vector3.ZERO and not attacking:
		target = sprint_speed if sprint else run_speed
	var hv := Vector3(velocity.x, 0.0, velocity.z).lerp(dir * target, 1.0 - exp(-accel * (dt if is_on_floor() else dt * 0.35)))
	velocity.x = hv.x
	velocity.z = hv.z
	var space := Input.is_key_pressed(KEY_SPACE)
	var was_floor := is_on_floor()
	if was_floor:
		if space and not jump_held and not attacking:
			velocity.y = jump_velocity
			_start_jump(hv.length())
	else:
		velocity.y -= gravity * dt
	jump_held = space
	move_and_slide()
	_step_up(hv)
	if not was_floor and is_on_floor():
		land_t = 0.12             # brief settle on landing

	var s := hv.length()
	if s > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(hv.x, hv.z), 1.0 - exp(-12.0 * dt))
	if attacking:
		return
	if not is_on_floor():
		return                     # the jump clip plays out, timed to the airtime
	land_t -= dt
	if s > 4.0:
		play("sprint", 0.2 if land_t <= 0.0 else 0.1, clamp(s / SPRINT_CLIP_SPEED, 0.7, 1.55))
	elif s > 0.3:
		play("run", 0.2, clamp(s / RUN_CLIP_SPEED, 0.5, 1.4))
	else:
		play("combat_idle", 0.25)

## Pick the standing or running jump and stretch it to the real airtime, starting past the take-off crouch.
func _start_jump(speed: float) -> void:
	air_clip = "run_jump" if speed > 2.0 else "jump"
	if not ap.has_animation(air_clip):
		return
	var a := ap.get_animation(air_clip)
	var airtime := 2.0 * jump_velocity / gravity
	var skip := a.length * 0.25
	cur = air_clip
	ap.play(air_clip, 0.1)
	ap.seek(skip, true)
	ap.speed_scale = clamp((a.length - skip) / airtime, 0.6, 2.0)

## Step up onto low ledges (house steps, plinths) instead of stopping against them.
func _step_up(hv: Vector3) -> void:
	if not is_on_floor() or hv.length() < 0.5:
		return
	var blocked := false
	for i in get_slide_collision_count():
		if absf(get_slide_collision(i).get_normal().y) < 0.35:
			blocked = true
			break
	if not blocked:
		return
	var up := Vector3(0, step_height, 0)
	var fwd := hv.normalized() * 0.3
	if test_move(global_transform, up):
		return
	var raised := global_transform.translated(up)
	if test_move(raised, fwd):
		return
	global_position += up + fwd
	apply_floor_snap()


# ---------------------------------------------------------------- the talwar

var sword: Node3D

## Veer's talwar in his right hand (a BoneAttachment3D on the Mixamo hand bone).
func _attach_sword() -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var att := BoneAttachment3D.new()
	att.bone_name = "mixamorigRightHand"
	skel.add_child(att)
	sword = preload("res://scripts/sword.gd").new()
	sword.name = "Talwar"
	# grip sits in the palm; the blade runs out past the thumb (tuned with screenshots)
	sword.position = sword_offset
	sword.rotation = sword_rotation
	att.add_child(sword)
	var gs := att.global_transform.basis.get_scale().x
	sword.scale = Vector3.ONE / maxf(gs, 0.0001)
	trail = preload("res://scripts/vfx/sword_trail.gd").new()
	trail.name = "SwordTrail"
	add_child(trail)
	trail.setup(sword.base_marker, sword.tip_marker)

## Same grip as the browser build (checked there in the rig test): the grip sits 8.5 cm up the
## hand bone, in the fist, and the blade runs along the hand's -Z, out past the thumb.
@export var sword_offset := Vector3(0.0, 0.085, 0.0)
@export var sword_rotation := Vector3(deg_to_rad(-90.0), 0.0, 0.0)
var trail: MeshInstance3D
var trauma := 0.0
const HitFx := preload("res://scripts/vfx/hit_fx.gd")
## per combo hit: trail core / edge colours (gold, saffron fire, astra blue)
const COMBO_FX := [[Color(1.0, 0.92, 0.7), Color(1.0, 0.55, 0.15)], [Color(1.0, 0.8, 0.5), Color(0.95, 0.25, 0.08)], [Color(0.85, 0.95, 1.0), Color(0.25, 0.55, 1.0)]]

## A swing lands at the clip's measured impact: hit whatever is in front of Veer, scare villagers.
func _swing(clip: String) -> void:
	var fx: Array = COMBO_FX[combo_i % COMBO_FX.size()] if clip != HEAVY else [Color(1.0, 0.85, 0.6), Color(1.0, 0.3, 0.05)]
	trail.set_colors(fx[0], fx[1])
	var spd: float = ATK[clip][0]
	var hit_t: float = impact.get(clip, 0.35) / spd
	await get_tree().create_timer(maxf(hit_t - 0.16, 0.02)).timeout
	if atk_clip != clip:
		return
	if clip != KICK:
		trail.emitting = true
	await get_tree().create_timer(0.16).timeout
	if atk_clip != clip:
		trail.emitting = false
		return
	get_tree().create_timer(0.2).timeout.connect(func(): trail.emitting = false)
	var reach: float = ATK[clip][1]
	var fwd := Vector3(sin(model.rotation.y), 0.0, cos(model.rotation.y))
	var centre := global_position + fwd * (reach * 0.8) + Vector3.UP * 0.9
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = reach
	q.shape = sph
	q.transform = Transform3D(Basis(), centre)
	q.exclude = [get_rid()]
	var hits := get_world_3d().direct_space_state.intersect_shape(q, 16)
	var landed := false
	var done := {}
	for h in hits:
		var c: Object = h.collider
		if c is PhysicalBone3D:        # a ragdoll limb: hit the character that owns it
			var owner_n: Node = c as Node
			while owner_n and not (owner_n.is_in_group("villager") or owner_n.is_in_group("enemy")):
				owner_n = owner_n.get_parent()
			c = owner_n
		if c == null or done.has(c):
			continue
		done[c] = true
		if c is Node and ((c as Node).is_in_group("breakable") or (c as Node).is_in_group("villager") or (c as Node).is_in_group("enemy")):
			c.hit(ATK[clip][2] if (c as Node).is_in_group("enemy") else 1.0, global_position)
			landed = true
			var at: Vector3 = (c as Node3D).global_position + Vector3.UP * 1.0
			HitFx.sparks(get_tree().current_scene, at, at - global_position, fx[1])
	if landed:
		trauma = minf(1.0, trauma + (0.35 if clip in COMBO.slice(0, 3) else 0.6))
		_hitstop(0.06 if clip in COMBO.slice(0, 3) else 0.1)
	var vill := get_tree().get_first_node_in_group("villagers")
	if vill:
		vill.alarm(centre)


## Freeze-frame on impact so the hit reads.
func _hitstop(t: float) -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(t, true, false, true).timeout
	Engine.time_scale = 1.0

## Camera shake: offset = max * trauma^2 * noise, trauma decays (the trauma-squared rule).
func _process(dt: float) -> void:
	var cam := spring.get_child(0) as Camera3D
	if cam == null:
		return
	trauma = maxf(0.0, trauma - dt * 1.8)
	var sq := trauma * trauma
	var t := Time.get_ticks_msec() * 0.001
	cam.h_offset = 0.18 * sq * sin(t * 47.0)
	cam.v_offset = 0.14 * sq * sin(t * 59.0 + 1.3)

## Struck by an enemy: lose health, get knocked back, the camera jolts.
func take_hit(dmg: float, from: Vector3) -> void:
	if iframe > 0.0:
		_perfect_dodge()
		return
	Game.damage(dmg)
	if Game.hp > 0.0:
		attacking = false
		atk_clip = ""
		trail.emitting = false
		stagger = 0.45 if dmg < 20.0 else 0.9
		cur = ""
		play("hit" if dmg < 20.0 else "hit_big", 0.05, 1.3)
	var away := global_position - from
	away.y = 0
	velocity += away.normalized() * 6.0 + Vector3.UP * 2.5
	trauma = minf(1.0, trauma + 0.7)
	HitFx.sparks(get_tree().current_scene, global_position + Vector3.UP * 1.2, away, Color(0.9, 0.15, 0.1), 18)
	if Game.hp <= 0.0:
		_fallen()

## Dodged through an attack at the last moment: time slows, more ghosts.
func _perfect_dodge() -> void:
	if Engine.time_scale < 1.0:
		return
	Game.toast("PERFECT DODGE")
	for i in 3:
		_ghost_cd = 0.0
		_ghost()
	Engine.time_scale = 0.35
	await get_tree().create_timer(0.6, true, false, true).timeout
	Engine.time_scale = 1.0

## Veer falls: a moment later he wakes at the village shrine tree, healed, and gets up.
func _fallen() -> void:
	set_physics_process(false)
	cur = ""
	play("death", 0.1)
	await get_tree().create_timer(2.8).timeout
	global_position = Vector3(0, 1.0, 18.0)
	velocity = Vector3.ZERO
	Game.heal_full()
	cur = ""
	play("get_up", 0.0)
	await get_tree().create_timer(1.2).timeout
	cur = ""
	set_physics_process(true)
