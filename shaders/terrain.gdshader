shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec2 bounds_min = vec2(-130.0, -425.0);
uniform vec2 bounds_size = vec2(295.0, 470.0);

uniform vec2 tee_center = vec2(0.0, 0.0);
uniform vec2 tee_half_size = vec2(7.0, 9.0);
uniform float tee_rot_rad = 0.0;

uniform vec3 color_rough_a : source_color = vec3(0.14, 0.30, 0.11);
uniform vec3 color_rough_b : source_color = vec3(0.19, 0.36, 0.13);
uniform vec3 color_fairway_a : source_color = vec3(0.25, 0.48, 0.17);
uniform vec3 color_fairway_b : source_color = vec3(0.29, 0.54, 0.20);
uniform vec3 color_fringe : source_color = vec3(0.20, 0.46, 0.18);
uniform vec3 color_green_a : source_color = vec3(0.27, 0.58, 0.23);
uniform vec3 color_green_b : source_color = vec3(0.31, 0.63, 0.26);
uniform vec3 color_bunker_a : source_color = vec3(0.86, 0.78, 0.59);
uniform vec3 color_bunker_b : source_color = vec3(0.77, 0.68, 0.48);

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p *= 2.07;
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
	return 1.0 - smoothstep(-0.35, 0.45, sd);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec2 splat_uv = clamp((xz - bounds_min) / max(bounds_size, vec2(1.0)), vec2(0.0), vec2(1.0));
	vec4 splat = texture(splat_map, splat_uv);

	float w_fairway = splat.r;
	float w_green = splat.g;
	float w_bunker = splat.b;
	float w_fringe = splat.a;
	float w_tee = tee_box_mask(xz);

	// Macro and fine procedural turf noise
	float macro_n = fbm(xz * 0.045);
	float med_n = value_noise(xz * 0.45);
	float micro_n = value_noise(xz * 3.8);
	float grain = mix(0.92, 1.08, med_n * 0.6 + micro_n * 0.4);

	// Mowed stripes on fairway, tee, and green
	float fw_stripe = smoothstep(-0.25, 0.25, sin((xz.x * 0.85 + xz.y * 0.35) * 0.95));
	float green_stripe = smoothstep(-0.2, 0.2, sin((xz.x * 0.92 - xz.y * 0.38) * 2.1));

	vec3 rough_col = mix(color_rough_a, color_rough_b, macro_n) * mix(0.84, 1.12, micro_n);
	vec3 fairway_col = mix(color_fairway_a, color_fairway_b, fw_stripe) * grain;
	vec3 green_col = mix(color_green_a, color_green_b, green_stripe) * mix(0.96, 1.04, micro_n);
	vec3 fringe_col = color_fringe * grain;

	// Bunker sand with subtle wind ripples and bright dry grains
	float sand_ripple = sin(xz.x * 2.2 + xz.y * 1.4 + med_n * 2.0) * 0.5 + 0.5;
	vec3 bunker_col = mix(color_bunker_b, color_bunker_a, sand_ripple * 0.65 + micro_n * 0.35);

	// Layer surfaces cleanly in golf priority order
	vec3 col = rough_col;
	float rough_val = 0.93;

	col = mix(col, fairway_col, w_fairway);
	rough_val = mix(rough_val, 0.82, w_fairway);

	col = mix(col, fairway_col * 1.04, w_tee);
	rough_val = mix(rough_val, 0.78, w_tee);

	col = mix(col, bunker_col, w_bunker);
	rough_val = mix(rough_val, 0.96, w_bunker);

	col = mix(col, fringe_col, w_fringe);
	rough_val = mix(rough_val, 0.80, w_fringe);

	col = mix(col, green_col, w_green);
	rough_val = mix(rough_val, 0.72, w_green);

	// Subtle darkening on steeper natural mounds for visual depth
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	col *= mix(1.0, 0.86, clamp(slope * 2.4, 0.0, 1.0) * (1.0 - w_bunker * 0.5));

	ALBEDO = col;
	ROUGHNESS = rough_val;
	METALLIC = 0.0;
	SPECULAR = mix(0.22, 0.38, w_green);
}
