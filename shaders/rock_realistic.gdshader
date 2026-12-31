shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Photorealistic Niagara Escarpment limestone / weathered granite boulder shader:
// - Horizontal geological bedding strata + fractured micro-cracks
// - Natural velvety green moss clinging to upward-facing crevices
// - Analytical rock normal perturbation in view space
// - Subtle wet darkening when sitting near pond shorelines

uniform vec3 rock_light : source_color = vec3(0.46, 0.45, 0.42);
uniform vec3 rock_dark : source_color = vec3(0.22, 0.23, 0.24);
uniform vec3 moss_color : source_color = vec3(0.14, 0.24, 0.09);
uniform float water_level = -4.0;
uniform float has_water = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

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
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float macro_n = noise3d(world_pos * 0.85);
	float med_n = noise3d(world_pos * 2.8);
	float fine_n = noise3d(world_pos * 9.5);

	// Stratified Niagara Escarpment limestone layers
	float strata = sin(world_pos.y * 5.2 + macro_n * 3.8 + med_n * 1.4) * 0.5 + 0.5;
	float crack = smoothstep(0.18, 0.34, abs(med_n - 0.5));
	vec3 col = mix(rock_dark, rock_light, strata * 0.58 + fine_n * 0.42);
	col *= mix(0.68, 1.06, crack);

	// Natural moss clinging to top-facing rock ledges
	float up_mask = smoothstep(0.42, 0.78, world_normal.y + (macro_n - 0.5) * 0.38);
	float moss_mask = up_mask * smoothstep(0.36, 0.72, med_n * 0.65 + fine_n * 0.35);
	col = mix(col, moss_color * mix(0.75, 1.18, fine_n), moss_mask * 0.82);

	float rough_val = mix(0.84, 0.94, moss_mask);
	float spec_val = 0.24;

	// Wet dark sheen near pond waterlines
	if (has_water > 0.5) {
		float h_above = world_pos.y - water_level;
		float wet = 1.0 - smoothstep(-0.1, 0.75, h_above);
		col *= mix(1.0, 0.56, wet);
		rough_val = mix(rough_val, 0.26, wet);
		spec_val = mix(spec_val, 0.58, wet);
	}

	// Analytical micro-normal perturbation
	float eps = 0.08;
	float nx = noise3d((world_pos + vec3(eps, 0.0, 0.0)) * 4.2) - noise3d(world_pos * 4.2);
	float ny = noise3d((world_pos + vec3(0.0, eps, 0.0)) * 4.2) - noise3d(world_pos * 4.2);
	float nz = noise3d((world_pos + vec3(0.0, 0.0, eps)) * 4.2) - noise3d(world_pos * 4.2);
	vec3 n_world = normalize(world_normal + vec3(nx, ny, nz) * 1.85);

	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ROUGHNESS = clamp(rough_val, 0.22, 0.96);
	METALLIC = 0.0;
	SPECULAR = spec_val;
}
