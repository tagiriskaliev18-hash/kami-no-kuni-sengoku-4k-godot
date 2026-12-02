shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_toon;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — AAA Okami / Ukiyo-e Comic Master Shader
// Target: Godot 4.7.2 Forward+ (Vulkan / D3D12) @ 3840x2160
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
uniform float roughness_default : hint_range(0.0, 1.0) = 0.76;
uniform float metallic_default : hint_range(0.0, 1.0) = 0.06;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform vec3 emission_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float emission_strength : hint_range(0.0, 12.0) = 2.0;

group_uniforms clan_and_status;
uniform bool use_player_color = false;
uniform vec4 u_player_color : source_color = vec4(0.141, 0.345, 0.659, 1.0); // Default #2458a8
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform bool crimson_demon_copy = false;
uniform vec3 crimson_copy_color : source_color = vec3(0.82, 0.09, 0.14);

group_uniforms foliage;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.4;
uniform vec3 canopy_glow_color : source_color = vec3(1.0, 0.74, 0.82);
uniform float canopy_glow_strength : hint_range(0.0, 1.5) = 0.0;
uniform bool wind_sway = false;
uniform float wind_amp : hint_range(0.0, 0.35) = 0.06;
uniform float wind_speed : hint_range(0.1, 6.0) = 2.0;

group_uniforms comic_shading;
uniform vec3 shadow_tint_color : source_color = vec3(0.14, 0.12, 0.28); // Royal indigo-amethyst shadow
uniform vec3 rim_light_color : source_color = vec3(1.0, 0.88, 0.58);   // Warm sunlit gold rim
uniform vec3 sss_color : source_color = vec3(1.0, 0.72, 0.82);         // Translucent sakura/wing glow
uniform float cel_softness : hint_range(0.005, 0.15) = 0.032;
uniform float brush_wobble : hint_range(0.0, 0.25) = 0.11;
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.42;
uniform float halftone_strength : hint_range(0.0, 1.0) = 0.28;
uniform float cavity_ink_strength : hint_range(0.0, 1.0) = 0.75;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.65;
uniform float sss_strength : hint_range(0.0, 2.0) = 0.0;
uniform float pigment_vibrance : hint_range(0.8, 1.6) = 1.22;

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

// Triplanar Sumi-e crosshatch along 38 deg (primary) and -52 deg (deep shadow cross)
float sumi_crosshatch(vec3 wp, vec3 wn, float deep_factor, float dist_fade) {
	if (dist_fade <= 0.01) {
		return 0.0;
	}
	vec2 p = triplanar_uv(wp, wn);

	// 38 degree primary fude strokes (cos 38 = 0.7880, sin 38 = 0.6157)
	vec2 d1 = vec2(p.x * 0.7880 + p.y * 0.6157, -p.x * 0.6157 + p.y * 0.7880);
	float n1 = vnoise(d1 * 1.35);
	float r1 = abs(fract(d1.y * 2.6 + (n1 - 0.5) * 0.42) - 0.5) * 2.0;
	float fw1 = clamp(fwidth(d1.y * 2.6), 0.01, 0.45);
	float aa1 = 1.0 - smoothstep(0.24, 0.44, fw1);
	float line1 = (1.0 - smoothstep(0.12, 0.36 + fw1 * 0.5, r1))
		* smoothstep(0.24, 0.78, vnoise(vec2(d1.x * 1.6, d1.y * 6.8)) + 0.22) * aa1;

	// -52 degree cross strokes in deeper shadow troughs (cos -52 = 0.6157, sin -52 = -0.7880)
	float line2 = 0.0;
	if (deep_factor > 0.05) {
		vec2 d2 = vec2(p.x * 0.6157 - p.y * 0.7880, p.x * 0.7880 + p.y * 0.6157);
		float n2 = vnoise(d2 * 1.45 + vec2(4.7, 9.2));
		float r2 = abs(fract(d2.y * 2.4 + (n2 - 0.5) * 0.38) - 0.5) * 2.0;
		float fw2 = clamp(fwidth(d2.y * 2.4), 0.01, 0.45);
		float aa2 = 1.0 - smoothstep(0.24, 0.44, fw2);
		line2 = (1.0 - smoothstep(0.11, 0.34 + fw2 * 0.5, r2))
			* smoothstep(0.28, 0.80, vnoise(vec2(d2.x * 1.8, d2.y * 6.4)) + 0.18) * aa2 * deep_factor;
	}

	return clamp(max(line1, line2 * 0.85), 0.0, 1.0) * dist_fade;
}

