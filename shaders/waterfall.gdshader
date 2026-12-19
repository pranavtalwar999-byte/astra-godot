// Falling sheet of water: streaks stretched along the drop, scrolling fast, thinning at the sides.
// UV.x = 0..1 across, UV.y = metres fallen.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled, depth_draw_never;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float speed = 7.0;
uniform vec3 tint : source_color = vec3(0.82, 0.88, 0.86);
uniform float layer = 0.0;

void fragment() {
	float y = UV.y;
	float s1 = texture(noise_tex, vec2(UV.x * 2.3 + layer, y * 0.035 - TIME * speed * 0.035)).r;
	float s2 = texture(noise_tex, vec2(UV.x * 5.1 + 0.3 + layer, y * 0.07 - TIME * speed * 0.07)).g;
	float s3 = texture(noise_tex, vec2(UV.x * 11.0 + layer, y * 0.15 - TIME * speed * 0.16)).r;
	float streak = s1 * 0.45 + s2 * 0.35 + s3 * 0.2;
	float side = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	float top = smoothstep(0.0, 1.2, y);
	float a = clamp((streak - 0.25) * 1.9, 0.0, 1.0) * side;
	a = mix(a, 1.0, 0.25 * side) * mix(0.85, 1.0, top);
	ALBEDO = tint * mix(0.7, 1.08, streak);
	EMISSION = tint * 0.12;
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
	BACKLIGHT = vec3(0.4);
	ALPHA = a * 0.92;
}
