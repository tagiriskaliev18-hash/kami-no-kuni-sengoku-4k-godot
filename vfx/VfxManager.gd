extends Node3D
class_name VfxManager

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Pooled GPU VFX & 3D Decal Engine
# Driven by SimBridge.GetEvents() + persistent lava_fissures & solar_suns.
# Object-pooled OmniLight3D flashes, expanding rings, 3D Decals (FIFO max 48),
# GPUParticles3D bursts, jagged lightning bolts, arrow hail & soul tethers.
# =============================================================================

const MAX_LIGHT_POOL := 16
const MAX_RING_POOL := 32
const MAX_DECAL_POOL := 48
const MAX_PARTICLE_POOL := 24
const MAX_BEAM_POOL := 16

var _light_pool: Array[Dictionary] = []
var _light_cursor: int = 0

var _ring_pool: Array[Dictionary] = []
var _ring_cursor: int = 0

var _decal_pool: Array[Dictionary] = []
var _decal_cursor: int = 0

var _particle_pool: Array[Dictionary] = []
var _particle_cursor: int = 0

var _beam_pool: Array[Dictionary] = []
var _beam_cursor: int = 0

# Persistent entity visuals
var _fissure_nodes: Dictionary = {} # id -> Node3D
var _sun_nodes: Dictionary = {}     # id -> Node3D

# Cached procedural textures & meshes
var _tex_crater: Texture2D
var _tex_scorch: Texture2D
var _tex_lava: Texture2D
var _tex_venom: Texture2D
var _tex_blood: Texture2D
var _tex_sakura_ring: Texture2D

var _mesh_ring: TorusMesh
var _mesh_slash: BoxMesh
var _mesh_particle_quad: QuadMesh
var _mesh_sun_sphere: SphereMesh
var _mesh_arrow_streak: BoxMesh
var _mesh_unit_beam: CylinderMesh

var _particle_scale: float = 0.9


func _ready() -> void:
	_build_procedural_textures()
	_build_shared_meshes()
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
# Public Simulation Event & Persistent Entity Hooks
# =============================================================================

func process_events(events: Array, sound_mgr: Node = null) -> void:
	for ev in events:
		if not (ev is Dictionary):
			continue
		var ev_type: String = str(ev.get("type", ""))
		var pos: Vector3 = ev.get("pos", Vector3.ZERO)

		if sound_mgr != null and sound_mgr.has_method("play_sim_event"):
			sound_mgr.play_sim_event(ev_type)

		_dispatch_event(ev_type, pos)


