// Trunks and branches: same sway as the leaves (so canopies stay attached), no flutter.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/wind.gdshaderinc"

uniform sampler2D bark_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tree_h = 10.0;
uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	vec3 ip = MODEL_MATRIX[3].xyz;
	float s2 = dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	float h = clamp(VERTEX.y / tree_h, 0.0, 1.2);
	vec2 d = normalize(wind.xy);
	float g = wind_gust(ip.xz);
	float sway = (wind.z * (0.3 + g) + sin(TIME * 0.9 + ip.x * 0.13 + ip.z * 0.11) * 0.18) * h * h * 0.45;
	VERTEX += (transpose(mat3(MODEL_MATRIX)) * (vec3(d.x, 0.0, d.y) * sway)) / s2;
}

void fragment() {
	ALBEDO = texture(bark_a, UV).rgb * tint;
	NORMAL_MAP = texture(bark_n, UV).xyz;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.92;
}
