shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_toon;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Balanced Okami / Ukiyo-e Master Shader
// Luminous airy shadows (zero black crush), zoom-adaptive micro-detail & hatch,
// subtle sumi-e creases, crisp team colors & backlit subsurface translucency.
// =============================================================================

group_uniforms textures;
uniform sampler2D tex_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // R=AO, G=Roughness, B=Metallic
uniform sampler2D tex_comic_mask : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // R=Curvature/Cavity, G=Ink, B=Hatch/Halftone, A=SSS
uniform sampler2D tex_emission : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;

group_uniforms surface;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool has_orm_map = false;
uniform float roughness_default : hint_range(0.0, 1.0) = 0.74;
uniform float metallic_default : hint_range(0.0, 1.0) = 0.06;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.85;
uniform vec3 emission_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float emission_strength : hint_range(0.0, 12.0) = 2.0;

group_uniforms clan_and_status;
uniform bool use_player_color = false;
uniform vec4 u_player_color : source_color = vec4(0.141, 0.345, 0.659, 1.0);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform bool crimson_demon_copy = false;
uniform vec3 crimson_copy_color : source_color = vec3(0.82, 0.09, 0.14);

group_uniforms foliage;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.4;
uniform vec3 canopy_glow_color : source_color = vec3(1.0, 0.76, 0.84);
uniform float canopy_glow_strength : hint_range(0.0, 1.5) = 0.0;
uniform bool wind_sway = false;
uniform float wind_amp : hint_range(0.0, 0.35) = 0.06;
uniform float wind_speed : hint_range(0.1, 6.0) = 2.0;
uniform bool allow_chop_shake = false;

group_uniforms comic_shading;
uniform vec3 shadow_tint_color : source_color = vec3(0.36, 0.44, 0.68); // Luminous Miyazaki cobalt-indigo shadow (never muddy!)
uniform vec3 rim_light_color : source_color = vec3(1.0, 0.91, 0.62);   // Radiant golden sunlit rim
uniform vec3 sss_color : source_color = vec3(1.0, 0.74, 0.84);         // Translucent sakura/wing glow
uniform float cel_softness : hint_range(0.005, 0.25) = 0.036;
uniform float brush_wobble : hint_range(0.0, 0.25) = 0.115;
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.62;
uniform float halftone_strength : hint_range(0.0, 1.0) = 0.16;
uniform float cavity_ink_strength : hint_range(0.0, 1.0) = 0.64;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.85;
uniform float sss_strength : hint_range(0.0, 2.0) = 0.0;
uniform float pigment_vibrance : hint_range(0.8, 1.6) = 1.20;

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

vec2 triplanar_uv(vec3 wp, vec3 wn) {
	vec3 w = pow(max(abs(wn), vec3(0.001)), vec3(4.0));
	w /= max(0.0001, w.x + w.y + w.z);
	return wp.zy * w.x + wp.xz * w.y + wp.xy * w.z;
}

