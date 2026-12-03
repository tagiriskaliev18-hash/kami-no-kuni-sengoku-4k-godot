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

const MAX_LIGHT_POOL := 16
const MAX_RING_POOL := 36
const MAX_SLASH_POOL := 24
const MAX_STARBURST_POOL := 16
const MAX_ONO_POOL := 14
const MAX_DECAL_POOL := 48
const MAX_FOOTPRINT_DECALS := 96
const MAX_BLOOD_DECALS := 64
const MAX_SCORCH_DECALS := 24
const MAX_FEAST_WISPS := 30
const MAX_BURN_VFX := 32
const MAX_PARTICLE_POOL := 44
const MAX_BEAM_POOL := 24
const MAX_ORIGAMI_CRANES := 18

enum ParticleKind {
	CLOUD = 0,
	PETAL = 1,
	OFUDA = 2,
	FLAME = 3,
	SPARK = 4,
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

# Persistent entity visuals
var _fissure_nodes: Dictionary = {} # id -> Dictionary { root, vein_mat, light, flames, smoke }
var _sun_nodes: Dictionary = {}     # id -> Dictionary { root, mandala, enso, rays, flash, ground_seal, ground_mat, light }
var _solar_reveal_nodes: Dictionary = {} # id -> Dictionary { root, outer_ring, inner_mandala, outer_mat, inner_mat, rays, ray_mat }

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
var _tex_solar_mandala: ImageTexture
var _tex_spark_stroke: ImageTexture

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
var _mesh_billboard_quad: QuadMesh
var _mesh_sun_sphere: SphereMesh
var _mesh_sun_halo: SphereMesh
var _mesh_feast_orb: SphereMesh
var _mesh_solar_rays: ArrayMesh
var _mesh_crane_body: ArrayMesh
var _mesh_crane_wing_l: ArrayMesh
var _mesh_crane_wing_r: ArrayMesh

var _curve_cloud_scale: CurveTexture
var _curve_petal_scale: CurveTexture
var _curve_flame_scale: CurveTexture
var _curve_spark_scale: CurveTexture

var _grad_fade_soft: GradientTexture1D
var _grad_fade_flame: GradientTexture1D
var _grad_fade_crisp: GradientTexture1D

var _ono_font: SystemFont

var _particle_scale: float = 0.9
var _elapsed_time: float = 0.0
var _sound_event_arg_count: int = -1
var _sacred_capture_burst_times: Dictionary = {} # Vector2i bucket -> last _elapsed_time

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