func _dispatch_event(ev_type: String, pos: Vector3) -> void:
	match ev_type:
		# ---------------- CELESTIAL BRUSH POWERS ----------------
		"brush_bloom":
			_spawn_ring(pos + Vector3(0, 0.18, 0), Color(1.0, 0.52, 0.74), 1.5, 13.5, 1.35, 3.0)
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(1.0, 0.88, 0.52), 0.8, 10.5, 1.0, 2.2)
			_spawn_particles(pos + Vector3(0, 1.5, 0), Color(1.0, 0.68, 0.84), 180, 2.6, 5.2, 1.6, 0.22, Vector3(0, 1.2, 0), 5.0)
			_spawn_light(pos + Vector3(0, 4.0, 0), Color(1.0, 0.78, 0.62), 6.5, 22.0, 1.35)
			_spawn_decal(pos, _tex_sakura_ring, Vector3(18.0, 4.0, 18.0), Color(1.0, 0.72, 0.85, 0.78), 10.0)

		"brush_thunder":
			_spawn_lightning_bolt(pos, 26.0, Color(0.75, 0.94, 1.0), 0.55)
			_spawn_lightning_bolt(pos + Vector3(1.1, 0, -0.8), 24.0, Color(1.0, 0.90, 0.45), 0.42)
			_spawn_ring(pos + Vector3(0, 0.2, 0), Color(0.55, 0.88, 1.0), 0.8, 8.2, 0.65, 4.2)
			_spawn_particles(pos + Vector3(0, 0.8, 0), Color(0.72, 0.92, 1.0), 85, 1.2, 9.5, -9.0, 0.16, Vector3(0, 4.5, 0), 1.8)
			_spawn_light(pos + Vector3(0, 5.0, 0), Color(0.68, 0.88, 1.0), 12.0, 28.0, 0.65)
			_spawn_decal(pos, _tex_scorch, Vector3(8.5, 4.0, 8.5), Color(0.15, 0.12, 0.14, 0.90), 22.0)

		"brush_gale":
			_spawn_ring(pos + Vector3(0, 0.35, 0), Color(0.28, 0.88, 0.78), 1.2, 12.5, 1.25, 2.8)
			_spawn_ring(pos + Vector3(0, 1.8, 0), Color(0.72, 1.0, 0.92), 2.5, 9.0, 1.05, 2.2)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(0.35, 0.92, 0.82), 110, 1.9, 6.8, 2.8, 0.20, Vector3(0, 3.8, 0), 4.2)
			_spawn_light(pos + Vector3(0, 3.5, 0), Color(0.32, 0.95, 0.84), 5.0, 20.0, 1.1)

		# ---------------- ALTAR HERO SKILLS ----------------
		"hero_lava_fissure":
			_spawn_ring(pos + Vector3(0, 0.2, 0), Color(1.0, 0.36, 0.08), 0.8, 7.5, 0.75, 4.2)
			_spawn_particles(pos + Vector3(0, 0.4, 0), Color(1.0, 0.45, 0.10), 75, 1.5, 6.5, -5.0, 0.20, Vector3(0, 4.0, 0), 2.5)
			_spawn_light(pos + Vector3(0, 2.5, 0), Color(1.0, 0.38, 0.08), 8.0, 18.0, 1.0)
			_spawn_decal(pos, _tex_lava, Vector3(7.0, 4.0, 7.0), Color(1.0, 0.55, 0.20, 0.92), 8.0)

		"hero_terracotta_horde":
			_spawn_ring(pos + Vector3(0, 0.18, 0), Color(0.86, 0.58, 0.24), 1.0, 9.5, 1.1, 2.8)
			_spawn_particles(pos + Vector3(0, 0.5, 0), Color(0.72, 0.50, 0.28), 80, 1.6, 5.2, -9.8, 0.24, Vector3(0, 3.5, 0), 4.5)
			_spawn_decal(pos, _tex_crater, Vector3(10.0, 4.0, 10.0), Color(0.32, 0.22, 0.14, 0.82), 18.0)

		"terracotta_eye_ignite":
			_spawn_light(pos + Vector3(0, 1.8, 0), Color(1.0, 0.84, 0.20), 4.5, 7.5, 0.55)
			_spawn_particles(pos + Vector3(0, 1.7, 0), Color(1.0, 0.88, 0.24), 22, 0.7, 2.4, 0.8, 0.11, Vector3(0, 1.2, 0), 0.4)

		"hero_devour_grab", "hero_devour":
			_spawn_ring(pos + Vector3(0, 0.35, 0), Color(0.85, 0.08, 0.14), 0.5, 5.2, 0.65, 3.8)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(0.88, 0.10, 0.16), 55, 1.0, 5.2, -7.5, 0.18, Vector3(0, 2.5, 0), 1.0)
			_spawn_light(pos + Vector3(0, 2.0, 0), Color(0.95, 0.12, 0.16), 6.0, 12.0, 0.55)
			_spawn_decal(pos, _tex_blood, Vector3(4.5, 3.0, 4.5), Color(0.65, 0.06, 0.08, 0.85), 16.0)

		"hero_demon_legion":
			_spawn_ring(pos + Vector3(0, 0.22, 0), Color(0.95, 0.12, 0.18), 1.5, 14.0, 1.3, 4.5)
			_spawn_beam(pos + Vector3(0, 0.2, 0), pos + Vector3(0, 18.0, 0), Color(0.92, 0.12, 0.16), 1.15, 1.2)
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(1.0, 0.24, 0.12), 110, 2.0, 6.2, 2.4, 0.22, Vector3(0, 5.0, 0), 5.0)
			_spawn_light(pos + Vector3(0, 4.5, 0), Color(1.0, 0.18, 0.14), 9.0, 24.0, 1.3)

		"hero_solar_orbs":
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(1.0, 0.86, 0.32), 1.0, 14.5, 1.2, 3.2)
			_spawn_particles(pos + Vector3(0, 1.4, 0), Color(1.0, 0.90, 0.42), 70, 1.8, 3.8, 1.6, 0.18, Vector3(0, 2.2, 0), 5.0)
			_spawn_light(pos + Vector3(0, 3.0, 0), Color(1.0, 0.86, 0.36), 6.0, 18.0, 1.0)

		"hero_solar_aegis":
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(1.0, 0.92, 0.48), 1.5, 11.8, 1.45, 4.0)
			_spawn_ring(pos + Vector3(0, 1.4, 0), Color(1.0, 0.78, 0.22), 1.2, 11.5, 1.45, 2.6)
			_spawn_light(pos + Vector3(0, 4.0, 0), Color(1.0, 0.90, 0.42), 8.5, 22.0, 1.5)

		"hero_eclipse_curse":
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(0.42, 0.16, 0.68), 1.0, 10.2, 1.15, 3.5)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(0.45, 0.18, 0.72), 65, 1.8, 3.6, 0.6, 0.24, Vector3(0, 1.4, 0), 4.2)
			_spawn_light(pos + Vector3(0, 3.0, 0), Color(0.55, 0.22, 0.85), 5.5, 16.0, 1.0)

		"hero_solar_zenith_start":
			_spawn_ring(pos + Vector3(0, 0.3, 0), Color(1.0, 0.84, 0.25), 1.0, 15.0, 1.6, 4.5)
			_spawn_light(pos + Vector3(0, 9.0, 0), Color(1.0, 0.88, 0.38), 11.0, 32.0, 1.8)

		"hero_solar_zenith_strike":
			_spawn_beam(pos + Vector3(0, 26.0, 0), pos + Vector3(0, 0.2, 0), Color(1.0, 0.92, 0.48), 1.65, 0.95)
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(1.0, 0.86, 0.32), 1.5, 16.5, 1.15, 5.2)
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(1.0, 0.78, 0.22), 120, 1.7, 9.5, -3.5, 0.24, Vector3(0, 5.5, 0), 3.0)
			_spawn_light(pos + Vector3(0, 6.0, 0), Color(1.0, 0.90, 0.45), 14.0, 34.0, 1.0)
			_spawn_decal(pos, _tex_scorch, Vector3(11.0, 4.0, 11.0), Color(0.25, 0.16, 0.08, 0.88), 20.0)

		"hero_dragon_flight":
			_spawn_ring(pos + Vector3(0, 0.4, 0), Color(1.0, 0.62, 0.20), 0.8, 6.5, 0.9, 3.2)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(1.0, 0.72, 0.26), 45, 1.2, 5.0, 1.2, 0.18, Vector3(0, 2.5, 0), 1.4)

		"hero_dragon_fireball":
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(1.0, 0.42, 0.10), 0.6, 5.2, 0.65, 4.2)
			_spawn_particles(pos + Vector3(0, 0.8, 0), Color(1.0, 0.48, 0.12), 60, 1.1, 6.4, -4.0, 0.24, Vector3(0, 3.2, 0), 1.6)
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(0.18, 0.15, 0.16), 28, 1.6, 2.6, 1.8, 0.36, Vector3(0, 2.4, 0), 1.2)
			_spawn_light(pos + Vector3(0, 2.2, 0), Color(1.0, 0.45, 0.12), 7.5, 15.0, 0.6)
			_spawn_decal(pos, _tex_scorch, Vector3(5.6, 3.5, 5.6), Color(0.14, 0.10, 0.08, 0.85), 18.0)

		"hero_arrow_hail":
			_spawn_arrow_hail(pos, 15)
			_spawn_ring(pos + Vector3(0, 0.2, 0), Color(0.95, 0.82, 0.42), 1.0, 5.5, 0.9, 2.6)

		"hero_dragon_split", "hero_dragon_reunite":
			_spawn_ring(pos + Vector3(0, 0.5, 0), Color(1.0, 0.82, 0.28), 0.8, 9.5, 1.0, 4.2)
			_spawn_particles(pos + Vector3(0, 2.0, 0), Color(1.0, 0.78, 0.28), 75, 1.4, 6.8, 0.4, 0.20, Vector3(0, 2.4, 0), 2.0)
			_spawn_light(pos + Vector3(0, 3.5, 0), Color(1.0, 0.78, 0.28), 9.0, 20.0, 0.85)

		# ---------------- 4 DEMONS ----------------
		"demon_possess_start", "demon_possess", "demon_possess_emerge":
			_spawn_beam(pos + Vector3(0, 4.5, 0), pos + Vector3(0, 0.8, 0), Color(0.68, 0.16, 0.86), 0.38, 0.75)
			_spawn_ring(pos + Vector3(0, 0.3, 0), Color(0.74, 0.14, 0.82), 0.5, 4.4, 0.75, 3.4)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(0.45, 0.08, 0.58), 42, 1.2, 3.8, 1.4, 0.22, Vector3(0, 2.0, 0), 1.0)
			_spawn_light(pos + Vector3(0, 2.0, 0), Color(0.75, 0.18, 0.88), 5.5, 11.0, 0.65)

		"demon_jorogumo_morph", "demon_jorogumo_impale", "demon_jorogumo_eat", "demon_poison_tick":
			var is_morph := ev_type == "demon_jorogumo_morph"
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(0.22, 0.86, 0.34), 0.4, 5.2 if is_morph else 2.8, 0.7, 3.0)
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(0.20, 0.85, 0.32), 45 if is_morph else 18, 1.1, 3.6, -3.5, 0.18, Vector3(0, 1.6, 0), 1.2)
			if ev_type != "demon_poison_tick":
				_spawn_decal(pos, _tex_venom, Vector3(4.5, 3.0, 4.5), Color(0.18, 0.78, 0.28, 0.78), 14.0)

		"demon_ondeko_dance", "demon_ondeko_spin":
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(0.98, 0.24, 0.22), 0.7, 6.8, 0.9, 3.4)
			_spawn_ring(pos + Vector3(0, 0.4, 0), Color(1.0, 0.78, 0.28), 0.5, 5.4, 0.75, 2.4)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(1.0, 0.55, 0.30), 34, 1.2, 3.8, 1.5, 0.15, Vector3(0, 2.0, 0), 1.8)

		"demon_suuiba_leap", "demon_suuiba_blood_nova":
			_spawn_ring(pos + Vector3(0, 0.28, 0), Color(0.92, 0.08, 0.14), 0.6, 5.8, 0.62, 4.2)
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(0.86, 0.06, 0.12), 55, 0.95, 6.2, -8.0, 0.18, Vector3(0, 2.4, 0), 1.4)
			_spawn_light(pos + Vector3(0, 2.0, 0), Color(0.95, 0.10, 0.14), 6.0, 12.0, 0.5)
			_spawn_decal(pos, _tex_blood, Vector3(5.2, 3.0, 5.2), Color(0.68, 0.05, 0.08, 0.85), 16.0)

		# ---------------- COMBAT & WORLD EVENTS ----------------
		"iaido_crit":
			_spawn_slash_arc(pos + Vector3(0, 1.15, 0), Color(1.0, 0.88, 0.32), 2.8, 0.38)
			_spawn_slash_arc(pos + Vector3(0, 1.18, 0), Color(0.06, 0.04, 0.10), 2.4, 0.42)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(1.0, 0.86, 0.34), 26, 0.65, 5.5, -5.0, 0.14, Vector3(0, 1.8, 0), 0.5)
			_spawn_light(pos + Vector3(0, 1.5, 0), Color(1.0, 0.85, 0.35), 4.5, 8.0, 0.3)

		"melee_hit", "parry_clash":
			_spawn_particles(pos + Vector3(0, 1.1, 0), Color(1.0, 0.86, 0.52), 10, 0.38, 3.6, -7.5, 0.09, Vector3(0, 1.4, 0), 0.25)

		"charge_impact", "yokai_oni_slam":
			_spawn_ring(pos + Vector3(0, 0.2, 0), Color(1.0, 0.48, 0.14), 0.5, 4.8, 0.55, 3.4)
			_spawn_particles(pos + Vector3(0, 0.6, 0), Color(1.0, 0.52, 0.18), 32, 0.8, 5.4, -8.5, 0.18, Vector3(0, 2.2, 0), 0.9)
			_spawn_decal(pos, _tex_crater, Vector3(4.2, 3.0, 4.2), Color(0.24, 0.18, 0.14, 0.78), 16.0)

		"ozutsu_fired":
			_spawn_particles(pos + Vector3(0, 1.1, 0), Color(0.95, 0.62, 0.22), 28, 0.75, 4.8, 0.8, 0.26, Vector3(0, 1.6, 0), 0.6)
			_spawn_light(pos + Vector3(0, 1.6, 0), Color(1.0, 0.58, 0.18), 6.5, 12.0, 0.35)

		"projectile_hit":
			_spawn_ring(pos + Vector3(0, 0.2, 0), Color(1.0, 0.55, 0.18), 0.35, 3.6, 0.48, 3.0)
			_spawn_particles(pos + Vector3(0, 0.5, 0), Color(0.95, 0.46, 0.14), 24, 0.8, 4.6, -7.0, 0.20, Vector3(0, 2.2, 0), 0.7)
			_spawn_decal(pos, _tex_crater, Vector3(3.8, 3.0, 3.8), Color(0.18, 0.15, 0.14, 0.80), 18.0)

		"wood_chop", "build_hammer":
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(0.84, 0.66, 0.40), 8, 0.45, 2.8, -8.5, 0.10, Vector3(0, 1.5, 0), 0.3)

		"mine_hit":
			_spawn_particles(pos + Vector3(0, 0.9, 0), Color(1.0, 0.86, 0.32), 10, 0.42, 3.4, -8.0, 0.09, Vector3(0, 1.6, 0), 0.3)

		"tree_fell":
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(0.55, 0.72, 0.36), 24, 1.1, 3.2, -3.5, 0.18, Vector3(0, 1.2, 0), 1.4)

		"building_complete":
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(1.0, 0.88, 0.46), 1.2, 7.5, 0.95, 2.8)
			_spawn_particles(pos + Vector3(0, 1.5, 0), Color(1.0, 0.90, 0.55), 42, 1.4, 3.8, 1.2, 0.16, Vector3(0, 2.5, 0), 2.2)

		"building_destroyed":
			_spawn_ring(pos + Vector3(0, 0.3, 0), Color(1.0, 0.38, 0.10), 1.0, 9.5, 1.1, 4.0)
			_spawn_particles(pos + Vector3(0, 1.2, 0), Color(1.0, 0.42, 0.12), 75, 1.6, 6.2, -3.2, 0.30, Vector3(0, 4.5, 0), 2.6)
			_spawn_particles(pos + Vector3(0, 2.0, 0), Color(0.14, 0.12, 0.15), 55, 2.4, 3.4, 2.2, 0.52, Vector3(0, 3.5, 0), 2.4)
			_spawn_light(pos + Vector3(0, 4.0, 0), Color(1.0, 0.42, 0.10), 10.0, 24.0, 1.2)
			_spawn_decal(pos, _tex_crater, Vector3(8.5, 4.0, 8.5), Color(0.14, 0.11, 0.10, 0.90), 28.0)

		"age_up", "hero_summoned", "hero_level_up":
			_spawn_beam(pos + Vector3(0, 0.2, 0), pos + Vector3(0, 22.0, 0), Color(1.0, 0.86, 0.38), 1.4, 1.4)
			_spawn_ring(pos + Vector3(0, 0.25, 0), Color(1.0, 0.84, 0.32), 1.0, 11.5, 1.35, 3.8)
			_spawn_particles(pos + Vector3(0, 1.6, 0), Color(1.0, 0.78, 0.88), 90, 2.2, 4.6, 1.8, 0.18, Vector3(0, 3.6, 0), 3.2)
			_spawn_light(pos + Vector3(0, 5.0, 0), Color(1.0, 0.86, 0.42), 9.0, 24.0, 1.4)

		"unit_died":
			_spawn_particles(pos + Vector3(0, 0.9, 0), Color(0.08, 0.05, 0.14), 22, 1.05, 2.6, 1.2, 0.20, Vector3(0, 1.6, 0), 0.55)

		"smoke_dash", "shinobi_stealth":
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(0.24, 0.22, 0.34), 28, 0.9, 2.8, 1.0, 0.26, Vector3(0, 1.2, 0), 0.7)

		"heal_pulse", "amaterasu_blessing", "sunmo_gift":
			_spawn_ring(pos + Vector3(0, 0.22, 0), Color(0.45, 1.0, 0.68), 0.6, 6.2, 0.85, 2.6)
			_spawn_particles(pos + Vector3(0, 1.0, 0), Color(0.65, 1.0, 0.76), 28, 1.2, 2.6, 1.5, 0.14, Vector3(0, 1.8, 0), 1.4)


