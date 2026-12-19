extends Node3D
## Test scene: Veer with his textures, playing a mocap clip in a loop.

@export var clip := "sprint"

func _ready() -> void:
	var veer := $Veer
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/characters/veer/veer_a.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/characters/veer/veer_n.jpg")
	mat.roughness_texture = load("res://assets/characters/veer/veer_r.jpg")
	mat.roughness = 1.0
	for m in veer.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mat
	var ap: AnimationPlayer = veer.find_children("*", "AnimationPlayer", true, false)[0]
	print("Veer animations: ", ap.get_animation_list())
	var a := ap.get_animation(clip)
	if a:
		a.loop_mode = Animation.LOOP_LINEAR
		ap.play(clip)