		_dispatch_event(ev_type, pos, detail, attacker_info)


func _dispatch_event(ev_type: String, pos: Vector3, detail: String = "", attacker_info: Dictionary = {}) -> void:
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
			_spawn_lightning_bolt(pos, 26.0, Color(0.58, 0.94, 1.0), 0.58)
			_spawn_lightning_bolt(pos + Vector3(1.15, 0.0, -0.85), 24.0, Color(1.0, 0.90, 0.44), 0.44)
			_spawn_starburst(pos + Vector3(0.0, 1.35, 0.0), Color(0.75, 0.96, 1.0), 4.6, 0.42, 2.8)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.52, 0.90, 1.0), 0.8, 8.8, 0.72, 2.8, _tex_enso_ring, 2.1)
			_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(1.0, 0.88, 0.38), 0.6, 6.2, 0.52, 2.5, _tex_enso_ring, -2.6, 0.0, true)
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(0.72, 0.95, 1.0), 75, 1.0, 9.2, -9.0, 0.34, Vector3(0.0, 1.0, 0.0), 1.6, ParticleKind.SPARK)
			_spawn_particles(pos + Vector3(0.0, 0.6, 0.0), Color(0.28, 0.32, 0.44), 26, 1.35, 3.4, 1.4, 0.95, Vector3(0.0, 1.0, 0.0), 2.2, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 5.0, 0.0), Color(0.68, 0.92, 1.0), 13.0, 30.0, 0.68)
			_spawn_decal(pos, _tex_scorch, Vector3(8.5, 4.0, 8.5), Color(0.16, 0.14, 0.18, 0.90), 22.0)
			_spawn_ono(pos + Vector3(0.0, 3.6, 0.0), "雷鳴!", Color(0.62, 0.95, 1.0), Color(1.0, 0.90, 0.36), 1.4, 1.15)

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
			_spawn_starburst(pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.44, 0.12), 4.0, 0.45, 2.6)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.36, 0.08), 0.8, 8.0, 0.82, 2.6, _tex_enso_ring, 1.6)
			_spawn_particles(pos + Vector3(0.0, 0.5, 0.0), Color(1.0, 0.48, 0.10), 68, 1.45, 6.2, -3.5, 0.66, Vector3(0.0, 1.0, 0.0), 2.6, ParticleKind.FLAME)
			_spawn_particles(pos + Vector3(0.0, 0.8, 0.0), Color(0.24, 0.18, 0.16), 28, 1.65, 3.2, 1.8, 0.98, Vector3(0.0, 1.0, 0.0), 2.4, ParticleKind.CLOUD)
			_spawn_light(pos + Vector3(0.0, 2.6, 0.0), Color(1.0, 0.38, 0.08), 8.5, 20.0, 1.05)
			_spawn_decal(pos, _tex_lava, Vector3(7.4, 4.0, 7.4), Color(1.0, 0.62, 0.24, 0.94), 9.0)
			_spawn_ono(pos + Vector3(0.0, 3.1, 0.0), "溶岩!", Color(1.0, 0.44, 0.12), Color(1.0, 0.78, 0.22), 1.32, 1.15)

		"hero_terracotta_horde":
			_spawn_ring(pos + Vector3(0.0, 0.16, 0.0), Color(0.92, 0.64, 0.26), 1.0, 10.0, 1.18, 2.2, _tex_enso_ring, 1.1)
			_spawn_particles(pos + Vector3(0.0, 0.5, 0.0), Color(0.82, 0.64, 0.44), 52, 1.65, 4.8, 0.8, 1.12, Vector3(0.0, 1.0, 0.0), 4.6, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.88, 0.56), 26, 1.8, 3.2, 1.4, 0.52, Vector3(0.0, 1.0, 0.0), 3.6, ParticleKind.OFUDA)
			_spawn_particles(pos + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.80, 0.32), 40, 1.1, 5.8, -6.5, 0.28, Vector3(0.0, 1.0, 0.0), 3.5, ParticleKind.SPARK)
			_spawn_light(pos + Vector3(0.0, 3.2, 0.0), Color(1.0, 0.74, 0.30), 6.2, 18.0, 1.1)
			_spawn_decal(pos, _tex_crater, Vector3(10.5, 4.0, 10.5), Color(0.42, 0.30, 0.18, 0.85), 18.0)
			_spawn_ono(pos + Vector3(0.0, 3.3, 0.0), "兵馬!", Color(0.98, 0.74, 0.30), Color(1.0, 0.88, 0.56), 1.32, 1.15)

		"terracotta_eye_ignite":
			_spawn_starburst(pos + Vector3(0.0, 1.75, 0.0), Color(1.0, 0.86, 0.24), 1.4, 0.28, 2.5)
			_spawn_light(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.84, 0.20), 4.5, 7.5, 0.55)
			_spawn_particles(pos + Vector3(0.0, 1.7, 0.0), Color(1.0, 0.88, 0.28), 22, 0.7, 2.6, 0.8, 0.22, Vector3(0.0, 1.0, 0.0), 0.45, ParticleKind.SPARK)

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
			_spawn_arrow_hail(pos, 15)
			_spawn_ring(pos + Vector3(0.0, 0.18, 0.0), Color(0.98, 0.84, 0.42), 1.0, 6.2, 0.92, 2.2, _tex_enso_ring, 1.8)
			_spawn_particles(pos + Vector3(0.0, 0.4, 0.0), Color(0.88, 0.78, 0.64), 28, 1.0, 3.6, 0.4, 0.75, Vector3(0.0, 1.0, 0.0), 3.8, ParticleKind.CLOUD)
			_spawn_particles(pos + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.88, 0.44), 32, 0.65, 4.8, -7.0, 0.24, Vector3(0.0, 1.0, 0.0), 3.6, ParticleKind.SPARK)
			_spawn_ono(pos + Vector3(0.0, 3.2, 0.0), "矢雨!", Color(1.0, 0.88, 0.42), Color(1.0, 0.64, 0.24), 1.24, 1.0)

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

		# ---------------- COMBAT & WORLD EVENTS ----------------
		"iaido_crit":
			_spawn_slash_arc(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.94, 0.56), 1.85, 0.22, 6.8)
			_spawn_starburst(pos + Vector3(0.0, 1.20, 0.0), Color(1.0, 0.95, 0.62), 1.25, 0.20, 2.4)
			_spawn_particles(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.90, 0.44), 14, 0.42, 4.8, -5.8, 0.16, Vector3(0.0, 1.0, 0.0), 0.35, ParticleKind.SPARK)
			spawn_blood_spray(pos + Vector3(0.0, 1.0, 0.0), Vector3(sin(attacker_yaw), 0.55, cos(attacker_yaw)), 1.0)
			spawn_blood_decal(pos, 0.85)
			_spawn_light(pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.88, 0.40), 4.2, 7.5, 0.24)
			_spawn_ono(pos + Vector3(0.0, 2.55, 0.0), "斬!", Color(1.0, 0.96, 0.74), Color(1.0, 0.80, 0.24), 1.05, 0.82)

		"melee_hit":
			var cls_key := attacker_key if not attacker_key.is_empty() else detail
			spawn_class_strike(pos, attacker_yaw, cls_key, false)

		"fire_arrow_fired":
			var fdir := Vector3(sin(attacker_yaw), 0.22, cos(attacker_yaw))
			_spawn_arrow_streak(pos, pos + fdir * 3.0, Color(1.0, 0.56, 0.14), 0.22)
			_spawn_particles(pos, Color(1.0, 0.54, 0.14), 8, 0.38, 3.2, 0.8, 0.20, fdir, 0.20, ParticleKind.FLAME)
			_spawn_particles(pos, Color(1.0, 0.88, 0.34), 8, 0.32, 3.8, -4.5, 0.14, fdir, 0.18, ParticleKind.SPARK)

		"musket_fired":
			var mdir := Vector3(sin(attacker_yaw), 0.08, cos(attacker_yaw))
			var muzzle := pos + mdir * 0.65
			_spawn_starburst(muzzle, Color(1.0, 0.74, 0.22), 0.95, 0.14, 2.6)
			_spawn_particles(muzzle, Color(1.0, 0.68, 0.20), 10, 0.24, 4.8, 0.4, 0.24, mdir, 0.16, ParticleKind.FLAME)
			_spawn_particles(muzzle + mdir * 0.25, Color(0.90, 0.88, 0.86), 12, 0.85, 2.4, 1.30, 0.54, mdir + Vector3(0.0, 0.4, 0.0), 0.28, ParticleKind.CLOUD)
			_spawn_light(muzzle + Vector3(0.0, 0.2, 0.0), Color(1.0, 0.72, 0.26), 4.4, 8.0, 0.16)

		"shuriken_fired":
			var sdir := Vector3(sin(attacker_yaw), 0.12, cos(attacker_yaw))
			_spawn_particles(pos, Color(0.28, 0.96, 0.54), 6, 0.28, 3.4, -3.5, 0.13, sdir, 0.18, ParticleKind.SPARK)

		"parry_clash":
			_spawn_starburst(pos + Vector3(0.0, 1.18, 0.0), Color(1.0, 0.94, 0.68), 0.78, 0.18, 2.2)
			_spawn_particles(pos + Vector3(0.0, 1.15, 0.0), Color(1.0, 0.92, 0.58), 10, 0.34, 4.2, -7.0, 0.15, Vector3(0.0, 1.0, 0.0), 0.24, ParticleKind.SPARK)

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
			if "boulder" in detail or "magma" in detail or "fireball" in detail:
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
				_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(1.0, 0.90, 0.38), 0.35, 3.2, 0.52, 2.2, _tex_enso_ring, 2.0)
				_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.96, 0.82), 10, 0.85, 2.6, 1.2, 0.42, Vector3(0.0, 1.0, 0.0), 0.75, ParticleKind.OFUDA)
			else:
				# Standard & flaming arrow hits: fiery ignition sparks + subtle dust
				_spawn_particles(pos + Vector3(0.0, 0.65, 0.0), Color(1.0, 0.58, 0.18), 14, 0.52, 4.2, -5.2, 0.34, Vector3(0.0, 1.0, 0.0), 0.55, ParticleKind.FLAME)
				_spawn_particles(pos + Vector3(0.0, 0.75, 0.0), Color(1.0, 0.88, 0.44), 12, 0.42, 4.4, -6.5, 0.20, Vector3(0.0, 1.0, 0.0), 0.45, ParticleKind.SPARK)

		"wood_chop", "build_hammer":
			_spawn_particles(pos + Vector3(0.0, 1.0, 0.0), Color(0.88, 0.68, 0.40), 9, 0.45, 2.8, -8.5, 0.20, Vector3(0.0, 1.0, 0.0), 0.30, ParticleKind.SPARK)

		"mine_hit":
			_spawn_particles(pos + Vector3(0.0, 0.9, 0.0), Color(1.0, 0.88, 0.34), 11, 0.44, 3.6, -8.0, 0.20, Vector3(0.0, 1.0, 0.0), 0.30, ParticleKind.SPARK)

		"tree_fell":
			_spawn_particles(pos + Vector3(0.0, 1.2, 0.0), Color(0.56, 0.78, 0.38), 26, 1.25, 3.2, -2.2, 0.34, Vector3(0.0, 1.0, 0.0), 1.5, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 0.5, 0.0), Color(0.84, 0.76, 0.62), 12, 1.05, 2.4, 0.4, 0.74, Vector3(0.0, 1.0, 0.0), 1.4, ParticleKind.CLOUD)

		"building_complete":
			_spawn_ring(pos + Vector3(0.0, 0.22, 0.0), Color(1.0, 0.88, 0.46), 1.2, 7.8, 0.98, 2.2, _tex_enso_ring, 1.2)
			_spawn_particles(pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.84, 0.90), 38, 1.6, 3.6, 1.2, 0.38, Vector3(0.0, 1.0, 0.0), 2.4, ParticleKind.PETAL)
			_spawn_particles(pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.90, 0.48), 28, 1.2, 4.0, 1.4, 0.24, Vector3(0.0, 1.0, 0.0), 2.2, ParticleKind.SPARK)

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
		var outer_mat: StandardMaterial3D = rec["outer_mat"]
		var inner_mat: StandardMaterial3D = rec["inner_mat"]

		outer_ring.scale = Vector3(brad, 1.0, brad)
		outer_ring.rotate_y(delta * 0.28)
		outer_mat.albedo_color = Color(1.0 * 1.75, 0.76 * 1.75, 0.24 * 1.75, 0.42 * fade * pulse)

		var inner_r := brad * 0.56
		inner_mandala.scale = Vector3(inner_r, 1.0, inner_r)
		inner_mandala.rotate_y(-delta * 0.52)
		inner_mat.albedo_color = Color(1.0 * 1.95, 0.90 * 1.95, 0.48 * 1.95, 0.34 * fade * pulse)

	for bid in _solar_reveal_nodes.keys():
		if not active_ids.has(bid):
			var old_rec: Dictionary = _solar_reveal_nodes[bid]
			var old_root: Node3D = old_rec["root"]
			if is_instance_valid(old_root):
				old_root.queue_free()
			_solar_reveal_nodes.erase(bid)


