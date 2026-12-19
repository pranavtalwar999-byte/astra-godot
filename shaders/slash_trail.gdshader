shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Sword trail ribbon: UV.x = age along the trail (0 newest .. 1 oldest), UV.y = base (0) .. tip (1).
uniform vec4 core : source_color = vec4(1.0, 0.93, 0.75, 1.0);
uniform vec4 edge : source_color = vec4(1.0, 0.45, 0.12, 1.0);
uniform float intensity = 2.6;
uniform sampler2D streak_noise : filter_linear_mipmap, repeat_enable;
uniform float time_offset = 0.0;

void fragment() {
	float age = UV.x;
	float across = UV.y;
	float n = texture(streak_noise, vec2(age * 1.6 - TIME * 1.2 + time_offset, across * 0.35)).r;
	float tipw = smoothstep(0.0, 0.35, across) * (1.0 - smoothstep(0.92, 1.0, across));
	float fade = pow(1.0 - age, 1.7);
	float hot = smoothstep(0.55, 1.0, across) * (1.0 - age);
	vec3 c = mix(edge.rgb, core.rgb, hot);
	float a = tipw * fade * (0.55 + 0.6 * n) * COLOR.a;
	ALBEDO = c * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
