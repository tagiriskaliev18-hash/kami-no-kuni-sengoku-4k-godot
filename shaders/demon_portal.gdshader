shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Demon-Dimension Rift Portal & Ritual Seal
// Edo-Gothic x Demon Slayer Infinity Castle x Okami Sumi-e Abyssal Vortex.
// Supports both the recessed vertical gateway rift (is_threshold_rune = false)
// and a subtle dark-ember threshold ritual seal (is_threshold_rune = true).
// =============================================================================

uniform bool is_threshold_rune = false;
uniform vec3 void_color : source_color = vec3(0.020, 0.004, 0.035);       // #050109 abyssal obsidian
uniform vec3 crimson_deep : source_color = vec3(0.541, 0.039, 0.118);     // #8a0a1e dark blood
uniform vec3 crimson_bright : source_color = vec3(1.000, 0.157, 0.220);   // #ff2838 demon scarlet
uniform vec3 violet_occult : source_color = vec3(0.608, 0.173, 1.000);    // #9b2cff cursed indigo-violet
uniform vec3 ember_hot : source_color = vec3(1.000, 0.720, 0.560);        // hot core sparks
uniform float rift_intensity : hint_range(0.5, 6.0) = 2.35;
uniform float swirl_speed : hint_range(0.1, 4.0) = 1.15;
uniform float parallax_depth : hint_range(0.0, 0.6) = 0.22;

varying vec3 v_tangent_view;
varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.08 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// Procedural archaic Oni seal / ofuda ring glyph pattern
float oni_seal_ring(vec2 p, float r, float angle, float t) {
	// Outer and inner crisp calligraphy circles
	float ring_outer = exp(-pow((r - 0.73) / 0.016, 2.0));
	float ring_inner = exp(-pow((r - 0.60) / 0.012, 2.0));

	// Rotating 8-fold archaic kanji-like stroke segments between rings
	float band = smoothstep(0.58, 0.615, r) * (1.0 - smoothstep(0.715, 0.75, r));
	float rot_a = angle + t * 0.42;
	float sector = floor(fract(rot_a / 6.2831853) * 12.0);
	float local_a = fract(fract(rot_a / 6.2831853) * 12.0) - 0.5;
	float local_r = (r - 0.61) / 0.11;

	// Calligraphic glyph strokes per sector (deterministic per sector)
	float h1 = hash21(vec2(sector, 1.3));
	float h2 = hash21(vec2(sector, 4.7));
	float stroke_v = exp(-pow((local_a - (h1 - 0.5) * 0.25) / 0.065, 2.0)) * smoothstep(0.12, 0.25, local_r) * (1.0 - smoothstep(0.75, 0.90, local_r));
	float stroke_h = exp(-pow((local_r - (0.35 + h2 * 0.35)) / 0.09, 2.0)) * smoothstep(0.38, 0.18, abs(local_a));
	float stroke_d = exp(-pow(((local_a * 1.4) - (local_r - 0.5) * (h1 > 0.5 ? 0.7 : -0.7)) / 0.08, 2.0)) * smoothstep(0.32, 0.14, abs(local_a));
	float glyphs = clamp(stroke_v + stroke_h + stroke_d * 0.75, 0.0, 1.0) * band;

	// Counter-rotating sacred octagram / Oni crest spikes
	float rot_b = angle - t * 0.28;
	float star_r = 0.56 + 0.055 * cos(rot_b * 8.0);
	float star_line = exp(-pow((r - star_r) / 0.013, 2.0));

	return clamp(ring_outer * 0.9 + ring_inner * 0.75 + glyphs * 1.15 + star_line * 0.65, 0.0, 1.6);
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;

	// NaN-safe camera view vector in local tangent space (never depends on optional mesh TANGENT attribute!)
	vec3 cam_world = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_cam = cam_world - wp.xyz;
	vec3 view_dir_w = length(to_cam) > 0.0001 ? normalize(to_cam) : vec3(0.0, 0.0, 1.0);
	vec3 n_raw = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 n_w = length(n_raw) > 0.0001 ? normalize(n_raw) : vec3(0.0, 0.0, 1.0);
	vec3 ref_up = abs(n_w.y) < 0.92 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
	vec3 t_w = normalize(cross(ref_up, n_w));
	vec3 b_w = normalize(cross(n_w, t_w));
	v_tangent_view = vec3(dot(view_dir_w, t_w), dot(view_dir_w, b_w), max(abs(dot(view_dir_w, n_w)), 0.25));
}

