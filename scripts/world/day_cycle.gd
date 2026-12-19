extends Node
## Day and night: the sun climbs from the east, crosses the southern sky and sets in the west;
## the sky, fog, ambient light and clouds follow it; after dusk the moon takes over, stars come
## out and every lamp and lantern in the village lights (group "night_lamp").
## Keys: T = time runs 40x while held, [ / ] = an hour back / forward.

@export var hour := 16.5                 # start in the late afternoon
@export var day_minutes := 16.0          # real minutes for a full 24 h
var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ShaderMaterial
var night := 0.0
var lamps_on := 0.0

## hour -> [zenith, horizon, sun colour, sun energy, fog light]
const KEYS := [
	[0.0, Color(0.01, 0.015, 0.04), Color(0.03, 0.045, 0.08), Color(0.65, 0.72, 0.9), 0.0, Color(0.05, 0.07, 0.12)],
	[4.8, Color(0.01, 0.015, 0.04), Color(0.04, 0.05, 0.09), Color(0.65, 0.72, 0.9), 0.0, Color(0.06, 0.08, 0.12)],
	[5.8, Color(0.12, 0.16, 0.32), Color(0.85, 0.5, 0.38), Color(1.0, 0.6, 0.38), 0.6, Color(0.55, 0.42, 0.4)],
	[7.5, Color(0.2, 0.38, 0.7), Color(0.88, 0.8, 0.72), Color(1.0, 0.86, 0.7), 1.9, Color(0.75, 0.74, 0.72)],
	[12.0, Color(0.17, 0.4, 0.8), Color(0.75, 0.84, 0.92), Color(1.0, 0.97, 0.92), 2.6, Color(0.78, 0.82, 0.86)],
	[16.5, Color(0.2, 0.4, 0.72), Color(0.9, 0.82, 0.72), Color(1.0, 0.9, 0.78), 2.3, Color(0.8, 0.8, 0.8)],
	[18.2, Color(0.15, 0.22, 0.45), Color(1.0, 0.55, 0.32), Color(1.0, 0.62, 0.38), 1.2, Color(0.75, 0.5, 0.4)],
	[19.2, Color(0.035, 0.05, 0.12), Color(0.3, 0.17, 0.18), Color(0.9, 0.45, 0.3), 0.0, Color(0.15, 0.12, 0.14)],
	[20.5, Color(0.01, 0.015, 0.04), Color(0.03, 0.045, 0.08), Color(0.65, 0.72, 0.9), 0.0, Color(0.05, 0.07, 0.12)],
	[24.0, Color(0.01, 0.015, 0.04), Color(0.03, 0.045, 0.08), Color(0.65, 0.72, 0.9), 0.0, Color(0.05, 0.07, 0.12)],
]

func setup(e: Environment, s: DirectionalLight3D) -> void:
	env = e
	sun = s
	sky_mat = env.sky.sky_material as ShaderMaterial
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.55, 0.66, 0.92)
	moon.light_energy = 0.0
	moon.shadow_enabled = true
	moon.shadow_blur = 2.0
	moon.directional_shadow_max_distance = 80.0
	moon.visible = false
	add_child(moon)
	moon.global_transform = Transform3D(Basis.looking_at(-Vector3(0.35, 0.8, -0.45).normalized(), Vector3.UP), Vector3(0, 60, 0))
	_apply()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_BRACKETRIGHT:
			hour = fmod(hour + 1.0, 24.0)
		elif e.keycode == KEY_BRACKETLEFT:
			hour = fmod(hour + 23.0, 24.0)

func _process(dt: float) -> void:
	var speed := 24.0 / (day_minutes * 60.0)
	if Input.is_key_pressed(KEY_T):
		speed *= 40.0
	hour = fmod(hour + dt * speed, 24.0)
	_apply()

func _sample(h: float) -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h >= a[0] and h <= b[0]:
			var f: float = smoothstep(0.0, 1.0, (h - a[0]) / maxf(b[0] - a[0], 0.001))
			return [(a[1] as Color).lerp(b[1], f), (a[2] as Color).lerp(b[2], f), (a[3] as Color).lerp(b[3], f),
				lerpf(a[4], b[4], f), (a[5] as Color).lerp(b[5], f)]
	var k: Array = KEYS[0]
	return [k[1], k[2], k[3], k[4], k[5]]

func _apply() -> void:
	var k := _sample(hour)
	# sun position: east (+x) at 6:00, high in the south (+z) at noon, west (-x) at 18:00
	var t := (hour - 6.0) / 12.0 * PI
	var sun_pos := Vector3(cos(t), sin(t) * 0.88, 0.42 + 0.2 * sin(t)).normalized()
	var up_ok := sun_pos.y > -0.05
	night = 1.0 - smoothstep(-0.12, 0.08, sun_pos.y)
	if up_ok:
		sun.global_transform = Transform3D(Basis.looking_at(-sun_pos, Vector3.UP), Vector3(0, 50, 0))
	sun.visible = up_ok and k[3] > 0.01
	sun.light_color = k[2]
	sun.light_energy = k[3]
	moon.visible = night > 0.5
	moon.light_energy = 0.45 * night
	sky_mat.set_shader_parameter("zenith_col", k[0])
	sky_mat.set_shader_parameter("horizon_col", k[1])
	sky_mat.set_shader_parameter("sun_col", k[2] if night < 0.5 else Color(0.75, 0.8, 0.95))
	sky_mat.set_shader_parameter("disc_gain", lerpf(18.0, 2.5, night))
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("cloud_bright", lerpf(1.0, 0.07, night) * (0.6 + 0.4 * clampf(k[3] / 2.0, 0.0, 1.0)) if night < 0.99 else 0.07)
	env.fog_light_color = k[4]
	env.ambient_light_energy = lerpf(0.75, 0.45, night)
	env.ambient_light_sky_contribution = lerpf(1.0, 0.55, night)
	env.ambient_light_color = Color(0.1, 0.13, 0.24)
	env.tonemap_exposure = lerpf(1.0, 1.35, night)
	# lamps: on between dusk and dawn, with a candle flicker
	var dusk := smoothstep(17.8, 19.0, hour)
	var dawn := 1.0 - smoothstep(5.2, 6.6, hour)
	lamps_on = maxf(dusk, dawn) if (hour > 12.0) else dawn
	var tt := Time.get_ticks_msec() * 0.001
	for l in get_tree().get_nodes_in_group("night_lamp"):
		var li := l as Light3D
		var base: float = li.get_meta("base", 1.6)
		var ph: float = li.get_meta("ph", 0.0)
		var fl := 0.88 + 0.08 * sin(tt * 9.0 + ph) + 0.05 * sin(tt * 23.0 + ph * 1.7)
		li.light_energy = base * lamps_on * fl
		li.visible = lamps_on > 0.01
	for f in get_tree().get_nodes_in_group("lamp_flame"):
		(f as Node3D).visible = lamps_on > 0.05
	# door mantras glow through the night
	var glow := Color(0.85, 0.55, 0.25, 0.9).lerp(Color(2.4, 1.5, 0.6, 1.0), lamps_on)
	for lab in get_tree().get_nodes_in_group("mantra_label"):
		(lab as Label3D).modulate = glow
	for r in get_tree().get_nodes_in_group("mantra_ring"):
		var rm := (r as MeshInstance3D).material_override as StandardMaterial3D
		if rm:
			rm.emission_energy_multiplier = 1.6 * lamps_on

func clock_text() -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]
