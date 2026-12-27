shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Architectural Voxel Block Shader:
// - Crisp dark beveled block edges so small cubes read cleanly even at 100+ yards
// - Per-block subtle surface texture grain
// - Shiny glass reflection & warm interior glow encoded via vertex alpha:
//     COLOR.a >= 0.90 -> standard matte stone/brick/wood/roof
//     COLOR.a ~ 0.65  -> reflective blue curtain-wall glass
//     COLOR.a <= 0.45 -> warm lit interior window / gold beacon (emissive!)

varying vec3 local_pos;
varying vec3 world_pos;
varying vec4 v_col;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col = COLOR;
}

void fragment() {
	// BoxMesh size is 1.0 (-0.5..+0.5), so abs(local_pos) near 0.5 marks cube edges
	vec3 a = abs(local_pos);
	// Distance to nearest cube edge on the current face (second-largest coordinate)
	float m1 = max(a.x, max(a.y, a.z));
	float m2 = min(max(a.x, a.y), min(max(a.y, a.z), max(a.x, a.z)));
	float edge_mask = smoothstep(0.41, 0.49, m2);

	// Subtle crisp pixel grain on each face
	vec2 face_uv = (a.y > 0.48) ? local_pos.xz : ((a.x > 0.48) ? local_pos.zy : local_pos.xy);
	float grain = mix(0.93, 1.06, hash21(floor((face_uv + 0.5) * 4.0) + floor(world_pos.xz * 0.5)));

	vec3 base = v_col.rgb * grain;
	// Crisp dark mortar/bevel seam around every single cube
	base *= mix(1.0, 0.64, edge_mask);

	float mat_tag = v_col.a;
	if (mat_tag < 0.48) {
		// Warm illuminated window or golden spire beacon
		ALBEDO = base;
		ROUGHNESS = 0.25;
		METALLIC = 0.1;
		EMISSION = v_col.rgb * mix(1.15, 0.25, edge_mask);
	} else if (mat_tag < 0.78) {
		// Reflective architectural glass window
		ALBEDO = mix(base, vec3(0.75, 0.92, 1.0), 0.18 * (1.0 - edge_mask));
		ROUGHNESS = 0.10;
		METALLIC = 0.35;
		SPECULAR = 0.9;
		EMISSION = vec3(0.0);
	} else {
		// Matte masonry / brick / stone / timber / roof shingle
		ALBEDO = base;
		ROUGHNESS = 0.84;
		METALLIC = 0.04;
		SPECULAR = 0.25;
		EMISSION = vec3(0.0);
	}
}
