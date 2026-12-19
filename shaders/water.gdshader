// River and pool water: flows along UV.y (metres downstream), refracts what is under it,
// gets deeper/darker with real depth, foams at the banks and where COLOR.r says it is churned.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, depth_draw_always;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_n1 : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_n2 : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_col : source_color = vec3(0.36, 0.5, 0.42);
uniform vec3 deep_col : source_color = vec3(0.05, 0.13, 0.13);
uniform float flow_speed = 1.4;

varying float churn;

void vertex() {
	churn = COLOR.r;
}

void fragment() {
	float spd = flow_speed * (1.0 + churn * 2.5);
	vec2 uv = UV;
	vec2 a = vec2(uv.x * 0.11, uv.y * 0.07 - TIME * spd * 0.07);
	vec2 b = vec2(uv.x * 0.23 + 0.31, uv.y * 0.16 - TIME * spd * 0.15);
	vec3 n1 = texture(wave_n1, a).xyz;
	vec3 n2 = texture(wave_n2, b).xyz;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = 0.55 + churn * 0.8;

	// real water depth from the depth buffer
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_z = -vp.z / vp.w;
	float wd = max(scene_z - (-VERTEX.z), 0.0);

	vec2 off = (NORMAL_MAP.xy * 2.0 - 1.0) * 0.025 * clamp(wd, 0.0, 1.0);
	// don't refract things in front of the water
	float d2 = texture(depth_tex, SCREEN_UV + off).r;
	vec4 vp2 = INV_PROJECTION_MATRIX * vec4((SCREEN_UV + off) * 2.0 - 1.0, d2, 1.0);
	if (-vp2.z / vp2.w < -VERTEX.z) off = vec2(0.0);
	vec3 under = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;

	float murk = 1.0 - exp(-wd * 0.55);
	vec3 col = mix(under * shallow_col * 1.6, deep_col, murk);

	// foam: banks (shallow) + churned water by the falls, broken up by moving noise
	float fn = texture(noise_tex, vec2(uv.x * 0.18, uv.y * 0.09 - TIME * spd * 0.09)).r;
	float fn2 = texture(noise_tex, vec2(uv.x * 0.41 + 0.5, uv.y * 0.2 - TIME * spd * 0.2)).g;
	float edge = 1.0 - smoothstep(0.0, 0.45, wd);
	// soft broken foam at the banks (no continuous white line), more where the water is churned
	float foam = smoothstep(0.7, 0.92, (fn * 0.6 + fn2 * 0.4) + edge * 0.2 + churn * 0.3) * max(edge * 0.45, churn * 0.9);
	foam = clamp(foam, 0.0, 1.0);

	ALBEDO = mix(vec3(0.0), vec3(0.88, 0.9, 0.86), foam);
	EMISSION = col * (1.0 - foam);
	ROUGHNESS = mix(0.04, 0.7, foam);
	SPECULAR = 0.55;
	METALLIC = 0.0;
	ALPHA = 1.0;
}