func _create_solar_reveal_visual() -> Dictionary:
	var root := Node3D.new()
	root.name = "SolarRevealBeaconHalo"

	var outer_ring := MeshInstance3D.new()
	outer_ring.mesh = _mesh_ground_quad
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	outer_mat.albedo_texture = _tex_enso_ring
	outer_mat.render_priority = 3
	outer_ring.material_override = outer_mat
	root.add_child(outer_ring)

	var inner_mandala := MeshInstance3D.new()
	inner_mandala.mesh = _mesh_ground_quad
	inner_mandala.position = Vector3(0.0, 0.08, 0.0)
	inner_mandala.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner_mat := StandardMaterial3D.new()
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	inner_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	inner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	inner_mat.albedo_texture = _tex_solar_mandala
	inner_mat.render_priority = 3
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
	# 1. Sync Persistent Lava Fissures (cracked magma vein ribbon + rising Edo flame tongues + flickering light)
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

		var fade := clampf(life / minf(max_life, 1.2), 0.0, 1.0)
		var flicker := 0.85 + 0.15 * sin(pulse_t * 11.5 + float(fid) * 1.7) + 0.08 * cos(pulse_t * 23.0)
		var vein_mat: StandardMaterial3D = rec["vein_mat"]
		vein_mat.albedo_color = Color(2.8 * flicker, 1.25 * flicker, 0.30 * flicker, 0.96 * fade)
		var light: OmniLight3D = rec["light"]
		if light != null:
			light.light_energy = (6.2 * flicker) * fade
		var flames: GPUParticles3D = rec["flames"]
		if flames != null:
			flames.emitting = fade > 0.18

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
		var ground_y: float = terrain_sampler.call(spos.x, spos.z) if terrain_sampler.is_valid() else 0.0
		var height := maxf(spos.y, ground_y + lerpf(16.0, 2.3, t))
		var snode: Node3D = srec["root"]
		snode.position = Vector3(spos.x, height, spos.z)
		var sc := (1.35 + t * 1.45) * (1.85 if detonated else 1.0)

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
		flash.scale = Vector3.ONE * (3.6 * shimmer * (1.4 if detonated else 1.0))

		var gseal: MeshInstance3D = srec["ground_seal"]
		gseal.position = Vector3(0.0, (ground_y + 0.18) - height, 0.0)
		gseal.rotate_y(delta * (1.6 + t * 2.4))
		var g_radius := lerpf(4.5, 9.5, t) * (1.25 if detonated else 1.0)
		gseal.scale = Vector3(g_radius, 1.0, g_radius)
		var gmat: StandardMaterial3D = srec["ground_mat"]
		var g_boost := 1.6 + t * 1.8
		gmat.albedo_color = Color(1.0 * g_boost, 0.86 * g_boost, 0.34 * g_boost, clampf(0.45 + t * 0.50, 0.0, 0.95))

		var slight: OmniLight3D = srec["light"]
		slight.light_energy = (10.0 + t * 6.0) * (1.6 if detonated else 1.0)

	for sid in _sun_nodes.keys():
		if not active_suns.has(sid):
			var old_srec: Dictionary = _sun_nodes[sid]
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

	# 2. Pooled Hand-Brushed Enso / Mandala Rings
	for item in _ring_pool:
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
			mat.albedo_color = Color(col.r * boost, col.g * boost, col.b * boost, alpha)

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
				flick = 0.72 + 0.28 * sin(_elapsed_time * 75.0 + float(item["seed"]))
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
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.albedo_texture = _tex_enso_ring
		mat.render_priority = 4
		mi.material_override = mat
		add_child(mi)
		_ring_pool.append({
			"node": mi, "mat": mat, "life": 0.0, "max_life": 1.0,
			"r0": 1.0, "r1": 4.0, "color": Color.WHITE, "boost": 2.0, "spin": 1.0, "vy": 0.0
		})

	for _i in range(MAX_SLASH_POOL):
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_ground_quad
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
	_ring_cursor = (_ring_cursor + 1) % MAX_RING_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	mi.position = pos
	mi.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
	mi.scale = Vector3(r0, 1.0, r0)
	mi.visible = true
	mat.albedo_texture = tex if tex != null else _tex_enso_ring
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.albedo_color = Color(col.r * boost, col.g * boost, col.b * boost, 0.0)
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
	duration: float = 1.1
) -> void:
	if _ono_cooldowns.has(text):
		return
	_ono_cooldowns[text] = 0.28 if text == "斬!" else 0.42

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