func sync_persistent(lava_fissures: Array, solar_suns: Array, terrain_sampler: Callable, delta: float) -> void:
	# 1. Sync Lava Fissures
	var active_fissures: Dictionary = {}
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

		var node: Node3D
		if _fissure_nodes.has(fid):
			node = _fissure_nodes[fid]
		else:
			node = _create_fissure_visual(start_p, end_p, width, terrain_sampler)
			add_child(node)
			_fissure_nodes[fid] = node

		var fade := clampf(life / minf(max_life, 1.2), 0.0, 1.0)
		var light := node.get_node_or_null("MagmaLight") as OmniLight3D
		if light != null:
			light.light_energy = (5.5 + 1.5 * sin(Time.get_ticks_msec() * 0.012)) * fade

	for fid in _fissure_nodes.keys():
		if not active_fissures.has(fid):
			var old: Node3D = _fissure_nodes[fid]
			if is_instance_valid(old):
				old.queue_free()
			_fissure_nodes.erase(fid)

	# 2. Sync Descending Solar Suns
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

		var snode: Node3D
		if _sun_nodes.has(sid):
			snode = _sun_nodes[sid]
		else:
			snode = _create_solar_sun_visual()
			add_child(snode)
			_sun_nodes[sid] = snode

		var t := clampf(age / max_life, 0.0, 1.0)
		var height := maxf(spos.y, lerpf(16.0, 2.2, t))
		snode.position = Vector3(spos.x, height, spos.z)
		var sc := (1.4 + t * 1.35) * (1.8 if detonated else 1.0)
		snode.scale = Vector3.ONE * sc
		snode.rotate_y(delta * 2.4)

	for sid in _sun_nodes.keys():
		if not active_suns.has(sid):
			var old_s: Node3D = _sun_nodes[sid]
			if is_instance_valid(old_s):
				old_s.queue_free()
			_sun_nodes.erase(sid)