// True planar stroke evaluation (eliminates uneven diagonal stretching/bunching on 45-deg pitched roofs!)
float _planar_hatch_lines(vec2 p, float deep_factor) {
	vec2 d1 = vec2(p.x * 0.7880 + p.y * 0.6157, -p.x * 0.6157 + p.y * 0.7880);
	float n1 = vnoise(vec2(d1.x * 0.85, d1.y * 1.25));
	float ph1 = d1.y * 2.85 + (n1 - 0.5) * 0.30;
	float fw1 = clamp(fwidth(ph1), 0.014, 0.55);
	float aa1 = 1.0 - smoothstep(0.24, 0.46, fw1);
	float r1 = abs(fract(ph1) - 0.5) * 2.0;
	float id1 = floor(ph1);
	float press1 = vnoise(vec2(d1.x * 0.68, id1 * 1.73 + 2.1));
	float w1 = mix(0.14, 0.30, smoothstep(0.22, 0.80, press1));
	float line1 = (1.0 - smoothstep(max(0.02, w1 - fw1 * 0.60), w1 + 0.10 + fw1 * 0.85, r1))
		* smoothstep(0.22, 0.58, vnoise(vec2(d1.x * 1.45, id1 * 2.41)) + press1 * 0.44) * aa1;

	float line2 = 0.0;
	if (deep_factor > 0.14) {
		vec2 d2 = vec2(p.x * 0.6157 - p.y * 0.7880, p.x * 0.7880 + p.y * 0.6157);
		float n2 = vnoise(vec2(d2.x * 0.92, d2.y * 1.35) + vec2(4.7, 9.2));
		float ph2 = d2.y * 2.60 + (n2 - 0.5) * 0.28;
		float fw2 = clamp(fwidth(ph2), 0.014, 0.55);
		float aa2 = 1.0 - smoothstep(0.24, 0.46, fw2);
		float r2 = abs(fract(ph2) - 0.5) * 2.0;
		float id2 = floor(ph2);
		float press2 = vnoise(vec2(d2.x * 0.72, id2 * 1.91 + 5.3));
		float w2 = mix(0.13, 0.28, smoothstep(0.24, 0.80, press2));
		line2 = (1.0 - smoothstep(max(0.02, w2 - fw2 * 0.60), w2 + 0.10 + fw2 * 0.85, r2))
			* smoothstep(0.24, 0.62, vnoise(vec2(d2.x * 1.55, id2 * 2.27)) + press2 * 0.40) * aa2 * deep_factor;
	}
	return clamp(max(line1, line2 * 0.86), 0.0, 1.0);
}

float sumi_crosshatch(vec3 wp, vec3 wn, float deep_factor, float dist_fade) {
	if (dist_fade <= 0.01) {
		return 0.0;
	}
	// Proper triplanar VALUE blending (not UV coordinate mixing!) so pitched roofs & curved eaves
	// receive uniform, evenly-spaced hand-inked G-Pen strokes from EVERY camera angle!
	vec3 w = pow(max(abs(wn), vec3(0.001)), vec3(4.0));
	w /= max(0.0001, w.x + w.y + w.z);
	float h = 0.0;
	if (w.x > 0.04) h += _planar_hatch_lines(wp.zy, deep_factor) * w.x;
	if (w.y > 0.04) h += _planar_hatch_lines(wp.xz, deep_factor) * w.y;
	if (w.z > 0.04) h += _planar_hatch_lines(wp.xy, deep_factor) * w.z;
	return clamp(h, 0.0, 1.0) * dist_fade;
}

float _planar_benday(vec2 p) {
	vec2 rp = vec2(p.x * 0.70710678 + p.y * 0.70710678, -p.x * 0.70710678 + p.y * 0.70710678) * 3.6;
	float fw = max(0.04, length(fwidth(rp)));
	float aa = 1.0 - smoothstep(0.20, 0.48, fw);
	float d = length(fract(rp) - 0.5);
	return (1.0 - smoothstep(0.18 - fw * 0.5, 0.18 + fw * 0.5, d)) * aa;
}