func _spawn_lightning_bolt(ground_pos: Vector3, height: float, col: Color, duration: float) -> void:
	var item: Dictionary = _beam_pool[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % MAX_BEAM_POOL
	var holder: Node3D = item["root"]
	var core_im: ImmediateMesh = item["core_im"]
	var outer_im: ImmediateMesh = item["outer_im"]
	var core_mat: StandardMaterial3D = item["core_mat"]
	var outer_mat: StandardMaterial3D = item["outer_mat"]

	# Build authentic jagged 8-segment sky-to-ground lightning path + 2 crackling side branches
	var segments := 8
	var pts: PackedVector3Array = PackedVector3Array()
	pts.resize(segments + 1)
	pts[0] = Vector3(randf_range(-1.2, 1.2), height, randf_range(-1.2, 1.2))
	pts[segments] = Vector3.ZERO
	for i in range(1, segments):
		var frac := float(i) / float(segments)
		var envelope := sin(frac * PI)
		var jitter := 1.95 * envelope
		pts[i] = Vector3(
			randf_range(-jitter, jitter),
			height * (1.0 - frac),
			randf_range(-jitter, jitter)
		)

	core_im.clear_surfaces()
	core_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var frac := float(i) / float(segments)
		var core_w := lerpf(0.22, 0.13, frac)
		_emit_crossed_segment(core_im, pts[i], pts[i + 1], core_w)

	# 2 jagged side-fork branches off upper-mid joints
	var fork_starts: Array[int] = [2, 4]
	var fork_segs: Array[Vector3] = []
	for idx in fork_starts:
		var origin := pts[idx]
		var fdir := Vector3(randf_range(-1.0, 1.0), -0.85, randf_range(-1.0, 1.0)).normalized()
		var p_mid := origin + fdir * randf_range(2.4, 3.8) + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
		var p_tip := p_mid + fdir * randf_range(1.8, 3.0) + Vector3(randf_range(-0.7, 0.7), -0.4, randf_range(-0.7, 0.7))
		_emit_crossed_segment(core_im, origin, p_mid, 0.09)
		_emit_crossed_segment(core_im, p_mid, p_tip, 0.05)
		fork_segs.append(origin)
		fork_segs.append(p_mid)
		fork_segs.append(p_tip)
	core_im.surface_end()

	outer_im.clear_surfaces()
	outer_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var frac := float(i) / float(segments)
		var outer_w := lerpf(0.62, 0.36, frac)
		_emit_crossed_segment(outer_im, pts[i], pts[i + 1], outer_w)
	for f_idx in range(0, fork_segs.size(), 3):
		_emit_crossed_segment(outer_im, fork_segs[f_idx], fork_segs[f_idx + 1], 0.24)
		_emit_crossed_segment(outer_im, fork_segs[f_idx + 1], fork_segs[f_idx + 2], 0.14)
	outer_im.surface_end()

	holder.position = ground_pos
	holder.rotation = Vector3.ZERO
	holder.scale = Vector3.ONE
	holder.visible = true

	var core_col := col.lerp(Color.WHITE, 0.72)
	core_mat.albedo_color = Color(core_col.r * 5.2, core_col.g * 5.2, core_col.b * 5.2, 1.0)
	outer_mat.albedo_color = Color(col.r * 2.8, col.g * 2.8, col.b * 2.8, 0.78)
	item["life"] = duration
	item["max_life"] = duration
	item["core_color"] = core_col
	item["outer_color"] = col
	item["core_boost"] = 5.2
	item["outer_boost"] = 2.8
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
	size: float = 1.05,
	sweep_speed: float = 7.4
) -> void:
	# Razor-thin, crisp Vagabond steel-glint katana/spear/claw slash arc (never obscures fighters!)
	var item: Dictionary = _slash_pool[_slash_cursor]
	_slash_cursor = (_slash_cursor + 1) % MAX_SLASH_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var clamped_sz := clampf(size, 0.72, 1.85)
	mi.position = pos + fwd * (clamped_sz * 0.28) + Vector3(0.0, 1.06, 0.0)
	mi.rotation = Vector3(
		randf_range(-0.32, 0.32),
		yaw + randf_range(-0.48, 0.48),
		randf_range(-0.32, 0.32)
	)
	var s0 := clamped_sz * 0.42
	mi.scale = Vector3(s0, 1.0, s0)
	mi.visible = true
	mat.albedo_color = Color(col.r * 2.35, col.g * 2.35, col.b * 2.35, 0.88)
	item["life"] = 0.20
	item["max_life"] = 0.20
	item["s0"] = s0
	item["s1"] = clamped_sz
	item["color"] = col
	item["sweep"] = sweep_speed if randf() > 0.5 else -sweep_speed
	if clamped_sz >= 1.35:
		_spawn_particles(mi.position, col, 6, 0.24, 3.6, -7.2, 0.13, fwd + Vector3(0.0, 0.42, 0.0), 0.22, ParticleKind.SPARK)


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


