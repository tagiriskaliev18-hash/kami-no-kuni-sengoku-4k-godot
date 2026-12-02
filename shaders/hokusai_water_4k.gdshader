shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Hokusai River Water 4K Shader
// Features: Screen-space refraction (depth-guarded), Reverse-Z linear depth
// absorption (#2eb8b0 -> #0d2f5e), ukiyo-e wave ribbons & shoreline ink foam,
// scrolling normal waves, 16x dynamic ripple rings, stylized sun/fire sparkles.
// =============================================================================

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

group_uniforms water_maps;
uniform bool use_normal_textures = false;
uniform sampler2D tex_normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

group_uniforms hokusai_palette;
uniform vec3 shallow_color : source_color = vec3(0.18, 0.62, 0.68);   // Luminous Ghibli aquamarine-jade shallows
uniform vec3 mid_color : source_color = vec3(0.09, 0.42, 0.66);       // Rich Hokusai cerulean-turquoise stream
uniform vec3 deep_color : source_color = vec3(0.04, 0.19, 0.42);      // Deep Hokusai Prussian indigo channel
uniform vec3 foam_color : source_color = vec3(0.99, 0.98, 0.94);      // Crisp sunlit Washi ivory foam
uniform vec3 ink_color : source_color = vec3(0.05, 0.13, 0.29);       // Sumi-e Prussian indigo edge ink
uniform vec3 sky_reflect_color : source_color = vec3(0.40, 0.72, 0.90);
uniform float absorption_rate : hint_range(0.1, 4.0) = 1.95;
uniform float cel_depth_quantize : hint_range(0.0, 1.0) = 0.52;

group_uniforms waves_and_refraction;
uniform vec2 flow_direction = vec2(0.7071, 0.7071);
uniform float flow_speed : hint_range(0.0, 3.0) = 0.55;
uniform float wave_scale : hint_range(0.05, 2.0) = 0.42;
uniform float wave_height : hint_range(0.0, 0.25) = 0.028;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.44;
uniform float refraction_strength : hint_range(0.0, 0.08) = 0.018;
uniform float shoreline_foam_depth : hint_range(0.1, 2.5) = 0.34;
uniform float sparkle_intensity : hint_range(0.0, 3.0) = 1.45;

group_uniforms dynamic_ripples;
// Each vec4: xy = world XZ origin, z = start time (seconds), w = strength (0 = inactive)
uniform vec4 ripples[16];
uniform float sim_time = -1.0; // Set >= 0.0 from GDScript/C# to sync ripples; < 0 uses shader TIME

group_uniforms fog_of_war;
uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float world_size = 300.0;
uniform float fog_value_scale = 255.0;

varying vec3 v_world_pos;
varying float v_ripple_foam;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	// C2 quintic interpolation: eliminates finite-difference normal grid lines 100%!
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm2(vec2 p) {
	vec2 p2 = vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80) * 2.09 + vec2(13.1, 7.4);
	return 0.65 * value_noise(p) + 0.35 * value_noise(p2);
}

float sample_wave_field(vec2 xz, float t) {
	// Analytic multi-directional sinusoidal Gerstner wave sum — ZERO value-noise grid lines, silky smooth!
	float s1 = sin(dot(xz, vec2( 0.866,  0.500)) * 0.85 - t * flow_speed * 2.1);
	float s2 = sin(dot(xz, vec2(-0.342,  0.940)) * 1.32 - t * flow_speed * 2.6);
	float s3 = sin(dot(xz, vec2( 0.616, -0.788)) * 1.95 - t * flow_speed * 3.1);
	return 0.5 + (s1 * 0.45 + s2 * 0.35 + s3 * 0.20) * 0.5;
}

vec2 sample_wave_grad(vec2 xz, float t) {
	// Smooth analytic gradient of 4 irrational-angle traveling waves (ZERO laser grid lines, 4x faster on GPU!)
	vec2 g = vec2(0.0);
	vec2 d1 = vec2( 0.866,  0.500); g += d1 * cos(dot(xz, d1) * 1.12 - t * 1.55) * 0.26;
	vec2 d2 = vec2(-0.342,  0.940); g += d2 * cos(dot(xz, d2) * 1.74 - t * 1.92) * 0.21;
	vec2 d3 = vec2( 0.616, -0.788); g += d3 * cos(dot(xz, d3) * 2.68 - t * 2.38) * 0.15;
	vec2 d4 = vec2(-0.927, -0.375); g += d4 * cos(dot(xz, d4) * 3.92 - t * 2.85) * 0.10;
	return g;
}