func update(delta: float) -> void:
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

	# 2. Pooled Expanding Rings & Slashes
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
			var r := lerpf(float(item["r0"]), float(item["r1"]), 1.0 - pow(1.0 - prog, 2.2))
			mi.scale = Vector3(r, 1.0, r) if not bool(item["is_slash"]) else Vector3(r, 0.12, 0.28)
			var col: Color = item["color"]
			mat.albedo_color = Color(col.r, col.g, col.b, (1.0 - prog) * 0.92)
			mat.emission_energy_multiplier = float(item["energy"]) * (1.0 - prog)

	# 3. Pooled Decals (FIFO + smooth fade out)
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

	# 4. Pooled Beams & Lightning Bolts
	for item in _beam_pool:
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
			var frac := t / maxf(0.01, float(item["max_life"]))
			var col: Color = item["color"]
			mat.albedo_color = Color(col.r, col.g, col.b, frac)
			mat.emission_energy_multiplier = 4.5 * frac

	# 5. Auto-disable finished GPU particle emitters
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


# =============================================================================
# Pool Creation & Spawners
# =============================================================================

func _init_pools() -> void:
	for i in range(MAX_LIGHT_POOL):
		var omni := OmniLight3D.new()
		omni.visible = false
		omni.shadow_enabled = false
		add_child(omni)
		_light_pool.append({ "node": omni, "life": 0.0, "max_life": 1.0, "peak": 4.0 })

	for i in range(MAX_RING_POOL):
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_ring
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.emission_enabled = true
		mi.material_override = mat
		add_child(mi)
		_ring_pool.append({
			"node": mi, "mat": mat, "life": 0.0, "max_life": 1.0,
			"r0": 1.0, "r1": 4.0, "color": Color.WHITE, "energy": 2.0, "is_slash": false
		})

	for i in range(MAX_DECAL_POOL):
		var dec := Decal.new()
		dec.visible = false
		dec.upper_fade = 0.25
		dec.lower_fade = 0.25
		add_child(dec)
		_decal_pool.append({ "node": dec, "life": 0.0, "base_alpha": 0.85 })

	for i in range(MAX_PARTICLE_POOL):
		var p := GPUParticles3D.new()
		p.visible = false
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.88
		p.amount = 64
		p.lifetime = 1.2
		p.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 24, 24))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 1.0
		pm.spread = 180.0
		p.process_material = pm

		var q := QuadMesh.new()
		q.size = Vector2(0.22, 0.22)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.vertex_color_use_as_albedo = true
		qm.emission_enabled = true
		q.material = qm
		p.draw_pass_1 = q
		add_child(p)
		_particle_pool.append({ "node": p, "pm": pm, "qm": qm, "quad": q, "life": 0.0 })

	for i in range(MAX_BEAM_POOL):
		var mi := MeshInstance3D.new()
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.emission_enabled = true
		mi.material_override = mat
		add_child(mi)
		_beam_pool.append({ "node": mi, "mat": mat, "life": 0.0, "max_life": 0.5, "color": Color.WHITE })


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


