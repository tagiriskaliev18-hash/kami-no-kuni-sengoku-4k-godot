shader_type spatial;
render_mode blend_add, unshaded, fog_disabled, depth_draw_never, cull_disabled, skip_vertex_transform;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — GPU Terrain-Conforming Ground Ring (ADD)
// Vertex-stage height_map sampling drapes 16x16 rings flush over hills & slopes
// with zero terrain clipping, selective AgX HDR boost & strict Fog of War mask.
// =============================================================================

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float hdr_boost = 1.0;

uniform bool use_height_map = false;
uniform sampler2D height_map : hint_default_black, filter_linear, repeat_disable;
uniform float world_size = 296.0;
uniform float y_lift = 0.22;
uniform bool lock_to_ground = true;

uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float fog_value_scale = 255.0;

varying float v_fog_vis;

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_fog_vis = 1.0;

	if (use_height_map) {
		vec2 map_uv = clamp((wp.xz + world_size * 0.5) / max(world_size, 1.0), vec2(0.002), vec2(0.998));
		float th = texture(height_map, map_uv).r;
		wp.y = lock_to_ground ? (th + y_lift) : max(wp.y, th + y_lift);
	}

	if (use_fog_map) {
		vec2 f_uv = clamp((wp.xz + world_size * 0.5) / max(world_size, 1.0), vec2(0.002), vec2(0.998));
		v_fog_vis = smoothstep(0.24, 0.85, texture(fog_map, f_uv).r * fog_value_scale);
	}

	VERTEX = (VIEW_MATRIX * wp).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	float a = tex.a * tint_color.a * v_fog_vis;
	if (a < 0.004) {
		discard;
	}
	ALBEDO = tex.rgb * tint_color.rgb * hdr_boost;
	ALPHA = clamp(a, 0.0, 1.0);
}
