shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Hero Dzumamoto Sacred Solar Aegis Barrier
// Ornate Japanese Shinto Golden Energy Barrier (Fresnel luminous shell +
// animated sacred Asanoha/hexagonal seal lattice + ascending gold light ribbons
// + crisp sunlit ground rim — crystal clear in center so the unit reads vividly!).
// =============================================================================

uniform vec3 gold_rim_col : source_color = vec3(1.0, 0.86, 0.34);
uniform vec3 warm_amber_col : source_color = vec3(1.0, 0.58, 0.14);
uniform vec3 white_solar_col : source_color = vec3(1.0, 0.98, 0.84);
uniform float pulse_speed = 2.6;
uniform float alpha_strength = 0.88;

varying vec3 v_local;
varying vec3 v_normal_l;

// Crisp sacred hexagonal / Kikkou Japanese tortoise-shell armor barrier pattern!
float hex_edge(vec2 p) {
	p.x *= 1.1547;
	vec2 r = vec2(1.0, 1.73205);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	float edge_d = max(abs(gv.x), dot(abs(gv), normalize(r)));
	return smoothstep(0.42, 0.495, edge_d);
}

void vertex() {
	v_local = VERTEX;
	v_normal_l = normalize(NORMAL);
	// Subtle sacred breathing ripple along the barrier dome
	float ripple = sin(VERTEX.y * 5.2 - TIME * pulse_speed * 1.4) * 0.018;
	VERTEX += v_normal_l * ripple;
}

void fragment() {
	float t = TIME * pulse_speed;
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Crystal clear interior, radiant luminous rim!
	float fresnel = pow(1.0 - clamp(ndotv, 0.0, 1.0), 2.15);

	// Spherical coordinates for sacred Japanese Kikkou hexagonal barrier weave
	vec3 dir = normalize(v_local + vec3(0.0, 0.0001, 0.0));
	float ang = atan(dir.z, dir.x);
	float lat = dir.y;
	vec2 hex_uv = vec2(ang * 2.55 + t * 0.22, lat * 4.4 - t * 0.30);
	float lattice = hex_edge(hex_uv);

	// Ascending sacred energy band scanning gracefully up the barrier
	float scan = exp(-pow(fract(lat * 0.5 + 0.5 - t * 0.28) - 0.5, 2.0) * 34.0);

	// Sacred meridian gold threads (8 divine Sun rays descending from zenith)
	float rays = pow(max(0.0, cos(ang * 4.0 + t * 0.55)), 14.0) * smoothstep(-0.65, 0.95, lat);

	// Crisp glowing seal ring at the lower equator / base hem
	float base_ring = exp(-pow(lat + 0.52, 2.0) * 42.0);
	float crown_ring = exp(-pow(lat - 0.72, 2.0) * 55.0);

	float pattern = lattice * (0.28 + 0.72 * fresnel + 0.55 * scan) + rays * 0.55 + base_ring * 0.85 + crown_ring * 0.65;
	float shimmer = 0.88 + 0.12 * sin(t * 2.4 + ang * 2.0);

	vec3 col = mix(warm_amber_col, gold_rim_col, clamp(fresnel * 0.85 + lattice * 0.45, 0.0, 1.0));
	col = mix(col, white_solar_col, clamp(fresnel * fresnel * 0.75 + scan * 0.45 + crown_ring * 0.55, 0.0, 1.0));

	float alpha = clamp((fresnel * 0.72 + pattern * 0.44 + scan * 0.14) * alpha_strength * shimmer, 0.0, 0.90);
	// Fade very bottom cleanly so it blends seamlessly with the ground aura
	alpha *= smoothstep(-0.96, -0.68, lat);

	ALBEDO = col * (1.55 + fresnel * 1.15 + scan * 0.65);
	ALPHA = alpha;
}
