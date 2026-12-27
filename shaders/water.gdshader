shader_type spatial;
render_mode cull_back, depth_draw_opaque, blend_mix, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.09, 0.36, 0.42);
uniform vec3 deep_color : source_color = vec3(0.04, 0.16, 0.26);
uniform vec3 sky_tint : source_color = vec3(0.62, 0.82, 0.96);
uniform float wave_speed = 0.65;
uniform float wave_scale = 0.35;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(world_pos.x * 0.45 + TIME * wave_speed * 1.4) * 0.03;
	float w2 = cos(world_pos.z * 0.52 - TIME * wave_speed * 1.1) * 0.03;
	VERTEX.y += w1 + w2;
}

void fragment() {
	vec2 p = world_pos.xz * wave_scale;
	float t = TIME * wave_speed;

	// Analytical animated ripple perturbation
	float dx = cos(p.x * 2.4 + t * 1.6) * 0.08 + cos((p.x + p.y) * 3.7 - t * 1.9) * 0.05;
	float dz = sin(p.y * 2.7 - t * 1.4) * 0.08 + sin((p.x - p.y) * 4.1 + t * 2.1) * 0.05;
	vec3 ripple_n = normalize(vec3(dx, 1.0, dz));

	float fresnel = pow(1.0 - clamp(dot(normalize(VIEW), ripple_n), 0.0, 1.0), 3.2);
	float shimmer = 0.5 + 0.5 * sin(p.x * 1.3 + p.y * 1.1 + t * 0.7);
	vec3 water_base = mix(deep_color, shallow_color, shimmer * 0.45 + 0.25);

	ALBEDO = mix(water_base, sky_tint, clamp(fresnel * 0.75, 0.0, 0.85));
	ROUGHNESS = 0.08;
	METALLIC = 0.15;
	SPECULAR = 0.9;
	ALPHA = mix(0.86, 0.97, fresnel);
}
