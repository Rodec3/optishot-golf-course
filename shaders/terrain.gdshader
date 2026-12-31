shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Photorealistic championship golf terrain shader:
// - Natural PGA turf palette (bentgrass greens, velvet mowed fairways, fescue rough)
// - Analytical micro-normals (grass blades, rough clumps, raked bunker sand, rocky cliff faces)
// - Automatic coastal wet-sand & granite shoreline blending around water_level
// - Crisp turf-edge micro-dithering & bunker lip shadow darkening

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec2 bounds_min = vec2(-130.0, -425.0);
uniform vec2 bounds_size = vec2(295.0, 470.0);
uniform float water_level = -4.0;
uniform float has_water = 0.0;

uniform vec2 tee_center = vec2(0.0, 0.0);
uniform vec2 tee_half_size = vec2(7.0, 9.0);
uniform float tee_rot_rad = 0.0;

// Natural, realistic PGA golf course tones (non-cartoonish)
uniform vec3 color_rough_a : source_color = vec3(0.11, 0.20, 0.08);
uniform vec3 color_rough_b : source_color = vec3(0.18, 0.25, 0.10);
uniform vec3 color_rough_dry : source_color = vec3(0.28, 0.26, 0.14);
uniform vec3 color_fairway_a : source_color = vec3(0.16, 0.31, 0.11);
uniform vec3 color_fairway_b : source_color = vec3(0.21, 0.38, 0.14);
uniform vec3 color_fringe : source_color = vec3(0.15, 0.32, 0.12);
uniform vec3 color_green_a : source_color = vec3(0.19, 0.39, 0.14);
uniform vec3 color_green_b : source_color = vec3(0.23, 0.44, 0.17);
uniform vec3 color_bunker_a : source_color = vec3(0.84, 0.77, 0.62);
uniform vec3 color_bunker_b : source_color = vec3(0.68, 0.60, 0.46);
uniform vec3 color_rock_a : source_color = vec3(0.30, 0.31, 0.30);
uniform vec3 color_rock_b : source_color = vec3(0.19, 0.20, 0.21);
uniform vec3 color_wet_sand : source_color = vec3(0.42, 0.37, 0.28);

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 r = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise(p);
		p = r * p * 2.05 + vec2(5.2, 1.3);
		amp *= 0.5;
	}
	return v;
}