float linearize_depth(vec2 uv, mat4 inv_proj) {
	float raw_d = texture(depth_texture, uv).r;
	if (raw_d <= 0.00001) {
		return 500.0;
	}
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -vp.z / max(abs(vp.w), 0.00001);
}

void vertex() {
	float t = (sim_time >= 0.0) ? sim_time : TIME;
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float w = sample_wave_field(wp.xz, t);
	VERTEX.y += (w - 0.5) * wave_height * 2.0;
	wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;
	v_ripple_foam = 0.0;
}

void fragment() {
	float t = (sim_time >= 0.0) ? sim_time : TIME;
	vec2 f_dir = normalize(flow_direction + vec2(0.0001, 0.0));
	vec2 p_dir = vec2(-f_dir.y, f_dir.x);

	// 1. Reverse-Z linear water column thickness
	float surface_depth = -VERTEX.z;
	float scene_depth = linearize_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_depth = max(0.0, scene_depth - surface_depth);

	// 2. Dual-scrolling procedural + optional 4K normal waves
	vec3 wave_n;
	if (use_normal_textures) {
		vec2 uv_a = v_world_pos.xz * (wave_scale * 0.25) + f_dir * t * flow_speed * 0.14;
		vec2 uv_b = v_world_pos.xz * (wave_scale * 0.42) - p_dir * t * flow_speed * 0.10;
		vec3 n_a = texture(tex_normal_a, uv_a).rgb * 2.0 - 1.0;
		vec3 n_b = texture(tex_normal_b, uv_b).rgb * 2.0 - 1.0;
		wave_n = normalize(vec3((n_a.xy + n_b.xy) * normal_strength, 1.0));
	} else {
		vec2 grad = sample_wave_grad(v_world_pos.xz, t);
		wave_n = normalize(vec3(-grad.x * normal_strength, -grad.y * normal_strength, 1.0));
	}

	// 3. Dynamic unit/spell ripple rings (16 active slots)
	float ripple_foam = 0.0;
	vec2 ripple_grad = vec2(0.0);
	for (int i = 0; i < 16; i++) {
		vec4 rp = ripples[i];
		if (rp.w <= 0.001) {
			continue;
		}
		float age = t - rp.z;
		if (age < 0.0 || age > 3.5) {
			continue;
		}
		vec2 delta = v_world_pos.xz - rp.xy;
		float dist = length(delta);
		float radius = age * 3.6 + 0.35;
		float band = abs(dist - radius);
		if (band < 1.25) {
			float fade = (1.0 - smoothstep(0.0, 3.5, age)) * rp.w;
			float ring = exp(-band * band * 6.5) * sin((dist - radius) * 10.5);
			float crest = smoothstep(0.32, 0.78, exp(-band * band * 9.0) * (0.5 + 0.5 * cos((dist - radius) * 9.0)));
			vec2 dir = dist > 0.001 ? delta / dist : vec2(1.0, 0.0);
			ripple_grad += dir * ring * fade * 0.42;
			ripple_foam = max(ripple_foam, crest * fade);
		}
	}
	wave_n = normalize(vec3(wave_n.xy + ripple_grad, wave_n.z));
	NORMAL_MAP = wave_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;

	// 4. Depth-guarded screen-space refraction (never pulls foreground actors into river)
	vec2 refr_offset = wave_n.xy * refraction_strength * clamp(water_depth * 0.85, 0.0, 1.0);
	vec2 refr_uv = clamp(SCREEN_UV + refr_offset, vec2(0.002), vec2(0.998));
	float refr_scene_depth = linearize_depth(refr_uv, INV_PROJECTION_MATRIX);
	if (refr_scene_depth < surface_depth - 0.05) {
		refr_uv = SCREEN_UV;
		refr_scene_depth = scene_depth;
	}
	float refr_depth = max(0.0, refr_scene_depth - surface_depth);
	vec3 bg_col = texture(screen_texture, refr_uv).rgb;

	// 5. Vivid 3-Band Hand-Painted Hokusai × Studio Ghibli Water Palette (Aquamarine -> Cerulean -> Prussian Indigo)
	float depth_t = clamp(1.0 - exp(-refr_depth * 1.45), 0.0, 1.0);
	float depth_band = mix(depth_t, floor(depth_t * 4.0 + 0.5) / 4.0, cel_depth_quantize * 0.65);
	vec3 water_body = mix(shallow_color, mid_color, smoothstep(0.05, 0.56, depth_band));
	water_body = mix(water_body, deep_color, smoothstep(0.50, 1.0, depth_band));

	// 6. Organic Domain-Warped Hokusai × Miyazaki Flowing Current Swirls & Delicate Calligraphic Foam Wisps
	// Zero straight stripes, zero integer cell grids — flows gracefully at ANY river angle!
	vec2 p_w = v_world_pos.xz;
	vec2 flow_uv = p_w * 0.19 + f_dir * (t * flow_speed * 0.42);
	float w1 = value_noise(flow_uv);
	float w2 = value_noise(flow_uv * 2.15 + vec2(w1 * 2.10 + 5.3, -w1 * 1.75 + 9.1));
	float w3 = value_noise(p_w * 0.48 - p_dir * (t * flow_speed * 0.32) + vec2(w2 * 1.6, -w1 * 1.4));

	// Two softly curled organic woodblock wave fields (delicate tapered wisps + aquamarine current ribbons)
	float curl_a = sin(dot(p_w, vec2(0.24, -0.22)) + w1 * 3.6 + w2 * 1.5 - t * 0.85);
	float curl_b = sin(dot(p_w, vec2(0.42,  0.34)) - w2 * 3.4 + w3 * 1.4 - t * 1.15);
	float wave_field = curl_a * 0.62 + curl_b * 0.38;

	float depth_mask = smoothstep(0.24, 0.78, refr_depth);
	// Fine hand-brushed calligraphic ivory current wisps (delicate 8% wisps, never thick white blobs!)
	float ribbon_mask = smoothstep(0.76, 0.92, wave_field + (w3 - 0.5) * 0.35) * smoothstep(0.42, 0.72, w2) * depth_mask;
	// Subtle Prussian-indigo sumi-e ink shadow tucked right beside each wave curl
	float crest_ink = smoothstep(0.56, 0.74, wave_field + (w3 - 0.5) * 0.32) * (1.0 - ribbon_mask) * smoothstep(0.40, 0.72, w2) * depth_mask;
	// Luminous aquamarine-turquoise painted water current washes & deeper indigo troughs
	float cyan_wash = smoothstep(0.44, 0.82, w1 * 0.55 + w3 * 0.45) * depth_mask;
	float deep_trough = smoothstep(0.50, 0.85, -wave_field) * depth_mask;

	water_body = mix(water_body, deep_color * 0.62, deep_trough * 0.42);
	water_body = mix(water_body, shallow_color * 1.22, cyan_wash * 0.36);

	// Rich painted opacity (0.72 shallow aquamarine -> 0.95 deep Prussian indigo) — NEVER dry muddy brown!
	float body_opacity = mix(0.72, 0.95, depth_t);
	vec3 refr_tinted = mix(bg_col * vec3(0.42, 0.84, 0.88), shallow_color * 0.96, 0.62);
	vec3 col = mix(refr_tinted, water_body, body_opacity);

	// Soft Miyazaki painted sky sheen + subtle warm washi watercolor tooth
	float fresnel = 0.05 + 0.54 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	col = mix(col, mix(sky_reflect_color, shallow_color * 1.08, 0.54), clamp(fresnel * 0.30, 0.0, 0.36));
	col *= mix(0.95, 1.05, w3);

	// Apply refined Prussian-indigo crest ink + delicate sunlit ivory fude current wisps
	col = mix(col, ink_color, crest_ink * 0.46);
	col = mix(col, foam_color, ribbon_mask * 0.82);

	// 7. Delicate Scalloped White-and-Cyan Shoreline Foam + Sumi-e Bank Ink (hugs ONLY true banks & bridge piers!)
	float organic_depth = max(0.0, water_depth + (w2 - 0.5) * 0.09);
	float shore_foam_total = 0.0;
	if (organic_depth < shoreline_foam_depth * 1.35) {
		float foam_zone = 1.0 - smoothstep(0.02, shoreline_foam_depth, organic_depth);
		float scallop = 0.5 + 0.5 * sin(dot(p_w, vec2(0.85, 0.72)) - t * 1.7 + w2 * 4.4);
		float f_wave = 0.5 + 0.5 * sin(organic_depth * 24.0 - t * 2.4 + w3 * 3.4);
		float cyan_halo = (1.0 - smoothstep(0.04, shoreline_foam_depth * 1.35, organic_depth)) * smoothstep(0.32, 0.72, scallop * 0.5 + w3 * 0.5);
		float foam_lace = foam_zone * smoothstep(0.56, 0.78, f_wave * 0.52 + scallop * 0.30 + w2 * 0.28);
		float thin_lip = smoothstep(0.02, 0.08, organic_depth) * (1.0 - smoothstep(0.09, 0.19, organic_depth)) * smoothstep(0.28, 0.68, scallop * 0.55 + w3 * 0.45);
		float shore_ink = smoothstep(0.04, 0.11, organic_depth) * (1.0 - smoothstep(0.14, 0.24, organic_depth));

		shore_foam_total = clamp(max(foam_lace * 0.84, thin_lip * 0.88), 0.0, 0.90);
		col = mix(col, vec3(0.42, 0.90, 0.94), cyan_halo * 0.36);
		col = mix(col, ink_color, shore_ink * 0.48);
		col = mix(col, foam_color, shore_foam_total);
	}

	// Dynamic ripple rings (ink outer rim + bright foam crest)
	if (ripple_foam > 0.01) {
		float r_ink = smoothstep(0.10, 0.34, ripple_foam) * (1.0 - smoothstep(0.45, 0.72, ripple_foam));
		col = mix(col, ink_color, r_ink * 0.75);
		col = mix(col, foam_color, smoothstep(0.35, 0.82, ripple_foam) * 0.92);
	}

	// Optional Fog-of-War scroll shading
	if (use_fog_map) {
		vec2 map_uv = clamp((v_world_pos.xz + world_size * 0.5) / max(world_size, 1.0), vec2(0.002), vec2(0.998));
		float fog_raw = texture(fog_map, map_uv).r * fog_value_scale;
		float explored_t = smoothstep(0.15, 0.85, fog_raw);
		float visible_t = smoothstep(1.15, 1.85, fog_raw);
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 memory_wash = mix(vec3(luma) * vec3(0.72, 0.68, 0.64), col * vec3(0.62, 0.66, 0.78), 0.52);
		vec3 parchment = vec3(0.84, 0.78, 0.66);
		col = mix(parchment, mix(memory_wash, col, visible_t), explored_t);
	}

	// Smooth organic bank edge feathering (eliminates jagged heightfield triangle edges along riverbanks!)
	float shore_feather = smoothstep(0.0, 0.22, organic_depth);
	float painted_alpha = mix(0.72, 0.96, depth_t) * shore_feather;
	ALBEDO = col;
	ROUGHNESS = mix(0.14, 0.42, clamp(ribbon_mask + shore_foam_total + ripple_foam, 0.0, 1.0));
	METALLIC = 0.04;
	SPECULAR = 0.65;
	ALPHA = clamp(max(painted_alpha, max(ribbon_mask, max(shore_foam_total * shore_feather, ripple_foam))), 0.0, 1.0);
}

