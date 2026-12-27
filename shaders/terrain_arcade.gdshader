shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_toon, specular_toon;

// Mario Golf-inspired vibrant arcade terrain shader:
// - Bold saturated emerald/lime checkerboard fairways & greens
// - Bright sunny golden sand bunkers
// - Stylized toon lighting & crisp color transitions

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec2 bounds_min = vec2(-130.0, -400.0);
uniform vec2 bounds_size = vec2(280.0, 445.0);

uniform vec2 tee_center = vec2(0.0, 0.0);
uniform vec2 tee_half_size = vec2(7.5, 8.5);
uniform float tee_rot_rad = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

float tee_box_mask(vec2 xz) {
	vec2 d = xz - tee_center;
	float c = cos(-tee_rot_rad);
	float s = sin(-tee_rot_rad);
	vec2 local = vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	vec2 q = abs(local) - tee_half_size;
	float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	return 1.0 - smoothstep(-0.3, 0.35, sd);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec2 splat_uv = clamp((xz - bounds_min) / max(bounds_size, vec2(1.0)), vec2(0.0), vec2(1.0));
	vec4 splat = texture(splat_map, splat_uv);

	float w_fairway = smoothstep(0.32, 0.58, splat.r);
	float w_green = smoothstep(0.35, 0.55, splat.g);
	float w_bunker = smoothstep(0.35, 0.55, splat.b);
	float w_fringe = smoothstep(0.30, 0.55, splat.a);
	float w_tee = tee_box_mask(xz);

	// Iconic bold Mario-style checkerboard patterns
	vec2 fw_cell = floor(xz / 4.5);
	float fw_check = mod(fw_cell.x + fw_cell.y, 2.0);

	vec2 gr_cell = floor(xz / 2.2);
	float gr_check = mod(gr_cell.x + gr_cell.y, 2.0);

	vec2 rg_cell = floor(xz / 6.0);
	float rg_band = sin((xz.x + xz.y) * 0.16) * 0.5 + 0.5;

	vec3 rough_col = mix(vec3(0.09, 0.48, 0.20), vec3(0.14, 0.58, 0.24), step(0.5, rg_band));
	vec3 fairway_col = mix(vec3(0.24, 0.78, 0.22), vec3(0.36, 0.88, 0.26), fw_check);
	vec3 fringe_col = vec3(0.18, 0.70, 0.28);
	vec3 green_col = mix(vec3(0.28, 0.86, 0.36), vec3(0.42, 0.94, 0.44), gr_check);
	vec3 bunker_col = mix(vec3(0.98, 0.85, 0.42), vec3(1.0, 0.91, 0.55), step(0.5, sin(xz.x * 1.4 + xz.y * 1.1) * 0.5 + 0.5));

	vec3 col = rough_col;
	col = mix(col, fairway_col, w_fairway);
	col = mix(col, fairway_col * 1.07, w_tee);
	col = mix(col, bunker_col, w_bunker);
	col = mix(col, fringe_col, w_fringe);
	col = mix(col, green_col, w_green);

	// Bright sunlit stylized contour tint
	float hill_shade = smoothstep(0.84, 0.97, world_normal.y);
	col *= mix(0.88, 1.03, hill_shade);

	ALBEDO = col;
	ROUGHNESS = 0.72;
	METALLIC = 0.0;
	SPECULAR = 0.28;
}
