// Astra landscape: grass, village earth, wet river banks and triplanar cliff rock, blended by
// slope, height above the river and the village footprint. Masks are analytic so they match
// landscape.gd (river path, water level, village box) exactly.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D vmask : filter_linear, repeat_disable;          // village floor: R packed earth, G flagstones
uniform vec4 vmask_rect = vec4(-90.0, -100.0, 180.0, 180.0);
uniform sampler2D flag_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flag_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float conf_z = -128.0;     // where the tributary joins the big river
uniform float conf_wl = -6.94;
uniform vec2 village_half = vec2(30.0, 42.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float river_x(float z) { return 62.0 + 14.0 * sin(z * 0.021 + 0.6) + 6.0 * sin(z * 0.057 + 1.3); }
float trib_level(float z) { return conf_wl + (z - conf_z) * 0.022; }
float big_z(float x) { return -135.0 + 10.0 * sin(x * 0.012 + 0.5) + 5.0 * sin(x * 0.031 + 2.0); }
float big_hw(float x) { return 30.0 + 4.0 * sin(x * 0.02 + 1.0); }
float wl_big(float x) { return -7.0 + 0.001 * x; }
float sd_box(vec2 p, vec2 b) { vec2 d = abs(p) - b; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }

// top-down (Y projected) normal map in world space, whiteout blend
vec3 nrm_y(sampler2D t, vec2 uv, vec3 n, float k) {
	vec3 tn = texture(t, uv).xyz * 2.0 - 1.0;
	tn.xy *= k;
	return normalize(vec3(tn.x + n.x, abs(tn.z) * n.y, tn.y + n.z));
}

void fragment() {
	vec2 xz = wpos.xz;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float nz = texture(noise_tex, xz * 0.0035).r;
	float nz2 = texture(noise_tex, xz * 0.031).g;

	// --- masks ---
	vec2 muv = (xz - vmask_rect.xy) / vmask_rect.zw;
	vec4 vm = (muv.x > 0.0 && muv.x < 1.0 && muv.y > 0.0 && muv.y < 1.0) ? texture(vmask, muv) : vec4(0.0);
	float village = smoothstep(0.1, 0.6, vm.r + (nz2 - 0.5) * 0.25);
	float paved = smoothstep(0.35, 0.65, vm.g);
	// the open ground in front of the gopuram
	float path = 1.0 - smoothstep(-2.0, 3.0, sd_box(xz - vec2(0.0, -80.0), vec2(13.0, 8.0)) + (nz2 - 0.5) * 6.0);
	// the temple complex court on the north bank
	path = max(path, 1.0 - smoothstep(-2.0, 4.0, sd_box(xz - vec2(0.0, -201.0), vec2(16.0, 27.0)) + (nz2 - 0.5) * 6.0));
	village = max(village, path);
	// nearest river (big river or the tributary) decides the wet bank
	float db = abs(xz.y - big_z(xz.x)) - big_hw(xz.x);
	float dt = xz.y > conf_z - 20.0 ? abs(xz.x - river_x(xz.y)) - 6.0 : 1e6;
	float above = db < dt ? wpos.y - wl_big(xz.x) : wpos.y - trib_level(xz.y);
	float riv = min(db, dt);
	float bank = (1.0 - smoothstep(0.3, 1.6, above + (nz2 - 0.5) * 0.8)) * (1.0 - smoothstep(3.0, 12.0, riv));
	float slope = 1.0 - wnrm.y;
	float rock = smoothstep(0.24, 0.36, slope + (nz2 - 0.5) * 0.14);
	rock = max(rock, smoothstep(62.0, 80.0, wpos.y + (nz - 0.5) * 30.0) * smoothstep(0.06, 0.16, slope));

	// --- meadow: red laterite earth with grass patches (the 3D grass clumps grow on top) ---
	vec2 ug = xz * 0.16;
	vec3 g1 = texture(grass_a, ug).rgb;
	vec3 g2 = texture(grass_a, xz * 0.041 + 0.37).rgb;
	vec3 gc = mix(g1, g2, 0.35 + 0.3 * smoothstep(20.0, 120.0, dist));
	vec3 laterite = vec3(1.12, 0.86, 0.72);          // South Indian red earth
	vec3 lush = vec3(0.8, 1.1, 0.64);
	gc *= mix(laterite, lush, smoothstep(0.22, 0.55, nz)) * mix(0.85, 1.08, nz2);

	// --- blend (each extra layer is only sampled where it shows) ---
	vec3 col = gc;
	vec3 n = nrm_y(grass_n, ug, wnrm, 0.9);
	float rough = 0.9;
	if (bank > 0.001) {
		// the same earth, dark and wet at the waterline
		col = mix(col, gc * vec3(0.55, 0.5, 0.47), bank * (1.0 - smoothstep(-0.2, 0.9, above)) + bank * 0.25);
		rough = mix(rough, mix(0.3, 0.85, smoothstep(-0.2, 1.0, above)), bank);
	}
	if (village > 0.001) {
		vec3 dc = texture(dirt_a, xz * 0.25).rgb * mix(0.9, 1.05, nz2);
		col = mix(col, dc, village);
		n = normalize(mix(n, nrm_y(dirt_n, xz * 0.25, wnrm, 1.0), village));
	}
	if (paved > 0.001) {
		// flagstone lanes, the plaza and the street to the gate
		vec2 fu = xz * 0.25;
		vec3 fc = texture(flag_a, fu).rgb * mix(0.88, 1.04, nz2);
		col = mix(col, fc, paved);
		n = normalize(mix(n, nrm_y(flag_n, fu, wnrm, 1.2), paved));
		rough = mix(rough, 0.78, paved);
	}
	if (rock > 0.001) {
		// triplanar so cliffs don't stretch
		vec3 bw = pow(abs(wnrm), vec3(4.0));
		bw /= (bw.x + bw.y + bw.z);
		float rs = 0.075;
		vec3 rc = vec3(0.0);
		vec3 rn = vec3(0.0);
		if (bw.x > 0.02) {
			vec3 t = texture(rock_n, wpos.zy * rs).xyz * 2.0 - 1.0;
			t = vec3(t.xy + wnrm.zy, abs(t.z) * wnrm.x);
			rn += t.zyx * bw.x;
			rc += texture(rock_a, wpos.zy * rs).rgb * bw.x;
		}
		if (bw.y > 0.02) {
			vec3 t = texture(rock_n, wpos.xz * rs).xyz * 2.0 - 1.0;
			t = vec3(t.xy + wnrm.xz, abs(t.z) * wnrm.y);
			rn += t.xzy * bw.y;
			rc += texture(rock_a, wpos.xz * rs).rgb * bw.y;
		}
		if (bw.z > 0.02) {
			vec3 t = texture(rock_n, wpos.xy * rs).xyz * 2.0 - 1.0;
			t = vec3(t.xy + wnrm.xy, abs(t.z) * wnrm.z);
			rn += t.xyz * bw.z;
			rc += texture(rock_a, wpos.xy * rs).rgb * bw.z;
		}
		// layered rock: grey-brown strata bands, darker in the cracks
		float strata = 0.82 + 0.18 * sin(wpos.y * 1.9 + nz * 9.0 + nz2 * 2.0);
		rc *= vec3(0.92, 0.86, 0.8) * strata;
		rc = mix(rc, vec3(dot(rc, vec3(0.33))), 0.25);
		col = mix(col, rc, rock);
		n = normalize(mix(n, normalize(rn), rock));
		rough = mix(rough, 0.85, rock);
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