func _spawn_ring(pos: Vector3, col: Color, r0: float, r1: float, duration: float, energy: float = 2.5) -> void:
	var item: Dictionary = _ring_pool[_ring_cursor]
	_ring_cursor = (_ring_cursor + 1) % MAX_RING_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	mi.mesh = _mesh_ring
	mi.position = pos
	mi.rotation = Vector3.ZERO
	mi.scale = Vector3(r0, 1.0, r0)
	mi.visible = true
	mat.albedo_color = col
	mat.emission = col
	mat.emission_energy_multiplier = energy
	item["life"] = duration
	item["max_life"] = duration
	item["r0"] = r0
	item["r1"] = r1
	item["color"] = col
	item["energy"] = energy
	item["is_slash"] = false


func _spawn_slash_arc(pos: Vector3, col: Color, size: float, duration: float) -> void:
	var item: Dictionary = _ring_pool[_ring_cursor]
	_ring_cursor = (_ring_cursor + 1) % MAX_RING_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]
	mi.mesh = _mesh_slash
	mi.position = pos
	mi.rotation = Vector3(randf_range(-0.35, 0.35), randf_range(0.0, TAU), randf_range(-0.5, 0.5))
	mi.scale = Vector3(0.4, 0.12, 0.28)
	mi.visible = true
	mat.albedo_color = col
	mat.emission = col
	mat.emission_energy_multiplier = 4.0
	item["life"] = duration
	item["max_life"] = duration
	item["r0"] = 0.5
	item["r1"] = size
	item["color"] = col
	item["energy"] = 4.0
	item["is_slash"] = true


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
	spread_radius: float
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
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0.0, gravity_y, 0.0)
	pm.color = col
	q.size = Vector2(quad_size, quad_size)
	qm.albedo_color = col
	qm.emission = col
	qm.emission_energy_multiplier = 1.65

	p.visible = true
	p.restart()
	p.emitting = true
	item["life"] = lifetime + 0.15


