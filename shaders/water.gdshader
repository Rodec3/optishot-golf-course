shader_type spatial;
render_mode cull_back, blend_mix, specular_schlick_ggx;

// Photorealistic ocean & golf pond water shader:
// - Multi-octave animated swells + crisp analytical view-space NORMAL ripples
// - Real depth-based turquoise-to-navy optical absorption via depth_texture
// - Animated lacy shoreline & ship-hull contact foam
// - Grazing Fresnel sky reflection + glittering specular sun-path highlights

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform vec3 shallow_color : source_color = vec3(0.06, 0.34, 0.38);
uniform vec3 mid_color : source_color = vec3(0.02, 0.16, 0.25);
uniform vec3 deep_color : source_color = vec3(0.01, 0.06, 0.12);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.98);
uniform float wave_speed = 0.85;
uniform float wave_height = 0.09;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float wave_field(vec2 p, float t) {
	float w = 0.0;
	w += sin(p.x * 0.42 + p.y * 0.18 + t * 1.35) * 0.38;
	w += sin(p.x * -0.28 + p.y * 0.56 - t * 1.05) * 0.30;
	w += (noise2d(p * 0.55 + vec2(t * 0.45, -t * 0.32)) - 0.5) * 0.55;
	w += (noise2d(p * 1.45 + vec2(-t * 0.62, t * 0.50)) - 0.5) * 0.28;
	w += (noise2d(p * 3.40 + vec2(t * 0.95, t * 0.72)) - 0.5) * 0.14;
	return w;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float swell = sin(world_pos.x * 0.24 + world_pos.z * 0.14 + t * 1.2) * wave_height;
	swell += cos(world_pos.x * 0.16 - world_pos.z * 0.31 - t * 0.9) * (wave_height * 0.7);
	VERTEX.y += swell;
	world_pos.y += swell;
}

void fragment() {
	vec2 xz = world_pos.xz;
	float t = TIME * wave_speed;

	// Analytical multi-octave ripple normal in world space -> converted to view space
	float eps = 0.18;
	float h0 = wave_field(xz, t);
	float hx = wave_field(xz + vec2(eps, 0.0), t);
	float hz = wave_field(xz + vec2(0.0, eps), t);

	float cam_dist = length(VERTEX);
	float ripple_fade = 1.0 - smoothstep(85.0, 320.0, cam_dist);
	float bump = 0.28 * mix(0.35, 1.0, ripple_fade);
	vec3 n_world = normalize(vec3((h0 - hx) * bump / eps, 1.0, (h0 - hz) * bump / eps));
	vec3 n_view = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	// Reconstruct true linear depth below the water surface for Beer-Lambert color absorption & foam
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 bg_view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	bg_view.xyz /= max(bg_view.w, 0.0001);
	float water_thickness = max(0.0, (-bg_view.z) - (-VERTEX.z));

	// Shallow turquoise -> mid teal -> deep ocean navy
	float shallow_t = clamp(water_thickness / 2.8, 0.0, 1.0);
	float deep_t = clamp((water_thickness - 2.2) / 9.0, 0.0, 1.0);
	vec3 water_col = mix(shallow_color, mid_color, shallow_t);
	water_col = mix(water_col, deep_color, deep_t);

	// Animated lacy shoreline & ship-hull contact foam
	float foam_noise = noise2d(xz * 1.35 + vec2(t * 0.35, -t * 0.25)) * 0.65 + noise2d(xz * 3.1 - vec2(t * 0.5, t * 0.4)) * 0.35;
	float edge_foam = (1.0 - smoothstep(0.05, 1.15, water_thickness)) * smoothstep(0.32, 0.72, foam_noise + (1.0 - water_thickness * 0.65) * 0.35);
	float crest_foam = smoothstep(0.74, 0.96, h0 * 0.5 + 0.5) * smoothstep(0.58, 0.85, foam_noise) * 0.22;
	float foam_mask = clamp(edge_foam * 0.88 + crest_foam, 0.0, 1.0);

	// Physical Schlick Fresnel so water reflects the volumetric sky & ships at grazing angles
	float ndotv = clamp(dot(normalize(VIEW), n_view), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - ndotv, 4.5);

	vec3 final_col = mix(water_col, foam_color, foam_mask);

	ALBEDO = final_col;
	NORMAL = n_view;
	ROUGHNESS = mix(0.045, 0.65, foam_mask);
	METALLIC = mix(0.06, 0.0, foam_mask);
	SPECULAR = mix(0.95, 0.35, foam_mask);
	ALPHA = clamp(mix(0.76, 0.98, clamp(water_thickness / 1.8, 0.0, 1.0)) + fresnel * 0.22 + foam_mask * 0.35, 0.0, 0.99);
}
