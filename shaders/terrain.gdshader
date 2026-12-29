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
	float macro_n = fbm(xz * 0.032);
	float patch_n = fbm(xz * 0.14);
	float med_n = value_noise(xz * 0.75);
	float blade_n = value_noise(xz * 7.5);
	float fine_n = value_noise(xz * 22.0);

	// Sharpen splat boundaries slightly with micro grass edge noise
	float edge_jitter = (med_n - 0.5) * 0.16;
	float w_fairway = smoothstep(0.32, 0.68, splat.r + edge_jitter);
	float w_green = smoothstep(0.36, 0.66, splat.g + edge_jitter * 0.5);
	float w_bunker = smoothstep(0.34, 0.66, splat.b + edge_jitter * 0.7);
	float w_fringe = smoothstep(0.30, 0.70, splat.a + edge_jitter * 0.5);
	float w_tee = tee_box_mask(xz);

	// Realistic mowed turf stripes with subtle directional lawnmower contrast
	float fw_stripe = smoothstep(-0.22, 0.22, sin((xz.x * 0.86 + xz.y * 0.34) * 0.92));
	float green_stripe = smoothstep(-0.18, 0.18, sin((xz.x * 0.92 - xz.y * 0.38) * 1.95));
	float tee_stripe = smoothstep(-0.20, 0.20, sin(xz.x * 2.2));

	// Organic chlorophyll & moisture variation across the course
	float grass_detail = mix(0.86, 1.14, blade_n * 0.62 + fine_n * 0.38);
	float macro_tint = mix(0.90, 1.10, macro_n);

	// Deep rough with subtle golden fescue & soil shadow speckles
	vec3 rough_base = mix(color_rough_a, color_rough_b, patch_n);
	rough_base = mix(rough_base, color_rough_dry, smoothstep(0.62, 0.88, macro_n) * 0.42);
	vec3 rough_col = rough_base * mix(0.76, 1.16, blade_n * 0.5 + med_n * 0.5);

	// Fairway, tee, fringe, and bentgrass green
	vec3 fairway_col = mix(color_fairway_a, color_fairway_b, fw_stripe) * macro_tint * mix(0.93, 1.07, blade_n * 0.6 + fine_n * 0.4);
	vec3 tee_col = mix(color_fairway_a, color_fairway_b, tee_stripe) * 1.05 * mix(0.95, 1.05, fine_n);
	vec3 fringe_col = color_fringe * macro_tint * mix(0.94, 1.06, blade_n);
	vec3 green_col = mix(color_green_a, color_green_b, green_stripe) * mix(0.96, 1.04, fine_n);

	// Raked bunker sand with damp depth shadow & sparkling silica grain
	float rake_phase = xz.x * 5.2 + xz.y * 3.1 + patch_n * 3.2;
	float sand_rake = sin(rake_phase) * 0.5 + 0.5;
	vec3 bunker_col = mix(color_bunker_b, color_bunker_a, sand_rake * 0.55 + fine_n * 0.35 + med_n * 0.10);
	// Slight ambient occlusion shadow right around the bunker turf lip
	float bunker_lip_ao = 1.0 - smoothstep(0.05, 0.55, w_bunker) * (1.0 - smoothstep(0.55, 0.96, w_bunker)) * 0.24;

	// Layer turf surfaces in strict golf priority
	vec3 col = rough_col;
	float rough_val = 0.94;
	float spec_val = 0.16;
	float bump_strength = 0.30;

	col = mix(col, fairway_col, w_fairway);
	rough_val = mix(rough_val, 0.80, w_fairway);
	spec_val = mix(spec_val, 0.28, w_fairway);
	bump_strength = mix(bump_strength, 0.12, w_fairway);

	col = mix(col, tee_col, w_tee);
	rough_val = mix(rough_val, 0.76, w_tee);
	spec_val = mix(spec_val, 0.32, w_tee);
	bump_strength = mix(bump_strength, 0.10, w_tee);

	col = mix(col, bunker_col, w_bunker);
	rough_val = mix(rough_val, 0.95, w_bunker);
	spec_val = mix(spec_val, 0.14, w_bunker);
	bump_strength = mix(bump_strength, 0.18, w_bunker);

	col = mix(col, fringe_col, w_fringe);
	rough_val = mix(rough_val, 0.78, w_fringe);
	bump_strength = mix(bump_strength, 0.11, w_fringe);

	col = mix(col, green_col, w_green);
	rough_val = mix(rough_val, 0.68, w_green);
	spec_val = mix(spec_val, 0.36, w_green);
	bump_strength = mix(bump_strength, 0.06, w_green);

	col *= bunker_lip_ao;

	// Steep rocky coastal/alpine slopes (only outside managed turf)
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float managed_mask = clamp(w_fairway + w_green + w_fringe + w_tee + w_bunker, 0.0, 1.0);
	float rock_mask = smoothstep(0.22, 0.42, slope + (patch_n - 0.5) * 0.08) * (1.0 - managed_mask);
	float strata = sin(world_pos.y * 3.8 + patch_n * 4.5) * 0.5 + 0.5;
	vec3 rock_col = mix(color_rock_b, color_rock_a, strata * 0.6 + blade_n * 0.4);
	col = mix(col, rock_col, rock_mask);
	rough_val = mix(rough_val, 0.88, rock_mask);
	bump_strength = mix(bump_strength, 0.45, rock_mask);

	// Wet coastal sand & dark damp shoreline band right around water_level
	if (has_water > 0.5) {
		float h_above_water = world_pos.y - water_level;
		float shore_band = (1.0 - smoothstep(-0.3, 1.85, h_above_water)) * (1.0 - w_green - w_tee);
		vec3 shore_col = mix(color_wet_sand * 0.72, color_bunker_b, smoothstep(-0.1, 1.5, h_above_water));
		col = mix(col, shore_col * mix(0.88, 1.10, fine_n), shore_band * 0.85);
		float wet_zone = 1.0 - smoothstep(-0.2, 0.65, h_above_water);
		rough_val = mix(rough_val, 0.34, wet_zone * 0.75);
		spec_val = mix(spec_val, 0.55, wet_zone * 0.65);
	}

	// Analytical micro-normal perturbation (eliminates smooth plastic terrain look!)
	float eps = 0.09;
	float h0 = value_noise(xz * 6.0) * 0.55 + value_noise(xz * 18.0) * 0.45;
	float hx = value_noise((xz + vec2(eps, 0.0)) * 6.0) * 0.55 + value_noise((xz + vec2(eps, 0.0)) * 18.0) * 0.45;
	float hz = value_noise((xz + vec2(0.0, eps)) * 6.0) * 0.55 + value_noise((xz + vec2(0.0, eps)) * 18.0) * 0.45;

	// Add directional rake groove ridges inside bunkers
	float rake_dx = cos(rake_phase) * 0.16 * w_bunker;
	float rake_dz = cos(rake_phase) * 0.10 * w_bunker;

	// Distance fade on high-frequency normals to prevent distant aliasing
	float cam_dist = length(VERTEX);
	float detail_fade = 1.0 - smoothstep(35.0, 180.0, cam_dist);

	vec3 n_world = normalize(world_normal + vec3(
		((h0 - hx) * bump_strength * 4.5 + rake_dx) * detail_fade,
		0.0,
		((h0 - hz) * bump_strength * 4.5 + rake_dz) * detail_fade
	));

	// Subtle sunlit dew / velvet grazing sheen on fairways & greens
	float fresnel_sheen = pow(1.0 - clamp(dot(normalize(VIEW), normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz)), 0.0, 1.0), 4.0);
	col += vec3(0.05, 0.07, 0.03) * fresnel_sheen * (w_fairway * 0.7 + w_green * 0.9);

	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ROUGHNESS = clamp(rough_val + (1.0 - grass_detail) * 0.08, 0.22, 0.98);
	METALLIC = 0.0;
	SPECULAR = spec_val;
}
