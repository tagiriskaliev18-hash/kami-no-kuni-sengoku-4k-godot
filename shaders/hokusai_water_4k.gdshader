shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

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
uniform vec3 shallow_color : source_color = vec3(0.12, 0.69, 0.74);   // Vivid painterly Miyazaki cerulean-turquoise
uniform vec3 deep_color : source_color = vec3(0.05, 0.27, 0.56);      // Luminous Hokusai Prussian cerulean-indigo
uniform vec3 foam_color : source_color = vec3(0.99, 0.97, 0.92);      // Crisp sunlit Washi cream foam
uniform vec3 ink_color : source_color = vec3(0.07, 0.16, 0.34);       // Prussian indigo crest ink (never black!)
uniform vec3 sky_reflect_color : source_color = vec3(0.32, 0.64, 0.86);
uniform float absorption_rate : hint_range(0.1, 4.0) = 1.85;
uniform float cel_depth_quantize : hint_range(0.0, 1.0) = 0.46;

group_uniforms waves_and_refraction;
uniform vec2 flow_direction = vec2(0.7071, 0.7071);
uniform float flow_speed : hint_range(0.0, 3.0) = 0.55;
uniform float wave_scale : hint_range(0.05, 2.0) = 0.42;
uniform float wave_height : hint_range(0.0, 0.25) = 0.035;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.48;
uniform float refraction_strength : hint_range(0.0, 0.08) = 0.022;
uniform float shoreline_foam_depth : hint_range(0.1, 2.5) = 0.68;
uniform float sparkle_intensity : hint_range(0.0, 3.0) = 1.55;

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
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm2(vec2 p) {
	return 0.65 * value_noise(p) + 0.35 * value_noise(p * 2.09 + vec2(13.1, 7.4));
}

