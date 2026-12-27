shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Vertex COLOR carries local terrain slope:
//   COLOR.r = (slope_x * 4.0) + 0.5
//   COLOR.g = (slope_z * 4.0) + 0.5
//   COLOR.b = green edge fade (0 at edge, 1 inside green)

uniform float grid_spacing = 1.25;
uniform float line_thickness = 0.055;
uniform float opacity = 0.82;

varying vec3 world_pos;
varying vec4 v_col;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col = COLOR;
}

void fragment() {
	float mask = v_col.b;
	if (mask < 0.02) {
		discard;
	}

	vec2 slope = vec2((v_col.r - 0.5) * 0.5, (v_col.g - 0.5) * 0.5);
	float slope_mag = length(slope);

	// Grid coordinates in meters
	vec2 cell = fract(world_pos.xz / grid_spacing);
	vec2 dist_edge = min(cell, 1.0 - cell);

	float lx = 1.0 - smoothstep(line_thickness * 0.4, line_thickness, dist_edge.x);
	float lz = 1.0 - smoothstep(line_thickness * 0.4, line_thickness, dist_edge.y);
	float line_alpha = max(lx, lz) * 0.48;

	// Animated flowing beads along grid lines moving downhill in slope direction
	float bead_x = 0.0;
	if (dist_edge.y < line_thickness * 1.45) {
		float speed_x = clamp(slope.x * 16.0, -3.5, 3.5);
		float phase = fract(world_pos.x / grid_spacing - TIME * speed_x);
		float d = abs(phase - 0.5);
		bead_x = (1.0 - smoothstep(0.05, 0.13, d)) * smoothstep(0.004, 0.03, abs(slope.x));
	}

	float bead_z = 0.0;
	if (dist_edge.x < line_thickness * 1.45) {
		float speed_z = clamp(slope.y * 16.0, -3.5, 3.5);
		float phase = fract(world_pos.z / grid_spacing - TIME * speed_z);
		float d = abs(phase - 0.5);
		bead_z = (1.0 - smoothstep(0.05, 0.13, d)) * smoothstep(0.004, 0.03, abs(slope.y));
	}

	float bead = max(bead_x, bead_z);

	// Color-code slope severity (flat = mint/cyan, moderate = gold, steep = coral)
	vec3 flat_col = vec3(0.42, 0.96, 0.72);
	vec3 mid_col = vec3(1.0, 0.86, 0.25);
	vec3 steep_col = vec3(1.0, 0.36, 0.22);

	float t = clamp(slope_mag * 18.0, 0.0, 1.0);
	vec3 base_col = t < 0.5
		? mix(flat_col, mid_col, t * 2.0)
		: mix(mid_col, steep_col, (t - 0.5) * 2.0);

	vec3 final_col = mix(base_col, vec3(1.0, 1.0, 1.0), bead * 0.65);
	float alpha = clamp(line_alpha + bead * 0.9, 0.0, 1.0) * mask * opacity;

	if (alpha < 0.02) {
		discard;
	}

	ALBEDO = final_col;
	ALPHA = alpha;
}