func spawn_construction_complete_burst(pos: Vector3) -> void:
	# Golden completion burst when bamboo scaffolding comes down
	_spawn_ring(pos + Vector3(0.0, 0.24, 0.0), Color(1.0, 0.88, 0.38), 1.4, 8.6, 0.98, 2.5, _tex_enso_ring, 1.6)
	_spawn_particles(pos + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.92, 0.44), 26, 1.25, 4.2, 1.2, 0.26, Vector3(0.0, 1.0, 0.0), 2.4, ParticleKind.SPARK)
	_spawn_particles(pos + Vector3(0.0, 2.0, 0.0), Color(1.0, 0.80, 0.90), 24, 1.65, 3.2, 0.6, 0.36, Vector3(0.0, 1.0, 0.0), 2.6, ParticleKind.PETAL)
	_spawn_light(pos + Vector3(0.0, 3.6, 0.0), Color(1.0, 0.86, 0.42), 5.6, 18.0, 0.85)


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
	# Hokusai white foam ring + crisp water splash droplets at shallow river fords
	var r0 := 0.26 * scale_mul
	var r1 := 1.45 * scale_mul
	_spawn_ring(Vector3(pos.x, pos.y + 0.06, pos.z), Color(0.84, 0.96, 1.0), r0, r1, 0.48, 1.35, _tex_enso_ring, 0.9, 0.0)
	_spawn_particles(
		Vector3(pos.x, pos.y + 0.14, pos.z),
		Color(0.88, 0.96, 1.0),
		maxi(6, int(round(9.0 * scale_mul))),
		0.42, 3.1 * scale_mul, -9.8, 0.18 * scale_mul,
		Vector3(0.0, 1.0, 0.0), 0.22 * scale_mul, ParticleKind.SPARK
	)


