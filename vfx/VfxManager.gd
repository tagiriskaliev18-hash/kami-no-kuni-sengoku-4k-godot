extends Node3D
class_name VfxManager

signal toast_notice(message: String)

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Okami / Ukiyo-e / Sumi-e Stylized VFX Engine
# Zero-allocation object-pooled GPU VFX, procedurally painted brush textures,
# calligraphic Enso shockwaves, curved katana/claw slash arcs, 12-point comic
# manga starbursts, 3D Japanese kanji onomatopoeia popups, jagged multi-segment
# lightning bolts, twin-helix spirit tethers, and persistent hero phenomena.
# =============================================================================

const SHADER_GROUND_RING_ADD := preload("res://shaders/terrain_ground_ring_add.gdshader")
const SHADER_GROUND_RING_MIX := preload("res://shaders/terrain_ground_ring_mix.gdshader")
const SHADER_TANZEN_WATER_BLADE := preload("res://shaders/tanzen_water_blade.gdshader")
const SHADER_TANZEN_TSUNAMI_WAVE := preload("res://shaders/tanzen_tsunami_wave.gdshader")
const SHADER_YUKIHIME_FROST_BLADE := preload("res://shaders/yukihime_frost_blade.gdshader")

const MAX_LIGHT_POOL := 16
const MAX_RING_POOL := 36
const MAX_SLASH_POOL := 40
const MAX_STARBURST_POOL := 32
const MAX_ONO_POOL := 16
const MAX_DECAL_POOL := 48
const MAX_FOOTPRINT_DECALS := 96
const MAX_BLOOD_DECALS := 64
const MAX_SCORCH_DECALS := 24
const MAX_FEAST_WISPS := 30
const MAX_BURN_VFX := 32
const MAX_GROUND_FIRES := 24
const MAX_PARTICLE_POOL := 96
const MAX_BEAM_POOL := 28
const MAX_ORIGAMI_CRANES := 18
const MAX_STUCK_ARROWS := 120
const FISSURE_SEGMENT_COUNT := 14

enum ParticleKind {
	CLOUD = 0,
	PETAL = 1,
	OFUDA = 2,
	FLAME = 3,
	SPARK = 4,
	SHARD = 5,
}

enum BeamKind {
	LIGHTNING = 0,
	HELIX = 1,
	PILLAR = 2,
	ARROW = 3,
}

# Pre-allocated zero-GC pools
var _light_pool: Array[Dictionary] = []
var _light_cursor: int = 0

var _ring_pool: Array[Dictionary] = []
var _ring_cursor: int = 0

var _slash_pool: Array[Dictionary] = []
var _slash_cursor: int = 0

var _starburst_pool: Array[Dictionary] = []
var _starburst_cursor: int = 0

var _ono_pool: Array[Dictionary] = []
var _ono_cursor: int = 0
var _ono_cooldowns: Dictionary = {}

var _decal_pool: Array[Dictionary] = []
var _decal_cursor: int = 0

var _footprint_decal_pool: Array[Dictionary] = []
var _footprint_decal_cursor: int = 0

var _blood_decal_pool: Array[Dictionary] = []
var _blood_decal_cursor: int = 0

var _scorch_decal_pool: Array[Dictionary] = []
var _scorch_decal_cursor: int = 0

var _feast_wisp_pool: Array[Dictionary] = []
var _feast_wisp_cursor: int = 0

var _burn_vfx_pool: Array[Dictionary] = []
var _burn_slot_by_id: Dictionary = {}
var _fire_crackle_cd: float = 0.0

var _particle_pool: Array[Dictionary] = []
var _particle_cursor: int = 0

var _beam_pool: Array[Dictionary] = []
var _beam_cursor: int = 0

var _origami_crane_pool: Array[Dictionary] = []
var _origami_crane_cursor: int = 0

var _stuck_arrow_pool: Array[Dictionary] = []
var _stuck_arrow_cursor: int = 0

var _ground_fire_pool: Array[Dictionary] = []
var _ground_fire_cursor: int = 0
var _ground_fire_emit_cd: float = 0.0

# GPU Terrain-Conforming & Fog-of-War ground-ring shader bindings
var _terrain_height_tex: Texture2D = null
var _terrain_world_size: float = 296.0
var _fog_tex: Texture2D = null
var _terrain_sampler: Callable = Callable()
var _ground_ring_mats: Array[ShaderMaterial] = []

# Persistent entity visuals
var _fissure_nodes: Dictionary = {} # id -> Dictionary { root, erupt_age, erupt_dur, segments, start_p, end_p, travel_light, light, vein_mat, rock_mat, flames }
var _sun_nodes: Dictionary = {}     # id -> Dictionary { root, mandala, enso, rays, flash, ground_seal, ground_mat, light }
var _solar_reveal_nodes: Dictionary = {} # id -> Dictionary { root, outer_ring, inner_mandala, outer_mat, inner_mat, rays, ray_mat }
var _tsunami_nodes: Dictionary = {}      # id -> Dictionary { root, wave_mi, wave_mat, spray_t }
var _blizzard_nodes: Dictionary = {}     # id -> Dictionary { root, outer_ring, inner_ring, outer_mat, inner_mat, vortex_meshes, vortex_mats, tick_t }
var _fx3d_items: Array[Dictionary] = []  # temporary animated 3D VFX meshes (spears, ice crystals, severed demon heads)

# Procedurally painted Okami / Ukiyo-e brush textures (built once in _ready)
var _tex_enso_ring: ImageTexture
var _tex_slash_arc: ImageTexture
var _tex_edo_cloud: ImageTexture
var _tex_sakura_petal: ImageTexture
var _tex_ofuda: ImageTexture
var _tex_flame_wisp: ImageTexture
var _tex_starburst: ImageTexture
var _tex_spiderweb: ImageTexture
var _tex_cursed_seal: ImageTexture
var _tex_solar_mandala: Texture2D
var _tex_spark_stroke: ImageTexture
var _tex_shard: ImageTexture

# Ground decal brush textures
var _tex_crater: ImageTexture
var _tex_scorch: ImageTexture
var _tex_lava: ImageTexture
var _tex_blood: ImageTexture
var _tex_sakura_ring: ImageTexture
var _tex_footprint_sandal: ImageTexture
var _tex_footprint_hoof: ImageTexture
var _tex_footprint_claw: ImageTexture

# Shared meshes & particle curves (built once in _ready)
var _mesh_ground_quad: PlaneMesh
var _mesh_aerial_quad: PlaneMesh
var _mesh_billboard_quad: QuadMesh
var _mesh_sun_sphere: SphereMesh
var _mesh_sun_halo: SphereMesh
var _mesh_feast_orb: SphereMesh
var _mesh_solar_rays: ArrayMesh
var _mesh_crane_body: ArrayMesh
var _mesh_crane_wing_l: ArrayMesh
var _mesh_crane_wing_r: ArrayMesh
var _mesh_stuck_arrow: ArrayMesh
var _mesh_arrow_flame: QuadMesh
var _mesh_ground_fire_quad: ArrayMesh
var _mesh_frost_spear: ArrayMesh
var _mesh_ice_tomb: ArrayMesh
var _mesh_giant_crystal: ArrayMesh
var _mesh_severed_head: ArrayMesh
var _mesh_snowflake: ArrayMesh

var _curve_cloud_scale: CurveTexture
var _curve_petal_scale: CurveTexture
var _curve_flame_scale: CurveTexture
var _curve_spark_scale: CurveTexture
var _curve_shard_scale: CurveTexture

var _grad_fade_soft: GradientTexture1D
var _grad_fade_flame: GradientTexture1D
var _grad_fade_crisp: GradientTexture1D

var _ono_font: SystemFont

var _particle_scale: float = 0.9
var _elapsed_time: float = 0.0
var _sound_event_arg_count: int = -1
var _sacred_capture_burst_times: Dictionary = {} # Vector2i bucket -> last _elapsed_time
var _construction_burst_times: Dictionary = {}   # Vector2i bucket -> last _elapsed_time

const LOCAL_AUDIO_EVENTS := {
	"arrow_fired": true,
	"fire_arrow_fired": true,
	"musket_fired": true,
	"shuriken_fired": true,
	"ozutsu_fired": true,
	"melee_hit": true,
	"parry_clash": true,
	"iaido_crit": true,
	"charge_impact": true,
	"wood_chop": true,
	"build_hammer": true,
	"mine_hit": true,
	"farm_gather": true,
	"forage_gather": true,
	"butcher_gather": true,
	"unit_died": true,
	"projectile_hit": true,
	"demon_feast_kill": true,
	"demon_jorogumo_eat": true,
}


const GLOBAL_PLAYER_AUDIO_EVENTS := {
	"under_attack": true,
	"unit_trained": true,
	"tech_researched": true,
	"building_complete": true,
	"resource_dropoff": true,
	"age_up": true,
	"karma_shift": true,
	"town_guard_bell": true,
}

const SPECIAL_STRIKE_DETAILS := {
	"dragon_claw": true,
	"fire_arrow": true,
	"shuriken": true,
	"musket": true,
	"cannon": true,
	"staff": true,
	"kunai": true,
	"spear": true,
	"katana": true,
	"bite": true,
	"claws": true,
	"wood": true,
	"food": true,
	"gold": true,
	"stone": true,
}


func _ready() -> void:
	_build_ono_font()
	_build_procedural_textures()
	_build_shared_meshes_and_curves()
	_init_pools()

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		_particle_scale = gs.get_vfx_particle_scale()
		if gs.has_signal("graphics_preset_changed"):
			gs.graphics_preset_changed.connect(_on_preset_changed)


func _on_preset_changed(_preset: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		_particle_scale = gs.get_vfx_particle_scale()


# =============================================================================
# GPU Terrain-Conforming & Fog-of-War Ground Ring Material Management
# =============================================================================

func _make_ground_ring_mat(
	tex: Texture2D,
	additive: bool,
	y_lift: float,
	render_prio: int,
	lock_to_ground: bool = true
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_GROUND_RING_ADD if additive else SHADER_GROUND_RING_MIX
	mat.render_priority = render_prio
	mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("tint_color", Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter("hdr_boost", 1.0)
	mat.set_shader_parameter("y_lift", y_lift)
	mat.set_shader_parameter("lock_to_ground", lock_to_ground)
	mat.set_shader_parameter("world_size", _terrain_world_size)
	mat.set_shader_parameter("use_height_map", _terrain_height_tex != null)
	if _terrain_height_tex != null:
		mat.set_shader_parameter("height_map", _terrain_height_tex)
	mat.set_shader_parameter("use_fog_map", _fog_tex != null)
	if _fog_tex != null:
		mat.set_shader_parameter("fog_map", _fog_tex)
	mat.set_shader_parameter("fog_value_scale", 255.0)
	_ground_ring_mats.append(mat)
	return mat


func _unregister_ground_ring_mat(mat_v: Variant) -> void:
	if mat_v is ShaderMaterial:
		var idx := _ground_ring_mats.find(mat_v as ShaderMaterial)
		if idx >= 0:
			_ground_ring_mats.remove_at(idx)


func set_terrain_height_map(tex: Texture2D, w_size: float) -> void:
	_terrain_height_tex = tex
	if w_size > 1.0:
		_terrain_world_size = w_size
	var kept: Array[ShaderMaterial] = []
	for mat in _ground_ring_mats:
		if mat == null or not is_instance_valid(mat):
			continue
		kept.append(mat)
		mat.set_shader_parameter("use_height_map", tex != null)
		if tex != null:
			mat.set_shader_parameter("height_map", tex)
		mat.set_shader_parameter("world_size", _terrain_world_size)
	_ground_ring_mats = kept


func set_fog_map(tex: Texture2D, w_size: float) -> void:
	_fog_tex = tex
	if w_size > 1.0:
		_terrain_world_size = w_size
	var kept: Array[ShaderMaterial] = []
	for mat in _ground_ring_mats:
		if mat == null or not is_instance_valid(mat):
			continue
		kept.append(mat)
		mat.set_shader_parameter("use_fog_map", tex != null)
		if tex != null:
			mat.set_shader_parameter("fog_map", tex)
		mat.set_shader_parameter("world_size", _terrain_world_size)
		mat.set_shader_parameter("fog_value_scale", 255.0)
	_ground_ring_mats = kept


func _sample_ground_y(x: float, z: float, fallback_y: float) -> float:
	if _terrain_sampler.is_valid():
		return float(_terrain_sampler.call(x, z))
	return fallback_y


# =============================================================================
# Public Simulation Event & Persistent Entity Hooks (Exact Public API Preserved)
# =============================================================================

func _get_camera_focus_pos() -> Vector3:
	var vp := get_viewport()
	if vp == null:
		return Vector3.ZERO
	var cam := vp.get_camera_3d()
	if cam == null:
		return Vector3.ZERO
	var fwd := -cam.global_transform.basis.z
	if fwd.y < -0.1:
		var t := clampf(-cam.global_position.y / fwd.y, 0.0, 95.0)
		return cam.global_position + fwd * t
	return Vector3(cam.global_position.x, 0.0, cam.global_position.z)


func _detect_sound_event_arg_count(sound_mgr: Node) -> int:
	if _sound_event_arg_count >= 0:
		return _sound_event_arg_count
	_sound_event_arg_count = 1
	for m in sound_mgr.get_method_list():
		if str(m.get("name", "")) == "play_sim_event":
			_sound_event_arg_count = (m.get("args", []) as Array).size()
			break
	return _sound_event_arg_count


func process_events(events: Array, sound_mgr: Node = null, unit_lookup: Callable = Callable(), local_team: int = 0) -> void:
	var focus_pos := _get_camera_focus_pos()
	var has_cam := get_viewport() != null and get_viewport().get_camera_3d() != null
	for ev in events:
		if not (ev is Dictionary):
			continue
		var ev_type: String = str(ev.get("type", ""))
		var ev_team: int = int(ev.get("team", -1))
		var pos: Vector3 = ev.get("pos", Vector3.ZERO)
		var raw_detail: String = str(ev.get("detail", ""))
		var detail: String = raw_detail.to_lower()

		# C# gameplay notification toasts (e.g. global 1-Terracotta-Army limit!) — only for local player
		if ev_type == "toast_notice":
			if (ev_team < 0 or ev_team == local_team) and not raw_detail.is_empty():
				toast_notice.emit(raw_detail)
				if sound_mgr != null and sound_mgr.has_method("play_sim_event"):
					if _detect_sound_event_arg_count(sound_mgr) >= 2:
						sound_mgr.call("play_sim_event", ev_type, detail)
					else:
						sound_mgr.play_sim_event(ev_type)
			continue

		var entity_id: int = int(ev.get("entity_id", -1))
		var attacker_info: Dictionary = {}
		if entity_id >= 0 and unit_lookup.is_valid():
			var res_v: Variant = unit_lookup.call(entity_id)
			if res_v is Dictionary:
				attacker_info = res_v as Dictionary

		# NEVER overwrite special strike detail keys (like "dragon_claw") with generic unit kind!
		var resolved_kind: String
		if SPECIAL_STRIKE_DETAILS.has(detail):
			resolved_kind = detail
		else:
			var lookup_k: String = str(attacker_info.get("kind_key", "")).to_lower()
			resolved_kind = lookup_k if not lookup_k.is_empty() else detail

		if sound_mgr != null and sound_mgr.has_method("play_sim_event"):
			var play_audio := true
			# Global economy & alert fanfares play ONLY for the local player's clan (never enemy spam!)
			if GLOBAL_PLAYER_AUDIO_EVENTS.has(ev_type) and ev_team >= 0 and ev_team != local_team:
				play_audio = false
			elif has_cam and LOCAL_AUDIO_EVENTS.has(ev_type):
				var dx := pos.x - focus_pos.x
				var dz := pos.z - focus_pos.z
				if dx * dx + dz * dz > 3364.0: # > 58m from camera focus -> skip distant battle/gather spam
					play_audio = false
			if play_audio:
				if _detect_sound_event_arg_count(sound_mgr) >= 2:
					sound_mgr.call("play_sim_event", ev_type, resolved_kind)
				else:
					sound_mgr.play_sim_event(ev_type)
			elif sound_mgr.has_method("notify_combat_event"):
				# Even if SFX is distance-culled (>58m), local-clan combat STILL switches BGM to Sengoku Battle!
				if ev_team == local_team and ev_type in ["melee_hit", "arrow_fired", "fire_arrow_fired", "musket_fired", "ozutsu_fired", "charge_impact", "iaido_crit", "unit_died", "under_attack", "cannon_explode", "ram_cart_explode"]:
					sound_mgr.call("notify_combat_event", 1)

		_dispatch_event(ev_type, pos, detail, attacker_info, ev_team, local_team)


func _dispatch_event(ev_type: String, pos: Vector3, detail: String = "", attacker_info: Dictionary = {}, ev_team: int = -1, local_team: int = 0) -> void:
	var attacker_key: String = str(attacker_info.get("kind_key", detail)).to_lower()
	var attacker_yaw: float = float(attacker_info.get("yaw", 0.0))
	var attacker_pos: Vector3 = attacker_info.get("pos", pos) as Vector3
	match ev_type:
		# ---------------- CELESTIAL BRUSH POWERS ----------------
		"brush_bloom":
			_spawn_ring(pos + Vector3(0.0, 0.16, 0.0), Color(1.0, 0.46, 0.72), 1.4, 13.8, 1.45, 2.2, _tex_enso_ring, 0.85)
			_spawn_ring(pos + Vector3(0.0, 0.28, 0.0), Color(1.0, 0.86, 0.44), 0.9, 10.6, 1.15, 2.0, _tex_enso_ring, -1.15, 0.35)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.74, 0.88), 160, 2.6, 4.8, 1.1, 0.44, Vector3(0.0, 1.0, 0.0), 5.2, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(1.0, 0.95, 0.84), 28, 2.2, 3.2, 1.35, 0.56, Vector3(0.0, 1.0, 0.0), 4.0, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 4.0, 0.0), Color(1.0, 0.78, 0.66), 6.8, 24.0, 1.4)
			_spawn_decal(pos, _tex_sakura_ring, Vector3(18.0, 4.0, 18.0), Color(1.0, 0.74, 0.86, 0.82), 11.0)
			_spawn_ono(pos + Vector3(0.0, 3.4, 0.0), "桜華!", Color(1.0, 0.62, 0.84), Color(1.0, 0.88, 0.42), 1.35, 1.25)

		"brush_thunder":
			_spawn_lightning_bolt(pos, 28.0, Color(0.45, 0.86, 1.0), 0.62)
			_spawn_lightning_bolt(pos + Vector3(1.55, 0.0, -1.05), 25.0, Color(0.70, 0.94, 1.0), 0.48)
			_spawn_lightning_bolt(pos + Vector3(-1.35, 0.0, 1.15), 24.0, Color(0.55, 0.78, 1.0), 0.42)
			_spawn_starburst(pos + Vector3(0.0, 1.35, 0.0), Color(0.84, 0.98, 1.0), 5.6, 0.44, 3.4)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.42, 0.88, 1.0), 0.9, 9.8, 0.78, 3.0, _tex_enso_ring, 2.4)
			_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(0.88, 0.96, 1.0), 0.7, 6.8, 0.56, 2.8, _tex_enso_ring, -2.8, 0.0, true)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.74, 0.96, 1.0), 115, 1.1, 10.8, -9.5, 0.36, Vector3(0.0, 1.0, 0.0), 1.8, ParticleKind.SPARK)
			_spawn_particles(pos + Vector3(0.0, 0.6, 0.0), Color(0.24, 0.30, 0.44), 30, 1.45, 3.8, 1.5, 1.05, Vector3(0.0, 1.0, 0.0), 2.4, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 5.5, 0.0), Color(0.66, 0.92, 1.0), 18.0, 38.0, 0.74)
			_spawn_decal(pos, _tex_scorch, Vector3(9.2, 4.0, 9.2), Color(0.14, 0.14, 0.20, 0.92), 22.0)
			_spawn_ono(pos + Vector3(0.0, 3.8, 0.0), "雷鳴!", Color(0.62, 0.95, 1.0), Color(1.0, 0.92, 0.42), 1.48, 1.2)

		"brush_gale":
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(0.24, 0.92, 0.78), 1.2, 12.8, 1.28, 2.3, _tex_enso_ring, 3.4, 0.8)
			_spawn_ring(pos + Vector3(0.0, 1.2, 0.0), Color(0.64, 1.0, 0.90), 1.8, 10.2, 1.05, 2.0, _tex_enso_ring, -4.0, 2.2)
			_spawn_ring(pos + Vector3(0.0, 2.2, 0.0), Color(0.32, 0.95, 0.72), 1.0, 8.0, 0.92, 1.8, _tex_enso_ring, 4.6, 3.0)
			_spawn_slash_arc(pos + Vector3(0.0, 1.4, 0.0), Color(0.36, 1.0, 0.82), 5.6, 0.52, 4.2)
			_spawn_slash_arc(pos + Vector3(0.0, 2.2, 0.0), Color(0.75, 1.0, 0.92), 4.8, 0.48, -4.6)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(0.74, 0.98, 0.92), 48, 1.65, 6.2, 2.4, 1.05, Vector3(0.0, 1.0, 0.0), 4.2, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(0.45, 0.96, 0.72), 64, 1.8, 7.2, 2.8, 0.38, Vector3(0.0, 1.0, 0.0), 4.0, ParticleKind.PETAL)
			_spawn_light(pos + Vector3(0.0, 3.5, 0.0), Color(0.32, 0.96, 0.82), 5.4, 22.0, 1.15)
			_spawn_ono(pos + Vector3(0.0, 3.5, 0.0), "烈風!", Color(0.35, 1.0, 0.76), Color(0.78, 1.0, 0.92), 1.35, 1.15)

		"brush_sunrise":
			spawn_brush_sunrise(pos)

		"sacred_site_captured":
			spawn_sacred_site_captured_burst(pos)

		"sacred_victory_started":
			_spawn_energy_pillar(pos + Vector3(0.0, 0.15, 0.0), 30.0, Color(1.0, 0.96, 0.66), Color(1.0, 0.72, 0.18), 1.65, 2.2)
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(1.0, 0.74, 0.22), 1.8, 16.0, 1.85, 2.9, _tex_enso_ring, 0.9)
			_spawn_ring(pos + Vector3(0.0, 0.38, 0.0), Color(1.0, 0.94, 0.58), 1.2, 11.0, 1.55, 2.8, _tex_solar_mandala, -1.35, 0.35, true)
			_spawn_origami_cranes(pos, 6)
			_spawn_particles(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.84, 0.42), 96, 2.4, 6.0, 2.0, 0.32, Vector3(0.0, 1.0, 0.0), 5.6, ParticleKind.SPARK)
			_spawn_particles(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.78, 0.88), 96, 2.5, 4.8, 1.5, 0.44, Vector3(0.0, 1.0, 0.0), 6.0, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.97, 0.84), 32, 2.2, 3.8, 1.7, 0.56, Vector3(0.0, 1.0, 0.0), 4.5, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 6.0, 0.0), Color(1.0, 0.86, 0.40), 12.0, 36.0, 2.0)
			_spawn_ono(pos + Vector3(0.0, 4.4, 0.0), "昇天!!", Color(1.0, 0.96, 0.52), Color(1.0, 0.56, 0.14), 1.55, 1.6)

		"sacred_victory_broken":
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(0.95, 0.18, 0.16), 1.2, 12.2, 1.35, 2.6, _tex_enso_ring, -1.8)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.22, 0.16, 0.24), 40, 1.8, 4.2, 1.5, 1.1, Vector3(0.0, 1.0, 0.0), 4.0, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.26, 0.20), 48, 1.2, 5.8, -4.0, 0.28, Vector3(0.0, 1.0, 0.0), 3.6, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 4.0, 0.0), Color(0.95, 0.22, 0.18), 8.0, 24.0, 1.1)
			_spawn_ono(pos + Vector3(0.0, 3.8, 0.0), "中断!", Color(1.0, 0.28, 0.24), Color(0.24, 0.06, 0.10), 1.38, 1.25)

		# ---------------- ALTAR HERO SKILLS ----------------
		"hero_lava_fissure":
			# Punchy cast-origin seismic slam without prematurely painting a flat full-path decal
			# (the 14-segment 3D obsidian & magma fissure erupts progressively via sync_persistent!)
			_spawn_starburst(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.44, 0.12), 4.2, 0.44, 2.7)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.36, 0.08), 0.7, 5.2, 0.74, 2.6, _tex_enso_ring, 1.8)
			_spawn_particles(pos + Vector3(0.0, 0.45, 0.0), Color(0.20, 0.15, 0.17), 16, 0.85, 5.8, -11.5, 0.24, Vector3(0.0, 1.0, 0.0), 1.1, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 0.55, 0.0), Color(1.0, 0.48, 0.10), 42, 1.15, 5.4, -2.5, 0.62, Vector3(0.0, 1.0, 0.0), 1.4, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 0.75, 0.0), Color(0.24, 0.18, 0.16), 20, 1.45, 3.0, 1.8, 0.90, Vector3(0.0, 1.0, 0.0), 1.4, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 2.4, 0.0), Color(1.0, 0.40, 0.08), 8.2, 18.0, 0.85)
			var fissure_kanji := "裂岩!" if (int(_elapsed_time * 10.0) % 2 == 0) else "溶岩!"
			_spawn_ono(pos + Vector3(0.0, 3.15, 0.0), fissure_kanji, Color(1.0, 0.46, 0.12), Color(1.0, 0.80, 0.24), 1.36, 1.18)

		"hero_terracotta_horde":
			_spawn_ring(pos + Vector3(0.0, 0.16, 0.0), Color(0.92, 0.64, 0.26), 1.0, 10.0, 1.18, 2.2, _tex_enso_ring, 1.1)
			_spawn_particles(pos + Vector3(0.0, 0.5, 0.0), Color(0.82, 0.64, 0.44), 52, 1.65, 4.8, 0.8, 1.12, Vector3(0.0, 1.0, 0.0), 4.6, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.88, 0.56), 26, 1.8, 3.2, 1.4, 0.52, Vector3(0.0, 1.0, 0.0), 3.6, ParticleKind.OFUDA)
			_spawn_particles(pos + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.80, 0.32), 40, 1.1, 5.8, -6.5, 0.28, Vector3(0.0, 1.0, 0.0), 3.5, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 3.2, 0.0), Color(1.0, 0.74, 0.30), 6.2, 18.0, 1.1)
			_spawn_decal(pos, _tex_crater, Vector3(10.5, 4.0, 10.5), Color(0.42, 0.30, 0.18, 0.85), 18.0)
			_spawn_ono(pos + Vector3(0.0, 3.3, 0.0), "兵馬!", Color(0.98, 0.74, 0.30), Color(1.0, 0.88, 0.56), 1.32, 1.15)

		"terracotta_eye_ignite":
			# 26 tumbling terracotta & ochre clay shards shedding off the awakening warrior's body!
			_spawn_particles(pos + Vector3(0.0, 1.15, 0.0), Color(0.76, 0.38, 0.21), 16, 0.88, 2.8, -10.8, 0.20, Vector3(0.0, 0.65, 0.0), 0.48, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 1.15, 0.0), Color(0.86, 0.54, 0.30), 10, 0.82, 2.4, -10.8, 0.17, Vector3(0.0, 0.55, 0.0), 0.48, ParticleKind.SHARD)
			# Warm dry terracotta dust cloud shedding off shoulders
			_spawn_particles(pos + Vector3(0.0, 1.25, 0.0), Color(0.78, 0.54, 0.36), 12, 0.96, 1.9, -0.5, 0.56, Vector3(0.0, 0.8, 0.0), 0.52, ParticleKind.CLOUD)
			# Crisp golden-amber eye ignition starburst + sparks at head height
			_spawn_starburst(pos + Vector3(0.0, 1.72, 0.0), Color(1.0, 0.86, 0.24), 1.65, 0.30, 2.6)
			_spawn_light(pos + Vector3(0.0, 1.76, 0.0), Color(1.0, 0.84, 0.20), 4.6, 8.0, 0.58)
			_spawn_particles(pos + Vector3(0.0, 1.72, 0.0), Color(1.0, 0.88, 0.28), 20, 0.65, 2.6, 0.8, 0.22, Vector3(0.0, 1.0, 0.0), 0.38, ParticleKind.SPARK)

		"terracotta_emerge":
			# Earth dust & tumbling clay pebbles bursting at feet as warrior rises into 2-row formation
			_spawn_ring(pos + Vector3(0.0, 0.14, 0.0), Color(0.90, 0.62, 0.26), 0.35, 2.1, 0.55, 1.9, _tex_enso_ring, 1.4)
			_spawn_particles(pos + Vector3(0.0, 0.24, 0.0), Color(0.66, 0.42, 0.24), 14, 0.78, 3.4, -11.5, 0.17, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 0.32, 0.0), Color(0.76, 0.58, 0.40), 12, 0.95, 2.2, 0.45, 0.62, Vector3(0.0, 1.0, 0.0), 0.64, ParticleKind.CLOUD)

		"hero_devour_grab", "hero_devour":
			_spawn_slash_arc(pos + Vector3(0.0, 1.15, 0.0), Color(0.95, 0.12, 0.18), 3.6, 0.38, 5.2)
			_spawn_slash_arc(pos + Vector3(0.0, 1.35, 0.0), Color(1.0, 0.34, 0.22), 3.0, 0.34, -5.0)
			_spawn_starburst(pos + Vector3(0.0, 1.2, 0.0), Color(0.95, 0.14, 0.18), 3.4, 0.36, 2.6)
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(0.88, 0.08, 0.14), 0.5, 5.4, 0.68, 2.5, _tex_enso_ring, 2.0)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.92, 0.10, 0.16), 48, 0.95, 5.4, -7.8, 0.32, Vector3(0.0, 1.0, 0.0), 1.0, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 2.0, 0.0), Color(0.95, 0.12, 0.16), 6.5, 13.0, 0.55)
			_spawn_decal(pos, _tex_blood, Vector3(4.8, 3.0, 4.8), Color(0.85, 0.14, 0.14, 0.88), 16.0)
			_spawn_ono(pos + Vector3(0.0, 2.9, 0.0), "捕食!", Color(1.0, 0.22, 0.26), Color(0.95, 0.08, 0.14), 1.28, 1.05)

		"hero_demon_legion":
			_spawn_energy_pillar(pos + Vector3(0.0, 0.15, 0.0), 16.5, Color(0.96, 0.12, 0.18), Color(1.0, 0.52, 0.24), 0.72, 1.05)
			_spawn_starburst(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.18, 0.20), 5.2, 0.48, 2.8)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.96, 0.12, 0.18), 1.4, 14.2, 1.32, 2.7, _tex_enso_ring, 1.8)
			_spawn_ring(pos + Vector3(0.0, 0.26, 0.0), Color(0.82, 0.08, 0.22), 1.0, 10.0, 1.15, 2.2, _tex_cursed_seal, -1.2)
			_spawn_particles(pos + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.26, 0.14), 85, 1.8, 6.0, 2.2, 0.72, Vector3(0.0, 1.0, 0.0), 4.6, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.72, 0.72), 34, 2.1, 4.0, 1.8, 0.58, Vector3(0.0, 1.0, 0.0), 4.2, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 4.5, 0.0), Color(1.0, 0.18, 0.14), 9.5, 26.0, 1.35)
			_spawn_decal(pos, _tex_cursed_seal, Vector3(13.0, 4.0, 13.0), Color(0.95, 0.18, 0.22, 0.86), 14.0)
			_spawn_ono(pos + Vector3(0.0, 3.8, 0.0), "鬼軍!", Color(1.0, 0.20, 0.24), Color(0.28, 0.04, 0.08), 1.45, 1.3)

		"hero_solar_orbs":
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.86, 0.30), 1.0, 14.5, 1.25, 2.5, _tex_enso_ring, 1.4)
			_spawn_ring(pos + Vector3(0.0, 0.32, 0.0), Color(1.0, 0.94, 0.55), 0.8, 8.2, 1.0, 2.4, _tex_solar_mandala, -1.8)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.92, 0.44), 60, 1.7, 3.8, 1.6, 0.34, Vector3(0.0, 1.0, 0.0), 4.6, ParticleKind.SPARK)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.96, 0.80), 22, 1.9, 2.8, 1.4, 0.52, Vector3(0.0, 1.0, 0.0), 3.4, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 3.0, 0.0), Color(1.0, 0.88, 0.38), 6.5, 20.0, 1.1)
			_spawn_ono(pos + Vector3(0.0, 3.4, 0.0), "太陽!", Color(1.0, 0.90, 0.34), Color(1.0, 0.96, 0.72), 1.32, 1.15)

		"hero_solar_aegis":
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.92, 0.46), 1.4, 12.0, 1.45, 2.6, _tex_enso_ring, 1.2)
			_spawn_ring(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.82, 0.26), 1.2, 10.6, 1.4, 2.3, _tex_solar_mandala, -1.6, 1.1)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.97, 0.84), 38, 2.2, 3.4, 1.6, 0.58, Vector3(0.0, 1.0, 0.0), 4.5, ParticleKind.OFUDA)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.88, 0.36), 44, 1.6, 3.2, 1.8, 0.54, Vector3(0.0, 1.0, 0.0), 3.8, ParticleKind.FLAME)
			_spawn_light(pos + Vector3(0.0, 4.0, 0.0), Color(1.0, 0.90, 0.42), 8.8, 24.0, 1.5)
			_spawn_ono(pos + Vector3(0.0, 3.5, 0.0), "太陽!", Color(1.0, 0.94, 0.48), Color(1.0, 0.80, 0.24), 1.35, 1.2)

		"hero_eclipse_curse":
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.56, 0.22, 0.88), 1.0, 10.4, 1.2, 2.4, _tex_enso_ring, -1.6)
			_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(0.74, 0.32, 0.98), 1.2, 8.8, 1.3, 2.2, _tex_cursed_seal, 1.1)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.32, 0.14, 0.48), 38, 1.85, 3.2, 1.0, 1.05, Vector3(0.0, 1.0, 0.0), 4.2, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.82, 0.66, 1.0), 26, 2.0, 3.0, 1.4, 0.54, Vector3(0.0, 1.0, 0.0), 3.8, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 3.0, 0.0), Color(0.58, 0.22, 0.88), 6.0, 18.0, 1.1)
			_spawn_decal(pos, _tex_cursed_seal, Vector3(11.0, 4.0, 11.0), Color(0.68, 0.28, 0.96, 0.88), 15.0)
			_spawn_ono(pos + Vector3(0.0, 3.2, 0.0), "月蝕!", Color(0.76, 0.44, 1.0), Color(0.36, 0.12, 0.62), 1.28, 1.1)

		"hero_solar_zenith_start":
			_spawn_ring(pos + Vector3(0.0, 0.25, 0.0), Color(1.0, 0.86, 0.28), 1.2, 15.2, 1.6, 2.6, _tex_solar_mandala, 1.1)
			_spawn_ring(pos + Vector3(0.0, 0.32, 0.0), Color(1.0, 0.94, 0.56), 1.0, 13.0, 1.4, 2.4, _tex_enso_ring, -1.6)
			_spawn_particles(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.96, 0.80), 30, 2.0, 4.2, 2.2, 0.58, Vector3(0.0, 1.0, 0.0), 4.2, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 9.0, 0.0), Color(1.0, 0.88, 0.38), 11.5, 34.0, 1.8)
			_spawn_ono(pos + Vector3(0.0, 4.2, 0.0), "日輪!", Color(1.0, 0.92, 0.42), Color(1.0, 0.72, 0.18), 1.38, 1.2)

		"hero_solar_zenith_strike":
			_spawn_energy_pillar(pos + Vector3(0.0, 0.15, 0.0), 25.0, Color(1.0, 0.90, 0.40), Color(1.0, 0.62, 0.18), 1.05, 0.95)
			_spawn_starburst(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.94, 0.48), 6.2, 0.52, 3.0)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.86, 0.30), 1.5, 16.8, 1.2, 2.8, _tex_enso_ring, 2.2)
			_spawn_ring(pos + Vector3(0.0, 0.28, 0.0), Color(1.0, 0.94, 0.58), 1.0, 11.5, 1.0, 2.6, _tex_solar_mandala, -2.0)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.78, 0.24), 95, 1.6, 8.8, -2.0, 0.78, Vector3(0.0, 1.0, 0.0), 3.2, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.94, 0.58), 60, 1.3, 10.0, -5.0, 0.34, Vector3(0.0, 1.0, 0.0), 2.4, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 6.0, 0.0), Color(1.0, 0.90, 0.45), 14.5, 36.0, 1.05)
			_spawn_decal(pos, _tex_scorch, Vector3(11.5, 4.0, 11.5), Color(0.28, 0.18, 0.08, 0.90), 20.0)
			_spawn_ono(pos + Vector3(0.0, 4.0, 0.0), "天照!", Color(1.0, 0.96, 0.52), Color(1.0, 0.74, 0.18), 1.48, 1.3)

		"hero_dragon_flight":
			_spawn_slash_arc(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.68, 0.22), 4.8, 0.46, 4.4)
			_spawn_ring(pos + Vector3(0.0, 0.26, 0.0), Color(1.0, 0.62, 0.20), 0.8, 6.8, 0.92, 2.4, _tex_enso_ring, 2.6, 0.9)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.72, 0.26), 44, 1.15, 5.2, 1.4, 0.62, Vector3(0.0, 1.0, 0.0), 1.5, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.96, 0.88, 0.76), 24, 1.2, 4.0, 1.0, 0.88, Vector3(0.0, 1.0, 0.0), 1.8, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 2.4, 0.0), Color(1.0, 0.68, 0.22), 5.8, 15.0, 0.75)
			_spawn_ono(pos + Vector3(0.0, 3.2, 0.0), "龍翔!", Color(1.0, 0.76, 0.24), Color(1.0, 0.48, 0.12), 1.32, 1.1)

		"hero_dragon_fireball":
			_spawn_starburst(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.52, 0.12), 4.2, 0.42, 2.8)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.42, 0.10), 0.6, 5.8, 0.70, 2.6, _tex_enso_ring, 2.2)
			_spawn_particles(pos + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.52, 0.14), 60, 1.15, 6.2, -2.5, 0.74, Vector3(0.0, 1.0, 0.0), 1.6, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(0.22, 0.18, 0.20), 30, 1.65, 2.8, 1.9, 1.05, Vector3(0.0, 1.0, 0.0), 1.4, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 2.2, 0.0), Color(1.0, 0.46, 0.12), 8.0, 16.0, 0.65)
			spawn_scorch_decal(pos, 5.8, false)
			_spawn_ono(pos + Vector3(0.0, 3.0, 0.0), "炎龍!", Color(1.0, 0.54, 0.16), Color(1.0, 0.86, 0.28), 1.32, 1.05)

		"hero_arrow_hail":
			# Real physical 3D arrows are launched by Shiro & nearby archers and stick via spawn_stuck_arrow!
			# Show crisp target-zone Enso telegraph, impact dust/spark accents & 矢雨! manga stamp (NO fake sky-streaks!)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.98, 0.84, 0.40), 1.2, 5.8, 1.12, 2.3, _tex_enso_ring, 1.65)
			_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(1.0, 0.56, 0.18), 0.7, 3.8, 0.85, 2.1, _tex_enso_ring, -2.2)
			_spawn_particles(pos + Vector3(0.0, 0.4, 0.0), Color(0.88, 0.78, 0.64), 26, 1.05, 3.6, 0.4, 0.76, Vector3(0.0, 1.0, 0.0), 3.8, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.88, 0.44), 32, 0.68, 4.8, -7.2, 0.26, Vector3(0.0, 1.0, 0.0), 3.6, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 2.4, 0.0), Color(1.0, 0.82, 0.36), 4.6, 14.0, 0.65)
			_spawn_ono(pos + Vector3(0.0, 3.2, 0.0), "矢雨!", Color(1.0, 0.88, 0.42), Color(1.0, 0.64, 0.24), 1.30, 1.08)

		"hero_dragon_split", "hero_dragon_reunite":
			_spawn_starburst(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.82, 0.26), 4.8, 0.44, 2.7)
			_spawn_slash_arc(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.72, 0.22), 5.2, 0.44, 4.8)
			_spawn_slash_arc(pos + Vector3(0.0, 1.9, 0.0), Color(1.0, 0.90, 0.42), 4.6, 0.42, -4.8)
			_spawn_ring(pos + Vector3(0.0, 0.35, 0.0), Color(1.0, 0.82, 0.28), 0.8, 9.8, 1.05, 2.6, _tex_enso_ring, 2.2)
			_spawn_particles(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.72, 0.24), 64, 1.4, 6.4, 0.6, 0.66, Vector3(0.0, 1.0, 0.0), 2.2, ParticleKind.FLAME)
			_spawn_light(pos + Vector3(0.0, 3.5, 0.0), Color(1.0, 0.78, 0.28), 9.2, 22.0, 0.90)
			_spawn_ono(pos + Vector3(0.0, 3.6, 0.0), "龍翔!", Color(1.0, 0.84, 0.30), Color(1.0, 0.52, 0.14), 1.38, 1.2)

		# ---------------- 4 DEMONS ----------------
		"demon_possess_start", "demon_possess", "demon_possess_emerge":
			spawn_possess_beam(pos + Vector3(0.0, 4.2, 0.0), pos + Vector3(0.0, 0.65, 0.0))
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(0.82, 0.18, 0.94), 0.5, 5.0, 0.82, 2.5, _tex_enso_ring, -2.4)
			_spawn_ring(pos + Vector3(0.0, 0.26, 0.0), Color(0.95, 0.16, 0.54), 0.6, 4.4, 0.92, 2.3, _tex_cursed_seal, 1.8)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(0.52, 0.12, 0.68), 32, 1.35, 3.6, 1.4, 0.88, Vector3(0.0, 1.0, 0.0), 1.2, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.92, 0.72, 1.0), 20, 1.65, 3.2, 1.5, 0.52, Vector3(0.0, 1.0, 0.0), 1.5, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 2.2, 0.0), Color(0.82, 0.18, 0.92), 6.2, 13.0, 0.72)
			_spawn_decal(pos, _tex_cursed_seal, Vector3(5.8, 3.5, 5.8), Color(0.84, 0.20, 0.92, 0.86), 14.0)
			_spawn_ono(pos + Vector3(0.0, 3.1, 0.0), "憑依!", Color(0.88, 0.34, 1.0), Color(0.96, 0.14, 0.42), 1.32, 1.15)

		"demon_feast_kill":
			var d_pos := attacker_pos if attacker_pos.distance_squared_to(pos) > 0.04 else (pos + Vector3(0.0, 0.2, 0.0))
			spawn_demon_feast(pos, d_pos, true)

		"demon_jorogumo_eat":
			var eat_corpse := pos + Vector3(sin(attacker_yaw) * 0.9, 0.0, cos(attacker_yaw) * 0.9)
			spawn_demon_feast(eat_corpse, pos, detail != "tick")

		"demon_jorogumo_morph", "demon_jorogumo_impale", "demon_poison_tick":
			var is_morph := ev_type == "demon_jorogumo_morph"
			var is_impale := ev_type == "demon_jorogumo_impale"
			if is_morph or is_impale:
				_spawn_slash_arc(pos + Vector3(0.0, 1.15, 0.0), Color(0.24, 0.96, 0.40), 4.0 if is_morph else 3.2, 0.40, 4.8)
			if is_impale:
				spawn_blood_spray(pos + Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, 0.0), 1.1)
				spawn_blood_decal(pos, 2.5)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.22, 0.92, 0.36), 0.4, 5.6 if is_morph else 3.0, 0.75, 2.3, _tex_enso_ring, 2.2)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.26, 0.86, 0.38), 32 if is_morph else 14, 1.15, 3.4, 0.6, 0.78 if is_morph else 0.52, Vector3(0.0, 1.0, 0.0), 1.3, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.40, 1.0, 0.48), 34 if is_morph else 14, 0.9, 4.2, -5.0, 0.24, Vector3(0.0, 1.0, 0.0), 1.1, ParticleKind.SPARK)
			if ev_type != "demon_poison_tick":
				_spawn_decal(pos, _tex_spiderweb, Vector3(6.2 if is_morph else 4.6, 3.5, 6.2 if is_morph else 4.6), Color(0.45, 1.0, 0.56, 0.86), 16.0)
				_spawn_light(pos + Vector3(0.0, 2.0, 0.0), Color(0.24, 0.94, 0.38), 5.2, 11.0, 0.65)
			if is_morph or is_impale:
				_spawn_ono(pos + Vector3(0.0, 3.0, 0.0), "蜘蛛!", Color(0.32, 1.0, 0.46), Color(0.10, 0.42, 0.18), 1.28, 1.1)

		"demon_ondeko_dance", "demon_ondeko_spin":
			_spawn_slash_arc(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.26, 0.22), 4.4, 0.44, 6.0)
			_spawn_slash_arc(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.82, 0.28), 3.8, 0.40, -5.8)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.24, 0.22), 0.7, 7.0, 0.92, 2.5, _tex_enso_ring, 3.0)
			_spawn_ring(pos + Vector3(0.0, 0.36, 0.0), Color(1.0, 0.82, 0.28), 0.5, 5.6, 0.78, 2.3, _tex_enso_ring, -3.2, 0.5)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.56, 0.24), 32, 1.15, 3.8, 1.5, 0.54, Vector3(0.0, 1.0, 0.0), 1.9, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 1.3, 0.0), Color(1.0, 0.94, 0.84), 18, 1.6, 3.0, 1.4, 0.48, Vector3(0.0, 1.0, 0.0), 2.0, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 2.4, 0.0), Color(1.0, 0.36, 0.20), 5.6, 13.0, 0.65)
			_spawn_ono(pos + Vector3(0.0, 3.1, 0.0), "鬼舞!", Color(1.0, 0.32, 0.24), Color(1.0, 0.84, 0.26), 1.30, 1.05)

		"demon_suuiba_leap", "demon_suuiba_blood_nova":
			var is_nova := ev_type == "demon_suuiba_blood_nova"
			_spawn_slash_arc(pos + Vector3(0.0, 1.15, 0.0), Color(0.98, 0.10, 0.16), 4.8 if is_nova else 3.6, 0.40, 5.6)
			_spawn_slash_arc(pos + Vector3(0.0, 1.35, 0.0), Color(1.0, 0.32, 0.24), 4.2 if is_nova else 3.0, 0.36, -5.4)
			_spawn_starburst(pos + Vector3(0.0, 1.25, 0.0), Color(0.96, 0.10, 0.16), 4.4 if is_nova else 3.2, 0.40, 2.8)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(0.96, 0.08, 0.14), 0.6, 6.2 if is_nova else 4.6, 0.66, 2.7, _tex_enso_ring, 2.8)
			spawn_blood_spray(pos + Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, 0.0), 1.65 if is_nova else 1.2)
			_spawn_particles(pos + Vector3(0.0, 0.8, 0.0), Color(0.38, 0.06, 0.10), 22, 1.1, 3.2, 0.8, 0.80, Vector3(0.0, 1.0, 0.0), 1.5, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 2.0, 0.0), Color(0.98, 0.10, 0.14), 6.8, 14.0, 0.55)
			spawn_blood_decal(pos, 5.2 if is_nova else 3.6)
			_spawn_ono(pos + Vector3(0.0, 3.1, 0.0), "血刃!", Color(1.0, 0.18, 0.22), Color(0.55, 0.04, 0.08), 1.32, 1.08)

		# ---------------- HERO TANZEN (WATER-BREATHING DEMON HUNTER) ----------------
		"hero_tanzen_windup":
			var is_blood_wu: bool = bool(attacker_info.get("blood_mode", false)) or ("blood" in detail)
			var c_wu: Color = Color(0.96, 0.14, 0.18) if is_blood_wu else Color(0.18, 0.78, 0.98)
			var c_wu_sp: Color = Color(1.0, 0.34, 0.28) if is_blood_wu else Color(0.32, 0.88, 1.0)
			_spawn_ring(pos + Vector3(0.0, 0.15, 0.0), c_wu, 2.4, 0.45, 0.46, 2.4, _tex_enso_ring, 5.5)
			_spawn_particles(pos + Vector3(0.0, 0.85, 0.0), c_wu_sp, 14, 1.2, 2.6, 0.8, 0.28, Vector3(0.0, 1.0, 0.0), 0.48, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 1.5, 0.0), c_wu, 4.8, 8.5, 0.46)

		"hero_tanzen_leap":
			var is_blood_lp: bool = bool(attacker_info.get("blood_mode", false)) or ("blood" in detail)
			var c_lp: Color = Color(0.94, 0.10, 0.14) if is_blood_lp else Color(0.14, 0.72, 0.98)
			var c_lp_hi: Color = Color(1.0, 0.36, 0.30) if is_blood_lp else Color(0.75, 0.96, 1.0)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), c_lp, 0.5, 4.4, 0.45, 2.5, _tex_enso_ring, 4.2)
			_spawn_slash_arc(pos + Vector3(0.0, 1.25, 0.0), c_lp_hi, 3.4, 0.34, 7.5)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), c_lp_hi, 22, 0.9, 5.8, -4.5, 0.34, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 1.8, 0.0), c_lp, 6.2, 11.5, 0.45)

		"hero_tanzen_water_slash":
			var is_blood_ws: bool = bool(attacker_info.get("blood_mode", false)) or ("blood" in detail)
			var c_ws1: Color = Color(0.96, 0.12, 0.16) if is_blood_ws else Color(0.16, 0.76, 1.0)
			var c_ws2: Color = Color(1.0, 0.42, 0.36) if is_blood_ws else Color(0.92, 0.98, 1.0)
			_spawn_slash_arc(pos + Vector3(0.0, 1.15, 0.0), c_ws1, 3.3, 0.32, 8.2)
			_spawn_slash_arc(pos + Vector3(0.0, 1.32, 0.0), c_ws2, 2.8, 0.28, -6.8)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), c_ws1, 16, 0.65, 5.2, -5.5, 0.26, Vector3(0.0, 1.0, 0.0), 0.44, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 1.5, 0.0), c_ws1, 4.6, 8.0, 0.28)

		"hero_tanzen_decapitate":
			var is_blood_dc: bool = bool(attacker_info.get("blood_mode", false)) or ("blood" in detail)
			var c_dc1: Color = Color(0.98, 0.10, 0.14) if is_blood_dc else Color(0.22, 0.88, 1.0)
			var c_dc2: Color = Color(1.0, 0.44, 0.38) if is_blood_dc else Color(0.96, 0.99, 1.0)
			_spawn_slash_arc(pos + Vector3(0.0, 1.25, 0.0), c_dc2, 4.8, 0.36, 10.4)
			_spawn_slash_arc(pos + Vector3(0.0, 1.42, 0.0), c_dc1, 4.1, 0.32, -8.2)
			_spawn_starburst(pos + Vector3(0.0, 1.25, 0.0), c_dc1, 3.8, 0.30, 3.0)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), c_dc1, 0.6, 5.0, 0.52, 2.8, _tex_enso_ring, 4.0)
			spawn_blood_spray(pos + Vector3(0.0, 1.25, 0.0), Vector3(0.0, 1.0, 0.0), 1.85)
			spawn_blood_decal(pos, 1.65)
			spawn_severed_demon_head(pos + Vector3(0.0, 1.38, 0.0), Vector3(sin(attacker_yaw), 0.78, cos(attacker_yaw)))
			_spawn_light(pos + Vector3(0.0, 2.0, 0.0), c_dc1, 6.8, 13.5, 0.42)
			_spawn_ono(pos + Vector3(0.0, 2.9, 0.0), "血斬!" if is_blood_dc else "水斬!", c_dc1, c_dc2, 1.38, 0.98)

		"hero_tanzen_spin":
			var is_blood_sp: bool = bool(attacker_info.get("blood_mode", false)) or ("blood" in detail)
			var c_sp1: Color = Color(0.96, 0.10, 0.15) if is_blood_sp else Color(0.16, 0.82, 1.0)
			var c_sp2: Color = Color(1.0, 0.42, 0.36) if is_blood_sp else Color(0.74, 0.96, 1.0)
			_spawn_slash_arc(pos + Vector3(0.0, 1.05, 0.0), c_sp2, 4.4, 0.32, 12.5)
			_spawn_slash_arc(pos + Vector3(0.0, 1.35, 0.0), c_sp1, 3.8, 0.28, -11.0)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), c_sp2, 18, 2.8, 4.2, -2.5, 0.24, Vector3(0.0, 0.5, 0.0), 0.38, ParticleKind.SPARK)

		"hero_tanzen_deflect":
			var is_blood_df: bool = bool(attacker_info.get("blood_mode", false)) or ("blood" in detail)
			var c_df: Color = Color(1.0, 0.28, 0.28) if is_blood_df else Color(0.55, 0.96, 1.0)
			_spawn_starburst(pos + Vector3(0.0, 1.2, 0.0), c_df, 2.1, 0.20, 2.6)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), c_df, 12, 0.3, 6.5, -3.5, 0.22, Vector3(0.0, 1.0, 0.0), 0.32, ParticleKind.SPARK)

		"hero_tanzen_tsunami":
			var is_blood_ts: bool = bool(attacker_info.get("blood_mode", false)) or ("blood" in detail)
			var c_ts1: Color = Color(0.95, 0.08, 0.14) if is_blood_ts else Color(0.10, 0.68, 0.96)
			var c_ts2: Color = Color(1.0, 0.34, 0.28) if is_blood_ts else Color(0.85, 0.98, 1.0)
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), c_ts1, 0.8, 8.2, 0.78, 2.8, _tex_enso_ring, 3.4)
			_spawn_slash_arc(pos + Vector3(0.0, 1.4, 0.0), c_ts2, 5.6, 0.48, 5.5)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), c_ts2, 32, 2.5, 6.6, -5.0, 0.40, Vector3(0.0, 1.0, 0.0), 0.78, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 2.5, 0.0), c_ts1, 8.8, 16.0, 0.72)
			_spawn_ono(pos + Vector3(0.0, 3.2, 0.0), "血波!" if is_blood_ts else "津波!", c_ts1, c_ts2, 1.48, 1.12)

		"hero_tanzen_blood_ult":
			_spawn_energy_pillar(pos, 7.5, Color(0.92, 0.08, 0.14), Color(0.38, 0.02, 0.06), 1.65, 1.15)
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(0.96, 0.10, 0.14), 0.6, 8.0, 0.85, 3.0, _tex_enso_ring, -3.2)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.98, 0.14, 0.18), 32, 1.4, 6.5, 1.2, 0.38, Vector3(0.0, 1.0, 0.0), 1.0, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 2.4, 0.0), Color(1.0, 0.12, 0.16), 9.0, 18.0, 0.95)
			_spawn_ono(pos + Vector3(0.0, 3.2, 0.0), "血鬼!", Color(1.0, 0.18, 0.20), Color(0.45, 0.02, 0.06), 1.48, 1.25)

		"hero_tanzen_blood_eat":
			spawn_blood_spray(pos + Vector3(0.0, 1.1, 0.0), Vector3(0.0, 1.0, 0.0), 1.6)
			spawn_blood_decal(pos, 1.8)
			_spawn_starburst(pos + Vector3(0.0, 1.2, 0.0), Color(0.98, 0.10, 0.14), 3.4, 0.34, 2.8)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(0.96, 0.16, 0.18), 18, 0.8, 4.8, 1.5, 0.30, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.FLAME)
			_spawn_light(pos + Vector3(0.0, 1.8, 0.0), Color(0.98, 0.14, 0.16), 5.5, 12.0, 0.45)

		# ---------------- HERO YUKIHIME (FROST EMPRESS — v1.2.4 UPGRADED CRYSTALLINE VFX) ----------------
		"hero_yukihime_slash":
			# Dual-layered razor frost crescent + glittering ice shards + cold mist burst
			_spawn_slash_arc(pos + Vector3(0.0, 1.18, 0.0), Color(0.84, 0.98, 1.0), 3.45, 0.34, 8.2)
			_spawn_slash_arc(pos + Vector3(0.0, 1.05, 0.0), Color(0.32, 0.84, 1.0), 2.75, 0.28, -6.5)
			_spawn_starburst(pos + Vector3(0.0, 1.15, 0.0), Color(0.90, 0.99, 1.0), 2.25, 0.24, 3.0)
			_spawn_particles(pos + Vector3(0.0, 1.12, 0.0), Color(0.76, 0.96, 1.0), 22, 0.65, 5.2, -3.2, 0.28, Vector3(0.0, 1.0, 0.0), 0.52, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 0.95, 0.0), Color(0.88, 0.97, 1.0), 10, 0.70, 2.4, 0.8, 0.45, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 1.6, 0.0), Color(0.55, 0.92, 1.0), 5.6, 9.5, 0.32)

		"hero_yukihime_lance":
			var start_p := pos + Vector3(0.0, 1.25, 0.0)
			var tip_pos := pos + Vector3(sin(attacker_yaw) * 14.0, 1.05, cos(attacker_yaw) * 14.0)
			var parts := detail.split("|")
			if parts.size() >= 2:
				var tx := float(parts[0])
				var tz := float(parts[1])
				var ty: float = float(_terrain_sampler.call(tx, tz)) if _terrain_sampler.is_valid() else pos.y
				tip_pos = Vector3(tx, ty + 1.05, tz)
			spawn_yukihime_frost_spear(start_p, tip_pos)
			var steps := 9
			for si in range(steps + 1):
				var t := float(si) / float(steps)
				var sp := start_p.lerp(tip_pos, t)
				_spawn_starburst(sp, Color(0.84, 0.98, 1.0), 1.95, 0.42, 3.1)
				_spawn_particles(sp, Color(0.60, 0.94, 1.0), 12, 0.55, 4.4, -1.8, 0.30, Vector3(0.0, 1.0, 0.0), 0.60, ParticleKind.SHARD)
				if si % 2 == 0:
					_spawn_ring(Vector3(sp.x, sp.y - 0.85, sp.z), Color(0.62, 0.94, 1.0), 0.35, 2.5, 0.44, 2.6, _tex_enso_ring, 4.5 if si % 4 == 0 else -4.5)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(0.58, 0.94, 1.0), 0.6, 4.8, 0.54, 2.8, _tex_solar_mandala, 4.2)
			_spawn_ring(Vector3(tip_pos.x, tip_pos.y - 0.85, tip_pos.z), Color(0.84, 0.99, 1.0), 0.5, 4.2, 0.52, 3.0, _tex_enso_ring, -5.0)
			_spawn_light(pos.lerp(tip_pos, 0.45), Color(0.60, 0.94, 1.0), 10.5, 16.0, 0.62)
			_spawn_ono(pos + Vector3(0.0, 2.8, 0.0), "氷槍!", Color(0.82, 0.98, 1.0), Color(0.28, 0.72, 0.98), 1.38, 0.98)

		"hero_yukihime_ward":
			# Empress Frost Prism Shield: layered crystalline mandala + rising icy pillar shimmer + snow petals
			_spawn_energy_pillar(pos, 5.2, Color(0.84, 0.98, 1.0), Color(0.32, 0.84, 1.0), 1.85, 0.75)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(0.62, 0.95, 1.0), 0.6, 8.6, 0.84, 2.9, _tex_enso_ring, -3.8)
			_spawn_ring(pos + Vector3(0.0, 0.38, 0.0), Color(0.92, 0.99, 1.0), 0.50, 7.2, 0.74, 2.7, _tex_solar_mandala, 4.5, 0.38)
			_spawn_ring(pos + Vector3(0.0, 0.60, 0.0), Color(0.45, 0.88, 1.0), 0.38, 5.6, 0.62, 2.5, _tex_enso_ring, -5.2, 0.62)
			_spawn_particles(pos + Vector3(0.0, 1.15, 0.0), Color(0.88, 0.99, 1.0), 42, 2.8, 5.8, 0.3, 0.36, Vector3(0.0, 1.0, 0.0), 0.95, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 1.25, 0.0), Color(0.76, 0.96, 1.0), 26, 2.4, 4.2, 1.1, 0.38, Vector3(0.0, 1.0, 0.0), 0.92, ParticleKind.PETAL)
			_spawn_light(pos + Vector3(0.0, 2.2, 0.0), Color(0.68, 0.96, 1.0), 9.4, 16.0, 0.76)
			_spawn_ono(pos + Vector3(0.0, 2.95, 0.0), "氷盾!", Color(0.86, 0.99, 1.0), Color(0.32, 0.78, 1.0), 1.38, 0.98)

		"hero_yukihime_blizzard":
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(0.55, 0.92, 1.0), 0.8, 6.8, 0.86, 2.9, _tex_solar_mandala, 4.8)
			_spawn_ring(pos + Vector3(0.0, 0.36, 0.0), Color(0.88, 0.99, 1.0), 0.6, 5.8, 0.74, 2.6, _tex_enso_ring, -5.2, 0.5)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(0.86, 0.98, 1.0), 48, 4.4, 6.4, -1.8, 0.38, Vector3(0.0, 1.0, 0.0), 1.08, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 1.6, 0.0), Color(0.88, 0.97, 1.0), 24, 4.0, 3.6, 0.6, 0.78, Vector3(0.0, 1.0, 0.0), 1.20, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 2.6, 0.0), Color(0.58, 0.93, 1.0), 9.8, 16.5, 0.82)
			_spawn_ono(pos + Vector3(0.0, 3.15, 0.0), "氷嵐!", Color(0.80, 0.98, 1.0), Color(0.24, 0.68, 0.98), 1.44, 1.08)

		"hero_yukihime_zero":
			spawn_yukihime_zero_crystal(pos)
			# Ring of 6 erupting glacier spikes around the Absolute Zero epicenter!
			for zi in range(6):
				var zang := float(zi) * (TAU / 6.0)
				var sp_pos := pos + Vector3(cos(zang) * 4.4, 0.0, sin(zang) * 4.4)
				_spawn_energy_pillar(sp_pos, 5.5, Color(0.80, 0.97, 1.0), Color(0.24, 0.76, 1.0), 0.72, 1.15)
				_spawn_starburst(sp_pos + Vector3(0.0, 1.6, 0.0), Color(0.92, 0.99, 1.0), 3.4, 0.44, 3.2)
			_spawn_energy_pillar(pos, 13.0, Color(0.92, 1.0, 1.0), Color(0.28, 0.80, 1.0), 2.75, 1.48)
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(0.76, 0.97, 1.0), 0.9, 12.2, 1.10, 3.4, _tex_solar_mandala, -3.8)
			_spawn_ring(pos + Vector3(0.0, 0.34, 0.0), Color(0.92, 1.0, 1.0), 0.6, 10.6, 0.96, 3.2, _tex_enso_ring, 4.4, 0.4)
			_spawn_starburst(pos + Vector3(0.0, 1.9, 0.0), Color(0.95, 1.0, 1.0), 7.4, 0.54, 3.6)
			_spawn_particles(pos + Vector3(0.0, 1.5, 0.0), Color(0.86, 0.98, 1.0), 60, 5.4, 9.2, -2.5, 0.44, Vector3(0.0, 1.0, 0.0), 1.30, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.86, 0.97, 1.0), 26, 4.6, 4.2, 0.8, 0.92, Vector3(0.0, 1.0, 0.0), 1.35, ParticleKind.CLOUD)
			_spawn_decal(pos, _tex_crater, Vector3(15.5, 4.0, 15.5), Color(0.58, 0.92, 1.0, 0.82), 8.5)
			_spawn_light(pos + Vector3(0.0, 3.4, 0.0), Color(0.80, 0.97, 1.0), 15.0, 26.0, 1.30)
			_spawn_ono(pos + Vector3(0.0, 3.8, 0.0), "絶対零!", Color(0.96, 1.0, 1.0), Color(0.32, 0.82, 1.0), 1.62, 1.35)

		# ---------------- TROJAN RAM BOMB CART ----------------
		"ram_cart_explode":
			_spawn_starburst(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.65, 0.16), 8.2, 0.55, 3.8)
			_spawn_ring(pos + Vector3(0.0, 0.25, 0.0), Color(1.0, 0.44, 0.08), 0.7, 8.6, 0.74, 3.2, _tex_enso_ring, 3.8)
			_spawn_ring(pos + Vector3(0.0, 0.30, 0.0), Color(1.0, 0.85, 0.35), 0.4, 6.4, 0.58, 2.9, _tex_cursed_seal, -4.6)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.45, 0.10), 46, 2.2, 11.2, -9.0, 0.54, Vector3(0.0, 1.0, 0.0), 0.95, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 1.3, 0.0), Color(0.22, 0.18, 0.16), 34, 2.4, 5.2, 1.4, 1.05, Vector3(0.0, 1.0, 0.0), 1.85, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.3, 0.0), Color(0.95, 0.92, 0.85), 22, 1.8, 6.2, -2.5, 0.62, Vector3(0.0, 1.0, 0.0), 1.15, ParticleKind.CLOUD)
			# Shattered wooden wagon plank splinters + broken iron wheel fragments
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.38, 0.22, 0.12), 28, 1.6, 11.5, -13.0, 0.44, Vector3(0.0, 1.1, 0.0), 1.05, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(0.20, 0.20, 0.24), 16, 1.4, 10.0, -14.0, 0.36, Vector3(0.0, 1.0, 0.0), 0.95, ParticleKind.SHARD)
			_spawn_decal(pos, _tex_crater, Vector3(10.5, 4.5, 10.5), Color(0.10, 0.07, 0.05, 0.88), 14.0)
			_spawn_light(pos + Vector3(0.0, 3.0, 0.0), Color(1.0, 0.52, 0.14), 14.0, 26.0, 0.72)
			_spawn_ono(pos + Vector3(0.0, 3.6, 0.0), "爆轟!!", Color(1.0, 0.78, 0.22), Color(0.95, 0.20, 0.06), 1.62, 1.25)

		"ram_cart_defused":
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.88, 0.84, 0.76), 14, 0.9, 2.8, 0.4, 0.52, Vector3(0.0, 1.0, 0.0), 0.85, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 1.2, 0.0), Color(0.92, 0.80, 0.52), 3.6, 5.0, 0.30)

		# ---------------- COMBAT & WORLD EVENTS ----------------
		"iaido_crit":
			_spawn_slash_arc(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.94, 0.56), 2.45, 0.30, 7.2)
			_spawn_starburst(pos + Vector3(0.0, 1.20, 0.0), Color(1.0, 0.95, 0.62), 2.35, 0.24, 2.8)
			_spawn_particles(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.90, 0.44), 18, 0.44, 5.6, -6.5, 0.24, Vector3(0.0, 1.0, 0.0), 0.38, ParticleKind.SPARK)
			spawn_blood_spray(pos + Vector3(0.0, 1.0, 0.0), Vector3(sin(attacker_yaw), 0.55, cos(attacker_yaw)), 1.20)
			spawn_blood_decal(pos, 0.95)
			_spawn_light(pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.88, 0.40), 5.0, 9.0, 0.28)
			_spawn_ono(pos + Vector3(0.0, 2.65, 0.0), "斬!", Color(1.0, 0.96, 0.74), Color(1.0, 0.80, 0.24), 1.18, 0.88)

		"melee_hit":
			var cls_key := attacker_key if not attacker_key.is_empty() else detail
			spawn_class_strike(pos, attacker_yaw, cls_key, false)

		"arrow_fired":
			# Bowstring wind glint + crisp ivory-gold arrow launch streak & subtle release puff
			var adir := Vector3(sin(attacker_yaw), 0.26, cos(attacker_yaw)).normalized()
			var bow_p := pos + Vector3(0.0, 1.25, 0.0) + adir * 0.45
			_spawn_arrow_streak(bow_p, bow_p + adir * 2.6, Color(1.0, 0.95, 0.74), 0.17)
			_spawn_particles(bow_p, Color(1.0, 0.94, 0.70), 8, 0.24, 4.0, -3.5, 0.18, adir, 0.16, ParticleKind.SPARK)
			_spawn_particles(bow_p, Color(0.94, 0.92, 0.86), 5, 0.28, 1.8, 0.4, 0.30, adir, 0.18, ParticleKind.CLOUD)

		"fire_arrow_fired":
			var fdir := Vector3(sin(attacker_yaw), 0.22, cos(attacker_yaw)).normalized()
			var fbow := pos + Vector3(0.0, 1.25, 0.0) + fdir * 0.45
			_spawn_arrow_streak(fbow, fbow + fdir * 3.2, Color(1.0, 0.56, 0.14), 0.22)
			_spawn_particles(fbow, Color(1.0, 0.54, 0.14), 10, 0.38, 3.4, 0.8, 0.24, fdir, 0.20, ParticleKind.FLAME)
			_spawn_particles(fbow, Color(1.0, 0.88, 0.34), 10, 0.32, 4.2, -4.5, 0.19, fdir, 0.18, ParticleKind.SPARK)

		"musket_fired":
			var mdir := Vector3(sin(attacker_yaw), 0.08, cos(attacker_yaw))
			var muzzle := pos + mdir * 0.65
			_spawn_starburst(muzzle, Color(1.0, 0.74, 0.22), 1.65, 0.18, 2.7)
			_spawn_particles(muzzle, Color(1.0, 0.68, 0.20), 12, 0.26, 5.0, 0.4, 0.26, mdir, 0.18, ParticleKind.FLAME)
			_spawn_particles(muzzle + mdir * 0.25, Color(0.90, 0.88, 0.86), 14, 0.88, 2.6, 1.30, 0.58, mdir + Vector3(0.0, 0.4, 0.0), 0.28, ParticleKind.CLOUD)
			_spawn_light(muzzle + Vector3(0.0, 0.2, 0.0), Color(1.0, 0.72, 0.26), 4.8, 9.0, 0.18)

		"shuriken_fired":
			var sdir := Vector3(sin(attacker_yaw), 0.12, cos(attacker_yaw))
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(0.28, 0.96, 0.54), 8, 0.28, 3.8, -3.5, 0.17, sdir, 0.18, ParticleKind.SPARK)

		"parry_clash":
			_spawn_starburst(pos + Vector3(0.0, 1.18, 0.0), Color(1.0, 0.94, 0.68), 1.75, 0.22, 2.7)
			_spawn_particles(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.92, 0.58), 14, 0.36, 5.2, -7.8, 0.22, Vector3(0.0, 1.0, 0.0), 0.28, ParticleKind.SPARK)

		"charge_impact", "yokai_oni_slam":
			var is_oni := ev_type == "yokai_oni_slam"
			_spawn_starburst(pos + Vector3(0.0, 0.95, 0.0), Color(1.0, 0.54, 0.16), 2.4 if is_oni else 1.35, 0.26, 2.4)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.48, 0.14), 0.45, 4.6 if is_oni else 2.6, 0.42, 2.2, _tex_enso_ring, 2.0)
			_spawn_particles(pos + Vector3(0.0, 0.55, 0.0), Color(0.86, 0.74, 0.58), 16, 0.85, 3.8, 0.6, 0.62, Vector3(0.0, 1.0, 0.0), 0.85, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 0.65, 0.0), Color(1.0, 0.42, 0.16), 14, 0.55, 4.8, -8.2, 0.18, Vector3(0.0, 1.0, 0.0), 0.65, ParticleKind.SPARK)
			if is_oni:
				spawn_scorch_decal(pos, 4.2, true)
				_spawn_ono(pos + Vector3(0.0, 2.8, 0.0), "轟!", Color(1.0, 0.60, 0.18), Color(1.0, 0.30, 0.10), 1.18, 0.92)
			else:
				spawn_blood_spray(pos + Vector3(0.0, 0.95, 0.0), Vector3(sin(attacker_yaw), 0.45, cos(attacker_yaw)), 0.95)
				spawn_blood_decal(pos, 0.80)
				_spawn_ono(pos + Vector3(0.0, 2.6, 0.0), "駆!", Color(1.0, 0.56, 0.18), Color(0.95, 0.20, 0.14), 1.06, 0.86)

		"yokai_tengu_gale":
			_spawn_slash_arc(pos + Vector3(0.0, 1.3, 0.0), Color(0.38, 1.0, 0.86), 4.0, 0.40, 5.2)
			_spawn_ring(pos + Vector3(0.0, 0.25, 0.0), Color(0.32, 0.94, 0.82), 0.6, 5.8, 0.75, 2.2, _tex_enso_ring, 3.4, 0.9)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.74, 0.98, 0.92), 22, 1.1, 4.8, 1.6, 0.82, Vector3(0.0, 1.0, 0.0), 1.6, ParticleKind.CLOUD)

		"yokai_kitsune_fire":
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(0.54, 0.78, 1.0), 0.5, 4.8, 0.75, 2.3, _tex_enso_ring, -2.0)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.56, 0.84, 1.0), 36, 1.25, 4.2, 1.4, 0.62, Vector3(0.0, 1.0, 0.0), 1.2, ParticleKind.FLAME)
			_spawn_light(pos + Vector3(0.0, 2.0, 0.0), Color(0.52, 0.76, 1.0), 5.5, 12.0, 0.65)

		"yokai_kappa_grab", "yokai_kappa_bite":
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(0.22, 0.88, 0.82), 0.4, 3.8, 0.60, 2.2, _tex_enso_ring, 2.2)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.56, 0.98, 0.94), 24, 0.75, 4.4, -7.0, 0.24, Vector3(0.0, 1.0, 0.0), 0.8, ParticleKind.SPARK)

		"war_cry":
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(1.0, 0.42, 0.18), 0.8, 7.6, 0.85, 2.5, _tex_enso_ring, 2.4)
			_spawn_starburst(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.80, 0.26), 3.0, 0.34, 2.4)
			_spawn_ono(pos + Vector3(0.0, 3.0, 0.0), "喝!", Color(1.0, 0.82, 0.26), Color(0.95, 0.24, 0.16), 1.22, 0.95)

		"ozutsu_fired":
			var odir := Vector3(sin(attacker_yaw), 0.15, cos(attacker_yaw))
			var omuz := pos + odir * 1.05
			_spawn_starburst(omuz, Color(1.0, 0.64, 0.18), 3.2, 0.28, 3.0)
			_spawn_particles(omuz, Color(1.0, 0.58, 0.18), 34, 0.72, 6.4, 0.8, 0.68, odir, 0.65, ParticleKind.FLAME)
			_spawn_particles(omuz + odir * 0.35, Color(0.76, 0.72, 0.68), 28, 1.45, 3.6, 1.5, 1.05, odir + Vector3(0.0, 0.45, 0.0), 0.85, ParticleKind.CLOUD)
			_spawn_light(omuz + Vector3(0.0, 0.4, 0.0), Color(1.0, 0.58, 0.18), 8.2, 15.0, 0.42)
			_spawn_ono(pos + Vector3(0.0, 2.9, 0.0), "轟!", Color(1.0, 0.68, 0.22), Color(0.95, 0.28, 0.12), 1.28, 0.98)

		"projectile_hit":
			if "dragon_fireball" in detail:
				spawn_dragonfire_detonation(pos)
			elif detail == "cannon_explode" or "cannon_explode" in detail:
				spawn_cannon_explosion(pos)
			elif detail == "fire_bomb" or detail == "fire:fire_bomb" or "fire_bomb" in detail:
				# Vivid Okami Horoku-hiya Incendiary Bomb Explosion (Akazonae / black-powder blast!)
				var gy_fb := _sample_ground_y(pos.x, pos.z, pos.y)
				var gpos_fb := Vector3(pos.x, gy_fb, pos.z)
				_spawn_ring(gpos_fb + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.38, 0.10), 0.55, 5.6, 0.72, 2.8, _tex_enso_ring, 2.6, 0.0, true)
				_spawn_ring(gpos_fb + Vector3(0.0, 0.26, 0.0), Color(1.0, 0.82, 0.28), 0.40, 3.8, 0.54, 3.0, _tex_enso_ring, -3.0, 0.0, true)
				_spawn_starburst(gpos_fb + Vector3(0.0, 1.10, 0.0), Color(1.0, 0.44, 0.12), 4.2, 0.42, 3.1)
				_spawn_particles(gpos_fb + Vector3(0.0, 0.65, 0.0), Color(1.0, 0.46, 0.10), 48, 1.05, 7.2, -3.2, 0.74, Vector3(0.0, 1.0, 0.0), 1.35, ParticleKind.FLAME)
				_spawn_particles(gpos_fb + Vector3(0.0, 0.85, 0.0), Color(1.0, 0.88, 0.36), 34, 0.92, 9.2, -7.8, 0.28, Vector3(0.0, 1.0, 0.0), 1.20, ParticleKind.SPARK)
				_spawn_particles(gpos_fb + Vector3(0.0, 0.95, 0.0), Color(0.18, 0.15, 0.16), 26, 1.65, 3.8, 1.8, 1.12, Vector3(0.0, 1.0, 0.0), 1.45, ParticleKind.CLOUD)
				_spawn_decal(gpos_fb, _tex_scorch, Vector3(5.8, 3.6, 5.8), Color(0.24, 0.14, 0.10, 0.90), 22.0)
				_spawn_light(gpos_fb + Vector3(0.0, 2.2, 0.0), Color(1.0, 0.48, 0.12), 9.2, 18.0, 0.68)
				_spawn_ono(gpos_fb + Vector3(0.0, 3.1, 0.0), "轟!!", Color(1.0, 0.68, 0.20), Color(0.98, 0.22, 0.08), 1.38, 1.08)
			elif "boulder" in detail or "magma" in detail or "fireball" in detail:
				_spawn_starburst(pos + Vector3(0.0, 0.95, 0.0), Color(1.0, 0.54, 0.16), 3.6, 0.38, 2.8)
				_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.50, 0.16), 0.5, 5.4, 0.62, 2.5, _tex_enso_ring, 2.2)
				_spawn_particles(pos + Vector3(0.0, 0.55, 0.0), Color(1.0, 0.48, 0.12), 34, 0.92, 5.8, -4.5, 0.62, Vector3(0.0, 1.0, 0.0), 0.95, ParticleKind.FLAME)
				_spawn_particles(pos + Vector3(0.0, 0.75, 0.0), Color(0.26, 0.22, 0.22), 24, 1.35, 3.4, 1.4, 0.96, Vector3(0.0, 1.0, 0.0), 1.1, ParticleKind.CLOUD)
				_spawn_light(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.50, 0.14), 7.2, 14.0, 0.45)
				spawn_scorch_decal(pos, 5.2, true)
				_spawn_ono(pos + Vector3(0.0, 2.9, 0.0), "轟!", Color(1.0, 0.60, 0.18), Color(1.0, 0.30, 0.10), 1.24, 0.95)
			elif "shuriken" in detail:
				_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.24, 0.96, 0.44), 14, 0.55, 3.8, -4.0, 0.22, Vector3(0.0, 1.0, 0.0), 0.45, ParticleKind.SPARK)
				_spawn_particles(pos + Vector3(0.0, 0.85, 0.0), Color(0.22, 0.62, 0.34), 10, 0.72, 2.2, 0.8, 0.52, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.CLOUD)
			elif "musket" in detail:
				_spawn_particles(pos + Vector3(0.0, 0.95, 0.0), Color(0.92, 0.88, 0.82), 10, 0.55, 2.8, 0.6, 0.44, Vector3(0.0, 1.0, 0.0), 0.35, ParticleKind.CLOUD)
				spawn_blood_spray(pos + Vector3(0.0, 0.95, 0.0), Vector3(0.0, 0.8, 0.0), 0.85)
			elif "spirit" in detail or "solar" in detail:
				spawn_yamabushi_lotus_impact(pos)
			elif "fire" in detail or "flame" in detail:
				# Flaming arrow hit: crisp ignition flash + flame tongues + bright sparks
				_spawn_starburst(pos + Vector3(0.0, 0.92, 0.0), Color(1.0, 0.62, 0.18), 1.55, 0.20, 2.6)
				_spawn_particles(pos + Vector3(0.0, 0.70, 0.0), Color(1.0, 0.54, 0.14), 16, 0.54, 4.4, -4.8, 0.36, Vector3(0.0, 1.0, 0.0), 0.52, ParticleKind.FLAME)
				_spawn_particles(pos + Vector3(0.0, 0.82, 0.0), Color(1.0, 0.88, 0.44), 14, 0.42, 4.8, -7.2, 0.22, Vector3(0.0, 1.0, 0.0), 0.42, ParticleKind.SPARK)
			else:
				# Standard arrow hit: crisp clash glint + tumbling wood/fleck chips + bright impact sparks
				_spawn_starburst(pos + Vector3(0.0, 0.95, 0.0), Color(1.0, 0.92, 0.60), 1.38, 0.18, 2.4)
				_spawn_particles(pos + Vector3(0.0, 0.88, 0.0), Color(0.86, 0.66, 0.38), 9, 0.56, 3.8, -11.5, 0.15, Vector3(0.0, 1.0, 0.0), 0.32, ParticleKind.SHARD)
				_spawn_particles(pos + Vector3(0.0, 0.92, 0.0), Color(1.0, 0.90, 0.50), 12, 0.38, 4.8, -7.5, 0.22, Vector3(0.0, 1.0, 0.0), 0.36, ParticleKind.SPARK)

		"wood_chop":
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.82, 0.60, 0.32), 8, 0.62, 3.2, -11.5, 0.16, Vector3(0.0, 1.0, 0.0), 0.28, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.94, 0.78, 0.46), 6, 0.38, 2.8, -8.5, 0.16, Vector3(0.0, 1.0, 0.0), 0.22, ParticleKind.SPARK)

		"build_hammer":
			# Tactile carpenter strike: tumbling timber wood chips + warm golden hammer sparks + pale sawdust puff!
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.84, 0.62, 0.34), 10, 0.68, 3.5, -11.5, 0.17, Vector3(0.0, 1.0, 0.0), 0.28, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 1.02, 0.0), Color(1.0, 0.84, 0.36), 8, 0.42, 4.2, -9.2, 0.18, Vector3(0.0, 1.0, 0.0), 0.22, ParticleKind.SPARK)
			_spawn_particles(pos + Vector3(0.0, 0.96, 0.0), Color(0.90, 0.82, 0.66), 5, 0.64, 1.6, 0.35, 0.44, Vector3(0.0, 1.0, 0.0), 0.28, ParticleKind.CLOUD)

		"mine_hit":
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.48, 0.46, 0.50), 7, 0.60, 3.2, -11.5, 0.15, Vector3(0.0, 1.0, 0.0), 0.26, ParticleKind.SHARD)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(1.0, 0.88, 0.34), 11, 0.44, 3.8, -8.0, 0.20, Vector3(0.0, 1.0, 0.0), 0.30, ParticleKind.SPARK)

		"tree_fell":
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.56, 0.78, 0.38), 26, 1.25, 3.2, -2.2, 0.34, Vector3(0.0, 1.0, 0.0), 1.5, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 0.5, 0.0), Color(0.84, 0.76, 0.62), 12, 1.05, 2.4, 0.4, 0.74, Vector3(0.0, 1.0, 0.0), 1.4, ParticleKind.CLOUD)

		"building_complete":
			spawn_construction_complete_burst(pos, 3.0)

		"under_attack":
			# Urgent local-player under-attack comic warning (throttled strictly to once per 3.0s!)
			if (ev_team < 0 or ev_team == local_team) and not _ono_cooldowns.has("警!"):
				_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(1.0, 0.16, 0.14), 1.0, 6.5, 1.05, 2.8, _tex_enso_ring, 2.2)
				_spawn_ring(pos + Vector3(0.0, 0.34, 0.0), Color(1.0, 0.78, 0.22), 0.6, 4.2, 0.78, 2.5, _tex_enso_ring, -2.6, 0.25)
				_spawn_energy_pillar(pos + Vector3(0.0, 0.15, 0.0), 11.5, Color(1.0, 0.92, 0.56), Color(1.0, 0.16, 0.14), 0.30, 0.62)
				_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.24, 0.16), 18, 0.72, 5.2, 2.2, 0.26, Vector3(0.0, 1.0, 0.0), 1.2, ParticleKind.SPARK)
				_spawn_light(pos + Vector3(0.0, 2.8, 0.0), Color(1.0, 0.20, 0.16), 6.0, 18.0, 0.65)
				_spawn_ono(pos + Vector3(0.0, 3.6, 0.0), "警!", Color(1.0, 0.20, 0.16), Color(1.0, 0.86, 0.22), 1.45, 1.35, 3.0)

		"enemy_spotted":
			if ev_team < 0 or ev_team == local_team:
				spawn_enemy_spotted(pos, detail == "major" or detail == "hero" or detail == "boss")

		"building_destroyed":
			if detail == "farm_depleted":
				# Gentle harvest depletion: soft golden rice-stalk chaff & earth dust puff (no fire/crater!)
				_spawn_particles(pos + Vector3(0.0, 0.45, 0.0), Color(0.92, 0.78, 0.36), 24, 1.35, 2.8, -1.6, 0.36, Vector3(0.0, 1.0, 0.0), 2.2, ParticleKind.PETAL)
				_spawn_particles(pos + Vector3(0.0, 0.35, 0.0), Color(0.84, 0.76, 0.60), 16, 1.40, 1.8, 0.45, 0.78, Vector3(0.0, 1.0, 0.0), 2.4, ParticleKind.CLOUD)
			else:
				_spawn_starburst(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.50, 0.14), 5.0, 0.48, 2.7)
				_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(1.0, 0.38, 0.10), 1.0, 10.0, 1.15, 2.6, _tex_enso_ring, 1.5)
				_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.46, 0.12), 70, 1.55, 6.0, -2.0, 0.78, Vector3(0.0, 1.0, 0.0), 2.6, ParticleKind.FLAME)
				_spawn_particles(pos + Vector3(0.0, 1.8, 0.0), Color(0.22, 0.19, 0.22), 48, 2.35, 3.6, 1.9, 1.35, Vector3(0.0, 1.0, 0.0), 2.5, ParticleKind.CLOUD)
				_spawn_light(pos + Vector3(0.0, 4.0, 0.0), Color(1.0, 0.42, 0.10), 10.5, 26.0, 1.25)
				spawn_scorch_decal(pos, 8.8, true)

		"age_up", "hero_summoned", "hero_level_up":
			_spawn_energy_pillar(pos + Vector3(0.0, 0.15, 0.0), 18.5, Color(1.0, 0.90, 0.44), Color(1.0, 0.68, 0.24), 0.76, 1.15)
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.84, 0.32), 1.0, 11.8, 1.38, 2.6, _tex_enso_ring, 1.4)
			_spawn_ring(pos + Vector3(0.0, 0.32, 0.0), Color(1.0, 0.94, 0.56), 0.9, 8.6, 1.15, 2.3, _tex_solar_mandala, -1.6)
			_spawn_particles(pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.78, 0.88), 75, 2.2, 4.4, 1.5, 0.42, Vector3(0.0, 1.0, 0.0), 3.4, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 1.3, 0.0), Color(1.0, 0.97, 0.84), 26, 2.1, 3.4, 1.6, 0.56, Vector3(0.0, 1.0, 0.0), 2.8, ParticleKind.OFUDA)
			_spawn_light(pos + Vector3(0.0, 5.0, 0.0), Color(1.0, 0.86, 0.42), 9.5, 26.0, 1.45)
			if ev_type != "hero_level_up":
				_spawn_ono(pos + Vector3(0.0, 3.8, 0.0), "降臨!", Color(1.0, 0.94, 0.48), Color(1.0, 0.70, 0.20), 1.38, 1.25)

		"unit_died":
			spawn_blood_spray(pos + Vector3(0.0, 0.80, 0.0), Vector3(0.0, 1.0, 0.0), 0.95)
			spawn_blood_decal(pos, 0.78)
			_spawn_particles(pos + Vector3(0.0, 0.85, 0.0), Color(0.16, 0.14, 0.20), 10, 0.95, 1.8, 1.0, 0.48, Vector3(0.0, 1.0, 0.0), 0.45, ParticleKind.CLOUD)

		"smoke_dash", "shinobi_stealth":
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.36, 0.34, 0.52), 0.4, 3.4, 0.55, 1.5, _tex_enso_ring, 2.6)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.78, 0.76, 0.86), 24, 1.05, 2.8, 1.1, 0.88, Vector3(0.0, 1.0, 0.0), 0.85, ParticleKind.CLOUD)

		"heal_pulse", "amaterasu_blessing", "sunmo_gift":
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.45, 1.0, 0.68), 0.6, 6.4, 0.90, 2.2, _tex_enso_ring, 1.4)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.84, 1.0, 0.88), 28, 1.35, 2.6, 1.4, 0.36, Vector3(0.0, 1.0, 0.0), 1.5, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(0.62, 1.0, 0.76), 18, 1.1, 2.4, 1.6, 0.22, Vector3(0.0, 1.0, 0.0), 1.2, ParticleKind.SPARK)

		"quest_completed", "treasure_claimed":
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.88, 0.38), 0.8, 8.2, 1.1, 2.3, _tex_enso_ring, 1.6)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.80, 0.90), 42, 1.8, 3.8, 1.4, 0.38, Vector3(0.0, 1.0, 0.0), 2.4, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.92, 0.44), 30, 1.2, 4.4, 1.2, 0.26, Vector3(0.0, 1.0, 0.0), 2.0, ParticleKind.SPARK)

		"shumon_raid":
			_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(0.88, 0.12, 0.18), 1.2, 11.5, 1.25, 2.4, _tex_enso_ring, -1.8)
			_spawn_decal(pos, _tex_cursed_seal, Vector3(10.0, 4.0, 10.0), Color(0.90, 0.16, 0.22, 0.82), 14.0)
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.26, 0.12, 0.18), 32, 1.6, 3.6, 1.4, 1.0, Vector3(0.0, 1.0, 0.0), 3.0, ParticleKind.CLOUD)


func spawn_brush_sunrise(pos: Vector3) -> void:
	# 1. Triple concentric hand-brushed solar ground rings (16.5m Sun Gold #ffb838, 11.5m vermilion-amber, 6.5m ivory-gold core)
	_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.722, 0.220), 1.6, 16.5, 1.95, 2.8, _tex_enso_ring, 0.92, 0.0, false)
	_spawn_ring(pos + Vector3(0.0, 0.30, 0.0), Color(1.0, 0.440, 0.140), 1.2, 11.5, 1.65, 2.6, _tex_solar_mandala, -1.35, 0.24, false)
	_spawn_ring(pos + Vector3(0.0, 0.42, 0.0), Color(1.0, 0.960, 0.780), 0.9, 6.5, 1.35, 3.2, _tex_solar_mandala, 2.10, 0.36, true)

	# 2. Dramatic vertical golden sunburst light shafts / rays + radiant solar starburst flash
	_spawn_energy_pillar(pos + Vector3(0.0, 0.12, 0.0), 28.0, Color(1.0, 0.95, 0.68), Color(1.0, 0.72, 0.20), 1.80, 1.65)
	for shaft_i in range(3):
		var a := float(shaft_i) * (TAU / 3.0) + 0.38
		var off := Vector3(cos(a) * 2.8, 0.12, sin(a) * 2.8)
		_spawn_energy_pillar(pos + off, 21.5, Color(1.0, 0.88, 0.48), Color(1.0, 0.52, 0.14), 0.78, 1.25)
	_spawn_starburst(pos + Vector3(0.0, 2.2, 0.0), Color(1.0, 0.86, 0.34), 7.0, 0.72, 3.0)

	# 3. Rising solar flare embers, sakura blossom petals & fluttering Ofuda talismans
	_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.82, 0.26), 95, 2.1, 6.6, 2.2, 0.30, Vector3(0.0, 1.0, 0.0), 5.6, ParticleKind.SPARK)
	_spawn_particles(pos + Vector3(0.0, 1.3, 0.0), Color(1.0, 0.78, 0.86), 115, 2.6, 5.2, 1.4, 0.44, Vector3(0.0, 1.0, 0.0), 6.4, ParticleKind.PETAL)
	_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.96, 0.82), 36, 2.3, 4.0, 1.6, 0.56, Vector3(0.0, 1.0, 0.0), 4.8, ParticleKind.OFUDA)
	_spawn_light(pos + Vector3(0.0, 5.5, 0.0), Color(1.0, 0.84, 0.42), 11.5, 34.0, 1.85)
	_spawn_decal(pos, _tex_solar_mandala, Vector3(16.5, 4.0, 16.5), Color(1.0, 0.80, 0.30, 0.76), 12.0)

	# 4. 6 white-crimson origami cranes spiraling skyward from cast center!
	_spawn_origami_cranes(pos, 6)

	# 5. Bold 日輪!! manga onomatopoeia popup!
	_spawn_ono(pos + Vector3(0.0, 4.4, 0.0), "日輪!!", Color(1.0, 0.94, 0.46), Color(1.0, 0.46, 0.14), 1.55, 1.55)


func spawn_sacred_site_captured_burst(pos: Vector3, team_col: Color = Color(1.0, 0.78, 0.24)) -> void:
	# Deduplicate within 1.0s per shrine bucket so state-transition fallback never doubles up with sim event!
	var bucket := Vector2i(roundi(pos.x / 6.0), roundi(pos.z / 6.0))
	if _sacred_capture_burst_times.has(bucket):
		var prev_t: float = float(_sacred_capture_burst_times[bucket])
		if (_elapsed_time - prev_t) < 1.0:
			return
	_sacred_capture_burst_times[bucket] = _elapsed_time

	var gold_tint := team_col.lerp(Color(1.0, 0.82, 0.28), 0.55)
	_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), gold_tint, 1.4, 11.2, 1.55, 2.6, _tex_enso_ring, 1.1)
	_spawn_ring(pos + Vector3(0.0, 0.36, 0.0), Color(1.0, 0.92, 0.52), 1.0, 8.2, 1.35, 2.4, _tex_solar_mandala, -1.45, 0.24)
	_spawn_energy_pillar(pos + Vector3(0.0, 0.15, 0.0), 20.0, Color(1.0, 0.92, 0.52), gold_tint, 0.92, 1.20)
	_spawn_particles(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.76, 0.86), 88, 2.3, 4.6, 1.4, 0.42, Vector3(0.0, 1.0, 0.0), 4.8, ParticleKind.PETAL)
	_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.88, 0.36), 54, 1.6, 5.4, 1.8, 0.28, Vector3(0.0, 1.0, 0.0), 4.0, ParticleKind.SPARK)
	_spawn_particles(pos + Vector3(0.0, 1.3, 0.0), Color(1.0, 0.97, 0.84), 24, 2.0, 3.4, 1.6, 0.54, Vector3(0.0, 1.0, 0.0), 3.6, ParticleKind.OFUDA)
	_spawn_light(pos + Vector3(0.0, 5.2, 0.0), Color(1.0, 0.84, 0.38), 9.5, 28.0, 1.55)
	_spawn_ono(pos + Vector3(0.0, 4.0, 0.0), "神域!", Color(1.0, 0.94, 0.46), Color(1.0, 0.66, 0.16), 1.42, 1.35)


func spawn_sacred_site_ambient(pos: Vector3, tint: Color, is_capturing: bool) -> void:
	if is_capturing:
		var spark_col := tint.lerp(Color(1.0, 0.88, 0.38), 0.55)
		_spawn_particles(pos + Vector3(0.0, 0.95, 0.0), spark_col, 6, 1.45, 2.6, 1.45, 0.24, Vector3(0.0, 1.0, 0.0), 3.0, ParticleKind.SPARK)
		_spawn_particles(pos + Vector3(0.0, 1.35, 0.0), Color(1.0, 0.78, 0.88), 4, 1.85, 2.0, 0.95, 0.34, Vector3(0.0, 1.0, 0.0), 3.4, ParticleKind.PETAL)
	else:
		_spawn_particles(pos + Vector3(0.0, 1.10, 0.0), Color(1.0, 0.90, 0.46), 4, 1.95, 1.35, 0.72, 0.22, Vector3(0.0, 1.0, 0.0), 3.4, ParticleKind.SPARK)
		_spawn_particles(pos + Vector3(0.0, 1.55, 0.0), Color(1.0, 0.80, 0.90), 3, 2.15, 1.20, 0.48, 0.32, Vector3(0.0, 1.0, 0.0), 3.8, ParticleKind.PETAL)


func _spawn_origami_cranes(center: Vector3, count: int = 6) -> void:
	if _origami_crane_pool.is_empty():
		return
	var base_phase := randf_range(0.0, TAU)
	for i in range(count):
		var slot: Dictionary = _origami_crane_pool[_origami_crane_cursor]
		_origami_crane_cursor = (_origami_crane_cursor + 1) % _origami_crane_pool.size()
		var root: Node3D = slot["root"]
		var ang0 := base_phase + (float(i) / float(maxi(1, count))) * TAU
		var r0 := 1.45 + float(i % 2) * 0.65
		var r1 := 8.8 + float(i % 3) * 1.4
		var h_gain := 13.5 + float(i % 3) * 1.8
		var dur := 2.65 + float(i % 2) * 0.35
		root.position = center + Vector3(cos(ang0) * r0, 0.85 + float(i) * 0.18, sin(ang0) * r0)
		root.scale = Vector3.ONE * 0.45
		root.visible = true
		slot["origin"] = center
		slot["angle0"] = ang0
		slot["r0"] = r0
		slot["r1"] = r1
		slot["h0"] = 0.85 + float(i) * 0.18
		slot["h_gain"] = h_gain
		slot["spin"] = 1.85 + float(i % 2) * 0.28
		slot["flap_phase"] = float(i) * 1.05
		slot["life"] = dur
		slot["max_life"] = dur


func sync_solar_reveals(beacons: Array, terrain_sampler: Callable = Callable(), delta: float = 0.016, local_team: int = -1) -> void:
	if terrain_sampler.is_valid():
		_terrain_sampler = terrain_sampler
	var active_ids: Dictionary = {}
	var pulse_t := _elapsed_time
	for b in beacons:
		if not (b is Dictionary):
			continue
		var bid: int = int(b.get("id", -1))
		if bid < 0:
			continue
		# Hide enemy team's Solar Reveal Beacon ground halo (keep local team & QA preview team < 0 visible!)
		var b_team: int = int(b.get("team", -1))
		if local_team >= 0 and b_team >= 0 and b_team != local_team:
			continue
		var time_rem: float = float(b.get("time_remaining", 0.0))
		if time_rem <= 0.02:
			continue
		active_ids[bid] = true
		var bx: float = float(b.get("x", 0.0))
		var bz: float = float(b.get("z", 0.0))
		var brad: float = clampf(float(b.get("radius", 20.0)), 6.0, 32.0)
		var by: float = float(b.get("y", terrain_sampler.call(bx, bz) if terrain_sampler.is_valid() else 0.0))

		var rec: Dictionary
		if _solar_reveal_nodes.has(bid):
			rec = _solar_reveal_nodes[bid]
		else:
			rec = _create_solar_reveal_visual()
			add_child(rec["root"])
			_solar_reveal_nodes[bid] = rec

		var root: Node3D = rec["root"]
		root.position = Vector3(bx, by + 0.18, bz)

		var fade := clampf(time_rem / 2.2, 0.0, 1.0)
		var pulse := 0.88 + 0.12 * sin(pulse_t * 3.6 + float(bid) * 1.3)
		var outer_ring: MeshInstance3D = rec["outer_ring"]
		var inner_mandala: MeshInstance3D = rec["inner_mandala"]
		var outer_mat: ShaderMaterial = rec["outer_mat"]
		var inner_mat: ShaderMaterial = rec["inner_mat"]

		outer_ring.scale = Vector3(brad, 1.0, brad)
		outer_ring.rotate_y(delta * 0.28)
		outer_mat.set_shader_parameter("tint_color", Color(1.0, 0.76, 0.24, 0.42 * fade * pulse))
		outer_mat.set_shader_parameter("hdr_boost", 1.75)

		var inner_r := brad * 0.56
		inner_mandala.scale = Vector3(inner_r, 1.0, inner_r)
		inner_mandala.rotate_y(-delta * 0.52)
		inner_mat.set_shader_parameter("tint_color", Color(1.0, 0.90, 0.48, 0.34 * fade * pulse))
		inner_mat.set_shader_parameter("hdr_boost", 1.95)

	for bid in _solar_reveal_nodes.keys():
		if not active_ids.has(bid):
			var old_rec: Dictionary = _solar_reveal_nodes[bid]
			_unregister_ground_ring_mat(old_rec.get("outer_mat"))
			_unregister_ground_ring_mat(old_rec.get("inner_mat"))
			var old_root: Node3D = old_rec["root"]
			if is_instance_valid(old_root):
				old_root.queue_free()
			_solar_reveal_nodes.erase(bid)


func sync_tsunami_waves(waves: Array, terrain_sampler: Callable = Callable(), delta: float = 0.016) -> void:
	if terrain_sampler.is_valid():
		_terrain_sampler = terrain_sampler
	var active_ids: Dictionary = {}
	for w in waves:
		if not (w is Dictionary):
			continue
		var wid: int = int(w.get("id", -1))
		if wid < 0:
			continue
		active_ids[wid] = true
		var wpos: Vector3 = w.get("pos", Vector3.ZERO)
		var dir_x: float = float(w.get("dir_x", 0.0))
		var dir_z: float = float(w.get("dir_z", 1.0))
		var width: float = clampf(float(w.get("width", 12.2)), 4.5, 16.0)
		var age: float = float(w.get("age", 0.0))
		var max_life: float = maxf(0.2, float(w.get("max_life", 1.4)))
		var is_blood: bool = bool(w.get("is_blood", false))
		var life_t := clampf(age / max_life, 0.0, 1.0)
		var fade := 1.0 if life_t < 0.72 else clampf((1.0 - life_t) / 0.28, 0.0, 1.0)

		var rec: Dictionary
		if _tsunami_nodes.has(wid):
			rec = _tsunami_nodes[wid]
		else:
			rec = _create_tsunami_wave_visual(width)
			add_child(rec["root"])
			_tsunami_nodes[wid] = rec

		var root: Node3D = rec["root"]
		var gy: float = _terrain_sampler.call(wpos.x, wpos.z) if _terrain_sampler.is_valid() else wpos.y
		root.position = Vector3(wpos.x, gy + 0.05, wpos.z)
		root.rotation.y = atan2(dir_x, dir_z)
		var sc_arch := lerpf(0.72, 1.12, minf(1.0, life_t * 3.2))
		root.scale = Vector3(width / 12.2, sc_arch * (0.45 + 0.55 * fade), sc_arch)
		var wmat: ShaderMaterial = rec["wave_mat"]
		wmat.set_shader_parameter("alpha_fade", fade)
		wmat.set_shader_parameter("blood_mode", 1.0 if is_blood else 0.0)
		rec["spray_t"] = float(rec.get("spray_t", 0.0)) - delta
		if float(rec["spray_t"]) <= 0.0:
			rec["spray_t"] = 0.07
			var sp_col: Color = Color(0.98, 0.22, 0.24) if is_blood else Color(0.84, 0.97, 1.0)
			_spawn_particles(Vector3(wpos.x, gy + 2.8, wpos.z), sp_col, 8, width * 0.42, 5.2, -5.8, 0.34, Vector3(dir_x * 0.55, 1.0, dir_z * 0.55), 0.48, ParticleKind.SPARK)

	for wid in _tsunami_nodes.keys():
		if not active_ids.has(wid):
			var old_rec: Dictionary = _tsunami_nodes[wid]
			var old_root: Node3D = old_rec["root"]
			if is_instance_valid(old_root):
				old_root.queue_free()
			_tsunami_nodes.erase(wid)


func _create_tsunami_wave_visual(_width: float) -> Dictionary:
	# Colossal curling 3D Hokusai Great Wave (5.6m tall x 12.2m wide barrel + overhanging curling crest!)
	var root := Node3D.new()
	root.name = "TanzenTsunamiWave"
	var wmat := ShaderMaterial.new()
	wmat.shader = SHADER_TANZEN_TSUNAMI_WAVE
	wmat.set_shader_parameter("blood_mode", 0.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x_segs := 20
	var v_segs := 14
	var half_w := 6.1
	for ix in range(x_segs):
		var u0 := float(ix) / float(x_segs)
		var u1 := float(ix + 1) / float(x_segs)
		var x0 := (u0 - 0.5) * 2.0 * half_w
		var x1 := (u1 - 0.5) * 2.0 * half_w
		var taper0 := 1.0 - 0.32 * pow(absf(u0 * 2.0 - 1.0), 2.2)
		var taper1 := 1.0 - 0.32 * pow(absf(u1 * 2.0 - 1.0), 2.2)
		var claw0 := 0.45 * sin(u0 * PI * 7.0) * taper0
		var claw1 := 0.45 * sin(u1 * PI * 7.0) * taper1
		for iv in range(v_segs):
			var v0 := float(iv) / float(v_segs)
			var v1 := float(iv + 1) / float(v_segs)
			var p00 := _eval_tsunami_profile(x0, v0, taper0, claw0)
			var p10 := _eval_tsunami_profile(x1, v0, taper1, claw1)
			var p11 := _eval_tsunami_profile(x1, v1, taper1, claw1)
			var p01 := _eval_tsunami_profile(x0, v1, taper0, claw0)
			st.set_uv(Vector2(u0, 1.0 - v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, 1.0 - v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, 1.0 - v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, 1.0 - v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, 1.0 - v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, 1.0 - v1)); st.add_vertex(p01)
	st.generate_normals()
	var wave_mi := MeshInstance3D.new()
	wave_mi.mesh = st.commit()
	wave_mi.material_override = wmat
	wave_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave_mi.extra_cull_margin = 6.0
	root.add_child(wave_mi)
	return { "root": root, "wave_mi": wave_mi, "wave_mat": wmat, "spray_t": 0.0 }


func _eval_tsunami_profile(x: float, v: float, taper: float, claw: float) -> Vector3:
	# Cross-section curve from back trough (v=0) up steep wall -> overhanging curl (v=0.78) -> foaming claw tip (v=1.0)
	var ang := v * PI * 1.18
	var y := (sin(ang * 0.72) * 5.25 + maxf(0.0, v - 0.75) * claw * 1.1) * taper
	var z := -1.85 + pow(v, 0.75) * 3.15 + maxf(0.0, v - 0.62) * 2.45 * (1.0 - (v - 0.62) * 0.7)
	return Vector3(x, maxf(0.0, y), z)


func sync_blizzard_zones(zones: Array, terrain_sampler: Callable = Callable(), delta: float = 0.016) -> void:
	if terrain_sampler.is_valid():
		_terrain_sampler = terrain_sampler
	var active_ids: Dictionary = {}
	var pulse_t := _elapsed_time
	for bz in zones:
		if not (bz is Dictionary):
			continue
		var zid: int = int(bz.get("id", -1))
		if zid < 0:
			continue
		var rem: float = float(bz.get("time_remaining", 0.0))
		if rem <= 0.02:
			continue
		active_ids[zid] = true
		var zpos: Vector3 = bz.get("pos", Vector3.ZERO)
		var rad: float = clampf(float(bz.get("radius", 5.5)), 2.5, 12.0)
		var gy: float = _terrain_sampler.call(zpos.x, zpos.z) if _terrain_sampler.is_valid() else zpos.y

		var rec: Dictionary
		if _blizzard_nodes.has(zid):
			rec = _blizzard_nodes[zid]
		else:
			rec = _create_blizzard_zone_visual()
			add_child(rec["root"])
			_blizzard_nodes[zid] = rec

		var root: Node3D = rec["root"]
		root.position = Vector3(zpos.x, gy + 0.18, zpos.z)
		var fade := clampf(rem / 1.1, 0.0, 1.0)
		var pulse := 0.88 + 0.12 * sin(pulse_t * 5.2 + float(zid))
		var outer_ring: MeshInstance3D = rec["outer_ring"]
		var inner_ring: MeshInstance3D = rec["inner_ring"]
		var outer_mat: ShaderMaterial = rec["outer_mat"]
		var inner_mat: ShaderMaterial = rec["inner_mat"]

		outer_ring.scale = Vector3(rad, 1.0, rad)
		outer_ring.rotate_y(delta * 1.45)
		outer_mat.set_shader_parameter("tint_color", Color(0.62, 0.93, 1.0, 0.56 * fade * pulse))
		outer_mat.set_shader_parameter("hdr_boost", 2.05)

		inner_ring.scale = Vector3(rad * 0.62, 1.0, rad * 0.62)
		inner_ring.rotate_y(-delta * 2.15)
		inner_mat.set_shader_parameter("tint_color", Color(0.90, 0.99, 1.0, 0.45 * fade * pulse))
		inner_mat.set_shader_parameter("hdr_boost", 2.20)

		var v_meshes: Array = rec.get("vortex_meshes", [])
		var v_mats: Array = rec.get("vortex_mats", [])
		for vi in range(v_meshes.size()):
			var vmi: MeshInstance3D = v_meshes[vi]
			var vmat: StandardMaterial3D = v_mats[vi]
			var dir_s := 1.0 if (vi % 2 == 0) else -1.0
			vmi.rotate_y(delta * dir_s * (2.6 + float(vi) * 0.75))
			var vsc := rad * (0.42 + float(vi) * 0.20)
			vmi.scale = Vector3(vsc, 1.0 + 0.08 * sin(pulse_t * 3.8 + float(vi)), vsc)
			vmat.albedo_color = Color(0.76, 0.96, 1.0, (0.28 - float(vi) * 0.05) * fade * pulse)

		rec["tick_t"] = float(rec.get("tick_t", 0.0)) - delta
		if float(rec["tick_t"]) <= 0.0:
			rec["tick_t"] = 0.12
			_spawn_particles(Vector3(zpos.x, gy + 3.2, zpos.z), Color(0.86, 0.98, 1.0), 10, rad * 0.85, 4.8, -2.2, 0.34, Vector3(0.25, -0.35, 0.15), 0.52, ParticleKind.SHARD)

	for zid in _blizzard_nodes.keys():
		if not active_ids.has(zid):
			var old_rec: Dictionary = _blizzard_nodes[zid]
			_unregister_ground_ring_mat(old_rec.get("outer_mat"))
			_unregister_ground_ring_mat(old_rec.get("inner_mat"))
			var old_root: Node3D = old_rec["root"]
			if is_instance_valid(old_root):
				old_root.queue_free()
			_blizzard_nodes.erase(zid)


func _create_blizzard_zone_visual() -> Dictionary:
	var root := Node3D.new()
	root.name = "YukihimeBlizzardZone"
	var outer_ring := MeshInstance3D.new()
	outer_ring.mesh = _mesh_ground_quad
	outer_ring.extra_cull_margin = 4.0
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer_mat := _make_ground_ring_mat(_tex_enso_ring, true, 0.22, 3, true)
	outer_ring.material_override = outer_mat
	root.add_child(outer_ring)

	var inner_ring := MeshInstance3D.new()
	inner_ring.mesh = _mesh_ground_quad
	inner_ring.extra_cull_margin = 4.0
	inner_ring.position = Vector3(0.0, 0.08, 0.0)
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner_mat := _make_ground_ring_mat(_tex_solar_mandala, true, 0.26, 3, true)
	inner_ring.material_override = inner_mat
	root.add_child(inner_ring)

	# Towering 3D swirling Blizzard frost-vortex wind curtains (0.5m..5.5m height)
	var vortex_meshes: Array = []
	var vortex_mats: Array = []
	for vi in range(3):
		var vmi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.15 - float(vi) * 0.12
		cyl.bottom_radius = 0.72 - float(vi) * 0.06
		cyl.height = 1.65 + float(vi) * 0.75
		cyl.radial_segments = 16
		cyl.rings = 1
		cyl.cap_top = false
		cyl.cap_bottom = false
		vmi.mesh = cyl
		vmi.position = Vector3(0.0, 0.9 + float(vi) * 1.45, 0.0)
		vmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var vmat := StandardMaterial3D.new()
		vmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		vmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		vmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		vmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		vmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		vmat.albedo_texture = _tex_enso_ring
		vmat.albedo_color = Color(0.76, 0.96, 1.0, 0.26)
		vmi.material_override = vmat
		root.add_child(vmi)
		vortex_meshes.append(vmi)
		vortex_mats.append(vmat)

	return {
		"root": root,
		"outer_ring": outer_ring,
		"inner_ring": inner_ring,
		"outer_mat": outer_mat,
		"inner_mat": inner_mat,
		"vortex_meshes": vortex_meshes,
		"vortex_mats": vortex_mats,
		"tick_t": 0.0,
	}


func _create_solar_reveal_visual() -> Dictionary:
	var root := Node3D.new()
	root.name = "SolarRevealBeaconHalo"

	var outer_ring := MeshInstance3D.new()
	outer_ring.mesh = _mesh_ground_quad
	outer_ring.extra_cull_margin = 6.0
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer_mat := _make_ground_ring_mat(_tex_enso_ring, true, 0.22, 3, true)
	outer_ring.material_override = outer_mat
	root.add_child(outer_ring)

	var inner_mandala := MeshInstance3D.new()
	inner_mandala.mesh = _mesh_ground_quad
	inner_mandala.extra_cull_margin = 6.0
	inner_mandala.position = Vector3(0.0, 0.08, 0.0)
	inner_mandala.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner_mat := _make_ground_ring_mat(_tex_solar_mandala, true, 0.28, 3, true)
	inner_mandala.material_override = inner_mat
	root.add_child(inner_mandala)

	return {
		"root": root,
		"outer_ring": outer_ring,
		"inner_mandala": inner_mandala,
		"outer_mat": outer_mat,
		"inner_mat": inner_mat,
	}


func sync_persistent(lava_fissures: Array, solar_suns: Array, terrain_sampler: Callable, delta: float) -> void:
	if terrain_sampler.is_valid():
		_terrain_sampler = terrain_sampler
	# 1. Sync Persistent Lava Fissures (progressive 14-segment erupting volcanic basalt lips + molten magma trench!)
	var active_fissures: Dictionary = {}
	var pulse_t := _elapsed_time
	for f in lava_fissures:
		if not (f is Dictionary):
			continue
		var fid: int = int(f.get("id", -1))
		active_fissures[fid] = true
		var start_p: Vector3 = f.get("start", Vector3.ZERO)
		var end_p: Vector3 = f.get("end", Vector3.ZERO)
		var width: float = float(f.get("width", 2.4))
		var life: float = float(f.get("life", 1.0))
		var max_life: float = maxf(0.1, float(f.get("max_life", 5.5)))

		var rec: Dictionary
		if _fissure_nodes.has(fid):
			rec = _fissure_nodes[fid]
		else:
			rec = _create_fissure_visual(start_p, end_p, width, terrain_sampler)
			add_child(rec["root"])
			_fissure_nodes[fid] = rec

		var erupt_age: float = float(rec["erupt_age"]) + delta
		rec["erupt_age"] = erupt_age
		var erupt_dur: float = maxf(0.1, float(rec["erupt_dur"]))
		var front_t := clampf(erupt_age / erupt_dur, 0.0, 1.0)

		# Smooth cool-down & earth sink over final 1.1s of fissure lifetime
		var cool_dur := minf(max_life * 0.45, 1.1)
		var cool_t := clampf(life / maxf(0.05, cool_dur), 0.0, 1.0)
		var sink_p := 1.0 - cool_t
		var sink_ease := sink_p * sink_p
		var flicker := 0.85 + 0.15 * sin(pulse_t * 11.5 + float(fid) * 1.7) + 0.08 * cos(pulse_t * 23.0)

		var segments: Array = rec["segments"]
		for seg_v in segments:
			var seg: Dictionary = seg_v
			var seg_node: Node3D = seg["node"]
			var seg_t: float = float(seg["seg_t"])
			if not bool(seg["erupted"]):
				if front_t < seg_t:
					seg_node.visible = false
					continue
				# Exact rupture crossing frame: tear open the earth & erupt shards/sparks/flames/ash!
				seg["erupted"] = true
				seg["rise_age"] = 0.0
				seg_node.visible = true
				var wpos: Vector3 = seg["world_pos"]
				_spawn_particles(wpos + Vector3(0.0, 0.25, 0.0), Color(0.19, 0.14, 0.16), 9, 0.78, 5.4, -11.5, 0.22, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.SHARD)
				_spawn_particles(wpos + Vector3(0.0, 0.30, 0.0), Color(1.0, 0.72, 0.18), 10, 0.55, 6.2, -8.5, 0.22, Vector3(0.0, 1.0, 0.0), 0.48, ParticleKind.SPARK)
				_spawn_particles(wpos + Vector3(0.0, 0.22, 0.0), Color(1.0, 0.46, 0.10), 8, 0.68, 4.4, 0.8, 0.52, Vector3(0.0, 1.0, 0.0), 0.44, ParticleKind.FLAME)
				_spawn_particles(wpos + Vector3(0.0, 0.38, 0.0), Color(0.24, 0.19, 0.18), 6, 0.92, 2.8, 1.6, 0.72, Vector3(0.0, 1.0, 0.0), 0.58, ParticleKind.CLOUD)

			var rise_age: float = float(seg["rise_age"]) + delta
			seg["rise_age"] = rise_age
			var u := clampf(rise_age / 0.24, 0.0, 1.0)
			var sy := 1.0
			var y_off := 0.0
			if u < 0.58:
				var k := u / 0.58
				var e_out := 1.0 - pow(1.0 - k, 3.0)
				sy = lerpf(0.05, 1.28, e_out)
				y_off = lerpf(-0.55, 0.08, e_out)
			else:
				var k := (u - 0.58) / 0.42
				var s_k := k * k * (3.0 - 2.0 * k)
				sy = lerpf(1.28, 1.0, s_k)
				y_off = lerpf(0.08, 0.0, s_k)

			var final_sy := maxf(0.04, sy * lerpf(1.0, 0.08, sink_ease))
			seg_node.position.y = float(seg["base_y"]) + y_off - sink_ease * 0.52
			seg_node.scale = Vector3(1.0, final_sy, 1.0)

		# Cool molten magma seam from blazing orange-gold down to dark cooling crust
		var vein_mat: StandardMaterial3D = rec["vein_mat"]
		var hot_col := Color(2.9 * flicker, 1.24 * flicker, 0.28 * flicker, 0.98)
		var cool_col := Color(0.28, 0.07, 0.04, 0.88 * cool_t)
		vein_mat.albedo_color = cool_col.lerp(hot_col, cool_t * cool_t)

		# Travel light races along erupting crack tip during eruption, then settles smoothly at center
		var travel_light: OmniLight3D = rec["travel_light"]
		if travel_light != null:
			var root_n: Node3D = rec["root"]
			if erupt_age < erupt_dur:
				var f_start: Vector3 = rec["start_p"]
				var f_end: Vector3 = rec["end_p"]
				var tip_w := f_start.lerp(f_end, front_t)
				var tip_y: float = terrain_sampler.call(tip_w.x, tip_w.z) if terrain_sampler.is_valid() else root_n.position.y
				travel_light.position = Vector3(tip_w.x - root_n.position.x, (tip_y - root_n.position.y) + 1.55, tip_w.z - root_n.position.z)
				travel_light.light_energy = (9.6 * flicker) * cool_t
			else:
				travel_light.position = travel_light.position.lerp(Vector3(0.0, 1.85, 0.0), clampf(delta * 4.5, 0.0, 1.0))
				travel_light.light_energy = (6.4 * flicker) * cool_t

		var flames: GPUParticles3D = rec["flames"]
		if flames != null:
			flames.emitting = (front_t >= 0.78) and (cool_t > 0.24)

	for fid in _fissure_nodes.keys():
		if not active_fissures.has(fid):
			var old_rec: Dictionary = _fissure_nodes[fid]
			var old_root: Node3D = old_rec["root"]
			if is_instance_valid(old_root):
				old_root.queue_free()
			_fissure_nodes.erase(fid)

	# 2. Sync Persistent Descending Solar Suns (blazing core + sacred mandala + shimmering corona rays)
	var active_suns: Dictionary = {}
	for s in solar_suns:
		if not (s is Dictionary):
			continue
		var sid: int = int(s.get("id", -1))
		active_suns[sid] = true
		var spos: Vector3 = s.get("pos", Vector3.ZERO)
		var age: float = float(s.get("age", 0.0))
		var max_life: float = maxf(0.1, float(s.get("max_life", 2.5)))
		var detonated: bool = bool(s.get("detonated", false))

		var srec: Dictionary
		if _sun_nodes.has(sid):
			srec = _sun_nodes[sid]
		else:
			srec = _create_solar_sun_visual()
			add_child(srec["root"])
			_sun_nodes[sid] = srec

		var t := clampf(age / max_life, 0.0, 1.0)
		var ground_y: float = terrain_sampler.call(spos.x, spos.z) if terrain_sampler.is_valid() else maxf(0.0, spos.y - 5.2)
		var height := ground_y + lerpf(7.6, 3.2, t)
		var snode: Node3D = srec["root"]
		snode.position = Vector3(spos.x, height, spos.z)
		var sc := (0.58 + t * 0.36) * (1.18 if detonated else 1.0)

		var sun_body: Node3D = srec["body"]
		sun_body.scale = Vector3.ONE * sc
		var mandala: MeshInstance3D = srec["mandala"]
		mandala.rotate_y(delta * 2.2)
		var enso: MeshInstance3D = srec["enso"]
		enso.rotate_y(-delta * 3.1)
		var rays: MeshInstance3D = srec["rays"]
		rays.rotate_y(delta * 1.65)
		rays.rotate_z(delta * 0.65)
		var shimmer := 1.0 + 0.12 * sin(pulse_t * 14.0 + float(sid))
		rays.scale = Vector3.ONE * shimmer

		var flash: MeshInstance3D = srec["flash"]
		flash.scale = Vector3.ONE * (1.55 * shimmer * (1.18 if detonated else 1.0))

		var gseal: MeshInstance3D = srec["ground_seal"]
		gseal.position = Vector3(0.0, (ground_y + 0.18) - height, 0.0)
		gseal.rotate_y(delta * (1.6 + t * 2.4))
		var g_radius := lerpf(4.5, 9.5, t) * (1.25 if detonated else 1.0)
		gseal.scale = Vector3(g_radius, 1.0, g_radius)
		var gmat: ShaderMaterial = srec["ground_mat"]
		var g_boost := 1.6 + t * 1.8
		gmat.set_shader_parameter("tint_color", Color(1.0, 0.86, 0.34, clampf(0.45 + t * 0.50, 0.0, 0.95)))
		gmat.set_shader_parameter("hdr_boost", g_boost)

		var slight: OmniLight3D = srec["light"]
		slight.light_energy = (10.0 + t * 6.0) * (1.6 if detonated else 1.0)

	for sid in _sun_nodes.keys():
		if not active_suns.has(sid):
			var old_srec: Dictionary = _sun_nodes[sid]
			_unregister_ground_ring_mat(old_srec.get("ground_mat"))
			var old_s: Node3D = old_srec["root"]
			if is_instance_valid(old_s):
				old_s.queue_free()
			_sun_nodes.erase(sid)


func update(delta: float) -> void:
	_elapsed_time += delta

	# Cooldown decay for manga onomatopoeia throttle
	for key in _ono_cooldowns.keys():
		var cd: float = float(_ono_cooldowns[key]) - delta
		if cd <= 0.0:
			_ono_cooldowns.erase(key)
		else:
			_ono_cooldowns[key] = cd

	# 1. Pooled OmniLight3D flashes
	for item in _light_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var light: OmniLight3D = item["node"]
		if t <= 0.0:
			light.visible = false
		else:
			var frac := t / maxf(0.01, float(item["max_life"]))
			light.light_energy = float(item["peak"]) * frac * frac

	# 2. Pooled Hand-Brushed Enso / Mandala Rings (GPU terrain-conforming ShaderMaterial!)
	for item in _ring_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var mi: MeshInstance3D = item["node"]
		var mat: ShaderMaterial = item["mat"]
		if t <= 0.0:
			mi.visible = false
		else:
			var prog := 1.0 - (t / maxf(0.01, float(item["max_life"])))
			var ease_r := 1.0 - pow(1.0 - prog, 2.5)
			var r := lerpf(float(item["r0"]), float(item["r1"]), ease_r)
			mi.scale = Vector3(r, 1.0, r)
			mi.rotate_y(float(item["spin"]) * delta)
			var vy: float = float(item["vy"])
			if vy != 0.0:
				mi.position.y += vy * delta
			var fade_in := smoothstep(0.0, 0.08, prog)
			var fade_out := 1.0 - smoothstep(0.45, 1.0, prog)
			var alpha := fade_in * fade_out * 0.96
			var col: Color = item["color"]
			var boost: float = float(item["boost"]) * (1.0 - prog * 0.45)
			mat.set_shader_parameter("tint_color", Color(col.r, col.g, col.b, alpha))
			mat.set_shader_parameter("hdr_boost", boost)

	# 3. Pooled Curved Calligraphic Slash Arcs
	for item in _slash_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var mi: MeshInstance3D = item["node"]
		var mat: StandardMaterial3D = item["mat"]
		if t <= 0.0:
			mi.visible = false
		else:
			var prog := 1.0 - (t / maxf(0.01, float(item["max_life"])))
			var ease_s := 1.0 - pow(1.0 - prog, 3.0)
			var sc := lerpf(float(item["s0"]), float(item["s1"]), ease_s)
			mi.scale = Vector3(sc, 1.0, sc)
			mi.rotate_object_local(Vector3.UP, float(item["sweep"]) * delta)
			var fade_in := smoothstep(0.0, 0.10, prog)
			var fade_out := 1.0 - smoothstep(0.38, 1.0, prog)
			var col: Color = item["color"]
			var boost: float = 2.6 * (1.0 - prog * 0.4)
			mat.albedo_color = Color(col.r * boost, col.g * boost, col.b * boost, fade_in * fade_out * 0.98)

	# 4. Pooled 12-Point Comic Manga Starbursts
	for item in _starburst_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var mi: MeshInstance3D = item["node"]
		var mat: StandardMaterial3D = item["mat"]
		if t <= 0.0:
			mi.visible = false
		else:
			var prog := 1.0 - (t / maxf(0.01, float(item["max_life"])))
			var base_sz: float = float(item["size"])
			var sc_mult: float
			if prog < 0.22:
				var k := prog / 0.22
				sc_mult = lerpf(0.18, 1.18, 1.0 - pow(1.0 - k, 3.0))
			else:
				var k := (prog - 0.22) / 0.78
				sc_mult = lerpf(1.18, 0.85, k)
			mi.scale = Vector3.ONE * (base_sz * sc_mult)
			var alpha := 1.0 - smoothstep(0.42, 1.0, prog)
			var col: Color = item["color"]
			var boost: float = float(item["boost"]) * (1.0 - prog * 0.35)
			mat.albedo_color = Color(col.r * boost, col.g * boost, col.b * boost, alpha * 0.96)

	# 5. Pooled 3D Japanese Manga Onomatopoeia Popups
	for item in _ono_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var root: Node3D = item["root"]
		if t <= 0.0:
			root.visible = false
		else:
			var prog := 1.0 - (t / maxf(0.01, float(item["max_life"])))
			var lbl: Label3D = item["label"]
			var flash_mi: MeshInstance3D = item["flash"]
			var flash_mat: StandardMaterial3D = item["flash_mat"]
			var base_sc: float = float(item["scale"])

			# Gentle upward comic drift with velocity easing
			var vy: float = float(item["vy"]) * (1.0 - prog * 0.65)
			root.position.y += vy * delta

			# Crisp spring punch-in -> settle -> proud hold -> smooth fade
			var sc_mult: float
			if prog < 0.14:
				var k := prog / 0.14
				sc_mult = lerpf(0.14, 1.34, 1.0 - pow(1.0 - k, 3.0))
			elif prog < 0.28:
				var k := (prog - 0.14) / 0.14
				sc_mult = lerpf(1.34, 1.0, k * k * (3.0 - 2.0 * k))
			else:
				sc_mult = 1.0 + 0.04 * sin(prog * 14.0) * (1.0 - prog)
			lbl.scale = Vector3.ONE * (base_sc * sc_mult)

			var alpha := 1.0 - smoothstep(0.66, 1.0, prog)
			var fill_col: Color = item["fill"]
			lbl.modulate = Color(fill_col.r, fill_col.g, fill_col.b, alpha)
			lbl.outline_modulate = Color(0.05, 0.02, 0.07, alpha)

			# Comic starburst flash behind kanji punches in quickly then fades cleanly
			var f_prog := clampf(prog / 0.42, 0.0, 1.0)
			if f_prog < 1.0:
				flash_mi.visible = true
				var f_sc := base_sc * lerpf(0.28, 1.05, 1.0 - pow(1.0 - f_prog, 2.5))
				flash_mi.scale = Vector3(f_sc * 1.18, f_sc * 0.80, f_sc)
				var acc: Color = item["accent"]
				flash_mat.albedo_color = Color(acc.r * 1.45, acc.g * 1.45, acc.b * 1.45, (1.0 - f_prog) * 0.72)
			else:
				flash_mi.visible = false

	# 6. Pooled Decals (FIFO + smooth fade out: general, footprints, blood-ink, scorch)
	for item in _decal_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var dec: Decal = item["node"]
		if t <= 0.0:
			dec.visible = false
		elif t < 2.0:
			dec.modulate.a = clampf(t * 0.5, 0.0, 1.0) * float(item["base_alpha"])

	for item in _footprint_decal_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var dec: Decal = item["node"]
		if t <= 0.0:
			dec.visible = false
		elif t < 2.6:
			dec.modulate.a = clampf(t / 2.6, 0.0, 1.0) * float(item["base_alpha"])

	for item in _blood_decal_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var dec: Decal = item["node"]
		if t <= 0.0:
			dec.visible = false
		elif t < 3.5:
			dec.modulate.a = clampf(t / 3.5, 0.0, 1.0) * float(item["base_alpha"])

	for item in _scorch_decal_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var dec: Decal = item["node"]
		if t <= 0.0:
			dec.visible = false
		elif t < 4.0:
			dec.modulate.a = clampf(t / 4.0, 0.0, 1.0) * float(item["base_alpha"])

	# 6b. Pooled Demon Feast Soul-Wisp Orbs curving from corpse into demon's jaws over 0.48s
	for item in _feast_wisp_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var mi: MeshInstance3D = item["node"]
		if t <= 0.0:
			mi.visible = false
		else:
			var max_l: float = maxf(0.01, float(item["max_life"]))
			var u: float = clampf(1.0 - (t / max_l), 0.0, 1.0)
			var p0: Vector3 = item["p0"]
			var p1: Vector3 = item["ctrl"]
			var p2: Vector3 = item["p2"]
			var inv: float = 1.0 - u
			# Quadratic Bezier arc into demon's jaws
			mi.position = p0 * (inv * inv) + p1 * (2.0 * inv * u) + p2 * (u * u)
			var sc := float(item["size"]) * (0.45 + 0.95 * sin(u * PI))
			mi.scale = Vector3.ONE * maxf(0.05, sc)

	_fire_crackle_cd = maxf(0.0, _fire_crackle_cd - delta)

	# 7. Pooled Beams (Lightning Bolts, Twin-Helix Spirit Ribbons, Energy Pillars, Arrow Streaks)
	for item in _beam_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		var holder: Node3D = item["root"]
		if t <= 0.0:
			holder.visible = false
		else:
			var frac := t / maxf(0.01, float(item["max_life"]))
			var kind: int = int(item["kind"])
			var core_mat: StandardMaterial3D = item["core_mat"]
			var outer_mat: StandardMaterial3D = item["outer_mat"]
			var c_col: Color = item["core_color"]
			var o_col: Color = item["outer_color"]
			var flick := 1.0
			if kind == BeamKind.LIGHTNING:
				var max_l := maxf(0.01, float(item["max_life"]))
				var el := max_l - t
				# Authentic Anime double-strike lightning flicker: blinding impact -> shutter dark frame -> intense re-strike -> crackling tail
				if el < 0.06:
					flick = 1.45
				elif el < 0.10:
					flick = 0.28
				elif el < 0.18:
					flick = 1.32
				else:
					flick = 0.62 + 0.38 * sin(_elapsed_time * 95.0 + float(item["seed"]))
			elif kind == BeamKind.PILLAR:
				holder.rotate_y(delta * 2.8)
			var c_boost := float(item["core_boost"]) * frac * flick
			var o_boost := float(item["outer_boost"]) * frac * flick
			core_mat.albedo_color = Color(c_col.r * c_boost, c_col.g * c_boost, c_col.b * c_boost, clampf(frac * 1.25, 0.0, 1.0))
			outer_mat.albedo_color = Color(o_col.r * o_boost, o_col.g * o_boost, o_col.b * o_boost, clampf(frac * 0.85, 0.0, 0.85))

	# 8. Auto-disable finished GPU particle emitters
	for item in _particle_pool:
		var t: float = float(item["life"])
		if t <= 0.0:
			continue
		t -= delta
		item["life"] = t
		if t <= 0.0:
			var p: GPUParticles3D = item["node"]
			p.emitting = false
			p.visible = false

	# 9. Pooled White-Crimson Origami Cranes spiraling skyward (Amaterasu Sunrise & Sacred Ascension!)
	for slot in _origami_crane_pool:
		var t: float = float(slot["life"])
		if t <= 0.0:
			continue
		t -= delta
		slot["life"] = t
		var root: Node3D = slot["root"]
		if t <= 0.0:
			root.visible = false
			continue
		var max_l: float = maxf(0.1, float(slot["max_life"]))
		var prog := clampf(1.0 - (t / max_l), 0.0, 1.0)
		var ease_r := 1.0 - pow(1.0 - prog, 2.0)
		var ang := float(slot["angle0"]) + prog * float(slot["spin"]) * TAU * 0.68
		var rad := lerpf(float(slot["r0"]), float(slot["r1"]), ease_r)
		var cur_y := float(slot["h0"]) + float(slot["h_gain"]) * pow(prog, 0.88)
		var origin: Vector3 = slot["origin"]
		root.position = origin + Vector3(cos(ang) * rad, cur_y, sin(ang) * rad)
		# Face tangent to ascending spiral with slight upward pitch & graceful inward bank
		var tx := -sin(ang)
		var tz := cos(ang)
		root.rotation = Vector3(-0.26, atan2(tx, tz), 0.24)
		var sc := lerpf(0.38, 1.15, smoothstep(0.0, 0.16, prog)) * (1.0 - smoothstep(0.76, 1.0, prog) * 0.85)
		root.scale = Vector3.ONE * maxf(0.05, sc)
		var flap := sin(_elapsed_time * 13.5 + float(slot["flap_phase"])) * 0.62
		var wl: MeshInstance3D = slot["wing_l"]
		var wr: MeshInstance3D = slot["wing_r"]
		wl.rotation.z = flap + 0.12
		wr.rotation.z = -flap - 0.12
		var alpha := smoothstep(0.0, 0.12, prog) * (1.0 - smoothstep(0.70, 1.0, prog))
		var mat: StandardMaterial3D = slot["mat"]
		mat.albedo_color = Color(1.18, 1.12, 1.04, clampf(alpha, 0.0, 1.0))

	# 10. Pooled Sticking 3D Arrows in BOTH Skeleton Bones / Enemies & Ground (0.22s impact quiver -> 8.5s/9.0s stuck -> smooth fade)
	for aslot in _stuck_arrow_pool:
		var t: float = float(aslot["life"])
		if t <= 0.0:
			continue
		t -= delta
		aslot["life"] = t
		var aroot: Node3D = aslot["root"]
		if t <= 0.0:
			aslot["attach_skel"] = null
			aslot["attach_bone_idx"] = -1
			aslot["attach_node"] = null
			aroot.visible = false
			continue
		var age: float = float(aslot["age"]) + delta
		aslot["age"] = age
		var ph: float = float(aslot["quiver_phase"])

		var skel_v: Variant = aslot["attach_skel"]
		var bone_idx: int = int(aslot["attach_bone_idx"])
		var attach_v: Variant = aslot["attach_node"]
		if skel_v != null and bone_idx >= 0:
			var askel: Skeleton3D = skel_v as Skeleton3D if is_instance_valid(skel_v) else null
			if askel != null and askel.is_inside_tree() and askel.is_visible_in_tree() and bone_idx < askel.get_bone_count():
				var loc_off: Vector3 = aslot["local_offset"]
				var loc_b: Basis = aslot["local_basis"]
				var bone_global := askel.global_transform * askel.get_bone_global_pose(bone_idx)
				var world_b := bone_global.basis.orthonormalized() * loc_b
				if age < 0.22:
					var q_t := age / 0.22
					var damp := exp(-q_t * 4.6)
					var w_x := sin(age * 64.0 + ph) * damp * 0.16
					var w_y := cos(age * 52.0 + ph * 1.6) * damp * 0.11
					world_b = world_b * Basis.from_euler(Vector3(w_x, w_y, 0.0))
				var world_pos := bone_global * loc_off
				var sc := 1.0
				if t < 0.65:
					var fu := 1.0 - (t / 0.65)
					sc = maxf(0.04, 1.0 - fu * 0.92)
				aslot["last_world_pos"] = world_pos
				aslot["last_world_basis"] = world_b
				aslot["last_scale"] = sc
				aroot.global_transform = Transform3D(world_b.scaled(Vector3.ONE * sc), world_pos)
			else:
				# Corpse finished sinking & got freed/hidden -> smooth 0.45s detach sink/fade (zero popping!)
				var detach_t := minf(t, 0.45)
				var last_p: Vector3 = aslot["last_world_pos"]
				var last_b: Basis = aslot["last_world_basis"]
				var last_sc: float = float(aslot["last_scale"])
				aslot["attach_skel"] = null
				aslot["attach_bone_idx"] = -1
				aslot["attach_node"] = null
				aslot["life"] = detach_t
				aslot["fade_dur"] = maxf(0.05, detach_t)
				aslot["detach_start_scale"] = last_sc
				aslot["base_pos"] = last_p
				aslot["base_basis"] = last_b
				aslot["flight_dir"] = Vector3(0.0, -1.0, 0.0)
				aslot["settled"] = true
				aroot.global_transform = Transform3D(last_b.scaled(Vector3.ONE * last_sc), last_p)
		elif attach_v != null:
			var anode: Node3D = attach_v as Node3D if is_instance_valid(attach_v) else null
			if anode != null and anode.is_inside_tree() and anode.is_visible_in_tree():
				var loc_off: Vector3 = aslot["local_offset"]
				var loc_b: Basis = aslot["local_basis"]
				var world_b := anode.global_transform.basis.orthonormalized() * loc_b
				if age < 0.22:
					var q_t := age / 0.22
					var damp := exp(-q_t * 4.6)
					var w_x := sin(age * 64.0 + ph) * damp * 0.16
					var w_y := cos(age * 52.0 + ph * 1.6) * damp * 0.11
					world_b = world_b * Basis.from_euler(Vector3(w_x, w_y, 0.0))
				var world_pos := anode.to_global(loc_off)
				var sc := 1.0
				if t < 0.65:
					var fu := 1.0 - (t / 0.65)
					sc = maxf(0.04, 1.0 - fu * 0.92)
				aslot["last_world_pos"] = world_pos
				aslot["last_world_basis"] = world_b
				aslot["last_scale"] = sc
				aroot.global_transform = Transform3D(world_b.scaled(Vector3.ONE * sc), world_pos)
			else:
				# Attached node freed/hidden -> smooth 0.45s detach sink/fade (zero popping!)
				var detach_t := minf(t, 0.45)
				var last_p: Vector3 = aslot["last_world_pos"]
				var last_b: Basis = aslot["last_world_basis"]
				var last_sc: float = float(aslot["last_scale"])
				aslot["attach_skel"] = null
				aslot["attach_bone_idx"] = -1
				aslot["attach_node"] = null
				aslot["life"] = detach_t
				aslot["fade_dur"] = maxf(0.05, detach_t)
				aslot["detach_start_scale"] = last_sc
				aslot["base_pos"] = last_p
				aslot["base_basis"] = last_b
				aslot["flight_dir"] = Vector3(0.0, -1.0, 0.0)
				aslot["settled"] = true
				aroot.global_transform = Transform3D(last_b.scaled(Vector3.ONE * last_sc), last_p)
		else:
			var base_b: Basis = aslot["base_basis"]
			var bpos: Vector3 = aslot["base_pos"]
			var cur_b := base_b
			if age < 0.22 and not bool(aslot["settled"]):
				var q_t := age / 0.22
				var damp := exp(-q_t * 4.6)
				var w_x := sin(age * 64.0 + ph) * damp * 0.15
				var w_y := cos(age * 52.0 + ph * 1.6) * damp * 0.10
				cur_b = base_b * Basis.from_euler(Vector3(w_x, w_y, 0.0))
			elif not bool(aslot["settled"]):
				aslot["settled"] = true

			# Clean sink & shrink into earth during final fade window (0.65s ground / 0.45s detached)
			var fade_dur: float = maxf(0.05, float(aslot["fade_dur"]))
			var start_sc: float = float(aslot["detach_start_scale"])
			var cur_pos := bpos
			var cur_sc := start_sc
			if t < fade_dur:
				var fu := clampf(1.0 - (t / fade_dur), 0.0, 1.0)
				var fdir: Vector3 = aslot["flight_dir"]
				cur_pos = bpos + fdir * (fu * fu * 0.92)
				cur_sc = maxf(0.04, start_sc * (1.0 - fu * 0.92))
			aroot.global_transform = Transform3D(cur_b.scaled(Vector3.ONE * cur_sc), cur_pos)

		if bool(aslot["flaming"]):
			var fmi: MeshInstance3D = aslot["flame_mi"]
			if age < 3.8 and t > 0.55:
				var ff := 0.82 + 0.26 * sin(_elapsed_time * 24.0 + ph) + 0.10 * cos(_elapsed_time * 39.0 + ph * 1.3)
				var f_fade := 1.0 - smoothstep(2.8, 3.8, age)
				fmi.scale = Vector3.ONE * maxf(0.05, ff * f_fade)
				fmi.visible = true
			else:
				fmi.visible = false

	# 11. Pooled Persistent Burning Ground Fire Patches (5.0..6.5s flickering HDR flames + coal bed + embers)
	_ground_fire_emit_cd = maxf(0.0, _ground_fire_emit_cd - delta)
	for gslot in _ground_fire_pool:
		var t: float = float(gslot["life"])
		if t <= 0.0:
			continue
		t -= delta
		gslot["life"] = t
		var groot: Node3D = gslot["root"]
		if t <= 0.0:
			groot.visible = false
			continue
		var age: float = float(gslot["age"]) + delta
		gslot["age"] = age
		var ph: float = float(gslot["phase"])
		var base_sc: float = float(gslot["scale"])

		var fade_in := smoothstep(0.0, 0.20, age)
		var fade_out := clampf(t / 1.2, 0.0, 1.0)
		var env := fade_in * fade_out
		var fl := 0.80 + 0.20 * sin(_elapsed_time * 16.5 + ph) + 0.11 * cos(_elapsed_time * 28.5 + ph * 1.7)

		var flames_arr: Array = gslot["flames"]
		for fi in range(flames_arr.size()):
			var fmi: MeshInstance3D = flames_arr[fi]
			var fph := ph + float(fi) * 2.094395
			var h_wave := 0.82 + 0.30 * sin(_elapsed_time * (13.0 + float(fi) * 2.6) + fph)
			var w_wave := 0.90 + 0.14 * cos(_elapsed_time * (10.5 + float(fi) * 1.9) + fph)
			var sc_f := base_sc * (0.45 + 0.55 * env)
			fmi.scale = Vector3(sc_f * w_wave, maxf(0.06, sc_f * h_wave * (0.35 + 0.65 * fade_out)), sc_f * w_wave)
			fmi.rotation.z = sin(_elapsed_time * 9.5 + fph) * 0.14

		var core_mi: MeshInstance3D = gslot["core_mi"]
		var c_wave := 0.80 + 0.32 * sin(_elapsed_time * 22.0 + ph * 1.4)
		var sc_c := base_sc * 0.62 * (0.40 + 0.60 * env)
		core_mi.scale = Vector3(sc_c, maxf(0.05, sc_c * c_wave * (0.30 + 0.70 * fade_out)), sc_c)

		var flame_mat: StandardMaterial3D = gslot["flame_mat"]
		flame_mat.albedo_color = Color(2.9 * fl, 1.28 * fl, 0.24 * fl, clampf(0.92 * env, 0.0, 1.0))

		var core_mat: StandardMaterial3D = gslot["core_mat"]
		core_mat.albedo_color = Color(3.6 * fl, 2.95 * fl, 1.25 * fl, clampf(0.86 * env, 0.0, 1.0))

		var coal_mat: ShaderMaterial = gslot["coal_mat"]
		coal_mat.set_shader_parameter("tint_color", Color(1.0, 0.42, 0.10, clampf(0.76 * env, 0.0, 1.0)))
		coal_mat.set_shader_parameter("hdr_boost", 1.9 * fl)

		var wcd: float = float(gslot["wisp_cd"]) - delta
		if wcd <= 0.0 and t > 1.25 and _ground_fire_emit_cd <= 0.0:
			gslot["wisp_cd"] = randf_range(0.95, 1.55)
			_ground_fire_emit_cd = 0.20
			var fpos := groot.position + Vector3(0.0, 0.38 * base_sc, 0.0)
			_spawn_particles(fpos, Color(1.0, 0.78, 0.24), 6, 0.85, 2.8, 1.4, 0.18 * base_sc, Vector3(0.18, 1.0, 0.12), 0.45 * base_sc, ParticleKind.SPARK)
			if randf() < 0.55:
				_spawn_particles(fpos + Vector3(0.0, 0.32 * base_sc, 0.0), Color(0.16, 0.13, 0.15), 5, 1.45, 1.8, 0.9, 0.62 * base_sc, Vector3(0.22, 1.0, 0.14), 0.48 * base_sc, ParticleKind.CLOUD)
		else:
			gslot["wisp_cd"] = wcd

	# 12. Dynamic 3D Hero / Yamabushi FX (Flying Frost Spear, Giant Zero Crystal Drop, Tumbling Demon Head)
	_tick_fx3d_items(delta)


func _tick_fx3d_items(delta: float) -> void:
	for idx in range(_fx3d_items.size() - 1, -1, -1):
		var item: Dictionary = _fx3d_items[idx]
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			_fx3d_items.remove_at(idx)
			continue
		var age: float = float(item["age"]) + delta
		item["age"] = age
		var max_life: float = float(item["max_life"])
		var kind: String = str(item["kind"])

		if kind == "frost_spear":
			var p0: Vector3 = item["start"]
			var p1: Vector3 = item["end"]
			var t := clampf(age / max_life, 0.0, 1.0)
			node.position = p0.lerp(p1, t)
			node.rotate_object_local(Vector3.FORWARD, delta * 14.0)
			if fmod(age, 0.05) < delta:
				_spawn_particles(node.position, Color(0.72, 0.96, 1.0), 3, 0.15, 2.2, -1.5, 0.20, Vector3.ZERO, 0.30, ParticleKind.SHARD)
			if t >= 1.0:
				_spawn_starburst(p1, Color(0.84, 0.98, 1.0), 3.4, 0.34, 2.8)
				_spawn_particles(p1, Color(0.74, 0.96, 1.0), 18, 0.45, 5.5, -4.5, 0.30, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.SHARD)
				node.queue_free()
				_fx3d_items.remove_at(idx)
		elif kind == "zero_crystal":
			var gy: float = float(item["gy"])
			var drop_dur := 0.28
			var hold_dur := 0.38
			if age < drop_dur:
				var u := age / drop_dur
				node.position.y = lerpf(gy + 11.5, gy + 0.15, u * u)
			elif age < drop_dur + hold_dur:
				node.position.y = gy + 0.15
				var u2 := (age - drop_dur) / hold_dur
				var sc_p := 1.0 + 0.14 * sin(u2 * PI * 4.0)
				node.scale = Vector3(sc_p, 1.0 + 0.08 * u2, sc_p)
				if not bool(item.get("landed", false)):
					item["landed"] = true
					_spawn_ring(Vector3(node.position.x, gy + 0.22, node.position.z), Color(0.75, 0.96, 1.0), 0.8, 7.8, 0.55, 2.8, _tex_enso_ring, 3.2)
			else:
				var gp := Vector3(node.position.x, gy + 1.4, node.position.z)
				_spawn_starburst(gp, Color(0.92, 0.99, 1.0), 7.2, 0.50, 3.5)
				_spawn_ring(Vector3(gp.x, gy + 0.24, gp.z), Color(0.72, 0.96, 1.0), 1.0, 12.2, 0.88, 3.2, _tex_enso_ring, -3.5)
				_spawn_particles(gp, Color(0.84, 0.98, 1.0), 48, 1.4, 8.8, -5.0, 0.44, Vector3(0.0, 1.0, 0.0), 1.35, ParticleKind.SHARD)
				_spawn_particles(gp, Color(0.96, 0.99, 1.0), 28, 1.2, 5.2, -1.0, 0.65, Vector3(0.0, 1.0, 0.0), 1.25, ParticleKind.CLOUD)
				node.queue_free()
				_fx3d_items.remove_at(idx)
		elif kind == "severed_head":
			if age >= max_life:
				node.queue_free()
				_fx3d_items.remove_at(idx)
				continue
			var vel: Vector3 = item["vel"]
			var ang: Vector3 = item["ang"]
			vel.y -= 19.0 * delta
			node.position += vel * delta
			node.rotation += ang * delta
			var gy_h := _sample_ground_y(node.position.x, node.position.z, 0.0)
			if node.position.y <= gy_h + 0.20:
				node.position.y = gy_h + 0.20
				if absf(vel.y) > 2.2:
					vel.y = absf(vel.y) * 0.36
					vel.x *= 0.52
					vel.z *= 0.52
					ang *= 0.45
					spawn_blood_decal(node.position, 0.65)
				else:
					vel = Vector3.ZERO
					ang = Vector3.ZERO
			item["vel"] = vel
			item["ang"] = ang
			if vel.length_squared() > 2.5 and fmod(age, 0.08) < delta:
				_spawn_particles(node.position, Color(0.90, 0.08, 0.14), 2, 0.12, 1.4, -3.5, 0.18, Vector3(0.0, 0.5, 0.0), 0.32, ParticleKind.SPARK)
			if age > max_life - 0.55:
				var rem_sc := clampf((max_life - age) / 0.55, 0.04, 1.0)
				node.scale = Vector3.ONE * rem_sc


func create_frozen_tomb_mesh() -> Node3D:
	var tomb_root := Node3D.new()
	tomb_root.name = "FrozenIceTomb"
	var outer := MeshInstance3D.new()
	outer.mesh = _mesh_ice_tomb
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.62, 0.93, 1.0, 0.56)
	mat.roughness = 0.08
	mat.metallic = 0.10
	mat.rim_enabled = true
	mat.rim = 0.72
	mat.rim_tint = 0.45
	mat.emission_enabled = true
	mat.emission = Color(0.30, 0.84, 1.0)
	mat.emission_energy_multiplier = 1.55
	outer.material_override = mat
	tomb_root.add_child(outer)

	var core := MeshInstance3D.new()
	core.mesh = _mesh_ice_tomb
	core.scale = Vector3(0.58, 0.78, 0.58)
	core.rotation.y = 0.55
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cmat.albedo_color = Color(0.52, 0.90, 1.0, 0.34)
	core.material_override = cmat
	tomb_root.add_child(core)
	return tomb_root


func spawn_frozen_shatter(pos: Vector3) -> void:
	var gy := _sample_ground_y(pos.x, pos.z, pos.y)
	var gp := Vector3(pos.x, gy + 0.95, pos.z)
	_spawn_ring(Vector3(pos.x, gy + 0.20, pos.z), Color(0.70, 0.96, 1.0), 0.45, 3.2, 0.44, 2.4, _tex_enso_ring, 3.5)
	_spawn_particles(gp, Color(0.84, 0.98, 1.0), 22, 0.55, 5.6, -9.5, 0.32, Vector3(0.0, 1.0, 0.0), 0.52, ParticleKind.SHARD)
	_spawn_particles(gp, Color(0.58, 0.92, 1.0), 14, 0.42, 4.8, -5.0, 0.22, Vector3(0.0, 1.0, 0.0), 0.38, ParticleKind.SPARK)
	_spawn_light(gp, Color(0.62, 0.94, 1.0), 3.6, 7.0, 0.32)


func spawn_yamabushi_talisman_cast(pos: Vector3, yaw: float) -> void:
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var staff_p := pos + fwd * 0.45
	_spawn_ring(Vector3(staff_p.x, staff_p.y + 0.15, staff_p.z), Color(1.0, 0.88, 0.34), 0.32, 2.1, 0.40, 2.4, _tex_solar_mandala, 4.5, 0.0)
	_spawn_particles(staff_p, Color(1.0, 0.96, 0.80), 8, 0.35, 2.8, 0.8, 0.36, fwd + Vector3(0.0, 0.45, 0.0), 0.42, ParticleKind.OFUDA)
	_spawn_particles(staff_p, Color(0.36, 0.96, 0.78), 10, 0.25, 3.6, -2.5, 0.20, fwd, 0.28, ParticleKind.SPARK)


func spawn_yamabushi_lotus_impact(pos: Vector3) -> void:
	var gy := _sample_ground_y(pos.x, pos.z, pos.y)
	var gp := Vector3(pos.x, gy + 0.20, pos.z)
	_spawn_ring(gp, Color(1.0, 0.90, 0.38), 0.40, 3.4, 0.54, 2.5, _tex_solar_mandala, 3.2)
	_spawn_ring(gp + Vector3(0.0, 0.12, 0.0), Color(0.34, 0.95, 0.76), 0.30, 2.6, 0.46, 2.3, _tex_enso_ring, -3.6, 0.2)
	_spawn_starburst(pos + Vector3(0.0, 0.95, 0.0), Color(1.0, 0.92, 0.48), 2.35, 0.26, 2.7)
	_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.96, 0.84), 14, 0.85, 3.0, 1.2, 0.42, Vector3(0.0, 1.0, 0.0), 0.78, ParticleKind.OFUDA)
	_spawn_particles(pos + Vector3(0.0, 0.95, 0.0), Color(0.42, 0.98, 0.82), 14, 0.45, 4.4, -4.5, 0.24, Vector3(0.0, 1.0, 0.0), 0.45, ParticleKind.SPARK)
	_spawn_light(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.90, 0.44), 4.6, 9.0, 0.36)


func spawn_severed_demon_head(pos: Vector3, launch_dir: Vector3) -> void:
	if _mesh_severed_head == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_severed_head
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.52
	mi.material_override = mat
	add_child(mi)
	var hdir := Vector3(launch_dir.x, 0.0, launch_dir.z)
	if hdir.length_squared() < 0.001:
		hdir = Vector3(1.0, 0.0, 0.4).normalized()
	else:
		hdir = hdir.normalized()
	_fx3d_items.append({
		"kind": "severed_head",
		"node": mi,
		"age": 0.0,
		"max_life": 2.6,
		"vel": hdir * randf_range(3.6, 5.2) + Vector3(0.0, randf_range(5.4, 7.2), 0.0),
		"ang": Vector3(randf_range(9.0, 14.0), randf_range(-10.0, 10.0), randf_range(7.0, 12.0)),
	})


func spawn_yukihime_frost_spear(start_pos: Vector3, tip_pos: Vector3) -> void:
	if _mesh_frost_spear == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_frost_spear
	mi.position = start_pos
	var d := tip_pos - start_pos
	if d.length_squared() > 0.01:
		var up_v := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
		mi.basis = Basis.looking_at(-d.normalized(), up_v)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.76, 0.96, 1.0, 0.88)
	mat.roughness = 0.10
	mat.emission_enabled = true
	mat.emission = Color(0.42, 0.88, 1.0)
	mat.emission_energy_multiplier = 2.4
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_fx3d_items.append({
		"kind": "frost_spear",
		"node": mi,
		"age": 0.0,
		"max_life": 0.34,
		"start": start_pos,
		"end": tip_pos,
	})


func spawn_yukihime_zero_crystal(pos: Vector3) -> void:
	if _mesh_giant_crystal == null:
		return
	var gy := _sample_ground_y(pos.x, pos.z, pos.y)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_giant_crystal
	mi.position = Vector3(pos.x, gy + 11.5, pos.z)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.68, 0.95, 1.0, 0.72)
	mat.roughness = 0.06
	mat.emission_enabled = true
	mat.emission = Color(0.36, 0.88, 1.0)
	mat.emission_energy_multiplier = 2.2
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_fx3d_items.append({
		"kind": "zero_crystal",
		"node": mi,
		"age": 0.0,
		"max_life": 0.75,
		"gy": gy,
		"landed": false,
	})


# =============================================================================
# Pool Creation & Zero-Allocation Spawners
# =============================================================================

func _init_pools() -> void:
	for _i in range(MAX_LIGHT_POOL):
		var omni := OmniLight3D.new()
		omni.visible = false
		omni.shadow_enabled = false
		add_child(omni)
		_light_pool.append({ "node": omni, "life": 0.0, "max_life": 1.0, "peak": 4.0 })

	for _i in range(MAX_RING_POOL):
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_ground_quad
		mi.extra_cull_margin = 6.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var mat_mix := _make_ground_ring_mat(_tex_enso_ring, false, 0.22, 4, true)
		var mat_add := _make_ground_ring_mat(_tex_enso_ring, true, 0.22, 4, true)
		mi.material_override = mat_mix
		add_child(mi)
		_ring_pool.append({
			"node": mi, "mat": mat_mix, "mat_mix": mat_mix, "mat_add": mat_add,
			"life": 0.0, "max_life": 1.0,
			"r0": 1.0, "r1": 4.0, "color": Color.WHITE, "boost": 2.0, "spin": 1.0, "vy": 0.0
		})

	for _i in range(MAX_SLASH_POOL):
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_aerial_quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.albedo_texture = _tex_slash_arc
		mat.render_priority = 8
		mi.material_override = mat
		add_child(mi)
		_slash_pool.append({
			"node": mi, "mat": mat, "life": 0.0, "max_life": 0.4,
			"s0": 0.6, "s1": 3.5, "color": Color.WHITE, "sweep": 4.5
		})

	for _i in range(MAX_STARBURST_POOL):
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_billboard_quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.albedo_texture = _tex_starburst
		mat.render_priority = 10
		mi.material_override = mat
		add_child(mi)
		_starburst_pool.append({
			"node": mi, "mat": mat, "life": 0.0, "max_life": 0.35,
			"size": 3.0, "color": Color.WHITE, "boost": 2.4
		})

	for _i in range(MAX_ONO_POOL):
		var holder := Node3D.new()
		holder.visible = false

		var flash_mi := MeshInstance3D.new()
		flash_mi.mesh = _mesh_billboard_quad
		flash_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var flash_mat := StandardMaterial3D.new()
		flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		flash_mat.no_depth_test = true
		flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		flash_mat.billboard_keep_scale = true
		flash_mat.albedo_texture = _tex_starburst
		flash_mat.render_priority = 18
		flash_mi.material_override = flash_mat
		holder.add_child(flash_mi)

		var lbl := Label3D.new()
		lbl.font = _ono_font
		lbl.font_size = 96
		lbl.outline_size = 28
		lbl.pixel_size = 0.0052
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.shaded = false
		lbl.double_sided = true
		lbl.render_priority = 24
		lbl.outline_render_priority = 23
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		holder.add_child(lbl)

		add_child(holder)
		_ono_pool.append({
			"root": holder, "label": lbl, "flash": flash_mi, "flash_mat": flash_mat,
			"life": 0.0, "max_life": 1.1, "scale": 1.0, "vy": 1.5,
			"fill": Color.WHITE, "accent": Color.GOLD
		})

	# Terrain-ONLY Decal Cull Mask (Layer 3 = bit 4): decals project EXCLUSIVELY onto terrain, NEVER staining soldiers or buildings!
	for _i in range(MAX_DECAL_POOL):
		var dec := Decal.new()
		dec.visible = false
		dec.cull_mask = 4
		dec.upper_fade = 0.25
		dec.lower_fade = 0.25
		dec.distance_fade_enabled = true
		dec.distance_fade_begin = 95.0
		dec.distance_fade_length = 25.0
		add_child(dec)
		_decal_pool.append({ "node": dec, "life": 0.0, "base_alpha": 0.85 })

	for _i in range(MAX_FOOTPRINT_DECALS):
		var fdec := Decal.new()
		fdec.visible = false
		fdec.cull_mask = 4
		fdec.upper_fade = 0.35
		fdec.lower_fade = 0.35
		fdec.distance_fade_enabled = true
		fdec.distance_fade_begin = 46.0
		fdec.distance_fade_length = 16.0
		add_child(fdec)
		_footprint_decal_pool.append({ "node": fdec, "life": 0.0, "base_alpha": 0.48 })

	for _i in range(MAX_BLOOD_DECALS):
		var bdec := Decal.new()
		bdec.visible = false
		bdec.cull_mask = 4
		bdec.albedo_mix = 0.42
		bdec.upper_fade = 0.32
		bdec.lower_fade = 0.32
		bdec.distance_fade_enabled = true
		bdec.distance_fade_begin = 76.0
		bdec.distance_fade_length = 22.0
		bdec.texture_albedo = _tex_blood
		add_child(bdec)
		_blood_decal_pool.append({ "node": bdec, "life": 0.0, "base_alpha": 0.65 })

	for _i in range(MAX_SCORCH_DECALS):
		var sdec := Decal.new()
		sdec.visible = false
		sdec.cull_mask = 4
		sdec.upper_fade = 0.28
		sdec.lower_fade = 0.28
		sdec.distance_fade_enabled = true
		sdec.distance_fade_begin = 115.0
		sdec.distance_fade_length = 28.0
		add_child(sdec)
		_scorch_decal_pool.append({ "node": sdec, "life": 0.0, "base_alpha": 0.82 })

	# Pooled Demon Feast glowing crimson soul-wisp orbs (5 curving orbs per feast over 0.48s)
	var feast_orb_mat := StandardMaterial3D.new()
	feast_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	feast_orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	feast_orb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	feast_orb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	feast_orb_mat.albedo_color = Color(3.6, 0.28, 0.36, 0.96)
	for _i in range(MAX_FEAST_WISPS):
		var orb := MeshInstance3D.new()
		orb.mesh = _mesh_feast_orb
		orb.material_override = feast_orb_mat
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orb.visible = false
		add_child(orb)
		_feast_wisp_pool.append({
			"node": orb, "life": 0.0, "max_life": 0.48,
			"p0": Vector3.ZERO, "ctrl": Vector3.ZERO, "p2": Vector3.ZERO, "size": 0.22
		})

	# Pooled Live Burning / Ignition rigs (flames + rising black charcoal smoke, zero runtime alloc)
	var burn_flame_q := QuadMesh.new()
	burn_flame_q.size = Vector2(0.56, 0.92)
	var burn_flame_qm := StandardMaterial3D.new()
	burn_flame_qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	burn_flame_qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	burn_flame_qm.billboard_keep_scale = true
	burn_flame_qm.particles_anim_h_frames = 1
	burn_flame_qm.particles_anim_v_frames = 1
	burn_flame_qm.particles_anim_loop = false
	burn_flame_qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	burn_flame_qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	burn_flame_qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	burn_flame_qm.vertex_color_use_as_albedo = true
	burn_flame_qm.albedo_texture = _tex_flame_wisp
	burn_flame_qm.albedo_color = Color(2.6, 2.2, 1.4, 1.0)
	burn_flame_q.material = burn_flame_qm

	var burn_smoke_q := QuadMesh.new()
	burn_smoke_q.size = Vector2(0.92, 0.92)
	var burn_smoke_qm := StandardMaterial3D.new()
	burn_smoke_qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	burn_smoke_qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	burn_smoke_qm.billboard_keep_scale = true
	burn_smoke_qm.particles_anim_h_frames = 1
	burn_smoke_qm.particles_anim_v_frames = 1
	burn_smoke_qm.particles_anim_loop = false
	burn_smoke_qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	burn_smoke_qm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	burn_smoke_qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	burn_smoke_qm.vertex_color_use_as_albedo = true
	burn_smoke_qm.albedo_texture = _tex_edo_cloud
	burn_smoke_qm.albedo_color = Color(0.16, 0.14, 0.16, 0.88)
	burn_smoke_q.material = burn_smoke_qm

	var burn_flame_pm := ParticleProcessMaterial.new()
	burn_flame_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	burn_flame_pm.emission_sphere_radius = 0.42
	burn_flame_pm.direction = Vector3(0.0, 1.0, 0.0)
	burn_flame_pm.spread = 24.0
	burn_flame_pm.initial_velocity_min = 1.2
	burn_flame_pm.initial_velocity_max = 2.6
	burn_flame_pm.gravity = Vector3(0.25, 1.1, 0.12)
	burn_flame_pm.color = Color(1.0, 0.56, 0.14)
	burn_flame_pm.color_ramp = _grad_fade_flame
	burn_flame_pm.scale_curve = _curve_flame_scale
	burn_flame_pm.scale_min = 0.65
	burn_flame_pm.scale_max = 1.30

	var burn_smoke_pm := ParticleProcessMaterial.new()
	burn_smoke_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	burn_smoke_pm.emission_sphere_radius = 0.55
	burn_smoke_pm.direction = Vector3(0.22, 1.0, 0.12)
	burn_smoke_pm.spread = 30.0
	burn_smoke_pm.initial_velocity_min = 1.4
	burn_smoke_pm.initial_velocity_max = 2.8
	burn_smoke_pm.gravity = Vector3(0.45, 0.65, 0.20)
	burn_smoke_pm.color = Color(0.14, 0.12, 0.15)
	burn_smoke_pm.color_ramp = _grad_fade_soft
	burn_smoke_pm.scale_curve = _curve_cloud_scale
	burn_smoke_pm.scale_min = 0.72
	burn_smoke_pm.scale_max = 1.55

	for bi in range(MAX_BURN_VFX):
		var broot := Node3D.new()
		broot.name = "BurnVfxSlot_%d" % bi
		broot.visible = false

		var bfl := GPUParticles3D.new()
		bfl.amount = 10
		bfl.lifetime = 0.85
		bfl.emitting = false
		bfl.local_coords = false
		bfl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bfl.visibility_range_end = 96.0
		bfl.visibility_aabb = AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 8.0, 6.0))
		bfl.process_material = burn_flame_pm
		bfl.draw_pass_1 = burn_flame_q
		broot.add_child(bfl)

		var bsm := GPUParticles3D.new()
		bsm.position = Vector3(0.0, 0.65, 0.0)
		bsm.amount = 8
		bsm.lifetime = 1.65
		bsm.emitting = false
		bsm.local_coords = false
		bsm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bsm.visibility_range_end = 108.0
		bsm.visibility_aabb = AABB(Vector3(-4.0, -1.0, -4.0), Vector3(8.0, 12.0, 8.0))
		bsm.process_material = burn_smoke_pm
		bsm.draw_pass_1 = burn_smoke_q
		broot.add_child(bsm)

		add_child(broot)
		_burn_vfx_pool.append({ "root": broot, "flames": bfl, "smoke": bsm, "owner_id": "" })

	for _i in range(MAX_PARTICLE_POOL):
		var p := GPUParticles3D.new()
		p.visible = false
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.88
		p.amount = 64
		p.lifetime = 1.2
		p.visibility_aabb = AABB(Vector3(-14.0, -5.0, -14.0), Vector3(28.0, 28.0, 28.0))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 1.0
		pm.spread = 150.0
		pm.color_ramp = _grad_fade_soft
		pm.scale_curve = _curve_spark_scale
		p.process_material = pm

		var q := QuadMesh.new()
		q.size = Vector2(0.32, 0.32)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.billboard_keep_scale = true
		qm.particles_anim_h_frames = 1
		qm.particles_anim_v_frames = 1
		qm.particles_anim_loop = false
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		qm.vertex_color_use_as_albedo = true
		qm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		qm.albedo_texture = _tex_spark_stroke
		q.material = qm
		p.draw_pass_1 = q
		add_child(p)
		_particle_pool.append({ "node": p, "pm": pm, "qm": qm, "quad": q, "life": 0.0 })

	for i in range(MAX_BEAM_POOL):
		var holder := Node3D.new()
		holder.visible = false

		var core_mi := MeshInstance3D.new()
		var core_im := ImmediateMesh.new()
		core_mi.mesh = core_im
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		core_mat.render_priority = 9
		core_mi.material_override = core_mat
		holder.add_child(core_mi)

		var outer_mi := MeshInstance3D.new()
		var outer_im := ImmediateMesh.new()
		outer_mi.mesh = outer_im
		outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var outer_mat := StandardMaterial3D.new()
		outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		outer_mat.render_priority = 7
		outer_mi.material_override = outer_mat
		holder.add_child(outer_mi)

		add_child(holder)
		_beam_pool.append({
			"root": holder,
			"core_im": core_im, "outer_im": outer_im,
			"core_mat": core_mat, "outer_mat": outer_mat,
			"life": 0.0, "max_life": 0.5,
			"core_color": Color.WHITE, "outer_color": Color.WHITE,
			"core_boost": 3.5, "outer_boost": 2.2,
			"kind": BeamKind.LIGHTNING, "seed": float(i) * 1.93
		})

	for _ci in range(MAX_ORIGAMI_CRANES):
		var c_root := Node3D.new()
		c_root.visible = false
		var c_mat := StandardMaterial3D.new()
		c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		c_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		c_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		c_mat.vertex_color_use_as_albedo = true
		c_mat.albedo_color = Color(1.18, 1.12, 1.04, 1.0)
		c_mat.render_priority = 6

		var body_mi := MeshInstance3D.new()
		body_mi.mesh = _mesh_crane_body
		body_mi.material_override = c_mat
		body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c_root.add_child(body_mi)

		var wl_mi := MeshInstance3D.new()
		wl_mi.mesh = _mesh_crane_wing_l
		wl_mi.material_override = c_mat
		wl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c_root.add_child(wl_mi)

		var wr_mi := MeshInstance3D.new()
		wr_mi.mesh = _mesh_crane_wing_r
		wr_mi.material_override = c_mat
		wr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c_root.add_child(wr_mi)

		add_child(c_root)
		_origami_crane_pool.append({
			"root": c_root, "wing_l": wl_mi, "wing_r": wr_mi, "mat": c_mat,
			"origin": Vector3.ZERO, "angle0": 0.0, "r0": 1.5, "r1": 8.0,
			"h0": 1.0, "h_gain": 12.0, "spin": 1.8, "flap_phase": 0.0,
			"life": 0.0, "max_life": 2.6,
		})

	# Pooled 3D Sticking Arrows in Enemies & Ground (120 feudal Japanese bamboo Ya with broadhead & white/crimson feathers!)
	var arrow_mat := StandardMaterial3D.new()
	arrow_mat.vertex_color_use_as_albedo = true
	arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	arrow_mat.roughness = 0.56
	arrow_mat.metallic = 0.16

	var arrow_flame_mat := StandardMaterial3D.new()
	arrow_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arrow_flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	arrow_flame_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	arrow_flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	arrow_flame_mat.billboard_keep_scale = true
	arrow_flame_mat.albedo_texture = _tex_flame_wisp
	arrow_flame_mat.albedo_color = Color(2.8, 1.45, 0.34, 0.94)
	arrow_flame_mat.render_priority = 6

	for _ai in range(MAX_STUCK_ARROWS):
		var a_root := Node3D.new()
		a_root.visible = false

		var a_mi := MeshInstance3D.new()
		a_mi.mesh = _mesh_stuck_arrow
		a_mi.material_override = arrow_mat
		a_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		a_root.add_child(a_mi)

		var fl_mi := MeshInstance3D.new()
		fl_mi.mesh = _mesh_arrow_flame
		fl_mi.material_override = arrow_flame_mat
		fl_mi.position = Vector3(0.0, 0.0, -0.10)
		fl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl_mi.visible = false
		a_root.add_child(fl_mi)

		add_child(a_root)
		_stuck_arrow_pool.append({
			"root": a_root,
			"arrow_mi": a_mi,
			"flame_mi": fl_mi,
			"base_basis": Basis.IDENTITY,
			"base_pos": Vector3.ZERO,
			"flight_dir": Vector3.DOWN,
			"attach_skel": null,
			"attach_bone_idx": -1,
			"attach_node": null,
			"local_offset": Vector3.ZERO,
			"local_basis": Basis.IDENTITY,
			"last_world_pos": Vector3.ZERO,
			"last_world_basis": Basis.IDENTITY,
			"last_scale": 1.0,
			"detach_start_scale": 1.0,
			"fade_dur": 0.65,
			"life": 0.0,
			"max_life": 9.0,
			"age": 0.0,
			"quiver_phase": 0.0,
			"settled": true,
			"flaming": false,
		})

	# Pooled Persistent Burning Ground Fire Patches (24 flickering HDR multi-quad flame rigs + terrain-conforming coal bed)
	for _gi in range(MAX_GROUND_FIRES):
		var g_root := Node3D.new()
		g_root.visible = false

		var coal_mi := MeshInstance3D.new()
		coal_mi.mesh = _mesh_ground_quad
		coal_mi.extra_cull_margin = 4.0
		coal_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var coal_mat := _make_ground_ring_mat(_tex_lava, true, 0.14, 4, true)
		coal_mi.material_override = coal_mat
		g_root.add_child(coal_mi)

		var flame_mat := StandardMaterial3D.new()
		flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		flame_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		flame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		flame_mat.albedo_texture = _tex_flame_wisp
		flame_mat.albedo_color = Color(2.9, 1.28, 0.24, 0.92)
		flame_mat.render_priority = 6

		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		core_mat.albedo_texture = _tex_flame_wisp
		core_mat.albedo_color = Color(3.6, 2.95, 1.25, 0.86)
		core_mat.render_priority = 7

		var flames_arr: Array[MeshInstance3D] = []
		for fi in range(3):
			var f_mi := MeshInstance3D.new()
			f_mi.mesh = _mesh_ground_fire_quad
			f_mi.material_override = flame_mat
			f_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ang := float(fi) * (TAU / 3.0) + 0.25
			f_mi.position = Vector3(cos(ang) * 0.16, 0.0, sin(ang) * 0.16)
			f_mi.rotation = Vector3(0.10, ang, 0.0)
			g_root.add_child(f_mi)
			flames_arr.append(f_mi)

		var core_mi := MeshInstance3D.new()
		core_mi.mesh = _mesh_ground_fire_quad
		core_mi.material_override = core_mat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mi.rotation = Vector3(0.0, 0.785, 0.0)
		g_root.add_child(core_mi)

		add_child(g_root)
		_ground_fire_pool.append({
			"root": g_root,
			"coal_mi": coal_mi,
			"coal_mat": coal_mat,
			"flames": flames_arr,
			"core_mi": core_mi,
			"flame_mat": flame_mat,
			"core_mat": core_mat,
			"life": 0.0,
			"max_life": 5.5,
			"age": 0.0,
			"phase": 0.0,
			"scale": 1.0,
			"wisp_cd": 0.4,
		})


func _spawn_light(pos: Vector3, col: Color, energy: float, radius: float, duration: float) -> void:
	var item: Dictionary = _light_pool[_light_cursor]
	_light_cursor = (_light_cursor + 1) % MAX_LIGHT_POOL
	var omni: OmniLight3D = item["node"]
	omni.position = pos
	omni.light_color = col
	omni.light_energy = energy
	omni.omni_range = radius
	omni.visible = true
	item["life"] = duration
	item["max_life"] = duration
	item["peak"] = energy


func _spawn_ring(
	pos: Vector3,
	col: Color,
	r0: float,
	r1: float,
	duration: float,
	boost: float = 2.2,
	tex: Texture2D = null,
	spin_speed: float = 1.4,
	rise_vy: float = 0.0,
	additive: bool = false
) -> void:
	var item: Dictionary = _ring_pool[_ring_cursor]
	var slot_idx := _ring_cursor
	_ring_cursor = (_ring_cursor + 1) % MAX_RING_POOL
	var mi: MeshInstance3D = item["node"]
	var active_mat: ShaderMaterial = item["mat_add"] if additive else item["mat_mix"]
	mi.material_override = active_mat
	item["mat"] = active_mat
	mi.position = pos
	mi.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
	mi.scale = Vector3(r0, 1.0, r0)
	mi.visible = true
	var lock_ground := absf(rise_vy) <= 0.05
	active_mat.set_shader_parameter("albedo_tex", tex if tex != null else _tex_enso_ring)
	active_mat.set_shader_parameter("lock_to_ground", lock_ground)
	active_mat.set_shader_parameter("y_lift", (0.20 + float(slot_idx % 4) * 0.025) if lock_ground else 0.16)
	active_mat.set_shader_parameter("tint_color", Color(col.r, col.g, col.b, 0.0))
	active_mat.set_shader_parameter("hdr_boost", boost)
	item["life"] = duration
	item["max_life"] = duration
	item["r0"] = r0
	item["r1"] = r1
	item["color"] = col
	item["boost"] = boost
	item["spin"] = spin_speed
	item["vy"] = rise_vy


func _spawn_slash_arc(
	pos: Vector3,
	col: Color,
	size: float,
	duration: float,
	sweep_speed: float = 4.8
) -> void:
	var item: Dictionary = _slash_pool[_slash_cursor]
	_slash_cursor = (_slash_cursor + 1) % MAX_SLASH_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	mi.position = pos
	mi.rotation = Vector3(
		randf_range(-0.52, 0.52),
		randf_range(0.0, TAU),
		randf_range(-0.48, 0.48)
	)
	var s0 := size * 0.42
	mi.scale = Vector3(s0, 1.0, s0)
	mi.visible = true
	mat.albedo_color = Color(col.r * 2.6, col.g * 2.6, col.b * 2.6, 0.96)
	item["life"] = duration
	item["max_life"] = duration
	item["s0"] = s0
	item["s1"] = size
	item["color"] = col
	item["sweep"] = sweep_speed


func _spawn_starburst(
	pos: Vector3,
	col: Color,
	size: float,
	duration: float,
	boost: float = 2.6
) -> void:
	var item: Dictionary = _starburst_pool[_starburst_cursor]
	_starburst_cursor = (_starburst_cursor + 1) % MAX_STARBURST_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	mi.position = pos
	var scaled_sz := size * 0.56
	mi.scale = Vector3.ONE * (scaled_sz * 0.2)
	mi.visible = true
	mat.albedo_color = Color(col.r * boost, col.g * boost, col.b * boost, 0.96)
	item["life"] = duration
	item["max_life"] = duration
	item["size"] = scaled_sz
	item["color"] = col
	item["boost"] = boost


func _spawn_ono(
	pos: Vector3,
	text: String,
	fill_col: Color,
	accent_col: Color,
	scale_mult: float = 1.25,
	duration: float = 1.1,
	cooldown: float = -1.0
) -> void:
	if _ono_cooldowns.has(text):
		return
	_ono_cooldowns[text] = cooldown if cooldown > 0.0 else (0.28 if text == "斬!" else 0.42)

	var item: Dictionary = _ono_pool[_ono_cursor]
	_ono_cursor = (_ono_cursor + 1) % MAX_ONO_POOL
	var holder: Node3D = item["root"]
	var lbl: Label3D = item["label"]
	var flash_mi: MeshInstance3D = item["flash"]
	var flash_mat: StandardMaterial3D = item["flash_mat"]

	holder.position = pos + Vector3(randf_range(-0.45, 0.45), 0.0, randf_range(-0.45, 0.45))
	holder.visible = true
	lbl.text = text
	lbl.scale = Vector3.ONE * (scale_mult * 0.16)
	lbl.modulate = Color(fill_col.r, fill_col.g, fill_col.b, 1.0)
	lbl.outline_modulate = Color(0.05, 0.02, 0.07, 1.0)

	flash_mi.visible = true
	flash_mi.scale = Vector3.ONE * (scale_mult * 0.5)
	flash_mat.albedo_color = Color(accent_col.r * 1.65, accent_col.g * 1.65, accent_col.b * 1.65, 0.78)

	item["life"] = duration
	item["max_life"] = duration
	item["scale"] = scale_mult
	item["vy"] = 1.65
	item["fill"] = fill_col
	item["accent"] = accent_col


func _spawn_decal(pos: Vector3, tex: Texture2D, size: Vector3, tint: Color, duration: float) -> void:
	var item: Dictionary = _decal_pool[_decal_cursor]
	_decal_cursor = (_decal_cursor + 1) % MAX_DECAL_POOL
	var dec: Decal = item["node"]
	dec.position = Vector3(pos.x, pos.y + 0.3, pos.z)
	dec.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
	dec.size = size
	dec.texture_albedo = tex
	dec.modulate = tint
	dec.visible = true
	item["life"] = duration
	item["base_alpha"] = tint.a


func _spawn_particles(
	pos: Vector3,
	col: Color,
	count: int,
	lifetime: float,
	speed: float,
	gravity_y: float,
	quad_size: float,
	dir: Vector3,
	spread_radius: float,
	kind: int = ParticleKind.SPARK
) -> void:
	var item: Dictionary = _particle_pool[_particle_cursor]
	_particle_cursor = (_particle_cursor + 1) % MAX_PARTICLE_POOL
	var p: GPUParticles3D = item["node"]
	var pm: ParticleProcessMaterial = item["pm"]
	var qm: StandardMaterial3D = item["qm"]
	var q: QuadMesh = item["quad"]

	var scaled_count := maxi(6, int(round(float(count) * _particle_scale)))
	p.position = pos
	p.lifetime = lifetime
	p.amount = scaled_count
	pm.emission_sphere_radius = maxf(0.15, spread_radius)
	pm.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	pm.initial_velocity_min = speed * 0.42
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0.0, gravity_y, 0.0)
	pm.scale_min = 0.72
	pm.scale_max = 1.28

	match kind:
		ParticleKind.CLOUD:
			qm.albedo_texture = _tex_edo_cloud
			qm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			qm.albedo_color = Color(1.15, 1.15, 1.15, 1.0)
			q.size = Vector2(quad_size, quad_size)
			pm.color = col
			pm.color_ramp = _grad_fade_soft
			pm.scale_curve = _curve_cloud_scale
			pm.spread = 135.0
			pm.damping_min = 1.8
			pm.damping_max = 3.2
			pm.angle_min = -35.0
			pm.angle_max = 35.0
			pm.angular_velocity_min = -45.0
			pm.angular_velocity_max = 45.0
		ParticleKind.PETAL:
			qm.albedo_texture = _tex_sakura_petal
			qm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			qm.albedo_color = Color(1.35, 1.35, 1.35, 1.0)
			q.size = Vector2(quad_size * 0.92, quad_size * 1.08)
			pm.color = col
			pm.color_ramp = _grad_fade_soft
			pm.scale_curve = _curve_petal_scale
			pm.spread = 155.0
			pm.damping_min = 1.2
			pm.damping_max = 2.6
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -160.0
			pm.angular_velocity_max = 160.0
		ParticleKind.OFUDA:
			qm.albedo_texture = _tex_ofuda
			qm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			qm.albedo_color = Color(1.22, 1.22, 1.22, 1.0)
			q.size = Vector2(quad_size * 0.56, quad_size * 1.14)
			pm.color = col
			pm.color_ramp = _grad_fade_crisp
			pm.scale_curve = _curve_petal_scale
			pm.spread = 85.0
			pm.damping_min = 1.0
			pm.damping_max = 2.0
			pm.angle_min = -32.0
			pm.angle_max = 32.0
			pm.angular_velocity_min = -95.0
			pm.angular_velocity_max = 95.0
		ParticleKind.FLAME:
			qm.albedo_texture = _tex_flame_wisp
			qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			qm.albedo_color = Color(2.4, 2.4, 2.4, 1.0)
			q.size = Vector2(quad_size * 0.78, quad_size * 1.28)
			pm.color = col
			pm.color_ramp = _grad_fade_flame
			pm.scale_curve = _curve_flame_scale
			pm.spread = 95.0
			pm.damping_min = 0.8
			pm.damping_max = 1.8
			pm.angle_min = -22.0
			pm.angle_max = 22.0
			pm.angular_velocity_min = -35.0
			pm.angular_velocity_max = 35.0
		ParticleKind.SHARD:
			qm.albedo_texture = _tex_shard
			qm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			qm.albedo_color = Color(1.06, 1.06, 1.06, 1.0)
			q.size = Vector2(quad_size * 0.96, quad_size * 1.12)
			pm.color = col
			pm.color_ramp = _grad_fade_crisp
			pm.scale_curve = _curve_shard_scale
			pm.spread = 120.0
			pm.damping_min = 0.15
			pm.damping_max = 0.55
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -320.0
			pm.angular_velocity_max = 320.0
		_:
			qm.albedo_texture = _tex_spark_stroke
			qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			qm.albedo_color = Color(2.6, 2.6, 2.6, 1.0)
			q.size = Vector2(quad_size * 0.75, quad_size * 1.22)
			pm.color = col
			pm.color_ramp = _grad_fade_crisp
			pm.scale_curve = _curve_spark_scale
			pm.spread = 175.0
			pm.damping_min = 0.4
			pm.damping_max = 1.2
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -220.0
			pm.angular_velocity_max = 220.0

	p.visible = true
	p.restart()
	p.emitting = true
	item["life"] = lifetime + 0.15


# =============================================================================
# Jagged Multi-Segment Lightning, Twin-Helix Possess Ribbon, Pillars & Arrows
# =============================================================================

func spawn_tanzen_sword_wave_arc(pos: Vector3, tangent_dir: Vector3, is_blood: bool) -> void:
	var c_arc := Color(0.98, 0.16, 0.22) if is_blood else Color(0.28, 0.88, 1.0)
	var c_foam := Color(1.0, 0.72, 0.68) if is_blood else Color(0.92, 0.99, 1.0)
	var item: Dictionary = _slash_pool[_slash_cursor]
	_slash_cursor = (_slash_cursor + 1) % MAX_SLASH_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	var yaw := atan2(tangent_dir.x, tangent_dir.z)
	mi.position = pos
	mi.rotation = Vector3(randf_range(-0.18, 0.18), yaw, randf_range(-0.22, 0.22))
	var s0 := 1.15
	mi.scale = Vector3(s0, 1.0, s0)
	mi.visible = true
	mat.albedo_color = Color(c_arc.r * 2.8, c_arc.g * 2.8, c_arc.b * 2.8, 0.96)
	item["life"] = 0.28
	item["max_life"] = 0.28
	item["s0"] = s0
	item["s1"] = 2.85
	item["color"] = c_arc
	item["sweep"] = 13.5
	_spawn_particles(pos, c_foam, 4, 0.20, 3.6, -2.4, 0.20, tangent_dir, 0.16, ParticleKind.SPARK)


func _emit_crossed_segment(im: ImmediateMesh, a: Vector3, b: Vector3, half_w: float) -> void:
	var dir := b - a
	if dir.length_squared() < 0.00001:
		return
	var dn := dir.normalized()
	var ref_up := Vector3.UP if absf(dn.y) < 0.94 else Vector3.RIGHT
	var side_a := dn.cross(ref_up).normalized() * half_w
	var side_b := dn.cross(side_a).normalized() * half_w
	for side in [side_a, side_b]:
		im.surface_add_vertex(a - side)
		im.surface_add_vertex(a + side)
		im.surface_add_vertex(b + side)
		im.surface_add_vertex(a - side)
		im.surface_add_vertex(b + side)
		im.surface_add_vertex(b - side)


func _emit_volumetric_tube(
	im: ImmediateMesh,
	a: Vector3,
	b: Vector3,
	r0: float,
	r1: float,
	sides: int,
	c0: Color,
	c1: Color
) -> void:
	var diff := b - a
	if diff.length_squared() < 0.00001:
		return
	var dn := diff.normalized()
	var ref := Vector3.UP if absf(dn.y) < 0.92 else Vector3.RIGHT
	var right := dn.cross(ref).normalized()
	var fwd := right.cross(dn).normalized()
	var inv_s := TAU / float(sides)
	for s in range(sides):
		var a0 := float(s) * inv_s
		var a1 := float(s + 1) * inv_s
		var n0 := right * cos(a0) + fwd * sin(a0)
		var n1 := right * cos(a1) + fwd * sin(a1)
		var p00 := a + n0 * r0
		var p01 := a + n1 * r0
		var p10 := b + n0 * r1
		var p11 := b + n1 * r1
		im.surface_set_color(c0); im.surface_set_normal(n0); im.surface_add_vertex(p00)
		im.surface_set_color(c0); im.surface_set_normal(n1); im.surface_add_vertex(p01)
		im.surface_set_color(c1); im.surface_set_normal(n1); im.surface_add_vertex(p11)
		im.surface_set_color(c0); im.surface_set_normal(n0); im.surface_add_vertex(p00)
		im.surface_set_color(c1); im.surface_set_normal(n1); im.surface_add_vertex(p11)
		im.surface_set_color(c1); im.surface_set_normal(n0); im.surface_add_vertex(p10)


func _build_fractal_bolt_points(p_start: Vector3, p_end: Vector3, segments: int, jitter_scale: float) -> PackedVector3Array:
	var pts: PackedVector3Array = PackedVector3Array()
	pts.resize(segments + 1)
	pts[0] = p_start
	pts[segments] = p_end
	var axis := p_end - p_start
	var dn := axis.normalized() if axis.length_squared() > 0.001 else Vector3.DOWN
	var ref := Vector3.FORWARD if absf(dn.z) < 0.9 else Vector3.RIGHT
	var side_u := dn.cross(ref).normalized()
	var side_v := side_u.cross(dn).normalized()
	for i in range(1, segments):
		var frac := float(i) / float(segments)
		var env := sin(frac * PI)
		var sharp := 1.0 if (i % 2 == 0) else 0.65
		var off_u := randf_range(-1.0, 1.0) * jitter_scale * env * sharp
		var off_v := randf_range(-1.0, 1.0) * jitter_scale * env * sharp
		pts[i] = p_start.lerp(p_end, frac) + side_u * off_u + side_v * off_v
	return pts


func _spawn_lightning_bolt(ground_pos: Vector3, height: float, col: Color, duration: float) -> void:
	var item: Dictionary = _beam_pool[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % MAX_BEAM_POOL
	var holder: Node3D = item["root"]
	var core_im: ImmediateMesh = item["core_im"]
	var outer_im: ImmediateMesh = item["outer_im"]
	var core_mat: StandardMaterial3D = item["core_mat"]
	var outer_mat: StandardMaterial3D = item["outer_mat"]
	core_mat.vertex_color_use_as_albedo = true
	outer_mat.vertex_color_use_as_albedo = true

	# Build 20-segment jagged Anime Sky-to-Ground Volumetric 3D Lightning Trunk + 6 Forked Branches + 5 Ground Root Arcs!
	var segments := 20
	var sky_p := Vector3(randf_range(-1.8, 1.8), height, randf_range(-1.8, 1.8))
	var pts := _build_fractal_bolt_points(sky_p, Vector3.ZERO, segments, 2.45)

	var col_core_top := Color(0.95, 0.99, 1.0, 1.0)
	var col_core_bot := col.lerp(Color.WHITE, 0.85)
	var col_outer_top := col.lerp(Color(0.24, 0.62, 1.0), 0.35)
	var col_outer_bot := col.lerp(Color(0.88, 0.98, 1.0), 0.30)

	var branch_pairs: Array = []
	var ground_pairs: Array = []

	# Collect 6 forked main 3D branches + secondary sub-twigs
	var branch_joints := [3, 6, 9, 12, 15, 17]
	for b_idx in branch_joints:
		var origin := pts[b_idx]
		var az := randf_range(0.0, TAU)
		var horiz := Vector3(cos(az), -randf_range(0.55, 1.05), sin(az)).normalized()
		var b_len := randf_range(3.8, 7.2)
		var b_pts := _build_fractal_bolt_points(origin, origin + horiz * b_len, 5, 1.05)
		branch_pairs.append({ "pts": b_pts, "r0": 0.16, "r1": 0.03 })
		# Secondary twig off joint 2 of main branch
		var twig_orig := b_pts[2]
		var twig_dir := (horiz + Vector3(randf_range(-0.6, 0.6), -0.45, randf_range(-0.6, 0.6))).normalized()
		var twig_pts := _build_fractal_bolt_points(twig_orig, twig_orig + twig_dir * randf_range(1.8, 3.2), 3, 0.55)
		branch_pairs.append({ "pts": twig_pts, "r0": 0.09, "r1": 0.015 })

	# Collect 5 jagged ground-crawling electric root arcs radiating from impact point
	for g_idx in range(5):
		var ga := (float(g_idx) / 5.0) * TAU + randf_range(-0.28, 0.28)
		var gr := randf_range(3.6, 6.2)
		var g_end := Vector3(cos(ga) * gr, 0.14, sin(ga) * gr)
		var g_pts := _build_fractal_bolt_points(Vector3(0.0, 0.24, 0.0), g_end, 5, 0.72)
		for gi in range(1, g_pts.size() - 1):
			g_pts[gi].y = clampf(g_pts[gi].y, 0.08, 0.45)
		ground_pairs.append(g_pts)

	# 1. Volumetric 6-sided 3D Blazing Plasma Core
	core_im.clear_surfaces()
	core_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var f0 := float(i) / float(segments)
		var f1 := float(i + 1) / float(segments)
		var r0 := lerpf(0.44, 0.17, f0)
		var r1 := lerpf(0.44, 0.17, f1)
		_emit_volumetric_tube(core_im, pts[i], pts[i + 1], r0, r1, 6, col_core_top.lerp(col_core_bot, f0), col_core_top.lerp(col_core_bot, f1))
	for br in branch_pairs:
		var b_pts: PackedVector3Array = br["pts"]
		var br0: float = float(br["r0"])
		var br1: float = float(br["r1"])
		for k in range(b_pts.size() - 1):
			var kf0 := float(k) / float(b_pts.size() - 1)
			var kf1 := float(k + 1) / float(b_pts.size() - 1)
			_emit_volumetric_tube(core_im, b_pts[k], b_pts[k + 1], lerpf(br0, br1, kf0), lerpf(br0, br1, kf1), 5, col_core_bot, col_core_top * 0.75)
	for g_pts_v in ground_pairs:
		var g_pts: PackedVector3Array = g_pts_v
		for k in range(g_pts.size() - 1):
			var kf0 := float(k) / float(g_pts.size() - 1)
			var kf1 := float(k + 1) / float(g_pts.size() - 1)
			_emit_volumetric_tube(core_im, g_pts[k], g_pts[k + 1], lerpf(0.18, 0.03, kf0), lerpf(0.18, 0.03, kf1), 5, col_core_bot, col_outer_top * 0.85)
	core_im.surface_end()

	# 2. Concentric Volumetric 6-sided 3D Electric Glow Sheath
	outer_im.clear_surfaces()
	outer_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var f0 := float(i) / float(segments)
		var f1 := float(i + 1) / float(segments)
		_emit_volumetric_tube(outer_im, pts[i], pts[i + 1], lerpf(1.12, 0.46, f0), lerpf(1.12, 0.46, f1), 6, col_outer_top.lerp(col_outer_bot, f0), col_outer_top.lerp(col_outer_bot, f1))
	for br in branch_pairs:
		var b_pts: PackedVector3Array = br["pts"]
		var br0: float = float(br["r0"]) * 2.5
		var br1: float = float(br["r1"]) * 2.5
		for k in range(b_pts.size() - 1):
			var kf0 := float(k) / float(b_pts.size() - 1)
			var kf1 := float(k + 1) / float(b_pts.size() - 1)
			_emit_volumetric_tube(outer_im, b_pts[k], b_pts[k + 1], lerpf(br0, br1, kf0), lerpf(br0, br1, kf1), 5, col_outer_top, col_outer_top * 0.60)
	for g_pts_v in ground_pairs:
		var g_pts: PackedVector3Array = g_pts_v
		for k in range(g_pts.size() - 1):
			var kf0 := float(k) / float(g_pts.size() - 1)
			var kf1 := float(k + 1) / float(g_pts.size() - 1)
			_emit_volumetric_tube(outer_im, g_pts[k], g_pts[k + 1], lerpf(0.45, 0.08, kf0), lerpf(0.45, 0.08, kf1), 5, col_outer_bot, col_outer_top * 0.65)
	outer_im.surface_end()

	holder.position = ground_pos
	holder.rotation = Vector3.ZERO
	holder.scale = Vector3.ONE
	holder.visible = true

	var core_col := col.lerp(Color.WHITE, 0.78)
	core_mat.albedo_color = Color(core_col.r * 5.8, core_col.g * 5.8, core_col.b * 5.8, 1.0)
	outer_mat.albedo_color = Color(col.r * 2.6, col.g * 2.6, col.b * 2.6, 0.72)
	item["life"] = duration
	item["max_life"] = duration
	item["core_color"] = core_col
	item["outer_color"] = col
	item["core_boost"] = 5.8
	item["outer_boost"] = 2.6
	item["kind"] = BeamKind.LIGHTNING


func spawn_possess_beam(from_pos: Vector3, to_pos: Vector3) -> void:
	# Twin-helix twisting violet-crimson spirit ribbon + soft additive wisp burst + glowing trail particles
	var item: Dictionary = _beam_pool[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % MAX_BEAM_POOL
	var holder: Node3D = item["root"]
	var core_im: ImmediateMesh = item["core_im"]
	var outer_im: ImmediateMesh = item["outer_im"]
	var core_mat: StandardMaterial3D = item["core_mat"]
	var outer_mat: StandardMaterial3D = item["outer_mat"]
	core_mat.vertex_color_use_as_albedo = false
	outer_mat.vertex_color_use_as_albedo = false
	var diff := to_pos - from_pos
	var dist := maxf(0.25, diff.length())
	var fwd := diff / dist if diff.length_squared() > 0.0001 else Vector3.UP
	var ref_up := Vector3.UP if absf(fwd.y) < 0.94 else Vector3.RIGHT
	var right := fwd.cross(ref_up).normalized()
	var up := right.cross(fwd).normalized()

	var segs := 16
	var turns := clampf(dist * 0.42, 1.4, 3.5) * TAU
	var phase := _elapsed_time * 12.0
	var helix_r := clampf(dist * 0.065, 0.16, 0.44)

	core_im.clear_surfaces()
	core_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	outer_im.clear_surfaces()
	outer_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)

	var prev_a := Vector3.ZERO
	var prev_b := Vector3.ZERO
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var env := sin(t * PI)
		var rad := helix_r * (0.25 + 0.75 * env)
		var ang_a := t * turns + phase
		var ang_b := ang_a + PI
		var spine := fwd * (t * dist)
		var pt_a := spine + (right * cos(ang_a) + up * sin(ang_a)) * rad
		var pt_b := spine + (right * cos(ang_b) + up * sin(ang_b)) * rad
		if i > 0:
			var w_core := 0.065 * (0.45 + 0.75 * env)
			var w_outer := 0.165 * (0.40 + 0.85 * env)
			_emit_crossed_segment(core_im, prev_a, pt_a, w_core)
			_emit_crossed_segment(core_im, prev_b, pt_b, w_core * 0.85)
			_emit_crossed_segment(outer_im, prev_a, pt_a, w_outer)
			_emit_crossed_segment(outer_im, prev_b, pt_b, w_outer)
		prev_a = pt_a
		prev_b = pt_b

	core_im.surface_end()
	outer_im.surface_end()

	holder.position = from_pos
	holder.rotation = Vector3.ZERO
	holder.scale = Vector3.ONE
	holder.visible = true

	var violet_col := Color(0.92, 0.36, 1.0)
	var crimson_col := Color(0.96, 0.12, 0.46)
	core_mat.albedo_color = Color(violet_col.r * 3.6, violet_col.g * 3.6, violet_col.b * 3.6, 0.98)
	outer_mat.albedo_color = Color(crimson_col.r * 2.4, crimson_col.g * 2.4, crimson_col.b * 2.4, 0.76)

	var duration := 0.24
	item["life"] = duration
	item["max_life"] = duration
	item["core_color"] = violet_col
	item["outer_color"] = crimson_col
	item["core_boost"] = 3.6
	item["outer_boost"] = 2.4
	item["kind"] = BeamKind.HELIX

	# Soft additive spirit wisp burst at target + glowing trail particles along the helix
	_spawn_particles(to_pos, Color(0.86, 0.20, 0.96), 12, 0.48, 2.4, 1.1, 0.44, Vector3(0.0, 1.0, 0.0), 0.42, ParticleKind.FLAME)
	var mid_pos := from_pos.lerp(to_pos, 0.52)
	_spawn_particles(mid_pos, Color(0.96, 0.28, 0.72), 8, 0.38, 1.6, 0.8, 0.22, fwd, 0.35, ParticleKind.SPARK)


# =============================================================================
# Sprint 3 Tactile Combat Juice, Morphs, Death Ink Dissolve & World Ambience
# =============================================================================

func spawn_melee_slash(
	pos: Vector3,
	yaw: float,
	col: Color = Color(1.0, 0.95, 0.78),
	size: float = 1.55,
	sweep_speed: float = 7.4
) -> void:
	# Bold, unmistakable Vagabond / Okami ink-edged blade slash arc readable at 44m RTS zoom!
	var item: Dictionary = _slash_pool[_slash_cursor]
	_slash_cursor = (_slash_cursor + 1) % MAX_SLASH_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var clamped_sz := clampf(size, 1.35, 2.45)
	mi.position = pos + fwd * (clamped_sz * 0.28) + Vector3(0.0, 1.12, 0.0)
	mi.rotation = Vector3(
		randf_range(-0.34, 0.34),
		yaw + randf_range(-0.46, 0.46),
		randf_range(-0.34, 0.34)
	)
	var s0 := clamped_sz * 0.46
	mi.scale = Vector3(s0, 1.0, s0)
	mi.visible = true
	mat.albedo_color = Color(col.r * 2.75, col.g * 2.75, col.b * 2.75, 0.96)
	item["life"] = 0.30
	item["max_life"] = 0.30
	item["s0"] = s0
	item["s1"] = clamped_sz * 1.12
	item["color"] = col
	item["sweep"] = sweep_speed if randf() > 0.5 else -sweep_speed
	_spawn_particles(mi.position, col, 8, 0.28, 4.4, -7.8, 0.20, fwd + Vector3(0.0, 0.42, 0.0), 0.24, ParticleKind.SPARK)


func spawn_death_ink_puff(pos: Vector3, is_boss: bool = false) -> void:
	# Expressive Sumi-e ink cloud dissolve when a fallen warrior enters the 1.25s death queue
	var count := 22 if is_boss else 10
	var qsz := 0.88 if is_boss else 0.54
	_spawn_particles(
		pos + Vector3(0.0, 0.65, 0.0),
		Color(0.11, 0.09, 0.16),
		count, 0.95, 2.0, 0.75, qsz, Vector3(0.0, 1.0, 0.0), 0.75 if is_boss else 0.45,
		ParticleKind.CLOUD
	)
	if is_boss:
		_spawn_ring(pos + Vector3(0.0, 0.16, 0.0), Color(0.18, 0.10, 0.24), 0.5, 4.8, 0.85, 1.6, _tex_enso_ring, 1.8)
		_spawn_particles(pos + Vector3(0.0, 0.95, 0.0), Color(1.0, 0.78, 0.88), 18, 1.35, 3.0, 0.4, 0.32, Vector3(0.0, 1.0, 0.0), 0.95, ParticleKind.PETAL)


func spawn_ondeko_pulse(pos: Vector3) -> void:
	# Expanding golden taiko soundwave ripples during Demon Ondeko DanceSpin
	_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(1.0, 0.84, 0.26), 0.7, 6.4, 0.72, 2.5, _tex_enso_ring, 3.6, 0.35, true)
	_spawn_ring(pos + Vector3(0.0, 0.48, 0.0), Color(1.0, 0.32, 0.18), 0.5, 4.8, 0.56, 2.2, _tex_enso_ring, -3.2, 0.55)
	_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.86, 0.34), 12, 0.55, 3.6, 1.2, 0.22, Vector3(0.0, 1.0, 0.0), 0.85, ParticleKind.SPARK)


func spawn_jorogumo_morph_burst(pos: Vector3, to_spider: bool) -> void:
	# Dramatic violet-ink metamorphosis burst when Jorogumo shifts Maiden <-> Spider
	var ring_col := Color(0.66, 0.18, 0.96) if to_spider else Color(0.92, 0.36, 0.78)
	var accent_col := Color(0.28, 0.96, 0.48) if to_spider else Color(0.84, 0.42, 1.0)
	_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), ring_col, 0.5, 6.2, 0.82, 2.6, _tex_enso_ring, 2.6)
	_spawn_ring(pos + Vector3(0.0, 0.36, 0.0), accent_col, 0.4, 4.6, 0.68, 2.3, _tex_cursed_seal, -2.1)
	_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.24, 0.08, 0.34), 24, 1.05, 3.8, 1.1, 0.86, Vector3(0.0, 1.0, 0.0), 1.15, ParticleKind.CLOUD)
	_spawn_particles(pos + Vector3(0.0, 1.1, 0.0), ring_col, 24, 0.85, 5.0, -4.5, 0.26, Vector3(0.0, 1.0, 0.0), 0.95, ParticleKind.SPARK)
	_spawn_light(pos + Vector3(0.0, 2.2, 0.0), ring_col, 6.4, 13.5, 0.72)


func spawn_chimney_smoke(pos: Vector3, warm_tint: bool = true) -> void:
	# Soft Sumi-e chimney / forge smoke puff (zero extra persistent GPU emitters)
	var col := Color(0.76, 0.72, 0.68) if warm_tint else Color(0.32, 0.18, 0.22)
	_spawn_particles(pos, col, 6, 2.4, 1.35, 0.55, 0.72, Vector3(0.25, 1.0, 0.12), 0.38, ParticleKind.CLOUD)


func spawn_construction_complete_burst(pos: Vector3, radius: float = 3.0) -> void:
	# Deduplicate within 0.8s per building bucket so sim event + completion transition never double-stack!
	var bucket := Vector2i(roundi(pos.x / 6.0), roundi(pos.z / 6.0))
	if _construction_burst_times.has(bucket):
		var prev_t: float = float(_construction_burst_times[bucket])
		if (_elapsed_time - prev_t) < 0.8:
			return
	_construction_burst_times[bucket] = _elapsed_time

	var safe_r := clampf(radius, 1.5, 9.0)
	var outer_r := maxf(6.8, safe_r * 2.5)

	# 1. Golden calligraphic Enso dedication rings expanding outward
	_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(1.0, 0.88, 0.38), maxf(1.2, safe_r * 0.42), outer_r, 1.15, 2.4, _tex_enso_ring, 1.35)
	_spawn_ring(pos + Vector3(0.0, 0.34, 0.0), Color(1.0, 0.96, 0.72), maxf(0.8, safe_r * 0.30), maxf(4.8, safe_r * 1.75), 0.92, 2.2, _tex_enso_ring, -1.65, 0.18)

	# 2. Billowing outward earthen dust ring around perimeter as bamboo scaffolding drops!
	var perim_r := maxf(1.6, safe_r * 0.78)
	for di in range(4):
		var a := float(di) * (TAU * 0.25) + 0.38
		var out_dir := Vector3(cos(a), 0.28, sin(a)).normalized()
		var p_edge := pos + Vector3(cos(a) * perim_r, 0.42, sin(a) * perim_r)
		_spawn_particles(p_edge, Color(0.86, 0.78, 0.64), 8, 1.15, 3.6, 0.45, 0.86, out_dir, 0.75, ParticleKind.CLOUD)

	# 3. Rising golden celebration sparks + floating sakura petals + white Shinto Ofuda talismans!
	_spawn_particles(pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.92, 0.44), 34, 1.40, 4.6, 1.4, 0.28, Vector3(0.0, 1.0, 0.0), maxf(2.0, safe_r * 0.85), ParticleKind.SPARK)
	_spawn_particles(pos + Vector3(0.0, 1.9, 0.0), Color(1.0, 0.80, 0.90), 36, 1.85, 3.6, 0.75, 0.38, Vector3(0.0, 1.0, 0.0), maxf(2.4, safe_r * 0.95), ParticleKind.PETAL)
	_spawn_particles(pos + Vector3(0.0, 1.7, 0.0), Color(1.0, 0.97, 0.88), 16, 1.95, 3.2, 1.35, 0.48, Vector3(0.0, 1.0, 0.0), maxf(1.8, safe_r * 0.75), ParticleKind.OFUDA)
	_spawn_light(pos + Vector3(0.0, 3.8, 0.0), Color(1.0, 0.86, 0.42), 6.8, maxf(18.0, safe_r * 5.8), 1.10)

	# 4. Crisp 完成! manga dedication kanji stamp
	_spawn_ono(pos + Vector3(0.0, 3.8, 0.0), "完成!", Color(1.0, 0.94, 0.46), Color(1.0, 0.68, 0.18), 1.34, 1.25)


func spawn_stuck_arrow(
	hit_pos: Vector3,
	flight_dir: Vector3,
	is_flaming: bool = false,
	attach_node: Node3D = null,
	local_offset: Vector3 = Vector3.ZERO,
	local_basis: Basis = Basis.IDENTITY,
	attach_skel: Skeleton3D = null,
	attach_bone_idx: int = -1
) -> void:
	# Zero-GC pooled 3D feudal Japanese arrow sticking cleanly into Skeleton bones, enemies, OR ground/buildings!
	if _stuck_arrow_pool.is_empty():
		return
	var slot: Dictionary = _stuck_arrow_pool[_stuck_arrow_cursor]
	_stuck_arrow_cursor = (_stuck_arrow_cursor + 1) % MAX_STUCK_ARROWS

	var aroot: Node3D = slot["root"]
	var fmi: MeshInstance3D = slot["flame_mi"]
	fmi.visible = is_flaming
	fmi.scale = Vector3.ONE

	if attach_skel != null and is_instance_valid(attach_skel) and attach_bone_idx >= 0 and attach_bone_idx < attach_skel.get_bone_count():
		var loc_b := local_basis.orthonormalized()
		var world_b := loc_b
		var world_p := hit_pos
		if attach_skel.is_inside_tree():
			var bone_global := attach_skel.global_transform * attach_skel.get_bone_global_pose(attach_bone_idx)
			world_b = bone_global.basis.orthonormalized() * loc_b
			world_p = bone_global * local_offset
			aroot.global_transform = Transform3D(world_b, world_p)
		else:
			aroot.position = hit_pos
			aroot.basis = loc_b
			aroot.scale = Vector3.ONE
		aroot.visible = true

		slot["attach_skel"] = attach_skel
		slot["attach_bone_idx"] = attach_bone_idx
		slot["attach_node"] = attach_node
		slot["local_offset"] = local_offset
		slot["local_basis"] = loc_b
		slot["base_basis"] = world_b
		slot["base_pos"] = world_p
		slot["last_world_pos"] = world_p
		slot["last_world_basis"] = world_b
		slot["last_scale"] = 1.0
		slot["detach_start_scale"] = 1.0
		slot["fade_dur"] = 0.65
		slot["flight_dir"] = flight_dir.normalized() if flight_dir.length_squared() > 0.0001 else Vector3.DOWN
		slot["life"] = 8.5
		slot["max_life"] = 8.5
		slot["age"] = 0.0
		slot["quiver_phase"] = randf_range(0.0, TAU)
		slot["settled"] = false
		slot["flaming"] = is_flaming
		return

	if attach_node != null and is_instance_valid(attach_node):
		var loc_b := local_basis.orthonormalized()
		var world_b := loc_b
		var world_p := hit_pos
		if attach_node.is_inside_tree():
			world_b = attach_node.global_transform.basis.orthonormalized() * loc_b
			world_p = attach_node.to_global(local_offset)
			aroot.global_transform = Transform3D(world_b, world_p)
		else:
			aroot.position = hit_pos
			aroot.basis = loc_b
			aroot.scale = Vector3.ONE
		aroot.visible = true

		slot["attach_skel"] = null
		slot["attach_bone_idx"] = -1
		slot["attach_node"] = attach_node
		slot["local_offset"] = local_offset
		slot["local_basis"] = loc_b
		slot["base_basis"] = world_b
		slot["base_pos"] = world_p
		slot["last_world_pos"] = world_p
		slot["last_world_basis"] = world_b
		slot["last_scale"] = 1.0
		slot["detach_start_scale"] = 1.0
		slot["fade_dur"] = 0.65
		slot["flight_dir"] = flight_dir.normalized() if flight_dir.length_squared() > 0.0001 else Vector3.DOWN
		slot["life"] = 8.5
		slot["max_life"] = 8.5
		slot["age"] = 0.0
		slot["quiver_phase"] = randf_range(0.0, TAU)
		slot["settled"] = false
		slot["flaming"] = is_flaming
		return

	var dir := flight_dir.normalized() if flight_dir.length_squared() > 0.0001 else Vector3(randf_range(-0.18, 0.18), -1.0, randf_range(-0.18, 0.18)).normalized()
	# Guarantee downward penetration angle into the terrain so ground arrows always stick cleanly
	if dir.y > -0.22:
		dir = Vector3(dir.x, -0.58, dir.z).normalized()

	var up_ref := Vector3.UP if absf(dir.y) < 0.96 else Vector3.FORWARD
	var right_v := up_ref.cross(dir).normalized()
	var up_v := dir.cross(right_v).normalized()
	var base_b := Basis(right_v, up_v, dir)

	aroot.global_transform = Transform3D(base_b, hit_pos)
	aroot.visible = true

	slot["attach_skel"] = null
	slot["attach_bone_idx"] = -1
	slot["attach_node"] = null
	slot["local_offset"] = Vector3.ZERO
	slot["local_basis"] = Basis.IDENTITY
	slot["base_basis"] = base_b
	slot["base_pos"] = hit_pos
	slot["last_world_pos"] = hit_pos
	slot["last_world_basis"] = base_b
	slot["last_scale"] = 1.0
	slot["detach_start_scale"] = 1.0
	slot["fade_dur"] = 0.65
	slot["flight_dir"] = dir
	slot["life"] = 9.0
	slot["max_life"] = 9.0
	slot["age"] = 0.0
	slot["quiver_phase"] = randf_range(0.0, TAU)
	slot["settled"] = false
	slot["flaming"] = is_flaming


func spawn_ground_fire(pos: Vector3, scale_val: float = 1.0, duration: float = 5.5) -> void:
	# Zero-GC pooled persistent burning ground fire patch seated flush on terrain height!
	if _ground_fire_pool.is_empty():
		return
	var slot: Dictionary = _ground_fire_pool[_ground_fire_cursor]
	_ground_fire_cursor = (_ground_fire_cursor + 1) % MAX_GROUND_FIRES

	var gy := _sample_ground_y(pos.x, pos.z, pos.y)
	var sc := clampf(scale_val, 0.55, 2.2)
	var dur := clampf(duration, 2.0, 9.0)

	var groot: Node3D = slot["root"]
	groot.position = Vector3(pos.x, gy, pos.z)
	groot.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
	groot.visible = true

	var coal_mi: MeshInstance3D = slot["coal_mi"]
	var coal_r := 0.95 * sc
	coal_mi.scale = Vector3(coal_r, 1.0, coal_r)

	var coal_mat: ShaderMaterial = slot["coal_mat"]
	coal_mat.set_shader_parameter("tint_color", Color(1.0, 0.42, 0.10, 0.72))
	coal_mat.set_shader_parameter("hdr_boost", 1.9)

	slot["life"] = dur
	slot["max_life"] = dur
	slot["age"] = 0.0
	slot["phase"] = randf_range(0.0, TAU)
	slot["scale"] = sc
	slot["wisp_cd"] = randf_range(0.25, 0.75)


func spawn_dragonfire_detonation(pos: Vector3) -> void:
	# Massive Shiro & Kansai Dragon inferno detonation + 5 persistent ground fire patches!
	var gy := _sample_ground_y(pos.x, pos.z, pos.y)
	var gpos := Vector3(pos.x, gy, pos.z)

	# 1. Massive incandescent white-gold core starburst
	_spawn_starburst(gpos + Vector3(0.0, 1.45, 0.0), Color(1.0, 0.96, 0.72), 5.4, 0.48, 3.4)

	# 2. Twin expanding terrain-conforming fire shockwave Enso rings (5.8m vermilion-orange + 4.0m white-gold)
	_spawn_ring(gpos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.34, 0.08), 0.75, 5.8, 0.84, 3.0, _tex_enso_ring, 2.4, 0.0, true)
	_spawn_ring(gpos + Vector3(0.0, 0.28, 0.0), Color(1.0, 0.94, 0.62), 0.50, 4.0, 0.64, 3.4, _tex_enso_ring, -3.1, 0.0, true)

	# 3. Towering volcanic flame burst: 75 HDR flames + 44 golden embers + 28 dark volcanic ash smoke plumes
	_spawn_particles(gpos + Vector3(0.0, 0.75, 0.0), Color(1.0, 0.46, 0.10), 75, 1.38, 8.2, -1.8, 0.88, Vector3(0.0, 1.0, 0.0), 1.85, ParticleKind.FLAME)
	_spawn_particles(gpos + Vector3(0.0, 0.95, 0.0), Color(1.0, 0.88, 0.36), 44, 1.28, 10.5, -7.2, 0.32, Vector3(0.0, 1.0, 0.0), 1.65, ParticleKind.SPARK)
	_spawn_particles(gpos + Vector3(0.0, 1.15, 0.0), Color(0.18, 0.14, 0.16), 28, 2.05, 4.2, 2.1, 1.28, Vector3(0.0, 1.0, 0.0), 2.10, ParticleKind.CLOUD)

	# 4. Bright explosion OmniLight3D + charred blast crater decal
	_spawn_light(gpos + Vector3(0.0, 2.8, 0.0), Color(1.0, 0.50, 0.14), 11.5, 22.0, 0.90)
	spawn_scorch_decal(gpos, 6.2, true)

	# 5. Five lingering burning ground fire patches scattered across radius 0..3.6m lasting ~5.5s
	spawn_ground_fire(gpos + Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35)), 1.32, 6.1)
	var base_ang := randf_range(0.0, TAU)
	for pi in range(4):
		var a := base_ang + float(pi) * (PI * 0.5) + randf_range(-0.32, 0.32)
		var rad := randf_range(1.65, 3.60)
		var fp := Vector3(gpos.x + cos(a) * rad, gpos.y, gpos.z + sin(a) * rad)
		spawn_ground_fire(fp, randf_range(0.92, 1.18), randf_range(5.1, 5.9))

	# 6. Crisp Dragon Flame manga kanji popup!
	_spawn_ono(gpos + Vector3(0.0, 3.6, 0.0), "龍炎!", Color(1.0, 0.88, 0.34), Color(1.0, 0.28, 0.08), 1.46, 1.22)


func spawn_cannon_explosion(pos: Vector3) -> void:
	# Dramatic Lord Shen Imperial Dragon Cannonball black-powder blast + Enso shockwaves + rising smoke plume!
	var gy := _sample_ground_y(pos.x, pos.z, pos.y)
	var gpos := Vector3(pos.x, gy, pos.z)

	# 1. Twin incandescent starbursts (blinding white-gold core + outer vermilion blast)
	_spawn_starburst(gpos + Vector3(0.0, 1.30, 0.0), Color(1.0, 0.96, 0.72), 5.2, 0.44, 3.3)
	_spawn_starburst(gpos + Vector3(0.0, 1.05, 0.0), Color(1.0, 0.44, 0.10), 3.8, 0.36, 2.8)

	# 2. Vertical flash pillar
	_spawn_energy_pillar(gpos + Vector3(0.0, 0.15, 0.0), 6.2, Color(1.0, 0.94, 0.56), Color(1.0, 0.34, 0.08), 0.75, 0.34)

	# 3. Twin terrain-conforming expanding Enso shockwave rings
	_spawn_ring(gpos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.38, 0.10), 0.60, 7.2, 0.78, 3.2, _tex_enso_ring, 2.4, 0.0, true)
	_spawn_ring(gpos + Vector3(0.0, 0.28, 0.0), Color(1.0, 0.94, 0.68), 0.35, 4.6, 0.56, 3.6, _tex_enso_ring, -3.2, 0.0, true)

	# 4. Dense fireball + hot sparks + tumbling iron/earth shrapnel + buoyant gunpowder smoke mushroom plume
	_spawn_particles(gpos + Vector3(0.0, 0.70, 0.0), Color(1.0, 0.48, 0.10), 64, 1.25, 8.6, -2.4, 0.92, Vector3(0.0, 1.0, 0.0), 1.65, ParticleKind.FLAME)
	_spawn_particles(gpos + Vector3(0.0, 0.90, 0.0), Color(1.0, 0.88, 0.36), 48, 1.15, 11.8, -8.5, 0.30, Vector3(0.0, 1.0, 0.0), 1.45, ParticleKind.SPARK)
	_spawn_particles(gpos + Vector3(0.0, 0.75, 0.0), Color(0.24, 0.20, 0.18), 26, 1.10, 9.4, -14.0, 0.28, Vector3(0.0, 1.0, 0.0), 1.15, ParticleKind.SHARD)
	_spawn_particles(gpos + Vector3(0.0, 1.10, 0.0), Color(0.18, 0.15, 0.16), 32, 1.95, 4.4, 2.2, 1.25, Vector3(0.0, 1.0, 0.0), 1.90, ParticleKind.CLOUD)

	# 5. Dynamic explosion OmniLight3D + charred blast crater decal + lingering embers
	_spawn_light(gpos + Vector3(0.0, 2.6, 0.0), Color(1.0, 0.52, 0.14), 12.5, 24.0, 0.72)
	spawn_scorch_decal(gpos, 6.6, true)
	spawn_ground_fire(gpos + Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35)), 1.08, 2.8)
	var fang := randf_range(0.0, TAU)
	spawn_ground_fire(gpos + Vector3(cos(fang) * 1.35, 0.0, sin(fang) * 1.35), 0.85, 2.8)

	# 6. Bold manga explosion kanji popup!
	_spawn_ono(gpos + Vector3(0.0, 3.5, 0.0), "轟!!", Color(1.0, 0.72, 0.20), Color(0.98, 0.22, 0.08), 1.42, 1.15)


func spawn_demon_swallow_burst(mouth_pos: Vector3, demon_pos: Vector3, is_hero: bool = false) -> void:
	# Dramatic crimson-obsidian jaw crunch + dark blood-ink spray + swirling soul healing wisps + 喰!
	var sc := 1.45 if is_hero else 1.0
	var gy := _sample_ground_y(demon_pos.x, demon_pos.z, demon_pos.y)
	var gpos := Vector3(demon_pos.x, gy, demon_pos.z)

	# 1. Crimson-obsidian crunch starburst & bite arc right at the demon's jaws
	_spawn_starburst(mouth_pos, Color(1.0, 0.14, 0.22), 3.6 * sc, 0.36 if is_hero else 0.28, 3.2 if is_hero else 2.7)
	_spawn_slash_arc(mouth_pos, Color(0.96, 0.10, 0.18), 3.2 * sc, 0.32, 6.4)

	# 2. Dark blood-ink spray + sumi-obsidian gore mist + ground stain
	spawn_blood_spray(mouth_pos, (mouth_pos - demon_pos) + Vector3(0.0, 0.72, 0.0), 1.65 if is_hero else 1.25)
	_spawn_particles(mouth_pos, Color(0.14, 0.04, 0.08), 22 if is_hero else 14, 0.88, 4.2, -5.2, 0.56 * sc, Vector3(0.0, 1.0, 0.0), 0.78 * sc, ParticleKind.CLOUD)
	spawn_blood_decal(gpos, 1.22 if is_hero else 0.95)

	# 3. Glowing crimson & emerald soul healing wisps swirling around the demon
	_spawn_particles(demon_pos + Vector3(0.0, 1.05, 0.0), Color(0.28, 0.98, 0.54), 24 if is_hero else 15, 0.95, 3.6, 1.9, 0.26, Vector3(0.0, 1.0, 0.0), 1.05 * sc, ParticleKind.SPARK)
	_spawn_particles(demon_pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.18, 0.32), 20 if is_hero else 12, 0.88, 3.8, 1.6, 0.36, Vector3(0.0, 1.0, 0.0), 0.95 * sc, ParticleKind.FLAME)
	if not _feast_wisp_pool.is_empty():
		var wisp_n := 6 if is_hero else 4
		var dst := demon_pos + Vector3(0.0, 1.28, 0.0)
		for wi in range(wisp_n):
			var item: Dictionary = _feast_wisp_pool[_feast_wisp_cursor]
			_feast_wisp_cursor = (_feast_wisp_cursor + 1) % MAX_FEAST_WISPS
			var mi: MeshInstance3D = item["node"]
			var ang := (float(wi) / float(wisp_n)) * TAU + randf_range(-0.3, 0.3)
			var src := mouth_pos + Vector3(cos(ang) * 0.55, randf_range(-0.2, 0.35), sin(ang) * 0.55)
			var ctrl := demon_pos + Vector3(cos(ang + 1.25) * (1.55 * sc), randf_range(1.4, 2.35), sin(ang + 1.25) * (1.55 * sc))
			var dur := 0.50 + float(wi) * 0.025
			mi.position = src
			mi.scale = Vector3.ONE * (0.24 if is_hero else 0.19)
			mi.visible = true
			item["life"] = dur
			item["max_life"] = dur
			item["p0"] = src
			item["ctrl"] = ctrl
			item["p2"] = dst
			item["size"] = 0.25 if is_hero else 0.20

	# 4. Crimson ground shockwave ring (stronger scale + twin soul seal when is_hero == true!)
	_spawn_ring(gpos + Vector3(0.0, 0.18, 0.0), Color(0.98, 0.10, 0.18), 0.55, 5.6 if is_hero else 3.2, 0.68 if is_hero else 0.48, 2.9 if is_hero else 2.3, _tex_enso_ring, 2.8, 0.0, false)
	if is_hero:
		_spawn_ring(gpos + Vector3(0.0, 0.28, 0.0), Color(0.30, 0.96, 0.52), 0.45, 4.2, 0.62, 2.6, _tex_cursed_seal, -2.4, 0.0, true)

	_spawn_light(mouth_pos, Color(1.0, 0.14, 0.22), 7.8 if is_hero else 5.2, 15.0 if is_hero else 10.0, 0.58 if is_hero else 0.44)
	_spawn_ono(demon_pos + Vector3(0.0, 3.15 if is_hero else 2.75, 0.0), "喰!", Color(1.0, 0.20, 0.26), Color(0.32, 0.96, 0.52) if is_hero else Color(0.68, 0.04, 0.10), 1.48 if is_hero else 1.20, 1.15 if is_hero else 0.90)


func spawn_enemy_spotted(pos: Vector3, is_major: bool = false) -> void:
	# Unmistakable comic-book Sengoku enemy detection & ambush alert VFX!
	var kanji := "発見!" if is_major else "!"
	var cd := 1.25 if is_major else 0.65
	_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(1.0, 0.20, 0.16), 0.6, 5.4 if is_major else 4.6, 0.85, 2.6, _tex_enso_ring, 2.2)
	if is_major:
		_spawn_ring(pos + Vector3(0.0, 0.32, 0.0), Color(1.0, 0.84, 0.24), 0.5, 3.8, 0.68, 2.4, _tex_enso_ring, -2.6, 0.24)
	_spawn_energy_pillar(pos + Vector3(0.0, 0.15, 0.0), 11.5 if is_major else 8.5, Color(1.0, 0.92, 0.52), Color(1.0, 0.18, 0.14), 0.34 if is_major else 0.24, 0.55)
	_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.32, 0.18), 16 if is_major else 12, 0.68, 5.2, 2.4, 0.26, Vector3(0.0, 1.0, 0.0), 0.85, ParticleKind.SPARK)
	_spawn_light(pos + Vector3(0.0, 2.6, 0.0), Color(1.0, 0.22, 0.16), 5.6 if is_major else 4.5, 14.0, 0.55)
	_spawn_ono(pos + Vector3(0.0, 3.2, 0.0), kanji, Color(1.0, 0.22, 0.16), Color(1.0, 0.88, 0.24), 1.48 if is_major else 1.35, 1.25, cd)


func spawn_era_upgrade_burst(pos: Vector3) -> void:
	# Imperial Era III / IV architectural crown celebration burst
	_spawn_energy_pillar(pos + Vector3(0.0, 0.2, 0.0), 14.0, Color(1.0, 0.92, 0.48), Color(1.0, 0.66, 0.20), 0.82, 0.95)
	_spawn_ring(pos + Vector3(0.0, 0.30, 0.0), Color(1.0, 0.88, 0.36), 1.6, 10.5, 1.15, 2.6, _tex_solar_mandala, 1.4)
	_spawn_particles(pos + Vector3(0.0, 2.8, 0.0), Color(1.0, 0.88, 0.40), 32, 1.5, 4.6, 1.1, 0.28, Vector3(0.0, 1.0, 0.0), 3.0, ParticleKind.SPARK)
	_spawn_light(pos + Vector3(0.0, 5.2, 0.0), Color(1.0, 0.88, 0.44), 7.5, 24.0, 1.15)


# =============================================================================
# Sprint 3B: Footprints, Ford Splashes, Blood-Ink, Class Strikes, Demon Feast & Fire
# =============================================================================

func spawn_footprint_decal(pos: Vector3, yaw: float, print_type: String = "sandal") -> void:
	if _footprint_decal_pool.is_empty():
		return
	var item: Dictionary = _footprint_decal_pool[_footprint_decal_cursor]
	_footprint_decal_cursor = (_footprint_decal_cursor + 1) % MAX_FOOTPRINT_DECALS
	var dec: Decal = item["node"]
	dec.position = Vector3(pos.x, pos.y + 0.16, pos.z)
	dec.rotation = Vector3(0.0, yaw, 0.0)
	match print_type:
		"hoof":
			dec.texture_albedo = _tex_footprint_hoof
			dec.size = Vector3(0.92, 0.85, 1.15)
			dec.modulate = Color(0.24, 0.18, 0.14, 0.62)
			item["base_alpha"] = 0.62
		"claw":
			dec.texture_albedo = _tex_footprint_claw
			dec.size = Vector3(1.05, 0.85, 1.18)
			dec.modulate = Color(0.20, 0.09, 0.10, 0.68)
			item["base_alpha"] = 0.68
		_:
			dec.texture_albedo = _tex_footprint_sandal
			dec.size = Vector3(0.66, 0.75, 0.82)
			dec.modulate = Color(0.22, 0.18, 0.14, 0.52)
			item["base_alpha"] = 0.52
	dec.visible = true
	item["life"] = 9.0


func spawn_blood_decal(pos: Vector3, scale_val: float = 0.75) -> void:
	if _blood_decal_pool.is_empty():
		return
	var item: Dictionary = _blood_decal_pool[_blood_decal_cursor]
	_blood_decal_cursor = (_blood_decal_cursor + 1) % MAX_BLOOD_DECALS
	var dec: Decal = item["node"]
	# Subtle, tasteful Vagabond ink-crimson ground touch (terrain-only Layer 3!)
	var s := clampf(scale_val, 0.60, 1.25)
	dec.position = Vector3(pos.x, pos.y + 0.12, pos.z)
	dec.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
	dec.size = Vector3(s, 0.50, s)
	dec.texture_albedo = _tex_blood
	dec.albedo_mix = 0.42
	dec.modulate = Color(0.42, 0.06, 0.07, 0.65)
	dec.visible = true
	item["life"] = 18.0
	item["base_alpha"] = 0.65


func spawn_scorch_decal(pos: Vector3, scale_val: float = 4.6, use_crater: bool = true) -> void:
	if _scorch_decal_pool.is_empty():
		return
	var item: Dictionary = _scorch_decal_pool[_scorch_decal_cursor]
	_scorch_decal_cursor = (_scorch_decal_cursor + 1) % MAX_SCORCH_DECALS
	var dec: Decal = item["node"]
	var s := clampf(scale_val, 2.4, 10.0)
	dec.position = Vector3(pos.x, pos.y + 0.30, pos.z)
	dec.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
	dec.size = Vector3(s, 3.6, s)
	dec.texture_albedo = _tex_crater if use_crater else _tex_scorch
	dec.modulate = Color(0.20, 0.14, 0.12, 0.88)
	dec.visible = true
	item["life"] = 26.0
	item["base_alpha"] = 0.88


func spawn_water_footstep(pos: Vector3, scale_mul: float = 1.0) -> void:
	# Hokusai white foam ring + crisp water splash droplets at shallow river fords (rise_vy=0.06 keeps ripple on water surface!)
	var r0 := 0.26 * scale_mul
	var r1 := 1.45 * scale_mul
	_spawn_ring(Vector3(pos.x, pos.y + 0.06, pos.z), Color(0.84, 0.96, 1.0), r0, r1, 0.48, 1.35, _tex_enso_ring, 0.9, 0.06)
	_spawn_particles(
		Vector3(pos.x, pos.y + 0.14, pos.z),
		Color(0.88, 0.96, 1.0),
		maxi(6, int(round(9.0 * scale_mul))),
		0.42, 3.1 * scale_mul, -9.8, 0.18 * scale_mul,
		Vector3(0.0, 1.0, 0.0), 0.22 * scale_mul, ParticleKind.SPARK
	)


func spawn_blood_spray(pos: Vector3, dir: Vector3 = Vector3.UP, intensity: float = 1.0) -> void:
	# Vivid Vagabond sumi-e ink-edged crimson impact droplets (readable at 44m RTS camera zoom!)
	var spray_dir := dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	var arc_dir := (spray_dir + Vector3(0.0, 0.62, 0.0)).normalized()
	var cnt := clampi(int(round(10.0 * intensity)), 8, 12)
	var q_sz := clampf(0.18 * intensity, 0.16, 0.22)
	_spawn_particles(
		pos,
		Color(0.80, 0.07, 0.10),
		cnt, 0.45, 4.6 * clampf(intensity, 0.80, 1.35), -11.5,
		q_sz,
		arc_dir, 0.26, ParticleKind.SHARD
	)


func spawn_demon_feast(corpse_pos: Vector3, demon_pos: Vector3, emit_kanji: bool = true) -> void:
	# 0.5s Demon Feast: refined crimson ink burst + terrain blood touch + 5 glowing soul orbs curving into jaws + 喰!
	spawn_blood_spray(corpse_pos + Vector3(0.0, 0.75, 0.0), (demon_pos - corpse_pos) + Vector3(0.0, 0.8, 0.0), 1.15)
	spawn_blood_decal(corpse_pos, 0.95)
	_spawn_ring(corpse_pos + Vector3(0.0, 0.16, 0.0), Color(0.94, 0.10, 0.18), 0.35, 2.2, 0.42, 2.2, _tex_enso_ring, 2.8)
	_spawn_light(demon_pos + Vector3(0.0, 1.4, 0.0), Color(0.98, 0.12, 0.22), 4.8, 9.0, 0.45)

	# 5 glowing crimson soul-wisp orbs curving over 0.48s from corpse into demon's jaws!
	if not _feast_wisp_pool.is_empty():
		var src := corpse_pos + Vector3(0.0, 0.65, 0.0)
		var dst := demon_pos + Vector3(0.0, 1.38, 0.0)
		var mid := src.lerp(dst, 0.5)
		var dir := dst - src
		var perp := Vector3(-dir.z, 0.0, dir.x).normalized() if (dir.x * dir.x + dir.z * dir.z) > 0.001 else Vector3.RIGHT
		for oi in range(5):
			var item: Dictionary = _feast_wisp_pool[_feast_wisp_cursor]
			_feast_wisp_cursor = (_feast_wisp_cursor + 1) % MAX_FEAST_WISPS
			var mi: MeshInstance3D = item["node"]
			var spread := (float(oi) - 2.0) * 0.42
			var ctrl := mid + perp * spread + Vector3(randf_range(-0.25, 0.25), randf_range(0.85, 1.65), randf_range(-0.25, 0.25))
			var dur := 0.44 + float(oi) * 0.015
			mi.position = src
			mi.scale = Vector3.ONE * 0.18
			mi.visible = true
			item["life"] = dur
			item["max_life"] = dur
			item["p0"] = src + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
			item["ctrl"] = ctrl
			item["p2"] = dst
			item["size"] = 0.20 + (0.04 if oi == 2 else 0.0)

	if emit_kanji:
		_spawn_ono(demon_pos + Vector3(0.0, 2.7, 0.0), "喰!", Color(1.0, 0.18, 0.24), Color(0.68, 0.04, 0.10), 1.15, 0.88)


func spawn_forge_sparks(pos: Vector3) -> void:
	_spawn_particles(pos, Color(1.0, 0.62, 0.18), 8, 1.05, 2.1, 0.45, 0.18, Vector3(0.20, 1.0, 0.10), 0.42, ParticleKind.SPARK)


func spawn_class_strike(pos: Vector3, yaw: float, class_key: String, is_heavy: bool = false) -> void:
	# Punchy, unmistakable Okami / Vagabond class-specific combat VFX readable at 44m RTS zoom!
	var k := class_key.to_lower()
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var hit_p := pos + Vector3(0.0, 1.10, 0.0)
	var spark_dir := (fwd + Vector3(0.0, 0.42, 0.0)).normalized()

	if k in ["samurai", "tokugawa_hatamoto", "daimyo", "hero_shiro", "quest_samurai", "kansai_dragon"]:
		var col := Color(1.0, 0.90, 0.48) if (k == "daimyo" or k == "tokugawa_hatamoto" or k == "hero_shiro") else Color(1.0, 0.96, 0.80)
		spawn_melee_slash(pos, yaw, col, 2.15 if is_heavy else 1.65, 7.6)
		_spawn_starburst(hit_p, col, 2.35 if is_heavy else 1.80, 0.21, 2.7)
		_spawn_particles(hit_p, Color(1.0, 0.93, 0.56), 16 if is_heavy else 13, 0.34, 5.6, -8.5, 0.25 if is_heavy else 0.23, spark_dir, 0.28, ParticleKind.SPARK)
		spawn_blood_spray(hit_p, fwd, 1.15 if is_heavy else 0.95)
	elif k in ["ashigaru", "spearman", "terracotta_warrior"]:
		# Bold silver-steel directional spear wind-thrust streak + sharp impact starburst & droplets
		var spear_src := hit_p - fwd * 0.45
		var spear_dst := hit_p + fwd * (2.25 if is_heavy else 1.85)
		_spawn_arrow_streak(spear_src, spear_dst, Color(0.94, 0.98, 1.0), 0.22)
		_spawn_starburst(hit_p + fwd * 0.35, Color(0.92, 0.96, 1.0), 2.15 if is_heavy else 1.72, 0.20, 2.6)
		_spawn_particles(hit_p + fwd * 0.35, Color(0.95, 0.98, 1.0), 14 if is_heavy else 12, 0.32, 5.4, -8.0, 0.23, spark_dir, 0.24, ParticleKind.SPARK)
		spawn_blood_spray(hit_p + fwd * 0.25, fwd, 1.05 if is_heavy else 0.90)
	elif k in ["cavalry", "takeda_akazonae", "shumon_rider"]:
		# Bold fiery ember lance ring + impact clash starburst + sparks + droplets
		_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.48, 0.18), 0.45, 2.85 if is_heavy else 2.25, 0.36, 2.4, _tex_enso_ring, 2.6)
		_spawn_starburst(hit_p, Color(1.0, 0.66, 0.24), 2.45 if is_heavy else 1.92, 0.22, 2.7)
		_spawn_particles(hit_p, Color(1.0, 0.56, 0.20), 16 if is_heavy else 13, 0.36, 5.8, -7.2, 0.26, spark_dir, 0.34, ParticleKind.SPARK)
		spawn_blood_spray(hit_p, fwd, 1.15 if is_heavy else 1.0)
	elif k in ["shinobi", "iga_jonin"]:
		# Razor-sharp emerald crescent slash + bright kunai clash starburst + emerald sparks + droplets
		spawn_melee_slash(pos, yaw, Color(0.30, 0.98, 0.54), 1.85 if is_heavy else 1.48, 8.6)
		_spawn_starburst(hit_p, Color(0.36, 1.0, 0.60), 2.15 if is_heavy else 1.75, 0.20, 2.6)
		_spawn_particles(hit_p, Color(0.28, 0.98, 0.48), 14 if is_heavy else 12, 0.34, 5.2, -6.5, 0.22, spark_dir, 0.28, ParticleKind.SPARK)
		spawn_blood_spray(hit_p, fwd, 1.0 if is_heavy else 0.90)
	elif k in ["sohei", "uesugi_yamabushi", "hero_dzumamoto"]:
		# Radiant golden Ofuda ring + golden starburst + bright sparks + fluttering talismans
		_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(1.0, 0.90, 0.40), 0.45, 2.65 if is_heavy else 2.15, 0.40, 2.4, _tex_enso_ring, 2.4)
		_spawn_starburst(hit_p, Color(1.0, 0.92, 0.48), 2.25 if is_heavy else 1.82, 0.21, 2.6)
		_spawn_particles(hit_p, Color(1.0, 0.90, 0.44), 14 if is_heavy else 12, 0.34, 5.0, -5.5, 0.24, spark_dir, 0.32, ParticleKind.SPARK)
		_spawn_particles(hit_p, Color(1.0, 0.96, 0.84), 8, 0.65, 2.8, 1.2, 0.34, Vector3(0.0, 1.0, 0.0), 0.56, ParticleKind.OFUDA)
	elif k.begins_with("demon_") or k == "hero_onijutsu" or k == "dragon_claw":
		# Dramatic cursed crimson-violet claw slash + fiery starburst + ember sparks + blood droplets
		var d_col := Color(0.88, 0.24, 1.0) if (k == "demon_akuryo" or k == "demon_jorogumo") else Color(1.0, 0.24, 0.18)
		spawn_melee_slash(pos, yaw, d_col, 2.40 if is_heavy else 1.92, 7.6)
		_spawn_starburst(hit_p, d_col, 2.55 if is_heavy else 2.05, 0.22, 2.8)
		_spawn_particles(hit_p, Color(1.0, 0.36, 0.16), 16, 0.38, 5.6, -5.5, 0.27, spark_dir, 0.36, ParticleKind.SPARK)
		spawn_blood_spray(hit_p, fwd, 1.25 if is_heavy else 1.05)
	elif k == "villager":
		# Readable wood/earth combat thud + warm ochre clash sparks
		_spawn_starburst(hit_p, Color(0.96, 0.84, 0.56), 1.65, 0.18, 2.2)
		_spawn_particles(hit_p, Color(0.94, 0.80, 0.50), 12, 0.30, 4.2, -8.5, 0.22, Vector3(0.0, 1.0, 0.0), 0.24, ParticleKind.SPARK)
		spawn_blood_spray(hit_p, fwd, 0.82)
	else:
		# Crisp metallic katana/steel clash readable from RTS height
		spawn_melee_slash(pos, yaw, Color(1.0, 0.94, 0.72), 1.85 if is_heavy else 1.48, 7.4)
		_spawn_starburst(hit_p, Color(1.0, 0.92, 0.62), 2.15 if is_heavy else 1.72, 0.20, 2.5)
		_spawn_particles(hit_p, Color(1.0, 0.90, 0.56), 14 if is_heavy else 12, 0.32, 5.0, -8.0, 0.23, spark_dir, 0.26, ParticleKind.SPARK)
		spawn_blood_spray(hit_p, fwd, 0.95 if is_heavy else 0.85)


func sync_burning_targets(targets: Array, sound_mgr: Node = null, cam_pos: Vector3 = Vector3.ZERO) -> void:
	# Bind/recycle up to MAX_BURN_VFX (32) zero-GC flame + black-smoke rigs onto burning units/buildings!
	if _burn_vfx_pool.is_empty():
		return
	var active_ids: Dictionary = {}
	var closest_d2: float = 999999.0
	var cap: int = mini(targets.size(), MAX_BURN_VFX)

	for i in range(cap):
		var td: Dictionary = targets[i]
		var bid: String = str(td.get("id", ""))
		if bid.is_empty():
			continue
		active_ids[bid] = td

	# Release slots whose owner is no longer burning
	for owner_id in _burn_slot_by_id.keys():
		if not active_ids.has(owner_id):
			var sidx: int = int(_burn_slot_by_id[owner_id])
			var slot: Dictionary = _burn_vfx_pool[sidx]
			(slot["flames"] as GPUParticles3D).emitting = false
			(slot["smoke"] as GPUParticles3D).emitting = false
			(slot["root"] as Node3D).visible = false
			slot["owner_id"] = ""
			_burn_slot_by_id.erase(owner_id)

	# Assign/update active burning targets
	for bid in active_ids.keys():
		var td: Dictionary = active_ids[bid]
		var pos: Vector3 = td.get("pos", Vector3.ZERO) as Vector3
		var sc: float = clampf(float(td.get("scale", 1.0)), 0.65, 2.4)
		var slot_idx: int = int(_burn_slot_by_id.get(bid, -1))
		if slot_idx < 0:
			for si in range(_burn_vfx_pool.size()):
				if str(_burn_vfx_pool[si]["owner_id"]).is_empty():
					slot_idx = si
					break
			if slot_idx < 0:
				continue
			_burn_slot_by_id[bid] = slot_idx
			_burn_vfx_pool[slot_idx]["owner_id"] = bid
			var fl: GPUParticles3D = _burn_vfx_pool[slot_idx]["flames"]
			var sm: GPUParticles3D = _burn_vfx_pool[slot_idx]["smoke"]
			fl.emitting = true
			sm.emitting = true
			(_burn_vfx_pool[slot_idx]["root"] as Node3D).visible = true

		var slot: Dictionary = _burn_vfx_pool[slot_idx]
		var root: Node3D = slot["root"]
		root.position = pos
		root.scale = Vector3.ONE * sc
		var d2 := cam_pos.distance_squared_to(pos)
		if d2 < closest_d2:
			closest_d2 = d2

	if sound_mgr != null and _fire_crackle_cd <= 0.0 and closest_d2 < 1444.0: # < 38m from camera
		_fire_crackle_cd = randf_range(1.6, 2.8)
		if sound_mgr.has_method("play"):
			var atten := clampf(1.0 - sqrt(closest_d2) / 38.0, 0.0, 1.0)
			sound_mgr.play("fire_crackle", lerpf(-18.0, -9.0, atten), 0.14, 900)


func _spawn_energy_pillar(
	base_pos: Vector3,
	height: float,
	core_col: Color,
	outer_col: Color,
	base_radius: float,
	duration: float
) -> void:
	var item: Dictionary = _beam_pool[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % MAX_BEAM_POOL
	var holder: Node3D = item["root"]
	var core_im: ImmediateMesh = item["core_im"]
	var outer_im: ImmediateMesh = item["outer_im"]
	var core_mat: StandardMaterial3D = item["core_mat"]
	var outer_mat: StandardMaterial3D = item["outer_mat"]
	core_mat.vertex_color_use_as_albedo = false
	outer_mat.vertex_color_use_as_albedo = false

	# Tapered blazing inner spirit column (3 crossed vertical blades)
	core_im.clear_surfaces()
	core_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for b_idx in range(3):
		var a := float(b_idx) * (PI / 3.0)
		var s_vec := Vector3(cos(a), 0.0, sin(a))
		var r_bot := base_radius * 0.72
		var r_top := base_radius * 0.24
		var p0 := -s_vec * r_bot
		var p1 := s_vec * r_bot
		var p2 := s_vec * r_top + Vector3(0.0, height, 0.0)
		var p3 := -s_vec * r_top + Vector3(0.0, height, 0.0)
		core_im.surface_add_vertex(p0)
		core_im.surface_add_vertex(p1)
		core_im.surface_add_vertex(p2)
		core_im.surface_add_vertex(p0)
		core_im.surface_add_vertex(p2)
		core_im.surface_add_vertex(p3)
	core_im.surface_end()

	# Swirling twin energy ribbons spiraling up around the pillar
	outer_im.clear_surfaces()
	outer_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	for strand in range(2):
		var offset_a := float(strand) * PI
		var prev_p := Vector3.ZERO
		for i in range(segs + 1):
			var t := float(i) / float(segs)
			var ang := offset_a + t * TAU * 2.2
			var rad := lerpf(base_radius * 1.45, base_radius * 0.65, t)
			var cur_p := Vector3(cos(ang) * rad, t * height, sin(ang) * rad)
			if i > 0:
				_emit_crossed_segment(outer_im, prev_p, cur_p, lerpf(base_radius * 0.34, base_radius * 0.14, t))
			prev_p = cur_p
	outer_im.surface_end()

	holder.position = base_pos
	holder.rotation = Vector3.ZERO
	holder.scale = Vector3.ONE
	holder.visible = true

	var bright_core := core_col.lerp(Color.WHITE, 0.55)
	core_mat.albedo_color = Color(bright_core.r * 3.8, bright_core.g * 3.8, bright_core.b * 3.8, 0.96)
	outer_mat.albedo_color = Color(outer_col.r * 2.5, outer_col.g * 2.5, outer_col.b * 2.5, 0.78)
	item["life"] = duration
	item["max_life"] = duration
	item["core_color"] = bright_core
	item["outer_color"] = outer_col
	item["core_boost"] = 3.8
	item["outer_boost"] = 2.5
	item["kind"] = BeamKind.PILLAR


func _spawn_arrow_streak(from_pos: Vector3, to_pos: Vector3, col: Color, duration: float) -> void:
	var item: Dictionary = _beam_pool[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % MAX_BEAM_POOL
	var holder: Node3D = item["root"]
	var core_im: ImmediateMesh = item["core_im"]
	var outer_im: ImmediateMesh = item["outer_im"]
	var core_mat: StandardMaterial3D = item["core_mat"]
	var outer_mat: StandardMaterial3D = item["outer_mat"]
	core_mat.vertex_color_use_as_albedo = false
	outer_mat.vertex_color_use_as_albedo = false

	var rel_end := to_pos - from_pos
	var rel_mid := rel_end * 0.55

	core_im.clear_surfaces()
	core_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_crossed_segment(core_im, rel_mid, rel_end, 0.055)
	core_im.surface_end()

	outer_im.clear_surfaces()
	outer_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_crossed_segment(outer_im, Vector3.ZERO, rel_end, 0.10)
	outer_im.surface_end()

	holder.position = from_pos
	holder.rotation = Vector3.ZERO
	holder.scale = Vector3.ONE
	holder.visible = true

	var bright := col.lerp(Color.WHITE, 0.65)
	core_mat.albedo_color = Color(bright.r * 3.8, bright.g * 3.8, bright.b * 3.8, 0.96)
	outer_mat.albedo_color = Color(col.r * 2.2, col.g * 2.2, col.b * 2.2, 0.68)
	item["life"] = duration
	item["max_life"] = duration
	item["core_color"] = bright
	item["outer_color"] = col
	item["core_boost"] = 3.8
	item["outer_boost"] = 2.2
	item["kind"] = BeamKind.ARROW


# =============================================================================
# Persistent Hero Visual Builders (Lava Fissure & Descending Solar Sun)
# =============================================================================

func _emit_tri_colored(st: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
	st.set_color(ca); st.add_vertex(a)
	st.set_color(cb); st.add_vertex(b)
	st.set_color(cc); st.add_vertex(c)


func _emit_quad_colored(st: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color, d: Vector3, cd: Color) -> void:
	_emit_tri_colored(st, a, ca, b, cb, c, cc)
	_emit_tri_colored(st, a, ca, c, cc, d, cd)


func _add_fissure_rock_lip(
	st: SurfaceTool,
	side_sign: float,
	seg_right: Vector3,
	seg_fwd: Vector3,
	half_len: float,
	dy_half: float,
	trench_hw: float,
	crest_x: float,
	outer_x: float,
	peak_h: float,
	seg_idx: int
) -> void:
	# 3-slice jagged beveled volcanic basalt prism ridge flanking one side of the molten crack
	var c_toe := Color(0.08, 0.06, 0.07)
	var c_crest := Color(0.16, 0.13, 0.14)
	var c_rim := Color(0.68, 0.22, 0.06)    # Subtle heated volcanic orange-char inner bevel
	var c_trench := Color(0.20, 0.08, 0.04)

	var slices: Array[Array] = []
	var z_vals: Array[float] = [-half_len, 0.0, half_len]
	var dy_vals: Array[float] = [-dy_half, 0.0, dy_half]
	for si in range(3):
		var z := z_vals[si]
		var dy := dy_vals[si]
		var jag_boost := (1.18 if si == 1 else 0.72) + 0.12 * sin(float(seg_idx * 5 + si * 3) * 1.9 + side_sign)
		var x_jag := (0.08 if si == 1 else -0.04) * side_sign * sin(float(seg_idx) * 2.3 + side_sign)
		var h_c := peak_h * jag_boost
		var h_rim := h_c * 0.56
		var base_pt := seg_fwd * z + Vector3(0.0, dy, 0.0)

		var p_outer := base_pt + seg_right * (side_sign * (outer_x + x_jag)) + Vector3(0.0, -0.14, 0.0)
		var p_crest := base_pt + seg_right * (side_sign * (crest_x + x_jag * 1.4)) + Vector3(0.0, h_c, 0.0)
		var p_rim := base_pt + seg_right * (side_sign * (trench_hw + (crest_x - trench_hw) * 0.28)) + Vector3(0.0, h_rim, 0.0)
		var p_floor := base_pt + seg_right * (side_sign * (trench_hw * 0.88)) + Vector3(0.0, -0.10, 0.0)
		slices.append([p_outer, p_crest, p_rim, p_floor])

	# Extrude outer cliff face, beveled inner shelf, and trench wall across both sub-spans
	for si in range(2):
		var a: Array = slices[si]
		var b: Array = slices[si + 1]
		if side_sign > 0.0:
			_emit_quad_colored(st, a[0], c_toe, b[0], c_toe, b[1], c_crest, a[1], c_crest)
			_emit_quad_colored(st, a[1], c_crest, b[1], c_crest, b[2], c_rim, a[2], c_rim)
			_emit_quad_colored(st, a[2], c_rim, b[2], c_rim, b[3], c_trench, a[3], c_trench)
		else:
			_emit_quad_colored(st, a[1], c_crest, b[1], c_crest, b[0], c_toe, a[0], c_toe)
			_emit_quad_colored(st, a[2], c_rim, b[2], c_rim, b[1], c_crest, a[1], c_crest)
			_emit_quad_colored(st, a[3], c_trench, b[3], c_trench, b[2], c_rim, a[2], c_rim)

	# Close front & back rock tooth end-caps so sequential erupting segments look solid 3D
	var s0: Array = slices[0]
	var s2: Array = slices[2]
	_emit_tri_colored(st, s0[0], c_toe, s0[1], c_crest, s0[2], c_rim)
	_emit_tri_colored(st, s0[0], c_toe, s0[2], c_rim, s0[3], c_trench)
	_emit_tri_colored(st, s2[0], c_toe, s2[2], c_rim, s2[1], c_crest)
	_emit_tri_colored(st, s2[0], c_toe, s2[3], c_trench, s2[2], c_rim)


func _create_fissure_visual(start_p: Vector3, end_p: Vector3, width: float, terrain_sampler: Callable) -> Dictionary:
	var root := Node3D.new()
	var mid := (start_p + end_p) * 0.5
	var mid_y: float = terrain_sampler.call(mid.x, mid.z) if terrain_sampler.is_valid() else 0.1
	root.position = Vector3(mid.x, mid_y, mid.z)

	var diff_xz := Vector2(end_p.x - start_p.x, end_p.z - start_p.z)
	var length := maxf(2.4, diff_xz.length())
	var dir_xz := diff_xz.normalized() if diff_xz.length_squared() > 0.001 else Vector2(0.0, 1.0)
	var perp_xz := Vector2(-dir_xz.y, dir_xz.x)

	# Shared materials for all 14 progressive segments (matte basalt rock + glowing HDR magma trench)
	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 0.90
	rock_mat.metallic = 0.08
	rock_mat.rim_enabled = true
	rock_mat.rim = 0.36
	rock_mat.rim_tint = 0.48
	rock_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var vein_mat := StandardMaterial3D.new()
	vein_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vein_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vein_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	vein_mat.albedo_texture = _tex_lava
	vein_mat.albedo_color = Color(2.9, 1.24, 0.28, 0.98)
	vein_mat.render_priority = 3

	# Build 14 sequential jagged terrain-conforming spine vertices from start_p -> end_p
	var seg_count := FISSURE_SEGMENT_COUNT
	var spine_pts: Array[Vector3] = []
	for k in range(seg_count + 1):
		var t := float(k) / float(seg_count)
		var env := pow(sin(t * PI), 0.40)
		var jag := (sin(t * 19.0 + 0.7) * 0.34 + cos(t * 31.0 - 0.5) * 0.14) * env
		var wx := lerpf(start_p.x, end_p.x, t) + perp_xz.x * jag
		var wz := lerpf(start_p.z, end_p.z, t) + perp_xz.y * jag
		var wy: float = terrain_sampler.call(wx, wz) if terrain_sampler.is_valid() else mid_y
		spine_pts.append(Vector3(wx, wy, wz))

	var seg_records: Array[Dictionary] = []
	for i in range(seg_count):
		var p0: Vector3 = spine_pts[i]
		var p1: Vector3 = spine_pts[i + 1]
		var seg_mid_xz := Vector2((p0.x + p1.x) * 0.5, (p0.z + p1.z) * 0.5)
		var seg_wy: float = terrain_sampler.call(seg_mid_xz.x, seg_mid_xz.y) if terrain_sampler.is_valid() else ((p0.y + p1.y) * 0.5)
		var seg_world := Vector3(seg_mid_xz.x, seg_wy, seg_mid_xz.y)
		var base_y := seg_wy - mid_y

		var seg_node := Node3D.new()
		seg_node.position = Vector3(seg_world.x - mid.x, base_y - 0.55, seg_world.z - mid.z)
		seg_node.scale = Vector3(1.0, 0.05, 1.0)
		seg_node.visible = false

		var seg_vec := p1 - p0
		var seg_len := maxf(0.32, Vector2(seg_vec.x, seg_vec.z).length())
		var seg_fwd := Vector3(seg_vec.x, 0.0, seg_vec.z).normalized()
		var seg_right := Vector3(-seg_fwd.z, 0.0, seg_fwd.x)
		var half_len := seg_len * 0.58 # Slight overlap so erupting teeth interlock cleanly on hills
		var dy_half := (p1.y - p0.y) * 0.5

		var seg_t := float(i) / float(maxi(1, seg_count - 1))
		var env_m := pow(sin(((float(i) + 0.5) / float(seg_count)) * PI), 0.36)
		var trench_hw := maxf(0.28, width * 0.27) * (0.34 + 0.66 * env_m)
		var crest_x := trench_hw + maxf(0.24, width * 0.21) * (0.45 + 0.55 * env_m)
		var outer_x := crest_x + maxf(0.32, width * 0.25) * (0.42 + 0.58 * env_m)
		var h_l := lerpf(0.26, 0.58, 0.5 + 0.5 * sin(float(i) * 2.71 + 0.4)) * (0.45 + 0.55 * env_m)
		var h_r := lerpf(0.26, 0.58, 0.5 + 0.5 * cos(float(i) * 3.19 + 1.1)) * (0.45 + 0.55 * env_m)

		# 1. Left & Right 3D jagged obsidian/volcanic fractured rock lips
		var st_rock := SurfaceTool.new()
		st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_fissure_rock_lip(st_rock, -1.0, seg_right, seg_fwd, half_len, dy_half, trench_hw, crest_x, outer_x, h_l, i)
		_add_fissure_rock_lip(st_rock, 1.0, seg_right, seg_fwd, half_len, dy_half, trench_hw, crest_x, outer_x, h_r, i)
		st_rock.generate_normals()
		var rock_mi := MeshInstance3D.new()
		rock_mi.mesh = st_rock.commit()
		rock_mi.material_override = rock_mat
		rock_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg_node.add_child(rock_mi)

		# 2. Glowing cracked molten magma seam slab seated snugly inside the trench
		var st_magma := SurfaceTool.new()
		st_magma.begin(Mesh.PRIMITIVE_TRIANGLES)
		var m_hw := trench_hw * 1.14
		var u0 := float(i) / float(seg_count)
		var u1 := float(i + 1) / float(seg_count)
		var b_l := -seg_fwd * half_len - seg_right * m_hw + Vector3(0.0, -dy_half + 0.05, 0.0)
		var b_c := -seg_fwd * half_len + Vector3(0.0, -dy_half + 0.13, 0.0)
		var b_r := -seg_fwd * half_len + seg_right * m_hw + Vector3(0.0, -dy_half + 0.05, 0.0)
		var f_l := seg_fwd * half_len - seg_right * m_hw + Vector3(0.0, dy_half + 0.05, 0.0)
		var f_c := seg_fwd * half_len + Vector3(0.0, dy_half + 0.13, 0.0)
		var f_r := seg_fwd * half_len + seg_right * m_hw + Vector3(0.0, dy_half + 0.05, 0.0)
		# Cambered molten core (left half + right half)
		st_magma.set_uv(Vector2(0.0, u0)); st_magma.add_vertex(b_l)
		st_magma.set_uv(Vector2(0.5, u0)); st_magma.add_vertex(b_c)
		st_magma.set_uv(Vector2(0.5, u1)); st_magma.add_vertex(f_c)
		st_magma.set_uv(Vector2(0.0, u0)); st_magma.add_vertex(b_l)
		st_magma.set_uv(Vector2(0.5, u1)); st_magma.add_vertex(f_c)
		st_magma.set_uv(Vector2(0.0, u1)); st_magma.add_vertex(f_l)

		st_magma.set_uv(Vector2(0.5, u0)); st_magma.add_vertex(b_c)
		st_magma.set_uv(Vector2(1.0, u0)); st_magma.add_vertex(b_r)
		st_magma.set_uv(Vector2(1.0, u1)); st_magma.add_vertex(f_r)
		st_magma.set_uv(Vector2(0.5, u0)); st_magma.add_vertex(b_c)
		st_magma.set_uv(Vector2(1.0, u1)); st_magma.add_vertex(f_r)
		st_magma.set_uv(Vector2(0.5, u1)); st_magma.add_vertex(f_c)

		var magma_mi := MeshInstance3D.new()
		magma_mi.mesh = st_magma.commit()
		magma_mi.material_override = vein_mat
		magma_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg_node.add_child(magma_mi)

		root.add_child(seg_node)
		seg_records.append({
			"node": seg_node,
			"world_pos": seg_world,
			"base_y": base_y,
			"seg_t": seg_t,
			"erupted": false,
			"rise_age": 0.0,
		})

	# Aligned container for persistent rising Edo flame tongues (enabled once rupture tears open!)
	var aligned := Node3D.new()
	aligned.rotation.y = -atan2(diff_xz.y, diff_xz.x) + PI * 0.5
	root.add_child(aligned)

	var flames := GPUParticles3D.new()
	flames.amount = maxi(14, int(round(46.0 * _particle_scale)))
	flames.lifetime = 1.15
	flames.emitting = false
	flames.visibility_aabb = AABB(Vector3(-width, -2.0, -length * 0.7), Vector3(width * 2.0, 10.0, length * 1.4))
	var fpm := ParticleProcessMaterial.new()
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fpm.emission_box_extents = Vector3(width * 0.24, 0.15, length * 0.45)
	fpm.direction = Vector3(0.0, 1.0, 0.0)
	fpm.spread = 28.0
	fpm.initial_velocity_min = 1.6
	fpm.initial_velocity_max = 3.8
	fpm.gravity = Vector3(0.0, 1.2, 0.0)
	fpm.color = Color(1.0, 0.54, 0.14)
	fpm.color_ramp = _grad_fade_flame
	fpm.scale_curve = _curve_flame_scale
	fpm.scale_min = 0.75
	fpm.scale_max = 1.35
	flames.process_material = fpm

	var fq := QuadMesh.new()
	fq.size = Vector2(0.54, 0.96)
	var fqm := StandardMaterial3D.new()
	fqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fqm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fqm.billboard_keep_scale = true
	fqm.particles_anim_h_frames = 1
	fqm.particles_anim_v_frames = 1
	fqm.particles_anim_loop = false
	fqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fqm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fqm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fqm.vertex_color_use_as_albedo = true
	fqm.albedo_texture = _tex_flame_wisp
	fqm.albedo_color = Color(2.5, 2.5, 2.5, 1.0)
	fq.material = fqm
	flames.draw_pass_1 = fq
	aligned.add_child(flames)

	# Traveling Magma Light (races along erupting crack tip, then settles at fissure center!)
	var travel_light := OmniLight3D.new()
	travel_light.name = "MagmaTravelLight"
	var start_y: float = terrain_sampler.call(start_p.x, start_p.z) if terrain_sampler.is_valid() else mid_y
	travel_light.position = Vector3(start_p.x - mid.x, (start_y - mid_y) + 1.55, start_p.z - mid.z)
	travel_light.light_color = Color(1.0, 0.42, 0.08)
	travel_light.light_energy = 9.2
	travel_light.omni_range = 15.0
	travel_light.shadow_enabled = false
	root.add_child(travel_light)

	return {
		"root": root,
		"erupt_age": 0.0,
		"erupt_dur": 0.62,
		"segments": seg_records,
		"start_p": start_p,
		"end_p": end_p,
		"travel_light": travel_light,
		"light": travel_light,
		"vein_mat": vein_mat,
		"rock_mat": rock_mat,
		"flames": flames,
	}


func _create_solar_sun_visual() -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)

	# 1. Radiant translucent golden sun core (clear battlefield visibility beneath!)
	var core := MeshInstance3D.new()
	core.mesh = _mesh_sun_sphere
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.albedo_color = Color(2.4, 1.95, 0.85, 0.86)
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(core)

	# 2. Soft translucent additive outer solar halo
	var halo := MeshInstance3D.new()
	halo.mesh = _mesh_sun_halo
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_mat.albedo_color = Color(1.8, 1.15, 0.22, 0.24)
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(halo)

	# 3. Rotating sacred solar mandala ring (aerial tilted plane)
	var mandala := MeshInstance3D.new()
	mandala.mesh = _mesh_aerial_quad
	mandala.scale = Vector3(2.35, 1.0, 2.35)
	mandala.rotation_degrees = Vector3(22.0, 0.0, -14.0)
	var m_mat := StandardMaterial3D.new()
	m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_mat.albedo_texture = _tex_solar_mandala
	m_mat.albedo_color = Color(2.8, 2.25, 0.72, 0.94)
	mandala.material_override = m_mat
	mandala.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mandala)

	# 4. Counter-rotating golden Enso aura ring (aerial tilted plane)
	var enso := MeshInstance3D.new()
	enso.mesh = _mesh_aerial_quad
	enso.scale = Vector3(2.9, 1.0, 2.9)
	enso.rotation_degrees = Vector3(-28.0, 0.0, 18.0)
	var e_mat := StandardMaterial3D.new()
	e_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	e_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	e_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	e_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	e_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	e_mat.albedo_texture = _tex_enso_ring
	e_mat.albedo_color = Color(2.6, 1.9, 0.45, 0.78)
	enso.material_override = e_mat
	enso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(enso)

	# 5. Shimmering sculpted 3D Okami corona sun-rays
	var rays := MeshInstance3D.new()
	rays.mesh = _mesh_solar_rays
	var r_mat := StandardMaterial3D.new()
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	r_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	r_mat.albedo_color = Color(2.8, 1.95, 0.42, 0.86)
	rays.material_override = r_mat
	rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(rays)

	# 6. Refined billboard comic corona starburst flare (never blocks camera/units!)
	var flash := MeshInstance3D.new()
	flash.mesh = _mesh_billboard_quad
	flash.scale = Vector3.ONE * 1.55
	var fl_mat := StandardMaterial3D.new()
	fl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fl_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fl_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fl_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fl_mat.billboard_keep_scale = true
	fl_mat.albedo_texture = _tex_starburst
	fl_mat.albedo_color = Color(2.0, 1.50, 0.34, 0.30)
	flash.material_override = fl_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(flash)

	# 7. Ground targeting solar mandala seal directly beneath descending sun (GPU terrain-conforming!)
	var ground_seal := MeshInstance3D.new()
	ground_seal.mesh = _mesh_ground_quad
	ground_seal.extra_cull_margin = 6.0
	var g_mat := _make_ground_ring_mat(_tex_solar_mandala, true, 0.24, 5, true)
	g_mat.set_shader_parameter("tint_color", Color(1.0, 0.86, 0.34, 0.65))
	g_mat.set_shader_parameter("hdr_boost", 1.8)
	ground_seal.material_override = g_mat
	ground_seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground_seal)

	# 8. Radiant solar OmniLight3D
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.86, 0.36)
	light.light_energy = 11.5
	light.omni_range = 32.0
	light.shadow_enabled = false
	root.add_child(light)

	return {
		"root": root,
		"body": body,
		"mandala": mandala,
		"enso": enso,
		"rays": rays,
		"flash": flash,
		"ground_seal": ground_seal,
		"ground_mat": g_mat,
		"light": light,
	}


# =============================================================================
# Shared Geometry, Font & Particle Curves (Built Once in _ready)
# =============================================================================

func _build_ono_font() -> void:
	_ono_font = SystemFont.new()
	_ono_font.font_names = PackedStringArray([
		"Yu Gothic",
		"Yu Gothic UI",
		"MS Gothic",
		"Meiryo",
		"Hiragino Kaku Gothic ProN",
		"Noto Sans CJK JP",
		"Segoe UI",
	])
	_ono_font.font_weight = 900
	_ono_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY


func _build_shared_meshes_and_curves() -> void:
	# 16x16 subdivided ground ring plane for smooth GPU terrain heightmap draping (zero clipping on slopes!)
	_mesh_ground_quad = PlaneMesh.new()
	_mesh_ground_quad.size = Vector2(2.0, 2.0)
	_mesh_ground_quad.subdivide_width = 16
	_mesh_ground_quad.subdivide_depth = 16

	# Lightweight 1x1 aerial plane for tilted slash arcs & floating solar sun halos
	_mesh_aerial_quad = PlaneMesh.new()
	_mesh_aerial_quad.size = Vector2(2.0, 2.0)

	# Bottom-pivoted vertical flame tongue quad (y = 0 at soil -> y = 1.55 tip; UV.y=1 bottom -> 0 top)
	var st_gf := SurfaceTool.new()
	st_gf.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_gf.set_uv(Vector2(0.0, 1.0)); st_gf.add_vertex(Vector3(-0.56, 0.0, 0.0))
	st_gf.set_uv(Vector2(1.0, 1.0)); st_gf.add_vertex(Vector3(0.56, 0.0, 0.0))
	st_gf.set_uv(Vector2(1.0, 0.0)); st_gf.add_vertex(Vector3(0.56, 1.62, 0.0))
	st_gf.set_uv(Vector2(0.0, 1.0)); st_gf.add_vertex(Vector3(-0.56, 0.0, 0.0))
	st_gf.set_uv(Vector2(1.0, 0.0)); st_gf.add_vertex(Vector3(0.56, 1.62, 0.0))
	st_gf.set_uv(Vector2(0.0, 0.0)); st_gf.add_vertex(Vector3(-0.56, 1.62, 0.0))
	st_gf.generate_normals()
	_mesh_ground_fire_quad = st_gf.commit()

	_mesh_billboard_quad = QuadMesh.new()
	_mesh_billboard_quad.size = Vector2(2.0, 2.0)

	_mesh_sun_sphere = SphereMesh.new()
	_mesh_sun_sphere.radius = 1.0
	_mesh_sun_sphere.height = 2.0
	_mesh_sun_sphere.radial_segments = 20
	_mesh_sun_sphere.rings = 12

	_mesh_sun_halo = SphereMesh.new()
	_mesh_sun_halo.radius = 1.48
	_mesh_sun_halo.height = 2.96
	_mesh_sun_halo.radial_segments = 16
	_mesh_sun_halo.rings = 10

	_mesh_feast_orb = SphereMesh.new()
	_mesh_feast_orb.radius = 0.55
	_mesh_feast_orb.height = 1.10
	_mesh_feast_orb.radial_segments = 10
	_mesh_feast_orb.rings = 6

	# Sculpted 12-ray Okami Solar Corona burst mesh (1 draw call)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ray_count := 12
	for plane_idx in range(2):
		var tilt := 0.0 if plane_idx == 0 else PI * 0.42
		var cos_t := cos(tilt)
		var sin_t := sin(tilt)
		for i in range(ray_count):
			var a := (float(i) / float(ray_count)) * TAU + float(plane_idx) * 0.26
			var inner_r := 1.05
			var outer_r := 2.85 if i % 2 == 0 else 2.05
			var half_w := 0.24 if i % 2 == 0 else 0.16
			var ca := cos(a)
			var sa := sin(a)
			var px := -sa
			var pz := ca
			var v0 := Vector3(ca * inner_r + px * half_w, 0.0, sa * inner_r + pz * half_w)
			var v1 := Vector3(ca * inner_r - px * half_w, 0.0, sa * inner_r - pz * half_w)
			var v2 := Vector3(ca * outer_r, 0.0, sa * outer_r)
			# Tilt into 3D plane
			v0 = Vector3(v0.x, -v0.z * sin_t, v0.z * cos_t)
			v1 = Vector3(v1.x, -v1.z * sin_t, v1.z * cos_t)
			v2 = Vector3(v2.x, -v2.z * sin_t, v2.z * cos_t)
			st.add_vertex(v0)
			st.add_vertex(v1)
			st.add_vertex(v2)
	_mesh_solar_rays = st.commit()

	# Sculpted folded Japanese Origami Crane (Orizuru — crisp washi white + vermilion-crimson wingtips & crown!)
	var c_ivory := Color(1.0, 0.98, 0.93)
	var c_shade := Color(0.92, 0.86, 0.78)
	var c_crimson := Color(0.92, 0.16, 0.14)
	var c_gold := Color(1.0, 0.80, 0.28)

	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Folded diamond fuselage (top ridge + tapered breast)
	var b_nose := Vector3(0.0, 0.08, 0.34)
	var b_tail := Vector3(0.0, 0.10, -0.34)
	var b_top := Vector3(0.0, 0.22, 0.0)
	var b_bot := Vector3(0.0, -0.06, 0.0)
	var b_l := Vector3(-0.14, 0.06, 0.0)
	var b_r := Vector3(0.14, 0.06, 0.0)
	# Upper body facets
	for tri in [
		[b_nose, b_top, b_l, c_ivory, c_ivory, c_shade],
		[b_nose, b_r, b_top, c_ivory, c_shade, c_ivory],
		[b_tail, b_l, b_top, c_shade, c_shade, c_ivory],
		[b_tail, b_top, b_r, c_shade, c_ivory, c_shade],
		[b_nose, b_l, b_bot, c_ivory, c_shade, c_shade],
		[b_nose, b_bot, b_r, c_ivory, c_shade, c_shade],
		[b_tail, b_bot, b_l, c_shade, c_shade, c_shade],
		[b_tail, b_r, b_bot, c_shade, c_shade, c_shade],
	]:
		st_b.set_color(tri[3]); st_b.add_vertex(tri[0])
		st_b.set_color(tri[4]); st_b.add_vertex(tri[1])
		st_b.set_color(tri[5]); st_b.add_vertex(tri[2])
	# Uplifted slender origami neck + crimson head crest + uplifted tail fin
	var neck_tip := Vector3(0.0, 0.44, 0.56)
	var beak_tip := Vector3(0.0, 0.38, 0.72)
	var tail_tip := Vector3(0.0, 0.46, -0.68)
	st_b.set_color(c_ivory); st_b.add_vertex(Vector3(-0.05, 0.08, 0.24))
	st_b.set_color(c_ivory); st_b.add_vertex(Vector3(0.05, 0.08, 0.24))
	st_b.set_color(c_crimson); st_b.add_vertex(neck_tip)
	st_b.set_color(c_crimson); st_b.add_vertex(neck_tip)
	st_b.set_color(c_crimson); st_b.add_vertex(Vector3(0.0, 0.34, 0.48))
	st_b.set_color(c_gold); st_b.add_vertex(beak_tip)
	st_b.set_color(c_ivory); st_b.add_vertex(Vector3(-0.05, 0.10, -0.22))
	st_b.set_color(c_ivory); st_b.add_vertex(Vector3(0.05, 0.10, -0.22))
	st_b.set_color(c_crimson); st_b.add_vertex(tail_tip)
	_mesh_crane_body = st_b.commit()

	# Left & Right broad folded origami wings (ivory inner -> vermilion-crimson outer tip!)
	var st_wl := SurfaceTool.new()
	st_wl.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_wl.set_color(c_ivory); st_wl.add_vertex(Vector3(-0.06, 0.08, 0.22))
	st_wl.set_color(c_shade); st_wl.add_vertex(Vector3(-0.06, 0.08, -0.24))
	st_wl.set_color(c_crimson); st_wl.add_vertex(Vector3(-0.98, 0.18, -0.06))
	st_wl.set_color(c_ivory); st_wl.add_vertex(Vector3(-0.06, 0.08, 0.22))
	st_wl.set_color(c_crimson); st_wl.add_vertex(Vector3(-0.98, 0.18, -0.06))
	st_wl.set_color(c_gold); st_wl.add_vertex(Vector3(-0.76, 0.14, 0.18))
	_mesh_crane_wing_l = st_wl.commit()

	var st_wr := SurfaceTool.new()
	st_wr.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_wr.set_color(c_ivory); st_wr.add_vertex(Vector3(0.06, 0.08, 0.22))
	st_wr.set_color(c_crimson); st_wr.add_vertex(Vector3(0.98, 0.18, -0.06))
	st_wr.set_color(c_shade); st_wr.add_vertex(Vector3(0.06, 0.08, -0.24))
	st_wr.set_color(c_ivory); st_wr.add_vertex(Vector3(0.06, 0.08, 0.22))
	st_wr.set_color(c_gold); st_wr.add_vertex(Vector3(0.76, 0.14, 0.18))
	st_wr.set_color(c_crimson); st_wr.add_vertex(Vector3(0.98, 0.18, -0.06))
	_mesh_crane_wing_r = st_wr.commit()

	# Sculpted 3D feudal Japanese arrow (Ya: dark steel broadhead + honey bamboo shaft + crisp white/crimson feathers!)
	# Sized & contrasted so sticking arrows in enemies and ground read unmistakably from 44m RTS altitude!
	# Local +Z = flight/penetration direction, z = 0.0 sits at entry pivot for natural impact quiver!
	var st_a := SurfaceTool.new()
	st_a.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_steel_hi := Color(0.62, 0.67, 0.75)
	var c_steel_dk := Color(0.16, 0.18, 0.24)
	var c_bamboo_hi := Color(0.84, 0.66, 0.34)
	var c_bamboo_dk := Color(0.58, 0.42, 0.20)
	var c_lacquer := Color(0.90, 0.14, 0.12)
	var c_feather_white := Color(0.99, 0.97, 0.93)
	var c_feather_crimson := Color(0.92, 0.16, 0.14)

	# 1. Dark steel broadhead tip (z = +0.20 buried -> barbs at z = -0.02 -> socket at z = -0.07)
	var a_tip := Vector3(0.0, 0.0, 0.20)
	var bh_pts: Array[Vector3] = [
		Vector3(0.048, 0.0, -0.02),
		Vector3(0.0, 0.030, -0.02),
		Vector3(-0.048, 0.0, -0.02),
		Vector3(0.0, -0.030, -0.02),
	]
	var sock_pts: Array[Vector3] = [
		Vector3(0.024, 0.0, -0.07),
		Vector3(0.0, 0.024, -0.07),
		Vector3(-0.024, 0.0, -0.07),
		Vector3(0.0, -0.024, -0.07),
	]
	for k in range(4):
		var kn := (k + 1) % 4
		var fc := c_steel_hi if (k % 2 == 0) else c_steel_dk
		_emit_tri_colored(st_a, a_tip, c_steel_hi, bh_pts[k], fc, bh_pts[kn], fc)
		_emit_quad_colored(st_a, bh_pts[k], fc, sock_pts[k], c_steel_dk, sock_pts[kn], c_steel_dk, bh_pts[kn], fc)

	# 2. Bamboo shaft with crimson silk lacquer bands (z = -0.07 back to nock at z = -1.16)
	var shaft_z: Array[float] = [-0.07, -0.17, -0.82, -0.92, -1.16]
	var shaft_cols: Array[Color] = [c_lacquer, c_bamboo_hi, c_lacquer, c_bamboo_hi]
	var shaft_r := 0.024
	for si in range(shaft_z.size() - 1):
		var z0 := shaft_z[si]
		var z1 := shaft_z[si + 1]
		var band_c: Color = shaft_cols[si]
		for k in range(4):
			var a0 := float(k) * (PI * 0.5)
			var a1 := float(k + 1) * (PI * 0.5)
			var r_c0 := Vector3(cos(a0) * shaft_r, sin(a0) * shaft_r, 0.0)
			var r_c1 := Vector3(cos(a1) * shaft_r, sin(a1) * shaft_r, 0.0)
			var face_c := band_c if (k < 2 or band_c == c_lacquer) else c_bamboo_dk
			_emit_quad_colored(
				st_a,
				r_c0 + Vector3(0.0, 0.0, z0), face_c,
				r_c0 + Vector3(0.0, 0.0, z1), face_c,
				r_c1 + Vector3(0.0, 0.0, z1), face_c,
				r_c1 + Vector3(0.0, 0.0, z0), face_c
			)

	# 3. Three crisp white & crimson hawk-feather fletching vanes spaced 120 deg around rear shaft (z = -0.86 .. -1.15)
	for fi in range(3):
		var fa := float(fi) * (TAU / 3.0) + 0.35
		var fdir := Vector3(cos(fa), sin(fa), 0.0)
		var p_in_f := fdir * shaft_r + Vector3(0.0, 0.0, -0.86)
		var p_in_b := fdir * shaft_r + Vector3(0.0, 0.0, -1.14)
		var p_out_f := fdir * 0.095 + Vector3(0.0, 0.0, -0.92)
		var p_out_b := fdir * 0.118 + Vector3(0.0, 0.0, -1.16)
		var tip_c := c_feather_crimson if (fi == 0) else c_feather_white
		var outer_c := c_feather_crimson
		_emit_quad_colored(st_a, p_in_f, c_feather_white, p_in_b, tip_c, p_out_b, outer_c, p_out_f, c_feather_white)

	st_a.generate_normals()
	_mesh_stuck_arrow = st_a.commit()

	_mesh_arrow_flame = QuadMesh.new()
	_mesh_arrow_flame.size = Vector2(0.28, 0.42)

	_build_hero_and_frost_3d_meshes()

	# Smooth particle scale curves (never pop in or out!)
	_curve_cloud_scale = _make_curve_tex([Vector2(0.0, 0.42), Vector2(0.28, 1.05), Vector2(0.75, 1.28), Vector2(1.0, 0.72)])
	_curve_petal_scale = _make_curve_tex([Vector2(0.0, 0.35), Vector2(0.18, 1.0), Vector2(0.80, 0.92), Vector2(1.0, 0.20)])
	_curve_flame_scale = _make_curve_tex([Vector2(0.0, 0.45), Vector2(0.22, 1.15), Vector2(0.68, 0.85), Vector2(1.0, 0.12)])
	_curve_spark_scale = _make_curve_tex([Vector2(0.0, 0.65), Vector2(0.15, 1.05), Vector2(0.65, 0.68), Vector2(1.0, 0.05)])
	_curve_shard_scale = _make_curve_tex([Vector2(0.0, 0.92), Vector2(0.12, 1.05), Vector2(0.76, 0.96), Vector2(1.0, 0.15)])

	# Smooth alpha fade ramps
	_grad_fade_soft = _make_alpha_grad([
		[0.0, 0.0], [0.14, 0.95], [0.64, 0.82], [1.0, 0.0]
	])
	_grad_fade_flame = _make_alpha_grad([
		[0.0, 0.0], [0.10, 1.0], [0.55, 0.88], [1.0, 0.0]
	])
	_grad_fade_crisp = _make_alpha_grad([
		[0.0, 0.2], [0.12, 1.0], [0.72, 0.90], [1.0, 0.0]
	])


func _build_hero_and_frost_3d_meshes() -> void:
	# 1. Yukihime Frost Spear (2.4m faceted glacial lance along +Z)
	var st_sp := SurfaceTool.new()
	st_sp.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_crystal_prism(st_sp, Vector3(0.0, 0.0, -0.8), Vector3(0.0, 0.0, 1.8), 0.16, 6, Color.WHITE, Color.WHITE)
	st_sp.generate_normals()
	_mesh_frost_spear = st_sp.commit()

	# 2. Glacial Ice Tomb (2.15m central spire + 3 angled side crystal shards)
	var st_tb := SurfaceTool.new()
	st_tb.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_crystal_prism(st_tb, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 2.25, 0.0), 0.72, 6, Color.WHITE, Color.WHITE)
	_add_crystal_prism(st_tb, Vector3(0.28, 0.0, 0.20), Vector3(0.62, 1.55, 0.45), 0.36, 5, Color.WHITE, Color.WHITE)
	_add_crystal_prism(st_tb, Vector3(-0.30, 0.0, 0.18), Vector3(-0.60, 1.42, 0.42), 0.34, 5, Color.WHITE, Color.WHITE)
	_add_crystal_prism(st_tb, Vector3(0.02, 0.0, -0.32), Vector3(0.05, 1.60, -0.68), 0.38, 5, Color.WHITE, Color.WHITE)
	st_tb.generate_normals()
	_mesh_ice_tomb = st_tb.commit()

	# 3. Colossal 4.8m Absolute Zero Glacial Spire + surrounding crystal crown
	var st_zc := SurfaceTool.new()
	st_zc.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_crystal_prism(st_zc, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 4.9, 0.0), 1.45, 6, Color.WHITE, Color.WHITE)
	for ci in range(5):
		var ca := float(ci) * TAU / 5.0
		var b_p := Vector3(cos(ca) * 0.85, 0.0, sin(ca) * 0.85)
		var t_p := Vector3(cos(ca) * 1.95, 2.95, sin(ca) * 1.95)
		_add_crystal_prism(st_zc, b_p, t_p, 0.56, 5, Color.WHITE, Color.WHITE)
	st_zc.generate_normals()
	_mesh_giant_crystal = st_zc.commit()

	# 4. Tumbling 3D Severed Demon Head (crimson-tinted oni skull + twin curving horns + neck stump)
	var st_hd := SurfaceTool.new()
	st_hd.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_skin := Color(0.56, 0.24, 0.24)
	var c_horn := Color(0.14, 0.10, 0.12)
	var c_neck := Color(0.76, 0.06, 0.10)
	_add_crystal_prism(st_hd, Vector3(0.0, -0.22, 0.0), Vector3(0.0, 0.26, 0.0), 0.23, 8, c_neck, c_skin)
	_add_crystal_prism(st_hd, Vector3(-0.11, 0.16, 0.04), Vector3(-0.24, 0.44, 0.12), 0.06, 5, c_horn, c_horn)
	_add_crystal_prism(st_hd, Vector3(0.11, 0.16, 0.04), Vector3(0.24, 0.44, 0.12), 0.06, 5, c_horn, c_horn)
	st_hd.generate_normals()
	_mesh_severed_head = st_hd.commit()

	# 5. Crisp 6-point Snowflake mesh
	var st_sf := SurfaceTool.new()
	st_sf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for si in range(6):
		var a := float(si) * PI / 3.0
		var ax := Vector3(cos(a), sin(a), 0.0) * 0.18
		var nrm := Vector3(-sin(a), cos(a), 0.0) * 0.032
		_emit_tri_colored(st_sf, Vector3.ZERO, Color.WHITE, nrm, Color.WHITE, ax, Color.WHITE)
		_emit_tri_colored(st_sf, Vector3.ZERO, Color.WHITE, ax, Color.WHITE, -nrm, Color.WHITE)
	st_sf.generate_normals()
	_mesh_snowflake = st_sf.commit()


func _add_crystal_prism(st: SurfaceTool, base: Vector3, tip: Vector3, radius: float, sides: int, col_base: Color, col_tip: Color) -> void:
	var axis := tip - base
	if axis.length_squared() < 0.0001:
		return
	var dir := axis.normalized()
	var ref := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var u := dir.cross(ref).normalized()
	var v := dir.cross(u).normalized()
	var mid := base.lerp(tip, 0.62)
	var b_pts: Array[Vector3] = []
	var m_pts: Array[Vector3] = []
	for i in range(sides):
		var ang := float(i) * TAU / float(sides)
		var ofs := (u * cos(ang) + v * sin(ang))
		b_pts.append(base + ofs * (radius * 0.72))
		m_pts.append(mid + ofs * radius)
	for i in range(sides):
		var j := (i + 1) % sides
		_emit_tri_colored(st, base, col_base, b_pts[j], col_base, b_pts[i], col_base)
		_emit_quad_colored(st, b_pts[i], col_base, b_pts[j], col_base, m_pts[j], col_tip, m_pts[i], col_tip)
		_emit_tri_colored(st, m_pts[i], col_tip, m_pts[j], col_tip, tip, col_tip)


func _make_curve_tex(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for pt in points:
		var v: Vector2 = pt
		curve.add_point(v)
	var ct := CurveTexture.new()
	ct.width = 64
	ct.curve = curve
	return ct


func _make_alpha_grad(stops: Array) -> GradientTexture1D:
	var grad := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for s in stops:
		offsets.append(float(s[0]))
		colors.append(Color(1.0, 1.0, 1.0, float(s[1])))
	grad.offsets = offsets
	grad.colors = colors
	var gt := GradientTexture1D.new()
	gt.width = 64
	gt.gradient = grad
	return gt


# =============================================================================
# Procedurally Painted Stylized Okami / Ukiyo-e Brush Textures (PackedByteArray)
# =============================================================================

func _build_procedural_textures() -> void:
	_tex_enso_ring = _make_enso_ring_tex(192)
	_tex_slash_arc = _make_slash_arc_tex(192)
	_tex_edo_cloud = _make_edo_cloud_tex(128)
	_tex_sakura_petal = _make_sakura_petal_tex(128)
	_tex_ofuda = _make_ofuda_tex(64, 128)
	_tex_flame_wisp = _make_flame_wisp_tex(128)
	_tex_starburst = _make_starburst_tex(192)
	_tex_spiderweb = _make_spiderweb_tex(192)
	_tex_cursed_seal = _make_cursed_seal_tex(192)
	var hd_mandala := load("res://assets/vfx/solar_mandala_hd.png") as Texture2D
	_tex_solar_mandala = hd_mandala if hd_mandala != null else _make_solar_mandala_tex(512)
	_tex_spark_stroke = _make_spark_stroke_tex(64)
	_tex_shard = _make_shard_tex(64)

	_tex_crater = _make_crater_tex(128)
	_tex_scorch = _make_scorch_tex(128)
	_tex_lava = _make_lava_tex(128)
	_tex_blood = _make_blood_tex(128)
	_tex_sakura_ring = _make_sakura_decal_tex(128)
	_tex_footprint_sandal = _make_footprint_sandal_tex(64)
	_tex_footprint_hoof = _make_footprint_hoof_tex(64)
	_tex_footprint_claw = _make_footprint_claw_tex(64)


func _finalize_tex(w: int, h: int, buf: PackedByteArray) -> ImageTexture:
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _blend_px(buf: PackedByteArray, w: int, h: int, x: int, y: int, r: float, g: float, b: float, a: float) -> void:
	if x < 0 or x >= w or y < 0 or y >= h or a <= 0.002:
		return
	var idx := (y * w + x) * 4
	var sa := clampf(a, 0.0, 1.0)
	var da := float(buf[idx + 3]) / 255.0
	var out_a := sa + da * (1.0 - sa)
	if out_a <= 0.001:
		return
	var inv_a := 1.0 / out_a
	var dr := float(buf[idx]) / 255.0
	var dg := float(buf[idx + 1]) / 255.0
	var db := float(buf[idx + 2]) / 255.0
	var out_r := (r * sa + dr * da * (1.0 - sa)) * inv_a
	var out_g := (g * sa + dg * da * (1.0 - sa)) * inv_a
	var out_b := (b * sa + db * da * (1.0 - sa)) * inv_a
	buf[idx] = clampi(int(round(out_r * 255.0)), 0, 255)
	buf[idx + 1] = clampi(int(round(out_g * 255.0)), 0, 255)
	buf[idx + 2] = clampi(int(round(out_b * 255.0)), 0, 255)
	buf[idx + 3] = clampi(int(round(out_a * 255.0)), 0, 255)


func _draw_disc(buf: PackedByteArray, w: int, h: int, cx: float, cy: float, radius: float, col: Color, aa: float = 1.4) -> void:
	var min_x := maxi(0, int(floor(cx - radius - aa)))
	var max_x := mini(w - 1, int(ceil(cx + radius + aa)))
	var min_y := maxi(0, int(floor(cy - radius - aa)))
	var max_y := mini(h - 1, int(ceil(cy + radius + aa)))
	for y in range(min_y, max_y + 1):
		var dy := (float(y) + 0.5) - cy
		for x in range(min_x, max_x + 1):
			var dx := (float(x) + 0.5) - cx
			var d := sqrt(dx * dx + dy * dy)
			var cov := 1.0 - smoothstep(radius - aa * 0.5, radius + aa * 0.5, d)
			if cov > 0.002:
				_blend_px(buf, w, h, x, y, col.r, col.g, col.b, col.a * cov)


func _draw_capsule(buf: PackedByteArray, w: int, h: int, p0: Vector2, p1: Vector2, r0: float, r1: float, col: Color, aa: float = 1.4) -> void:
	var r_max := maxf(r0, r1) + aa
	var min_x := maxi(0, int(floor(minf(p0.x, p1.x) - r_max)))
	var max_x := mini(w - 1, int(ceil(maxf(p0.x, p1.x) + r_max)))
	var min_y := maxi(0, int(floor(minf(p0.y, p1.y) - r_max)))
	var max_y := mini(h - 1, int(ceil(maxf(p0.y, p1.y) + r_max)))
	var seg := p1 - p0
	var seg_len_sq := maxf(0.0001, seg.length_squared())
	for y in range(min_y, max_y + 1):
		var py := float(y) + 0.5
		for x in range(min_x, max_x + 1):
			var px := float(x) + 0.5
			var t := clampf(((px - p0.x) * seg.x + (py - p0.y) * seg.y) / seg_len_sq, 0.0, 1.0)
			var qx := p0.x + seg.x * t
			var qy := p0.y + seg.y * t
			var d := sqrt((px - qx) * (px - qx) + (py - qy) * (py - qy))
			var rad := lerpf(r0, r1, t)
			var cov := 1.0 - smoothstep(rad - aa * 0.5, rad + aa * 0.5, d)
			if cov > 0.002:
				_blend_px(buf, w, h, x, y, col.r, col.g, col.b, col.a * cov)


func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


# 1. Hand-brushed Sumi-e Enso ink circle (tapered bristle stroke, calligraphy gap, wobble, splatters)
func _make_enso_ring_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var start_a := -0.84 * PI
	var arc_len := 1.88 * PI

	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r < 0.42 or r > 0.98:
				continue
			var ang := atan2(dy, dx)
			var sweep := fposmod(ang - start_a, TAU)
			if sweep > arc_len:
				continue
			var u := sweep / arc_len
			var r_mid := 0.72 + 0.026 * sin(u * 9.0 + 0.5) + 0.014 * cos(u * 17.0)

			# Calligraphic brush pressure profile: bold entry -> full belly -> tapered kasure tail
			var w_entry := smoothstep(0.0, 0.09, u)
			var w_exit := 1.0 - smoothstep(0.68, 1.0, u) * 0.76
			var half_w := (0.042 + 0.072 * sin(u * PI) * 0.85 + 0.022 * w_entry) * (0.45 + 0.55 * w_exit)
			half_w *= smoothstep(0.0, 0.035, u) * (1.0 - smoothstep(0.95, 1.0, u))

			var d := absf(r - r_mid)
			var aa := 0.018
			if d > half_w + aa:
				continue

			var edge_cov := 1.0 - smoothstep(half_w - aa, half_w + aa, d)
			# Dry-brush bristle streaks (kasure) near end of stroke
			var bristle := 1.0
			if u > 0.56:
				var k_str := smoothstep(0.56, 0.96, u)
				var ridges := 0.5 + 0.5 * sin((r - r_mid) * 140.0 + sin(u * 14.0) * 1.4)
				bristle = lerpf(1.0, smoothstep(0.24, 0.78, ridges), k_str * 0.88)

			var alpha := edge_cov * bristle
			if alpha <= 0.01:
				continue

			# Dark Sumi-e ink rim bordering a luminous white brushstroke center
			var rim_t := smoothstep(half_w * 0.56, half_w * 0.88, d)
			var fiber := 0.90 + 0.10 * sin((r - r_mid) * 85.0 + u * 22.0)
			var col_r := lerpf(1.0 * fiber, 0.045, rim_t)
			var col_g := lerpf(0.98 * fiber, 0.035, rim_t)
			var col_b := lerpf(0.94 * fiber, 0.055, rim_t)
			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(col_r * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(col_g * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(col_b * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	# Stamp organic asymmetrical brush-flick splatter droplets clustered near entry & dry-brush exit
	var splats: Array[Vector3] = [
		Vector3(start_a - 0.14, 0.77, 3.6),
		Vector3(start_a - 0.06, 0.86, 2.2),
		Vector3(start_a + 0.18, 0.87, 3.0),
		Vector3(start_a + 0.52, 0.88, 2.0),
		Vector3(start_a + 1.45, 0.86, 2.4),
		Vector3(start_a + 2.65, 0.85, 2.8),
		Vector3(start_a + 3.45, 0.88, 1.9),
		Vector3(start_a + 4.85, 0.84, 3.2),
		Vector3(start_a + 5.35, 0.81, 2.6),
		Vector3(start_a + 5.65, 0.75, 2.0),
		Vector3(start_a + 5.88, 0.71, 3.4),
		Vector3(start_a + 6.02, 0.78, 1.8),
	]
	for sp in splats:
		var sx := half + cos(sp.x) * half * sp.y
		var sy := half + sin(sp.x) * half * sp.y
		_draw_disc(buf, res, res, sx, sy, sp.z + 1.4, Color(0.04, 0.03, 0.06, 0.94), 1.1)
		_draw_disc(buf, res, res, sx, sy, sp.z, Color(0.98, 0.96, 0.92, 0.92), 1.0)

	return _finalize_tex(res, res, buf)


# 2. Curved calligraphic katana / claw slash arc (wide blazing crescent + razor tips + sumi-e ink rim)
func _make_slash_arc_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var half_arc := 0.66 * PI

	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r < 0.28 or r > 0.98:
				continue
			var ang := atan2(dy, dx)
			if absf(ang) > half_arc:
				continue
			var u := (ang + half_arc) / (2.0 * half_arc) # 0 = tail tip, 1 = leading blade tip
			# Asymmetric Iaido slash profile: sweeping thick belly slightly toward leading edge
			var env := pow(sin(u * PI), 0.62) * (0.76 + 0.36 * u)
			var r_out := 0.78 + 0.10 * env
			var r_in := 0.78 - 0.34 * env
			var aa := 0.018

			var alpha := 0.0
			var cr := 1.0
			var cg := 0.98
			var cb := 0.94

			if r <= r_out + aa and r >= r_in - aa:
				var span := maxf(0.01, r_out - r_in)
				var rel := (r - r_in) / span
				var outer_cov := 1.0 - smoothstep(r_out - aa, r_out + aa, r)
				var inner_cov := smoothstep(r_in - aa, r_in + aa, r)

				# Trailing calligraphic brush-bristle wake streaks
				var wake := 1.0
				if rel < 0.42:
					var ridges := 0.5 + 0.5 * sin(rel * 42.0 + u * 6.0)
					wake = lerpf(0.28 + 0.72 * ridges, 1.0, smoothstep(0.0, 0.42, rel))

				alpha = outer_cov * inner_cov * wake * (0.30 + 0.70 * smoothstep(0.0, 0.26, rel))
				var outer_ink := smoothstep(0.84, 0.96, rel)
				var inner_ink := (1.0 - smoothstep(0.02, 0.14, rel)) * 0.70
				var ink_mix := clampf(maxf(outer_ink, inner_ink), 0.0, 1.0)
				var hot_core := smoothstep(0.42, 0.80, rel)
				cr = lerpf(lerpf(0.78, 1.0, hot_core), 0.035, ink_mix)
				cg = lerpf(lerpf(0.76, 1.0, hot_core), 0.025, ink_mix)
				cb = lerpf(lerpf(0.80, 0.98, hot_core), 0.045, ink_mix)
			else:
				# Crisp parallel inner curved motion-speed ribbon trailing behind the main slash
				var wake_r := 0.42 + 0.05 * sin(u * PI)
				var wake_d := absf(r - wake_r)
				var wake_w := 0.024 * pow(sin(u * PI), 1.2)
				if wake_w > 0.004 and wake_d < wake_w + 0.012 and u > 0.12 and u < 0.88:
					alpha = (1.0 - smoothstep(wake_w - 0.008, wake_w + 0.012, wake_d)) * 0.78
					var w_ink := smoothstep(wake_w * 0.45, wake_w, wake_d)
					cr = lerpf(0.96, 0.04, w_ink)
					cg = lerpf(0.95, 0.03, w_ink)
					cb = lerpf(0.92, 0.05, w_ink)

			if alpha <= 0.01:
				continue
			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	# 4 flying ink-flick droplets off the leading blade tip
	for i in range(4):
		var fi := float(i)
		var a := half_arc - 0.18 + fi * 0.10
		var dist := half * (0.76 + fmod(fi * 0.07, 0.14))
		var sx := half + cos(a) * dist
		var sy := half + sin(a) * dist
		_draw_disc(buf, res, res, sx, sy, 3.0 - fi * 0.3, Color(0.04, 0.03, 0.06, 0.90), 1.0)
		_draw_disc(buf, res, res, sx, sy, 1.8 - fi * 0.2, Color(1.0, 0.98, 0.94, 0.90), 0.9)

	return _finalize_tex(res, res, buf)


# 3. Soft billowing stylized Ukiyo-e / Okami Edo cloud puff (ZERO square edges!)
func _make_edo_cloud_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5

	# Plump overlapping rounded lobes forming an authentic Ukiyo-e billowing cloud
	var lobes: Array[Vector3] = [
		Vector3(0.0, -0.18, 0.42),
		Vector3(-0.38, -0.02, 0.34),
		Vector3(0.38, 0.00, 0.32),
		Vector3(-0.48, 0.24, 0.26),
		Vector3(0.48, 0.24, 0.26),
		Vector3(-0.16, 0.26, 0.30),
		Vector3(0.18, 0.26, 0.30),
	]

	for y in range(res):
		var ny := (float(y) + 0.5 - half) / half
		for x in range(res):
			var nx := (float(x) + 0.5 - half) / half
			var d := 99.0
			for lb in lobes:
				var dl := sqrt((nx - lb.x) * (nx - lb.x) + (ny - lb.y) * (ny - lb.y)) - lb.z
				d = _smin(d, dl, 0.11)
			# Smooth rounded lower belly (softly flatten bottom without sharp notch corners)
			var base_clip := ny - 0.50
			d = -_smin(-d, -base_clip, 0.08)

			var aa := 0.026
			if d > aa:
				continue
			var cov := 1.0 - smoothstep(-aa, aa, d)

			# Bold dark Sumi-e ink outline + warm woodblock paper shading inside
			var ink_t := smoothstep(-0.082, -0.044, d)
			var lower_shade := smoothstep(0.06, 0.46, ny) * 0.16
			var top_glow := (1.0 - smoothstep(-0.55, 0.15, ny)) * 0.04
			var grain := 0.018 * sin(ny * 40.0 + sin(nx * 5.0))
			var base_v := clampf(0.96 - lower_shade + top_glow + grain, 0.0, 1.0)
			var cr := lerpf(base_v, 0.05, ink_t)
			var cg := lerpf(base_v * 0.96, 0.04, ink_t)
			var cb := lerpf(base_v * 0.91, 0.07, ink_t)

			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(cov * 255.0)), 0, 255)

	# Graceful curved Ukiyo-e inner billow curl accent
	var curl_pts: Array[Vector2] = [
		Vector2(half * 0.56, half * 1.18),
		Vector2(half * 0.72, half * 1.06),
		Vector2(half * 0.92, half * 1.06),
		Vector2(half * 1.04, half * 1.16),
	]
	for i in range(curl_pts.size() - 1):
		_draw_capsule(buf, res, res, curl_pts[i], curl_pts[i + 1], 1.7, 1.3, Color(0.14, 0.10, 0.15, 0.44), 1.1)
	return _finalize_tex(res, res, buf)


# 4. Notched heart-shaped Japanese Sakura blossom petal (soft organic petal curve)
func _make_sakura_petal_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5

	for y in range(res):
		var ny := (float(y) + 0.5 - half) / half
		for x in range(res):
			var nx := (float(x) + 0.5 - half) / half
			# Plump oval cherry blossom petal body + gentle crown cleft
			var sx := nx / 0.62
			var sy := (ny - 0.04) / 0.74
			var taper := 1.0 - clampf((ny - 0.05) * 0.52, 0.0, 0.58)
			var d_body := sqrt((sx / maxf(0.32, taper)) * (sx / maxf(0.32, taper)) + sy * sy) - 0.94
			# Two soft rounded top cheeks
			var d_l := sqrt((nx + 0.22) * (nx + 0.22) + (ny + 0.30) * (ny + 0.30)) - 0.40
			var d_r := sqrt((nx - 0.22) * (nx - 0.22) + (ny + 0.30) * (ny + 0.30)) - 0.40
			var d := _smin(d_body, _smin(d_l, d_r, 0.08), 0.10)

			# Signature graceful Sakura V-notch at crown
			var notch := (0.24 - absf(nx) * 1.85) - (ny + 0.76)
			d = maxf(d, notch)

			var aa := 0.028
			if d > aa:
				continue
			var cov := 1.0 - smoothstep(-aa, aa, d)
			var ink_t := smoothstep(-0.055, -0.018, d)
			var tip_blush := smoothstep(0.65, -0.58, ny)
			var vein := exp(-absf(nx) * 11.0) * 0.08
			var cr := lerpf(1.0, 0.16, ink_t)
			var cg := lerpf(lerpf(0.95, 0.78, tip_blush) + vein, 0.08, ink_t)
			var cb := lerpf(lerpf(0.97, 0.88, tip_blush) + vein, 0.14, ink_t)

			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(cov * 255.0)), 0, 255)

	return _finalize_tex(res, res, buf)


# 5. Japanese Ofuda paper talisman (御札): ivory washi + black ink rim + vermilion border + kanji + hanko stamp
func _make_ofuda_tex(w: int, h: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(w * h * 4)

	var m := 4
	for y in range(m, h - m):
		var grain := 0.02 * sin(float(y) * 0.9)
		for x in range(m, w - m):
			var border_x := mini(x - m, (w - 1 - m) - x)
			var border_y := mini(y - m, (h - 1 - m) - y)
			var bd := mini(border_x, border_y)

			var cr := 0.99 + grain
			var cg := 0.95 + grain
			var cb := 0.86 + grain
			if bd < 3:
				# Crisp dark Sumi-e paper outline
				cr = 0.08; cg = 0.06; cb = 0.10
			elif bd >= 6 and bd <= 8:
				# Authentic vermilion inner Shinto frame
				cr = 0.86; cg = 0.16; cb = 0.12

			var idx := (y * w + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = 255

	# Sacred top folded chevron
	var ink := Color(0.09, 0.06, 0.10, 0.96)
	var cx := float(w) * 0.5
	_draw_capsule(buf, w, h, Vector2(16.0, 22.0), Vector2(cx, 15.0), 1.6, 1.8, ink, 1.0)
	_draw_capsule(buf, w, h, Vector2(cx, 15.0), Vector2(float(w) - 16.0, 22.0), 1.8, 1.6, ink, 1.0)

	# Bold calligraphy kanji brushwork down center spine
	_draw_capsule(buf, w, h, Vector2(cx, 25.0), Vector2(cx, 90.0), 2.8, 2.0, ink, 1.0)
	_draw_capsule(buf, w, h, Vector2(18.0, 34.0), Vector2(46.0, 31.0), 2.2, 1.8, ink, 1.0)
	_draw_capsule(buf, w, h, Vector2(20.0, 48.0), Vector2(44.0, 46.0), 2.0, 1.8, ink, 1.0)
	_draw_capsule(buf, w, h, Vector2(16.0, 62.0), Vector2(48.0, 59.0), 2.4, 2.0, ink, 1.0)
	_draw_capsule(buf, w, h, Vector2(22.0, 76.0), Vector2(42.0, 74.0), 2.0, 1.6, ink, 1.0)
	_draw_capsule(buf, w, h, Vector2(19.0, 34.0), Vector2(18.0, 52.0), 1.8, 1.4, ink, 1.0)
	_draw_capsule(buf, w, h, Vector2(45.0, 32.0), Vector2(44.0, 52.0), 1.8, 1.4, ink, 1.0)

	# Crimson hanko seal stamp near bottom
	for y in range(96, 112):
		for x in range(23, 41):
			var is_inner := (x == 25 or x == 38 or y == 98 or y == 109) and x >= 25 and x <= 38 and y >= 98 and y <= 109
			if is_inner:
				_blend_px(buf, w, h, x, y, 0.99, 0.95, 0.86, 0.90)
			else:
				_blend_px(buf, w, h, x, y, 0.88, 0.14, 0.12, 0.92)

	return _finalize_tex(w, h, buf)


# 6. Teardrop sinuous Edo flame tongue (unified curling Fudo Myo-o flame for additive glow)
func _make_flame_wisp_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5

	for y in range(res):
		var ny := (float(y) + 0.5 - half) / half # -1 top tip, +1 bottom base
		# Smooth vertical safety envelope so edges NEVER touch texture border
		var vert_fade := smoothstep(-0.95, -0.68, ny) * (1.0 - smoothstep(0.62, 0.90, ny))
		if vert_fade <= 0.002:
			continue
		var up_t := clampf((0.68 - ny) / 1.48, 0.0, 1.0)
		var sway := 0.13 * sin(up_t * 4.8) * up_t
		var w_main := 0.44 * pow(sin(clampf(up_t, 0.0, 1.0) * PI * 0.90 + 0.08), 0.78) * (1.0 - up_t * 0.88)

		# Curling left & right flame licks joined smoothly into the belly
		var left_t := clampf((0.58 - ny) / 0.98, 0.0, 1.0)
		var left_cx := -0.20 - 0.14 * sin(left_t * PI * 0.85)
		var left_w := 0.22 * pow(sin(left_t * PI), 0.80) * (1.0 - left_t * 0.65)

		var right_t := clampf((0.60 - ny) / 0.88, 0.0, 1.0)
		var right_cx := 0.20 + 0.13 * sin(right_t * PI * 0.85)
		var right_w := 0.20 * pow(sin(right_t * PI), 0.80) * (1.0 - right_t * 0.65)

		for x in range(res):
			var nx := (float(x) + 0.5 - half) / half
			var d_main := maxf(absf(nx - sway) - maxf(0.005, w_main), maxf(-0.80 - ny, ny - 0.64))
			var base_env := sqrt(nx * nx * 1.8 + (ny - 0.28) * (ny - 0.28) * 2.5) - 0.44
			var d_center := _smin(d_main, base_env, 0.14)

			var d_left := 99.0
			if ny > -0.38 and ny < 0.58:
				d_left = absf(nx - left_cx) - maxf(0.005, left_w)
			var d_right := 99.0
			if ny > -0.26 and ny < 0.60:
				d_right = absf(nx - right_cx) - maxf(0.005, right_w)

			var d := _smin(d_center, _smin(d_left, d_right, 0.06), 0.10)
			if d > 0.20:
				continue
			var field := clampf((0.20 - d) / 0.54, 0.0, 1.0) * vert_fade
			var alpha := smoothstep(0.0, 0.44, field)
			var core := smoothstep(0.28, 0.86, field)
			var cr := 1.0
			var cg := lerpf(0.46, 0.98, core)
			var cb := lerpf(0.14, 0.90, core * core)

			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	return _finalize_tex(res, res, buf)


# 7. Comic 12-point manga impact starburst with crisp Sumi-e ink rim
func _make_starburst_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var spikes := 12.0

	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r > 0.98:
				continue
			var ang := atan2(dy, dx) + 0.14
			var sector := fposmod(ang, TAU) / (TAU / spikes)
			var idx_i := int(floor(sector))
			var frac := sector - float(idx_i)
			var peak_shape := 1.0 - absf(frac * 2.0 - 1.0)
			peak_shape = pow(peak_shape, 1.35)
			var tip_r := 0.92 if (idx_i % 2 == 0) else 0.68
			var valley_r := 0.34
			var bound_r := lerpf(valley_r, tip_r, peak_shape)
			var d := r - bound_r
			var aa := 0.022
			if d > aa:
				continue
			var cov := 1.0 - smoothstep(-aa, aa, d)
			var ink_t := smoothstep(-0.078, -0.024, d)
			var core_t := 1.0 - smoothstep(0.08, 0.52, r)
			var cr := lerpf(lerpf(0.98, 1.0, core_t), 0.04, ink_t)
			var cg := lerpf(lerpf(0.84, 0.99, core_t), 0.03, ink_t)
			var cb := lerpf(lerpf(0.56, 0.94, core_t), 0.05, ink_t)

			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(cov * 255.0)), 0, 255)

	# Flying comic ink splatter dots orbiting just past the short valley gaps
	for i in range(6):
		var a := (float(i) / 6.0) * TAU + 0.40
		var dist := half * (0.76 + fmod(float(i) * 0.05, 0.12))
		_draw_disc(buf, res, res, half + cos(a) * dist, half + sin(a) * dist, 2.8, Color(0.05, 0.03, 0.07, 0.90), 1.0)
		_draw_disc(buf, res, res, half + cos(a) * dist, half + sin(a) * dist, 1.5, Color(1.0, 0.92, 0.65, 0.92), 0.9)

	return _finalize_tex(res, res, buf)


# 8. Radial ink-and-venom Jorogumo spiderweb decal (蜘蛛の巣)
func _make_spiderweb_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var spokes := 10
	var ink := Color(0.05, 0.08, 0.06, 0.92)
	var silk := Color(0.76, 1.0, 0.80, 0.94)
	var venom := Color(0.28, 1.0, 0.42, 0.96)

	var spoke_angles: PackedFloat32Array = PackedFloat32Array()
	spoke_angles.resize(spokes)
	for i in range(spokes):
		spoke_angles[i] = (float(i) / float(spokes)) * TAU + sin(float(i) * 2.3) * 0.09

	# Subtle toxic center shadow wash
	_draw_disc(buf, res, res, half, half, half * 0.26, Color(0.06, 0.22, 0.10, 0.55), half * 0.25)

	# 5 sagging catenary silk rings connecting spokes
	var ring_fracs: Array[float] = [0.22, 0.38, 0.54, 0.70, 0.86]
	for rf in ring_fracs:
		var rad := half * rf
		for i in range(spokes):
			var a0 := spoke_angles[i]
			var a1 := spoke_angles[(i + 1) % spokes]
			if a1 < a0:
				a1 += TAU
			var prev_p := Vector2(half + cos(a0) * rad, half + sin(a0) * rad)
			for sub in range(1, 5):
				var st := float(sub) / 4.0
				var a := lerpf(a0, a1, st)
				var sag := 1.0 - 0.16 * sin(st * PI)
				var cur_p := Vector2(half + cos(a) * rad * sag, half + sin(a) * rad * sag)
				_draw_capsule(buf, res, res, prev_p, cur_p, 2.5, 2.5, ink, 1.2)
				_draw_capsule(buf, res, res, prev_p, cur_p, 1.2, 1.2, silk, 1.0)
				prev_p = cur_p

	# 10 jagged radial anchor strands
	for i in range(spokes):
		var a := spoke_angles[i]
		var p_c := Vector2(half, half)
		var p_end := Vector2(half + cos(a) * half * 0.94, half + sin(a) * half * 0.94)
		_draw_capsule(buf, res, res, p_c, p_end, 3.0, 2.2, ink, 1.2)
		_draw_capsule(buf, res, res, p_c, p_end, 1.5, 1.0, silk, 1.0)

	# Woven hub + glowing venom droplets at intersections
	_draw_disc(buf, res, res, half, half, 9.0, ink, 1.5)
	_draw_disc(buf, res, res, half, half, 5.5, venom, 1.4)
	for i in range(spokes):
		var a := spoke_angles[i]
		var rf: float = ring_fracs[(i * 2) % ring_fracs.size()]
		var vx := half + cos(a) * half * rf
		var vy := half + sin(a) * half * rf
		_draw_disc(buf, res, res, vx, vy, 4.4, ink, 1.1)
		_draw_disc(buf, res, res, vx, vy, 2.8, venom, 1.0)

	return _finalize_tex(res, res, buf)


# 9. Japanese Onmyoji Seiman Pentagram / Cursed Seal decal (陰陽 / 晴明桔梗印)
func _make_cursed_seal_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var ink := Color(0.06, 0.03, 0.08, 0.95)
	var bright := Color(0.98, 0.92, 1.0, 0.96)

	# Concentric double ritual circles + subtle eerie core wash
	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r > 0.97:
				continue
			var outer_d := absf(r - 0.88)
			var inner_d := absf(r - 0.71)
			var ring_d := minf(outer_d, inner_d)
			var wash := (1.0 - smoothstep(0.0, 0.92, r)) * 0.22
			var ink_band := 1.0 - smoothstep(0.036, 0.056, ring_d)
			var core_band := 1.0 - smoothstep(0.014, 0.028, ring_d)
			var alpha := clampf(maxf(wash, ink_band * 0.95), 0.0, 0.96)
			if alpha <= 0.005:
				continue
			var cr := lerpf(lerpf(0.65, 0.06, ink_band), 1.0, core_band)
			var cg := lerpf(lerpf(0.55, 0.03, ink_band), 0.94, core_band)
			var cb := lerpf(lerpf(0.72, 0.09, ink_band), 1.0, core_band)
			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	# 12 ritual ticks & seal dots around the outer perimeter band
	for i in range(12):
		var a := (float(i) / 12.0) * TAU
		var p0 := Vector2(half + cos(a) * half * 0.73, half + sin(a) * half * 0.73)
		var p1 := Vector2(half + cos(a) * half * 0.85, half + sin(a) * half * 0.85)
		_draw_capsule(buf, res, res, p0, p1, 3.0, 2.4, ink, 1.1)
		_draw_capsule(buf, res, res, p0, p1, 1.5, 1.2, bright, 1.0)

	# Crisp 5-pointed Seiman Pentagram Star inside
	var star_pts: Array[Vector2] = []
	for k in range(5):
		var a := -PI * 0.5 + float(k) * (TAU / 5.0)
		star_pts.append(Vector2(half + cos(a) * half * 0.69, half + sin(a) * half * 0.69))
	for k in range(5):
		var a_pt: Vector2 = star_pts[k]
		var b_pt: Vector2 = star_pts[(k + 2) % 5]
		_draw_capsule(buf, res, res, a_pt, b_pt, 5.2, 5.2, ink, 1.3)
	for k in range(5):
		var a_pt: Vector2 = star_pts[k]
		var b_pt: Vector2 = star_pts[(k + 2) % 5]
		_draw_capsule(buf, res, res, a_pt, b_pt, 2.4, 2.4, bright, 1.1)

	# Central mystic Onmyoji eye/circle
	_draw_disc(buf, res, res, half, half, 13.0, ink, 1.4)
	_draw_disc(buf, res, res, half, half, 8.5, bright, 1.2)
	_draw_disc(buf, res, res, half, half, 4.0, ink, 1.1)

	return _finalize_tex(res, res, buf)


# 10. Sacred Amaterasu Solar Mandala Wheel (for Descending Solar Sun & Solar Skills)
func _make_solar_mandala_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var ink := Color(0.08, 0.04, 0.04, 0.92)
	var gold := Color(1.0, 0.96, 0.78, 0.96)

	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r > 0.96:
				continue
			var d1 := absf(r - 0.78)
			var d2 := absf(r - 0.52)
			var rd := minf(d1, d2)
			var ink_b := 1.0 - smoothstep(0.038, 0.062, rd)
			var core_b := 1.0 - smoothstep(0.016, 0.032, rd)
			var glow := (1.0 - smoothstep(0.0, 0.88, r)) * 0.24
			var alpha := clampf(maxf(glow, ink_b * 0.94), 0.0, 0.96)
			if alpha <= 0.005:
				continue
			var cr := lerpf(lerpf(1.0, 0.08, ink_b), 1.0, core_b)
			var cg := lerpf(lerpf(0.90, 0.05, ink_b), 0.97, core_b)
			var cb := lerpf(lerpf(0.54, 0.04, ink_b), 0.82, core_b)
			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	# 12 alternating sacred sun rays around outer rim + inner 8-spoke solar blossom
	for i in range(12):
		var a := (float(i) / 12.0) * TAU
		var r0 := half * 0.53
		var r1 := half * (0.94 if i % 2 == 0 else 0.85)
		var p0 := Vector2(half + cos(a) * r0, half + sin(a) * r0)
		var p1 := Vector2(half + cos(a) * r1, half + sin(a) * r1)
		_draw_capsule(buf, res, res, p0, p1, 3.8, 1.0, ink, 1.1)
		_draw_capsule(buf, res, res, p0, p1, 2.0, 0.5, gold, 1.0)
	for i in range(8):
		var a := (float(i) / 8.0) * TAU + PI * 0.125
		var p0 := Vector2(half + cos(a) * half * 0.18, half + sin(a) * half * 0.18)
		var p1 := Vector2(half + cos(a) * half * 0.48, half + sin(a) * half * 0.48)
		_draw_capsule(buf, res, res, p0, p1, 2.4, 0.8, ink, 1.0)
		_draw_capsule(buf, res, res, p0, p1, 1.3, 0.4, gold, 0.9)
	_draw_disc(buf, res, res, half, half, 9.5, ink, 1.2)
	_draw_disc(buf, res, res, half, half, 6.2, gold, 1.1)

	return _finalize_tex(res, res, buf)


# 11. Sharp calligraphic diamond-star spark stroke (replaces flat square particles everywhere)
func _make_spark_stroke_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	for y in range(res):
		var ny := (float(y) + 0.5 - half) / half
		for x in range(res):
			var nx := (float(x) + 0.5 - half) / half
			# Crisp 4-point manga spark needle (tall vertical streak + short horizontal glint)
			var vertical_needle := maxf(0.0, 1.0 - (absf(nx) * 3.8 + absf(ny) * 1.08))
			var horiz_glint := maxf(0.0, 1.0 - (absf(nx) * 1.65 + absf(ny) * 4.4))
			var soft_core := maxf(0.0, 1.0 - sqrt(nx * nx * 2.2 + ny * ny * 1.4)) * 0.65
			var f := clampf(maxf(maxf(vertical_needle, horiz_glint), soft_core), 0.0, 1.0)
			if f <= 0.01:
				continue
			var alpha := smoothstep(0.01, 0.42, f)
			var core := smoothstep(0.28, 0.82, f)
			var idx := (y * res + x) * 4
			buf[idx] = 255
			buf[idx + 1] = clampi(int(round(lerpf(0.84, 1.0, core) * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(lerpf(0.68, 1.0, core) * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)
	return _finalize_tex(res, res, buf)


# =============================================================================
# Stylized Ukiyo-e Ground Decal Textures
# =============================================================================

func _make_crater_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var jagged := r + 0.08 * sin(ang * 7.0) + 0.05 * cos(ang * 11.0)
			if jagged >= 0.96:
				continue
			var alpha := (1.0 - smoothstep(0.46, 0.96, jagged)) * 0.86
			var rim := 1.0 - smoothstep(0.03, 0.09, absf(jagged - 0.52))
			var cr := lerpf(0.24, 0.06, rim)
			var cg := lerpf(0.18, 0.04, rim)
			var cb := lerpf(0.14, 0.05, rim)
			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	# 10 radiating comic earth fracture cracks
	var crack_ink := Color(0.05, 0.03, 0.04, 0.92)
	for i in range(10):
		var a := (float(i) / 10.0) * TAU + 0.22
		var bend := 0.14 if i % 2 == 0 else -0.14
		var p0 := Vector2(half + cos(a) * half * 0.28, half + sin(a) * half * 0.28)
		var p1 := Vector2(half + cos(a + bend) * half * 0.62, half + sin(a + bend) * half * 0.62)
		var p2 := Vector2(half + cos(a - bend * 0.5) * half * 0.88, half + sin(a - bend * 0.5) * half * 0.88)
		_draw_capsule(buf, res, res, p0, p1, 2.4, 1.6, crack_ink, 1.0)
		_draw_capsule(buf, res, res, p1, p2, 1.6, 0.5, crack_ink, 1.0)

	return _finalize_tex(res, res, buf)


func _make_scorch_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var blast := r + 0.14 * sin(ang * 9.0) * cos(ang * 4.0)
			if blast >= 0.96:
				continue
			var alpha := (1.0 - smoothstep(0.25, 0.96, blast)) * 0.90
			var idx := (y * res + x) * 4
			buf[idx] = 16
			buf[idx + 1] = 12
			buf[idx + 2] = 16
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	for i in range(16):
		var a := (float(i) / 16.0) * TAU + sin(float(i) * 2.1) * 0.12
		var p0 := Vector2(half + cos(a) * half * 0.16, half + sin(a) * half * 0.16)
		var p1 := Vector2(half + cos(a) * half * (0.72 + fmod(float(i) * 0.07, 0.22)), half + sin(a) * half * (0.72 + fmod(float(i) * 0.07, 0.22)))
		_draw_capsule(buf, res, res, p0, p1, 3.0, 0.6, Color(0.05, 0.04, 0.05, 0.78), 1.2)

	return _finalize_tex(res, res, buf)


func _make_lava_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var n := r + 0.10 * sin(ang * 6.0) + 0.05 * cos(ang * 13.0)
			if n >= 0.96:
				continue
			var alpha := (1.0 - smoothstep(0.55, 0.96, n)) * 0.94
			var heat := 1.0 - smoothstep(0.05, 0.72, n)
			var cr := lerpf(0.16, 1.0, heat)
			var cg := lerpf(0.05, 0.58, heat * heat)
			var cb := lerpf(0.04, 0.14, heat * heat * heat)
			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	# Glowing branching magma fissure veins
	for i in range(7):
		var a := (float(i) / 7.0) * TAU + 0.35
		var bend := 0.22 if i % 2 == 0 else -0.22
		var p0 := Vector2(half, half)
		var p1 := Vector2(half + cos(a + bend) * half * 0.48, half + sin(a + bend) * half * 0.48)
		var p2 := Vector2(half + cos(a - bend * 0.4) * half * 0.86, half + sin(a - bend * 0.4) * half * 0.86)
		_draw_capsule(buf, res, res, p0, p1, 4.2, 2.4, Color(1.0, 0.46, 0.08, 0.95), 1.4)
		_draw_capsule(buf, res, res, p0, p1, 1.8, 0.9, Color(1.0, 0.92, 0.48, 0.96), 1.0)
		_draw_capsule(buf, res, res, p1, p2, 2.2, 0.6, Color(1.0, 0.52, 0.12, 0.88), 1.2)

	return _finalize_tex(res, res, buf)


func _make_blood_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var ink := Color(0.06, 0.03, 0.05, 0.90)
	var crim := Color(0.74, 0.07, 0.09, 0.92)

	# Dynamic chanbara fude brush-flick streaks shooting out from the splatter core
	var streak_angles: Array[Vector2] = [
		Vector2(-0.52, 0.88), Vector2(-0.14, 0.93), Vector2(0.32, 0.86),
		Vector2(0.88, 0.76), Vector2(2.48, 0.72), Vector2(-2.15, 0.78),
	]
	for st_a in streak_angles:
		var a := st_a.x
		var p0 := Vector2(half + cos(a) * half * 0.16, half + sin(a) * half * 0.16)
		var p1 := Vector2(half + cos(a) * half * st_a.y, half + sin(a) * half * st_a.y)
		_draw_capsule(buf, res, res, p0, p1, 7.2, 1.4, ink, 1.2)
		_draw_capsule(buf, res, res, p0, p1, 5.0, 0.6, crim, 1.0)

	# Central irregular sumi-ink & cinnabar brush blotch
	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var bound := 0.44 + 0.10 * sin(ang * 5.0 + 0.8) + 0.06 * cos(ang * 9.0)
			var d := r - bound
			var aa := 0.03
			if d > aa:
				continue
			var cov := 1.0 - smoothstep(-aa, aa, d)
			var ink_t := smoothstep(-0.075, -0.015, d)
			var cr := lerpf(0.66, 0.07, ink_t)
			var cg := lerpf(0.06, 0.03, ink_t)
			var cb := lerpf(0.08, 0.05, ink_t)
			_blend_px(buf, res, res, x, y, cr, cg, cb, cov * 0.90)

	# Chanbara flicked ink & crimson splatter droplets
	for i in range(10):
		var fi := float(i)
		var a := (fi / 10.0) * TAU + sin(fi * 3.1) * 0.25
		var dist := half * (0.64 + fmod(fi * 0.13, 0.24))
		var rad := 2.2 + fmod(fi * 1.1, 2.8)
		var cx := half + cos(a) * dist
		var cy := half + sin(a) * dist
		_draw_disc(buf, res, res, cx, cy, rad + 1.2, ink, 1.0)
		_draw_disc(buf, res, res, cx, cy, rad, crim, 1.0)

	return _finalize_tex(res, res, buf)


func _make_sakura_decal_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	for y in range(res):
		var dy := (float(y) + 0.5 - half) / half
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var petal_wave := 0.78 + 0.065 * cos(ang * 5.0)
			var outer_b := 1.0 - smoothstep(0.024, 0.085, absf(r - petal_wave))
			var inner_b := 1.0 - smoothstep(0.014, 0.048, absf(r - 0.52))
			var fill := (1.0 - smoothstep(0.0, 0.88, r)) * 0.18
			var alpha := clampf(outer_b * 0.86 + inner_b * 0.65 + fill, 0.0, 0.90)
			if alpha <= 0.005:
				continue
			var cr := lerpf(1.0, 1.0, inner_b)
			var cg := lerpf(0.76, 0.90, inner_b)
			var cb := lerpf(0.86, 0.58, inner_b)
			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(alpha * 255.0)), 0, 255)

	# 5 delicate 5-petal blossom clusters orbiting the sacred floral mandala
	for i in range(5):
		var a := (float(i) / 5.0) * TAU
		var bx := half + cos(a) * half * 0.78
		var by := half + sin(a) * half * 0.78
		for p in range(5):
			var pa := a + (float(p) / 5.0) * TAU
			_draw_disc(buf, res, res, bx + cos(pa) * 4.5, by + sin(pa) * 4.5, 3.6, Color(1.0, 0.86, 0.94, 0.92), 1.1)
		_draw_disc(buf, res, res, bx, by, 2.2, Color(1.0, 0.88, 0.42, 0.96), 0.9)

	return _finalize_tex(res, res, buf)


# 12. Twin Japanese Waraji straw-sandal footprints (staggered left & right mud impressions)
func _make_footprint_sandal_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var rim_col := Color(0.18, 0.14, 0.10, 0.72)
	var sole_col := Color(0.32, 0.25, 0.18, 0.86)

	var feet: Array[Vector2] = [
		Vector2(half * 0.68, half * 0.82),
		Vector2(half * 1.32, half * 1.18),
	]
	for fc in feet:
		_draw_capsule(buf, res, res, fc + Vector2(0.0, -9.0), fc + Vector2(0.0, 9.0), 6.2, 5.0, rim_col, 1.5)
		_draw_capsule(buf, res, res, fc + Vector2(0.0, -8.0), fc + Vector2(0.0, 8.0), 4.6, 3.6, sole_col, 1.2)
		# Woven waraji straw-cord ridges
		for ri in range(-2, 3):
			var ry := fc.y + float(ri) * 3.2
			_draw_capsule(buf, res, res, Vector2(fc.x - 3.6, ry), Vector2(fc.x + 3.6, ry), 0.9, 0.9, rim_col, 0.8)

	return _finalize_tex(res, res, buf)


# 13. Twin cavalry U-shaped horse hoofprints (front + trailing staggered shoe impression)
func _make_footprint_hoof_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var centers: Array[Vector2] = [
		Vector2(half * 0.70, half * 0.78),
		Vector2(half * 1.30, half * 1.22),
	]
	for c in centers:
		for y in range(res):
			var dy := (float(y) + 0.5 - c.y) / 11.5
			for x in range(res):
				var dx := (float(x) + 0.5 - c.x) / 9.5
				var r := sqrt(dx * dx + dy * dy)
				if r < 0.42 or r > 1.05:
					continue
				# Leave rear heel notch open (U-shaped horseshoe)
				if dy > 0.36 and absf(dx) < 0.46:
					continue
				var band := 1.0 - smoothstep(0.18, 0.34, absf(r - 0.74))
				if band > 0.01:
					_blend_px(buf, res, res, x, y, 0.22, 0.16, 0.12, band * 0.90)
	return _finalize_tex(res, res, buf)


# 14. Sinister 3-toed Demon / Oni scorched claw print with faint ash-ember rim
func _make_footprint_claw_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5
	var char_col := Color(0.14, 0.06, 0.08, 0.92)
	var ember_col := Color(0.68, 0.16, 0.10, 0.55)
	var palm := Vector2(half, half * 1.26)
	_draw_disc(buf, res, res, palm.x, palm.y, 11.0, ember_col, 3.0)
	_draw_disc(buf, res, res, palm.x, palm.y, 8.2, char_col, 1.5)
	var toes: Array[Vector2] = [
		Vector2(half - 14.0, half * 0.46),
		Vector2(half, half * 0.30),
		Vector2(half + 14.0, half * 0.46),
	]
	for tp in toes:
		_draw_capsule(buf, res, res, palm, tp, 4.6, 1.2, ember_col, 1.8)
		_draw_capsule(buf, res, res, palm, tp, 3.2, 0.6, char_col, 1.1)
	return _finalize_tex(res, res, buf)


# 15. Hand-inked jagged pottery / clay / timber / obsidian physical shard with crisp Sumi-e contour
func _make_shard_tex(res: int) -> ImageTexture:
	var buf := PackedByteArray()
	buf.resize(res * res * 4)
	var half := float(res) * 0.5

	# Asymmetric 6-vertex fractured angular shard polygon (CCW in normalized -1..+1 coords)
	var verts: Array[Vector2] = [
		Vector2(-0.14, -0.84),
		Vector2(0.56, -0.46),
		Vector2(0.74, 0.16),
		Vector2(0.24, 0.80),
		Vector2(-0.48, 0.64),
		Vector2(-0.76, -0.14),
	]
	var vc := verts.size()

	for y in range(res):
		var ny := (float(y) + 0.5 - half) / half
		for x in range(res):
			var nx := (float(x) + 0.5 - half) / half
			var pt := Vector2(nx, ny)

			# Exact signed distance to the convex jagged shard polygon
			var min_edge_d := 99.0
			var inside := true
			for i in range(vc):
				var a: Vector2 = verts[i]
				var b: Vector2 = verts[(i + 1) % vc]
				var e := b - a
				var pa := pt - a
				# Cross product sign (CCW in Y-down screen space: e.x * pa.y - e.y * pa.x >= 0 is inside)
				if (e.x * pa.y - e.y * pa.x) < 0.0:
					inside = false
				var t := clampf(pa.dot(e) / maxf(0.0001, e.length_squared()), 0.0, 1.0)
				var d := (pa - e * t).length()
				if d < min_edge_d:
					min_edge_d = d

			var sd := -min_edge_d if inside else min_edge_d
			var aa := 0.042
			if sd > aa:
				continue
			var cov := 1.0 - smoothstep(-aa, aa, sd)

			# Crisp dark Sumi-e outline + angular chiseled highlight/shadow facets
			var ink_t := smoothstep(-0.15, -0.04, sd)
			var facet_split := clampf(nx * 0.72 + ny * 0.62, -1.0, 1.0)
			var facet_v := 0.98 if facet_split < -0.12 else (0.82 if facet_split < 0.28 else 0.64)
			var grain := 0.04 * sin((nx * 14.0 - ny * 11.0))
			var base_v := clampf(facet_v + grain, 0.45, 1.0)

			var cr := lerpf(base_v, 0.06, ink_t)
			var cg := lerpf(base_v * 0.97, 0.04, ink_t)
			var cb := lerpf(base_v * 0.94, 0.07, ink_t)

			var idx := (y * res + x) * 4
			buf[idx] = clampi(int(round(cr * 255.0)), 0, 255)
			buf[idx + 1] = clampi(int(round(cg * 255.0)), 0, 255)
			buf[idx + 2] = clampi(int(round(cb * 255.0)), 0, 255)
			buf[idx + 3] = clampi(int(round(cov * 255.0)), 0, 255)

	# Subtle crisp internal fracture ridge hairline
	_draw_capsule(
		buf, res, res,
		Vector2(half * 0.68, half * 0.64),
		Vector2(half * 1.24, half * 1.26),
		1.1, 0.7, Color(0.14, 0.11, 0.14, 0.45), 0.9
	)
	return _finalize_tex(res, res, buf)
