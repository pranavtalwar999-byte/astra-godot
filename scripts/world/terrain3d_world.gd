extends Node3D
## The valley floor drawn by Terrain3D (addons/terrain_3d, github.com/TokisanGames/Terrain3D):
## clipmap LOD terrain with its own collision, fed from the same bake (heights.bin) plus
## tools/bake_terrain3d.py's control map (meadow / red dirt / rock) and colour map.
## Used when the Terrain3D extension is installed and Landscape.USE_TERRAIN3D is on; the coarse
## mountain ring and the rivers stay as before.

const T3D := "res://assets/world/t3d/"
var terrain: Node3D

static func available() -> bool:
	return ClassDB.class_exists("Terrain3D")

func build(heights: PackedFloat32Array, n: int) -> bool:
	if not available():
		return false
	terrain = ClassDB.instantiate("Terrain3D")
	terrain.name = "Terrain3D"
	add_child(terrain)
	terrain.set("region_size", 256)
	terrain.set("vertex_spacing", 1.0)
	terrain.set("mesh_lods", 7)
	terrain.set("mesh_size", 48)
	# textures: 0 meadow, 1 red dirt, 2 rock
	var assets = ClassDB.instantiate("Terrain3DAssets")
	var names := ["meadow", "dirt", "rock"]
	var scales := [0.16, 0.25, 0.075]
	for i in names.size():
		var ta = ClassDB.instantiate("Terrain3DTextureAsset")
		ta.set("name", names[i])
		ta.set("albedo_texture", load(T3D + "tex_%s_ah.png" % names[i]))
		ta.set("normal_texture", load(T3D + "tex_%s_nr.png" % names[i]))
		ta.set("uv_scale", scales[i])
		ta.set("detiling_rotation", 0.3)
		assets.call("set_texture_asset", i, ta)
	terrain.set("assets", assets)
	var mat = terrain.get("material")
	if mat:
		mat.set("auto_shader_enabled", false)
		mat.set("show_checkered", false)
	# images
	var himg := Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
	var cbytes := FileAccess.get_file_as_bytes(T3D + "control.bin")
	var cimg := Image.create_from_data(n, n, false, Image.FORMAT_RF, cbytes)   # uint bits stored in float
	var col: Image = (load(T3D + "color.png") as Texture2D).get_image()
	col.convert(Image.FORMAT_RGBA8)
	var data = terrain.get("data")
	var half := float(n / 2)
	data.call("import_images", [himg, cimg, col], Vector3(-half, 0.0, -half), 0.0, 1.0)
	terrain.set("collision_mode", 0)       # our HeightMapShape3D (landscape.gd) stays the collision
	return true
