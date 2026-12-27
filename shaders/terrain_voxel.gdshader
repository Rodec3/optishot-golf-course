shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Minecraft-inspired blocky voxel terrain shader:
// - Pixelated texels locked to world-space block grid
// - Automatic brown dirt / gray cobblestone cliff sides on steep block steps
// - Crisp pixelated emerald grass, checkerboard fairway blocks, and sand blocks

uniform sampler2D splat_map : filter_nearest, repeat_disable;
uniform vec2 bounds_min = vec2(-125.0, -385.0);
uniform vec2 bounds_size = vec2(270.0, 430.0);

uniform vec2 tee_center = vec2(0.0, 0.0);
uniform vec2 tee_half_size = vec2(7.0, 8.0);
uniform float tee_rot_rad = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float tee_box_mask(vec2 xz) {
	vec2 d = xz - tee_center;
	float c = cos(-tee_rot_rad);
	float s = sin(-tee_rot_rad);
	vec2 local = vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	vec2 q = abs(local) - tee_half_size;
	float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	return 1.0 - step(0.0, sd);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Quantize to 2m voxel blocks for splat lookup, and 4x4 pixels per block for texture detail
	vec2 block_id = floor(world_pos.xz / 2.0);
	vec2 block_center = (block_id + 0.5) * 2.0;
	vec2 pix_id = floor(world_pos.xz * 2.5);
	vec2 block_uv = fract(world_pos.xz / 2.0);

	vec2 splat_uv = clamp((block_center - bounds_min) / max(bounds_size, vec2(1.0)), vec2(0.0), vec2(1.0));
	vec4 splat = texture(splat_map, splat_uv);

	float w_fairway = step(0.45, splat.r);
	float w_green = step(0.45, splat.g);
	float w_bunker = step(0.45, splat.b);
	float w_fringe = step(0.45, splat.a);
	float w_tee = tee_box_mask(block_center);

	float px_noise = hash21(pix_id);
	float blk_checker = mod(block_id.x + block_id.y, 2.0);

	// Iconic voxel palette
	vec3 rough_col = mix(vec3(0.20, 0.44, 0.14), vec3(0.27, 0.54, 0.18), step(0.5, px_noise));
	vec3 fairway_col = mix(vec3(0.32, 0.68, 0.22), vec3(0.38, 0.76, 0.26), blk_checker) * mix(0.92, 1.06, px_noise);
	vec3 fringe_col = vec3(0.26, 0.60, 0.20) * mix(0.92, 1.05, px_noise);
	vec3 green_col = mix(vec3(0.35, 0.80, 0.30), vec3(0.42, 0.86, 0.35), blk_checker) * mix(0.95, 1.04, px_noise);
	vec3 sand_col = mix(vec3(0.87, 0.81, 0.55), vec3(0.93, 0.88, 0.64), step(0.45, px_noise));

	// Dirt & stone side faces for terraced voxel cliffs
	vec2 side_pix = floor(vec2(world_pos.x + world_pos.z, world_pos.y) * 2.5);
	float side_n = hash21(side_pix);
	vec3 dirt_col = mix(vec3(0.42, 0.29, 0.18), vec3(0.52, 0.37, 0.23), step(0.5, side_n));
	vec3 stone_col = mix(vec3(0.45, 0.47, 0.49), vec3(0.56, 0.58, 0.60), step(0.55, side_n));
	vec3 cliff_col = mix(dirt_col, stone_col, step(6.5, world_pos.y));

	vec3 top_col = rough_col;
	top_col = mix(top_col, fairway_col, w_fairway);
	top_col = mix(top_col, fairway_col * 1.06, w_tee);
	top_col = mix(top_col, sand_col, w_bunker);
	top_col = mix(top_col, fringe_col, w_fringe);
	top_col = mix(top_col, green_col, w_green);

	// Subtle crisp voxel block outline on top faces
	float edge_dist = min(min(block_uv.x, 1.0 - block_uv.x), min(block_uv.y, 1.0 - block_uv.y));
	float grid_darken = mix(0.88, 1.0, smoothstep(0.02, 0.06, edge_dist));
	top_col *= grid_darken;

	// Steep step walls turn into blocky dirt/stone cliff faces
	float is_cliff = 1.0 - smoothstep(0.76, 0.86, world_normal.y);
	vec3 final_col = mix(top_col, cliff_col, is_cliff);

	ALBEDO = final_col;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	SPECULAR = 0.12;
}
