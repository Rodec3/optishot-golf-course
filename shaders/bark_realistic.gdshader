shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Craggy realistic tree bark shader with vertical ridge normal bump & base moss tint.

uniform vec3 bark_light : source_color = vec3(0.26, 0.19, 0.13);
uniform vec3 bark_dark : source_color = vec3(0.11, 0.08, 0.05);
uniform vec3 moss_color : source_color = vec3(0.14, 0.24, 0.10);
uniform float horizontal_bands = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying float local_y;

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
	local_y = VERTEX.y;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Stretched vertical bark fissures OR horizontal papery birch lenticels
	vec2 bark_uv = mix(
		vec2((world_pos.x + world_pos.z) * 5.5, world_pos.y * 1.4),
		vec2((world_pos.x + world_pos.z) * 1.8, world_pos.y * 9.5),
		horizontal_bands
	);
	float f1 = noise2d(bark_uv);
	float f2 = noise2d(bark_uv * 2.4 + vec2(3.1, 1.7));
	float furrow = f1 * 0.65 + f2 * 0.35;

	float band_t = mix(smoothstep(0.22, 0.78, furrow), smoothstep(0.28, 0.44, furrow), horizontal_bands);
	vec3 col = mix(bark_dark, bark_light, band_t);
	float moss = smoothstep(0.45, 0.80, noise2d(world_pos.xz * 1.8)) * (1.0 - smoothstep(-2.0, 0.4, local_y)) * 0.45;
	col = mix(col, moss_color, moss);

	float eps = 0.08;
	float fx = noise2d(bark_uv + vec2(eps, 0.0)) - f1;
	float fy = noise2d(bark_uv + vec2(0.0, eps)) - f1;
	vec3 n_world = normalize(world_normal + vec3(fx * 2.2, fy * 0.6, fx * 2.2));

	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ROUGHNESS = mix(0.96, 0.78, band_t);
	METALLIC = 0.0;
	SPECULAR = 0.14;
}
