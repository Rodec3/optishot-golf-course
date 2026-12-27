shader_type spatial;
render_mode cull_back, depth_draw_opaque, blend_mix;

// Blocky pixelated Minecraft-style animated water shader

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 scroll = world_pos.xz + vec2(TIME * 0.6, TIME * 0.35);
	vec2 pix = floor(scroll * 1.8);
	float n = hash21(pix);

	vec3 c1 = vec3(0.14, 0.42, 0.84);
	vec3 c2 = vec3(0.20, 0.54, 0.94);
	vec3 c3 = vec3(0.45, 0.74, 0.98);

	vec3 col = mix(c1, c2, step(0.45, n));
	col = mix(col, c3, step(0.88, n));

	// Subtle voxel tile seams
	vec2 tile_uv = fract(world_pos.xz / 2.0);
	float edge = min(min(tile_uv.x, 1.0 - tile_uv.x), min(tile_uv.y, 1.0 - tile_uv.y));
	col *= mix(0.92, 1.0, step(0.04, edge));

	ALBEDO = col;
	ROUGHNESS = 0.25;
	METALLIC = 0.0;
	ALPHA = 0.88;
}