// Anti-aliased 45-degree comic Ben-Day halftone dots (moiré-free at 4K)
float benday_dots(vec3 wp, vec3 wn, float dist_fade) {
	if (dist_fade <= 0.01) {
		return 0.0;
	}
	vec2 p = triplanar_uv(wp, wn);
	vec2 rp = vec2(p.x * 0.70710678 + p.y * 0.70710678, -p.x * 0.70710678 + p.y * 0.70710678) * 4.2;
	float fw = max(0.04, length(fwidth(rp)));
	float aa = 1.0 - smoothstep(0.22, 0.52, fw);
	float d = length(fract(rp) - 0.5);
	return (1.0 - smoothstep(0.21 - fw * 0.5, 0.21 + fw * 0.5, d)) * aa * dist_fade;
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	if (wind_sway) {
		float h = max(0.0, VERTEX.y - 0.35);
		float ph = wp.x * 0.45 + wp.z * 0.35;
		float t = TIME * wind_speed;
		float sway = sin(t + ph) * wind_amp + cos(t * 1.7 + ph * 1.6) * (wind_amp * 0.35);
		VERTEX.x += sway * h;
		VERTEX.z += sway * 0.6 * h;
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
		base_col *= mix(u_player_color.rgb, vec3(1.0), alb.a);
	}

	// Foliage alpha-scissor cutout + hand-inked sumi-e leaf contour edge + canopy luminescence
	if (use_alpha_scissor) {
		ALPHA = alb.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
		float edge_ink = 1.0 - smoothstep(alpha_scissor_threshold, alpha_scissor_threshold + 0.22, alb.a);
		base_col = mix(base_col, vec3(0.055, 0.035, 0.085), edge_ink * 0.55);
		em += canopy_glow_color * canopy_glow_strength * (0.45 + 0.55 * mask.a);
	} else {
		ALPHA = 1.0;
		ALPHA_SCISSOR_THRESHOLD = 0.0;
	}

	// Ukiyo-e pigment vibrance boost (prevents washed-out sRGB look under AgX)
	float lum = dot(base_col, vec3(0.299, 0.587, 0.114));
	base_col = max(vec3(0.0), mix(vec3(lum), base_col, pigment_vibrance));

	// Baked Curvature/Cavity interior sumi-e ink creases
	float ink_crease = (1.0 - mask.r) * cavity_ink_strength * mask.g;
	base_col = mix(base_col, base_col * 0.16 + vec3(0.015, 0.010, 0.025), clamp(ink_crease, 0.0, 0.86));

	// Crimson Demon Copy visual overlay (Onijutsu / Akuryo cursed apparition)
	if (crimson_demon_copy) {
		float c_lum = dot(base_col, vec3(0.299, 0.587, 0.114));
		base_col = mix(base_col * vec3(0.45, 0.12, 0.16), crimson_copy_color * (0.35 + c_lum * 1.15), 0.72);
		em += crimson_copy_color * (0.55 + 0.25 * sin(TIME * 4.8 + v_world_pos.y * 2.5));
	}

	ALBEDO = mix(base_col, vec3(1.0, 0.96, 0.88), hit_flash);
	NORMAL_MAP = texture(tex_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;

	if (has_orm_map) {
		AO = orm.r;
		ROUGHNESS = clamp(orm.g, 0.06, 1.0);
		METALLIC = orm.b;
	} else {
		AO = 1.0;
		ROUGHNESS = roughness_default;
		METALLIC = metallic_default;
	}

	EMISSION = em + vec3(1.0, 0.85, 0.60) * (hit_flash * 1.45);
}

void light() {
	vec4 mask = texture(tex_comic_mask, UV);
	float ndotl = dot(NORMAL, LIGHT);
	float cam_dist = v_cam_dist;
	float detail_fade = 1.0 - smoothstep(35.0, 115.0, cam_dist);

	// Triplanar fude brush-fiber distortion breaks straight cel terminators
	vec2 b_uv = triplanar_uv(v_world_pos, v_world_norm);
	float brush = (vnoise(vec2(b_uv.x * 1.2, b_uv.y * 2.8)) - 0.5) * brush_wobble;
	float lvl = ndotl * ATTENUATION + brush;

	// 4-band artistic Ukiyo-e cel ramp:
	// Deep Ink Shadow -> Cool Indigo Mid-Shadow -> Rich Pigment Lit -> Warm Sunlit Highlight
	float b1 = smoothstep(-0.18 - cel_softness, -0.18 + cel_softness, lvl);
	float b2 = smoothstep(0.18 - cel_softness, 0.18 + cel_softness, lvl);
	float b3 = smoothstep(0.62 - cel_softness, 0.62 + cel_softness, lvl);

	vec3 shadow_col = mix(shadow_tint_color * 0.45, shadow_tint_color * 0.85, b1);
	vec3 lit_band = mix(shadow_col, vec3(1.04), b2);
	lit_band = mix(lit_band, vec3(1.26, 1.23, 1.16), b3);

	// Sumi-e crosshatch (38 deg & -52 deg) + anti-aliased 45 deg Ben-Day halftone in shadow bands
	float shadow_zone = 1.0 - b2;
	float deep_shadow = 1.0 - b1;
	float hatch_w = mask.b;
	float hatch = sumi_crosshatch(v_world_pos, v_world_norm, deep_shadow, detail_fade) * hatch_strength * shadow_zone * hatch_w;
	float dots = benday_dots(v_world_pos, v_world_norm, detail_fade) * halftone_strength * (b1 * (1.0 - b2)) * hatch_w;
	lit_band *= (1.0 - clamp(hatch + dots * 0.55, 0.0, 0.68));

	// Subsurface Scattering / Backlit translucency (sakura petals, dragon wings, paper lanterns)
	float sss_factor = pow(clamp(dot(VIEW, -LIGHT + NORMAL * 0.45), 0.0, 1.0), 2.5) * sss_strength * mask.a;
	vec3 sss_contrib = sss_color * sss_factor * (0.35 + 0.65 * ATTENUATION);

	// Crisp stylized golden rim highlight on sunlit edges
	float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.6);
	float rim_mask = smoothstep(0.45, 0.75, fresnel) * smoothstep(0.0, 0.35, ndotl * ATTENUATION + 0.25);
	vec3 rim = rim_light_color * rim_mask * rim_strength;

	DIFFUSE_LIGHT += (ALBEDO * lit_band + sss_contrib + rim) * LIGHT_COLOR / PI;

	// Stylized stepped specular highlight for katana steel & lacquered o-yoroi armor
	vec3 half_vec = normalize(LIGHT + VIEW);
	float spec_pow = mix(16.0, 96.0, 1.0 - ROUGHNESS);
	float spec = pow(max(dot(NORMAL, half_vec), 0.0), spec_pow);
	float spec_step = smoothstep(0.45, 0.52, spec) * (1.0 - ROUGHNESS) * ATTENUATION;
	vec3 spec_tint = mix(vec3(1.0), ALBEDO, METALLIC);
	SPECULAR_LIGHT += LIGHT_COLOR * spec_tint * spec_step * (0.55 + METALLIC * 0.45);
}