void fragment() {
	float t = TIME * swirl_speed;
	vec2 p = UV * 2.0 - 1.0;

	if (is_threshold_rune) {
		// Subtle carved dark-ember ritual seal strictly contained inside the dark stone threshold
		float r = length(p);
		float angle = atan(p.y, p.x);

		// Hard cutoff well inside the mesh so ZERO square border or pancake glow ever appears
		float outer_mask = 1.0 - smoothstep(0.76, 0.94, r);
		if (outer_mask <= 0.005) {
			discard;
		}

		float seal = oni_seal_ring(p, r, angle, t * 0.65);
		float inner_ring = exp(-pow((r - 0.38) / 0.018, 2.0));
		float veins_n = fbm(p * 4.5 + vec2(t * 0.22, -t * 0.18));
		float cracks = smoothstep(0.60, 0.80, veins_n) * (1.0 - smoothstep(0.15, 0.78, r));

		float pulse = 0.78 + 0.22 * sin(t * 1.9 + r * 4.0);
		vec3 rune_col = mix(crimson_deep, crimson_bright, clamp(seal * 0.75 + cracks * 0.4, 0.0, 1.0));
		rune_col = mix(rune_col, violet_occult, smoothstep(0.45, 0.80, r) * 0.42);
		rune_col += ember_hot * pow(clamp(seal, 0.0, 1.0), 2.5) * 0.35;

		// Keep center dark obsidian-stone transparent so only crisp glowing runes & subtle cracks show!
		float energy = clamp(seal * 0.88 + inner_ring * 0.65 + cracks * 0.38, 0.0, 1.0);
		float alpha_rune = energy * outer_mask * 0.78;
		ALBEDO = rune_col * (0.95 * rift_intensity * 0.55) * pulse;
		ALPHA = alpha_rune;
	} else {
		// =====================================================================
		// BREATHTAKING VERTICAL DEMON-DIMENSION RIFT PORTAL
		// =====================================================================
		// Soft shrine-arch radial distance (slightly taller arch silhouette, zero hard edges)
		vec2 arch_p = vec2(p.x * 1.06, p.y * 1.02);
		// Slight pointed temple arch taper toward top (UV.y = 1 => p.y = +1)
		float top_taper = mix(1.0, 1.18, smoothstep(0.05, 0.95, p.y));
		arch_p.x *= top_taper;

		float base_r = length(arch_p);
		float angle = atan(arch_p.y, arch_p.x);

		// Organic sumi-e ink-flame boundary ripple so contour looks torn open in reality
		float edge_noise = fbm(vec2(angle * 3.0 + t * 0.55, base_r * 3.5 - t * 0.9)) - 0.5;
		float r = base_r + edge_noise * 0.085;

		// Soft radial-arch alpha fade -> ZERO rectangular quad borders ever!
		float portal_alpha = 1.0 - smoothstep(0.76, 0.96, r);
		if (portal_alpha <= 0.004) {
			discard;
		}

		// True 3D Parallax UV offsets looking deep into the dark burning demon realm
		vec2 parallax_dir = v_tangent_view.xy / (v_tangent_view.z + 0.35);
		vec2 p_mid  = arch_p - parallax_dir * (parallax_depth * 0.55);
		vec2 p_deep = arch_p - parallax_dir * (parallax_depth * 1.25);
		vec2 p_abyss = arch_p - parallax_dir * (parallax_depth * 2.0);

		// --- LAYER 0: Deep Abyssal Burning Demon Realm (Infinity Castle embers & nebula) ---
		float r_abyss = length(p_abyss);
		float a_abyss = atan(p_abyss.y, p_abyss.x);
		float deep_nebula = fbm(p_abyss * 3.2 + vec2(sin(t * 0.25), -t * 0.42));
		// Distant vertical burning pagoda-like ember streaks deep in the rift
		float realm_embers = smoothstep(0.68, 0.90, fbm(vec2(p_abyss.x * 9.5 + sin(t * 0.3) * 0.4, p_abyss.y * 5.0 - t * 0.85)));
		vec3 col = void_color;
		col += vec3(0.14, 0.015, 0.22) * smoothstep(0.35, 0.85, deep_nebula) * (1.0 - smoothstep(0.0, 0.72, r_abyss)) * 0.65;
		col += crimson_deep * realm_embers * 0.85 * (1.0 - smoothstep(0.10, 0.78, r_abyss));

		// --- LAYER 1: Multi-Layer Swirling Sumi-e Vortex Spirals ---
		float r_deep = length(p_deep);
		float a_deep = atan(p_deep.y, p_deep.x);
		float swirl_1 = a_deep + 4.4 / (r_deep + 0.26) - t * 1.35;
		vec2 uv_swirl1 = vec2(cos(swirl_1), sin(swirl_1)) * r_deep * 2.6;
		float n_vortex1 = fbm(uv_swirl1 + vec2(t * 0.3, -t * 0.25));
		// Crisp calligraphic Okami spiral arms
		float arm_1 = pow(clamp(sin(swirl_1 * 3.0 + n_vortex1 * 3.4) * 0.5 + 0.5, 0.0, 1.0), 2.2);

		float r_mid = length(p_mid);
		float a_mid = atan(p_mid.y, p_mid.x);
		float swirl_2 = a_mid - 3.1 / (r_mid + 0.34) + t * 0.95;
		vec2 uv_swirl2 = vec2(cos(swirl_2), sin(swirl_2)) * r_mid * 3.4;
		float n_vortex2 = fbm(uv_swirl2 - vec2(t * 0.45, t * 0.32));
		float arm_2 = pow(clamp(cos(swirl_2 * 2.0 + n_vortex2 * 4.2) * 0.5 + 0.5, 0.0, 1.0), 2.6);

		// Keep the very center a terrifying deep obsidian void (#050109) pulling light inward!
		float void_well = smoothstep(0.10, 0.50, r_mid);
		vec3 vortex_crimson = mix(crimson_deep, crimson_bright, smoothstep(0.25, 0.85, arm_1 * n_vortex1 * 1.55));
		vec3 vortex_violet  = mix(vec3(0.22, 0.03, 0.45), violet_occult, smoothstep(0.20, 0.88, arm_2 * n_vortex2 * 1.6));

		col = mix(col, vortex_crimson, arm_1 * void_well * 0.78);
		col += vortex_violet * arm_2 * void_well * 0.62;

		// Subtle sumi-e ink dark tendrils curling through the vortex for razor contrast
		float ink_tendril = smoothstep(0.56, 0.78, fbm(uv_swirl1 * 1.35 + vec2(3.1, -t * 0.6)));
		col *= mix(1.0, 0.22, ink_tendril * void_well * 0.65);

		// --- LAYER 2: Glowing Rotating Archaic Oni Seal Ring ---
		float seal = oni_seal_ring(p_mid, r_mid, a_mid, t);
		float seal_flicker = 0.84 + 0.16 * sin(t * 4.2 + a_mid * 3.0);
		vec3 seal_col = mix(crimson_bright, violet_occult, 0.38 + 0.28 * sin(a_mid * 2.0 - t * 1.4));
		seal_col = mix(seal_col, ember_hot, smoothstep(0.85, 1.45, seal) * 0.55);
		col += seal_col * seal * 0.72 * seal_flicker;

		// --- LAYER 3: Electric Crimson Rim-Edge Glow & Crackling Dimensional Tears ---
		float rim_band = exp(-pow((r - 0.79) / 0.068, 2.0));
		float lightning_n = abs(fbm(vec2(angle * 7.0 - t * 2.4, r * 12.0 + t * 1.6)) - 0.5);
		float lightning = smoothstep(0.065, 0.008, lightning_n) * exp(-pow((r - 0.77) / 0.12, 2.0));

		// Rising floating demon-realm sparks inside the rift
		vec2 spark_uv = vec2(arch_p.x * 8.0 + sin(arch_p.y * 5.0 + t * 2.0) * 0.35, arch_p.y * 8.0 - t * 2.1);
		vec2 sp_cell = floor(spark_uv);
		vec2 sp_f = fract(spark_uv) - 0.5;
		float sp_rnd = hash21(sp_cell);
		float sp_dot = smoothstep(0.16, 0.02, length(sp_f - (vec2(sp_rnd, fract(sp_rnd * 17.3)) - 0.5) * 0.55));
		float sparks = sp_dot * step(0.80, sp_rnd) * smoothstep(0.18, 0.70, r) * (1.0 - smoothstep(0.72, 0.90, r));

		vec3 rim_col = mix(crimson_bright, violet_occult, 0.26 + 0.22 * sin(angle * 4.0 + t * 1.7));
		col += rim_col * rim_band * 1.25;
		col += mix(crimson_bright, ember_hot, 0.72) * lightning * 1.45;
		col += ember_hot * sparks * 1.35;

		// Subtle breathing rift pulse
		float pulse = 0.92 + 0.08 * sin(t * 2.3) + 0.04 * cos(t * 5.1);

		// Deepen outer smoke edge slightly before alpha vanishes so no pale halo forms
		float core_solid = 1.0 - smoothstep(0.68, 0.88, r);
		col = mix(col * 0.85, col, core_solid);

		ALBEDO = col * rift_intensity * pulse;
		ALPHA = clamp(portal_alpha * (0.97 + rim_band * 0.15), 0.0, 1.0);
	}
}