func spawn_blood_spray(pos: Vector3, dir: Vector3 = Vector3.UP, intensity: float = 1.0) -> void:
	# Subtle, refined Vagabond crimson ink droplets (4-6 fine drops, never obscures fighters!)
	var spray_dir := dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	var arc_dir := (spray_dir + Vector3(0.0, 0.55, 0.0)).normalized()
	var cnt := clampi(int(round(5.0 * intensity)), 4, 8)
	_spawn_particles(
		pos,
		Color(0.58, 0.05, 0.07),
		cnt, 0.36, 3.2 * clampf(intensity, 0.75, 1.3), -12.5,
		0.062 * clampf(intensity, 0.80, 1.20),
		arc_dir, 0.18, ParticleKind.SPARK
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
	# Razor-crisp, restrained Vagabond class-specific combat VFX (~55% cleaner so fighters stay 100% visible!)
	var k := class_key.to_lower()
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var hit_p := pos + Vector3(0.0, 1.04, 0.0)

	if k in ["samurai", "tokugawa_hatamoto", "daimyo", "hero_shiro", "quest_samurai", "kansai_dragon"]:
		var col := Color(1.0, 0.90, 0.48) if (k == "daimyo" or k == "tokugawa_hatamoto" or k == "hero_shiro") else Color(1.0, 0.96, 0.78)
		spawn_melee_slash(pos, yaw, col, 1.32 if is_heavy else 1.04, 7.6)
		_spawn_particles(hit_p, Color(1.0, 0.92, 0.58), 7, 0.24, 3.8, -7.2, 0.13, fwd + Vector3(0.0, 0.35, 0.0), 0.20, ParticleKind.SPARK)
		if is_heavy:
			spawn_blood_spray(hit_p, fwd, 0.75)
	elif k in ["ashigaru", "spearman", "terracotta_warrior"]:
		# Crisp silver-white directional spear wind-thrust glint + fine steel sparks
		var spear_src := hit_p - fwd * 0.25
		var spear_dst := hit_p + fwd * (1.15 if is_heavy else 0.95)
		_spawn_arrow_streak(spear_src, spear_dst, Color(0.92, 0.96, 1.0), 0.16)
		_spawn_particles(hit_p + fwd * 0.35, Color(0.94, 0.97, 1.0), 6, 0.22, 4.0, -6.5, 0.12, fwd + Vector3(0.0, 0.22, 0.0), 0.16, ParticleKind.SPARK)
	elif k in ["cavalry", "takeda_akazonae", "shumon_rider"]:
		# Crisp ember lance ring + sparks (never obscuring riders!)
		_spawn_ring(pos + Vector3(0.0, 0.16, 0.0), Color(1.0, 0.48, 0.18), 0.30, 1.75 if is_heavy else 1.35, 0.28, 2.0, _tex_enso_ring, 2.4)
		_spawn_particles(hit_p, Color(1.0, 0.46, 0.18), 8, 0.28, 4.2, -5.5, 0.15, fwd + Vector3(0.0, 0.35, 0.0), 0.28, ParticleKind.SPARK)
	elif k in ["shinobi", "iga_jonin"]:
		# Sharp emerald kunai glint + compact wisp
		_spawn_starburst(hit_p, Color(0.32, 0.98, 0.56), 0.68, 0.16, 2.2)
		_spawn_particles(hit_p, Color(0.22, 0.94, 0.44), 7, 0.30, 3.6, -4.8, 0.13, fwd + Vector3(0.0, 0.25, 0.0), 0.22, ParticleKind.SPARK)
	elif k in ["sohei", "uesugi_yamabushi", "hero_dzumamoto"]:
		# Crisp golden Ofuda ring + luminous talisman glint
		_spawn_ring(pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.90, 0.40), 0.32, 1.85 if is_heavy else 1.45, 0.34, 2.1, _tex_enso_ring, 2.2)
		_spawn_particles(hit_p, Color(1.0, 0.96, 0.82), 6, 0.55, 2.2, 1.0, 0.28, Vector3(0.0, 1.0, 0.0), 0.48, ParticleKind.OFUDA)
	elif k.begins_with("demon_") or k == "hero_onijutsu" or k == "dragon_claw":
		# Razor-sharp cursed crimson-violet claw arc + subtle ember sparks
		var d_col := Color(0.86, 0.24, 1.0) if (k == "demon_akuryo" or k == "demon_jorogumo") else Color(1.0, 0.24, 0.18)
		spawn_melee_slash(pos, yaw, d_col, 1.55 if is_heavy else 1.28, 7.2)
		_spawn_particles(hit_p, Color(1.0, 0.34, 0.16), 8, 0.34, 3.6, 0.8, 0.18, Vector3(0.0, 1.0, 0.0), 0.28, ParticleKind.SPARK)
		spawn_blood_spray(hit_p, fwd, 0.85 if is_heavy else 0.65)
	elif k == "villager":
		# Subtle wood/earth thud spark (no giant steel flash on villagers!)
		_spawn_particles(hit_p, Color(0.88, 0.78, 0.56), 5, 0.22, 2.4, -7.5, 0.10, Vector3(0.0, 1.0, 0.0), 0.16, ParticleKind.SPARK)
	else:
		# Crisp steel spark clash
		_spawn_particles(hit_p, Color(1.0, 0.88, 0.54), 6, 0.24, 3.2, -7.5, 0.12, Vector3(0.0, 1.0, 0.0), 0.18, ParticleKind.SPARK)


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