func _spawn_lightning_bolt(ground_pos: Vector3, height: float, col: Color, duration: float) -> void:
	var item: Dictionary = _beam_pool[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % MAX_BEAM_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 10
	var prev := Vector3(0.0, height, 0.0)
	var width := 0.34
	for i in range(1, segments + 1):
		var frac := float(i) / float(segments)
		var jitter := 1.6 * (1.0 - frac)
		var next := Vector3(randf_range(-jitter, jitter), height * (1.0 - frac), randf_range(-jitter, jitter))
		if i == segments:
			next = Vector3.ZERO
		# Two crossed quads so lightning is crisp from every RTS camera angle
		for side in [Vector3(width, 0, 0), Vector3(0, 0, width)]:
			st.add_vertex(prev - side)
			st.add_vertex(prev + side)
			st.add_vertex(next + side)
			st.add_vertex(prev - side)
			st.add_vertex(next + side)
			st.add_vertex(next - side)
		prev = next

	mi.mesh = st.commit()
	mi.position = ground_pos
	mi.rotation = Vector3.ZERO
	mi.scale = Vector3.ONE
	mi.visible = true
	mat.albedo_color = col
	mat.emission = col
	mat.emission_energy_multiplier = 5.5
	item["life"] = duration
	item["max_life"] = duration
	item["color"] = col


func _spawn_beam(from_pos: Vector3, to_pos: Vector3, col: Color, radius: float, duration: float) -> void:
	var item: Dictionary = _beam_pool[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % MAX_BEAM_POOL
	var mi: MeshInstance3D = item["node"]
	var mat: StandardMaterial3D = item["mat"]

	var diff := to_pos - from_pos
	var dist := maxf(0.2, diff.length())

	mi.mesh = _mesh_unit_beam
	mi.position = (from_pos + to_pos) * 0.5
	if absf(diff.normalized().y) < 0.99:
		mi.look_at(to_pos, Vector3.UP)
		mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	else:
		mi.rotation = Vector3.ZERO
	mi.scale = Vector3(radius, dist, radius)
	mi.visible = true
	mat.albedo_color = col
	mat.emission = col
	mat.emission_energy_multiplier = 4.2
	item["life"] = duration
	item["max_life"] = duration
	item["color"] = col


func _spawn_arrow_hail(center: Vector3, count: int) -> void:
	var n := mini(count, MAX_BEAM_POOL)
	for i in range(n):
		var ox := randf_range(-4.0, 4.0)
		var oz := randf_range(-4.0, 4.0)
		var dst := center + Vector3(ox, 0.2, oz)
		var src := dst + Vector3(randf_range(-1.8, 1.8), 11.5, randf_range(-1.8, 1.8))
		_spawn_beam(src, dst, Color(1.0, 0.88, 0.45), 0.06, 0.45)


func _create_fissure_visual(start_p: Vector3, end_p: Vector3, width: float, terrain_sampler: Callable) -> Node3D:
	var root := Node3D.new()
	var mid := (start_p + end_p) * 0.5
	var y: float = terrain_sampler.call(mid.x, mid.z) if terrain_sampler.is_valid() else 0.2
	root.position = Vector3(mid.x, y + 0.14, mid.z)
	var diff := Vector2(end_p.x - start_p.x, end_p.z - start_p.z)
	var length := maxf(2.0, diff.length())
	root.rotation.y = -atan2(diff.y, diff.x) + PI * 0.5

	var strip := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(maxf(1.2, width * 0.72), 0.18, length)
	strip.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.36, 0.06)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.08)
	mat.emission_energy_multiplier = 4.2
	strip.material_override = mat
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(strip)

	var dec := Decal.new()
	dec.size = Vector3(maxf(2.4, width * 1.45), 4.0, length + 2.0)
	dec.texture_albedo = _tex_lava
	dec.modulate = Color(1.0, 0.52, 0.15, 0.92)
	root.add_child(dec)

	var embers := GPUParticles3D.new()
	embers.amount = maxi(12, int(42.0 * _particle_scale))
	embers.lifetime = 1.4
	embers.emitting = true
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.4, 0.2, length * 0.48)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.initial_velocity_min = 1.8
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0.0, 0.6, 0.0)
	pm.color = Color(1.0, 0.52, 0.12)
	embers.process_material = pm
	embers.draw_pass_1 = _mesh_particle_quad
	root.add_child(embers)

	var light := OmniLight3D.new()
	light.name = "MagmaLight"
	light.position = Vector3(0.0, 1.6, 0.0)
	light.light_color = Color(1.0, 0.38, 0.08)
	light.light_energy = 6.0
	light.omni_range = 12.0
	root.add_child(light)
	return root


