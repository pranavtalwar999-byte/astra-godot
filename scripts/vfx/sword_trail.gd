extends MeshInstance3D
## Blade trail: samples the blade's base and tip every frame while `emitting`, keeps the last
## ~0.16 s and draws them as a ribbon (shaders/slash_trail.gdshader). Colour per combo hit.

var base: Node3D
var tip: Node3D
var emitting := false
var life := 0.16
var _pts: Array = []          # [time, base_pos, tip_pos]
var _im := ImmediateMesh.new()
var _mat: ShaderMaterial
var _t := 0.0

func setup(b: Node3D, t: Node3D) -> void:
	base = b
	tip = t
	top_level = true
	global_transform = Transform3D()
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/slash_trail.gdshader")
	_mat.set_shader_parameter("streak_noise", load("res://assets/textures/wind_noise.png"))
	material_override = _mat

func set_colors(core: Color, edge: Color) -> void:
	_mat.set_shader_parameter("core", core)
	_mat.set_shader_parameter("edge", edge)

func _process(dt: float) -> void:
	_t += dt
	global_transform = Transform3D()
	if emitting and base and tip:
		var b := base.global_position
		var tp := tip.global_position
		# sub-sample between frames so fast swings stay a smooth arc
		if _pts.size() > 0:
			var last: Array = _pts[_pts.size() - 1]
			var steps := clampi(int((tp - last[2]).length() / 0.12), 0, 6)
			for i in steps:
				var f := float(i + 1) / float(steps + 1)
				_pts.append([lerpf(last[0], _t, f), (last[1] as Vector3).lerp(b, f), (last[2] as Vector3).lerp(tp, f)])
		_pts.append([_t, b, tp])
	while _pts.size() > 0 and _t - float(_pts[0][0]) > life:
		_pts.pop_front()
	_im.clear_surfaces()
	if _pts.size() < 2:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(_pts.size() - 1, -1, -1):
		var p: Array = _pts[i]
		var age := clampf((_t - float(p[0])) / life, 0.0, 1.0)
		_im.surface_set_color(Color(1, 1, 1, 1))
		_im.surface_set_uv(Vector2(age, 0.0))
		_im.surface_add_vertex(p[1])
		_im.surface_set_uv(Vector2(age, 1.0))
		_im.surface_add_vertex(p[2])
	_im.surface_end()
