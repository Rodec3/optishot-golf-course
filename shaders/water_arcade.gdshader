shader_type spatial;
render_mode cull_back, depth_draw_opaque, blend_mix, diffuse_toon;

// Vibrant tropical cartoon lagoon water shader for Mushroom Kingdom Links

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.5 + TIME * 1.8) * 0.05 + cos(world_pos.z * 0.55 - TIME * 1.5) * 0.04;
}

void fragment() {
	vec2 p = world_pos.xz * 0.32;
	float wave = sin(p.x * 2.2 + TIME * 1.9) * cos(p.y * 2.4 - TIME * 1.6);
	float ring = sin((p.x + p.y) * 3.2 - TIME * 2.2) * 0.5 + 0.5;

	vec3 deep_col = vec3(0.04, 0.56, 0.88);
	vec3 bright_col = vec3(0.14, 0.78, 0.96);
	vec3 foam_col = vec3(0.88, 0.98, 1.0);

	vec3 col = mix(deep_col, bright_col, step(0.0, wave));
	col = mix(col, foam_col, step(0.92, ring * (0.5 + 0.5 * wave)));

	ALBEDO = col;
	ROUGHNESS = 0.16;
	METALLIC = 0.05;
	ALPHA = 0.90;
}