func _create_solar_sun_visual() -> Node3D:
	var root := Node3D.new()
	var core := MeshInstance3D.new()
	core.mesh = _mesh_sun_sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.94, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.80, 0.24)
	mat.emission_energy_multiplier = 6.5
	core.material_override = mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	var halo := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.35
	torus.outer_radius = 1.62
	halo.mesh = torus
	halo.material_override = mat
	halo.rotation_degrees = Vector3(72.0, 0.0, 18.0)
	root.add_child(halo)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.86, 0.34)
	light.light_energy = 11.0
	light.omni_range = 28.0
	root.add_child(light)
	return root


func _build_shared_meshes() -> void:
	_mesh_ring = TorusMesh.new()
	_mesh_ring.inner_radius = 0.86
	_mesh_ring.outer_radius = 1.0
	_mesh_ring.rings = 24
	_mesh_ring.ring_segments = 8

	_mesh_slash = BoxMesh.new()
	_mesh_slash.size = Vector3(1.0, 1.0, 1.0)

	_mesh_particle_quad = QuadMesh.new()
	_mesh_particle_quad.size = Vector2(0.18, 0.18)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pmat.vertex_color_use_as_albedo = true
	pmat.emission_enabled = true
	pmat.emission = Color(1.0, 0.52, 0.14)
	pmat.emission_energy_multiplier = 2.5
	_mesh_particle_quad.material = pmat

	_mesh_sun_sphere = SphereMesh.new()
	_mesh_sun_sphere.radius = 1.0
	_mesh_sun_sphere.height = 2.0

	_mesh_arrow_streak = BoxMesh.new()
	_mesh_arrow_streak.size = Vector3(0.08, 0.08, 2.2)

	_mesh_unit_beam = CylinderMesh.new()
	_mesh_unit_beam.top_radius = 1.0
	_mesh_unit_beam.bottom_radius = 1.0
	_mesh_unit_beam.height = 1.0
	_mesh_unit_beam.radial_segments = 10