float tee_box_mask(vec2 xz) {
	vec2 d = xz - tee_center;
	float c = cos(-tee_rot_rad);
	float s = sin(-tee_rot_rad);
	vec2 local = vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	vec2 q = abs(local) - tee_half_size;
	float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	return 1.0 - smoothstep(-0.22, 0.28, sd);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec2 splat_uv = clamp((xz - bounds_min) / max(bounds_size, vec2(1.0)), vec2(0.0), vec2(1.0));
	vec4 splat = texture(splat_map, splat_uv);

	// Multi-scale procedural turf & geological noise
	float macro_n = fbm(xz * 0.028);
	float patch_n = fbm(xz * 0.13);
	float med_n = value_noise(xz * 0.72);
	float blade_n = value_noise(xz * 8.5);
	float fine_n = value_noise(xz * 26.0);

	// Sharpen splat boundaries slightly with micro grass edge noise
	float edge_jitter = (med_n - 0.5) * 0.13;
	float w_fairway = smoothstep(0.36, 0.64, splat.r + edge_jitter);
	// Championship first-cut / intermediate rough collar framing every fairway ribbon!
	float w_first_cut = smoothstep(0.10, 0.42, splat.r + edge_jitter * 0.8) * (1.0 - w_fairway);
	float w_green = smoothstep(0.38, 0.64, splat.g + edge_jitter * 0.45);
	float w_bunker = smoothstep(0.36, 0.64, splat.b + edge_jitter * 0.65);
	float w_fringe = smoothstep(0.32, 0.68, splat.a + edge_jitter * 0.45);
	float w_tee = tee_box_mask(xz);

	// Realistic mowed turf stripes with natural directional grass-lay reflectance
	float fw_stripe = smoothstep(-0.20, 0.20, sin((xz.x * 0.86 + xz.y * 0.34) * 0.88));
	float green_stripe = smoothstep(-0.16, 0.16, sin((xz.x * 0.92 - xz.y * 0.38) * 2.10));
	float tee_stripe = smoothstep(-0.18, 0.18, sin(xz.x * 2.25));

	// Organic chlorophyll & moisture variation across the course
	float grass_detail = mix(0.84, 1.16, blade_n * 0.58 + fine_n * 0.42);
	float macro_tint = mix(0.88, 1.12, macro_n);

	// Deep woodland rough with golden fescue pockets, clover & soil shadow speckles
	vec3 rough_base = mix(color_rough_a, color_rough_b, patch_n);
	rough_base = mix(rough_base, color_rough_dry, smoothstep(0.58, 0.86, macro_n) * 0.46);
	vec3 rough_col = rough_base * mix(0.72, 1.18, blade_n * 0.48 + med_n * 0.52);

	// First-cut semi-rough (slightly darker & richer than fairway, crisper than deep rough)
	vec3 first_cut_col = mix(color_rough_b, color_fairway_a, 0.52) * macro_tint * mix(0.88, 1.10, blade_n * 0.6 + fine_n * 0.4);

	// Fairway, tee, fringe, and tour-grade bentgrass green
	vec3 fairway_col = mix(color_fairway_a, color_fairway_b, fw_stripe) * macro_tint * mix(0.92, 1.08, blade_n * 0.55 + fine_n * 0.45);
	vec3 tee_col = mix(color_fairway_a, color_fairway_b, tee_stripe) * 1.06 * mix(0.94, 1.06, fine_n);
	vec3 fringe_col = color_fringe * macro_tint * mix(0.93, 1.07, blade_n);
	vec3 green_col = mix(color_green_a, color_green_b, green_stripe) * mix(0.95, 1.05, fine_n);

	// Raked silica bunker sand with damp depth shadow & sculpted turf lip occlusion
	float rake_phase = xz.x * 5.6 + xz.y * 3.4 + patch_n * 3.5;
	float sand_rake = sin(rake_phase) * 0.5 + 0.5;
	vec3 bunker_col = mix(color_bunker_b, color_bunker_a, sand_rake * 0.52 + fine_n * 0.36 + med_n * 0.12);
	float bunker_lip_ao = 1.0 - smoothstep(0.04, 0.52, w_bunker) * (1.0 - smoothstep(0.52, 0.96, w_bunker)) * 0.34;

	// Layer turf surfaces in strict golf priority
	vec3 col = rough_col;
	float rough_val = 0.95;
	float spec_val = 0.16;
	float bump_strength = 0.34;

	col = mix(col, first_cut_col, w_first_cut);
	rough_val = mix(rough_val, 0.87, w_first_cut);
	spec_val = mix(spec_val, 0.22, w_first_cut);
	bump_strength = mix(bump_strength, 0.22, w_first_cut);

	col = mix(col, fairway_col, w_fairway);
	rough_val = mix(rough_val, mix(0.76, 0.84, fw_stripe), w_fairway);
	spec_val = mix(spec_val, mix(0.32, 0.24, fw_stripe), w_fairway);
	bump_strength = mix(bump_strength, 0.12, w_fairway);

	col = mix(col, tee_col, w_tee);
	rough_val = mix(rough_val, 0.74, w_tee);
	spec_val = mix(spec_val, 0.34, w_tee);
	bump_strength = mix(bump_strength, 0.10, w_tee);

	col = mix(col, bunker_col, w_bunker);
	rough_val = mix(rough_val, 0.96, w_bunker);
	spec_val = mix(spec_val, 0.18, w_bunker);
	bump_strength = mix(bump_strength, 0.20, w_bunker);

	col = mix(col, fringe_col, w_fringe);
	rough_val = mix(rough_val, 0.76, w_fringe);
	bump_strength = mix(bump_strength, 0.10, w_fringe);

	col = mix(col, green_col, w_green);
	rough_val = mix(rough_val, mix(0.62, 0.70, green_stripe), w_green);
	spec_val = mix(spec_val, 0.38, w_green);
	bump_strength = mix(bump_strength, 0.055, w_green);

	col *= bunker_lip_ao;

	// Steep Niagara Escarpment limestone / granite outcrops with mossy ledges (outside managed turf)
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float managed_mask = clamp(w_fairway + w_green + w_fringe + w_tee + w_bunker, 0.0, 1.0);
	float rock_mask = smoothstep(0.18, 0.38, slope + (patch_n - 0.5) * 0.09) * (1.0 - managed_mask);
	float strata = sin(world_pos.y * 4.6 + patch_n * 4.8) * 0.5 + 0.5;
	vec3 rock_col = mix(color_rock_b, color_rock_a, strata * 0.62 + blade_n * 0.38);
	// Subtle moss streaks clinging to upper escarpment rock edges
	float rock_moss = smoothstep(0.45, 0.80, patch_n) * (1.0 - smoothstep(0.26, 0.48, slope));
	rock_col = mix(rock_col, color_rough_a * 1.05, rock_moss * 0.55);
	col = mix(col, rock_col, rock_mask);
	rough_val = mix(rough_val, 0.88, rock_mask);
	bump_strength = mix(bump_strength, 0.52, rock_mask);

	// Damp river-stone & dark wet-earth shoreline band right around pond water_level
	if (has_water > 0.5) {
		float h_above_water = world_pos.y - water_level;
		float shore_band = (1.0 - smoothstep(-0.35, 1.65, h_above_water)) * (1.0 - w_green - w_tee);
		vec3 shore_col = mix(color_wet_sand * 0.58, color_rock_a * 0.88, smoothstep(-0.1, 1.3, h_above_water));
		col = mix(col, shore_col * mix(0.84, 1.12, fine_n), shore_band * 0.88);
		float wet_zone = 1.0 - smoothstep(-0.2, 0.60, h_above_water);
		rough_val = mix(rough_val, 0.28, wet_zone * 0.80);
		spec_val = mix(spec_val, 0.60, wet_zone * 0.70);
	}

	// Drifting overhead cloud shadow mottling (huge photorealism boost across rolling fairways!)
	float cloud_shd = fbm(xz * 0.0085 + vec2(TIME * 0.011, TIME * 0.006));
	float sun_dapple = mix(0.82, 1.04, smoothstep(0.32, 0.70, cloud_shd));
	col *= sun_dapple;

	// Analytical micro-normal perturbation (eliminates smooth plastic terrain look!)
	float eps = 0.08;
	float h0 = value_noise(xz * 7.0) * 0.55 + value_noise(xz * 21.0) * 0.45;
	float hx = value_noise((xz + vec2(eps, 0.0)) * 7.0) * 0.55 + value_noise((xz + vec2(eps, 0.0)) * 21.0) * 0.45;
	float hz = value_noise((xz + vec2(0.0, eps)) * 7.0) * 0.55 + value_noise((xz + vec2(0.0, eps)) * 21.0) * 0.45;

	// Directional rake groove ridges inside bunkers
	float rake_dx = cos(rake_phase) * 0.18 * w_bunker;
	float rake_dz = cos(rake_phase) * 0.12 * w_bunker;

	// Distance fade on high-frequency normals to prevent distant aliasing
	float cam_dist = length(VERTEX);
	float detail_fade = 1.0 - smoothstep(42.0, 210.0, cam_dist);

	vec3 n_world = normalize(world_normal + vec3(
		((h0 - hx) * bump_strength * 4.8 + rake_dx) * detail_fade,
		0.0,
		((h0 - hz) * bump_strength * 4.8 + rake_dz) * detail_fade
	));

	// Sunlit morning dew / velvet grazing sheen on mowed fairways & greens
	vec3 n_view = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	float fresnel_sheen = pow(1.0 - clamp(dot(normalize(VIEW), n_view), 0.0, 1.0), 4.0);
	col += vec3(0.06, 0.08, 0.035) * fresnel_sheen * (w_fairway * 0.75 + w_green * 0.95);

	ALBEDO = col;
	NORMAL = n_view;
	ROUGHNESS = clamp(rough_val + (1.0 - grass_detail) * 0.08, 0.20, 0.98);
	METALLIC = 0.0;
	SPECULAR = spec_val;
}
