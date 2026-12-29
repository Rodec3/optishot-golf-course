shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Realistic PBR metallic car paint / weathered naval steel shader:
// - Subtle metallic micro-flake / steel plate panel texture
// - Clearcoat Fresnel specular reflections from volumetric sky IBL
// - Subtle vertical grime / waterline weathering for ships

uniform vec3 base_color : source_color = vec3(0.50, 0.54, 0.58);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.55;
uniform float roughness_val : hint_range(0.05, 1.0) = 0.24;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.82;
uniform float panel_scale = 0.45;
uniform float weathering = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 local_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p_uv = (abs(world_normal.y) > 0.65) ? local_pos.xz : vec2(local_pos.x + local_pos.z, local_pos.y);
	float grime_n = noise2d(p_uv * 1.6) * 0.6 + noise2d(p_uv * 5.2) * 0.4;
	float flake_n = hash21(floor(p_uv * 48.0));

	// Subtle welded hull plate seams when panel_scale > 0
	float seam = 0.0;
	if (panel_scale > 0.01) {
		vec2 cell = fract(p_uv * panel_scale);
		float edge_x = 1.0 - smoothstep(0.0, 0.03, min(cell.x, 1.0 - cell.x));
		float edge_y = 1.0 - smoothstep(0.0, 0.03, min(cell.y, 1.0 - cell.y));
		seam = max(edge_x, edge_y);
	}

	vec3 col = base_color;
	// Metallic flake sparkle on automotive paint
	col *= mix(0.95, 1.06, flake_n * (1.0 - weathering));
	// Panel seam subtle AO
	col *= (1.0 - seam * 0.16 * max(weathering, 0.25));
	// Weathered rust/salt streaks near lower hull on naval ships
	if (weathering > 0.01) {
		float streak = noise2d(vec2(p_uv.x * 3.8, p_uv.y * 0.65));
		float low_band = 1.0 - smoothstep(0.2, 2.2, local_pos.y);
		vec3 rust_col = vec3(0.26, 0.17, 0.12);
		col = mix(col, rust_col, low_band * streak * weathering * 0.45);
		col *= mix(0.84, 1.08, grime_n);
	}

	float eps = 0.06;
	float gx = noise2d((p_uv + vec2(eps, 0.0)) * 2.5) - noise2d(p_uv * 2.5);
	float gy = noise2d((p_uv + vec2(0.0, eps)) * 2.5) - noise2d(p_uv * 2.5);
	vec3 n_world = normalize(world_normal + vec3(gx, gy, gx) * (0.14 * weathering + 0.02));

	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	METALLIC = metallic_val * (1.0 - weathering * 0.25);
	ROUGHNESS = clamp(roughness_val + (grime_n - 0.5) * 0.22 * weathering + seam * 0.15, 0.08, 0.92);
	CLEARCOAT = clearcoat_val * (1.0 - weathering * 0.85);
	CLEARCOAT_ROUGHNESS = 0.10;
	SPECULAR = 0.65;
}