func _build_procedural_textures() -> void:
	_tex_crater = _make_radial_decal_tex(64, Color(0.14, 0.10, 0.08), Color(0.32, 0.24, 0.18), 0.72)
	_tex_scorch = _make_radial_decal_tex(64, Color(0.05, 0.05, 0.08), Color(0.24, 0.20, 0.28), 0.85)
	_tex_lava = _make_radial_decal_tex(64, Color(1.0, 0.48, 0.08), Color(0.22, 0.06, 0.02), 0.90)
	_tex_venom = _make_radial_decal_tex(64, Color(0.18, 0.92, 0.30), Color(0.08, 0.42, 0.14), 0.75)
	_tex_blood = _make_radial_decal_tex(64, Color(0.72, 0.04, 0.06), Color(0.32, 0.02, 0.04), 0.82)
	_tex_sakura_ring = _make_ring_decal_tex(64, Color(1.0, 0.74, 0.86))


func _make_radial_decal_tex(res: int, inner: Color, outer: Color, edge_alpha: float) -> ImageTexture:
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	for y in range(res):
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var jagged := r + 0.12 * sin(ang * 7.0) * cos(ang * 3.0)
			if jagged >= 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				var c := inner.lerp(outer, clampf(jagged, 0.0, 1.0))
				c.a = (1.0 - smoothstep(0.45, 1.0, jagged)) * edge_alpha
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_ring_decal_tex(res: int, col: Color) -> ImageTexture:
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	for y in range(res):
		for x in range(res):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var band := 1.0 - smoothstep(0.04, 0.16, absf(r - 0.78))
			var fill := (1.0 - smoothstep(0.0, 0.92, r)) * 0.25
			img.set_pixel(x, y, Color(col.r, col.g, col.b, clampf(band + fill, 0.0, 0.9)))
	return ImageTexture.create_from_image(img)
