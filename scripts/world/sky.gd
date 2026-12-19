extends RefCounted
## Golden-hour sky and sun: custom sky shader with drifting clouds (FastNoiseLite textures),
## a low warm sun from the south-west so the village, temple and falls catch long light,
## sky-lit ambient, gentle volumetric haze for light shafts.

static func apply(env: Environment, sun: DirectionalLight3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sky.gdshader")
	mat.set_shader_parameter("cloud_noise", _noise(7, 0.006, 6, 512))
	mat.set_shader_parameter("cloud_detail", _noise(19, 0.02, 4, 256))
	# cooler than before: warm late-afternoon, not orange sunset
	mat.set_shader_parameter("zenith_col", Color(0.2, 0.4, 0.72))
	mat.set_shader_parameter("horizon_col", Color(0.9, 0.82, 0.72))
	mat.set_shader_parameter("sun_col", Color(1.0, 0.9, 0.74))
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_light_color = Color(0.8, 0.8, 0.8)
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0007
	env.volumetric_fog_enabled = false   # the haze washed the colours out and cost ~3 ms
	env.volumetric_fog_density = 0.0015
	env.volumetric_fog_albedo = Color(1.0, 0.92, 0.82)
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	# screen-space reflections: water, brass, polished temple stone and wet flagstones pick up the scene
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	# sun low in the south-west (about 24 deg up), light travelling north-east
	var travel := Vector3(0.55, -0.42, -0.72).normalized()
	sun.global_transform = Transform3D(Basis.looking_at(travel, Vector3.UP), Vector3(0, 50, 0))
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.light_energy = 2.3
	sun.light_volumetric_fog_energy = 1.6
	sun.shadow_blur = 1.2

static func _noise(seed: int, freq: float, octaves: int, size: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_PERLIN
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.generate_mipmaps = true
	return t
