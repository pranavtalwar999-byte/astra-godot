// Tree leaves and palm fronds: whole tree sways with the gust, leaves flutter on top of that.
// COLOR.a carries how far out on the tree a vertex is (0 trunk .. 1 tip), COLOR.rgb a tint.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/wind.gdshaderinc"

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float tree_h = 10.0;
uniform float flutter_amt = 0.12;

varying vec3 tint;

void vertex() {
	vec3 ip = MODEL_MATRIX[3].xyz;
	float s2 = dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	float h = clamp(VERTEX.y / tree_h, 0.0, 1.2);
	float reach = COLOR.a;
	vec2 d = normalize(wind.xy);
	float g = wind_gust(ip.xz);
	float sway = (wind.z * (0.3 + g) + sin(TIME * 0.9 + ip.x * 0.13 + ip.z * 0.11) * 0.18) * h * h * 0.45;
	vec3 disp = vec3(d.x, 0.0, d.y) * sway;
	float ph = dot(VERTEX, vec3(1.7, 2.3, 1.3)) + ip.x;
	disp += vec3(sin(TIME * 4.1 + ph), sin(TIME * 5.3 + ph * 1.3) * 0.6, cos(TIME * 3.7 + ph)) * flutter_amt * reach * (0.4 + wind.z * 0.6 + g * 0.5);
	VERTEX += (transpose(mat3(MODEL_MATRIX)) * disp) / s2;
	tint = COLOR.rgb;
}

void fragment() {
	// both faces of a card are lit like the front (Godot flips the normal on back faces)
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec4 t = texture(leaf_tex, UV);
	if (t.a < 0.45) discard;
	ALBEDO = t.rgb * tint;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.35, 0.42, 0.18);
}
