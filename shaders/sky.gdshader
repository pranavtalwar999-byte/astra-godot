// Golden-hour sky for Astra: warm horizon, deep blue zenith, a soft sun with a wide glow,
// and two layers of drifting cumulus lit from the sun side (bright rims, warm bellies).
// Clouds use FastNoiseLite textures made in sky.gd. The radiance (reflections/ambient) pass
// skips the cloud detail so it can update cheaply.
shader_type sky;

uniform vec3 zenith_col : source_color = vec3(0.22, 0.38, 0.66);
uniform vec3 horizon_col : source_color = vec3(1.0, 0.72, 0.5);
uniform vec3 ground_col : source_color = vec3(0.32, 0.25, 0.2);
uniform vec3 sun_col : source_color = vec3(1.0, 0.78, 0.52);
uniform float sun_size = 0.9997;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_detail : filter_linear_mipmap, repeat_enable;
uniform float coverage = 0.48;
uniform float wind_speed = 0.006;
uniform vec2 wind_dir = vec2(0.9, -0.43);
// day cycle (scripts/world/day_cycle.gd): 0 day .. 1 night; disc brightness (sun 18, moon ~3);
// cloud brightness follows the light
uniform float night = 0.0;
uniform float disc_gain = 18.0;
uniform float cloud_bright = 1.0;

float hash3(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float stars(vec3 d) {
	vec3 q = d * 260.0;
	vec3 id = floor(q);
	float h = hash3(id);
	float on = step(0.9965, h);
	vec3 c = id + 0.5 + (vec3(hash3(id + 1.7), hash3(id + 3.1), hash3(id + 5.3)) - 0.5) * 0.6;
	float r = length(q - c);
	float tw = 0.6 + 0.4 * sin(TIME * (1.5 + h * 4.0) + h * 40.0);
	return on * smoothstep(0.55, 0.0, r) * tw * (0.4 + 0.6 * fract(h * 97.0));
}

float clouds(vec2 p, float t) {
	vec2 w = normalize(wind_dir) * t * wind_speed;
	float a = texture(cloud_noise, p * 0.55 + w).r;
	float b = texture(cloud_detail, p * 1.9 + w * 2.3).r;
	float c = texture(cloud_detail, p * 4.7 - w * 1.7 + 0.37).r;
	float n = a * 0.62 + b * 0.28 + c * 0.1;
	return smoothstep(coverage, coverage + 0.22, n);
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, -1.0, 1.0);
	vec3 L = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(-0.55, 0.38, 0.75));
	float sun_dot = max(dot(d, L), 0.0);

	// sky gradient: warmer towards the sun, deeper blue overhead
	float hz = pow(1.0 - max(up, 0.0), 3.2);
	vec3 sky = mix(zenith_col, horizon_col, hz);
	sky = mix(sky, sky * vec3(1.15, 0.92, 0.8), pow(sun_dot, 3.0) * 0.6 * hz);
	sky += sun_col * pow(sun_dot, 12.0) * 0.45 + sun_col * pow(sun_dot, 200.0) * 1.2;
	// below the horizon: hazy ground colour
	sky = mix(sky, mix(horizon_col * 0.8, ground_col, smoothstep(0.0, -0.25, up)), step(up, 0.0));

	// sun disc (not in reflections, it would be a hot spot on water)
	if (!AT_CUBEMAP_PASS) {
		sky += sun_col * disc_gain * smoothstep(sun_size, sun_size + 0.00015, sun_dot);
		if (night > 0.01 && up > 0.0) {
			sky += vec3(0.85, 0.9, 1.0) * stars(d) * night * 2.2 * smoothstep(0.0, 0.25, up);
		}
	}

	// clouds on a dome: project the view ray onto a plane, fade at the horizon
	if (up > 0.0) {
		vec2 p = d.xz / (up + 0.12);
		float cov = AT_CUBEMAP_PASS ? clouds(p * 0.6, TIME) * 0.8 : clouds(p, TIME);
		// cheap lighting: sample a little towards the sun, thicker there = darker belly
		vec2 toward = normalize(L.xz + vec2(0.0001)) * 0.06;
		float shade = AT_CUBEMAP_PASS ? cov : clouds(p + toward, TIME);
		vec3 lit = mix(vec3(1.0, 0.86, 0.7), vec3(1.0, 0.95, 0.88), up);
		vec3 dark = mix(vec3(0.55, 0.45, 0.48), vec3(0.62, 0.6, 0.68), up);
		vec3 cc = mix(lit, dark, clamp(shade - cov * 0.35, 0.0, 1.0) * 0.9);
		cc += sun_col * pow(sun_dot, 8.0) * (1.0 - cov) * 1.4;          // silver lining near the sun
		float fade = smoothstep(0.0, 0.14, up);
		sky = mix(sky, cc * mix(1.0, 1.25, hz) * cloud_bright, cov * fade * 0.92);
	}
	COLOR = sky;
}
