shader_type sky;

// Realistic procedural atmospheric sky with Rayleigh/Mie scattering,
// sunlit multi-layer cumulus clouds, and live DirectionalLight3D sun tracking.

uniform vec3 sky_top_color : source_color = vec3(0.14, 0.36, 0.68);
uniform vec3 sky_horizon_color : source_color = vec3(0.62, 0.78, 0.90);
uniform vec3 ground_horizon_color : source_color = vec3(0.32, 0.40, 0.34);
uniform vec3 ground_bottom_color : source_color = vec3(0.10, 0.14, 0.11);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shadow_color : source_color = vec3(0.46, 0.56, 0.68);
uniform vec3 sun_halo_color : source_color = vec3(1.0, 0.88, 0.68);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.44;
uniform float cloud_speed = 0.008;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_clouds(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 5; i++) {
		v += amp * noise2d(p);
		p = rot * p * 2.04 + vec2(11.3, 7.1);
		amp *= 0.50;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;

	// Smooth Rayleigh-like sky dome gradient
	float horizon_curve = pow(1.0 - clamp(y, 0.0, 1.0), 2.6);
	vec3 sky_col = mix(sky_top_color, sky_horizon_color, horizon_curve);

	// Ground hemisphere reflection gradient
	vec3 gnd_col = mix(ground_horizon_color, ground_bottom_color, clamp(-y * 3.5, 0.0, 1.0));
	vec3 col = mix(gnd_col, sky_col, smoothstep(-0.04, 0.02, y));

	// Live sun disc + Mie forward atmospheric scattering glow
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float mie_wide = pow(sun_dot, 6.0) * 0.28;
	float mie_tight = pow(sun_dot, 48.0) * 0.55;
	float sun_disc = smoothstep(0.99935, 0.99975, sun_dot) * 4.5;
	float horizon_warmth = pow(1.0 - abs(y), 4.0) * pow(sun_dot, 2.0) * 0.25;

	col += sun_halo_color * (mie_wide + mie_tight + horizon_warmth) * smoothstep(-0.08, 0.05, y);
	col += vec3(1.0, 0.97, 0.90) * sun_disc * smoothstep(-0.02, 0.02, y);

	// Layered volumetric-look cumulus clouds projected onto high dome
	if (y > 0.015 && cloud_coverage > 0.01) {
		float dome_h = 1.0 / (y + 0.14);
		vec2 uv = dir.xz * dome_h * 0.42;
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.45);

		float base_n = fbm_clouds(uv + drift);
		float detail_n = fbm_clouds(uv * 2.3 - drift * 1.4);
		float density = base_n * 0.78 + detail_n * 0.22;

		float thresh = 1.0 - cloud_coverage * 0.72;
		float cloud_mask = smoothstep(thresh, thresh + 0.24, density);

		// Directional self-shadowing sample offset toward the sun
		vec2 sun_off = normalize(sun_dir.xz + vec2(0.0001)) * 0.10;
		float sun_sample = fbm_clouds(uv + drift + sun_off);
		float light_trans = clamp(1.0 - (sun_sample - base_n) * 3.8, 0.0, 1.0);
		float silver_lining = pow(sun_dot, 10.0) * (1.0 - cloud_mask * 0.55) * 0.55;

		vec3 c_col = mix(cloud_shadow_color, cloud_lit_color, light_trans * 0.82 + 0.18);
		c_col += sun_halo_color * silver_lining;

		// Soft atmospheric fade near the distant horizon
		float horizon_fade = smoothstep(0.015, 0.18, y);
		col = mix(col, c_col, cloud_mask * horizon_fade * 0.88);
	}

	COLOR = col;
}