func _spawn_arrow_hail(center: Vector3, count: int) -> void:
	var n := mini(count, 12)
	for _i in range(n):
		var ox := randf_range(-4.2, 4.2)
		var oz := randf_range(-4.2, 4.2)
		var dst := center + Vector3(ox, 0.15, oz)
		var src := dst + Vector3(randf_range(-2.2, 2.2), randf_range(10.5, 13.5), randf_range(-2.2, 2.2))
		_spawn_arrow_streak(src, dst, Color(1.0, 0.86, 0.40), randf_range(0.32, 0.48))


# =============================================================================
# Persistent Hero Visual Builders (Lava Fissure & Descending Solar Sun)
# =============================================================================

func _create_fissure_visual(start_p: Vector3, end_p: Vector3, width: float, terrain_sampler: Callable) -> Dictionary:
	var root := Node3D.new()
	var mid := (start_p + end_p) * 0.5
	var mid_y: float = terrain_sampler.call(mid.x, mid.z) if terrain_sampler.is_valid() else 0.1
	root.position = Vector3(mid.x, mid_y, mid.z)

	var diff_xz := Vector2(end_p.x - start_p.x, end_p.z - start_p.z)
	var length := maxf(2.4, diff_xz.length())
	var dir_xz := diff_xz.normalized() if diff_xz.length_squared() > 0.001 else Vector2(0.0, 1.0)
	var perp_xz := Vector2(-dir_xz.y, dir_xz.x)

	# 1. Terrain-conforming jagged cracked magma vein ribbon + dark obsidian crust lips
	var segs := 10
	var st_vein := SurfaceTool.new()
	st_vein.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_crust := SurfaceTool.new()
	st_crust.begin(Mesh.PRIMITIVE_TRIANGLES)

	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_ol := Vector3.ZERO
	var prev_or := Vector3.ZERO
	var half_w := maxf(0.55, width * 0.38)
	var crust_w := half_w * 1.65

	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var env := pow(sin(t * PI), 0.45)
		var jag := sin(t * 17.0 + 0.6) * 0.34 * env
		var world_x := lerpf(start_p.x, end_p.x, t) + perp_xz.x * jag
		var world_z := lerpf(start_p.z, end_p.z, t) + perp_xz.y * jag
		var wy: float = terrain_sampler.call(world_x, world_z) if terrain_sampler.is_valid() else mid_y
		var local_c := Vector3(world_x - mid.x, (wy - mid_y) + 0.09, world_z - mid.z)
		var side_v := Vector3(perp_xz.x, 0.0, perp_xz.y)

		var w_v := half_w * (0.28 + 0.72 * env)
		var w_c := crust_w * (0.35 + 0.65 * env)
		var cur_l := local_c - side_v * w_v
		var cur_r := local_c + side_v * w_v
		var cur_ol := local_c - side_v * w_c + Vector3(0.0, -0.02, 0.0)
		var cur_or := local_c + side_v * w_c + Vector3(0.0, -0.02, 0.0)

		if i > 0:
			var u0 := float(i - 1) / float(segs)
			var u1 := t
			st_vein.set_uv(Vector2(0.0, u0)); st_vein.add_vertex(prev_l)
			st_vein.set_uv(Vector2(1.0, u0)); st_vein.add_vertex(prev_r)
			st_vein.set_uv(Vector2(1.0, u1)); st_vein.add_vertex(cur_r)
			st_vein.set_uv(Vector2(0.0, u0)); st_vein.add_vertex(prev_l)
			st_vein.set_uv(Vector2(1.0, u1)); st_vein.add_vertex(cur_r)
			st_vein.set_uv(Vector2(0.0, u1)); st_vein.add_vertex(cur_l)

			# Left & right jagged obsidian lips framing the molten crack
			st_crust.add_vertex(prev_ol); st_crust.add_vertex(prev_l); st_crust.add_vertex(cur_l)
			st_crust.add_vertex(prev_ol); st_crust.add_vertex(cur_l); st_crust.add_vertex(cur_ol)
			st_crust.add_vertex(prev_r); st_crust.add_vertex(prev_or); st_crust.add_vertex(cur_or)
			st_crust.add_vertex(prev_r); st_crust.add_vertex(cur_or); st_crust.add_vertex(cur_r)

		prev_l = cur_l
		prev_r = cur_r
		prev_ol = cur_ol
		prev_or = cur_or

	var vein_mi := MeshInstance3D.new()
	vein_mi.mesh = st_vein.commit()
	vein_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var vein_mat := StandardMaterial3D.new()
	vein_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vein_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vein_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	vein_mat.albedo_texture = _tex_lava
	vein_mat.albedo_color = Color(2.8, 1.25, 0.30, 0.96)
	vein_mat.render_priority = 3
	vein_mi.material_override = vein_mat
	root.add_child(vein_mi)

	var crust_mi := MeshInstance3D.new()
	crust_mi.mesh = st_crust.commit()
	crust_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crust_mat := StandardMaterial3D.new()
	crust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crust_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	crust_mat.albedo_color = Color(0.11, 0.07, 0.08, 1.0)
	crust_mat.render_priority = 2
	crust_mi.material_override = crust_mat
	root.add_child(crust_mi)

	# Aligned container for decal + rising flame tongues
	var aligned := Node3D.new()
	aligned.rotation.y = -atan2(diff_xz.y, diff_xz.x) + PI * 0.5
	root.add_child(aligned)

	var dec := Decal.new()
	dec.cull_mask = 4
	dec.size = Vector3(maxf(2.6, width * 1.55), 4.0, length + 2.2)
	dec.texture_albedo = _tex_lava
	dec.modulate = Color(1.0, 0.56, 0.16, 0.92)
	aligned.add_child(dec)

	# 2. Rising Edo Flame Tongues along fissure
	var flames := GPUParticles3D.new()
	flames.amount = maxi(14, int(round(46.0 * _particle_scale)))
	flames.lifetime = 1.15
	flames.emitting = true
	flames.visibility_aabb = AABB(Vector3(-width, -2.0, -length * 0.7), Vector3(width * 2.0, 10.0, length * 1.4))
	var fpm := ParticleProcessMaterial.new()
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fpm.emission_box_extents = Vector3(width * 0.28, 0.15, length * 0.46)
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

	# 3. Flickering Magma Light
	var light := OmniLight3D.new()
	light.name = "MagmaLight"
	light.position = Vector3(0.0, 1.8, 0.0)
	light.light_color = Color(1.0, 0.40, 0.08)
	light.light_energy = 6.2
	light.omni_range = 14.0
	light.shadow_enabled = false
	root.add_child(light)

	return {
		"root": root,
		"vein_mat": vein_mat,
		"light": light,
		"flames": flames,
	}


