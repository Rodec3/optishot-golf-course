shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Regulation 20-slice Dartboard Procedural Shader
// UV is 0..1 across the circular board face (center at 0.5, 0.5, radius 0.5).
// Scoring rings (fraction of playing radius R = 0.84 of full disc so outer black number ring fits cleanly):
//   0.000 - 0.065 : Double Bullseye (50 pts, crimson)
//   0.065 - 0.155 : Outer Bull (25 pts, emerald)
//   0.155 - 0.560 : Inner Single (black / cream)
//   0.560 - 0.640 : Triple Ring (3x, red / green)
//   0.640 - 0.900 : Outer Single (black / cream)
//   0.900 - 1.000 : Double Ring (2x, red / green)
//   1.000 - 1.190 : Black Number Surround Ring

uniform float flash_amount = 0.0;
uniform vec2 last_hit_uv = vec2(-10.0, -10.0);

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..+1 across full board disc
	float dist = length(p);
	if (dist > 1.0) {
		discard;
	}

	// Normalize radius relative to outer Double Ring (at 0.84 of full disc)
	float r = dist / 0.84;

	// Clockwise angle from 12 o'clock (+Y up in UV -> note: UV.y = 0 is top on PlaneMesh FACE_Z)
	float ang = atan(p.x, -p.y); // 0 at top (12 o'clock), +clockwise
	if (ang < 0.0) {
		ang += 6.28318530718;
	}

	// Each of the 20 wedges spans 18 degrees (PI/10); segment 20 is centered on 0 deg (-9..+9 deg)
	float slice_w = 6.28318530718 / 20.0;
	float shifted = mod(ang + slice_w * 0.5, 6.28318530718);
	float slice_idx = floor(shifted / slice_w);
	float in_slice = mod(shifted, slice_w);
	float even_slice = mod(slice_idx, 2.0); // 0 = black/red (starts with 20), 1 = cream/green

	vec3 col_black = vec3(0.08, 0.09, 0.10);
	vec3 col_cream = vec3(0.95, 0.91, 0.80);
	vec3 col_red   = vec3(0.84, 0.14, 0.14);
	vec3 col_green = vec3(0.10, 0.58, 0.24);
	vec3 col_wire  = vec3(0.80, 0.83, 0.86);
	vec3 col_rim   = vec3(0.06, 0.07, 0.08);

	vec3 col = col_rim;
	float emit = 0.0;

	if (r <= 1.0) {
		if (r <= 0.065) {
			col = col_red;
			emit = 0.25;
		} else if (r <= 0.155) {
			col = col_green;
			emit = 0.15;
		} else if ((r >= 0.56 && r <= 0.64) || (r >= 0.90 && r <= 1.00)) {
			col = mix(col_red, col_green, even_slice);
			emit = 0.12;
		} else {
			col = mix(col_black, col_cream, even_slice);
		}

		// Metallic spider wire rings
		float wire = 0.0;
		float ring_w = 0.008;
		wire = max(wire, 1.0 - smoothstep(0.0, ring_w, abs(r - 0.065)));
		wire = max(wire, 1.0 - smoothstep(0.0, ring_w, abs(r - 0.155)));
		wire = max(wire, 1.0 - smoothstep(0.0, ring_w, abs(r - 0.560)));
		wire = max(wire, 1.0 - smoothstep(0.0, ring_w, abs(r - 0.640)));
		wire = max(wire, 1.0 - smoothstep(0.0, ring_w, abs(r - 0.900)));
		wire = max(wire, 1.0 - smoothstep(0.0, ring_w, abs(r - 1.000)));

		// Radial spider wires outside Outer Bull
		if (r > 0.155) {
			float ang_edge = min(in_slice, slice_w - in_slice) * r;
			wire = max(wire, 1.0 - smoothstep(0.003, 0.0085, ang_edge));
		}

		col = mix(col, col_wire, wire * 0.85);
	} else {
		// Outer black number ring with subtle gold trim edge
		float outer_trim = 1.0 - smoothstep(0.0, 0.025, abs(dist - 0.985));
		col = mix(col_rim, vec3(0.88, 0.74, 0.28), outer_trim * 0.75);
	}

	// Impact hit glow ripple around the last dart landing spot
	float hit_d = length(UV - last_hit_uv);
	float ripple = (1.0 - smoothstep(0.0, 0.045, hit_d)) * flash_amount;
	col = mix(col, vec3(1.0, 0.96, 0.55), ripple * 0.85);
	emit += ripple * 1.4;

	ALBEDO = col;
	ROUGHNESS = 0.65;
	METALLIC = 0.05;
	EMISSION = col * emit;
}
