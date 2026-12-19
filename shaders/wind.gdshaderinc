// Shared wind for grass and trees. wind.xy = direction, wind.z = strength (0..~1.5).
// Gusts are a tileable noise field blown across the world, so you see waves roll over the grass.
uniform vec4 wind = vec4(0.8, -0.6, 0.6, 0.0);
uniform sampler2D wind_noise : filter_linear_mipmap, repeat_enable;

float wind_gust(vec2 world_xz) {
	vec2 d = normalize(wind.xy);
	vec2 p = world_xz * 0.014 - d * TIME * (0.05 + wind.z * 0.07);
	float g = texture(wind_noise, p).r;
	float g2 = texture(wind_noise, p * 2.7 + 0.3).g;
	return clamp(g * 0.75 + g2 * 0.35 - 0.2, 0.0, 1.2);
}
