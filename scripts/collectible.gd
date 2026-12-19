extends Area3D
## A collectible: glows and bobs, shows "E — Collect" when Veer is close, and adds itself to Game.inventory.
## Swap the look by giving it a `model` scene; `item_id` / `item_name` say what it is.

@export var item_id := "relic"
@export var item_name := "Relic"
@export var model: PackedScene
@export var glow := Color(1.0, 0.75, 0.3)

var _t := randf() * TAU
var _visual: Node3D
var _near := false

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 1.3
	shape.shape = s
	add_child(shape)
	if model:
		_visual = model.instantiate()
	else:
		_visual = MeshInstance3D.new()
		var m := SphereMesh.new()
		m.radius = 0.12
		m.height = 0.24
		_visual.mesh = m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = glow
		mat.emission_enabled = true
		mat.emission = glow
		mat.emission_energy_multiplier = 3.0
		_visual.material_override = mat
	add_child(_visual)
	body_entered.connect(func(b): if b.is_in_group("player"): _set_near(true))
	body_exited.connect(func(b): if b.is_in_group("player"): _set_near(false))

func _set_near(v: bool) -> void:
	_near = v
	Game.show_prompt(("E — Collect " + item_name) if v else "", self)

func _process(dt: float) -> void:
	_t += dt
	_visual.position.y = 0.12 + sin(_t * 2.0) * 0.06
	_visual.rotation.y += dt * 1.2
	if _near and Input.is_key_pressed(KEY_E):
		Game.collect(item_id, item_name)
		Game.show_prompt("", self)
		queue_free()
