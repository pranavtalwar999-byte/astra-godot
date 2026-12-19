extends Node3D
## Ghouls and pretas crouch at both ends of the bridge to the temple (the Vetala himself is not in
## this chapter). After dark a raid comes up from the river into the village: the villagers hide
## behind their door mantras, the raiders prowl, and they burn away at dawn.

const Enemy := preload("res://scripts/enemies/enemy.gd")

## [kind, x, z, scale, opts]
const SPAWNS := [
	["ghoul", -2.5, -95.0, 1.0, {"hp": 3.0, "damage": 10.0, "speed": 3.6, "aggro": 16.0}],
	["preta", 2.5, -99.0, 1.0, {"hp": 3.0, "damage": 10.0, "speed": 3.2, "aggro": 16.0, "eyes": Color(1.0, 0.45, 0.2)}],
	["ghoul", 1.5, -112.0, 1.05, {"hp": 4.0, "damage": 12.0, "speed": 3.6, "aggro": 18.0}],
	["preta", -2.0, -158.0, 1.0, {"hp": 3.0, "damage": 10.0, "speed": 3.2, "aggro": 16.0, "eyes": Color(1.0, 0.45, 0.2)}],
	["ghoul", 2.5, -165.0, 1.0, {"hp": 3.0, "damage": 10.0, "speed": 3.6, "aggro": 16.0}],
	["brute", -3.0, -170.0, 1.25, {"hp": 7.0, "damage": 18.0, "speed": 2.6, "aggro": 18.0, "eyes": Color(1.0, 0.3, 0.1), "rags": Color(0.12, 0.1, 0.1)}],
]

func spawn() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for sp in SPAWNS:
		# start just above the deck (the bridge's arches and guardian statues stand higher)
		var from := Vector3(sp[1], 5.0, sp[2])
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 30.0))
		var y: float = hit.position.y if not hit.is_empty() else 3.0
		var e: CharacterBody3D = Enemy.new()
		e.name = ("Vetala" if sp[4].get("boss", false) else str(sp[0]).capitalize())
		add_child(e)
		e.global_position = Vector3(sp[1], y + 0.2, sp[2])
		e.rotation.y = 0.0          # facing +z: back towards the village and the gopuram
		e.setup(sp[0], sp[3], sp[4])
		e.home = e.global_position


## [kind, scale, opts] for the night raid; they come in from the edges of the valley floor
const RAIDERS := [
	["ghoul", 1.0, {"hp": 3.0, "damage": 10.0, "speed": 3.6, "aggro": 18.0}],
	["preta", 1.0, {"hp": 3.0, "damage": 10.0, "speed": 3.3, "aggro": 18.0, "eyes": Color(1.0, 0.45, 0.2)}],
	["ghoul", 1.05, {"hp": 4.0, "damage": 12.0, "speed": 3.6, "aggro": 18.0}],
	["preta", 0.95, {"hp": 3.0, "damage": 10.0, "speed": 3.3, "aggro": 18.0, "eyes": Color(1.0, 0.45, 0.2)}],
	["brute", 1.2, {"hp": 7.0, "damage": 18.0, "speed": 2.7, "aggro": 16.0, "eyes": Color(1.0, 0.3, 0.1), "rags": Color(0.12, 0.1, 0.1)}],
]
var raid: Array = []
var _raid_on := false

func _process(_dt: float) -> void:
	var dc := get_tree().current_scene.get_node_or_null("DayCycle")
	if dc == null:
		return
	if not _raid_on and dc.night > 0.85 and dc.hour > 20.5:
		_raid_on = true
		_start_raid()
	elif _raid_on and dc.night < 0.4:
		_raid_on = false
		for e in raid:
			if is_instance_valid(e):
				e.burn()
		raid.clear()
		Game.toast("Dawn: the ghouls burn away", 3.0)

func _start_raid() -> void:
	Game.toast("The ghouls are coming. Villagers, inside!", 3.5)
	var space := get_world_3d().direct_space_state
	for i in RAIDERS.size():
		var sp: Array = RAIDERS[i]
		var a := float(i) / RAIDERS.size() * TAU + 0.4
		var at := Vector3(cos(a) * 62.0, 30.0, sin(a) * 58.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 60.0))
		var e: CharacterBody3D = Enemy.new()
		e.name = "Raider%d" % i
		add_child(e)
		e.global_position = (hit.position if not hit.is_empty() else Vector3(at.x, 0.0, at.z)) + Vector3.UP * 0.2
		e.setup(sp[0], sp[1], sp[2])
		e.raider = true
		e.home = Vector3(cos(a), 0, sin(a)) * 14.0       # walk in towards the plaza
		e.set("_state", "home")
		raid.append(e)