func _create_solar_sun_visual() -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)

	# 1. Blazing golden sun core
	var core := MeshInstance3D.new()
	core.mesh = _mesh_sun_sphere
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(3.6, 2.9, 1.2, 1.0)
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(core)

	# 2. Translucent additive outer solar halo
	var halo := MeshInstance3D.new()
	halo.mesh = _mesh_sun_halo
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_mat.albedo_color = Color(2.4, 1.45, 0.25, 0.42)
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(halo)

	# 3. Rotating sacred solar mandala ring
	var mandala := MeshInstance3D.new()
	mandala.mesh = _mesh_ground_quad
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

	# 4. Counter-rotating golden Enso aura ring
	var enso := MeshInstance3D.new()
	enso.mesh = _mesh_ground_quad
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

	# 6. Billboard comic corona starburst flare
	var flash := MeshInstance3D.new()
	flash.mesh = _mesh_billboard_quad
	flash.scale = Vector3.ONE * 3.6
	var fl_mat := StandardMaterial3D.new()
	fl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fl_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fl_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fl_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fl_mat.billboard_keep_scale = true
	fl_mat.albedo_texture = _tex_starburst
	fl_mat.albedo_color = Color(2.2, 1.65, 0.36, 0.62)
	flash.material_override = fl_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(flash)

	# 7. Ground targeting solar mandala seal directly beneath descending sun
	var ground_seal := MeshInstance3D.new()
	ground_seal.mesh = _mesh_ground_quad
	var g_mat := StandardMaterial3D.new()
	g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	g_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	g_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	g_mat.albedo_texture = _tex_solar_mandala
	g_mat.albedo_color = Color(2.2, 1.8, 0.6, 0.65)
	g_mat.render_priority = 5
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
	_mesh_ground_quad = PlaneMesh.new()
	_mesh_ground_quad.size = Vector2(2.0, 2.0)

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

	# Smooth particle scale curves (never pop in or out!)
	_curve_cloud_scale = _make_curve_tex([Vector2(0.0, 0.42), Vector2(0.28, 1.05), Vector2(0.75, 1.28), Vector2(1.0, 0.72)])
	_curve_petal_scale = _make_curve_tex([Vector2(0.0, 0.35), Vector2(0.18, 1.0), Vector2(0.80, 0.92), Vector2(1.0, 0.20)])
	_curve_flame_scale = _make_curve_tex([Vector2(0.0, 0.45), Vector2(0.22, 1.15), Vector2(0.68, 0.85), Vector2(1.0, 0.12)])
	_curve_spark_scale = _make_curve_tex([Vector2(0.0, 0.65), Vector2(0.15, 1.05), Vector2(0.65, 0.68), Vector2(1.0, 0.05)])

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
	_tex_solar_mandala = _make_solar_mandala_tex(128)
	_tex_spark_stroke = _make_spark_stroke_tex(64)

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
