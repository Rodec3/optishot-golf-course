shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec3 flag_color : source_color = vec3(0.88, 0.16, 0.16);
uniform vec3 stripe_color : source_color = vec3(0.98, 0.96, 0.92);
uniform float wind_speed = 6.0;

void vertex() {
	float dist_from_pole = clamp(UV.x, 0.0, 1.0);
	float freq = 3.2 + wind_speed * 0.35;
	float amp = (0.04 + clamp(wind_speed, 0.0, 20.0) * 0.008) * dist_from_pole;
	VERTEX.z += sin(UV.x * 7.0 - TIME * freq + UV.y * 2.2) * amp;
	VERTEX.y += cos(UV.x * 5.0 - TIME * freq * 0.8) * amp * 0.35;
}

void fragment() {
	// Crisp golf flag emblem (horizontal center stripe)
	float band = step(0.38, UV.y) * (1.0 - step(0.62, UV.y));
	ALBEDO = mix(flag_color, stripe_color, band * 0.85);
	ROUGHNESS = 0.75;
	METALLIC = 0.0;
}
