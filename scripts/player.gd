extends CharacterBody3D
## Veer: third-person controller. WASD to move, Shift to sprint, Space to jump,
## mouse to look, left click for the 3-hit combo, E to collect, Esc to free the mouse.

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
const COMBO := ["high_attack", "cross_slash", "down_slash"]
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
	ap = model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in LOOPS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	for n in JUMPS:
		if ap.has_animation(n):
			_flatten_hips(ap.get_animation(n))
	ap.animation_finished.connect(_on_anim_finished)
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

func play(n: String, blend := 0.18, speed := 1.0) -> void:
	if cur != n:
		ap.play(n, blend)
		cur = n
	ap.speed_scale = speed

func attack() -> void:
	if not is_on_floor():
		return
	if attacking:
		queued = true          # pressed during a swing: chain the next hit
		return
	attacking = true
	cur = ""
	play(COMBO[combo_i], 0.08, 1.15)

func _on_anim_finished(n: String) -> void:
	if n in COMBO:
		if queued:
			queued = false
			combo_i = (combo_i + 1) % COMBO.size()
			cur = ""
			play(COMBO[combo_i], 0.08, 1.15)
		else:
			attacking = false
			combo_i = 0

func _physics_process(dt: float) -> void:
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	var inp := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	var dir := Vector3.ZERO
	if inp.length() > 0.0:
		dir = (Basis(Vector3.UP, yaw) * Vector3(inp.x, 0.0, inp.y)).normalized()
	var sprint := Input.is_key_pressed(KEY_SHIFT)
	var target := 0.0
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