float benday_dots(vec3 wp, vec3 wn, float dist_fade) {
	if (dist_fade <= 0.01) {
		return 0.0;
	}
	vec3 w = pow(max(abs(wn), vec3(0.001)), vec3(4.0));
	w /= max(0.0001, w.x + w.y + w.z);
	float d = 0.0;
	if (w.x > 0.04) d += _planar_benday(wp.zy) * w.x;
	if (w.y > 0.04) d += _planar_benday(wp.xz) * w.y;
	if (w.z > 0.04) d += _planar_benday(wp.xy) * w.z;
	return clamp(d, 0.0, 1.0) * dist_fade;
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	if (wind_sway) {
		// Gentle Miyazaki valley breeze: clamped height lever so 7m Sakura/Maple crowns glide gracefully without shaking!
		float h = clamp(max(0.0, VERTEX.y - 0.55) * 0.22, 0.0, 1.35);
		float ph = wp.x * 0.18 + wp.z * 0.15;
		float t = TIME * (wind_speed * 0.56);
		float gust = 0.78 + 0.22 * sin(wp.x * 0.06 - t * 0.42);
		float sway = (sin(t + ph) * (wind_amp * 0.52) + cos(t * 1.45 + ph * 1.2) * (wind_amp * 0.16)) * gust;
		VERTEX.x += sway * h;
		VERTEX.z += sway * 0.58 * h;
		wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	}
	if (allow_chop_shake && INSTANCE_CUSTOM.r > 0.001) {
		float ch = max(0.0, VERTEX.y - 0.55);
		float crown_w = clamp(pow(ch * 0.22, 1.20), 0.0, 1.35);
		float amp = clamp(INSTANCE_CUSTOM.r, 0.0, 1.0);
		float sh_ph = INSTANCE_CUSTOM.a;
		vec2 sh_dir = vec2(INSTANCE_CUSTOM.g, INSTANCE_CUSTOM.b);
		vec2 sh_perp = vec2(-sh_dir.y, sh_dir.x);
		// Cohesive low-frequency branch tremor on axe impact (zero leaf-card tearing!)
		float whip = sin(sh_ph) * amp * crown_w * 0.18;
		float leaf_mul = use_alpha_scissor ? 0.65 : 0.45;
		float flutter = sin(sh_ph * 1.85 + VERTEX.x * 0.55 + VERTEX.z * 0.50) * amp * crown_w * 0.055 * leaf_mul;
		VERTEX.x += sh_dir.x * whip + sh_perp.x * flutter;
		VERTEX.z += sh_dir.y * whip + sh_perp.y * flutter;
		VERTEX.y += cos(sh_ph * 1.65 + VERTEX.x * 0.45 + VERTEX.z * 0.45) * amp * crown_w * 0.025 * leaf_mul;
		wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	}
	v_world_pos = wp.xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec4 alb = texture(tex_albedo, UV);
	vec3 orm = texture(tex_orm, UV).rgb;
	vec4 mask = texture(tex_comic_mask, UV);
	vec3 em = texture(tex_emission, UV).rgb * emission_tint * emission_strength;

	vec3 base_col = alb.rgb * albedo_tint.rgb;

	// 0 A.D. team-color alpha masking (alpha=0 -> player color, alpha=1 -> neutral material)
	if (use_player_color && !use_alpha_scissor) {
		// Preserve fabric/armor shading luminance while applying luminous, never-blackened clan dye!
		float tc_mask = 1.0 - alb.a;
		float base_l = clamp(dot(base_col, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
		vec3 lifted_team = clamp(u_player_color.rgb * 1.24 + vec3(0.06), vec3(0.0), vec3(1.0));
		vec3 dyed = lifted_team * (0.48 + base_l * 0.88);
		base_col = mix(base_col, dyed, tc_mask);
	}

	// Foliage alpha-scissor cutout + gentle soft ink leaf rim + warm canopy luminescence
	if (use_alpha_scissor) {
		ALPHA = alb.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
		float edge_ink = 1.0 - smoothstep(alpha_scissor_threshold, alpha_scissor_threshold + 0.18, alb.a);
		base_col = mix(base_col, base_col * 0.55 + vec3(0.05, 0.04, 0.07), edge_ink * 0.32);
		em += canopy_glow_color * canopy_glow_strength * (0.45 + 0.55 * mask.a);
	} else {
		ALPHA = 1.0;
		ALPHA_SCISSOR_THRESHOLD = 0.0;
	}

	// Balanced Ukiyo-e pigment vibrance
	float lum = dot(base_col, vec3(0.299, 0.587, 0.114));
	base_col = max(vec3(0.0), mix(vec3(lum), base_col, pigment_vibrance));

	// Lift extremely dark baked textures gently so dark armor/woodwork details stay readable (never crushed black!)
	float dark_lift = (1.0 - smoothstep(0.02, 0.24, lum)) * 0.078;
	base_col += vec3(dark_lift * 0.94, dark_lift * 0.96, dark_lift * 1.10);

	// Anti-bloom white robe clamp: gently cap diffuse ALBEDO luminance above 0.88 (prevents milky bloom halo!)
	float clamped_lum = dot(base_col, vec3(0.299, 0.587, 0.114));
	if (clamped_lum > 0.88) {
		base_col *= 0.88 / clamped_lum;
		clamped_lum = 0.88;
	}

	// Subtle hand-painted Okami / Ghibli watercolor pigment variation on solid architecture & cloth
	if (!use_alpha_scissor) {
		vec2 paint_uv = triplanar_uv(v_world_pos, v_world_norm);
		float paint_wash = vnoise(paint_uv * 1.85) * 0.60 + vnoise(paint_uv * 4.50 + vec2(5.1, 9.3)) * 0.40;
		base_col *= mix(0.93, 1.07, paint_wash);
	}

	// Distance-faded texture cavity ink + signature Vagabond G-Pen interior creases & Sumi-e grazing ink rim
	float far_blend = smoothstep(36.0, 96.0, v_cam_dist);
	float dark_guard = mix(0.45, 1.0, smoothstep(0.04, 0.22, clamped_lum));
	float ink_total = 0.0;

	float cavity_dist = mix(1.0, 0.48, smoothstep(28.0, 88.0, v_cam_dist));
	// Calibrated boost so baked .tscn prefabs (0.42) & defaults (0.64) both land cleanly at strong woodblock ink
	float eff_cavity = use_alpha_scissor ? clamp(cavity_ink_strength, 0.0, 0.30) : clamp(cavity_ink_strength * 1.52, 0.0, 0.72);
	vec3 tex_n_raw = texture(tex_normal, UV).rgb * 2.0 - 1.0;
	float norm_crease = use_alpha_scissor ? 0.0 : smoothstep(0.32, 0.78, length(tex_n_raw.xy)) * 0.42;
	float ao_crease = (has_orm_map && !use_alpha_scissor) ? (1.0 - smoothstep(0.35, 0.85, orm.r)) * 0.55 : 0.0;
	float combined_cavity = max(1.0 - mask.r, max(norm_crease, ao_crease));
	float ink_crease = combined_cavity * eff_cavity * mask.g * cavity_dist * dark_guard;
	base_col = mix(base_col, vec3(0.018, 0.014, 0.028), clamp(ink_crease, 0.0, 0.64));

	if (!use_alpha_scissor) {
		// 1. Balanced Vagabond G-Pen interior creases (smooth threshold so ribbed roof tiles never shimmer unevenly!)
		float g_pen = smoothstep(0.24, 0.58, length(fwidth(NORMAL)) * 1.40) * mix(0.60, 0.24, far_blend) * dark_guard;

		// 2. Bold Sumi-e calligraphy ink rim along grazing silhouettes (fwidth-stabilized)
		float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float rim_fw = clamp(fwidth(rim), 0.015, 0.16);
		float ink_rim = smoothstep(0.57 - rim_fw * 0.5, 0.82 + rim_fw * 0.7, rim)
			* (1.0 - smoothstep(0.10, 0.16, rim_fw) * 0.40) * 0.90 * dark_guard;

		ink_total = clamp(max(g_pen, ink_rim), 0.0, 0.90);
		base_col = mix(base_col, vec3(0.018, 0.014, 0.028), ink_total);
	}

	// Crimson Demon Copy visual overlay
	if (crimson_demon_copy) {
		float c_lum = dot(base_col, vec3(0.299, 0.587, 0.114));
		base_col = mix(base_col * vec3(0.50, 0.16, 0.20), crimson_copy_color * (0.42 + c_lum * 1.10), 0.68);
		em += crimson_copy_color * (0.55 + 0.25 * sin(TIME * 4.8 + v_world_pos.y * 2.5));
	}

	// Extended crisp normal depth across standard & far RTS zoom (48m..125m) so roofs & timber stay rich and tactile!
	float norm_dist = mix(1.0, 0.52, smoothstep(48.0, 125.0, v_cam_dist));

	ALBEDO = mix(base_col, vec3(1.0, 0.96, 0.88), hit_flash);
	NORMAL_MAP = texture(tex_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale * norm_dist;

	if (has_orm_map) {
		AO = mix(0.45, 1.0, orm.r);
		ROUGHNESS = mix(clamp(orm.g, 0.12, 0.98), 0.98, ink_total);
		METALLIC = mix(orm.b, 0.0, ink_total);
	} else {
		AO = 1.0;
		ROUGHNESS = mix(roughness_default, 0.98, ink_total);
		METALLIC = mix(metallic_default, 0.0, ink_total);
	}

	EMISSION = em + vec3(1.0, 0.85, 0.60) * (hit_flash * 1.45);
}

void light() {
	// CRITICAL Forward+ guard: OmniLight3D / SpotLight3D lanterns must contribute EXACT 0.0 outside omni_range!
	// Without LIGHT_IS_DIRECTIONAL branching, non-zero shadow_col lights up square Forward+ cluster tiles!
	if (!LIGHT_IS_DIRECTIONAL) {
		float att = ATTENUATION * smoothstep(0.0, 0.06, ATTENUATION);
		if (att > 0.0001) {
			float ndotl_o = max(dot(NORMAL, LIGHT), 0.0);
			float cel_o = mix(0.28, 1.05, smoothstep(0.06, 0.48, ndotl_o));
			DIFFUSE_LIGHT += ALBEDO * cel_o * att * LIGHT_COLOR / PI;
			if (!use_alpha_scissor && canopy_glow_strength <= 0.01 && ROUGHNESS < 0.68) {
				vec3 hv_o = normalize(LIGHT + VIEW);
				float glossy_o = 1.0 - smoothstep(0.42, 0.66, ROUGHNESS);
				float spec_o = pow(max(dot(NORMAL, hv_o), 0.0), mix(24.0, 96.0, 1.0 - ROUGHNESS));
				SPECULAR_LIGHT += LIGHT_COLOR * mix(vec3(1.0), ALBEDO, METALLIC) * smoothstep(0.46, 0.58, spec_o) * glossy_o * 0.35 * att;
			}
		}
	} else {
		vec4 mask = texture(tex_comic_mask, UV);
		float ndotl = dot(NORMAL, LIGHT);
		float cam_dist = v_cam_dist;
		// Close-up (6-48m) shows crisp hand-inked hatch & Ben-Day dots; far (52-88m) clears smoothly to graphic cel!
		float detail_fade = 1.0 - smoothstep(34.0, 84.0, cam_dist);

		vec2 b_uv = triplanar_uv(v_world_pos, v_world_norm);
		float brush_field = vnoise(vec2(b_uv.x * 1.2, b_uv.y * 2.8));
		float brush = (brush_field - 0.5) * brush_wobble * (0.45 + 0.55 * detail_fade);
		float lvl = ndotl * ATTENUATION + brush;

		// Vivid 3-band Miyazaki / Vagabond graphic cel ramp with luminous Ghibli cobalt-indigo shadows
		float band_mid = smoothstep(0.08 - cel_softness, 0.08 + cel_softness, lvl);
		float band_hi = smoothstep(0.52 - cel_softness, 0.52 + cel_softness, lvl);
		float deep_shadow = 1.0 - smoothstep(-0.30, 0.08, lvl);

		// Watercolor pigment pooling along shadow-to-light brush terminator
		float pigment_edge = band_mid * (1.0 - smoothstep(0.12, 0.38, lvl));
		vec3 shadow_col = mix(shadow_tint_color * 1.18, shadow_tint_color * 0.88, deep_shadow * 0.55);
		vec3 mid_col = mix(vec3(1.04, 1.02, 0.98), vec3(0.96, 0.94, 1.06), pigment_edge * 0.32);
		vec3 lit_band = mix(shadow_col, mid_col, band_mid);
		lit_band = mix(lit_band, vec3(1.14, 1.10, 0.96), band_hi);

		// Delicate world-space hand-inked G-Pen crosshatch anchored strictly ON 3D models (subtle, never overbearing!)
		float shadow_zone = 1.0 - band_mid;
		float hatch_w = mask.b;
		float eff_hatch = use_alpha_scissor
			? clamp(hatch_strength * 0.65, 0.0, 0.14)
			: clamp(hatch_strength * 1.35, 0.0, 0.34);
		float eff_dots = use_alpha_scissor ? 0.0 : clamp(halftone_strength * 0.85, 0.0, 0.14);
		float hatch = sumi_crosshatch(v_world_pos, v_world_norm, deep_shadow, detail_fade) * eff_hatch * shadow_zone * hatch_w;
		float dots = benday_dots(v_world_pos, v_world_norm, detail_fade) * eff_dots * (shadow_zone * (0.35 + 0.65 * deep_shadow)) * hatch_w;
		float hatch_ink = clamp(hatch + dots * 0.38, 0.0, 0.38);
		lit_band = mix(lit_band, vec3(0.055, 0.048, 0.105), hatch_ink);

		// Subsurface Scattering / Backlit translucency
		float sss_factor = pow(clamp(dot(VIEW, -LIGHT + NORMAL * 0.45), 0.0, 1.0), 2.5) * sss_strength * mask.a;
		vec3 sss_contrib = sss_color * sss_factor * (0.35 + 0.65 * ATTENUATION);

		// Strong radiant Miyazaki golden sunlit rim highlight tucked cleanly inside the black calligraphy ink rim
		float rim_v = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float ink_rim_guard = use_alpha_scissor ? 0.0 : smoothstep(0.62, 0.85, rim_v);
		float rim_mask = smoothstep(0.36, 0.64, rim_v) * (1.0 - ink_rim_guard)
			* smoothstep(-0.12, 0.36, ndotl * ATTENUATION + 0.26) * max(0.28, v_world_norm.y);
		vec3 rim = rim_light_color * rim_mask * rim_strength;

		DIFFUSE_LIGHT += (ALBEDO * lit_band + sss_contrib + rim) * LIGHT_COLOR / PI;

		// Stylized comic specular highlight STRICTLY for true metallic blades/gold trim & glossy lacquered armor
		// Softened & gated so matte clay roof tiles and angled timber NEVER produce patchy white specular streaks!
		if (!use_alpha_scissor && canopy_glow_strength <= 0.01 && (METALLIC > 0.22 || ROUGHNESS < 0.44)) {
			vec3 half_vec = normalize(LIGHT + VIEW);
			float glossy_mask = max(smoothstep(0.20, 0.45, METALLIC), 1.0 - smoothstep(0.22, 0.44, ROUGHNESS));
			float spec_pow = mix(20.0, 72.0, 1.0 - ROUGHNESS);
			float spec = pow(max(dot(NORMAL, half_vec), 0.0), spec_pow);
			float spec_step = smoothstep(0.42, 0.74, spec) * glossy_mask * (1.0 - ink_rim_guard) * ATTENUATION;
			vec3 spec_tint = mix(vec3(1.0, 0.97, 0.90), ALBEDO, METALLIC);
			SPECULAR_LIGHT += LIGHT_COLOR * spec_tint * spec_step * (0.28 + METALLIC * 0.44);
		}
	}
}
