shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Organic wind-swaying foliage shader for realistic pines, oaks, and 3D fescue grass tufts:
// - Per-world-position organic leaf-cluster color variation
// - Procedural leaf-bump micro-normal perturbation
// - Gentle wind sway in vertex shader
// - Subsurface backlit sunlight translucency

uniform float wind_strength = 0.14;
uniform float wind_speed = 1.65;
uniform float leaf_scale = 2.6;
uniform float roughness_val = 0.78;
uniform float backlight_strength = 0.38;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 v_color;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

void vertex() {
	v_color = COLOR;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gentle organic wind gust displacement scaled by local height
	float sway_mask = clamp(VERTEX.y * 0.45 + 0.5, 0.0, 1.6);
	float gust = sin(TIME * wind_speed + wp.x * 0.22 + wp.z * 0.18) * 0.65
		+ cos(TIME * wind_speed * 1.7 - wp.x * 0.45 + wp.z * 0.35) * 0.35;
	VERTEX.x += gust * wind_strength * sway_mask;
	VERTEX.z += gust * wind_strength * 0.55 * sway_mask;

	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float leaf_n = noise3d(world_pos * leaf_scale);
	float fine_n = noise3d(world_pos * (leaf_scale * 3.2));
	float micro_n = noise3d(world_pos * (leaf_scale * 7.5));
	float cluster_ao = mix(0.56, 1.22, leaf_n * 0.55 + fine_n * 0.30 + micro_n * 0.15);

	// Rich sunlit upper-canopy warmth vs cool shaded interior boughs
	float up_factor = clamp(world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 base_col = v_color.rgb * cluster_ao * mix(0.64, 1.16, up_factor);
	base_col += vec3(0.035, 0.045, 0.008) * smoothstep(0.52, 0.92, leaf_n) * up_factor;

	// Analytical organic leaf-cluster normal breakup
	float eps = 0.10;
	float nx = noise3d((world_pos + vec3(eps, 0.0, 0.0)) * leaf_scale * 1.35) - leaf_n;
	float ny = noise3d((world_pos + vec3(0.0, eps, 0.0)) * leaf_scale * 1.35) - leaf_n;
	float nz = noise3d((world_pos + vec3(0.0, 0.0, eps)) * leaf_scale * 1.35) - leaf_n;
	vec3 n_world = normalize(world_normal + vec3(nx, ny, nz) * 1.95);

	ALBEDO = base_col;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ROUGHNESS = clamp(roughness_val + (0.5 - micro_n) * 0.22, 0.42, 0.96);
	METALLIC = 0.0;
	SPECULAR = 0.26;
	BACKLIGHT = base_col * backlight_strength;
}
