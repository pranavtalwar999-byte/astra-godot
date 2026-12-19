// Grass clumps (crossed cards from the Bermuda grass atlas), instanced. Bend with the gusts,
// flutter on their own, and lean away from Veer as he walks through.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/wind.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 player_pos = vec3(0.0, -1000.0, 0.0);
uniform float card_h = 0.7;

varying float vh;
varying float vg;

void vertex() {
	vec3 ip = MODEL_MATRIX[3].xyz;
	float s2 = dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	float h = clamp(VERTEX.y / card_h, 0.0, 1.0);
	vh = h;
	vec2 d = normalize(wind.xy);
	float g = wind_gust(ip.xz);
	vg = g;
	float flutter = sin(TIME * (2.2 + wind.z) + ip.x * 0.9 + ip.z * 0.7 + VERTEX.x * 3.0) * 0.5;
	float bend = wind.z * (0.15 + g * 0.9) + flutter * (0.06 + wind.z * 0.08);
	vec3 disp = vec3(d.x, 0.0, d.y) * bend * h * h * 0.55;
	// push away from the player
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 away = wp - player_pos;
	away.y = 0.0;
	float pd = length(away);
	float push = (1.0 - smoothstep(0.3, 1.1, pd)) * step(abs(wp.y - player_pos.y), 1.6);
	disp += normalize(away + vec3(0.001)) * push * h * 0.45;
	disp.y -= (length(disp.xz) * 0.35) * h;
	// world-space offset -> model space (instances are only yawed and uniformly scaled)
	VERTEX += (transpose(mat3(MODEL_MATRIX)) * disp) / s2;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	// both faces of a card are lit like the front (Godot flips the normal on back faces)
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec4 t = texture(atlas, UV);
	if (t.a < 0.42) discard;
	vec3 c = t.rgb * COLOR.rgb * 1.3;
	c *= mix(0.6, 1.25, vh);          // darker at the roots, sunlit tips
	c *= 1.0 + vg * 0.12;             // gusts catch the light
	ALBEDO = c;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	BACKLIGHT = vec3(0.32, 0.36, 0.14) * vh;
}