float sample_wave_field(vec2 xz, float t) {
	vec2 f_dir = normalize(flow_direction + vec2(0.0001, 0.0));
	vec2 c_dir = vec2(-f_dir.y, f_dir.x);
	float w_a = value_noise(xz * wave_scale + f_dir * t * flow_speed * 0.85);
	float w_b = value_noise(xz * (wave_scale * 2.05) - c_dir * t * flow_speed * 0.62);
	return 0.58 * w_a + 0.42 * w_b;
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
		float eps = 0.12;
		float h_c = sample_wave_field(v_world_pos.xz, t);
		float h_x = sample_wave_field(v_world_pos.xz + vec2(eps, 0.0), t);
		float h_z = sample_wave_field(v_world_pos.xz + vec2(0.0, eps), t);
		vec2 grad = vec2(h_x - h_c, h_z - h_c) / eps;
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

	// 5. Exponential depth absorption + 3-band Hokusai cel quantization
	float absorb = 1.0 - exp(-refr_depth * absorption_rate);
	float depth_band = mix(absorb, floor(absorb * 3.0 + 0.5) / 3.0, cel_depth_quantize);
	vec3 water_body = mix(shallow_color, deep_color, clamp(depth_band, 0.0, 1.0));

	// 6. Hokusai Ukiyo-e calligraphic wave ribbons + dark sumi-e ink crest outlines
	float u_along = dot(v_world_pos.xz, f_dir);
	float v_across = dot(v_world_pos.xz, p_dir);
	float spiral_curl = sin(v_across * 0.52 + sin(u_along * 0.22 - t * 0.70) * 1.45);
	float wave_phase = u_along * 0.48 - t * 1.15 + spiral_curl * 1.15;
	float crest_noise = fbm2(vec2(u_along * 0.16 - t * 0.38, v_across * 0.46));
	float wave_val = sin(wave_phase) + (crest_noise - 0.5) * 0.36;

	float depth_mask = smoothstep(0.18, 0.72, refr_depth);
	float ribbon_mask = smoothstep(0.76, 0.92, wave_val) * depth_mask;
	float crest_ink = smoothstep(0.62, 0.75, wave_val) * (1.0 - smoothstep(0.78, 0.88, wave_val)) * depth_mask;
	float ink_trough = smoothstep(0.42, 0.68, wave_val) * (1.0 - ribbon_mask) * depth_mask;
	float current_wash = smoothstep(0.54, 0.80, value_noise(vec2(u_along * 0.14 - t * 0.35, v_across * 0.62)));

	water_body = mix(water_body, deep_color * 0.42, ink_trough * 0.55);
	water_body = mix(water_body, shallow_color * 1.18, current_wash * 0.28 * depth_mask);

	// Blend refracted riverbed with absorbing water body (always reads as vivid turquoise-indigo water!)
	float body_opacity = mix(0.56, 0.94, clamp(absorb, 0.0, 1.0));
	vec3 col = mix(bg_col * mix(vec3(1.0), shallow_color * 1.15, 0.55), water_body, body_opacity);

	// Gentle Fresnel sky reflection (doesn't wash water out into white concrete!)
	float fresnel = 0.06 + 0.62 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	col = mix(col, mix(sky_reflect_color, shallow_color * 1.05, 0.52), clamp(fresnel * 0.36, 0.0, 0.42));

	// Apply refined Hokusai Prussian-indigo crest ink + crisp foam ribbons
	col = mix(col, ink_color, crest_ink * 0.48);
	col = mix(col, foam_color, ribbon_mask * 0.86);

	// 7. Shoreline / ford bank foam rings + delicate indigo water-edge contour
	if (water_depth < shoreline_foam_depth) {
		float foam_zone = 1.0 - smoothstep(0.02, shoreline_foam_depth, water_depth);
		float f_noise = fbm2(v_world_pos.xz * 1.35 + vec2(t * 0.24, -t * 0.18));
		float f_wave = 0.5 + 0.5 * sin(water_depth * 20.0 - t * 2.6 + f_noise * 3.6);
		float foam_ring = foam_zone * smoothstep(0.48, 0.68, f_wave * 0.68 + f_noise * 0.42);
		float foam_ink = foam_zone * smoothstep(0.32, 0.48, f_wave * 0.68 + f_noise * 0.42) * (1.0 - foam_ring);
		float shore_ink = smoothstep(0.02, 0.07, water_depth) * (1.0 - smoothstep(0.10, 0.18, water_depth));

		col = mix(col, ink_color, foam_ink * 0.42);
		col = mix(col, foam_color, clamp(foam_ring * 0.88, 0.0, 0.92));
		col = mix(col, ink_color, shore_ink * 0.42);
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

	float shore_feather = smoothstep(0.0, 0.14, water_depth);
	ALBEDO = col;
	ROUGHNESS = mix(0.14, 0.42, clamp(ribbon_mask + ripple_foam, 0.0, 1.0));
	METALLIC = 0.04;
	SPECULAR = 0.65;
	ALPHA = clamp(max(shore_feather, max(ribbon_mask, ripple_foam)), 0.0, 1.0);
}

void light() {
	float ndotl = max(dot(NORMAL, LIGHT), 0.0);
	float cel_lit = mix(0.62, 1.12, smoothstep(0.12, 0.52, ndotl * ATTENUATION));
	DIFFUSE_LIGHT += ALBEDO * cel_lit * LIGHT_COLOR / PI;

	// Sparkling directional Miyazaki sun-path water glints + dancing ripple diamond sparkles!
	vec3 half_vec = normalize(LIGHT + VIEW);
	float ndoth = max(dot(NORMAL, half_vec), 0.0);
	float t = (sim_time >= 0.0) ? sim_time : TIME;
	float glint_n = value_noise(v_world_pos.xz * 2.4 + vec2(t * 1.4, -t * 1.1))
		* value_noise(v_world_pos.xz * 4.6 - vec2(t * 1.8, t * 1.3));
	float silky = pow(ndoth, 24.0) * 0.38;
	float sun_path = smoothstep(0.84, 0.94, ndoth) * (0.45 + 0.85 * smoothstep(0.28, 0.62, glint_n));
	float diamond_glint = smoothstep(0.935, 0.975, ndoth + glint_n * 0.06) * 1.25;
	vec3 sun_tint = mix(LIGHT_COLOR, vec3(1.0, 0.96, 0.80), 0.35);
	SPECULAR_LIGHT += sun_tint * (silky + sun_path * 0.68 + diamond_glint) * sparkle_intensity * ATTENUATION;
}