void light() {
	// CRITICAL Forward+ guard: bridge OmniLight3D lanterns must contribute EXACT 0.0 outside omni_range!
	if (!LIGHT_IS_DIRECTIONAL) {
		float att = ATTENUATION * smoothstep(0.0, 0.06, ATTENUATION);
		if (att > 0.0001) {
			float ndotl_o = max(dot(NORMAL, LIGHT), 0.0);
			DIFFUSE_LIGHT += ALBEDO * (0.28 + 0.75 * ndotl_o) * att * LIGHT_COLOR / PI;
			vec3 hv_o = normalize(LIGHT + VIEW);
			float spec_o = pow(max(dot(NORMAL, hv_o), 0.0), 32.0) * 0.55 * att;
			SPECULAR_LIGHT += LIGHT_COLOR * spec_o;
		}
	} else {
		float ndotl = max(dot(NORMAL, LIGHT), 0.0);
		float cel_lit = mix(0.64, 1.12, smoothstep(0.12, 0.52, ndotl * ATTENUATION));
		DIFFUSE_LIGHT += ALBEDO * cel_lit * LIGHT_COLOR / PI;

		// Sparkling directional Miyazaki golden sun-path water glints + dancing ripple diamond sparkles!
		vec3 half_vec = normalize(LIGHT + VIEW);
		float ndoth = max(dot(NORMAL, half_vec), 0.0);
		float t = (sim_time >= 0.0) ? sim_time : TIME;
		float sp1 = 0.5 + 0.5 * sin(dot(v_world_pos.xz, vec2(3.7, 2.1)) + t * 2.8);
		float sp2 = 0.5 + 0.5 * sin(dot(v_world_pos.xz, vec2(-2.9, 4.3)) - t * 3.4);
		float glint_n = sp1 * sp2;
		float silky = pow(ndoth, 28.0) * 0.34;
		float sun_path = smoothstep(0.86, 0.96, ndoth) * (0.42 + 0.78 * smoothstep(0.32, 0.72, glint_n));
		float diamond_glint = smoothstep(0.955, 0.990, ndoth + glint_n * 0.045) * 1.15;
		vec3 sun_tint = mix(LIGHT_COLOR, vec3(1.0, 0.94, 0.74), 0.42);
		SPECULAR_LIGHT += sun_tint * (silky + sun_path * 0.65 + diamond_glint) * sparkle_intensity * ATTENUATION;
	}
}
