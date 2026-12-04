extends Node3D
class_name WorldController

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — 4K AAA World Renderer & SimBridge Sync
# - 200x200 indexed 4K POM Terrain + ±235m mountain horizon skirt + live Fog
# - Hokusai 4K River Water with live unit wading ripples[16]
# - 180s Smoothstep Day/Night Cycle (Dawn/Day/Sunset/Night), SDFGI, God Rays
# - 4x4 Chunked MultiMesh Grass (40,000 on Ultra) + 10,000+ GPU Sakura Petals
# - MultiMesh Resources (trees/mines/berries), Projectiles, Selection Rings & HP
# - 66-Asset Prefab Pool + 60-144 FPS Interpolation + All Bone/Mesh Hooks
# =============================================================================

signal snapshot_updated(snap: Dictionary)
signal selection_changed(unit_ids: PackedInt32Array, building_id: int)
signal entity_inspected(entity_type: String, entity_id: int)
signal hover_entity_changed(entity_type: String, entity_id: int, screen_pos: Vector2)
signal time_phase_changed(phase_name: String)
signal toast_notice(message: String)
signal tactical_ping(world_pos: Vector3, ping_kind: String)

# Exact per-UnitKind attack rates (seconds) synced 1:1 with GameData.cs for combat anim playback scaling
const UNIT_ATTACK_RATES := {
	0: 2.0,  1: 1.9,  2: 1.5,  3: 1.7,  4: 1.65, 5: 1.35, 6: 1.65, 7: 2.1,  8: 1.4,  9: 3.4,
	10: 1.9, 11: 1.5, 12: 1.4, 13: 1.2, 14: 1.75, 15: 1.45, 16: 1.25, 17: 1.35,
	18: 1.35, 19: 1.45, 20: 1.35, 21: 1.30, 22: 1.35, 23: 1.6, 24: 1.5, 25: 2.0, 26: 1.55, 27: 2.0, 28: 1.6, 29: 2.0,
}

const SHADER_TERRAIN := "res://shaders/terrain_4k_pom.gdshader"
const SHADER_WATER := "res://shaders/hokusai_water_4k.gdshader"
const SHADER_MASTER := "res://shaders/okami_comic_master.gdshader"
const SHADER_HULL := "res://shaders/hero_hull_outline.gdshader"
const SHADER_GRASS := "res://shaders/meadow_grass.gdshader"
const SHADER_SPIRIT_FIRE := "res://shaders/spirit_fire.gdshader"
const SHADER_STEALTH := "res://shaders/shinobi_stealth.gdshader"
const SIM_BRIDGE_CS := "res://scripts/sim/SimBridge.cs"
const UNIT_HEALTH_OVERLAY_SCRIPT := preload("res://scripts/ui/UnitHealthOverlay.gd")
const CELESTIAL_BRUSH_OVERLAY_PATH := "res://scripts/ui/CelestialBrushOverlay.gd"

# UnitSnap.StatusFlags bitmasks (exact match with GameTypes.cs)
const FLAG_GARRISONED := 1 << 0
const FLAG_STEALTHED := 1 << 1
const FLAG_FLYING := 1 << 2
const FLAG_BURNING := 1 << 3
const FLAG_POISONED := 1 << 4
const FLAG_BUFFED := 1 << 5
const FLAG_INVULNERABLE := 1 << 6
const FLAG_CURSED := 1 << 7
const FLAG_SOLAR_BUFF := 1 << 8
const FLAG_DEMON_COPY := 1 << 9
const FLAG_JOROGUMO_MUTATED := 1 << 10
const FLAG_ONDEKO_SPINNING := 1 << 11
const FLAG_DANCING_TRANCE := 1 << 12
const FLAG_POSSESSED := 1 << 13
const FLAG_SHIRO_DISMOUNTED := 1 << 14
const FLAG_CHARGED := 1 << 15
const FLAG_STUNNED := 1 << 16
const FLAG_EYES_AWAKENED := 1 << 17
const FLAG_SELECTED := 1 << 18
const FLAG_SQUAD_COMMANDER := 1 << 19
const FLAG_COMMANDER_AURA := 1 << 20
const FLAG_CAPTIVE_TIED := 1 << 21
const FLAG_HUNTING_SPEAR := 1 << 22
const FLAG_STANCE_DEFENSIVE := 1 << 23
const FLAG_STANCE_STAND_GROUND := 1 << 24
const FLAG_CARRY_FOOD := 1 << 25
const FLAG_CARRY_MINERAL := 1 << 26
const FLAG_REGEN_ORB := 1 << 27
const FLAG_TANZEN_DEMON_BLOOD := 1 << 28
const FLAG_TANZEN_SPINNING := 1 << 29
const FLAG_TANZEN_WINDUP := 1 << 30
const FLAG_FROZEN := 1 << 31

const ANIM_STATE_NAMES := [
	"Idle", "Walk", "Run", "Fly", "Attack", "Attack2", "Chop", "Mine", "Farm",
	"Forage", "Butcher", "Build", "Carry", "CastSlam", "CastSummon", "CastDevour",
	"Emerge", "Statue", "Awaken", "Transform", "Eat", "DanceSpin", "Leap", "Death",
	"ThrowBomb"
]

const LOOPING_ANIM_CLIPS := [
	"Idle", "Walk", "Run", "Fly", "Attack", "Attack2", "Chop", "Mine", "Farm",
	"Forage", "Butcher", "Build", "Carry", "DanceSpin", "Eat"
]

const ONESHOT_ANIM_CLIPS := [
	"Death", "Emerge", "Awaken", "CastSlam", "CastSummon", "CastDevour",
	"Transform", "Leap"
]

const UNIT_ANIM_FALLBACKS := {
	"Idle": ["Idle"],
	"Walk": ["Walk", "Run", "Idle"],
	"Run": ["Run", "Walk", "Idle"],
	"Fly": ["Fly", "Run", "Walk", "Idle"],
	"Attack": ["Attack", "Attack2", "Chop", "Idle"],
	"Attack2": ["Attack2", "Attack", "Chop", "Idle"],
	"Chop": ["Chop", "Attack", "Build", "Idle"],
	"Mine": ["Mine", "Chop", "Attack", "Idle"],
	"Farm": ["Farm", "Build", "Chop", "Idle"],
	"Forage": ["Forage", "Farm", "Chop", "Idle"],
	"Butcher": ["Butcher", "Chop", "Attack", "Idle"],
	"Build": ["Build", "Chop", "Attack", "Idle"],
	"Carry": ["Carry", "Walk", "Run", "Idle"],
	"CastSlam": ["CastSlam", "Attack", "Idle"],
	"CastSummon": ["CastSummon", "Attack2", "Attack", "Idle"],
	"CastDevour": ["CastDevour", "Attack", "Idle"],
	"Emerge": ["Emerge", "Awaken", "Idle"],
	"Statue": ["Statue", "Idle"],
	"Awaken": ["Awaken", "Emerge", "Idle"],
	"Transform": ["Transform", "CastSlam", "Attack", "Idle"],
	"Eat": ["Eat", "CastDevour", "Attack2", "Attack", "Idle"],
	"DanceSpin": ["DanceSpin", "Idle", "Walk"],
	"Leap": ["Leap", "Run", "Attack", "Idle"],
	"Death": ["Death"],
	"ThrowBomb": ["Idle", "Run", "Attack"],
}

const MAX_DYING_CORPSES := 24
const SPRING_ACTIVE_DIST := 44.0

const CYCLE_DURATION := 240.0
const DAY_GLIDE_DURATION := 3.2
const MAX_GRASS_TOTAL := 96000
const GRASS_CHUNKS := 6

# Core systems
var sim_bridge: Node
var vfx_manager: VfxManager
var _factory: ProceduralModelFactory

# Cached simulation metadata (Single Source of Truth from C# GameData)
var units_meta: Array = []
var buildings_meta: Array = []
var techs_meta: Array = []
var brush_meta: Array = []
var civs_meta: Array = []
var team_colors: Array[Color] = []

# Map data
var world_size: float = 300.0
var grid_size: int = 200
var map_heights: PackedFloat32Array = PackedFloat32Array()
var biome_weights: PackedByteArray = PackedByteArray()
var fog_bytes: PackedByteArray = PackedByteArray()
var _fog_img: Image
var _fog_tex: ImageTexture
var _last_fog_version: int = -1

# Lighting & Environment
var world_env: WorldEnvironment
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D
var terrain_mat: ShaderMaterial
var water_mat: ShaderMaterial
var sobel_mat: ShaderMaterial # Set by RtsCameraInput
var _grass_mat: ShaderMaterial
var _reed_mat: ShaderMaterial
var _sakura_petal_mat: ShaderMaterial

# Living 3D Japanese Nobori Rally Point Flag + dotted golden path for selected production building
var _rally_flag_root: Node3D
var _rally_flag_cloth: MeshInstance3D
var _rally_flag_mat: StandardMaterial3D
var _rally_ring_mat: StandardMaterial3D
var _rally_dots: Array[MeshInstance3D] = []
var _rally_dot_mat: StandardMaterial3D

var _lantern_lights: Array[OmniLight3D] = []
var _lantern_mats: Array[ShaderMaterial] = []
var _lantern_base_energy: float = 0.45
var _living_lights: Array[Dictionary] = []
var _cranes: Array[Dictionary] = []
var _mist_ribbons: Array[Dictionary] = []
var _wind_ribbons: Array[Dictionary] = []
var _wind_dir: Vector3 = Vector3(0.86, 0.0, 0.51)
var _wind_gust: float = 1.0
var _terrain_height_tex: ImageTexture = null
var _ground_ring_mats: Array[ShaderMaterial] = []
var _onijutsu_blade_shader: Shader = null
var _dragonfire_comets: Dictionary = {} # proj_id -> Dictionary { root, light, tail, core, particles, pos }
var _solar_orb_comets: Dictionary = {}  # proj_id -> Dictionary { root, corona, ring_a, ring_b, motes, light, pos }
var _spirit_talisman_comets: Dictionary = {} # proj_id -> Dictionary { root, core, ring_a, ring_b, talismans, light, pos }
var _flaming_arrow_fx: Dictionary = {}  # proj_id -> Dictionary { root, cone, inner, pos }
var _active_devour_victims: Dictionary = {} # victim_unit_id -> true (prevents snapping hoisted corpses back to ground)
var _devour_maw_mesh: SphereMesh = null
var _devour_maw_mat: StandardMaterial3D = null
var _edoia_shield_dome: MeshInstance3D = null
var _mist_alpha_target: float = 0.10
var _chimney_smoke_cd: float = 0.0
var _chimney_cursor: int = 0
var _burn_sync_cd: float = 0.0
var _fireflies: GPUParticles3D
var _sakura_particles: GPUParticles3D
var _maple_particles: GPUParticles3D
var _bamboo_particles: GPUParticles3D
var _grass_chunks: Array[MultiMeshInstance3D] = []
var _grass_chunk_totals: Array[int] = []
var _spirit_fire_shader: Shader
var _hull_shader: Shader
var _foxfire_particle_mesh: QuadMesh
var _solar_particle_mesh: QuadMesh
var _ember_particle_mesh: QuadMesh
var _snowflake_particle_mesh: QuadMesh
var _water_droplet_particle_mesh: QuadMesh
var _tanzen_blade_shader: Shader
var _yukihime_blade_shader: Shader
var _soul_smoke_mesh: QuadMesh
var _dust_particle_mesh: QuadMesh
var _dust_mm: MultiMeshInstance3D
var _dust_puffs: Array[Dictionary] = []
var _dust_spawn_cd: float = 0.0
var _falling_leaves_mm: MultiMeshInstance3D
var _falling_leaves: Array[Dictionary] = []
var _tree_petal_drop_cd: float = 0.0
var _tree_petal_scan_cursor: int = 0
var _melee_slash_global_cd: float = 0.0

# Day/Night state (circular 240s cycle + 3.2s C2 quintic manual glide)
var day_cycle_time: float = CYCLE_DURATION * 0.24 # Radiant Miyazaki Late Morning by default
var auto_day_cycle: bool = true
var _last_phase_name: String = ""
var _day_glide_active: bool = false
var _day_glide_start_norm: float = 0.24
var _day_glide_target_norm: float = 0.24
var _day_glide_t: float = 0.0
var _samurai_katana_cache: Dictionary = {}
var _menpo_mesh_cache: Dictionary = {}
var _joro_skirt_clean_mesh: ArrayMesh = null
var _joro_body_clean_mesh: ArrayMesh = null
var _joro_face_mesh: ArrayMesh = null
var _joro_biwa_mesh: ArrayMesh = null

# Water ripples
var _ripples: Array[Vector4] = []
var _ripple_cursor: int = 0
var _sim_time: float = 0.0
var _ripple_cooldown: float = 0.0

# Live Snapshot & Selection state
var latest_snapshot: Dictionary = {}
var selected_unit_ids: PackedInt32Array = PackedInt32Array()
var selected_building_id: int = -1
var selected_entity_type: String = "" # "" | "unit" | "building" | "resource" | "animal" | "treasure" | "sacred_site"
var selected_entity_id: int = -1
var hovered_entity_type: String = "" # "" | "unit" | "building" | "resource" | "animal" | "treasure" | "sacred_site"
var hovered_entity_id: int = -1
var local_team: int = 0
var _local_player_age: int = 1
var _team_ages: Dictionary = {} # team_id -> int age (1..4)
var _team_civs: Dictionary = {} # team_id -> String civ_key ("oda", "takeda", "tokugawa", "uesugi", "iga")
var _initial_era_synced: bool = false
var _cached_gs: Node = null
var _last_res_count: int = -1
var _last_res_fog_ver: int = -1
var _last_res_hov_id: int = -2
var _last_res_sel_id: int = -2
var _last_res_had_fall: bool = false
var _last_res_reveal: bool = false
var _res_id_to_idx: Dictionary = {}
var _anim_lod_frame: int = 0
var _visible_unit_count: int = 0

# Visual pools (id -> Dictionary)
var _unit_pool: Dictionary = {}
var _bldg_pool: Dictionary = {}
var _animal_pool: Dictionary = {}
var _treasure_pool: Dictionary = {}
var _resource_records: Dictionary = {} # res_id -> Dictionary
var _res_max_amounts: Dictionary = {}  # res_id -> float initial/max amount
var _treasure_records: Dictionary = {} # treasure_id -> Dictionary
var _enterprises_by_id: Dictionary = {}   # enterprise_id -> Dictionary
var _enterprises_by_bldg: Dictionary = {} # building_id -> Dictionary
var _enterprise_emblems: Dictionary = {}  # enterprise_id -> Dictionary { root, badge_lbl, sub_lbl, ring_mi, ring_mat }
var _enterprise_emblems_root: Node3D
var _last_popped_res_ids: Array[int] = []
var _dying_pool: Array[Dictionary] = [] # Cinematic 1.25s death dissolve queue (capped at MAX_DYING_CORPSES)

# Pre-allocated universal 3D hover/selection/gather & Sunmo highlight nodes (ZERO per-frame allocs!)
var _hover_halo_root: Node3D
var _hover_halo_ring: MeshInstance3D
var _hover_halo_mat: StandardMaterial3D
var _hover_pillar_mi: MeshInstance3D
var _hover_pillar_mat: StandardMaterial3D
var _selected_halo_root: Node3D
var _selected_halo_ring: MeshInstance3D
var _selected_halo_mat: StandardMaterial3D
var _gather_guide_root: Node3D
var _gather_guide_ring: MeshInstance3D
var _gather_guide_crown: MeshInstance3D
var _gather_guide_mat: StandardMaterial3D
var _sunmo_aura_root: Node3D
var _sunmo_aura_ring: MeshInstance3D
var _sunmo_aura_mat: StandardMaterial3D
var _sunmo_burst_timer: float = 0.0
var _sunmo_petal_cd: float = 0.0
var _base_glow_intensity: float = 0.46

# Batched MultiMeshes
var _res_multimeshes: Dictionary = {} # nature_kind -> MultiMeshInstance3D
var _tree_shakes: Dictionary = {} # resource_id -> { "amp": float, "phase": float, "lx": float, "lz": float }
var _mandala_spin_shader: Shader = null
var _res_cap: Dictionary = {}
var _proj_mm: MultiMeshInstance3D
var _proj_orb_mm: MultiMeshInstance3D
var _proj_interp_cache: Dictionary = {}
var _stealth_mat: ShaderMaterial = null
var _spotted_enemy_ids: Dictionary = {}
var _last_spot_ping_time: float = -10.0
var _last_spot_ping_pos: Vector3 = Vector3.ZERO
var _bldg_hammer_jolts: Dictionary = {}
var _wall_bastion_dirty: bool = false
var _sashimono_mat_cache: Dictionary = {}
var _hunting_spear_bamboo_mat: Material = null
var _hunting_spear_steel_mat: Material = null
var _hunting_spear_wrap_mat: Material = null
var _food_basket_weave_mat: Material = null
var _food_basket_rim_mat: Material = null
var _food_basket_fill_mat: Material = null
var _food_basket_berry_mat: Material = null
var _clan_bldg_mat_cache: Dictionary = {}
var _clan_arch_meshes: Dictionary = {}
var _clan_nobori_cloths: Array[Dictionary] = []
var _rmb_preview_root: Node3D = null
var _rmb_ribbon_mi: MeshInstance3D = null
var _rmb_ribbon_mesh: ImmediateMesh = null
var _rmb_ribbon_mat: StandardMaterial3D = null
var _rmb_slot_disc_mm: MultiMeshInstance3D = null
var _rmb_slot_disc_mat: StandardMaterial3D = null
var _rmb_slot_chevron_mm: MultiMeshInstance3D = null
var _rmb_slot_chevron_mat: StandardMaterial3D = null
var _rmb_preview_fade_t: float = 0.0
var _rmb_preview_fade_dur: float = 0.0
var _last_custom_form_toast_t: float = -10.0
var _sel_ring_mm: MultiMeshInstance3D
var _team_ring_mm: MultiMeshInstance3D
var _contact_shadow_mm: MultiMeshInstance3D
var _hp_bar_mm: MultiMeshInstance3D
var _hp_bg_mm: MultiMeshInstance3D
var _hp_overlay: Control
var brush_overlay: Node = null
var _scaf_min_y_cache: float = 0.0
var _scaf_min_y_measured: bool = false

# 3-Torii Sacred Sites & Ascension Halos
var _sacred_sites_root: Node3D
var _sacred_site_visuals: Dictionary = {} # site_id -> Dictionary
var _landmark_torii_nodes: Array[Node3D] = []
var _cached_sacred_sites: Array = []
var _sacred_victory_team: int = -1
var _sacred_victory_timer: float = 0.0

# Optional QA preview CLI flags (--qa-brush-arm=, --qa-brush-cast=, --qa-sacred-ascension, --qa-sacred-capture)
var _qa_brush_arm_power: String = ""
var _qa_brush_cast_power: String = ""
var _qa_sacred_ascension: bool = false
var _qa_sacred_capture: bool = false
var _qa_frame_count: int = 0
var _qa_actions_done: bool = false
var _qa_sample_stroke_step: int = 0

# Special Hero/Demon overlay meshes
var _mandala_mesh: TorusMesh
var _dome_mesh: SphereMesh
var _dome_ring_mesh: TorusMesh
var _mandala_mat: StandardMaterial3D
var _dome_mat: Material
var _harmony_orb_mesh: SphereMesh
var _harmony_orb_mat: StandardMaterial3D
var _harmony_ring_mesh: TorusMesh
var _firebomb_comets: Dictionary = {}
var _cannonball_comets: Dictionary = {}
var _possess_halo_mat: StandardMaterial3D
var _possess_outer_ring_mesh: TorusMesh
var _possess_inner_ring_mesh: TorusMesh
var _possess_wisp_mesh: SphereMesh
var _possess_outer_mat: StandardMaterial3D
var _possess_inner_mat: StandardMaterial3D
var _possess_wisp_crimson_mat: StandardMaterial3D
var _possess_wisp_violet_mat: StandardMaterial3D

var _entities_root: Node3D
var _env_root: Node3D
var _last_sim_tick: int = -1
var _last_sim_paused: bool = false
var _last_net_snap_count: int = -1
var _mp_host_broadcast_accum: float = 0.067
var _tick_elapsed: float = 0.0
var _sim_tick_dt: float = 0.05
var _cull_frame_idx: int = 0
var _initial_cull_done: bool = false
var _team_mat_cache: Dictionary = {}
var _bench_mode: bool = false
var _bench_frames: int = 0


func _ready() -> void:
	_ripples.resize(16)
	for i in range(16):
		_ripples[i] = Vector4(0.0, 0.0, -99.0, 0.0)

	_factory = ProceduralModelFactory.new()

	_env_root = Node3D.new()
	_env_root.name = "Environment4K"
	add_child(_env_root)

	_entities_root = Node3D.new()
	_entities_root.name = "BattlefieldEntities"
	add_child(_entities_root)

	_enterprise_emblems_root = Node3D.new()
	_enterprise_emblems_root.name = "EnterpriseEmblems"
	_entities_root.add_child(_enterprise_emblems_root)

	vfx_manager = VfxManager.new()
	vfx_manager.name = "VfxManager"
	add_child(vfx_manager)
	vfx_manager.toast_notice.connect(_on_vfx_toast_notice)

	# Crisp 2D Batched Health, Mana & Hero Level Overlay (CanvasLayer layer = 8, AFTER Sobel post-process & BELOW HUD!)
	var hp_layer := CanvasLayer.new()
	hp_layer.name = "UnitHealthOverlayLayer"
	hp_layer.layer = 8
	add_child(hp_layer)
	_hp_overlay = UNIT_HEALTH_OVERLAY_SCRIPT.new() as Control
	_hp_overlay.name = "UnitHealthOverlay"
	hp_layer.add_child(_hp_overlay)
	_hp_overlay.call("setup", self)

	# Mount Interactive Sumi-e Celestial Brush Canvas Overlay cleanly if available (Task 3)
	if ResourceLoader.exists(CELESTIAL_BRUSH_OVERLAY_PATH):
		var bo_script: Variant = load(CELESTIAL_BRUSH_OVERLAY_PATH)
		if bo_script != null:
			var bo_inst: Node = bo_script.new() as Node
			if bo_inst != null:
				bo_inst.name = "CelestialBrushOverlay"
				add_child(bo_inst)
				brush_overlay = bo_inst

	_sacred_sites_root = Node3D.new()
	_sacred_sites_root.name = "SacredToriiSites"
	_env_root.add_child(_sacred_sites_root)

	_parse_qa_masterpiece_flags()

	_build_shared_aura_assets()
	_build_shared_living_vfx_assets()
	_init_sim_bridge()
	_build_lighting_and_sky()
	_build_terrain_4k()
	_build_hokusai_water()
	_build_landmarks_and_lanterns()
	_build_chunked_grass()
	_build_ambient_valley_details()
	_build_sakura_petals()
	_build_night_fireflies()
	_build_resource_multimeshes()
	_build_batched_overlays_and_projectiles()

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		if bool(gs.start_at_night):
			day_cycle_time = CYCLE_DURATION * 0.80
		if gs.has_signal("graphics_preset_changed"):
			gs.graphics_preset_changed.connect(_on_graphics_preset_changed)

	_apply_graphics_preset()
	_update_day_night(0.0)
	_sync_ground_ring_height_maps()

	# Initial synchronous snapshot poll so frame 1 is fully populated
	_poll_and_sync_snapshot(0.016)

	var vp := get_viewport()
	if vp != null:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)

	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("taiko_boom", 0.0, 0.02, 100)
	_bench_mode = OS.get_cmdline_user_args().has("--bench")


func _exit_tree() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_in_game") and nm.is_in_game():
		if nm.has_method("unbind_sim_bridge"):
			nm.unbind_sim_bridge()
		elif nm.has_method("bind_sim_bridge"):
			nm.bind_sim_bridge(null)
	if sim_bridge != null and sim_bridge.has_method("StopMatch"):
		sim_bridge.StopMatch()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_sim_time += dt
	_tick_elapsed += dt
	_ripple_cooldown = maxf(0.0, _ripple_cooldown - dt)
	_dust_spawn_cd = maxf(0.0, _dust_spawn_cd - dt)
	_melee_slash_global_cd = maxf(0.0, _melee_slash_global_cd - dt)
	_chimney_smoke_cd = maxf(0.0, _chimney_smoke_cd - dt)
	_burn_sync_cd = maxf(0.0, _burn_sync_cd - dt)

	_update_day_night(dt)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_net_client") and nm.is_net_client():
		var rx_cnt: int = int(nm.snapshots_received)
		var rx_fog_ver: int = int(nm.latest_remote_fog_version)
		var has_ev: bool = not (nm._pending_remote_events as Array).is_empty()
		if rx_cnt != _last_net_snap_count or rx_fog_ver != _last_fog_version or has_ev:
			_last_net_snap_count = rx_cnt
			_poll_and_sync_snapshot(dt)
	elif sim_bridge != null:
		# Lock-free zero-alloc tick check every frame: syncs the exact frame C# publishes a new 20Hz tick or pause toggle!
		var cur_tick: int = int(sim_bridge.GetSimTick())
		var cur_paused: bool = bool(sim_bridge.IsPaused()) if sim_bridge.has_method("IsPaused") else false
		if cur_tick != _last_sim_tick or _last_sim_tick < 0 or cur_paused != _last_sim_paused:
			_last_sim_paused = cur_paused
			_poll_and_sync_snapshot(dt)
	_cull_units_staggered(dt)
	_interpolate_entities(dt)
	_update_tree_shakes(dt)
	_update_living_world(dt)
	sync_sacred_sites(dt)
	_tick_qa_masterpiece_hooks()
	_update_rmb_formation_preview_fade(dt)
	_update_selection_and_hp_overlays()
	if vfx_manager != null:
		vfx_manager.update(dt)

	if water_mat != null:
		water_mat.set_shader_parameter("sim_time", _sim_time)

	if _bench_mode:
		_bench_frames += 1
		if _bench_frames == 60 or _bench_frames == 130:
			var vp_rid := get_viewport().get_viewport_rid()
			var fps := Performance.get_monitor(Performance.TIME_FPS)
			var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
			var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
			var sim_ms := float(latest_snapshot.get("sim_ms", 0.0))
			var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
			var tex_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / (1024.0 * 1024.0)
			var buf_mb := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / (1024.0 * 1024.0)
			var vis_u := 0
			var mat_u := 0
			for urec in _unit_pool.values():
				var unode: Node3D = urec["node"]
				if unode != null:
					mat_u += 1
					if unode.visible:
						vis_u += 1
			var vis_b := 0
			for brec in _bldg_pool.values():
				var bnode: Node3D = brec["node"]
				if bnode != null and bnode.visible:
					vis_b += 1
			var gs := get_node_or_null("/root/GameSettings")
			var gmode := str(gs.mode) if gs != null else "skirmish"
			var preset := str(gs.get_preset_spec()["name"]) if gs != null else "High"
			print("[BENCH frame=%d mode=%s preset=%s] FPS=%.1f GpuMs=%.2f CpuMs=%.2f SimMs=%.2f DrawCalls=%d Prims=%d Units=%d(Mat=%d,Vis=%d) Bldgs=%d(Vis=%d) Res=%d VRAM=%.1fMB (Tex=%.1fMB Buf=%.1fMB)" % [
				_bench_frames, gmode, preset, fps, gpu_ms, cpu_ms, sim_ms, dc, prims,
				int(latest_snapshot.get("unit_count", 0)), mat_u, vis_u,
				int(latest_snapshot.get("building_count", 0)), vis_b,
				int(latest_snapshot.get("resource_count", 0)),
				vram, tex_mb, buf_mb
			])


# =============================================================================
# 1. C# SimBridge Initialization & Metadata Loading
# =============================================================================

func _init_sim_bridge() -> void:
	var bridge_script := load(SIM_BRIDGE_CS)
	if bridge_script == null:
		push_error("[WorldController] Failed to load %s" % SIM_BRIDGE_CS)
		return
	sim_bridge = bridge_script.new()
	sim_bridge.name = "SimBridge"
	add_child(sim_bridge)

	var gs := get_node_or_null("/root/GameSettings")
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_in_game") and nm.is_in_game():
		var init: Dictionary = nm.get_pending_match_init()
		var slot_civs: PackedStringArray = init.get("slot_civs", PackedStringArray(["oda", "takeda", "tokugawa", "iga", "uesugi", "oda"]))
		var human_teams: PackedInt32Array = init.get("human_teams", PackedInt32Array([0, 1]))
		var active_teams: PackedInt32Array = init.get("active_teams", PackedInt32Array([0, 1]))
		var player_names: PackedStringArray = init.get("player_names", PackedStringArray(["Хост", "Игрок 2", "", "", "", ""]))
		var team_alliances: PackedInt32Array = init.get("team_alliances", PackedInt32Array([0, 1, 2, 3, 4, 5]))
		var dip_mode: bool = bool(init.get("diplomacy_mode", false))
		var map_pcount: int = int(init.get("map_player_count", maxi(2, active_teams.size())))
		var mp_diff: String = str(init.get("difficulty", "normal"))
		var mp_seed: int = int(init.get("seed", 1337))
		var mp_rev: bool = bool(init.get("reveal_map", false))
		local_team = clampi(int(init.get("your_team", 0)), 0, 5)

		if gs != null:
			gs.mode = "skirmish"
			gs.difficulty = mp_diff
			gs.seed = mp_seed
			gs.player_count = map_pcount
			gs.reveal_map = mp_rev
			gs.slot_civs = slot_civs
			gs.team_alliances = team_alliances
			gs.diplomacy_mode = dip_mode

		if nm.is_net_host():
			sim_bridge.StartMultiplayerMatch(
				slot_civs, human_teams, active_teams, player_names,
				local_team, mp_diff, mp_seed, mp_rev, team_alliances, dip_mode
			)
		else:
			sim_bridge.InitClientDeterministicMap(
				slot_civs, map_pcount, local_team, mp_seed, mp_rev, team_alliances
			)
		if nm.has_method("bind_sim_bridge"):
			nm.bind_sim_bridge(sim_bridge)
	else:
		local_team = 0
		var civ := str(gs.player_civ) if gs != null else "oda"
		var pcount := int(gs.player_count) if gs != null else 2
		var diff := str(gs.difficulty) if gs != null else "normal"
		var gmode := str(gs.mode) if gs != null else "skirmish"
		var mseed := int(gs.seed) if gs != null else 1337
		var rev := bool(gs.reveal_map) if gs != null else false
		var dip_mode: bool = bool(gs.diplomacy_mode) if gs != null else false
		var slot_civs: PackedStringArray = (gs.slot_civs as PackedStringArray).duplicate() if (gs != null and gs.slot_civs.size() > 0) else PackedStringArray(["oda", "takeda", "tokugawa", "uesugi", "iga", "oda"])
		if slot_civs.size() < 6:
			var fallback_c: Array[String] = ["oda", "takeda", "tokugawa", "uesugi", "iga", "oda"]
			while slot_civs.size() < 6:
				slot_civs.append(fallback_c[slot_civs.size()])
		slot_civs[0] = civ
		var team_alliances: PackedInt32Array = (gs.team_alliances as PackedInt32Array).duplicate() if (gs != null and gs.team_alliances.size() > 0) else PackedInt32Array([0, 1, 2, 3, 4, 5])
		while team_alliances.size() < 6:
			team_alliances.append(team_alliances.size())

		if sim_bridge.has_method("StartMatchWithTeams") and (gmode == "skirmish" or dip_mode or pcount > 2):
			sim_bridge.StartMatchWithTeams(slot_civs, team_alliances, pcount, diff, gmode, mseed, rev, dip_mode)
		else:
			sim_bridge.StartMatch(civ, pcount, diff, gmode, mseed, rev)

	units_meta = sim_bridge.GetAllUnitsMeta()
	buildings_meta = sim_bridge.GetAllBuildingsMeta()
	techs_meta = sim_bridge.GetAllTechsMeta()
	brush_meta = sim_bridge.GetBrushPowersMeta()
	civs_meta = sim_bridge.GetAllCivsMeta()

	var tc_arr: Array = sim_bridge.GetTeamColorsMeta()
	team_colors.clear()
	for entry in tc_arr:
		team_colors.append(Color.html(str(entry.get("primary", "#2458a8"))))
	if team_colors.is_empty():
		team_colors.append(Color.html("#2458a8"))

	world_size = float(sim_bridge.GetWorldSize())
	grid_size = int(sim_bridge.GetGridSize())
	map_heights = sim_bridge.GetMapHeights()
	biome_weights = sim_bridge.GetBiomeWeights()


func get_team_color(team: int) -> Color:
	if team >= 0 and team < team_colors.size():
		return team_colors[team]
	return Color(0.75, 0.72, 0.65)


func sample_terrain_height(x: float, z: float) -> float:
	if sim_bridge != null:
		return float(sim_bridge.SampleHeight(x, z))
	return 0.0


func get_local_base_position() -> Vector3:
	if sim_bridge != null:
		return sim_bridge.GetBasePosition(local_team)
	return Vector3.ZERO


func get_local_player_dict() -> Dictionary:
	var players: Array = latest_snapshot.get("players", [])
	for p in players:
		if int(p.get("team", -1)) == local_team:
			return p
	return players[0] if not players.is_empty() else {}


func is_neutral_peace_team(t: int) -> bool:
	# Playable teams are 0..5; NeutralEdoia=6, NeutralShumon(hostile)=7, NeutralQuest=8, NeutralPeasants=9
	return t == 6 or t == 8 or t == 9


func is_diplomacy_mode() -> bool:
	if bool(latest_snapshot.get("diplomacy_mode", false)):
		return true
	var gs := get_node_or_null("/root/GameSettings")
	return gs != null and bool(gs.get("diplomacy_mode"))


func is_teams_allied(a: int, b: int) -> bool:
	if a < 0 or b < 0:
		return false
	if a == b:
		return true
	if sim_bridge != null and sim_bridge.has_method("AreTeamsAllied"):
		return bool(sim_bridge.call("AreTeamsAllied", a, b))
	return false


func is_allied_team(t: int) -> bool:
	return t != local_team and t >= 0 and t <= 5 and is_teams_allied(local_team, t)


func is_hostile_team(t: int) -> bool:
	if t < 0 or t == local_team or is_neutral_peace_team(t):
		return false
	if t == 7:
		return true
	if t >= 0 and t <= 5:
		return not is_teams_allied(local_team, t)
	return false


func is_enemy_stealthed_hidden(team: int, flags: int) -> bool:
	# True stealth invisibility: stealthed enemy/rival units are visible ONLY to their owner (ZERO bypass!)
	return team != local_team and (flags & FLAG_STEALTHED) != 0


# =============================================================================
# 2. Graphics Presets & Day/Night Cycle
# =============================================================================

func _on_graphics_preset_changed(_preset: int) -> void:
	_apply_graphics_preset()


func _apply_graphics_preset() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.apply_to_scene(get_viewport(), env, sun, sobel_mat, terrain_mat, water_mat)
	if env != null:
		_base_glow_intensity = env.glow_intensity
	if sun != null:
		sun.directional_shadow_pancake_size = 42.0
		sun.directional_shadow_fade_start = 0.85
		sun.directional_shadow_split_1 = 0.16
		sun.directional_shadow_split_2 = 0.38
		sun.directional_shadow_split_3 = 0.66
		sun.directional_shadow_blend_splits = true
		sun.shadow_bias = 0.022
		sun.shadow_normal_bias = 0.35
	if sobel_mat != null:
		sobel_mat.set_shader_parameter("outline_thickness", 2.15 if int(gs.graphics_preset) >= 3 else 2.00)

	# Scale tree shadow casting & close-LOD swap distance per graphics preset
	var gp_idx: int = int(gs.graphics_preset)
	var tree_close_end: float = 48.0 if gp_idx == 0 else (62.0 if gp_idx == 1 else (76.0 if gp_idx == 2 else 88.0))
	var tree_shad := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if gp_idx == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for rk in _res_multimeshes.keys():
		var rentry: Variant = _res_multimeshes[rk]
		if rentry is Array:
			for pair_v in (rentry as Array):
				var pair: Array = pair_v as Array
				var mmi_c: MultiMeshInstance3D = pair[0] as MultiMeshInstance3D
				var mmi_f: MultiMeshInstance3D = pair[1] as MultiMeshInstance3D
				if is_instance_valid(mmi_c):
					mmi_c.visibility_range_end = tree_close_end
					mmi_c.cast_shadow = tree_shad
				if is_instance_valid(mmi_f):
					mmi_f.visibility_range_begin = tree_close_end
					mmi_f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var grass_ratio: float = gs.get_grass_ratio()
	for i in range(_grass_chunks.size()):
		var mm := _grass_chunks[i].multimesh
		if mm != null:
			mm.visible_instance_count = int(round(float(_grass_chunk_totals[i]) * grass_ratio))

	var sakura_count: int = gs.get_sakura_count()
	var foliage_ratio := clampf(float(sakura_count) / 750.0, 0.15, 1.0)
	if _sakura_particles != null:
		_sakura_particles.amount_ratio = foliage_ratio
	if _maple_particles != null:
		_maple_particles.amount_ratio = foliage_ratio
	if _bamboo_particles != null:
		_bamboo_particles.amount_ratio = foliage_ratio


func can_manual_cycle_time_of_day() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_in_game") and nm.is_in_game():
		return false
	var gs := get_node_or_null("/root/GameSettings")
	return gs != null and str(gs.get("mode")) == "training"


func cycle_time_of_day() -> void:
	if not can_manual_cycle_time_of_day():
		return
	var norm := fposmod(day_cycle_time / CYCLE_DURATION, 1.0)
	var target_norm := 0.08
	if norm < 0.17:
		target_norm = 0.28 # Radiant Miyazaki Morning/Day
	elif norm < 0.46:
		target_norm = 0.58 # Golden-Vermilion Sunset
	elif norm < 0.72:
		target_norm = 0.82 # Moonlit Kagura Night
	else:
		target_norm = 0.08 # Sakura Dawn
	_day_glide_start_norm = norm
	_day_glide_target_norm = target_norm
	_day_glide_t = 0.0
	_day_glide_active = true


func get_time_phase_name() -> String:
	return _last_phase_name


func _build_lighting_and_sky() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12
	sky_mat.sky_curve = 0.18
	sky_mat.ground_bottom_color = Color(0.18, 0.28, 0.34)
	sky_mat.ground_horizon_color = Color(0.76, 0.84, 0.82)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.04
	env.tonemap_white = 1.18

	# SDFGI disabled by default (eliminates voxel squares & diagonal seams on grass; opt-in via GameSettings)
	env.sdfgi_enabled = false
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.50
	env.sdfgi_bounce_feedback = 0.65
	env.sdfgi_use_occlusion = true

	env.ssao_enabled = true
	env.ssao_radius = 1.05
	env.ssao_intensity = 0.72
	env.ssil_enabled = false
	env.ssil_intensity = 0.50

	env.glow_enabled = true
	env.glow_intensity = 0.46
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.06

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.00055
	env.volumetric_fog_anisotropy = 0.68
	env.volumetric_fog_length = 300.0

	# Crisp far-horizon atmospheric perspective (ZERO close milky washout across RTS zoom!)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.84, 0.90, 0.96)
	env.fog_density = 0.28
	env.fog_depth_begin = 115.0
	env.fog_depth_end = 360.0

	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.05

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment4K"
	world_env.environment = env
	_env_root.add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "SunDirectionalLight"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.14
	sun.directional_shadow_split_2 = 0.34
	sun.directional_shadow_split_3 = 0.64
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 230.0
	sun.directional_shadow_pancake_size = 64.0
	sun.directional_shadow_fade_start = 0.88
	sun.shadow_bias = 0.022
	sun.shadow_normal_bias = 0.35
	sun.light_volumetric_fog_energy = 1.25
	_env_root.add_child(sun)

	fill_light = DirectionalLight3D.new()
	fill_light.name = "SkyBounceFill"
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-36.0, 42.0, 0.0)
	_env_root.add_child(fill_light)


const _DAY_NIGHT_KEYS := [
	# Pre-Dawn Violet-Rose Glow
	{ "t": 0.00, "sun": Color(0.92, 0.62, 0.58), "se": 1.38, "fill": Color(0.62, 0.56, 0.82), "fe": 0.46, "st": Color(0.16, 0.22, 0.48), "sh": Color(0.94, 0.66, 0.68), "gh": Color(0.76, 0.54, 0.60), "gb": Color(0.14, 0.14, 0.24), "fc": Color(0.86, 0.68, 0.72), "fd": 0.00118, "an": 0.78, "wr": Color(0.84, 0.62, 0.70), "le": 2.40, "ma": 0.44, "ff": 0.42, "ex": 1.03, "gl": 0.54, "gs": Color(0.24, 0.16, 0.42), "gi": Color(1.06, 0.96, 0.92), "sc": 0.22, "uc": 0.18 },
	# Sakura Dawn (soft cherry-rose mist & golden rim)
	{ "t": 0.08, "sun": Color(1.00, 0.80, 0.58), "se": 1.98, "fill": Color(0.84, 0.76, 0.92), "fe": 0.52, "st": Color(0.30, 0.48, 0.80), "sh": Color(1.00, 0.82, 0.68), "gh": Color(0.88, 0.72, 0.64), "gb": Color(0.20, 0.24, 0.30), "fc": Color(1.00, 0.86, 0.76), "fd": 0.00095, "an": 0.82, "wr": Color(0.94, 0.76, 0.68), "le": 1.25, "ma": 0.32, "ff": 0.08, "ex": 1.04, "gl": 0.50, "gs": Color(0.22, 0.20, 0.44), "gi": Color(1.07, 1.00, 0.92), "sc": 0.20, "uc": 0.15 },
	# Fresh Shinshu Morning
	{ "t": 0.16, "sun": Color(1.00, 0.93, 0.78), "se": 2.34, "fill": Color(0.64, 0.80, 0.98), "fe": 0.57, "st": Color(0.20, 0.54, 0.90), "sh": Color(0.90, 0.92, 0.92), "gh": Color(0.80, 0.86, 0.82), "gb": Color(0.18, 0.28, 0.34), "fc": Color(0.92, 0.94, 0.94), "fd": 0.00058, "an": 0.70, "wr": Color(0.42, 0.74, 0.92), "le": 0.35, "ma": 0.14, "ff": 0.00, "ex": 1.04, "gl": 0.46, "gs": Color(0.16, 0.22, 0.42), "gi": Color(1.045, 1.005, 0.935), "sc": 0.18, "uc": 0.12 },
	# Radiant Miyazaki Day
	{ "t": 0.28, "sun": Color(1.00, 0.95, 0.84), "se": 2.44, "fill": Color(0.56, 0.78, 1.00), "fe": 0.58, "st": Color(0.18, 0.56, 0.92), "sh": Color(0.86, 0.93, 0.96), "gh": Color(0.76, 0.85, 0.82), "gb": Color(0.18, 0.28, 0.34), "fc": Color(0.90, 0.94, 0.96), "fd": 0.00048, "an": 0.66, "wr": Color(0.32, 0.72, 0.94), "le": 0.25, "ma": 0.08, "ff": 0.00, "ex": 1.04, "gl": 0.45, "gs": Color(0.16, 0.22, 0.42), "gi": Color(1.045, 1.005, 0.935), "sc": 0.18, "uc": 0.12 },
	# Late Afternoon Honey Amber
	{ "t": 0.42, "sun": Color(1.00, 0.86, 0.60), "se": 2.38, "fill": Color(0.68, 0.74, 0.96), "fe": 0.58, "st": Color(0.24, 0.46, 0.84), "sh": Color(0.98, 0.84, 0.62), "gh": Color(0.88, 0.74, 0.58), "gb": Color(0.22, 0.24, 0.28), "fc": Color(0.98, 0.86, 0.68), "fd": 0.00070, "an": 0.74, "wr": Color(0.82, 0.70, 0.54), "le": 0.85, "ma": 0.22, "ff": 0.00, "ex": 1.04, "gl": 0.48, "gs": Color(0.20, 0.20, 0.44), "gi": Color(1.07, 0.99, 0.90), "sc": 0.20, "uc": 0.14 },
	# Golden Hour across Mt. Fuji
	{ "t": 0.51, "sun": Color(1.00, 0.74, 0.42), "se": 2.26, "fill": Color(0.76, 0.64, 0.88), "fe": 0.55, "st": Color(0.26, 0.34, 0.70), "sh": Color(1.00, 0.74, 0.48), "gh": Color(0.92, 0.64, 0.46), "gb": Color(0.22, 0.18, 0.24), "fc": Color(1.00, 0.76, 0.54), "fd": 0.00090, "an": 0.80, "wr": Color(0.98, 0.68, 0.42), "le": 1.65, "ma": 0.34, "ff": 0.15, "ex": 1.05, "gl": 0.52, "gs": Color(0.24, 0.17, 0.42), "gi": Color(1.09, 0.97, 0.88), "sc": 0.22, "uc": 0.18 },
	# Crimson-Vermilion Edo Sunset
	{ "t": 0.60, "sun": Color(1.00, 0.55, 0.30), "se": 1.88, "fill": Color(0.58, 0.50, 0.82), "fe": 0.52, "st": Color(0.22, 0.22, 0.52), "sh": Color(1.00, 0.54, 0.36), "gh": Color(0.84, 0.46, 0.36), "gb": Color(0.16, 0.12, 0.20), "fc": Color(0.96, 0.60, 0.46), "fd": 0.00115, "an": 0.82, "wr": Color(0.92, 0.50, 0.36), "le": 3.00, "ma": 0.44, "ff": 0.55, "ex": 1.05, "gl": 0.56, "gs": Color(0.26, 0.15, 0.40), "gi": Color(1.10, 0.94, 0.86), "sc": 0.24, "uc": 0.20 },
	# Wisteria Dusk Twilight
	{ "t": 0.69, "sun": Color(0.76, 0.62, 0.86), "se": 1.38, "fill": Color(0.38, 0.44, 0.74), "fe": 0.44, "st": Color(0.11, 0.14, 0.34), "sh": Color(0.46, 0.34, 0.52), "gh": Color(0.32, 0.26, 0.42), "gb": Color(0.08, 0.10, 0.18), "fc": Color(0.44, 0.40, 0.60), "fd": 0.00136, "an": 0.72, "wr": Color(0.42, 0.38, 0.62), "le": 4.00, "ma": 0.48, "ff": 0.88, "ex": 1.03, "gl": 0.54, "gs": Color(0.20, 0.16, 0.42), "gi": Color(1.02, 0.98, 0.96), "sc": 0.20, "uc": 0.14 },
	# Moonlit Kagura Night
	{ "t": 0.82, "sun": Color(0.64, 0.78, 1.00), "se": 1.18, "fill": Color(0.32, 0.44, 0.72), "fe": 0.40, "st": Color(0.08, 0.13, 0.26), "sh": Color(0.20, 0.28, 0.48), "gh": Color(0.14, 0.20, 0.34), "gb": Color(0.05, 0.08, 0.15), "fc": Color(0.26, 0.36, 0.58), "fd": 0.00142, "an": 0.66, "wr": Color(0.22, 0.36, 0.62), "le": 4.40, "ma": 0.48, "ff": 1.00, "ex": 1.02, "gl": 0.54, "gs": Color(0.14, 0.20, 0.44), "gi": Color(0.98, 0.99, 1.04), "sc": 0.18, "uc": 0.12 },
	# Late Night Indigo Hinting Dawn
	{ "t": 0.92, "sun": Color(0.76, 0.68, 0.84), "se": 1.24, "fill": Color(0.44, 0.46, 0.76), "fe": 0.42, "st": Color(0.10, 0.16, 0.36), "sh": Color(0.52, 0.42, 0.58), "gh": Color(0.38, 0.32, 0.46), "gb": Color(0.09, 0.10, 0.18), "fc": Color(0.50, 0.46, 0.64), "fd": 0.00132, "an": 0.70, "wr": Color(0.48, 0.44, 0.66), "le": 3.60, "ma": 0.46, "ff": 0.82, "ex": 1.02, "gl": 0.52, "gs": Color(0.19, 0.17, 0.42), "gi": Color(1.01, 0.97, 0.94), "sc": 0.20, "uc": 0.14 },
]


static func _quintic01(u: float) -> float:
	var c := clampf(u, 0.0, 1.0)
	return c * c * c * (c * (c * 6.0 - 15.0) + 10.0)


func _update_day_night(delta: float) -> void:
	if delta > 0.0:
		if _day_glide_active:
			_day_glide_t += delta / DAY_GLIDE_DURATION
			if _day_glide_t >= 1.0:
				_day_glide_active = false
				day_cycle_time = CYCLE_DURATION * _day_glide_target_norm
			else:
				var span := fposmod(_day_glide_target_norm - _day_glide_start_norm, 1.0)
				if span < 0.01:
					span = 1.0
				var norm_now := fposmod(_day_glide_start_norm + span * _quintic01(_day_glide_t), 1.0)
				day_cycle_time = CYCLE_DURATION * norm_now
		elif auto_day_cycle:
			var paused := bool(latest_snapshot.get("paused", false))
			if not paused:
				day_cycle_time = fmod(day_cycle_time + delta, CYCLE_DURATION)

	var t := fposmod(day_cycle_time / CYCLE_DURATION, 1.0)

	# Locate enclosing keyframes around circular [0, 1) clock (9 -> 0 wraps cleanly via t1=1.0)
	var nkeys := _DAY_NIGHT_KEYS.size()
	var idx0 := nkeys - 1
	var idx1 := 0
	for i in range(nkeys - 1):
		if t >= float(_DAY_NIGHT_KEYS[i]["t"]) and t < float(_DAY_NIGHT_KEYS[i + 1]["t"]):
			idx0 = i
			idx1 = i + 1
			break
	var k0: Dictionary = _DAY_NIGHT_KEYS[idx0]
	var k1: Dictionary = _DAY_NIGHT_KEYS[idx1]
	var t0: float = float(k0["t"])
	var t1: float = float(k1["t"]) if idx1 > idx0 else 1.0
	var local_t := (t - t0) if t >= t0 else (t + 1.0 - t0)
	var seg_len := maxf(0.001, t1 - t0)
	var u := _quintic01(local_t / seg_len)

	var sun_col: Color = (k0["sun"] as Color).lerp(k1["sun"] as Color, u)
	var sun_energy: float = lerpf(float(k0["se"]), float(k1["se"]), u)
	var fill_col: Color = (k0["fill"] as Color).lerp(k1["fill"] as Color, u)
	var fill_energy: float = lerpf(float(k0["fe"]), float(k1["fe"]), u)
	var sky_top: Color = (k0["st"] as Color).lerp(k1["st"] as Color, u)
	var sky_hor: Color = (k0["sh"] as Color).lerp(k1["sh"] as Color, u)
	var ground_hor: Color = (k0["gh"] as Color).lerp(k1["gh"] as Color, u)
	var ground_bot: Color = (k0["gb"] as Color).lerp(k1["gb"] as Color, u)
	var fog_col: Color = (k0["fc"] as Color).lerp(k1["fc"] as Color, u)
	var fog_dens: float = lerpf(float(k0["fd"]), float(k1["fd"]), u)
	var vol_aniso: float = lerpf(float(k0["an"]), float(k1["an"]), u)
	var water_ref: Color = (k0["wr"] as Color).lerp(k1["wr"] as Color, u)
	var lantern_e: float = lerpf(float(k0["le"]), float(k1["le"]), u)
	var mist_alpha: float = lerpf(float(k0["ma"]), float(k1["ma"]), u)
	var firefly_ratio: float = lerpf(float(k0["ff"]), float(k1["ff"]), u)
	var exposure: float = lerpf(float(k0["ex"]), float(k1["ex"]), u)
	var glow_int: float = lerpf(float(k0["gl"]), float(k1["gl"]), u)
	var grade_shadow: Color = (k0["gs"] as Color).lerp(k1["gs"] as Color, u)
	var grade_hi: Color = (k0["gi"] as Color).lerp(k1["gi"] as Color, u)
	var sky_curve: float = lerpf(float(k0["sc"]), float(k1["sc"]), u)
	var sun_curve: float = lerpf(float(k0["uc"]), float(k1["uc"]), u)

	# 100% C-infinity continuous periodic sun/moon arc (ZERO +/-180 yaw wrap glitches!)
	var yaw_rad := deg_to_rad(112.0) + t * TAU
	var pitch_deg := -26.0 - 11.0 * sin((t - 0.06) * TAU)
	var pitch_rad := deg_to_rad(clampf(pitch_deg, -38.0, -15.0))
	sun.basis = Basis.from_euler(Vector3(pitch_rad, yaw_rad, 0.0))

	sun.light_color = sun_col
	sun.light_energy = sun_energy
	fill_light.light_color = fill_col
	fill_light.light_energy = fill_energy

	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_hor
	sky_mat.ground_horizon_color = ground_hor
	sky_mat.ground_bottom_color = ground_bot
	sky_mat.sky_curve = sky_curve
	sky_mat.sun_curve = sun_curve

	env.volumetric_fog_albedo = fog_col
	env.volumetric_fog_density = fog_dens
	env.volumetric_fog_anisotropy = vol_aniso
	env.fog_light_color = fog_col
	env.tonemap_exposure = exposure
	env.glow_intensity = glow_int

	if sobel_mat != null:
		sobel_mat.set_shader_parameter("shadow_indigo_tint", grade_shadow)
		sobel_mat.set_shader_parameter("highlight_warm_tint", grade_hi)

	if water_mat != null:
		water_mat.set_shader_parameter("sky_reflect_color", water_ref)

	_lantern_base_energy = lantern_e
	_mist_alpha_target = mist_alpha
	if _fireflies != null:
		_fireflies.amount_ratio = clampf(firefly_ratio, 0.0, 1.0)
		_fireflies.emitting = firefly_ratio > 0.05
		_fireflies.visible = firefly_ratio > 0.03

	var phase_name := "Ночь (Фонари Кагура)"
	if t >= 0.03 and t < 0.18:
		phase_name = "Рассвет (Сакура)"
	elif t >= 0.18 and t < 0.47:
		phase_name = "День (Синсю)"
	elif t >= 0.47 and t < 0.73:
		phase_name = "Закат (Багряный Эдо)"

	if phase_name != _last_phase_name:
		_last_phase_name = phase_name
		time_phase_changed.emit(phase_name)


# =============================================================================
# 3. 4K POM Terrain (Indexed 200x200 ArrayMesh + ±235m Horizon Skirt) & Water
# =============================================================================

func _build_terrain_4k() -> void:
	var n := grid_size
	if map_heights.size() < n * n:
		map_heights.resize(n * n)

	var half := world_size * 0.5
	var step := world_size / float(n - 1)
	var vert_count := n * n

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	verts.resize(vert_count)
	normals.resize(vert_count)
	tangents.resize(vert_count * 4)
	uvs.resize(vert_count)

	for iz in range(n):
		var z := -half + float(iz) * step
		var v_coord := float(iz) / float(n - 1)
		for ix in range(n):
			var idx := iz * n + ix
			var x := -half + float(ix) * step
			var y := map_heights[idx]
			verts[idx] = Vector3(x, y, z)
			uvs[idx] = Vector2(float(ix) / float(n - 1), v_coord)

	# Analytical normals & tangents (fast, zero SurfaceTool overhead)
	for iz in range(n):
		var zm := maxi(0, iz - 1)
		var zp := mini(n - 1, iz + 1)
		for ix in range(n):
			var xm := maxi(0, ix - 1)
			var xp := mini(n - 1, ix + 1)
			var hL := map_heights[iz * n + xm]
			var hR := map_heights[iz * n + xp]
			var hD := map_heights[zm * n + ix]
			var hU := map_heights[zp * n + ix]
			var nrm := Vector3(hL - hR, 2.0 * step, hD - hU).normalized()
			var idx := iz * n + ix
			normals[idx] = nrm
			var tan_v := Vector3(1.0, (hR - hL) / (2.0 * step), 0.0).normalized()
			var t4 := idx * 4
			tangents[t4] = tan_v.x
			tangents[t4 + 1] = tan_v.y
			tangents[t4 + 2] = tan_v.z
			tangents[t4 + 3] = 1.0

	var quad_count := (n - 1) * (n - 1)
	var indices := PackedInt32Array()
	indices.resize(quad_count * 6)
	var ptr := 0
	for iz in range(n - 1):
		for ix in range(n - 1):
			var i00 := iz * n + ix
			var i10 := i00 + 1
			var i01 := i00 + n
			var i11 := i01 + 1
			indices[ptr] = i00; indices[ptr + 1] = i10; indices[ptr + 2] = i01
			indices[ptr + 3] = i10; indices[ptr + 4] = i11; indices[ptr + 5] = i01
			ptr += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var terrain_mesh := ArrayMesh.new()
	terrain_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	# Build splat_map from C# GetBiomeWeights()
	var splat_tex: ImageTexture = null
	if biome_weights.size() == n * n * 4:
		var splat_img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, biome_weights)
		splat_tex = ImageTexture.create_from_image(splat_img)

	# Build initial Fog-of-War R8 texture
	fog_bytes = sim_bridge.GetFogBytes(local_team) if sim_bridge != null else PackedByteArray()
	if fog_bytes.size() != n * n:
		fog_bytes.resize(n * n)
		fog_bytes.fill(2)
	_fog_img = Image.create_from_data(n, n, false, Image.FORMAT_R8, fog_bytes)
	_fog_tex = ImageTexture.create_from_image(_fog_img)

	# Build GPU float32 terrain heightmap texture so ground rings & solar mandalas drape flush over EVERY hill/road!
	if map_heights.size() == n * n:
		var h_img := Image.create_from_data(n, n, false, Image.FORMAT_RF, map_heights.to_byte_array())
		_terrain_height_tex = ImageTexture.create_from_image(h_img)
		_sync_ground_ring_height_maps()

	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load(SHADER_TERRAIN) as Shader
	terrain_mat.set_shader_parameter("world_size", world_size)
	terrain_mat.set_shader_parameter("water_level", 0.0)
	terrain_mat.set_shader_parameter("fog_value_scale", 255.0)
	terrain_mat.set_shader_parameter("use_splat_map", splat_tex != null)
	if splat_tex != null:
		terrain_mat.set_shader_parameter("splat_map", splat_tex)
	terrain_mat.set_shader_parameter("use_fog_map", true)
	terrain_mat.set_shader_parameter("fog_map", _fog_tex)
	terrain_mat.set_shader_parameter("enable_pom", true)
	_bind_terrain_4k_textures(terrain_mat)

	var terrain_mi := MeshInstance3D.new()
	terrain_mi.name = "BattlefieldTerrain4K"
	terrain_mi.mesh = terrain_mesh
	terrain_mi.material_override = terrain_mat
	terrain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Layer 1 (camera/lights) | Layer 3 (bit 4 = Terrain-Only Decal Layer so blood/footprints NEVER stain soldiers!)
	terrain_mi.layers = 1 | 4
	_env_root.add_child(terrain_mi)

	# Seamless 360° Miyazaki Japanese Alps mountain horizon (±148m -> ±445m) + Snow-capped Mt. Fuji + Kasumi mist
	_build_valley_horizon_mountains(half)


func _build_valley_horizon_mountains(inner_half: float) -> void:
	var horizon_root := Node3D.new()
	horizon_root.name = "MiyazakiValleyHorizon"
	_env_root.add_child(horizon_root)

	# 1. Seamless 6-ring painted Japanese Alps (wraps tightly around ±148m terrain border out to ±445m)
	var segs := 128
	var ring_radii := [inner_half - 2.0, inner_half + 28.0, inner_half + 74.0, inner_half + 136.0, inner_half + 218.0, inner_half + 295.0]
	var ring_roundness := [0.0, 0.22, 0.55, 0.82, 1.0, 1.0]
	var ring_count := ring_radii.size()

	var rings_pts: Array = []
	var rings_cols: Array = []
	for r_idx in range(ring_count):
		var pts := PackedVector3Array()
		var cols := PackedColorArray()
		pts.resize(segs + 1)
		cols.resize(segs + 1)
		var rad_h: float = float(ring_radii[r_idx])
		var round_k: float = float(ring_roundness[r_idx])
		for i in range(segs + 1):
			var theta := (float(i % segs) / float(segs)) * TAU
			var cx := cos(theta)
			var cz := sin(theta)
			var max_c := maxf(absf(cx), absf(cz))
			var sq_p := Vector2(cx / max_c, cz / max_c) * rad_h
			var cir_p := Vector2(cx, cz) * (rad_h * 1.12)
			var wp := sq_p.lerp(cir_p, round_k)

			var wy: float
			var vcol: Color
			if r_idx == 0:
				# Flush slightly beneath terrain rim so ZERO seam or void ever peeks through!
				wy = sample_terrain_height(clampf(wp.x, -inner_half + 0.5, inner_half - 0.5), clampf(wp.y, -inner_half + 0.5, inner_half - 0.5)) - 0.24
				vcol = Color(0.26, 0.46, 0.24)
			elif r_idx == 1:
				var edge_h := sample_terrain_height(clampf(wp.x, -inner_half + 1.0, inner_half - 1.0), clampf(wp.y, -inner_half + 1.0, inner_half - 1.0))
				var undul := 5.8 + 4.4 * sin(theta * 7.0 + 0.6) + 2.8 * cos(theta * 13.0 - 0.4)
				wy = maxf(0.4, edge_h) + undul
				vcol = Color(0.20, 0.40, 0.24)
			elif r_idx == 2:
				var r2 := 21.0 + 10.5 * sin(theta * 5.0 - 0.9) + 6.5 * cos(theta * 11.0 + 1.2) + 3.2 * sin(theta * 19.0)
				wy = maxf(10.0, r2)
				vcol = Color(0.21, 0.38, 0.36)
			elif r_idx == 3:
				var r3 := 41.0 + 16.0 * sin(theta * 6.0 + 1.4) + 10.5 * cos(theta * 13.0 - 0.8) + 5.5 * absf(sin(theta * 9.0 + 0.3))
				wy = maxf(24.0, r3)
				var snow3 := smoothstep(50.0, 64.0, wy)
				vcol = Color(0.28, 0.40, 0.56).lerp(Color(0.92, 0.94, 0.99), snow3)
			elif r_idx == 4:
				var r4 := 56.0 + 22.0 * sin(theta * 4.0 - 0.5) + 14.0 * cos(theta * 9.0 + 2.1) + 9.0 * absf(cos(theta * 15.0))
				wy = maxf(36.0, r4)
				var snow4 := smoothstep(54.0, 70.0, wy)
				vcol = Color(0.40, 0.49, 0.66).lerp(Color(0.95, 0.96, 1.0), snow4)
			else:
				# Outer curtain drops beneath horizon so no sky gap can ever peek underneath
				wy = -24.0
				vcol = Color(0.48, 0.56, 0.70)

			pts[i] = Vector3(wp.x, wy, wp.y)
			cols[i] = vcol
		rings_pts.append(pts)
		rings_cols.append(cols)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r_idx in range(ring_count - 1):
		var cur_pts: PackedVector3Array = rings_pts[r_idx]
		var nxt_pts: PackedVector3Array = rings_pts[r_idx + 1]
		var cur_cols: PackedColorArray = rings_cols[r_idx]
		var nxt_cols: PackedColorArray = rings_cols[r_idx + 1]
		var v0_uv := float(r_idx) / float(ring_count - 1)
		var v1_uv := float(r_idx + 1) / float(ring_count - 1)
		for i in range(segs):
			var u0 := float(i) / float(segs)
			var u1 := float(i + 1) / float(segs)
			# CW top-down winding -> upward/inward face normals toward valley & sun
			st.set_color(cur_cols[i]); st.set_uv(Vector2(u0, v0_uv)); st.add_vertex(cur_pts[i])
			st.set_color(nxt_cols[i]); st.set_uv(Vector2(u0, v1_uv)); st.add_vertex(nxt_pts[i])
			st.set_color(cur_cols[i + 1]); st.set_uv(Vector2(u1, v0_uv)); st.add_vertex(cur_pts[i + 1])

			st.set_color(nxt_cols[i]); st.set_uv(Vector2(u0, v1_uv)); st.add_vertex(nxt_pts[i])
			st.set_color(nxt_cols[i + 1]); st.set_uv(Vector2(u1, v1_uv)); st.add_vertex(nxt_pts[i + 1])
			st.set_color(cur_cols[i + 1]); st.set_uv(Vector2(u1, v0_uv)); st.add_vertex(cur_pts[i + 1])
	st.generate_normals()

	var mountain_mat := StandardMaterial3D.new()
	mountain_mat.vertex_color_use_as_albedo = true
	mountain_mat.roughness = 0.96
	mountain_mat.metallic = 0.0
	mountain_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mountain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var alps_mi := MeshInstance3D.new()
	alps_mi.name = "JapaneseAlpsHorizon"
	alps_mi.mesh = st.commit()
	alps_mi.material_override = mountain_mat
	alps_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon_root.add_child(alps_mi)

	# 2. Iconic Snow-Capped Mount Fuji (Fuji-san) rising gracefully on the NNW horizon (y ≈ 115m)
	var fuji_st := SurfaceTool.new()
	fuji_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f_rings := 14
	var f_segs := 40
	var f_base_r := 132.0
	var f_height := 118.0
	var f_pts: Array = []
	var f_cols: Array = []
	for ri in range(f_rings + 1):
		var t := float(ri) / float(f_rings) # 0=base, 1=summit crater rim
		var r := lerpf(f_base_r, 11.5, pow(t, 0.86))
		var base_y := f_height * pow(t, 1.48)
		var rpts := PackedVector3Array()
		var rcols := PackedColorArray()
		rpts.resize(f_segs + 1)
		rcols.resize(f_segs + 1)
		for si in range(f_segs + 1):
			var ang := (float(si % f_segs) / float(f_segs)) * TAU
			var flute := sin(ang * 9.0) * 1.8 * (1.0 - t * 0.65) + cos(ang * 15.0) * 1.1 * t
			var rr := r + flute * 2.2
			var yy := base_y + (cos(ang * 5.0) * 1.6 if ri == f_rings else flute * 0.45)
			rpts[si] = Vector3(cos(ang) * rr, yy, sin(ang) * rr)
			var snow_line := 66.0 + sin(ang * 7.0) * 7.5 + cos(ang * 11.0) * 4.2
			var snow_k := smoothstep(snow_line - 6.0, snow_line + 8.0, yy)
			var slope_col := Color(0.24, 0.34, 0.54).lerp(Color(0.36, 0.45, 0.66), clampf(t * 1.1, 0.0, 1.0))
			rcols[si] = slope_col.lerp(Color(0.97, 0.98, 1.0), snow_k)
		f_pts.append(rpts)
		f_cols.append(rcols)
	for ri in range(f_rings):
		var rp0: PackedVector3Array = f_pts[ri]
		var rp1: PackedVector3Array = f_pts[ri + 1]
		var rc0: PackedColorArray = f_cols[ri]
		var rc1: PackedColorArray = f_cols[ri + 1]
		for si in range(f_segs):
			fuji_st.set_color(rc0[si]); fuji_st.add_vertex(rp0[si])
			fuji_st.set_color(rc0[si + 1]); fuji_st.add_vertex(rp0[si + 1])
			fuji_st.set_color(rc1[si]); fuji_st.add_vertex(rp1[si])

			fuji_st.set_color(rc0[si + 1]); fuji_st.add_vertex(rp0[si + 1])
			fuji_st.set_color(rc1[si + 1]); fuji_st.add_vertex(rp1[si + 1])
			fuji_st.set_color(rc1[si]); fuji_st.add_vertex(rp1[si])
	# Gentle volcanic summit caldera cap
	var top_p: PackedVector3Array = f_pts[f_rings]
	var top_c: PackedColorArray = f_cols[f_rings]
	var center_pt := Vector3(0.0, f_height - 3.5, 0.0)
	var center_col := Color(0.86, 0.90, 0.96)
	for si in range(f_segs):
		fuji_st.set_color(top_c[si]); fuji_st.add_vertex(top_p[si])
		fuji_st.set_color(top_c[si + 1]); fuji_st.add_vertex(top_p[si + 1])
		fuji_st.set_color(center_col); fuji_st.add_vertex(center_pt)
	fuji_st.generate_normals()

	var fuji_mi := MeshInstance3D.new()
	fuji_mi.name = "MountFujiPeak"
	fuji_mi.mesh = fuji_st.commit()
	fuji_mi.position = Vector3(-inner_half * 1.32, -4.0, -inner_half * 1.72)
	fuji_mi.material_override = mountain_mat
	fuji_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon_root.add_child(fuji_mi)

	# 3. 16 Billowing White-Gold Kasumi Mountain Mist Ribbons blanketing valley perimeter & river exits
	var kimg := Image.create(96, 32, false, Image.FORMAT_RGBA8)
	for py in range(32):
		var v := (float(py) + 0.5) / 32.0 * 2.0 - 1.0
		for px in range(96):
			var u := (float(px) + 0.5) / 96.0 * 2.0 - 1.0
			var ell := sqrt(u * u * 0.92 + v * v * 1.15)
			var puff := 0.78 + 0.22 * sin(u * 6.5 + v * 2.4) * cos(u * 4.2 - v * 3.8)
			var a := pow(clampf(1.0 - ell, 0.0, 1.0), 1.65) * puff
			kimg.set_pixel(px, py, Color(1.0, 0.98, 0.94, clampf(a, 0.0, 1.0)))
	var kasumi_tex := ImageTexture.create_from_image(kimg)

	var kasumi_mat := StandardMaterial3D.new()
	kasumi_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	kasumi_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	kasumi_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	kasumi_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	kasumi_mat.albedo_texture = kasumi_tex
	kasumi_mat.albedo_color = Color(0.98, 0.96, 0.92, 0.38)
	kasumi_mat.render_priority = 1

	var kasumi_plane := PlaneMesh.new()
	kasumi_plane.size = Vector2(96.0, 28.0)
	for ki in range(16):
		var k_ang := (float(ki) / 16.0) * TAU + 0.14
		var kx := cos(k_ang)
		var kz := sin(k_ang)
		var km := maxf(absf(kx), absf(kz))
		# Keep horizon Kasumi mist cleanly outside the playable battlefield so it NEVER slices into hills or roads!
		var k_dist := inner_half + (36.0 if ki % 2 == 0 else 52.0)
		var k_pos := Vector3((kx / km) * k_dist, 12.5 + float(ki % 3) * 3.2, (kz / km) * k_dist)
		var k_mi := MeshInstance3D.new()
		k_mi.name = "KasumiMist_%d" % ki
		k_mi.mesh = kasumi_plane
		k_mi.material_override = kasumi_mat
		k_mi.position = k_pos
		k_mi.rotation = Vector3(0.0, atan2(-kx, -kz), 0.0)
		k_mi.scale = Vector3(1.0 + float(ki % 3) * 0.25, 1.0, 1.0 + float((ki + 1) % 2) * 0.22)
		k_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		horizon_root.add_child(k_mi)


func bind_fog_to_post_and_foliage() -> void:
	if _fog_tex == null:
		return
	if sobel_mat != null:
		sobel_mat.set_shader_parameter("use_fog_map", true)
		sobel_mat.set_shader_parameter("fog_map", _fog_tex)
		sobel_mat.set_shader_parameter("world_size", world_size)
		sobel_mat.set_shader_parameter("fog_value_scale", 255.0)
		# Unified world-space 3D volumetric cloud FoW runs in sobel_ink_post over ALL opaque geometry
		# (terrain + partial buildings + bridges + lanterns + rocks), so disable duplicate terrain FoW!
		if terrain_mat != null:
			terrain_mat.set_shader_parameter("use_fog_map", false)
	for fmat in [_grass_mat, _reed_mat, _sakura_petal_mat]:
		if fmat != null:
			fmat.set_shader_parameter("use_fog_map", true)
			fmat.set_shader_parameter("fog_map", _fog_tex)
			fmat.set_shader_parameter("world_size", world_size)
			fmat.set_shader_parameter("fog_value_scale", 255.0)


func _bind_terrain_4k_textures(mat: ShaderMaterial) -> void:
	var bound := false
	for layer: String in ["grass", "mud", "road", "rock", "sand"]:
		for map_type: String in ["albedo", "normal", "height"]:
			var path := "res://assets/textures_4k/terrain/%s_%s.png" % [layer, map_type]
			if ResourceLoader.exists(path):
				var tex := ResourceLoader.load(path)
				if tex != null:
					mat.set_shader_parameter("tex_%s_%s" % [layer, map_type], tex)
					bound = true
	if bound:
		mat.set_shader_parameter("use_layer_textures", true)


func _build_hokusai_water() -> void:
	var plane := PlaneMesh.new()
	# Extend river water seamlessly beneath perimeter foothills & Kasumi mist (ZERO exposed water cut-off!)
	plane.size = Vector2(world_size + 76.0, world_size + 76.0)
	plane.subdivide_width = 40
	plane.subdivide_depth = 40

	water_mat = ShaderMaterial.new()
	water_mat.shader = load(SHADER_WATER) as Shader
	# CRITICAL: render_priority = 1 draws AFTER sobel_quad (0, ALPHA=1.0) so Sobel never overwrites the river,
	# while remaining hardware depth-tested behind bridges/units/reeds & underneath mist/rings (priority >= 2)!
	water_mat.render_priority = 1
	water_mat.set_shader_parameter("world_size", world_size)
	water_mat.set_shader_parameter("use_fog_map", true)
	water_mat.set_shader_parameter("fog_map", _fog_tex)
	water_mat.set_shader_parameter("fog_value_scale", 255.0)
	water_mat.set_shader_parameter("flow_direction", Vector2(0.7071, 0.7071))
	water_mat.set_shader_parameter("ripples", _ripples)

	var mi := MeshInstance3D.new()
	mi.name = "HokusaiWater4K"
	mi.mesh = plane
	mi.position = Vector3(0.0, 0.14, 0.0)
	mi.material_override = water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_env_root.add_child(mi)
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("water_level", 0.14)


func _spawn_water_ripple(wx: float, wz: float, strength: float = 0.85) -> void:
	if water_mat == null:
		return
	_ripples[_ripple_cursor] = Vector4(wx, wz, _sim_time, strength)
	_ripple_cursor = (_ripple_cursor + 1) % 16
	water_mat.set_shader_parameter("ripples", _ripples)
	water_mat.set_shader_parameter("active_ripple_count", 16)


# =============================================================================
# 4. Landmarks (Torii, Bridges, Stone Lanterns), Chunked Grass & Sakura Petals
# =============================================================================

func _build_landmarks_and_lanterns() -> void:
	var lm_root := Node3D.new()
	lm_root.name = "Landmarks"
	_env_root.add_child(lm_root)

	var vermilion := _factory.make_comic_material(Color(0.86, 0.14, 0.10), false, Color.WHITE, false, 0.44, 0.08)
	var lacquer := _factory.make_comic_material(Color(0.08, 0.07, 0.11), false, Color.WHITE, false, 0.30, 0.18)
	var wood_mat := _factory.make_comic_material(Color(0.46, 0.28, 0.16), false, Color.WHITE, false, 0.82, 0.02)
	var stone_mat := _factory.make_comic_material(Color(0.46, 0.48, 0.54), false, Color.WHITE, false, 0.88, 0.04)

	# Torii Gates at map sacred crossings
	var torii_spots: Array = sim_bridge.GetToriiSpots() if sim_bridge != null else []
	var torii_prefab := _factory.find_prefab("prop_torii_gate")
	for spot in torii_spots:
		var tx: float = float(spot.get("x", 0.0))
		var ty: float = float(spot.get("y", 0.0))
		var tz: float = float(spot.get("z", 0.0))
		var tang: float = float(spot.get("angle", 0.0))
		var node: Node3D
		if torii_prefab != null:
			node = torii_prefab.instantiate() as Node3D
			_normalize_static_lod_ranges(node)
		else:
			node = _make_procedural_torii(vermilion, lacquer)
		node.position = Vector3(tx, ty, tz)
		node.rotation.y = tang
		lm_root.add_child(node)
		_landmark_torii_nodes.append(node)

	# Ford lanterns & drum bridge railings (uses real prop_drum_bridge.tscn if imported)
	var fords: Array = sim_bridge.GetFords() if sim_bridge != null else []
	var bridge_prefab := _factory.find_prefab("prop_drum_bridge")
	var lantern_idx := 0
	for ford in fords:
		var fx: float = float(ford.get("x", 0.0))
		var fz: float = float(ford.get("z", 0.0))
		var fang: float = float(ford.get("angle", 0.0))
		var bridge: Node3D = (bridge_prefab.instantiate() as Node3D) if bridge_prefab != null else _make_drum_bridge(wood_mat, vermilion)
		if bridge_prefab != null:
			_normalize_static_lod_ranges(bridge)
		# Use the EXACT C# MapData bridge deck baseline & slope so units walk FLUSH ON TOP of the arched timber planks
		# while blue Hokusai river water flows unbroken underneath!
		var has_deck: bool = ford.has("deck_y")
		var deck_y: float = float(ford.get("deck_y", 0.42))
		var slope_z: float = float(ford.get("slope_z", 0.0))
		if not has_deck:
			var span_dx := sin(fang) * 7.1
			var span_dz := cos(fang) * 7.1
			var bank_a := sample_terrain_height(fx - span_dx, fz - span_dz)
			var bank_b := sample_terrain_height(fx + span_dx, fz + span_dz)
			deck_y = maxf(maxf(bank_a, bank_b) - 0.08, 0.36)
			slope_z = clampf((bank_b - bank_a) / 14.2, -0.075, 0.075)
		bridge.position = Vector3(fx, deck_y, fz)
		bridge.rotation.y = fang
		# Right-handed Godot +X rotation moves +Z downward (-Y), so negate atan(slope_z) to match +lz * slope_z!
		bridge.rotation.x = -atan(slope_z)
		bridge.scale = Vector3(1.06, 1.0, 1.12)
		# Solid Ishigaki stone abutment piers descending cleanly beneath both ends into the riverbanks!
		for end_z: float in [-5.85, 5.85]:
			var pier := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(4.9, 2.6, 1.75)
			pier.mesh = pb
			pier.material_override = stone_mat
			pier.position = Vector3(0.0, -1.25, end_z)
			bridge.add_child(pier)
		lm_root.add_child(bridge)

		for side: float in [-4.8, 4.8]:
			if lantern_idx >= 12:
				break
			var lx: float = fx + sin(fang) * 7.3 + cos(fang) * side
			var lz: float = fz + cos(fang) * 7.3 - sin(fang) * side
			var ly: float = sample_terrain_height(lx, lz)
			if ly > 0.15:
				var lant := _make_stone_lantern(stone_mat, lantern_idx)
				lant.position = Vector3(lx, ly, lz)
				lm_root.add_child(lant)
				lantern_idx += 1

	# Warm lantern posts near player bases
	var pcount := int(latest_snapshot.get("player_count", 2))
	if pcount < 2:
		var gs := get_node_or_null("/root/GameSettings")
		pcount = int(gs.player_count) if gs != null else 2
	for team_i in range(mini(pcount, 5)):
		var bpos: Vector3 = sim_bridge.GetBasePosition(team_i)
		for off: Vector2 in [Vector2(7.0, 5.5), Vector2(-7.0, -5.5)]:
			if lantern_idx >= 18:
				break
			var lx: float = bpos.x + off.x
			var lz: float = bpos.z + off.y
			var lant := _make_stone_lantern(stone_mat, lantern_idx)
			lant.position = Vector3(lx, sample_terrain_height(lx, lz), lz)
			lm_root.add_child(lant)
			lantern_idx += 1


func _make_procedural_torii(vermilion: Material, lacquer: Material) -> Node3D:
	var root := Node3D.new()
	for sx in [-2.3, 2.3]:
		var p := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.22; c.bottom_radius = 0.28; c.height = 5.6
		p.mesh = c; p.material_override = vermilion; p.position = Vector3(sx, 2.8, 0)
		root.add_child(p)
	var top := MeshInstance3D.new()
	var tb := BoxMesh.new(); tb.size = Vector3(7.4, 0.42, 0.62)
	top.mesh = tb; top.material_override = lacquer; top.position = Vector3(0, 5.7, 0)
	root.add_child(top)
	var bar := MeshInstance3D.new()
	var bb := BoxMesh.new(); bb.size = Vector3(6.2, 0.28, 0.30)
	bar.mesh = bb; bar.material_override = vermilion; bar.position = Vector3(0, 4.6, 0)
	root.add_child(bar)
	return root


func _make_drum_bridge(wood_mat: Material, vermilion: Material) -> Node3D:
	var root := Node3D.new()
	var deck := MeshInstance3D.new()
	var db := BoxMesh.new(); db.size = Vector3(7.5, 0.22, 11.5)
	deck.mesh = db; deck.material_override = wood_mat; deck.position = Vector3(0, 0.15, 0)
	root.add_child(deck)
	for sx in [-3.5, 3.5]:
		var rail := MeshInstance3D.new()
		var rb := BoxMesh.new(); rb.size = Vector3(0.22, 0.95, 11.5)
		rail.mesh = rb; rail.material_override = vermilion; rail.position = Vector3(sx, 0.65, 0)
		root.add_child(rail)
	return root


func _make_stone_lantern(stone_mat: Material, idx: int) -> Node3D:
	var root := Node3D.new()
	var pref := _factory.find_prefab("prop_stone_lantern")
	if pref != null:
		var inst := pref.instantiate() as Node3D
		if inst != null:
			_normalize_static_lod_ranges(inst)
			root.add_child(inst)
	else:
		var post := MeshInstance3D.new()
		var pc := CylinderMesh.new(); pc.top_radius = 0.16; pc.bottom_radius = 0.26; pc.height = 1.5
		post.mesh = pc; post.material_override = stone_mat; post.position = Vector3(0, 0.75, 0)
		root.add_child(post)

	# Living warm hearth flame core inside firebox
	var flame_mi := MeshInstance3D.new()
	var fm := SphereMesh.new(); fm.radius = 0.14; fm.height = 0.34; fm.radial_segments = 8; fm.rings = 5
	flame_mi.mesh = fm
	flame_mi.position = Vector3(0, 1.72, 0)
	flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _spirit_fire_shader != null:
		var fmat := ShaderMaterial.new()
		fmat.shader = _spirit_fire_shader
		fmat.set_shader_parameter("core_color", Color(1.0, 0.96, 0.78))
		fmat.set_shader_parameter("mid_color", Color(1.0, 0.68, 0.22))
		fmat.set_shader_parameter("outer_color", Color(0.95, 0.32, 0.06))
		fmat.set_shader_parameter("emission_strength", 2.2)
		fmat.set_shader_parameter("flame_speed", 3.6 + float(idx % 3) * 0.4)
		fmat.set_shader_parameter("wobble_amp", 0.022)
		fmat.set_shader_parameter("is_core", true)
		flame_mi.material_override = fmat
		_lantern_mats.append(fmat)
	root.add_child(flame_mi)

	var omni := OmniLight3D.new()
	omni.position = Vector3(0, 1.82, 0)
	omni.light_color = Color(1.0, 0.68, 0.30)
	omni.omni_range = 15.0
	omni.omni_attenuation = 1.35
	omni.shadow_enabled = false
	root.add_child(omni)
	_lantern_lights.append(omni)
	return root


func _build_chunked_grass() -> void:
	var grass_root := Node3D.new()
	grass_root.name = "ChunkedGrass4K"
	_env_root.add_child(grass_root)

	# Slender 7-blade gracefully arched meadow clump mesh (half-width ~0.022 -> ~0.044m total, UV.y 1.0 root -> 0.0 tip!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade_specs := [
		[0.0,    0.00,  0.00, 0.023, 0.40, 0.17],
		[52.0,   0.05,  0.02, 0.020, 0.34, 0.15],
		[108.0, -0.04,  0.05, 0.022, 0.37, 0.16],
		[164.0, -0.06, -0.02, 0.019, 0.30, 0.14],
		[218.0, -0.02, -0.06, 0.021, 0.35, 0.16],
		[272.0,  0.06, -0.04, 0.020, 0.32, 0.15],
		[322.0,  0.03,  0.06, 0.018, 0.27, 0.13],
	]
	for bs in blade_specs:
		var ang := deg_to_rad(float(bs[0]))
		var ox := float(bs[1])
		var oz := float(bs[2])
		var bw := float(bs[3])
		var bh := float(bs[4])
		var bend := float(bs[5])
		var tx := cos(ang)
		var tz := sin(ang)
		var bx := -tz # outward natural arch direction
		var bz := tx

		# 3-tier gracefully arched tapered ribbon (root -> lower-mid -> upper-mid -> needle tip)
		var p0l := Vector3(ox - tx * bw, 0.0, oz - tz * bw)
		var p0r := Vector3(ox + tx * bw, 0.0, oz + tz * bw)
		var p1l := Vector3(ox - tx * bw * 0.62 + bx * bend * 0.18, bh * 0.36, oz - tz * bw * 0.62 + bz * bend * 0.18)
		var p1r := Vector3(ox + tx * bw * 0.62 + bx * bend * 0.18, bh * 0.36, oz + tz * bw * 0.62 + bz * bend * 0.18)
		var p2l := Vector3(ox - tx * bw * 0.28 + bx * bend * 0.56, bh * 0.72, oz - tz * bw * 0.28 + bz * bend * 0.56)
		var p2r := Vector3(ox + tx * bw * 0.28 + bx * bend * 0.56, bh * 0.72, oz + tz * bw * 0.28 + bz * bend * 0.56)
		var p3  := Vector3(ox + bx * bend, bh * 0.96, oz + bz * bend)

		st.set_normal(Vector3(0, 1, 0))
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0l)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p0r)
		st.set_uv(Vector2(0.12, 0.64)); st.add_vertex(p1l)

		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p0r)
		st.set_uv(Vector2(0.88, 0.64)); st.add_vertex(p1r)
		st.set_uv(Vector2(0.12, 0.64)); st.add_vertex(p1l)

		st.set_uv(Vector2(0.12, 0.64)); st.add_vertex(p1l)
		st.set_uv(Vector2(0.88, 0.64)); st.add_vertex(p1r)
		st.set_uv(Vector2(0.28, 0.28)); st.add_vertex(p2l)

		st.set_uv(Vector2(0.88, 0.64)); st.add_vertex(p1r)
		st.set_uv(Vector2(0.72, 0.28)); st.add_vertex(p2r)
		st.set_uv(Vector2(0.28, 0.28)); st.add_vertex(p2l)

		st.set_uv(Vector2(0.28, 0.28)); st.add_vertex(p2l)
		st.set_uv(Vector2(0.72, 0.28)); st.add_vertex(p2r)
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(p3)

	var tuft_mesh := st.commit()
	var grass_sh := load(SHADER_GRASS) as Shader
	if grass_sh != null:
		var gmat := ShaderMaterial.new()
		gmat.shader = grass_sh
		gmat.set_shader_parameter("root_color", Color(0.18, 0.24, 0.14))
		gmat.set_shader_parameter("tip_color", Color(0.54, 0.66, 0.24))
		gmat.set_shader_parameter("wind_strength", 0.16)
		gmat.set_shader_parameter("wind_speed", 2.15)
		gmat.set_shader_parameter("fade_start", 92.0)
		gmat.set_shader_parameter("fade_end", 152.0)
		if _fog_tex != null:
			gmat.set_shader_parameter("use_fog_map", true)
			gmat.set_shader_parameter("fog_map", _fog_tex)
			gmat.set_shader_parameter("world_size", world_size)
			gmat.set_shader_parameter("fog_value_scale", 255.0)
		_grass_mat = gmat
		tuft_mesh.surface_set_material(0, gmat)
	else:
		var gmat_fb := _factory.make_comic_material(Color(0.32, 0.48, 0.20), false, Color.WHITE, false, 0.85, 0.0)
		tuft_mesh.surface_set_material(0, gmat_fb)

	# Collect initial buildings & hamlet rice paddies so wild meadow grass NEVER pokes through paddy water or floors!
	var bldg_exclusions: Array[Vector3] = [] # (x, z, excl_radius_sq)
	if sim_bridge != null and sim_bridge.has_method("GetSnapshot"):
		var init_snap: Dictionary = sim_bridge.GetSnapshot()
		var b_cnt: int = int(init_snap.get("building_count", 0))
		var b_pos: PackedVector3Array = init_snap.get("bldg_positions", PackedVector3Array())
		var b_knd: PackedInt32Array = init_snap.get("bldg_kinds", PackedInt32Array())
		for bi in range(mini(b_cnt, b_pos.size())):
			var bk: int = b_knd[bi] if bi < b_knd.size() else 0
			var bmeta: Dictionary = buildings_meta[bk] if bk >= 0 and bk < buildings_meta.size() else {}
			var brad: float = float(bmeta.get("radius", 3.0)) + 1.05
			bldg_exclusions.append(Vector3(b_pos[bi].x, b_pos[bi].z, brad * brad))

	var per_chunk_budget := int(MAX_GRASS_TOTAL / (GRASS_CHUNKS * GRASS_CHUNKS))
	var chunk_size := world_size / float(GRASS_CHUNKS)
	var half := world_size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	for cz in range(GRASS_CHUNKS):
		for cx in range(GRASS_CHUNKS):
			var x_min := -half + float(cx) * chunk_size
			var z_min := -half + float(cz) * chunk_size
			var transforms: Array[Transform3D] = []
			var colors: Array[Color] = []

			var attempts := int(per_chunk_budget * 0.95)
			for _i in range(attempts):
				if transforms.size() >= per_chunk_budget:
					break
				var anchor_x := rng.randf_range(x_min + 0.4, x_min + chunk_size - 0.4)
				var anchor_z := rng.randf_range(z_min + 0.4, z_min + chunk_size - 0.4)
				var anchor_y := sample_terrain_height(anchor_x, anchor_z)
				if anchor_y < 0.32 or anchor_y > 6.2:
					continue
				# Keep grass strictly off cobblestones/roads/sand
				var agx := clampi(int((anchor_x + half) / world_size * float(grid_size)), 0, grid_size - 1)
				var agz := clampi(int((anchor_z + half) / world_size * float(grid_size)), 0, grid_size - 1)
				var ab_idx := (agz * grid_size + agx) * 4
				if ab_idx + 3 < biome_weights.size():
					if biome_weights[ab_idx] < 105 or biome_weights[ab_idx + 2] > 48:
						continue
				# Skip wild meadow grass inside initial buildings & hamlet rice paddies!
				var inside_bldg := false
				for ex in bldg_exclusions:
					var edx := anchor_x - ex.x
					var edz := anchor_z - ex.y
					if edx * edx + edz * edz < ex.z:
						inside_bldg = true
						break
				if inside_bldg:
					continue

				# Spawn 2-3 clustered tufts per natural meadow clump for organic density!
				var clump_n := rng.randi_range(2, 3)
				for _ci in range(clump_n):
					if transforms.size() >= per_chunk_budget:
						break
					var wx := clampf(anchor_x + rng.randf_range(-0.34, 0.34), x_min + 0.2, x_min + chunk_size - 0.2)
					var wz := clampf(anchor_z + rng.randf_range(-0.34, 0.34), z_min + 0.2, z_min + chunk_size - 0.2)
					var wy := sample_terrain_height(wx, wz)
					if wy < 0.32 or wy > 6.2:
						continue
					var sc := rng.randf_range(0.76, 1.32)
					var sy := sc * rng.randf_range(0.84, 1.24)
					var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sy, sc))
					transforms.append(Transform3D(basis, Vector3(wx, wy - 0.03, wz)))

					# Spatially grouped meadow patches (warm sunlit grass + golden rapeseed & soft sakura clover!)
					var patch_gold := sin(wx * 0.075 + cos(wz * 0.065) * 1.4)
					var patch_pink := cos(wx * 0.060 - wz * 0.082)
					var r_fl := rng.randf()
					if patch_gold > 0.65 and r_fl > 0.72:
						colors.append(Color(1.0, 0.80, 0.22)) # Golden rapeseed blossoms
					elif patch_pink > 0.68 and r_fl > 0.76:
						colors.append(Color(1.0, 0.72, 0.82)) # Soft sakura clover blossoms
					else:
						var g_tint := rng.randf_range(0.88, 1.06)
						colors.append(Color(g_tint * rng.randf_range(0.92, 1.00), g_tint * rng.randf_range(0.98, 1.06), g_tint * rng.randf_range(0.82, 0.92)))

			if transforms.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = tuft_mesh
			mm.instance_count = transforms.size()
			for idx in range(transforms.size()):
				mm.set_instance_transform(idx, transforms[idx])
				mm.set_instance_color(idx, colors[idx])

			var mmi := MultiMeshInstance3D.new()
			mmi.name = "GrassChunk_%d_%d" % [cx, cz]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 158.0
			mmi.visibility_range_end_margin = 22.0
			grass_root.add_child(mmi)
			_grass_chunks.append(mmi)
			_grass_chunk_totals.append(transforms.size())


func _build_ambient_valley_details() -> void:
	var details_root := Node3D.new()
	details_root.name = "AmbientValleyLife"
	_env_root.add_child(details_root)

	var half := world_size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 8088

	# 1. Riverbank mossy pebbles & smooth stones (grounds the river shores organically!)
	var stone_mesh := SphereMesh.new()
	stone_mesh.radius = 0.26
	stone_mesh.height = 0.30
	stone_mesh.radial_segments = 7
	stone_mesh.rings = 4
	var stone_mat := _factory.make_comic_material(Color(0.45, 0.48, 0.43), false, Color.WHITE, false, 0.88, 0.04)
	stone_mat.set_shader_parameter("cavity_ink_strength", 0.22)
	stone_mat.set_shader_parameter("hatch_strength", 0.06)
	stone_mesh.material = stone_mat

	var stone_xforms: Array[Transform3D] = []
	for _i in range(5200):
		if stone_xforms.size() >= 1200:
			break
		var wx := rng.randf_range(-half + 6.0, half - 6.0)
		var wz := rng.randf_range(-half + 6.0, half - 6.0)
		var wy := sample_terrain_height(wx, wz)
		if wy >= 0.04 and wy <= 0.72:
			var s := rng.randf_range(0.55, 1.95)
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.45, 0.78), s * rng.randf_range(0.75, 1.25)))
			stone_xforms.append(Transform3D(b, Vector3(wx, wy - 0.02, wz)))

	if not stone_xforms.is_empty():
		var smm := MultiMesh.new()
		smm.transform_format = MultiMesh.TRANSFORM_3D
		smm.mesh = stone_mesh
		smm.instance_count = stone_xforms.size()
		for i in range(stone_xforms.size()):
			smm.set_instance_transform(i, stone_xforms[i])
		var smmi := MultiMeshInstance3D.new()
		smmi.name = "RiverbankStones"
		smmi.multimesh = smm
		smmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smmi.visibility_range_end = 95.0
		details_root.add_child(smmi)

	# 2. Swaying waterside reeds & tall sedge along river banks
	var reed_st := SurfaceTool.new()
	reed_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(4):
		var a := deg_to_rad(float(ri) * 90.0 + 18.0)
		var ox := cos(a) * 0.09
		var oz := sin(a) * 0.09
		var bw := 0.032
		var bh := 0.92 + float(ri % 2) * 0.24
		var tx := cos(a); var tz := sin(a)
		reed_st.set_normal(Vector3(0, 1, 0))
		reed_st.set_uv(Vector2(0.0, 1.0)); reed_st.add_vertex(Vector3(ox - tx * bw, 0.0, oz - tz * bw))
		reed_st.set_uv(Vector2(1.0, 1.0)); reed_st.add_vertex(Vector3(ox + tx * bw, 0.0, oz + tz * bw))
		reed_st.set_uv(Vector2(0.5, 0.0)); reed_st.add_vertex(Vector3(ox - tz * 0.16, bh, oz + tx * 0.16))
	var reed_mesh := reed_st.commit()
	var grass_sh := load(SHADER_GRASS) as Shader
	if grass_sh != null:
		var rmat := ShaderMaterial.new()
		rmat.shader = grass_sh
		rmat.set_shader_parameter("root_color", Color(0.22, 0.34, 0.16))
		rmat.set_shader_parameter("tip_color", Color(0.56, 0.58, 0.28))
		rmat.set_shader_parameter("wind_strength", 0.22)
		rmat.set_shader_parameter("wind_speed", 1.85)
		rmat.set_shader_parameter("fade_start", 92.0)
		rmat.set_shader_parameter("fade_end", 152.0)
		if _fog_tex != null:
			rmat.set_shader_parameter("use_fog_map", true)
			rmat.set_shader_parameter("fog_map", _fog_tex)
			rmat.set_shader_parameter("world_size", world_size)
			rmat.set_shader_parameter("fog_value_scale", 255.0)
		_reed_mat = rmat
		reed_mesh.surface_set_material(0, rmat)

	var reed_xforms: Array[Transform3D] = []
	for _i in range(7500):
		if reed_xforms.size() >= 2200:
			break
		var wx := rng.randf_range(-half + 6.0, half - 6.0)
		var wz := rng.randf_range(-half + 6.0, half - 6.0)
		var wy := sample_terrain_height(wx, wz)
		if wy >= -0.06 and wy <= 0.44:
			var gx := clampi(int((wx + half) / world_size * float(grid_size)), 0, grid_size - 1)
			var gz := clampi(int((wz + half) / world_size * float(grid_size)), 0, grid_size - 1)
			var b_idx := (gz * grid_size + gx) * 4
			if b_idx + 3 < biome_weights.size() and biome_weights[b_idx + 2] > 40:
				continue
			var s := rng.randf_range(0.75, 1.35)
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.85, 1.25), s))
			reed_xforms.append(Transform3D(b, Vector3(wx, wy - 0.05, wz)))

	if not reed_xforms.is_empty():
		var rmm := MultiMesh.new()
		rmm.transform_format = MultiMesh.TRANSFORM_3D
		rmm.use_colors = true
		rmm.mesh = reed_mesh
		rmm.instance_count = reed_xforms.size()
		for i in range(reed_xforms.size()):
			rmm.set_instance_transform(i, reed_xforms[i])
			rmm.set_instance_color(i, Color(rng.randf_range(0.88, 1.08), rng.randf_range(0.92, 1.08), rng.randf_range(0.82, 0.98)))
		var rmmi := MultiMeshInstance3D.new()
		rmmi.name = "RiverbankReeds"
		rmmi.multimesh = rmm
		rmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmmi.visibility_range_end = 158.0
		rmmi.visibility_range_end_margin = 22.0
		details_root.add_child(rmmi)

	# 3. Soaring Japanese Red-Crowned Cranes (Tsuru, 7 birds) — real sculpted prop_crane.tscn if present, else feathered curved-wing mesh!
	_build_ambient_cranes(details_root, rng)

	# Note: Flat 22x8.5m RiverMistRibbon planes intentionally removed — they intersected sloped riverbanks/roads
	# creating sharp geometric oval & straight-line seams across roads and Fog of War.
	_mist_ribbons.clear()

	# 3c. 24 True World-Space Ghost-of-Tsushima Valley Wind Streamlines gliding across the 3D terrain (ZERO camera attachment!)
	var wtex_w := 96
	var wtex_h := 16
	var wimg := Image.create(wtex_w, wtex_h, false, Image.FORMAT_RGBA8)
	for py in range(wtex_h):
		var v := (float(py) + 0.5) / float(wtex_h) * 2.0 - 1.0
		var cross_a := pow(clampf(1.0 - absf(v), 0.0, 1.0), 1.65)
		for px in range(wtex_w):
			var u := (float(px) + 0.5) / float(wtex_w)
			# Tapered calligraphic wind brushstroke: crisp bright leading head, silky curling tail!
			var head_fade := smoothstep(0.0, 0.16, u)
			var tail_fade := 1.0 - smoothstep(0.38, 1.0, u)
			var along_a := head_fade * tail_fade
			var wisp := 0.72 + 0.28 * sin(u * 18.0) * (1.0 - u * 0.4)
			var core_spark := 1.0 + 0.35 * smoothstep(0.10, 0.28, u) * (1.0 - smoothstep(0.28, 0.52, u))
			wimg.set_pixel(px, py, Color(1.0, 1.0, 1.0, clampf(cross_a * along_a * wisp * core_spark, 0.0, 1.0)))
	var wind_ribbon_tex := ImageTexture.create_from_image(wimg)

	var make_wind_ribbon_mesh := func(length: float, width: float, wave_amp: float, curl_turns: float) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 24
		for si in range(segs):
			var u0 := float(si) / float(segs)
			var u1 := float(si + 1) / float(segs)
			var z0 := (u0 - 0.5) * length
			var z1 := (u1 - 0.5) * length
			var x0 := sin(u0 * TAU * curl_turns) * wave_amp * (0.45 + 0.55 * sin(u0 * PI))
			var x1 := sin(u1 * TAU * curl_turns) * wave_amp * (0.45 + 0.55 * sin(u1 * PI))
			var y0 := sin(u0 * PI * 1.85) * (wave_amp * 0.42) + cos(u0 * TAU * curl_turns) * (wave_amp * 0.16)
			var y1 := sin(u1 * PI * 1.85) * (wave_amp * 0.42) + cos(u1 * TAU * curl_turns) * (wave_amp * 0.16)
			var hw0 := width * (0.24 + 0.76 * sin(u0 * PI))
			var hw1 := width * (0.24 + 0.76 * sin(u1 * PI))
			var tilt0 := 0.28 + 0.32 * cos(u0 * TAU * curl_turns)
			var tilt1 := 0.28 + 0.32 * cos(u1 * TAU * curl_turns)
			var a0 := Vector3(x0 - hw0 * 0.80, y0 - hw0 * tilt0, z0)
			var b0 := Vector3(x0 + hw0 * 0.80, y0 + hw0 * tilt0, z0)
			var a1 := Vector3(x1 - hw1 * 0.80, y1 - hw1 * tilt1, z1)
			var b1 := Vector3(x1 + hw1 * 0.80, y1 + hw1 * tilt1, z1)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a0)
			st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a0)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_uv(Vector2(u1, 0.0)); st.add_vertex(a1)
		return st.commit()

	var ribbon_mesh_hero: ArrayMesh = make_wind_ribbon_mesh.call(19.5, 0.25, 0.96, 1.25)
	var ribbon_mesh_mid: ArrayMesh = make_wind_ribbon_mesh.call(13.5, 0.19, 0.72, 1.45)
	var ribbon_mesh_wisp: ArrayMesh = make_wind_ribbon_mesh.call(9.2, 0.13, 0.56, 1.75)
	var w_bound := maxf(132.0, world_size * 0.5 - 12.0)
	for wi in range(24):
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rmat.albedo_texture = wind_ribbon_tex
		rmat.albedo_color = Color(0.95, 0.99, 1.0, 0.32)
		rmat.render_priority = 4
		var rnode := MeshInstance3D.new()
		rnode.name = "ValleyWindRibbon_%d" % wi
		var prof := wi % 3
		rnode.mesh = ribbon_mesh_hero if prof == 0 else (ribbon_mesh_mid if prof == 1 else ribbon_mesh_wisp)
		rnode.material_override = rmat
		rnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rnode.visibility_range_end = 220.0
		details_root.add_child(rnode)
		# Distributed across the entire 3D valley, traveling freely & curling along _wind_dir
		var wx := rng.randf_range(-w_bound, w_bound)
		var wz := rng.randf_range(-w_bound, w_bound)
		_wind_ribbons.append({
			"node": rnode,
			"mat": rmat,
			"world_pos": Vector2(wx, wz),
			"speed": rng.randf_range(10.5, 18.5),
			"phase": rng.randf_range(0.0, TAU),
			"life_phase": rng.randf_range(0.0, TAU),
			"life_freq": rng.randf_range(0.28, 0.52),
			"swerve_amp": rng.randf_range(1.2, 3.4),
			"height_off": rng.randf_range(1.25, 4.4),
			"base_alpha": rng.randf_range(0.24, 0.42),
			"profile": prof,
		})

	# 4. Lightweight pooled footstep / hoof dust puffs MultiMesh (adds grounded motion weight!)
	var dmesh := SphereMesh.new()
	dmesh.radius = 0.22; dmesh.height = 0.26; dmesh.radial_segments = 6; dmesh.rings = 4
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.vertex_color_use_as_albedo = true
	dmat.albedo_color = Color(0.86, 0.82, 0.72, 0.42)
	dmesh.material = dmat
	var dmm := MultiMesh.new()
	dmm.transform_format = MultiMesh.TRANSFORM_3D
	dmm.use_colors = true
	dmm.mesh = dmesh
	dmm.instance_count = 96
	dmm.visible_instance_count = 0
	_dust_mm = MultiMeshInstance3D.new()
	_dust_mm.name = "FootstepDustPuffs"
	_dust_mm.multimesh = dmm
	_dust_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	details_root.add_child(_dust_mm)

	# 5. Single-draw-call Independent Falling Tree Petals / Leaves MultiMesh (ambient canopy shedding + chop bursts!)
	var leaf_tex := _make_falling_petal_tex(48)
	var leaf_quad := QuadMesh.new()
	leaf_quad.size = Vector2(0.24, 0.28)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	leaf_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf_mat.albedo_texture = leaf_tex
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.render_priority = 4
	leaf_quad.material = leaf_mat

	var lmm := MultiMesh.new()
	lmm.transform_format = MultiMesh.TRANSFORM_3D
	lmm.use_colors = true
	lmm.mesh = leaf_quad
	lmm.instance_count = 520
	lmm.visible_instance_count = 0
	_falling_leaves_mm = MultiMeshInstance3D.new()
	_falling_leaves_mm.name = "IndependentFallingTreeLeaves"
	_falling_leaves_mm.multimesh = lmm
	_falling_leaves_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leaf_half := maxf(165.0, world_size * 0.5 + 24.0)
	_falling_leaves_mm.custom_aabb = AABB(Vector3(-leaf_half, -8.0, -leaf_half), Vector3(leaf_half * 2.0, 54.0, leaf_half * 2.0))
	details_root.add_child(_falling_leaves_mm)


func _make_falling_petal_tex(res: int) -> ImageTexture:
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	for py in range(res):
		var ny := (float(py) + 0.5 - half) / half
		for px in range(res):
			var nx := (float(px) + 0.5 - half) / half
			# Graceful notched Japanese sakura / momiji petal teardrop silhouette
			var r_oval := sqrt(nx * nx * 1.65 + pow(ny + 0.08, 2.0) * 1.12)
			var notch := 0.24 * exp(-nx * nx * 18.0) * smoothstep(-0.2, -0.88, ny)
			var d := r_oval + notch - 0.84
			if d > 0.08:
				continue
			var a := 1.0 - smoothstep(-0.06, 0.08, d)
			var vein := 0.90 + 0.10 * (1.0 - smoothstep(0.0, 0.26, absf(nx)))
			var tip_hi := 0.86 + 0.14 * smoothstep(-0.6, 0.7, -ny)
			var lum := clampf(vein * tip_hi, 0.78, 1.0)
			img.set_pixel(px, py, Color(lum, lum, lum, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _spawn_falling_leaf(pos: Vector3, col: Color, vel: Vector3, life: float, leaf_scale: float = 1.0) -> void:
	if _falling_leaves_mm == null:
		return
	if _falling_leaves.size() >= 520:
		_falling_leaves.pop_front()
	var ground_y := maxf(0.16, sample_terrain_height(pos.x, pos.z)) + 0.045
	_falling_leaves.append({
		"pos": pos,
		"vel": vel,
		"col": col,
		"age": 0.0,
		"life": life,
		"scale": leaf_scale,
		"rot": Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU)),
		"spin": Vector3(randf_range(-2.6, 2.6), randf_range(-3.2, 3.2), randf_range(-2.2, 2.2)),
		"sway_phase": randf_range(0.0, TAU),
		"sway_freq": randf_range(2.2, 3.8),
		"sway_amp": randf_range(0.65, 1.35),
		"ground_y": ground_y,
		"landed": false,
	})


func _build_ambient_cranes(details_root: Node3D, rng: RandomNumberGenerator) -> void:
	const CRANE_SCENE_PATH := "res://assets/scenes/nature_props/prop_crane.tscn"
	if ResourceLoader.exists(CRANE_SCENE_PATH):
		var crane_packed := ResourceLoader.load(CRANE_SCENE_PATH) as PackedScene
		if crane_packed != null:
			for ci in range(7):
				var croot := crane_packed.instantiate() as Node3D
				if croot == null:
					continue
				croot.name = "ValleyCrane_%d" % ci
				croot.scale = Vector3.ONE * rng.randf_range(0.95, 1.25)
				var cap: AnimationPlayer = null
				var stack: Array[Node] = [croot]
				while not stack.is_empty():
					var cur: Node = stack.pop_back()
					if cur is MeshInstance3D:
						(cur as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif cur is AnimationPlayer and cap == null:
						cap = cur as AnimationPlayer
					elif cur is AnimationTree:
						(cur as AnimationTree).active = false
					for ch in cur.get_children():
						stack.append(ch)
				details_root.add_child(croot)
				if cap != null:
					var fly_clip := "Fly" if cap.has_animation("Fly") else (cap.get_animation_list()[0] if not cap.get_animation_list().is_empty() else "")
					if not fly_clip.is_empty():
						var anim := cap.get_animation(fly_clip)
						if anim != null:
							anim.loop_mode = Animation.LOOP_LINEAR
						cap.play(fly_clip)
						if anim != null and anim.length > 0.1:
							cap.seek(fmod(float(ci) * 0.43, anim.length), true)
						cap.speed_scale = rng.randf_range(0.88, 1.16)
				_cranes.append({
					"node": croot, "wl": null, "wr": null, "has_anim_clip": true,
					"center": Vector3(rng.randf_range(-78.0, 78.0), rng.randf_range(24.0, 35.0), rng.randf_range(-78.0, 78.0)),
					"radius": rng.randf_range(30.0, 66.0),
					"speed": rng.randf_range(0.13, 0.21) * (1.0 if ci % 2 == 0 else -1.0),
					"phase": rng.randf_range(0.0, TAU),
					"flap_speed": rng.randf_range(3.6, 4.8),
				})
			return

	# Sleek sculpted feathered Red-Crowned Crane (Tsuru) fallback — tapered curved airfoil wings, S-neck, pointed beak (ZERO boxes!)
	var crane_mat := _factory.make_comic_material(Color(0.98, 0.96, 0.93), false, Color.WHITE, false, 0.88, 0.0)
	var tip_mat := _factory.make_comic_material(Color(0.09, 0.09, 0.13), false, Color.WHITE, false, 0.88, 0.0)
	var crown_mat := _factory.make_comic_material(Color(0.92, 0.14, 0.12), false, Color.WHITE, false, 0.85, 0.0)
	var beak_mat := _factory.make_comic_material(Color(0.76, 0.62, 0.26), false, Color.WHITE, false, 0.85, 0.0)

	# 1. Aerodynamic teardrop torso + graceful S-curved neck + head
	var body_st := SurfaceTool.new()
	body_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var torso := SphereMesh.new(); torso.radius = 0.16; torso.height = 0.96; torso.radial_segments = 10; torso.rings = 6
	body_st.append_from(torso, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)).scaled(Vector3(1.0, 1.0, 0.78)), Vector3(0.0, 0.0, 0.02)))
	var neck_a := CylinderMesh.new(); neck_a.top_radius = 0.058; neck_a.bottom_radius = 0.092; neck_a.height = 0.36; neck_a.radial_segments = 8
	body_st.append_from(neck_a, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(78.0)), Vector3(0.0, 0.05, 0.56)))
	var neck_b := CylinderMesh.new(); neck_b.top_radius = 0.044; neck_b.bottom_radius = 0.058; neck_b.height = 0.38; neck_b.radial_segments = 8
	body_st.append_from(neck_b, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(94.0)), Vector3(0.0, 0.09, 0.90)))
	var head := SphereMesh.new(); head.radius = 0.068; head.height = 0.15; head.radial_segments = 8; head.rings = 5
	body_st.append_from(head, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3(0.0, 0.09, 1.12)))
	body_st.generate_normals()
	var crane_body_mesh := body_st.commit()
	crane_body_mesh.surface_set_material(0, crane_mat)

	# Surface 1: Vermilion red crown cap
	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cr_sph := SphereMesh.new(); cr_sph.radius = 0.052; cr_sph.height = 0.07; cr_sph.radial_segments = 8; cr_sph.rings = 4
	crown_st.append_from(cr_sph, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.145, 1.11)))
	crown_st.generate_normals()
	crown_st.commit(crane_body_mesh)
	crane_body_mesh.surface_set_material(1, crown_mat)

	# Surface 2: Slender pointed beak
	var beak_st := SurfaceTool.new()
	beak_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bk := CylinderMesh.new(); bk.top_radius = 0.004; bk.bottom_radius = 0.028; bk.height = 0.28; bk.radial_segments = 6
	beak_st.append_from(bk, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(92.0)), Vector3(0.0, 0.08, 1.32)))
	beak_st.generate_normals()
	beak_st.commit(crane_body_mesh)
	crane_body_mesh.surface_set_material(2, beak_mat)

	# Surface 3: Charcoal tail plumes + twin trailing slender legs
	var tail_st := SurfaceTool.new()
	tail_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tail_cone := CylinderMesh.new(); tail_cone.top_radius = 0.12; tail_cone.bottom_radius = 0.03; tail_cone.height = 0.42; tail_cone.radial_segments = 7
	tail_st.append_from(tail_cone, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)).scaled(Vector3(1.15, 1.0, 0.32)), Vector3(0.0, 0.01, -0.58)))
	for leg_x in [-0.045, 0.045]:
		var leg := CylinderMesh.new(); leg.top_radius = 0.016; leg.bottom_radius = 0.011; leg.height = 0.78; leg.radial_segments = 5
		tail_st.append_from(leg, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(93.0)), Vector3(leg_x, -0.04, -0.82)))
	tail_st.generate_normals()
	tail_st.commit(crane_body_mesh)
	crane_body_mesh.surface_set_material(3, tip_mat)

	# 2. Tapered cambered multi-segment curved feathered wings (white covert arch + black splayed primary feathers)
	var make_feathered_wing := func(side_sign: float) -> ArrayMesh:
		var stations := [
			# [span_x, camber_y, lead_z, trail_z, thick]
			[0.04, 0.01, 0.24, -0.34, 0.045],
			[0.36, 0.09, 0.28, -0.32, 0.036],
			[0.74, 0.13, 0.22, -0.28, 0.026],
			[1.12, 0.08, 0.08, -0.26, 0.018],
			[1.46, -0.02, -0.08, -0.30, 0.012],
			[1.76, -0.09, -0.24, -0.36, 0.008],
		]
		var add_segment := func(st: SurfaceTool, a: Array, b: Array) -> void:
			var x0 := side_sign * float(a[0]); var y0 := float(a[1]); var lz0 := float(a[2]); var tz0 := float(a[3]); var th0 := float(a[4])
			var x1 := side_sign * float(b[0]); var y1 := float(b[1]); var lz1 := float(b[2]); var tz1 := float(b[3]); var th1 := float(b[4])
			var a_lt := Vector3(x0, y0 + th0, lz0); var a_tt := Vector3(x0, y0 + th0 * 0.3, tz0)
			var b_lt := Vector3(x1, y1 + th1, lz1); var b_tt := Vector3(x1, y1 + th1 * 0.3, tz1)
			var a_lb := Vector3(x0, y0 - th0 * 0.5, lz0); var a_tb := Vector3(x0, y0 - th0 * 0.2, tz0)
			var b_lb := Vector3(x1, y1 - th1 * 0.5, lz1); var b_tb := Vector3(x1, y1 - th1 * 0.2, tz1)
			# Upper camber surface
			st.add_vertex(a_lt); st.add_vertex(b_lt); st.add_vertex(a_tt)
			st.add_vertex(b_lt); st.add_vertex(b_tt); st.add_vertex(a_tt)
			# Lower camber surface
			st.add_vertex(a_lb); st.add_vertex(a_tb); st.add_vertex(b_lb)
			st.add_vertex(b_lb); st.add_vertex(a_tb); st.add_vertex(b_tb)
			# Leading edge cap
			st.add_vertex(a_lt); st.add_vertex(a_lb); st.add_vertex(b_lt)
			st.add_vertex(b_lt); st.add_vertex(a_lb); st.add_vertex(b_lb)

		# White inner-to-mid feathered arch (stations 0..3)
		var wst := SurfaceTool.new()
		wst.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(3):
			add_segment.call(wst, stations[i], stations[i + 1])
		wst.generate_normals()
		var wm := wst.commit()
		wm.surface_set_material(0, crane_mat)

		# Charcoal-black outer swept primaries + 3 splayed feather tip plumes (stations 3..5)
		var pst := SurfaceTool.new()
		pst.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(3, stations.size() - 1):
			add_segment.call(pst, stations[i], stations[i + 1])
		for fi in range(3):
			var f_off := float(fi) * 0.085
			var fx0 := side_sign * (1.68 + float(fi) * 0.03)
			var fx1 := side_sign * (1.98 - float(fi) * 0.07)
			var fy0 := -0.08 - float(fi) * 0.015
			var fy1 := -0.11 - float(fi) * 0.02
			var fz0 := -0.22 - f_off
			var fz1 := -0.34 - f_off * 1.15
			pst.add_vertex(Vector3(fx0, fy0 + 0.006, fz0 + 0.03))
			pst.add_vertex(Vector3(fx1, fy1, fz1))
			pst.add_vertex(Vector3(fx0, fy0 - 0.004, fz0 - 0.03))
		pst.generate_normals()
		pst.commit(wm)
		wm.surface_set_material(1, tip_mat)
		return wm

	var wing_l_mesh: ArrayMesh = make_feathered_wing.call(-1.0)
	var wing_r_mesh: ArrayMesh = make_feathered_wing.call(1.0)

	for ci in range(7):
		var croot := Node3D.new()
		croot.name = "ValleyCrane_%d" % ci
		var body := MeshInstance3D.new()
		body.mesh = crane_body_mesh
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		croot.add_child(body)

		var wl := Node3D.new(); wl.position = Vector3(-0.08, 0.04, 0.02)
		var wl_mi := MeshInstance3D.new()
		wl_mi.mesh = wing_l_mesh
		wl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wl.add_child(wl_mi)
		croot.add_child(wl)

		var wr := Node3D.new(); wr.position = Vector3(0.08, 0.04, 0.02)
		var wr_mi := MeshInstance3D.new()
		wr_mi.mesh = wing_r_mesh
		wr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wr.add_child(wr_mi)
		croot.add_child(wr)

		details_root.add_child(croot)
		_cranes.append({
			"node": croot, "wl": wl, "wr": wr, "has_anim_clip": false,
			"center": Vector3(rng.randf_range(-74.0, 74.0), rng.randf_range(24.0, 35.0), rng.randf_range(-74.0, 74.0)),
			"radius": rng.randf_range(30.0, 64.0),
			"speed": rng.randf_range(0.13, 0.21) * (1.0 if ci % 2 == 0 else -1.0),
			"phase": rng.randf_range(0.0, TAU),
			"flap_speed": rng.randf_range(3.6, 4.9),
		})


func _build_sakura_petals() -> void:
	# Poetic, airy Miyazaki drifting sakura petals (750 max on Ultra — graceful film atmosphere, never confetti clutter!)
	_sakura_particles = GPUParticles3D.new()
	_sakura_particles.name = "SakuraPetalsMiyazaki"
	_sakura_particles.amount = 750
	_sakura_particles.lifetime = 10.5
	_sakura_particles.preprocess = 3.0
	_sakura_particles.visibility_aabb = AABB(Vector3(-155, -2, -155), Vector3(310, 34, 310))
	_sakura_particles.position = Vector3(0.0, 14.5, 0.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(135.0, 4.5, 135.0)
	pmat.direction = Vector3(0.85, -0.34, 0.35)
	pmat.spread = 32.0
	pmat.initial_velocity_min = 1.6
	pmat.initial_velocity_max = 3.6
	pmat.gravity = Vector3(0.55, -0.82, 0.25)
	pmat.turbulence_enabled = true
	pmat.turbulence_noise_strength = 1.35
	pmat.turbulence_noise_scale = 3.6
	pmat.angular_velocity_min = -165.0
	pmat.angular_velocity_max = 165.0
	pmat.scale_min = 0.78
	pmat.scale_max = 1.18
	pmat.color = Color(1.0, 0.78, 0.88, 0.88)
	pmat.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pmat.collision_bounce = 0.22
	_sakura_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.18)
	var petal_sh := load("res://shaders/sakura_petal.gdshader") as Shader
	if petal_sh != null:
		var smat := ShaderMaterial.new()
		smat.shader = petal_sh
		smat.render_priority = 4
		if _fog_tex != null:
			smat.set_shader_parameter("use_fog_map", true)
			smat.set_shader_parameter("fog_map", _fog_tex)
			smat.set_shader_parameter("world_size", world_size)
			smat.set_shader_parameter("fog_value_scale", 255.0)
		_sakura_petal_mat = smat
		quad.material = smat
	else:
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		dmat.render_priority = 4
		dmat.albedo_color = Color(1.0, 0.78, 0.88, 0.85)
		quad.material = dmat
	_sakura_particles.draw_pass_1 = quad
	_env_root.add_child(_sakura_particles)

	# Ground bounce collider for drifting foliage leaves & petals
	var col := GPUParticlesCollisionBox3D.new()
	col.name = "SakuraFloorCollision"
	col.size = Vector3(310.0, 1.0, 310.0)
	col.position = Vector3(0.0, -0.2, 0.0)
	_env_root.add_child(col)

	# 2. Sibling Red Japanese Maple (Momiji) leaves (tasteful & sparse ~110 on Ultra, 1 draw call!)
	var maple_tex := _make_maple_leaf_tex(64)
	_maple_particles = GPUParticles3D.new()
	_maple_particles.name = "MomijiMapleLeaves"
	_maple_particles.amount = 110
	_maple_particles.lifetime = 11.5
	_maple_particles.preprocess = 3.0
	_maple_particles.visibility_aabb = AABB(Vector3(-155, -2, -155), Vector3(310, 32, 310))
	_maple_particles.position = Vector3(0.0, 14.5, 0.0)
	_maple_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mpm := ParticleProcessMaterial.new()
	mpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mpm.emission_box_extents = Vector3(135.0, 4.5, 135.0)
	mpm.direction = Vector3(0.88, -0.34, 0.42)
	mpm.spread = 34.0
	mpm.initial_velocity_min = 1.5
	mpm.initial_velocity_max = 3.4
	mpm.gravity = Vector3(0.62, -0.95, 0.30)
	mpm.turbulence_enabled = true
	mpm.turbulence_noise_strength = 1.45
	mpm.turbulence_noise_scale = 3.4
	mpm.angular_velocity_min = -195.0
	mpm.angular_velocity_max = 195.0
	mpm.scale_min = 0.65
	mpm.scale_max = 1.05
	mpm.color = Color(0.95, 0.24, 0.14)
	mpm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	mpm.collision_bounce = 0.20
	_maple_particles.process_material = mpm

	var mquad := QuadMesh.new()
	mquad.size = Vector2(0.20, 0.20)
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmat.albedo_texture = maple_tex
	mmat.vertex_color_use_as_albedo = true
	mquad.material = mmat
	_maple_particles.draw_pass_1 = mquad
	# Disabled global map-wide box emitter so maple leaves NEVER float over unexplored Fog of War;
	# per-tree IndependentFallingTreeLeaves MultiMesh sheds authentic leaves strictly from explored canopies!
	_maple_particles.emitting = false
	_maple_particles.visible = false
	_env_root.add_child(_maple_particles)

	# 3. Sibling Jade Bamboo leaves (tasteful & sparse ~85 on Ultra, 1 draw call!)
	var bamboo_tex := _make_bamboo_leaf_tex(64)
	_bamboo_particles = GPUParticles3D.new()
	_bamboo_particles.name = "BambooLeaves"
	_bamboo_particles.amount = 85
	_bamboo_particles.lifetime = 10.5
	_bamboo_particles.preprocess = 3.0
	_bamboo_particles.visibility_aabb = AABB(Vector3(-155, -2, -155), Vector3(310, 32, 310))
	_bamboo_particles.position = Vector3(0.0, 13.5, 0.0)
	_bamboo_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var bpm := ParticleProcessMaterial.new()
	bpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	bpm.emission_box_extents = Vector3(135.0, 4.2, 135.0)
	bpm.direction = Vector3(0.92, -0.30, 0.46)
	bpm.spread = 28.0
	bpm.initial_velocity_min = 1.9
	bpm.initial_velocity_max = 4.0
	bpm.gravity = Vector3(0.75, -0.82, 0.35)
	bpm.turbulence_enabled = true
	bpm.turbulence_noise_strength = 1.25
	bpm.turbulence_noise_scale = 3.6
	bpm.angular_velocity_min = -135.0
	bpm.angular_velocity_max = 135.0
	bpm.scale_min = 0.62
	bpm.scale_max = 1.02
	bpm.color = Color(0.28, 0.78, 0.36)
	bpm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	bpm.collision_bounce = 0.18
	_bamboo_particles.process_material = bpm

	var bquad := QuadMesh.new()
	bquad.size = Vector2(0.10, 0.26)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmat.albedo_texture = bamboo_tex
	bmat.vertex_color_use_as_albedo = true
	bquad.material = bmat
	_bamboo_particles.draw_pass_1 = bquad
	_bamboo_particles.emitting = false
	_bamboo_particles.visible = false
	_env_root.add_child(_bamboo_particles)


func _make_maple_leaf_tex(res: int) -> ImageTexture:
	# Procedurally painted symmetric 5-lobed Japanese Momiji autumn maple leaf (SDF star + stem)
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	var origin := Vector2(0.0, 0.24)
	# 5 radiating maple fingers: center crown, 2 upper-side lobes, 2 lower-side lobes
	var lobes := [
		[Vector2(0.0, -1.0), 0.96, 0.21],
		[Vector2(-0.62, -0.78).normalized(), 0.86, 0.18],
		[Vector2(0.62, -0.78).normalized(), 0.86, 0.18],
		[Vector2(-0.96, -0.24).normalized(), 0.66, 0.14],
		[Vector2(0.96, -0.24).normalized(), 0.66, 0.14],
	]
	for py in range(res):
		var ny := (float(py) + 0.5 - half) / half
		for px in range(res):
			var nx := (float(px) + 0.5 - half) / half
			var p := Vector2(nx, ny) - origin
			var min_d := p.length() - 0.16 # palm core
			for lb in lobes:
				var dir: Vector2 = lb[0]
				var llen: float = float(lb[1])
				var lwid: float = float(lb[2])
				var proj := clampf(p.dot(dir), 0.0, llen)
				var u := proj / llen
				var perp := (p - dir * proj).length()
				var half_w := lwid * sin(pow(u, 0.72) * PI) * (1.0 - 0.22 * u)
				var dl := perp - half_w
				if u <= 0.01 or u >= 0.99:
					dl = maxf(dl, (p - dir * proj).length() - 0.025)
				min_d = minf(min_d, dl)
			# Delicate bottom stem
			if ny >= 0.22 and ny <= 0.78 and absf(nx) < 0.055:
				min_d = minf(min_d, absf(nx) - 0.032)
			if min_d > 0.035:
				continue
			var a := 1.0 - smoothstep(-0.02, 0.035, min_d)
			var rim := smoothstep(-0.055, -0.005, min_d)
			var tip_t := clampf(p.length() / 0.92, 0.0, 1.0)
			var cr := lerpf(lerpf(1.0, 0.86, tip_t), 0.22, rim * 0.45)
			var cg := lerpf(lerpf(0.42, 0.14, tip_t), 0.05, rim * 0.45)
			var cb := lerpf(lerpf(0.12, 0.08, tip_t), 0.05, rim * 0.45)
			img.set_pixel(px, py, Color(cr, cg, cb, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_bamboo_leaf_tex(res: int) -> ImageTexture:
	# Procedurally painted slender jade-emerald Japanese bamboo blade leaf
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	for py in range(res):
		var ny := (float(py) + 0.5 - half) / half
		var t := clampf((ny + 0.92) / 1.84, 0.0, 1.0)
		var width := sin(pow(t, 0.85) * PI) * 0.44
		for px in range(res):
			var nx := (float(px) + 0.5 - half) / half
			var bend := sin(t * PI) * 0.08
			var d := absf(nx - bend) - width
			if d > 0.04 or absf(ny) > 0.94:
				continue
			var a := 1.0 - smoothstep(-0.02, 0.04, d)
			var vein := exp(-absf(nx - bend) * 14.0) * 0.14
			var rim := smoothstep(-0.06, 0.0, d)
			var cr := lerpf(0.24 + vein, 0.08, rim * 0.5)
			var cg := lerpf(0.76 + vein, 0.24, rim * 0.5)
			var cb := lerpf(0.32 + vein * 0.5, 0.12, rim * 0.5)
			img.set_pixel(px, py, Color(cr, cg, cb, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_night_fireflies() -> void:
	_fireflies = GPUParticles3D.new()
	_fireflies.name = "KaguraFireflies"
	_fireflies.amount = 420
	_fireflies.lifetime = 6.5
	_fireflies.visibility_aabb = AABB(Vector3(-140, 0, -140), Vector3(280, 16, 280))
	_fireflies.position = Vector3(0.0, 3.2, 0.0)
	_fireflies.emitting = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(120.0, 2.8, 120.0)
	pm.gravity = Vector3(0.0, 0.10, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.6
	pm.scale_min = 0.65
	pm.scale_max = 1.35
	pm.color = Color(1.0, 0.92, 0.44)
	_fireflies.process_material = pm

	# Smooth circular radial-glow firefly orb texture (ZERO square quads!)
	var fsz := 32
	var fimg := Image.create(fsz, fsz, false, Image.FORMAT_RGBA8)
	var fhalf := float(fsz) * 0.5
	for py in range(fsz):
		var dy := (float(py) + 0.5 - fhalf) / fhalf
		for px in range(fsz):
			var dx := (float(px) + 0.5 - fhalf) / fhalf
			var r := sqrt(dx * dx + dy * dy)
			var core := exp(-r * r * 11.0)
			var halo := pow(clampf(1.0 - r, 0.0, 1.0), 2.2) * 0.55
			var a := clampf(core + halo, 0.0, 1.0) * (1.0 - smoothstep(0.86, 1.0, r))
			var cr := lerpf(1.0, 1.0, core)
			var cg := lerpf(0.84, 0.99, core)
			var cb := lerpf(0.28, 0.78, core)
			fimg.set_pixel(px, py, Color(cr, cg, cb, a))
	var ftex := ImageTexture.create_from_image(fimg)

	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.28)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.albedo_texture = ftex
	qm.albedo_color = Color(1.0, 0.95, 0.55, 1.0)
	qm.emission_enabled = true
	qm.emission = Color(1.0, 0.88, 0.36)
	qm.emission_energy_multiplier = 2.8
	q.material = qm
	_fireflies.draw_pass_1 = q
	_env_root.add_child(_fireflies)


# =============================================================================
# 5. Batched MultiMeshes (Resources, Projectiles, Selection Rings, HP Bars)
# =============================================================================

const RES_CHUNKS := 4

func _build_resource_multimeshes() -> void:
	var res_root := Node3D.new()
	res_root.name = "BatchedResources"
	_env_root.add_child(res_root)

	# NatureKind 0..6: TreeSakura, TreeBamboo, TreeMaple, TreePine, GoldMine, StoneMine, BerryBush
	# 4x4 spatial chunks + LOD2 close / LOD3 far (generous caps support 1200+ dense forest trees & 40+ mines!)
	var specs := {
		0: { "prefab": "tree_sakura", "col": Color(1.0, 0.68, 0.80), "shape": "tree", "cap": 120, "chunked": true },
		1: { "prefab": "tree_bamboo", "col": Color(0.24, 0.68, 0.30), "shape": "bamboo", "cap": 120, "chunked": true },
		2: { "prefab": "tree_maple",  "col": Color(0.90, 0.24, 0.14), "shape": "tree", "cap": 120, "chunked": true },
		3: { "prefab": "tree_pine",   "col": Color(0.14, 0.42, 0.24), "shape": "pine", "cap": 120, "chunked": true },
		4: { "prefab": "res_gold_mine",  "col": Color(0.98, 0.78, 0.20), "shape": "rock", "cap": 96, "chunked": false },
		5: { "prefab": "res_stone_mine", "col": Color(0.56, 0.60, 0.68), "shape": "rock", "cap": 80, "chunked": false },
		6: { "prefab": "res_berry_bush", "col": Color(0.84, 0.18, 0.36), "shape": "bush", "cap": 112, "chunked": false },
	}

	var half := world_size * 0.5
	var csize := world_size / float(RES_CHUNKS)

	for kind_i in specs.keys():
		var sp: Dictionary = specs[kind_i]
		var is_chunked: bool = bool(sp["chunked"])
		var cap: int = int(sp["cap"])
		_res_cap[kind_i] = cap

		if is_chunked:
			var mesh_close := _extract_prefab_mesh_or_fallback(str(sp["prefab"]), str(sp["shape"]), sp["col"], "_LOD2")
			var mesh_far := _extract_prefab_mesh_or_fallback(str(sp["prefab"]), str(sp["shape"]), sp["col"], "_LOD3")
			var chunk_list: Array = []
			for cz in range(RES_CHUNKS):
				for cx in range(RES_CHUNKS):
					var box_aabb := AABB(Vector3(-half + float(cx) * csize - 4.0, -4.0, -half + float(cz) * csize - 4.0), Vector3(csize + 8.0, 26.0, csize + 8.0))
					var mm_c := MultiMesh.new()
					mm_c.transform_format = MultiMesh.TRANSFORM_3D
					mm_c.use_custom_data = true
					mm_c.mesh = mesh_close
					mm_c.instance_count = cap
					mm_c.visible_instance_count = 0
					var mmi_c := MultiMeshInstance3D.new()
					mmi_c.name = "ResClose_%d_%d_%d" % [kind_i, cx, cz]
					mmi_c.multimesh = mm_c
					mmi_c.custom_aabb = box_aabb
					mmi_c.visibility_range_begin = 0.0
					mmi_c.visibility_range_end = 78.0
					mmi_c.visibility_range_begin_margin = 0.0
					mmi_c.visibility_range_end_margin = 0.0
					mmi_c.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					mmi_c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					res_root.add_child(mmi_c)

					var mm_f := MultiMesh.new()
					mm_f.transform_format = MultiMesh.TRANSFORM_3D
					mm_f.use_custom_data = true
					mm_f.mesh = mesh_far
					mm_f.instance_count = cap
					mm_f.visible_instance_count = 0
					var mmi_f := MultiMeshInstance3D.new()
					mmi_f.name = "ResFar_%d_%d_%d" % [kind_i, cx, cz]
					mmi_f.multimesh = mm_f
					mmi_f.custom_aabb = box_aabb
					mmi_f.visibility_range_begin = 78.0
					mmi_f.visibility_range_begin_margin = 0.0
					mmi_f.visibility_range_end = 340.0
					mmi_f.visibility_range_end_margin = 0.0
					mmi_f.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					mmi_f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					res_root.add_child(mmi_f)

					chunk_list.append([mmi_c, mmi_f])
			_res_multimeshes[kind_i] = chunk_list
		else:
			var mesh := _extract_prefab_mesh_or_fallback(str(sp["prefab"]), str(sp["shape"]), sp["col"], "_LOD2")
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = cap
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "ResMultiMesh_%d" % kind_i
			mmi.multimesh = mm
			mmi.visibility_range_begin = 0.0
			mmi.visibility_range_end = 250.0
			mmi.visibility_range_begin_margin = 0.0
			mmi.visibility_range_end_margin = 0.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			res_root.add_child(mmi)
			_res_multimeshes[kind_i] = mmi


func _extract_prefab_mesh_or_fallback(prefab_name: String, shape: String, col: Color, prefer_suffix: String = "_LOD2") -> Mesh:
	var packed := _factory.find_prefab(prefab_name)
	if packed != null:
		var inst := packed.instantiate()
		# Combine ALL matching sub-parts (e.g. Trunk + Blossom Canopy) at requested LOD with their materials!
		var buckets := { "_LOD3": [], "_LOD2": [], "_LOD1": [], "_LOD0": [], "_ANY": [] }
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
				var mi := cur as MeshInstance3D
				var mn := mi.name
				if mn.ends_with("_LOD3"):
					(buckets["_LOD3"] as Array).append(mi)
				elif mn.ends_with("_LOD2"):
					(buckets["_LOD2"] as Array).append(mi)
				elif mn.ends_with("_LOD1"):
					(buckets["_LOD1"] as Array).append(mi)
				elif mn.ends_with("_LOD0"):
					(buckets["_LOD0"] as Array).append(mi)
				else:
					(buckets["_ANY"] as Array).append(mi)
			for ch in cur.get_children():
				stack.append(ch)

		var chosen: Array = buckets.get(prefer_suffix, [])
		if chosen.is_empty():
			chosen = buckets["_LOD2"]
		if chosen.is_empty():
			chosen = buckets["_LOD1"]
		if chosen.is_empty():
			chosen = buckets["_LOD3"]
		if chosen.is_empty():
			chosen = buckets["_LOD0"]
		if chosen.is_empty():
			chosen = buckets["_ANY"]

		if not chosen.is_empty():
			var combined := ArrayMesh.new()
			for mi_var in chosen:
				var mi: MeshInstance3D = mi_var
				var src_mesh: Mesh = mi.mesh
				var strip_bamboo_mound := (prefab_name == "tree_bamboo" and mi.name == "Bamboo_Culms")
				for s in range(src_mesh.get_surface_count()):
					var arrs := src_mesh.surface_get_arrays(s)
					if arrs.is_empty():
						continue
					# Clean up Bamboo Base Ring Artifact: filter out the 30 flat green mound ring tris (max_y <= 0.24)
					# and root stalks cleanly -0.09m into the valley earth!
					if strip_bamboo_mound:
						arrs = _strip_bamboo_base_ring(arrs)
					var surf_idx := combined.get_surface_count()
					combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
					var mat := mi.get_active_material(s)
					if mat != null:
						# Preserve bold Vagabond/Okami Sumi-e ink hulls on close-up _LOD2 trees & ALL resource outcrops!
						# Only strip inverted-hull next_pass on distant >100m _LOD3 forest canopies to keep GPU fast.
						var is_tree_prefab := prefab_name.begins_with("tree_")
						if mat is ShaderMaterial:
							var smat := mat.duplicate() as ShaderMaterial
							if prefer_suffix == "_LOD3" and smat.next_pass != null:
								smat.next_pass = null
							if is_tree_prefab:
								smat.set_shader_parameter("allow_chop_shake", true)
								if smat.next_pass is ShaderMaterial:
									var np := (smat.next_pass as ShaderMaterial).duplicate() as ShaderMaterial
									np.set_shader_parameter("allow_chop_shake", true)
									smat.next_pass = np
							mat = smat
						combined.surface_set_material(surf_idx, mat)
			inst.free()
			if combined.get_surface_count() > 0:
				return combined
		else:
			inst.free()

	var is_foliage := shape == "tree" or shape == "bamboo" or shape == "pine" or shape == "bush"
	var mat := _factory.make_comic_material(col, false, Color.WHITE, false, 0.72, 0.05 if is_foliage else 0.35, col if col.r > 0.9 and col.g > 0.7 and shape == "rock" else Color.BLACK, 0.45 if shape == "rock" and col.r > 0.9 else 0.0)
	if is_foliage:
		mat.set_shader_parameter("wind_sway", true)
		mat.set_shader_parameter("wind_amp", 0.05)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if shape == "tree" or shape == "pine":
		# Stylized Japanese tree (trunk + broad crown)
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.20; cyl.bottom_radius = 0.32; cyl.height = 2.6; cyl.radial_segments = 6
		st.append_from(cyl, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)))
		var crown := SphereMesh.new()
		crown.radius = 2.15 if shape == "tree" else 1.55
		crown.height = 2.4 if shape == "tree" else 3.8
		crown.radial_segments = 10; crown.rings = 6
		st.append_from(crown, 0, Transform3D(Basis.IDENTITY, Vector3(0, 3.2, 0)))
	elif shape == "bamboo":
		for off in [Vector3(-0.35, 0, -0.2), Vector3(0.32, 0, 0.25), Vector3(0.0, 0, 0.0)]:
			var stalk := CylinderMesh.new()
			stalk.top_radius = 0.09; stalk.bottom_radius = 0.12; stalk.height = 5.2; stalk.radial_segments = 6
			st.append_from(stalk, 0, Transform3D(Basis.IDENTITY, off + Vector3(0, 2.6, 0)))
	elif shape == "rock":
		var rock := SphereMesh.new()
		rock.radius = 1.65; rock.height = 2.0; rock.radial_segments = 8; rock.rings = 5
		st.append_from(rock, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.75, 0)))
	else:
		var bush := SphereMesh.new()
		bush.radius = 1.05; bush.height = 1.35; bush.radial_segments = 8; bush.rings = 5
		st.append_from(bush, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.62, 0)))

	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, mat)
	return m


func _strip_bamboo_base_ring(src_arrs: Array) -> Array:
	var arrs := src_arrs.duplicate()
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return arrs
	var indices: Variant = arrs[Mesh.ARRAY_INDEX]
	if indices is PackedInt32Array and (indices as PackedInt32Array).size() >= 3:
		var idx_arr: PackedInt32Array = indices as PackedInt32Array
		var kept := PackedInt32Array()
		for ti in range(0, idx_arr.size() - 2, 3):
			var a := idx_arr[ti]
			var b := idx_arr[ti + 1]
			var c := idx_arr[ti + 2]
			var max_y := maxf(verts[a].y, maxf(verts[b].y, verts[c].y))
			if max_y <= 0.24:
				continue
			kept.append(a)
			kept.append(b)
			kept.append(c)
		if kept.size() >= 3:
			arrs[Mesh.ARRAY_INDEX] = kept
	var shifted := verts.duplicate()
	for vi in range(shifted.size()):
		shifted[vi] = Vector3(shifted[vi].x, shifted[vi].y - 0.09, shifted[vi].z)
	arrs[Mesh.ARRAY_VERTEX] = shifted
	return arrs


func _make_sumie_enso_ring_tex(res: int, subtle_team: bool) -> ImageTexture:
	# Procedurally painted Japanese calligraphic Sumi-e Enso (円相) brush circle
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	for py in range(res):
		var dy := (float(py) + 0.5 - half) / half
		for px in range(res):
			var dx := (float(px) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r > 0.99 or r < 0.45:
				continue
			var ang := fposmod(atan2(dy, dx) + TAU, TAU)
			var t := ang / TAU
			# Hand-painted gentle radial organic wobble
			var r_center := (0.80 if subtle_team else 0.78) + 0.020 * sin(ang * 2.0 + 0.6) + 0.012 * cos(ang * 3.0 - 0.4)
			# Brush pressure: rich start tapering smoothly into dry-brush bristles near stroke end
			var width := (0.042 if subtle_team else 0.072) * (1.12 - 0.42 * t + 0.14 * sin(ang * 4.0))
			var d_ring := absf(r - r_center)
			var core := 1.0 - smoothstep(width * 0.48, width * 1.18, d_ring)
			var glow := exp(-pow(d_ring / (width * 2.1), 2.0)) * (0.22 if subtle_team else 0.34)
			# Dry-brush calligraphic bristle grain near stroke edges & tail
			var bristle := 0.84 + 0.16 * sin(r * 78.0 + ang * 3.0) * cos(ang * 17.0)
			# Subtle artistic Enso opening gap on selection ring (closed gentle ring on subtle team ring)
			var gap_mask := 1.0
			if not subtle_team:
				var head_fade := smoothstep(0.015, 0.085, t)
				var tail_fade := 1.0 - smoothstep(0.88, 0.965, t)
				gap_mask = head_fade * tail_fade
			var a := clampf((core * bristle + glow) * gap_mask, 0.0, 1.0)
			if a > 0.005:
				# Bright calligraphic center with soft outer glow
				var lum := lerpf(0.88, 1.0, core)
				img.set_pixel(px, py, Color(lum, lum, lum, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_sculpted_yumi_arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Bamboo arrow shaft aligned along -Z (Godot forward for Basis.looking_at)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.022
	shaft.bottom_radius = 0.024
	shaft.height = 1.25
	shaft.radial_segments = 6
	st.append_from(shaft, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3(0.0, 0.0, 0.0)))
	# Forged triangular steel yajiri arrowhead at front (-Z)
	var tip := CylinderMesh.new()
	tip.top_radius = 0.004
	tip.bottom_radius = 0.068
	tip.height = 0.24
	tip.radial_segments = 4
	st.append_from(tip, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-90.0)), Vector3(0.0, 0.0, -0.70)))
	# 3-vane crisp hawk-feather fletching at rear (+Z)
	var vane := BoxMesh.new()
	vane.size = Vector3(0.14, 0.014, 0.28)
	for vi in range(3):
		var vang := float(vi) * (TAU / 3.0)
		st.append_from(vane, 0, Transform3D(Basis(Vector3.FORWARD, vang), Vector3(0.0, 0.0, 0.48)))
	st.generate_normals()
	var m := st.commit()
	var amat := StandardMaterial3D.new()
	amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amat.vertex_color_use_as_albedo = true
	amat.emission_enabled = true
	amat.emission = Color(1.0, 0.88, 0.56)
	amat.emission_energy_multiplier = 1.15
	m.surface_set_material(0, amat)
	return m


func _build_batched_overlays_and_projectiles() -> void:
	# 1a. Sculpted 3D Yumi Arrows / Bolts / Shurikens MultiMesh
	var pmesh := _build_sculpted_yumi_arrow_mesh()
	var pmm := MultiMesh.new()
	pmm.transform_format = MultiMesh.TRANSFORM_3D
	pmm.use_colors = true
	pmm.mesh = pmesh
	pmm.instance_count = 320
	pmm.visible_instance_count = 0
	_proj_mm = MultiMeshInstance3D.new()
	_proj_mm.name = "BatchedArrowProjectiles"
	_proj_mm.multimesh = pmm
	_proj_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_proj_mm)

	# 1b. Sculpted 3D Cannonballs / Fireballs / Solar Orbs / Foxfire MultiMesh
	var omesh := SphereMesh.new()
	omesh.radius = 0.26
	omesh.height = 0.52
	omesh.radial_segments = 10
	omesh.rings = 6
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.vertex_color_use_as_albedo = true
	omat.emission_enabled = true
	omat.emission = Color(1.0, 0.72, 0.30)
	omat.emission_energy_multiplier = 1.35
	omesh.material = omat
	var omm := MultiMesh.new()
	omm.transform_format = MultiMesh.TRANSFORM_3D
	omm.use_colors = true
	omm.mesh = omesh
	omm.instance_count = 160
	omm.visible_instance_count = 0
	_proj_orb_mm = MultiMeshInstance3D.new()
	_proj_orb_mm.name = "BatchedOrbProjectiles"
	_proj_orb_mm.multimesh = omm
	_proj_orb_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_proj_orb_mm)

	# 2. Batched Calligraphic Sumi-e Enso (円相) Selection Ground Rings (replaces clunky solid TorusMesh!)
	var enso_tex := _make_sumie_enso_ring_tex(128, false)
	var team_enso_tex := _make_sumie_enso_ring_tex(96, true)

	var rmesh := PlaneMesh.new()
	rmesh.size = Vector2(2.35, 2.35)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_texture = enso_tex
	rmat.vertex_color_use_as_albedo = true
	rmat.render_priority = 2
	rmesh.material = rmat

	var rmm := MultiMesh.new()
	rmm.transform_format = MultiMesh.TRANSFORM_3D
	rmm.use_colors = true
	rmm.mesh = rmesh
	rmm.instance_count = 512
	rmm.visible_instance_count = 0
	_sel_ring_mm = MultiMeshInstance3D.new()
	_sel_ring_mm.name = "BatchedSelectionRings"
	_sel_ring_mm.multimesh = rmm
	_sel_ring_mm.extra_cull_margin = 500.0
	_sel_ring_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_sel_ring_mm)

	# 2b. Batched Permanent Delicate Sumi-e Clan Ground Rings (subtle readable clan brush-wash!)
	var tmesh := PlaneMesh.new()
	tmesh.size = Vector2(2.15, 2.15)
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tmat.albedo_texture = team_enso_tex
	tmat.vertex_color_use_as_albedo = true
	tmat.render_priority = -1
	tmesh.material = tmat

	var tmm := MultiMesh.new()
	tmm.transform_format = MultiMesh.TRANSFORM_3D
	tmm.use_colors = true
	tmm.mesh = tmesh
	tmm.instance_count = 640
	tmm.visible_instance_count = 0
	_team_ring_mm = MultiMeshInstance3D.new()
	_team_ring_mm.name = "BatchedTeamRings"
	_team_ring_mm.multimesh = tmm
	_team_ring_mm.extra_cull_margin = 500.0
	_team_ring_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_team_ring_mm)

	# 2c. Batched Contact AO Shadow Discs (grounds every unit, animal & building firmly to earth!)
	var cs_sz := 32
	var cs_img := Image.create(cs_sz, cs_sz, false, Image.FORMAT_RGBA8)
	for py in range(cs_sz):
		for px in range(cs_sz):
			var u := (float(px) + 0.5) / float(cs_sz) * 2.0 - 1.0
			var v := (float(py) + 0.5) / float(cs_sz) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.65)
			cs_img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	var cs_tex := ImageTexture.create_from_image(cs_img)

	var csmesh := PlaneMesh.new()
	csmesh.size = Vector2(2.0, 2.0)
	var csmat := StandardMaterial3D.new()
	csmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	csmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	csmat.vertex_color_use_as_albedo = true
	csmat.albedo_texture = cs_tex
	csmat.albedo_color = Color.WHITE
	csmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	csmat.render_priority = -2
	csmesh.material = csmat

	var csmm := MultiMesh.new()
	csmm.transform_format = MultiMesh.TRANSFORM_3D
	csmm.use_colors = true
	csmm.mesh = csmesh
	csmm.instance_count = 1024
	csmm.visible_instance_count = 0
	_contact_shadow_mm = MultiMeshInstance3D.new()
	_contact_shadow_mm.name = "BatchedContactShadows"
	_contact_shadow_mm.multimesh = csmm
	_contact_shadow_mm.extra_cull_margin = 500.0
	_contact_shadow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_contact_shadow_mm)

	# 3. Batched Floating HP Bars + Dark Backing Plates MultiMeshes
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(1.15, 0.12, 0.06)
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.vertex_color_use_as_albedo = true
	hmesh.material = hmat

	var hmm := MultiMesh.new()
	hmm.transform_format = MultiMesh.TRANSFORM_3D
	hmm.use_colors = true
	hmm.mesh = hmesh
	hmm.instance_count = 640
	hmm.visible_instance_count = 0
	_hp_bar_mm = MultiMeshInstance3D.new()
	_hp_bar_mm.name = "BatchedHpBars"
	_hp_bar_mm.multimesh = hmm
	_hp_bar_mm.extra_cull_margin = 500.0
	_hp_bar_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_mm.visible = false # Replaced by crisp 2D UnitHealthOverlay (CanvasLayer after Sobel!)
	_entities_root.add_child(_hp_bar_mm)

	var bgmesh := BoxMesh.new()
	bgmesh.size = Vector3(1.23, 0.17, 0.04)
	var bgmat := StandardMaterial3D.new()
	bgmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bgmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bgmat.vertex_color_use_as_albedo = true
	bgmesh.material = bgmat

	var bgmm := MultiMesh.new()
	bgmm.transform_format = MultiMesh.TRANSFORM_3D
	bgmm.use_colors = true
	bgmm.mesh = bgmesh
	bgmm.instance_count = 640
	bgmm.visible_instance_count = 0
	_hp_bg_mm = MultiMeshInstance3D.new()
	_hp_bg_mm.name = "BatchedHpBarBgs"
	_hp_bg_mm.multimesh = bgmm
	_hp_bg_mm.extra_cull_margin = 500.0
	_hp_bg_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bg_mm.visible = false # Replaced by crisp 2D UnitHealthOverlay
	_entities_root.add_child(_hp_bg_mm)

	# 4. Pre-allocated Universal Hover Beacon/Halo, Inspected Halo, Gather Trunk/Canopy Guide & Sunmo Peace Aura
	# (ZERO per-frame scene-tree allocations; subtle Okami/Sumi-e luminous calligraphy accents!)
	var halo_torus := TorusMesh.new()
	halo_torus.inner_radius = 0.88
	halo_torus.outer_radius = 1.0
	halo_torus.rings = 32
	halo_torus.ring_segments = 8

	var pillar_cyl := CylinderMesh.new()
	pillar_cyl.top_radius = 0.86
	pillar_cyl.bottom_radius = 0.96
	pillar_cyl.height = 1.0
	pillar_cyl.radial_segments = 24
	pillar_cyl.cap_top = false
	pillar_cyl.cap_bottom = false

	_hover_halo_root = Node3D.new()
	_hover_halo_root.name = "UniversalHoverHalo"
	_hover_halo_root.visible = false
	_entities_root.add_child(_hover_halo_root)

	_hover_halo_mat = StandardMaterial3D.new()
	_hover_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hover_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_hover_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_hover_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hover_halo_mat.albedo_color = Color(0.30, 0.94, 0.56, 0.82)
	_hover_halo_mat.render_priority = 4
	_hover_halo_ring = MeshInstance3D.new()
	_hover_halo_ring.mesh = halo_torus
	_hover_halo_ring.material_override = _hover_halo_mat
	_hover_halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hover_halo_root.add_child(_hover_halo_ring)

	# 4b. Living 3D Japanese Nobori Rally Point Flag + Glowing Ground Target Ring + Dotted Golden Path!
	_rally_flag_root = Node3D.new()
	_rally_flag_root.name = "BuildingRallyPointFlag"
	_rally_flag_root.visible = false
	_entities_root.add_child(_rally_flag_root)

	var pole_mat := StandardMaterial3D.new()
	pole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pole_mat.albedo_color = Color(0.96, 0.82, 0.38)
	pole_mat.emission_enabled = true
	pole_mat.emission = Color(0.95, 0.78, 0.30)
	pole_mat.emission_energy_multiplier = 0.85
	pole_mat.render_priority = 12

	var pole_m := CylinderMesh.new()
	pole_m.top_radius = 0.045; pole_m.bottom_radius = 0.065; pole_m.height = 3.25; pole_m.radial_segments = 8
	var pole_mi := MeshInstance3D.new()
	pole_mi.mesh = pole_m
	pole_mi.material_override = pole_mat
	pole_mi.position = Vector3(0.0, 1.62, 0.0)
	pole_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rally_flag_root.add_child(pole_mi)

	var top_bar_m := CylinderMesh.new()
	top_bar_m.top_radius = 0.032; top_bar_m.bottom_radius = 0.032; top_bar_m.height = 1.05; top_bar_m.radial_segments = 6
	var top_bar_mi := MeshInstance3D.new()
	top_bar_mi.mesh = top_bar_m
	top_bar_mi.material_override = pole_mat
	top_bar_mi.position = Vector3(0.50, 3.12, 0.0)
	top_bar_mi.rotation.z = PI * 0.5
	top_bar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rally_flag_root.add_child(top_bar_mi)

	var finial_m := SphereMesh.new()
	finial_m.radius = 0.13; finial_m.height = 0.26; finial_m.radial_segments = 10; finial_m.rings = 6
	var finial_mi := MeshInstance3D.new()
	finial_mi.mesh = finial_m
	finial_mi.material_override = pole_mat
	finial_mi.position = Vector3(0.0, 3.30, 0.0)
	finial_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rally_flag_root.add_child(finial_mi)

	_rally_flag_mat = StandardMaterial3D.new()
	_rally_flag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rally_flag_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rally_flag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rally_flag_mat.albedo_color = Color(0.24, 0.88, 0.62, 0.96)
	_rally_flag_mat.emission_enabled = true
	_rally_flag_mat.emission = Color(0.24, 0.88, 0.62)
	_rally_flag_mat.emission_energy_multiplier = 1.35
	_rally_flag_mat.render_priority = 13

	# Stylized fluttering Nobori silk banner hanging off the cross-rod
	var cloth_m := BoxMesh.new()
	cloth_m.size = Vector3(0.98, 1.55, 0.04)
	_rally_flag_cloth = MeshInstance3D.new()
	_rally_flag_cloth.mesh = cloth_m
	_rally_flag_cloth.material_override = _rally_flag_mat
	_rally_flag_cloth.position = Vector3(0.54, 2.30, 0.0)
	_rally_flag_cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rally_flag_root.add_child(_rally_flag_cloth)

	_rally_ring_mat = StandardMaterial3D.new()
	_rally_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rally_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rally_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_rally_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rally_ring_mat.albedo_color = Color(0.32, 0.96, 0.66, 0.90)
	_rally_ring_mat.emission_enabled = true
	_rally_ring_mat.emission = Color(0.32, 0.96, 0.66)
	_rally_ring_mat.emission_energy_multiplier = 2.0
	_rally_ring_mat.render_priority = 12
	var rring_mi := MeshInstance3D.new()
	rring_mi.mesh = halo_torus
	rring_mi.scale = Vector3(0.75, 1.0, 0.75)
	rring_mi.position = Vector3(0.0, 0.16, 0.0)
	rring_mi.material_override = _rally_ring_mat
	rring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rally_flag_root.add_child(rring_mi)

	# 10 dotted glowing path orbs arcing cleanly from selected building to rally flag!
	_rally_dot_mat = StandardMaterial3D.new()
	_rally_dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rally_dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rally_dot_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_rally_dot_mat.albedo_color = Color(0.98, 0.88, 0.44, 0.85)
	_rally_dot_mat.emission_enabled = true
	_rally_dot_mat.emission = Color(0.98, 0.88, 0.44)
	_rally_dot_mat.emission_energy_multiplier = 1.9
	_rally_dot_mat.render_priority = 12
	var dot_m := SphereMesh.new()
	dot_m.radius = 0.14; dot_m.height = 0.28; dot_m.radial_segments = 8; dot_m.rings = 5
	_rally_dots.clear()
	for di in range(10):
		var dmi := MeshInstance3D.new()
		dmi.mesh = dot_m
		dmi.material_override = _rally_dot_mat
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dmi.visible = false
		_entities_root.add_child(dmi)
		_rally_dots.append(dmi)

	_hover_pillar_mat = StandardMaterial3D.new()
	_hover_pillar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_pillar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hover_pillar_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_hover_pillar_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_hover_pillar_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hover_pillar_mat.albedo_color = Color(0.30, 0.94, 0.56, 0.16)
	_hover_pillar_mat.render_priority = 3
	_hover_pillar_mi = MeshInstance3D.new()
	_hover_pillar_mi.mesh = pillar_cyl
	_hover_pillar_mi.material_override = _hover_pillar_mat
	_hover_pillar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hover_halo_root.add_child(_hover_pillar_mi)

	_selected_halo_root = Node3D.new()
	_selected_halo_root.name = "UniversalSelectedHalo"
	_selected_halo_root.visible = false
	_entities_root.add_child(_selected_halo_root)

	_selected_halo_mat = StandardMaterial3D.new()
	_selected_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_selected_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_selected_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_selected_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_selected_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_selected_halo_mat.albedo_color = Color(1.0, 0.86, 0.34, 0.90)
	_selected_halo_mat.render_priority = 4
	_selected_halo_ring = MeshInstance3D.new()
	_selected_halo_ring.mesh = halo_torus
	_selected_halo_ring.material_override = _selected_halo_mat
	_selected_halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_selected_halo_root.add_child(_selected_halo_ring)

	# Crisp vertical canopy/trunk gather-target guide shown when hovering a resource/enterprise with villagers selected!
	_gather_guide_root = Node3D.new()
	_gather_guide_root.name = "VillagerGatherGuide"
	_gather_guide_root.visible = false
	_entities_root.add_child(_gather_guide_root)

	_gather_guide_mat = StandardMaterial3D.new()
	_gather_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_gather_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_gather_guide_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_gather_guide_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_gather_guide_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_gather_guide_mat.albedo_color = Color(0.30, 0.94, 0.56, 0.88)
	_gather_guide_mat.render_priority = 5

	_gather_guide_ring = MeshInstance3D.new()
	_gather_guide_ring.mesh = halo_torus
	_gather_guide_ring.material_override = _gather_guide_mat
	_gather_guide_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gather_guide_root.add_child(_gather_guide_ring)

	_gather_guide_crown = MeshInstance3D.new()
	_gather_guide_crown.mesh = halo_torus
	_gather_guide_crown.material_override = _gather_guide_mat
	_gather_guide_crown.rotation_degrees = Vector3(90.0, 0.0, 0.0) # Vertical canopy/trunk accent ring!
	_gather_guide_crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gather_guide_root.add_child(_gather_guide_crown)

	# Goddess Sunmo Celestial Peace Aura Ring (active while sunmo_peace_timer > 0)
	_sunmo_aura_root = Node3D.new()
	_sunmo_aura_root.name = "SunmoPeaceAura"
	_sunmo_aura_root.visible = false
	_entities_root.add_child(_sunmo_aura_root)

	var sunmo_ring_sh := load("res://shaders/terrain_ground_ring_add.gdshader") as Shader
	var sunmo_plane := PlaneMesh.new()
	sunmo_plane.size = Vector2(2.0, 2.0)
	sunmo_plane.subdivide_width = 16
	sunmo_plane.subdivide_depth = 16
	_sunmo_aura_ring = MeshInstance3D.new()
	_sunmo_aura_ring.mesh = sunmo_plane
	if sunmo_ring_sh != null:
		var smat_r := ShaderMaterial.new()
		smat_r.shader = sunmo_ring_sh
		smat_r.set_shader_parameter("albedo_tex", enso_tex)
		smat_r.set_shader_parameter("tint_color", Color(1.0, 0.88, 0.48, 0.44))
		smat_r.set_shader_parameter("hdr_boost", 1.55)
		smat_r.set_shader_parameter("y_lift", 0.26)
		smat_r.set_shader_parameter("lock_to_ground", true)
		smat_r.render_priority = 3
		_ground_ring_mats.append(smat_r)
		_sunmo_aura_ring.material_override = smat_r
	else:
		_sunmo_aura_mat = StandardMaterial3D.new()
		_sunmo_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sunmo_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_sunmo_aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_sunmo_aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_sunmo_aura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_sunmo_aura_mat.albedo_texture = enso_tex
		_sunmo_aura_mat.albedo_color = Color(1.0, 0.88, 0.48, 0.36)
		_sunmo_aura_mat.render_priority = 3
		_sunmo_aura_ring.material_override = _sunmo_aura_mat
	_sunmo_aura_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sunmo_aura_root.add_child(_sunmo_aura_ring)


func _sync_ground_ring_height_maps() -> void:
	if vfx_manager != null:
		if _terrain_height_tex != null and vfx_manager.has_method("set_terrain_height_map"):
			vfx_manager.call("set_terrain_height_map", _terrain_height_tex, world_size)
		if _fog_tex != null and vfx_manager.has_method("set_fog_map"):
			vfx_manager.call("set_fog_map", _fog_tex, world_size)
	for gm in _ground_ring_mats:
		if gm == null:
			continue
		gm.set_shader_parameter("world_size", world_size)
		if _terrain_height_tex != null:
			gm.set_shader_parameter("use_height_map", true)
			gm.set_shader_parameter("height_map", _terrain_height_tex)
		if _fog_tex != null:
			gm.set_shader_parameter("use_fog_map", true)
			gm.set_shader_parameter("fog_map", _fog_tex)
			gm.set_shader_parameter("fog_value_scale", 255.0)


func _build_shared_aura_assets() -> void:
	_mandala_mesh = TorusMesh.new()
	_mandala_mesh.inner_radius = 4.6
	_mandala_mesh.outer_radius = 5.0
	_mandala_mesh.rings = 32
	_mandala_mesh.ring_segments = 8
	_mandala_mat = StandardMaterial3D.new()
	_mandala_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mandala_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mandala_mat.albedo_color = Color(1.0, 0.86, 0.28, 0.72)
	_mandala_mat.emission_enabled = true
	_mandala_mat.emission = Color(1.0, 0.82, 0.24)
	_mandala_mat.emission_energy_multiplier = 3.2

	_dome_mesh = SphereMesh.new()
	_dome_mesh.radius = 1.0
	_dome_mesh.height = 2.0
	_dome_mesh.radial_segments = 28
	_dome_mesh.rings = 16
	var aegis_shader := load("res://shaders/dzumamoto_aegis_dome.gdshader") as Shader
	if aegis_shader != null:
		var dsmat := ShaderMaterial.new()
		dsmat.shader = aegis_shader
		_dome_mat = dsmat
	else:
		var dstd := StandardMaterial3D.new()
		dstd.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dstd.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dstd.cull_mode = BaseMaterial3D.CULL_DISABLED
		dstd.albedo_color = Color(1.0, 0.88, 0.36, 0.28)
		dstd.emission_enabled = true
		dstd.emission = Color(1.0, 0.84, 0.28)
		dstd.emission_energy_multiplier = 2.2
		_dome_mat = dstd

	_dome_ring_mesh = TorusMesh.new()
	_dome_ring_mesh.inner_radius = 0.94
	_dome_ring_mesh.outer_radius = 1.03
	_dome_ring_mesh.rings = 32
	_dome_ring_mesh.ring_segments = 8

	_harmony_orb_mesh = SphereMesh.new()
	_harmony_orb_mesh.radius = 0.13
	_harmony_orb_mesh.height = 0.26
	_harmony_orb_mesh.radial_segments = 12
	_harmony_orb_mesh.rings = 8
	_harmony_orb_mat = StandardMaterial3D.new()
	_harmony_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_harmony_orb_mat.albedo_color = Color(1.0, 0.96, 0.68)
	_harmony_orb_mat.emission_enabled = true
	_harmony_orb_mat.emission = Color(0.95, 0.86, 0.32)
	_harmony_orb_mat.emission_energy_multiplier = 3.4
	_harmony_ring_mesh = TorusMesh.new()
	_harmony_ring_mesh.inner_radius = 0.38
	_harmony_ring_mesh.outer_radius = 0.425
	_harmony_ring_mesh.rings = 24
	_harmony_ring_mesh.ring_segments = 6

	_possess_halo_mat = StandardMaterial3D.new()
	_possess_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_possess_halo_mat.albedo_color = Color(0.86, 0.12, 0.88)
	_possess_halo_mat.emission_enabled = true
	_possess_halo_mat.emission = Color(0.95, 0.16, 0.85)
	_possess_halo_mat.emission_energy_multiplier = 4.2

	# Haunting Akuryo twin-ring phantom sigil + orbiting crimson & violet wisps (shared zero-GC meshes/mats)
	_possess_outer_ring_mesh = TorusMesh.new()
	_possess_outer_ring_mesh.inner_radius = 0.40
	_possess_outer_ring_mesh.outer_radius = 0.48
	_possess_outer_ring_mesh.rings = 24
	_possess_outer_ring_mesh.ring_segments = 8

	_possess_inner_ring_mesh = TorusMesh.new()
	_possess_inner_ring_mesh.inner_radius = 0.24
	_possess_inner_ring_mesh.outer_radius = 0.30
	_possess_inner_ring_mesh.rings = 20
	_possess_inner_ring_mesh.ring_segments = 8

	_possess_wisp_mesh = SphereMesh.new()
	_possess_wisp_mesh.radius = 0.085
	_possess_wisp_mesh.height = 0.17
	_possess_wisp_mesh.radial_segments = 10
	_possess_wisp_mesh.rings = 6

	_possess_outer_mat = StandardMaterial3D.new()
	_possess_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_possess_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_possess_outer_mat.albedo_color = Color(0.52, 0.04, 0.12, 0.88)
	_possess_outer_mat.emission_enabled = true
	_possess_outer_mat.emission = Color(0.85, 0.08, 0.18)
	_possess_outer_mat.emission_energy_multiplier = 3.2

	_possess_inner_mat = StandardMaterial3D.new()
	_possess_inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_possess_inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_possess_inner_mat.albedo_color = Color(0.76, 0.14, 0.96, 0.92)
	_possess_inner_mat.emission_enabled = true
	_possess_inner_mat.emission = Color(0.86, 0.18, 1.0)
	_possess_inner_mat.emission_energy_multiplier = 4.2

	_possess_wisp_crimson_mat = StandardMaterial3D.new()
	_possess_wisp_crimson_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_possess_wisp_crimson_mat.albedo_color = Color(1.0, 0.18, 0.24)
	_possess_wisp_crimson_mat.emission_enabled = true
	_possess_wisp_crimson_mat.emission = Color(1.0, 0.14, 0.20)
	_possess_wisp_crimson_mat.emission_energy_multiplier = 5.0

	_possess_wisp_violet_mat = StandardMaterial3D.new()
	_possess_wisp_violet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_possess_wisp_violet_mat.albedo_color = Color(0.82, 0.22, 1.0)
	_possess_wisp_violet_mat.emission_enabled = true
	_possess_wisp_violet_mat.emission = Color(0.84, 0.20, 1.0)
	_possess_wisp_violet_mat.emission_energy_multiplier = 5.0


func _build_shared_living_vfx_assets() -> void:
	_spirit_fire_shader = load(SHADER_SPIRIT_FIRE) as Shader
	_hull_shader = load(SHADER_HULL) as Shader

	# Build a soft radial glow texture in memory for crisp flame/ember/mote particles
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for py in range(sz):
		for px in range(sz):
			var u := (float(px) + 0.5) / float(sz) * 2.0 - 1.0
			var v := (float(py) + 0.5) / float(sz) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.85)
			img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	var glow_tex := ImageTexture.create_from_image(img)

	# 1. Kitsune cyan-gold Foxfire flame particle quad
	_foxfire_particle_mesh = QuadMesh.new()
	_foxfire_particle_mesh.size = Vector2(0.24, 0.34)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fmat.vertex_color_use_as_albedo = true
	fmat.albedo_texture = glow_tex
	fmat.albedo_color = Color(0.55, 0.96, 1.0, 0.95)
	fmat.emission_enabled = true
	fmat.emission = Color(0.32, 0.90, 1.0)
	fmat.emission_energy_multiplier = 2.6
	fmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_foxfire_particle_mesh.material = fmat

	# 2. Amaterasu / Dzumamoto golden solar spark quad
	_solar_particle_mesh = QuadMesh.new()
	_solar_particle_mesh.size = Vector2(0.20, 0.26)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.vertex_color_use_as_albedo = true
	smat.albedo_texture = glow_tex
	smat.albedo_color = Color(1.0, 0.90, 0.45, 0.92)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.72, 0.20)
	smat.emission_energy_multiplier = 2.6
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_solar_particle_mesh.material = smat

	# 3. Oni / Onijutsu / Dragon crimson fire ember quad
	_ember_particle_mesh = QuadMesh.new()
	_ember_particle_mesh.size = Vector2(0.18, 0.24)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	emat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	emat.vertex_color_use_as_albedo = true
	emat.albedo_texture = glow_tex
	emat.albedo_color = Color(1.0, 0.56, 0.18, 0.92)
	emat.emission_enabled = true
	emat.emission = Color(1.0, 0.34, 0.08)
	emat.emission_energy_multiplier = 2.5
	emat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ember_particle_mesh.material = emat

	# 3b. Freezing 6-point crystalline snowflake sprite mesh (pure icy white-cyan — ZERO yellow!)
	var sf_sz := 64
	var sf_img := Image.create(sf_sz, sf_sz, false, Image.FORMAT_RGBA8)
	for sy in range(sf_sz):
		for sx in range(sf_sz):
			var p := Vector2((float(sx) + 0.5) / float(sf_sz) * 2.0 - 1.0, (float(sy) + 0.5) / float(sf_sz) * 2.0 - 1.0)
			var r := p.length()
			if r > 0.96:
				sf_img.set_pixel(sx, sy, Color(0.92, 0.99, 1.0, 0.0))
				continue
			var ang := atan2(p.y, p.x)
			var sec_angle := fmod(absf(ang) + PI / 6.0, PI / 3.0) - PI / 6.0
			var lp := Vector2(cos(sec_angle) * r, absf(sin(sec_angle)) * r)
			var d_arm := lp.y
			var d_chev1 := absf((lp.x - 0.36) - lp.y) * 0.7071 if (lp.x >= 0.30 and lp.x <= 0.62) else 9.0
			var d_chev2 := absf((lp.x - 0.64) - lp.y) * 0.7071 if (lp.x >= 0.58 and lp.x <= 0.86) else 9.0
			var d_shape := minf(d_arm, minf(d_chev1, d_chev2))
			var line_a := 1.0 - smoothstep(0.032, 0.078, d_shape)
			var tip_fade := 1.0 - smoothstep(0.76, 0.95, r)
			var hub_a := 1.0 - smoothstep(0.06, 0.22, r)
			var a := clampf(maxf(line_a * tip_fade, hub_a * 0.90), 0.0, 1.0)
			sf_img.set_pixel(sx, sy, Color(0.94, 0.99, 1.0, a))
	var sf_tex := ImageTexture.create_from_image(sf_img)
	_snowflake_particle_mesh = QuadMesh.new()
	_snowflake_particle_mesh.size = Vector2(0.24, 0.24)
	var sfmat := StandardMaterial3D.new()
	sfmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sfmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sfmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sfmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sfmat.vertex_color_use_as_albedo = true
	sfmat.albedo_texture = sf_tex
	sfmat.albedo_color = Color(0.94, 0.99, 1.0, 1.0)
	sfmat.emission_enabled = true
	sfmat.emission = Color(0.76, 0.95, 1.0)
	sfmat.emission_energy_multiplier = 2.0
	sfmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_snowflake_particle_mesh.material = sfmat

	# 3c. Neutral pure-white water droplet / foam splash sprite (driven purely by ColorRamp — ZERO yellow tint!)
	_water_droplet_particle_mesh = QuadMesh.new()
	_water_droplet_particle_mesh.size = Vector2(0.18, 0.18)
	var wmat := StandardMaterial3D.new()
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	wmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	wmat.vertex_color_use_as_albedo = true
	wmat.albedo_texture = glow_tex
	wmat.albedo_color = Color.WHITE
	wmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_water_droplet_particle_mesh.material = wmat

	# 4. Akuryo dark crimson-black soul smoke wisp quad
	_soul_smoke_mesh = QuadMesh.new()
	_soul_smoke_mesh.size = Vector2(0.32, 0.38)
	var ssmat := StandardMaterial3D.new()
	ssmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ssmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ssmat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	ssmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ssmat.vertex_color_use_as_albedo = true
	ssmat.albedo_texture = glow_tex
	ssmat.albedo_color = Color(0.28, 0.04, 0.14, 0.85)
	ssmat.emission_enabled = true
	ssmat.emission = Color(0.55, 0.06, 0.18)
	ssmat.emission_energy_multiplier = 1.4
	ssmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_soul_smoke_mesh.material = ssmat


func _make_living_flame_emitter(
	quad_mesh: QuadMesh,
	amount: int,
	lifetime: float,
	radius: float,
	rise_min: float,
	rise_max: float,
	col_start: Color,
	col_end: Color,
	scale_min: float = 0.55,
	scale_max: float = 1.25
) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = lifetime
	gp.preprocess = lifetime * 0.5
	gp.local_coords = false # Trails gracefully through world space when moving!
	gp.visibility_aabb = AABB(Vector3(-4.0, -2.0, -4.0), Vector3(8.0, 8.0, 8.0))
	gp.visibility_range_end = 78.0
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 28.0
	pm.initial_velocity_min = rise_min
	pm.initial_velocity_max = rise_max
	pm.gravity = Vector3(0.0, 0.65, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.9
	pm.turbulence_noise_scale = 2.4
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	var grad := Gradient.new()
	grad.set_color(0, col_start)
	grad.set_color(1, Color(col_end.r, col_end.g, col_end.b, 0.0))
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex

	gp.process_material = pm
	gp.draw_pass_1 = quad_mesh
	return gp


func _configure_anim_loops(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	for aname in ap.get_animation_list():
		var anim := ap.get_animation(aname)
		if anim == null:
			continue
		var short_name := String(aname).get_slice("/", String(aname).get_slice_count("/") - 1)
		if LOOPING_ANIM_CLIPS.has(short_name):
			anim.loop_mode = Animation.LOOP_LINEAR
		elif ONESHOT_ANIM_CLIPS.has(short_name):
			anim.loop_mode = Animation.LOOP_NONE
		# Disable stepped keyframe tracks on Demon Ondeko's MonRing so procedural rotation is 100% silky-smooth!
		for ti in range(anim.get_track_count()):
			var tp := String(anim.track_get_path(ti))
			if tp.ends_with(":MonRing"):
				anim.track_set_enabled(ti, false)


func _compute_locomotion_speed_scale(ap: AnimationPlayer, clip: String, move_speed: float, unit_kind: int = -1) -> float:
	if ap == null or clip.is_empty():
		return 1.0
	if move_speed <= 0.18:
		return 1.0
	var base_move_speed: float = 3.8
	if unit_kind >= 0 and unit_kind < units_meta.size():
		base_move_speed = maxf(1.2, float((units_meta[unit_kind] as Dictionary).get("move_speed", 3.8)))
	elif clip == "Run" or clip == "Fly":
		base_move_speed = 5.0
	elif clip == "Carry":
		base_move_speed = 3.4
	# Natural 1:1 stride-matched speed without skating or Benny-Hill acceleration!
	return clampf(move_speed / base_move_speed, 0.80, 1.32)


func _compute_animal_speed_scale(ap: AnimationPlayer, clip: String, move_speed: float, nature_kind: int) -> float:
	if ap == null or clip.is_empty():
		return 1.0
	if clip == "Attack" or clip == "Attack2":
		# Crisp agile bite / strike tempo on wolves, Amaterasu & yokai
		var anim_res := ap.get_animation(clip)
		var clen := anim_res.length if (anim_res != null and anim_res.length > 0.1) else 0.75
		var target_dur := 0.64 if (nature_kind == 14 or nature_kind == 9) else 0.72
		return clampf(clen / target_dur, 0.95, 1.55)
	if clip == "Death":
		return 1.0
	if clip == "Idle":
		return 1.0
	if move_speed <= 0.15:
		return 1.0
	if nature_kind == 14 or nature_kind == 9:
		# Agile quadruped wolf stride (prevents sluggish drift on dire wolf & Amaterasu!)
		var ref_spd := 4.8 if clip == "Run" else 2.8
		return clampf(move_speed / ref_spd, 0.96, 1.55)
	if nature_kind == 7 or nature_kind == 8:
		var ref_spd := 4.5 if clip == "Run" else 2.5
		return clampf(move_speed / ref_spd, 0.88, 1.42)
	var yokai_ref := 4.4 if clip == "Run" else 2.9
	return clampf(move_speed / yokai_ref, 0.85, 1.38)


func _compute_combat_anim_speed_scale(ap: AnimationPlayer, clip: String, unit_kind: int) -> float:
	if ap == null or clip.is_empty():
		return 1.0
	var anim_res := ap.get_animation(clip)
	var clip_len: float = anim_res.length if (anim_res != null and anim_res.length > 0.08) else 0.85
	var rate: float = float(UNIT_ATTACK_RATES.get(unit_kind, 1.5))
	var target_dur: float
	if unit_kind == 9: # Ozutsu siege cannon
		target_dur = 1.05
	elif unit_kind in [3, 7, 10, 13, 14, 16, 17]: # Archers, Teppo, Tanegashima, Jonin, Yamabushi, Dzumamoto, Shiro
		target_dur = 0.82
	else:
		target_dur = clampf(rate * 0.56, 0.52, 0.95)
	return clampf(clip_len / maxf(target_dur, 0.25), 0.75, 2.0)


func _resolve_anim_clip(ap: AnimationPlayer, anim_id: int, move_speed: float, loco_moving: bool = false) -> String:
	if ap == null:
		return ""
	var desired: String = ANIM_STATE_NAMES[anim_id] if anim_id >= 0 and anim_id < ANIM_STATE_NAMES.size() else "Idle"
	# Hysteresis-gated Walk/Run fallback (eliminates Idle<->Walk jitter and moonwalking on stop!)
	if anim_id == 0 and loco_moving:
		desired = "Run" if move_speed > 4.2 else "Walk"
	elif (anim_id == 1 or anim_id == 2) and (not loco_moving) and move_speed < 0.12:
		desired = "Idle"
	if ap.has_animation(desired):
		return desired
	# Exact UNIT_ANIM_FALLBACKS resolution across diverse unit/hero/demon/animal rigs
	if UNIT_ANIM_FALLBACKS.has(desired):
		var chain: Array = UNIT_ANIM_FALLBACKS[desired]
		for cand_var in chain:
			var cand: String = str(cand_var)
			if ap.has_animation(cand):
				return cand
	if ap.has_animation("Idle"):
		return "Idle"
	var list := ap.get_animation_list()
	return str(list[0]) if not list.is_empty() else ""


func _on_vfx_toast_notice(msg: String) -> void:
	if msg.is_empty():
		return
	toast_notice.emit(msg)
	# Route cleanly to sibling RtsHud (prefers show_toast if present, else calligraphic callout banner!)
	var parent_n := get_parent()
	if parent_n == null:
		return
	var hud := parent_n.get_node_or_null("RtsHud")
	if hud == null:
		return
	if hud.has_method("show_toast"):
		hud.call("show_toast", msg)
	else:
		var cb: Variant = hud.get("_calligraphy_banner")
		if cb != null and cb.has_method("show_callout"):
			cb.call("show_callout", "報", msg, "", Color(0.96, 0.72, 0.24), 2.8, false)


# =============================================================================
# 6. Lock-Free Snapshot Polling, Entity Sync & Runtime Gameplay Hooks
# =============================================================================

func _poll_and_sync_snapshot(delta: float) -> void:
	if sim_bridge == null:
		return

	var nm := get_node_or_null("/root/NetworkManager")
	var is_mp_client: bool = nm != null and nm.has_method("is_net_client") and nm.is_net_client()
	var is_mp_host: bool = nm != null and nm.has_method("is_net_host") and nm.is_net_host() and nm.is_in_game()

	var snap: Dictionary
	var events: Array
	if is_mp_client:
		snap = nm.latest_remote_snapshot
		events = nm.pop_remote_events()
		# Even before the very first snapshot arrives, process any reliable events or FoW updates cleanly
		if snap.is_empty():
			if not events.is_empty() and vfx_manager != null:
				var sm0 := get_node_or_null("/root/SoundManager")
				vfx_manager.process_events(events, sm0, Callable(self, "_lookup_unit_event_info"), local_team)
			var early_fog_ver: int = int(nm.latest_remote_fog_version)
			if early_fog_ver != _last_fog_version and early_fog_ver >= 0:
				var early_fog: PackedByteArray = nm.latest_remote_fog
				if early_fog.size() == grid_size * grid_size:
					_last_fog_version = early_fog_ver
					fog_bytes = early_fog
					_fog_img.set_data(grid_size, grid_size, false, Image.FORMAT_R8, fog_bytes)
					_fog_tex.update(_fog_img)
			return
	else:
		snap = sim_bridge.PollSnapshot()
		if snap.is_empty():
			return
		events = sim_bridge.GetEvents()
		if is_mp_host:
			var cur_tk: int = int(snap.get("tick", -1))
			var is_new_tk: bool = cur_tk != _last_sim_tick
			if is_new_tk:
				var tk_step: int = maxi(1, cur_tk - _last_sim_tick) if _last_sim_tick >= 0 else 1
				_mp_host_broadcast_accum = minf(0.134, _mp_host_broadcast_accum + 0.05 * float(tk_step))
			if _mp_host_broadcast_accum >= (1.0 / 15.0):
				_mp_host_broadcast_accum = maxf(0.0, _mp_host_broadcast_accum - (1.0 / 15.0))
				nm.host_broadcast_snapshot(snap, events, sim_bridge, true)
			else:
				nm.host_broadcast_snapshot(snap, events, sim_bridge, false)

	latest_snapshot = snap

	# Update per-team Era & Clan Civ maps for Villager Gear, Building Era Crowns & Clan Architecture
	var players_arr: Array = snap.get("players", [])
	for p in players_arr:
		if p is Dictionary:
			var pt: int = int(p.get("team", -1))
			if pt >= 0:
				_team_ages[pt] = int(p.get("age", 1))
				var pciv: String = str(p.get("civ", "")).to_lower()
				if not pciv.is_empty():
					_team_civs[pt] = pciv
	var lp := get_local_player_dict()
	if not lp.is_empty():
		_local_player_age = int(lp.get("age", 1))

	# Drain simulation events -> Diplomacy UI + VFX & Japanese procedural Audio (enriched with attacker class, yaw, blood_mode & local_team!)
	if not events.is_empty():
		var hud_node: Node = get_parent().get_node_or_null("RtsHud") if get_parent() != null else null
		if hud_node == null and get_tree() != null:
			hud_node = get_tree().get_first_node_in_group("rts_hud")
		if hud_node != null and hud_node.has_method("on_diplomacy_event"):
			for ev in events:
				if ev is Dictionary and str((ev as Dictionary).get("type", "")).begins_with("diplomacy_"):
					hud_node.call("on_diplomacy_event", ev)
		if vfx_manager != null:
			var sm := get_node_or_null("/root/SoundManager")
			vfx_manager.process_events(events, sm, Callable(self, "_lookup_unit_event_info"), local_team)
			_handle_world_quest_events(events)

	# Sync persistent hero VFX (Lava Fissures, Descending Solar Suns & Amaterasu Solar Reveal Beacons)
	if vfx_manager != null:
		vfx_manager.sync_persistent(
			snap.get("lava_fissures", []),
			snap.get("solar_suns", []),
			Callable(self, "sample_terrain_height"),
			delta
		)
		if vfx_manager.has_method("sync_tsunami_waves"):
			vfx_manager.call("sync_tsunami_waves", snap.get("tsunami_waves", []), Callable(self, "sample_terrain_height"), delta)
		if vfx_manager.has_method("sync_blizzard_zones"):
			vfx_manager.call("sync_blizzard_zones", snap.get("blizzard_zones", []), Callable(self, "sample_terrain_height"), delta)
		var beacons: Array = []
		if not is_mp_client and sim_bridge != null and sim_bridge.has_method("GetSolarRevealBeacons"):
			beacons = (sim_bridge.call("GetSolarRevealBeacons") as Array).duplicate()
		else:
			beacons = (snap.get("solar_reveals", []) as Array).duplicate()
		if _qa_brush_cast_power == "sunrise" and _qa_actions_done:
			var qa_base := get_local_base_position()
			beacons.append({
				"id": 9999, "team": -1,
				"x": qa_base.x, "z": qa_base.z, "y": sample_terrain_height(qa_base.x, qa_base.z),
				"radius": 16.5, "time_remaining": 14.0
			})
		if vfx_manager.has_method("sync_solar_reveals"):
			vfx_manager.call("sync_solar_reveals", beacons, Callable(self, "sample_terrain_height"), delta, local_team)

	# Refresh 3-Torii Sacred Sites & Ascension Victory state (SP/Host + MP Client safe!)
	if not is_mp_client and sim_bridge != null and sim_bridge.has_method("GetSacredSites"):
		_cached_sacred_sites = sim_bridge.call("GetSacredSites") as Array
	elif snap.has("sacred_sites"):
		_cached_sacred_sites = snap.get("sacred_sites", []) as Array

	if not _qa_sacred_ascension:
		if not is_mp_client and sim_bridge != null and sim_bridge.has_method("GetHudState"):
			var hstate: Dictionary = sim_bridge.call("GetHudState") as Dictionary
			_sacred_victory_team = int(hstate.get("sacred_victory_team", -1))
			_sacred_victory_timer = float(hstate.get("sacred_victory_timer", 0.0))
		else:
			_sacred_victory_team = int(snap.get("sacred_victory_team", _sacred_victory_team))
			_sacred_victory_timer = float(snap.get("sacred_victory_timer", _sacred_victory_timer))

	# Update Fog-of-War GPU texture ONLY when fog_version changes
	var fog_changed := false
	if is_mp_client:
		var fog_ver: int = int(nm.latest_remote_fog_version)
		if fog_ver != _last_fog_version and fog_ver >= 0:
			var new_fog: PackedByteArray = nm.latest_remote_fog
			if new_fog.size() != grid_size * grid_size:
				new_fog = sim_bridge.GetFogBytes(local_team)
			if new_fog.size() == grid_size * grid_size:
				_last_fog_version = fog_ver
				fog_bytes = new_fog
				_fog_img.set_data(grid_size, grid_size, false, Image.FORMAT_R8, fog_bytes)
				_fog_tex.update(_fog_img)
				fog_changed = true
	else:
		var fog_ver: int = int(snap.get("fog_version", -1))
		if fog_ver != _last_fog_version:
			_last_fog_version = fog_ver
			var new_fog: PackedByteArray = sim_bridge.GetFogBytes(local_team)
			if new_fog.size() == grid_size * grid_size:
				fog_bytes = new_fog
				_fog_img.set_data(grid_size, grid_size, false, Image.FORMAT_R8, fog_bytes)
				_fog_tex.update(_fog_img)
				fog_changed = true

	# Only rebuild visual pools when a new C# tick arrives (20 Hz), while interpolation runs at 60-144 FPS
	var sim_tick: int = int(snap.get("tick", -1))
	if sim_tick != _last_sim_tick:
		var tick_diff := maxi(1, sim_tick - _last_sim_tick) if _last_sim_tick >= 0 else 1
		var gspeed := maxf(0.25, float(snap.get("game_speed", 1.0)))
		_sim_tick_dt = clampf(0.05 * float(tick_diff) / gspeed, 0.025, 0.12)
		_tick_elapsed = 0.0
		_last_sim_tick = sim_tick
		_sync_units(snap)
		_sync_buildings(snap)
		_sync_animals(snap)
		_sync_resources(snap)
		_sync_projectiles(snap)
		_sync_treasures(snap)
		_sync_enterprises(snap)
		_validate_inspected_entity()
	elif fog_changed:
		# Immediately reveal/hide trees, mines, berries, treasures & enterprise seals when FoW updates!
		_sync_resources(snap)
		_sync_treasures(snap)
		_sync_enterprises(snap)

	snapshot_updated.emit(snap)


func _handle_world_quest_events(events: Array) -> void:
	if vfx_manager == null:
		return
	for ev in events:
		if not (ev is Dictionary):
			continue
		var ev_type: String = str((ev as Dictionary).get("type", ""))
		var pos_v: Variant = (ev as Dictionary).get("pos", Vector3.ZERO)
		var pos: Vector3 = pos_v as Vector3 if pos_v is Vector3 else Vector3.ZERO
		if ev_type == "sunmo_gift":
			_sunmo_burst_timer = 2.6
			var aura_pos := pos if pos.length_squared() > 0.1 else get_local_base_position()
			if vfx_manager.has_method("spawn_sacred_site_captured_burst"):
				vfx_manager.call("spawn_sacred_site_captured_burst", aura_pos, Color(1.0, 0.90, 0.46))
			if vfx_manager.has_method("spawn_era_upgrade_burst"):
				vfx_manager.call("spawn_era_upgrade_burst", aura_pos)
			if vfx_manager.has_method("_spawn_particles"):
				vfx_manager.call("_spawn_particles", aura_pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.92, 0.56), 90, 2.2, 4.2, -0.85, 0.46, Vector3(0.0, 1.0, 0.0), 4.6, VfxManager.ParticleKind.PETAL)
		elif ev_type == "quest_samurai_depart":
			if vfx_manager.has_method("spawn_sacred_site_captured_burst"):
				vfx_manager.call("spawn_sacred_site_captured_burst", pos, Color(1.0, 0.78, 0.86))
			if vfx_manager.has_method("_spawn_particles"):
				vfx_manager.call("_spawn_particles", pos + Vector3(0.0, 1.3, 0.0), Color(1.0, 0.84, 0.62), 110, 2.4, 4.4, -1.35, 0.48, Vector3(0.0, 1.0, 0.0), 5.0, VfxManager.ParticleKind.PETAL)
			if vfx_manager.has_method("_spawn_ring"):
				vfx_manager.call("_spawn_ring", pos + Vector3(0.0, 0.20, 0.0), Color(1.0, 0.84, 0.36), 1.0, 9.5, 1.35, 2.2, vfx_manager._tex_enso_ring, 0.9)
		elif ev_type == "wood_chop":
			_trigger_tree_chop_shake(ev as Dictionary)
		elif ev_type == "forage_gather":
			if vfx_manager.has_method("_spawn_particles"):
				var bpos := pos + Vector3(0.0, 0.72, 0.0)
				vfx_manager.call("_spawn_particles", bpos, Color(0.86, 0.14, 0.24), 5, 0.55, 1.45, -3.6, 0.12, Vector3(0.0, 0.85, 0.0), 0.38, VfxManager.ParticleKind.SPARK)
				vfx_manager.call("_spawn_particles", bpos, Color(0.24, 0.72, 0.30), 6, 0.82, 1.25, -1.35, 0.17, Vector3(0.0, 0.75, 0.0), 0.45, VfxManager.ParticleKind.PETAL)
		elif ev_type == "butcher_gather":
			if vfx_manager.has_method("_spawn_particles"):
				var cpos := pos + Vector3(0.0, 0.32, 0.0)
				vfx_manager.call("_spawn_particles", cpos, Color(0.95, 0.72, 0.42), 5, 0.42, 1.35, -2.8, 0.11, Vector3(0.0, 0.80, 0.0), 0.30, VfxManager.ParticleKind.SPARK)
				vfx_manager.call("_spawn_particles", cpos, Color(0.78, 0.24, 0.20), 4, 0.48, 0.95, -0.45, 0.19, Vector3(0.0, 0.55, 0.0), 0.28, VfxManager.ParticleKind.CLOUD)
		elif ev_type == "build_hammer":
			var b_id: int = int((ev as Dictionary).get("entity_id", -1))
			if b_id >= 0:
				_bldg_hammer_jolts[b_id] = 1.0
		elif ev_type == "ozutsu_fired":
			var o_uid: int = int((ev as Dictionary).get("entity_id", -1))
			if _unit_pool.has(o_uid):
				var orec: Dictionary = _unit_pool[o_uid]
				var onode: Node3D = orec.get("node", null) as Node3D
				if onode != null and is_instance_valid(onode):
					var fwd := Vector3(sin(onode.rotation.y), 0.0, cos(onode.rotation.y))
					var muzzle_p := onode.position + fwd * 1.95 + Vector3(0.0, 1.15, 0.0)
					if vfx_manager.has_method("_spawn_particles"):
						vfx_manager.call("_spawn_particles", muzzle_p, Color(1.0, 0.86, 0.34), 18, 1.8, 5.2, -2.5, 0.34, fwd * 2.8, 0.42, VfxManager.ParticleKind.FLAME)
						vfx_manager.call("_spawn_particles", muzzle_p + fwd * 0.3, Color(0.24, 0.22, 0.24), 14, 1.1, 3.2, 0.9, 0.46, fwd * 1.4 + Vector3(0, 0.8, 0), 0.72, VfxManager.ParticleKind.CLOUD)
		elif ev_type == "corpse_blast_launch":
			var b_uid: int = int((ev as Dictionary).get("entity_id", -1))
			var b_origin := pos
			var dir_xz := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
			var target_dict: Dictionary = {}
			var cur_pos := pos
			if _unit_pool.has(b_uid):
				target_dict = _unit_pool[b_uid] as Dictionary
				var unode: Node3D = target_dict.get("node", null) as Node3D
				cur_pos = unode.position if (unode != null and is_instance_valid(unode)) else (target_dict.get("target_pos", pos) as Vector3)
			else:
				for drec_i in _dying_pool:
					if int(drec_i.get("uid", -1)) == b_uid:
						target_dict = drec_i
						var dn_i: Node3D = drec_i.get("node", null) as Node3D
						if dn_i != null and is_instance_valid(dn_i):
							cur_pos = dn_i.position
						break
			if not target_dict.is_empty():
				var delta_xz := Vector2(cur_pos.x - b_origin.x, cur_pos.z - b_origin.z)
				if delta_xz.length_squared() > 0.02:
					dir_xz = delta_xz.normalized().rotated(randf_range(-0.35, 0.35))
				elif dir_xz.length_squared() < 0.01:
					dir_xz = Vector2(1.0, 0.0)
				else:
					dir_xz = dir_xz.normalized()
				var hspd := randf_range(9.5, 14.5)
				var vup := randf_range(6.8, 10.2)
				_clear_unit_additive_pose(target_dict, target_dict.get("skeleton", null) as Skeleton3D)
				target_dict["blast_launched"] = true
				target_dict["blast_landed"] = false
				target_dict["blast_active"] = true
				var start_bpos := Vector3(cur_pos.x, maxf(cur_pos.y, sample_terrain_height(cur_pos.x, cur_pos.z) + 0.12), cur_pos.z)
				target_dict["blast_pos"] = start_bpos
				target_dict["blast_land_pos"] = start_bpos
				target_dict["blast_vel"] = Vector3(dir_xz.x * hspd, vup, dir_xz.y * hspd)
				target_dict["blast_bounced"] = false
				target_dict["blast_ang_vel"] = Vector3(randf_range(6.0, 11.5), randf_range(-4.0, 4.0), randf_range(-7.0, 7.0))
				target_dict["blast_rot"] = Vector3.ZERO
		elif ev_type == "ram_cart_explode":
			var c_uid: int = int((ev as Dictionary).get("entity_id", -1))
			if c_uid >= 0 and _unit_pool.has(c_uid):
				var crec := _unit_pool[c_uid] as Dictionary
				crec["cart_exploded"] = true
				var cn := crec.get("node", null) as Node3D
				if cn != null and is_instance_valid(cn):
					cn.visible = false
				selected_unit_ids.erase(c_uid)
			var filtered_dying: Array[Dictionary] = []
			for drec_c in _dying_pool:
				var duid_c := int(drec_c.get("uid", -1))
				var dkind_c := int(drec_c.get("kind", -1))
				var dn_c := drec_c.get("node", null) as Node3D
				var near_blast := (dkind_c == 32 and dn_c != null and is_instance_valid(dn_c) and Vector2(dn_c.position.x - pos.x, dn_c.position.z - pos.z).length() <= 3.0)
				if (c_uid >= 0 and duid_c == c_uid) or near_blast:
					if dn_c != null and is_instance_valid(dn_c):
						dn_c.queue_free()
				else:
					filtered_dying.append(drec_c)
			_dying_pool = filtered_dying
		elif ev_type == "projectile_hit":
			var det: String = str((ev as Dictionary).get("detail", ""))
			if vfx_manager.has_method("spawn_stuck_arrow"):
				if det.begins_with("arrow_unit:") or det.begins_with("fire_arrow_unit:"):
					var is_f := det.begins_with("fire_arrow_unit:")
					var body_s := det.substr(16 if is_f else 11)
					var segs := body_s.split(":")
					var tgt_uid := int(segs[0]) if segs.size() >= 1 else -1
					var fdir := Vector3(randf_range(-0.35, 0.35), -0.32, randf_range(-0.35, 0.35))
					if segs.size() >= 2:
						var xy := segs[1].split(",")
						if xy.size() >= 2:
							fdir = Vector3(float(xy[0]), -0.28 * maxf(1.0, Vector2(float(xy[0]), float(xy[1])).length() * 0.16), float(xy[1]))
					var attach_info := _find_unit_or_corpse_attach_info(tgt_uid)
					var attach_n: Node3D = attach_info.get("node", null) as Node3D
					var attach_skel: Skeleton3D = attach_info.get("skeleton", null) as Skeleton3D
					if attach_n != null and is_instance_valid(attach_n) and attach_n.visible:
						var f_norm := fdir.normalized() if fdir.length_squared() > 0.0001 else Vector3(0.0, -0.35, 1.0).normalized()
						var bone_idx: int = -1
						if attach_skel != null and is_instance_valid(attach_skel):
							for b_cand in ["chest", "spine1", "spine", "hip"]:
								var bi := attach_skel.find_bone(b_cand)
								if bi >= 0:
									bone_idx = bi
									break
						if attach_skel != null and bone_idx >= 0:
							# Attach directly to live chest/spine bone so arrow collapses DOWN onto the earth WITH the fallen corpse!
							var bone_global: Transform3D = attach_skel.global_transform * attach_skel.get_bone_global_pose(bone_idx)
							var bone_basis_inv: Basis = bone_global.basis.orthonormalized().inverse()
							var local_dir := (bone_basis_inv * f_norm).normalized()
							var up_r := Vector3.UP if absf(local_dir.y) < 0.94 else Vector3.RIGHT
							var r_v := up_r.cross(local_dir).normalized()
							var u_v := local_dir.cross(r_v).normalized()
							var l_basis := Basis(r_v, u_v, local_dir)
							# Embed shaft firmly right inside the chest armor (bone-space units ~2x world meters)
							var l_off := Vector3(randf_range(-0.18, 0.18), randf_range(-0.14, 0.18), randf_range(-0.14, 0.16)) - local_dir * 0.14
							vfx_manager.call("spawn_stuck_arrow", bone_global * l_off, f_norm, is_f, attach_n, l_off, l_basis, attach_skel, bone_idx)
						else:
							var local_dir := (attach_n.global_transform.basis.inverse() * f_norm).normalized()
							var up_r := Vector3.UP if absf(local_dir.y) < 0.94 else Vector3.RIGHT
							var r_v := up_r.cross(local_dir).normalized()
							var u_v := local_dir.cross(r_v).normalized()
							var l_basis := Basis(r_v, u_v, local_dir)
							var l_off := Vector3(randf_range(-0.18, 0.18), randf_range(0.88, 1.38), randf_range(-0.16, 0.16)) - local_dir * 0.12
							vfx_manager.call("spawn_stuck_arrow", attach_n.to_global(l_off), f_norm, is_f, attach_n, l_off, l_basis)
					else:
						vfx_manager.call("spawn_stuck_arrow", pos, Vector3(fdir.x, -maxf(1.2, absf(fdir.y)), fdir.z), is_f)
				elif det.begins_with("arrow_ground:") or det.begins_with("fire_arrow_ground:") or det.begins_with("arrow_rain:") or det.begins_with("fire_arrow_rain:"):
					var is_fg := det.begins_with("fire_")
					var colon_i := det.find(":")
					var parts := det.substr(colon_i + 1).split(",") if colon_i >= 0 else PackedStringArray()
					var dir_v := Vector3(0.0, -1.6, 0.35)
					if parts.size() >= 2:
						dir_v = Vector3(float(parts[0]), -maxf(1.85, Vector2(float(parts[0]), float(parts[1])).length() * 0.32), float(parts[1]))
					var g_y := sample_terrain_height(pos.x, pos.z) + 0.04
					vfx_manager.call("spawn_stuck_arrow", Vector3(pos.x, g_y, pos.z), dir_v, is_fg)
				elif det == "arrow" or det == "fire_arrow" or det == "fire:arrow" or det == "shiro_arrow" or det == "fire:shiro_arrow":
					var g_y2 := sample_terrain_height(pos.x, pos.z) + 0.04
					vfx_manager.call("spawn_stuck_arrow", Vector3(pos.x, g_y2, pos.z), Vector3(randf_range(-0.45, 0.45), -1.35, randf_range(-0.45, 0.45)), "fire" in det)
		elif ev_type == "under_attack":
			var ev_team: int = int((ev as Dictionary).get("team", -1))
			if ev_team == local_team:
				tactical_ping.emit(pos, "under_attack")
		elif ev_type == "hero_tanzen_decapitate":
			# Mark victim nearest impact as decapitated so its 3D head hides to match the tumbling severed head!
			var best_uid := -1
			var best_d2 := 10.24
			for u_id_v in _unit_pool.keys():
				var u_rec: Dictionary = _unit_pool[u_id_v]
				if int(u_rec.get("kind", -1)) == 30:
					continue
				var up_v: Vector3 = u_rec.get("target_pos", Vector3.ZERO) as Vector3
				var dd := Vector2(up_v.x - pos.x, up_v.z - pos.z).length_squared()
				if dd < best_d2:
					best_d2 = dd
					best_uid = int(u_id_v)
			if best_uid >= 0 and _unit_pool.has(best_uid):
				var vrec: Dictionary = _unit_pool[best_uid]
				vrec["decapitated"] = true
			for drec_d in _dying_pool:
				if int(drec_d.get("uid", -1)) == best_uid:
					drec_d["decapitated"] = true
				else:
					var dn_d: Node3D = drec_d.get("node", null) as Node3D
					if dn_d != null and is_instance_valid(dn_d):
						var dd2 := Vector2(dn_d.position.x - pos.x, dn_d.position.z - pos.z).length_squared()
						if dd2 < 4.5:
							drec_d["decapitated"] = true
							var dskel := drec_d.get("skeleton", null) as Skeleton3D
							if dskel != null and is_instance_valid(dskel):
								var hi := dskel.find_bone("Head")
								if hi < 0:
									hi = dskel.find_bone("head")
								if hi >= 0:
									dskel.set_bone_pose_scale(hi, Vector3(0.01, 0.01, 0.01))


func _trigger_tree_chop_shake(ev: Dictionary) -> void:
	var rid: int = int(ev.get("entity_id", -1))
	var pos_v: Variant = ev.get("pos", Vector3.ZERO)
	var pos: Vector3 = pos_v as Vector3 if pos_v is Vector3 else Vector3.ZERO
	var rrec: Dictionary = {}
	if rid >= 0 and _resource_records.has(rid):
		rrec = _resource_records[rid] as Dictionary
	else:
		# Fallback lookup by nearest tree to chop coordinates
		var best_d2 := 9.0
		for cand_id in _resource_records.keys():
			var c: Dictionary = _resource_records[cand_id] as Dictionary
			var ck: int = int(c.get("kind", -1))
			if ck < 0 or ck > 3:
				continue
			var cp: Vector3 = c["pos"] as Vector3
			var d2 := Vector2(cp.x - pos.x, cp.z - pos.z).length_squared()
			if d2 < best_d2:
				best_d2 = d2
				rid = int(cand_id)
				rrec = c
	if rrec.is_empty():
		return
	var kind: int = int(rrec.get("kind", -1))
	if kind < 0 or kind > 3:
		return

	var tree_pos: Vector3 = rrec["pos"] as Vector3
	var tree_rot: float = float(rrec.get("rot", 0.0))
	var tree_sc: float = float(rrec.get("scale", 1.0))

	# Compute strike direction away from the chopping villager in the tree's local XZ frame
	var wx := 1.0
	var wz := 0.0
	var lbl: String = str(ev.get("label", ""))
	if "," in lbl:
		var parts := lbl.split(",")
		if parts.size() >= 2:
			var dx := tree_pos.x - float(parts[0])
			var dz := tree_pos.z - float(parts[1])
			var ln := sqrt(dx * dx + dz * dz)
			if ln > 0.05:
				wx = dx / ln
				wz = dz / ln
	else:
		var rand_a := fmod(float(rid) * 1.618 + _sim_time * 3.1, TAU)
		wx = cos(rand_a)
		wz = sin(rand_a)

	# Rotate world direction by -tree_rot into tree local space so crown whips directly away from the axe!
	var c_r := cos(-tree_rot)
	var s_r := sin(-tree_rot)
	var lx := wx * c_r - wz * s_r
	var lz := wx * s_r + wz * c_r

	_tree_shakes[rid] = {
		"amp": 1.05,
		"phase": 0.0,
		"lx": lx,
		"lz": lz,
	}
	_write_tree_shake_custom(rrec, Color(1.05, lx, lz, 0.0))

	# Shower 10-12 individual fluttering species-colored leaves / sakura petals / needles right out of the chopped crown!
	var leaf_col := Color(0.99, 0.74, 0.84) # Sakura petals
	if kind == 1:
		leaf_col = Color(0.32, 0.82, 0.40) # Bamboo fresh jade blades
	elif kind == 2:
		leaf_col = Color(0.94, 0.32, 0.15) # Maple autumn crimson leaves
	elif kind == 3:
		leaf_col = Color(0.22, 0.56, 0.30) # Mountain pine emerald needles
	var sc_clamped := maxf(0.85, tree_sc)
	var burst_n := randi_range(10, 12)
	for _li in range(burst_n):
		var a_off := randf_range(0.0, TAU)
		var r_off := randf_range(0.25, 1.55) * sc_clamped
		var lpos := tree_pos + Vector3(cos(a_off) * r_off, randf_range(3.2, 5.0) * sc_clamped, sin(a_off) * r_off)
		var lvel := Vector3(wx * randf_range(0.45, 1.25) + randf_range(-0.65, 0.65), randf_range(0.25, 0.95), wz * randf_range(0.45, 1.25) + randf_range(-0.65, 0.65))
		var c_var := randf_range(0.92, 1.08)
		var p_col := Color(clampf(leaf_col.r * c_var, 0.0, 1.0), clampf(leaf_col.g * c_var, 0.0, 1.0), clampf(leaf_col.b * c_var, 0.0, 1.0), 0.96)
		_spawn_falling_leaf(lpos, p_col, lvel, randf_range(3.2, 4.6), randf_range(0.85, 1.28))
	if vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
		var crown_pos := tree_pos + Vector3(0.0, 3.6 * sc_clamped, 0.0)
		vfx_manager.call("_spawn_particles", crown_pos, leaf_col, 8, 1.85, 1.85, -1.05, 0.24, Vector3(wx * 0.40, 0.45, wz * 0.40), 1.35, VfxManager.ParticleKind.PETAL)


func _write_tree_shake_custom(rrec: Dictionary, custom_val: Color) -> void:
	var k: int = int(rrec.get("kind", -1))
	if k < 0 or k > 3 or not _res_multimeshes.has(k):
		return
	var inst_idx: int = int(rrec.get("mm_inst_idx", -1))
	var cidx: int = int(rrec.get("mm_chunk_idx", -1))
	if inst_idx < 0 or cidx < 0:
		return
	var entry: Variant = _res_multimeshes[k]
	if entry is Array:
		var chunks: Array = entry as Array
		if cidx < chunks.size():
			var pair: Array = chunks[cidx]
			var mm_c: MultiMesh = (pair[0] as MultiMeshInstance3D).multimesh
			var mm_f: MultiMesh = (pair[1] as MultiMeshInstance3D).multimesh
			if inst_idx < mm_c.visible_instance_count:
				mm_c.set_instance_custom_data(inst_idx, custom_val)
				mm_f.set_instance_custom_data(inst_idx, custom_val)


func _update_tree_shakes(dt: float) -> void:
	if _tree_shakes.is_empty():
		return
	var expired: Array[int] = []
	for rid_v in _tree_shakes.keys():
		var rid: int = int(rid_v)
		var sh: Dictionary = _tree_shakes[rid] as Dictionary
		var amp: float = float(sh["amp"]) * exp(-3.45 * dt)
		var ph: float = float(sh["phase"]) + dt * 26.5
		if amp < 0.015 or not _resource_records.has(rid):
			if _resource_records.has(rid):
				_write_tree_shake_custom(_resource_records[rid] as Dictionary, Color(0.0, 0.0, 0.0, 0.0))
			expired.append(rid)
		else:
			sh["amp"] = amp
			sh["phase"] = ph
			_write_tree_shake_custom(_resource_records[rid] as Dictionary, Color(amp, float(sh["lx"]), float(sh["lz"]), ph))
	for rid in expired:
		_tree_shakes.erase(rid)


func _get_focus_world_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var fwd := -cam.global_transform.basis.z
		if fwd.y < -0.1:
			var t := clampf(-cam.global_position.y / fwd.y, 0.0, 95.0)
			return cam.global_position + fwd * t
		return Vector3(cam.global_position.x, 0.0, cam.global_position.z)
	return get_local_base_position()


func _dist_xz(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _get_unit_kind_key(kind: int) -> String:
	if kind >= 0 and kind < units_meta.size():
		return str((units_meta[kind] as Dictionary).get("key", ""))
	return ""


func _lookup_unit_event_info(entity_id: int) -> Dictionary:
	if not _unit_pool.has(entity_id):
		return {}
	var rec: Dictionary = _unit_pool[entity_id]
	var node: Node3D = rec["node"]
	var pos: Vector3 = node.position if (node != null and is_instance_valid(node)) else (rec["target_pos"] as Vector3)
	var yaw: float = node.rotation.y if (node != null and is_instance_valid(node)) else float(rec["target_rot"])
	var fl_ev: int = int(rec.get("flags", 0))
	return {
		"kind": int(rec["kind"]),
		"kind_key": _get_unit_kind_key(int(rec["kind"])),
		"pos": pos,
		"yaw": yaw,
		"blood_mode": (fl_ev & FLAG_TANZEN_DEMON_BLOOD) != 0,
	}


func _is_inside_paved_building_footprint(pos: Vector3) -> bool:
	for brec in _bldg_pool.values():
		var bkind: int = int(brec["kind"])
		if bkind != 0 and bkind != 15 and bkind != 9 and bkind != 11: # TC, Castle, Forge, Market stone plazas
			continue
		var bpos: Vector3 = brec["pos"]
		var brad: float = float(brec["radius"]) + 0.85
		var dx := pos.x - bpos.x
		var dz := pos.z - bpos.z
		if dx * dx + dz * dz <= brad * brad:
			return true
	return false


func _sync_units(snap: Dictionary) -> void:
	var count: int = int(snap.get("unit_count", 0))
	var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("unit_rotations", PackedFloat32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var max_hps: PackedFloat32Array = snap.get("unit_max_hp", PackedFloat32Array())
	var anims: PackedInt32Array = snap.get("unit_anims", PackedInt32Array())
	var flags_arr: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
	var possessing_ids: PackedInt32Array = snap.get("unit_possessing_ids", PackedInt32Array())
	var possess_progs: PackedFloat32Array = snap.get("unit_possess_progress", PackedFloat32Array())
	var being_possessed_arr: PackedInt32Array = snap.get("unit_being_possessed_by", PackedInt32Array())
	var dance_drained_arr: PackedInt32Array = snap.get("unit_dance_drained_by", PackedInt32Array())
	var stances: PackedInt32Array = snap.get("unit_stances", PackedInt32Array())
	var formations: PackedInt32Array = snap.get("unit_formations", PackedInt32Array())
	var hero_levels: PackedInt32Array = snap.get("unit_hero_levels", PackedInt32Array())
	var hero_manas: PackedFloat32Array = snap.get("unit_hero_mana", PackedFloat32Array())
	var hero_max_manas: PackedFloat32Array = snap.get("unit_hero_max_mana", PackedFloat32Array())
	var devour_victim_ids: PackedInt32Array = snap.get("unit_devour_victim_ids", PackedInt32Array())
	var devour_progs: PackedFloat32Array = snap.get("unit_devour_progress", PackedFloat32Array())
	var attack_progs: PackedFloat32Array = snap.get("unit_attack_progress", PackedFloat32Array())
	var eff_atks: PackedFloat32Array = snap.get("unit_effective_atk", PackedFloat32Array())

	var focus := _get_focus_world_pos()
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false

	var seen: Dictionary = {}
	for i in range(count):
		var uid := ids[i]
		seen[uid] = true
		var kind := kinds[i]
		var team := teams[i]
		var pos := positions[i]
		var rot := rots[i]
		var hp := hps[i]
		var max_hp := maxf(1.0, max_hps[i])
		var anim_id := anims[i]
		var fl := flags_arr[i]

		var rec: Dictionary
		if not _unit_pool.has(uid):
			rec = _create_unit_stub(uid, kind, team, pos, rot)
			rec["joro_morph"] = 1.0 if (fl & FLAG_JOROGUMO_MUTATED) != 0 else 0.0
			_unit_pool[uid] = rec
			var garrisoned_init := (fl & FLAG_GARRISONED) != 0
			# Classic RTS Fog-of-War law: in explored-not-visible fog (1), ALL non-local units (enemy AND neutral) stay hidden!
			var fog_ok := (team == local_team) or reveal_all or _is_world_pos_visible_fog(pos.x, pos.z)
			if not garrisoned_init and fog_ok and _dist_xz(pos, focus) <= 72.0:
				_materialize_unit_visual(rec)
		else:
			rec = _unit_pool[uid]

		var prev_pos: Vector3 = rec["target_pos"]
		var prev_rot: float = float(rec["target_rot"])
		var prev_hp: float = float(rec.get("prev_hp", hp))
		rec["prev_sim_pos"] = prev_pos
		rec["prev_sim_rot"] = prev_rot
		rec["target_pos"] = pos
		rec["target_rot"] = rot
		var horiz_dist := Vector2(pos.x - prev_pos.x, pos.z - prev_pos.z).length()
		var inst_speed := horiz_dist / maxf(0.025, _sim_tick_dt)
		rec["move_speed"] = lerpf(float(rec.get("move_speed", 0.0)), inst_speed, 0.55)
		rec["hp"] = hp
		rec["max_hp"] = max_hp
		rec["prev_hp"] = hp
		rec["anim"] = anim_id
		rec["flags"] = fl
		rec["team"] = team
		rec["kind"] = kind
		rec["possessing_target_id"] = possessing_ids[i] if i < possessing_ids.size() else -1
		rec["possess_progress"] = possess_progs[i] if i < possess_progs.size() else 0.0
		rec["being_possessed_by"] = being_possessed_arr[i] if i < being_possessed_arr.size() else -1
		rec["dance_drained_by"] = dance_drained_arr[i] if i < dance_drained_arr.size() else -1
		rec["stance"] = stances[i] if i < stances.size() else 0
		rec["formation"] = formations[i] if i < formations.size() else 0
		rec["hero_level"] = hero_levels[i] if i < hero_levels.size() else 0
		rec["hero_mana"] = hero_manas[i] if i < hero_manas.size() else 0.0
		rec["hero_max_mana"] = hero_max_manas[i] if i < hero_max_manas.size() else 0.0
		var prev_dev_vic: int = int(rec.get("devour_victim_id", -1))
		var cur_dev_vic: int = devour_victim_ids[i] if i < devour_victim_ids.size() else -1
		var cur_dev_prog: float = devour_progs[i] if i < devour_progs.size() else 0.0
		rec["devour_victim_id"] = cur_dev_vic
		rec["devour_progress"] = cur_dev_prog
		if cur_dev_vic != prev_dev_vic:
			rec["devour_burst_fired"] = false
			rec["devour_start_pos"] = Vector3.ZERO
			rec["devour_has_start"] = false
		rec["attack_progress"] = attack_progs[i] if i < attack_progs.size() else 0.0
		rec["effective_attack"] = eff_atks[i] if i < eff_atks.size() else -1.0

		var garrisoned := (fl & FLAG_GARRISONED) != 0
		rec["garrisoned"] = garrisoned
		var unode: Node3D = rec["node"]
		if garrisoned and unode != null:
			unode.visible = false

		# First-Sight Enemy Detection Alert (! / 発見! + minimap sonar ping) when hostile enters local FoW!
		var is_hostile_spotted := is_hostile_team(team) and (fl & FLAG_STEALTHED) == 0 and not garrisoned and hp > 0.0
		if is_hostile_spotted and _sim_time > 2.2 and not _spotted_enemy_ids.has(uid):
			if _is_world_pos_visible_fog(pos.x, pos.z):
				_spotted_enemy_ids[uid] = true
				var far_from_last := pos.distance_to(_last_spot_ping_pos) > 16.0
				if (_sim_time - _last_spot_ping_time) >= 3.5 or far_from_last:
					_last_spot_ping_time = _sim_time
					_last_spot_ping_pos = pos
					var is_major := kind in [8, 9, 15, 16, 17, 18, 19, 20, 21, 30, 31]
					if vfx_manager != null and vfx_manager.has_method("spawn_enemy_spotted"):
						vfx_manager.call("spawn_enemy_spotted", pos, is_major)
					tactical_ping.emit(pos, "enemy_spotted")
					var sm_spot := get_node_or_null("/root/SoundManager")
					if sm_spot != null and sm_spot.has_method("play"):
						sm_spot.play("ui_click", -8.0, 0.08, 250)

		# Clean subtle visual Hit-Flash (0.45 -> 0 over 0.14s) with ZERO positional jitter/shake on damage!
		if not garrisoned and unode != null and unode.visible and hp < prev_hp - 0.01:
			rec["hit_flash"] = 0.45
			rec["hit_flash_dirty"] = true

		# Spawn water wading ripple when moving across river fords / shallows (hidden if enemy stealthed!)
		var stealth_hidden_fx := is_enemy_stealthed_hidden(team, fl)
		if (not stealth_hidden_fx) and (not garrisoned) and unode != null and unode.visible and _ripple_cooldown <= 0.0 and pos.y <= 0.28 and pos.distance_squared_to(prev_pos) > 0.02:
			_spawn_water_ripple(pos.x, pos.z, 0.72)
			_ripple_cooldown = 0.22
		# Subtle footstep / hoof dust puffs when moving across ground
		elif (not stealth_hidden_fx) and (not garrisoned) and unode != null and unode.visible and _dust_spawn_cd <= 0.0 and pos.y > 0.28 and inst_speed > 1.8 and (fl & FLAG_FLYING) == 0:
			var is_cav := kind in [4, 11, 28]
			_spawn_dust_puff(pos, 1.35 if is_cav else 0.72)
			_dust_spawn_cd = 0.09 if is_cav else 0.16

		# Apply unit animation & runtime gameplay mesh/bone hooks (only when visible — re-synced instantly upon entering view!)
		if unode != null and unode.visible:
			_apply_unit_runtime_hooks(rec, kind, anim_id, fl, team)

	# Despawn dead/removed units -> Cinematic 1.25s Death Queue + Sumi-e ink puff (capped at 24 corpses)
	for uid in _unit_pool.keys():
		if not seen.has(uid):
			var dead_rec: Dictionary = _unit_pool[uid]
			var n: Node3D = dead_rec["node"]
			if n != null and is_instance_valid(n):
				var was_garrisoned := bool(dead_rec.get("garrisoned", false))
				var is_cart_exploded := bool(dead_rec.get("cart_exploded", false))
				if n.visible and not was_garrisoned and not is_cart_exploded and _dying_pool.size() < MAX_DYING_CORPSES:
					_enqueue_dying_unit(dead_rec)
				else:
					n.queue_free()
			_unit_pool.erase(uid)


func _enqueue_dying_unit(dead_rec: Dictionary) -> void:
	var n: Node3D = dead_rec["node"]
	if n == null or not is_instance_valid(n):
		return
	var dead_uid: int = int(dead_rec.get("id", -1))
	if dead_uid >= 0:
		for existing in _dying_pool:
			if int(existing.get("uid", -1)) == dead_uid:
				n.queue_free()
				return
	# Clear any active IK/stance modifier immediately & hide frost tomb so dying skeleton collapses freely!
	_clear_unit_additive_pose(dead_rec, dead_rec.get("skeleton", null) as Skeleton3D)
	var d_hooks: Dictionary = dead_rec.get("hooks", {})
	var ft_hide := d_hooks.get("frozen_tomb", null) as Node3D
	if ft_hide != null and is_instance_valid(ft_hide):
		ft_hide.visible = false
	if bool(dead_rec.get("decapitated", false)):
		var dskel0 := dead_rec.get("skeleton", null) as Skeleton3D
		if dskel0 != null and is_instance_valid(dskel0):
			var h_idx := dskel0.find_bone("Head")
			if h_idx < 0:
				h_idx = dskel0.find_bone("head")
			if h_idx >= 0:
				dskel0.set_bone_pose_scale(h_idx, Vector3(0.01, 0.01, 0.01))
	# Disable clicking & spring physics on dying corpse immediately
	var pc := n.get_node_or_null("PickCollider")
	if pc is CollisionObject3D:
		(pc as CollisionObject3D).collision_layer = 0
		if pc is Area3D:
			(pc as Area3D).monitorable = false
	for sb_var in dead_rec.get("spring_sims", []):
		if is_instance_valid(sb_var):
			(sb_var as SpringBoneSimulator3D).active = false
	var atree: AnimationTree = dead_rec.get("anim_tree", null)
	if atree != null and is_instance_valid(atree):
		atree.active = false
	var ap: AnimationPlayer = dead_rec.get("anim_player", null)
	var already_played_death := (str(dead_rec.get("last_clip", "")) == "Death") or (int(dead_rec.get("anim", 0)) == 23)
	if ap != null and is_instance_valid(ap):
		if ap.has_animation("Death"):
			var danim := ap.get_animation("Death")
			if danim != null:
				danim.loop_mode = Animation.LOOP_NONE
			# NEVER restart Death from frame 0 if the corpse already played Death while in C# Units!
			if not already_played_death:
				ap.speed_scale = 1.0
				ap.play("Death", 0.08)
		else:
			ap.pause()
	if vfx_manager != null:
		vfx_manager.spawn_death_ink_puff(n.position, bool(dead_rec.get("is_focal_star", false)))
	var was_blast_landed := bool(dead_rec.get("blast_landed", false))
	var blast_land_p: Vector3 = dead_rec.get("blast_land_pos", n.position) as Vector3
	var g_y := sample_terrain_height(blast_land_p.x, blast_land_p.z) if was_blast_landed else sample_terrain_height(n.position.x, n.position.z)
	var base_y_val := blast_land_p.y if was_blast_landed else n.position.y
	_dying_pool.append({
		"uid": dead_uid,
		"kind": int(dead_rec.get("kind", -1)),
		"node": n,
		"skeleton": dead_rec.get("skeleton", null),
		"base_y": base_y_val,
		"ground_y": g_y,
		"corpse_root_bone": -2,
		"death_ground_age": float(dead_rec.get("death_ground_age", 0.5)),
		"base_scale": n.scale,
		"age": 0.0,
		"max_age": 2.4 if already_played_death else 3.2,
		"claimed_by_demon": false,
		"blast_launched": bool(dead_rec.get("blast_launched", false)),
		"blast_landed": was_blast_landed,
		"blast_land_pos": blast_land_p,
		"blast_land_rot": dead_rec.get("blast_land_rot", n.rotation),
		"blast_active": bool(dead_rec.get("blast_active", false)),
		"blast_pos": dead_rec.get("blast_pos", n.position),
		"blast_vel": dead_rec.get("blast_vel", Vector3.ZERO),
		"blast_bounced": bool(dead_rec.get("blast_bounced", false)),
		"blast_ang_vel": dead_rec.get("blast_ang_vel", Vector3.ZERO),
		"blast_rot": dead_rec.get("blast_rot", Vector3.ZERO),
	})


func _find_unit_or_corpse_attach_info(uid: int) -> Dictionary:
	if uid < 0:
		return {}
	if _unit_pool.has(uid):
		var urec: Dictionary = _unit_pool[uid]
		var un: Node3D = urec.get("node", null) as Node3D
		if un != null and is_instance_valid(un):
			return { "node": un, "skeleton": urec.get("skeleton", null) }
	for drec in _dying_pool:
		if int(drec.get("uid", -1)) == uid:
			var dn: Node3D = drec.get("node", null) as Node3D
			if dn != null and is_instance_valid(dn):
				return { "node": dn, "skeleton": drec.get("skeleton", null) }
	return {}


func _find_unit_or_corpse_node(uid: int) -> Node3D:
	var info := _find_unit_or_corpse_attach_info(uid)
	return info.get("node", null) as Node3D


func _find_dying_corpse_rec(uid: int) -> Dictionary:
	if uid < 0:
		return {}
	for drec in _dying_pool:
		if int(drec.get("uid", -1)) == uid:
			return drec
	return {}


func _is_world_pos_visible_fog(wx: float, wz: float) -> bool:
	var n := grid_size
	if fog_bytes.size() != n * n:
		return true
	var half := world_size * 0.5
	var gx := clampi(int((wx + half) / world_size * float(n)), 0, n - 1)
	var gz := clampi(int((wz + half) / world_size * float(n)), 0, n - 1)
	return fog_bytes[gz * n + gx] >= 2


func _is_world_pos_explored_fog(wx: float, wz: float) -> bool:
	var n := grid_size
	if fog_bytes.size() != n * n:
		return true
	var half := world_size * 0.5
	var gx := clampi(int((wx + half) / world_size * float(n)), 0, n - 1)
	var gz := clampi(int((wz + half) / world_size * float(n)), 0, n - 1)
	return fog_bytes[gz * n + gx] >= 1


func _is_building_footprint_explored_fog(wx: float, wz: float, rad: float) -> bool:
	# Reveals a building node as soon as ANY edge of its footprint enters explored territory;
	# sobel_ink_post.gdshader then cleanly drapes the unexplored half in 3D volumetric clouds!
	if _is_world_pos_explored_fog(wx, wz):
		return true
	var r := clampf(rad * 0.96, 1.4, 5.2)
	return (
		_is_world_pos_explored_fog(wx + r, wz)
		or _is_world_pos_explored_fog(wx - r, wz)
		or _is_world_pos_explored_fog(wx, wz + r)
		or _is_world_pos_explored_fog(wx, wz - r)
	)


func _is_sphere_in_frustum(planes: Array[Plane], center: Vector3, pad_radius: float) -> bool:
	for pl in planes:
		if pl.distance_to(center) > pad_radius:
			return false
	return true


func _cull_units_staggered(dt_frame: float = 0.016) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	var frustum_planes: Array[Plane] = cam.get_frustum()
	if _cached_gs == null:
		_cached_gs = get_node_or_null("/root/GameSettings")
	var gs := _cached_gs
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var is_stress: bool = gs != null and str(gs.mode) == "StressTest400"
	var gpreset: int = int(gs.graphics_preset) if gs != null else 2

	_anim_lod_frame += 1
	var do_all := not _initial_cull_done
	_initial_cull_done = true
	var spawns_left := 999 if do_all else 6
	var vis_u_cnt := 0

	# Evaluate visibility for ALL units, buildings, and animals every frame (ZERO staggered zoom pop-in/out!)
	for rec in _unit_pool.values():
		spawns_left = _evaluate_unit_cull(rec, frustum_planes, cam_pos, reveal_all, spawns_left, is_stress, gpreset, dt_frame)
		var unode: Node3D = rec["node"]
		if unode != null and unode.visible:
			vis_u_cnt += 1
	_visible_unit_count = vis_u_cnt

	for brec in _bldg_pool.values():
		var bpos: Vector3 = brec["pos"]
		var bteam: int = int(brec["team"])
		var brad_c: float = float(brec.get("radius", 3.0))
		var b_fog_ok := (bteam == local_team) or is_allied_team(bteam) or reveal_all or _is_building_footprint_explored_fog(bpos.x, bpos.z, brad_c)
		var bd := cam_pos.distance_to(bpos)
		# 22m sphere-padded frustum guarantees ZERO roof/wall pop-out on screen edges (2x wider than a Castle!) while culling far behind-camera buildings in StressTest400!
		var b_in_view := b_fog_ok and (bd <= 265.0) and (
			bd < 55.0 or _is_sphere_in_frustum(frustum_planes, bpos + Vector3(0.0, 2.8, 0.0), 22.0)
		)
		var bnode: Node3D = brec["node"]
		if bnode == null:
			if b_in_view and spawns_left > 0:
				_materialize_building_visual(brec)
				spawns_left -= 1
				bnode = brec["node"]
		if bnode != null:
			bnode.visible = b_in_view

	for arec in _animal_pool.values():
		var apos: Vector3 = arec["target_pos"]
		var a_fog_ok := reveal_all or _is_world_pos_visible_fog(apos.x, apos.z)
		var ad := cam_pos.distance_to(apos)
		# 16m sphere-padded frustum culling guarantees ZERO pop-out on screen edges while skipping off-screen skeletal skinning!
		var avis := a_fog_ok and (ad <= 220.0) and (ad < 34.0 or _is_sphere_in_frustum(frustum_planes, apos, 16.0))
		var anode: Node3D = arec["node"]
		if anode == null:
			if avis and spawns_left > 0:
				_materialize_animal_visual(arec)
				spawns_left -= 1
				anode = arec["node"]
		if anode == null:
			continue
		anode.visible = avis
		var sp_on := avis and ad < SPRING_ACTIVE_DIST
		if sp_on != bool(arec["springs_active"]):
			arec["springs_active"] = sp_on
			for sb_var in arec["spring_sims"]:
				if is_instance_valid(sb_var):
					(sb_var as SpringBoneSimulator3D).active = sp_on
		# Keep AnimationTree STRICTLY DISABLED so AnimationPlayer drives real Walk/Run/Idle/Attack clips!
		var at: AnimationTree = arec["anim_tree"]
		if at != null and at.active:
			at.active = false
		var aap: AnimationPlayer = arec.get("anim_player", null)
		if aap != null:
			var a_pause := (not avis) or (ad >= 135.0)
			if a_pause != bool(arec.get("anim_paused", false)):
				arec["anim_paused"] = a_pause
				if a_pause:
					if aap.is_playing():
						aap.pause()
				else:
					var amspd := float(arec.get("move_speed", 0.0))
					var aclip := _resolve_anim_clip(aap, int(arec.get("anim", 0)), amspd, bool(arec.get("loco_moving", amspd > 0.45)))
					if not aclip.is_empty():
						arec["last_clip"] = aclip
						aap.play(aclip, 0.14)
						aap.speed_scale = _compute_animal_speed_scale(aap, aclip, amspd, int(arec.get("kind", 7)))


func _evaluate_unit_cull(rec: Dictionary, frustum_planes: Array[Plane], cam_pos: Vector3, reveal_all: bool, spawns_left: int = 14, is_stress: bool = false, gpreset: int = 2, dt_frame: float = 0.016) -> int:
	var garrisoned: bool = bool(rec["garrisoned"])
	var pos: Vector3 = rec["target_pos"]
	var team: int = int(rec["team"])
	var is_focal: bool = bool(rec.get("is_focal_star", false))
	var fl_cull: int = int(rec.get("flags", 0))
	var enemy_hidden_stealth := is_enemy_stealthed_hidden(team, fl_cull)

	# Explored-not-visible (fog == 1) shows ONLY static buildings & terrain — ALL enemy and neutral units require live vision (fog == 2)!
	var fog_vis := (not enemy_hidden_stealth) and ((team == local_team) or is_allied_team(team) or reveal_all or _is_world_pos_visible_fog(pos.x, pos.z))
	var d := cam_pos.distance_to(pos)
	var max_d := (195.0 if is_focal else 165.0) if is_stress else 255.0
	# 16m sphere-padded frustum guarantees ZERO screen-edge pop-out while skipping off-screen 400-unit skeletal CPU skinning!
	var in_view := (not garrisoned) and fog_vis and (d <= max_d) and (
		d < 36.0 or _is_sphere_in_frustum(frustum_planes, pos + Vector3(0.0, 1.2, 0.0), 16.0)
	)

	var node: Node3D = rec["node"]
	if node == null:
		if in_view and spawns_left > 0:
			_materialize_unit_visual(rec)
			spawns_left -= 1
			node = rec["node"]
		else:
			return spawns_left
	if node == null:
		return spawns_left

	var was_vis := node.visible
	node.visible = in_view
	if in_view and not was_vis:
		node.position = pos
		node.rotation.y = float(rec["target_rot"])
		rec["prev_world_pos"] = pos
		_apply_unit_runtime_hooks(rec, int(rec["kind"]), int(rec["anim"]), int(rec["flags"]), team)

	# Preset-aware distance-gated shadows on primary unit shadow meshes ONLY (slashes DrawCalls by 60-75%!)
	var shad_max_d: float = 0.0
	if gpreset == 0:
		shad_max_d = 0.0
	elif gpreset == 1:
		shad_max_d = 54.0 if is_focal else 34.0
	elif gpreset == 2:
		shad_max_d = 74.0 if is_focal else 50.0
	else:
		shad_max_d = 92.0 if is_focal else (58.0 if is_stress else 66.0)
	var want_shadow := in_view and (shad_max_d > 0.1) and (d < shad_max_d)
	if want_shadow != bool(rec.get("shadow_on", true)):
		rec["shadow_on"] = want_shadow
		var sh_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sh_list: Array = rec.get("shadow_meshes", [])
		for mi_v in sh_list:
			var mi: MeshInstance3D = mi_v as MeshInstance3D
			if is_instance_valid(mi):
				mi.cast_shadow = sh_mode

	var spring_on := in_view and d < SPRING_ACTIVE_DIST
	if spring_on != bool(rec["springs_active"]):
		rec["springs_active"] = spring_on
		for sb_var in rec["spring_sims"]:
			var sb: SpringBoneSimulator3D = sb_var
			if is_instance_valid(sb):
				sb.active = spring_on

	# Distance-gate GDScript 2-Bone Palm IK (StanceSkeletonModifier): active close-up where weapon grip detail is visible,
	# disabled at far RTS zoom or offscreen to avoid ~15ms/frame of redundant Skeleton3D hierarchy rebuilds!
	var smod: SkeletonModifier3D = rec.get("stance_mod", null) as SkeletonModifier3D
	if smod != null and is_instance_valid(smod):
		var ik_max_d: float = 44.0 if is_focal else (18.0 if gpreset == 0 else (24.0 if gpreset == 1 else (28.0 if gpreset == 2 else 34.0)))
		var ik_on := in_view and (d < ik_max_d)
		if ik_on != bool(rec.get("ik_active", true)):
			rec["ik_active"] = ik_on
			smod.active = ik_on

	var ap: AnimationPlayer = rec["anim_player"]
	if ap != null:
		var should_pause := (not in_view) or (d >= 105.0)
		var extra_aps: Array = (rec.get("hooks", {}) as Dictionary).get("extra_anim_players", [])
		if should_pause != bool(rec["anim_paused"]):
			rec["anim_paused"] = should_pause
			if should_pause:
				if ap.is_playing():
					ap.pause()
				for eap_v in extra_aps:
					if eap_v is AnimationPlayer and (eap_v as AnimationPlayer).is_playing():
						(eap_v as AnimationPlayer).pause()
			else:
				var clip := _resolve_anim_clip(ap, int(rec["anim"]), float(rec.get("move_speed", 0.0)))
				if not clip.is_empty():
					ap.play(clip, 0.12)
				for eap_v in extra_aps:
					if eap_v is AnimationPlayer:
						var eap := eap_v as AnimationPlayer
						var eclip := _resolve_anim_clip(eap, int(rec["anim"]), float(rec.get("move_speed", 0.0)))
						if not eclip.is_empty():
							eap.play(eclip, 0.12)

		# Staggered Animation LOD (30 Hz / 20 Hz) for mass regular soldiers (>40 visible units):
		# matches GLB native 30fps keyframes while cutting Skeleton3D skinning + AnimationPlayer CPU by 50-66%!
		if not should_pause:
			var want_stride := 1
			if (not is_focal) and _visible_unit_count > 40:
				if d >= 44.0:
					want_stride = 3
				elif d >= 20.0:
					want_stride = 2
			var cur_stride: int = int(rec.get("anim_stride", 1))
			if want_stride != cur_stride:
				rec["anim_stride"] = want_stride
				rec["anim_dt_acc"] = 0.0
				var cb_mode := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE if want_stride == 1 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
				ap.callback_mode_process = cb_mode
				for eap_v in extra_aps:
					if eap_v is AnimationPlayer:
						(eap_v as AnimationPlayer).callback_mode_process = cb_mode
			if want_stride > 1:
				var acc: float = float(rec.get("anim_dt_acc", 0.0)) + dt_frame
				if ((_anim_lod_frame + int(rec["id"])) % want_stride) == 0:
					rec["anim_dt_acc"] = 0.0
					if ap.is_playing():
						ap.advance(acc)
					for eap_v in extra_aps:
						if eap_v is AnimationPlayer and (eap_v as AnimationPlayer).is_playing():
							(eap_v as AnimationPlayer).advance(acc)
				else:
					rec["anim_dt_acc"] = acc
	return spawns_left


func _convert_moving_pick_collider(root: Node3D, etype: String, eid: int) -> void:
	var pc := root.get_node_or_null("PickCollider")
	if pc is StaticBody3D:
		var area := Area3D.new()
		area.name = "PickCollider"
		area.monitoring = false
		area.monitorable = true
		area.collision_layer = 2
		area.collision_mask = 0
		area.set_meta("entity_type", etype)
		area.set_meta("entity_id", eid)
		for ch in pc.get_children():
			ch.owner = null
			pc.remove_child(ch)
			area.add_child(ch)
		var parent_n := pc.get_parent()
		parent_n.remove_child(pc)
		pc.free()
		parent_n.add_child(area)
	elif pc is CollisionObject3D:
		pc.set_meta("entity_type", etype)
		pc.set_meta("entity_id", eid)


func _normalize_static_lod_ranges(root: Node) -> void:
	if root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			_apply_unit_lod_ranges(cur as MeshInstance3D, true, false)
		for ch in cur.get_children():
			stack.append(ch)


func _apply_unit_lod_ranges(mi: MeshInstance3D, is_focal_star: bool, dropped_lod0: bool = false) -> void:
	var mn := mi.name
	if mn.ends_with("_LOD0"):
		mi.visibility_range_begin = 0.0
		mi.visibility_range_end = 68.0 if is_focal_star else 52.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mn.ends_with("_LOD1"):
		mi.visibility_range_begin = 0.0 if dropped_lod0 else (68.0 if is_focal_star else 52.0)
		mi.visibility_range_end = 128.0 if is_focal_star else 98.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mn.ends_with("_LOD2"):
		mi.visibility_range_begin = 128.0 if is_focal_star else 98.0
		mi.visibility_range_end = 215.0 if is_focal_star else 168.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mn.ends_with("_LOD3"):
		mi.visibility_range_begin = 215.0 if is_focal_star else 168.0
		mi.visibility_range_end = 380.0 if is_focal_star else 300.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		# Single-mesh clean models (no _LOD suffix): always visible, ZERO zoom blink!
		mi.visibility_range_begin = 0.0
		mi.visibility_range_end = 0.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


func _create_unit_stub(uid: int, kind: int, team: int, pos: Vector3, rot: float) -> Dictionary:
	var meta: Dictionary = units_meta[kind] if kind >= 0 and kind < units_meta.size() else {}
	var rad: float = float(meta.get("radius", 0.5))
	var sc: float = float(meta.get("scale", 1.0))
	var is_focal_star: bool = kind in [8, 15, 16, 17, 18, 19, 20, 21, 22, 30, 31]
	var init_hp: float = float(meta.get("hp", 100.0))
	return {
		"id": uid,
		"node": null,
		"kind": kind,
		"team": team,
		"is_focal_star": is_focal_star,
		"cull_bucket": uid & 3,
		"garrisoned": false,
		"springs_active": false,
		"tree_active": false,
		"anim_paused": false,
		"shadow_on": true,
		"base_scale": sc,
		"radius": rad,
		"prev_sim_pos": pos,
		"prev_sim_rot": rot,
		"prev_world_pos": pos,
		"target_pos": pos,
		"target_rot": rot,
		"move_speed": 0.0,
		"vel_horiz": 0.0,
		"hp": init_hp,
		"prev_hp": init_hp,
		"max_hp": init_hp,
		"hit_flash": 0.0,
		"hit_flash_dirty": false,
		"flash_mats": [],
		"recoil_vec": Vector3.ZERO,
		"lunge_t": 0.0,
		"lunge_mag": 0.14,
		"lunge_speed": 4.5,
		"lunge_pitch": 0.0,
		"attack_fx_cd": 0.0,
		"attack_combo_parity": uid & 1,
		"stride_acc": fmod(float(uid) * 0.19, 0.36),
		"feast_pulse_cd": 0.0,
		"ondeko_pulse_cd": 0.0,
		"anim": 0,
		"last_anim": -1,
		"last_clip": "",
		"flags": 0,
		"possessing_target_id": -1,
		"possess_progress": 0.0,
		"being_possessed_by": -1,
		"stance": 0,
		"formation": 0,
		"joro_morph": 0.0,
		"last_joro_mutated": -1,
		"possess_beam_cd": 0.0,
		"mesh_surfaces": [],
		"spring_sims": [],
		"anim_player": null,
		"anim_tree": null,
		"skeleton": null,
		"bone_hooks": {},
		"hooks": {},
		"demon_copy_applied": false,
		"last_hull_mode": 0,
		"last_era": -1,
		"last_tool": "__init__",
		"last_eyes": -1,
	}


func _materialize_unit_visual(rec: Dictionary) -> void:
	if rec["node"] != null:
		return
	var uid: int = int(rec["id"])
	var kind: int = int(rec["kind"])
	var team: int = int(rec["team"])
	var pos: Vector3 = rec["target_pos"]
	var rot: float = float(rec["target_rot"])
	var rad: float = float(rec["radius"])
	var sc: float = float(rec["base_scale"])
	var is_focal_star: bool = bool(rec["is_focal_star"])
	var meta: Dictionary = units_meta[kind] if kind >= 0 and kind < units_meta.size() else {}
	var mname: String = str(meta.get("model_name", "unit_samurai"))
	var tcol := get_team_color(team)
	var gs := get_node_or_null("/root/GameSettings")
	var is_stress: bool = gs != null and str(gs.mode) == "StressTest400"
	var drop_lod0: bool = (not is_focal_star) and is_stress
	# Preserve bold Vagabond / Okami Sumi-e inverted-hull 2nd pass on ALL Heroes/Demons/Daimyo;
	# mass infantry/cavalry/villagers rely on screen-space Sobel Ink + Okami grazing ink rim, cutting DrawCalls & tris by 50%!
	var strip_hull: bool = (not is_focal_star) and (is_stress or gs == null or bool(gs.sobel_ink_user_enabled) or int(gs.graphics_preset) <= 2)

	var node := _factory.instantiate_unit(mname, kind, tcol, rad, sc)
	node.name = "Unit_%d" % uid
	node.position = pos
	node.rotation.y = rot
	node.set_meta("entity_type", "unit")
	node.set_meta("entity_id", uid)
	_convert_moving_pick_collider(node, "unit", uid)
	_entities_root.add_child(node)

	# Upgrade weapons/masks (Daimyo Odachi+Menpo, Hatamoto Katana, Akazonae Menpo+Grip, Cavalry Grip)
	# and strip crude shamisen/eye blobs on Jorogumo BEFORE collecting mesh_surfaces!
	var hooks: Dictionary = {}
	if kind in [4, 8, 11, 12]:
		_upgrade_unit_weapons_and_masks(node, kind, hooks, team != local_team)
	elif kind == 19:
		_prepare_jorogumo_clean_meshes(node)
	# Runtime weapon grip calibration across ALL unit rigs (zero bogus Y/floating offsets, orient arquebus & cavalry blades!)
	_calibrate_unit_weapon_attachments(node, kind)

	# Collect shared per-team material references, SpringBoneSimulator3D, Anim, and Multi-LOD Hook Arrays!
	var mesh_surfaces: Array = [] # Array of [MeshInstance3D, surface_idx, shared_base_mat]
	var spring_sims: Array = []
	var anim_player: AnimationPlayer = null
	var anim_tree: AnimationTree = null
	var skeleton: Skeleton3D = null
	var to_free: Array[Node] = []

	var array_prefixes := [
		["Shiro_Rider", "shiro_rider"],
		["Kansai_Dragon", "kansai_dragon"],
		["Era1_Gear", "Era1_Gear"],
		["Era2_Gear", "Era2_Gear"],
		["Era3_Gear", "Era3_Gear"],
		["Era4_Gear", "Era4_Gear"],
		["Tool_Axe", "Tool_Axe"],
		["Tool_Pick", "Tool_Pick"],
		["Tool_Hammer", "Tool_Hammer"],
		["Tool_Hoe", "Tool_Hoe"],
		["Tool_Knife", "Tool_Knife"],
		["Carry_Wood", "Carry_Wood"],
		["Carry_Ore", "Carry_Ore"],
		["Carry_Grain", "Carry_Grain"],
		["Jorogumo_MaidenSkirt", "Jorogumo_MaidenSkirt"],
		["Jorogumo_SpiderParts", "Jorogumo_SpiderParts"],
		["TerracottaEyes", "TerracottaEyes"],
	]

	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if drop_lod0 and cur is MeshInstance3D and cur.name.ends_with("_LOD0"):
			to_free.append(cur)
			continue
		var cname := cur.name
		var low_name := cname.to_lower()

		if low_name.begins_with("ricehat"):
			(hooks.get_or_add("ricehat", []) as Array).append(cur)
		else:
			for pair in array_prefixes:
				if cname.begins_with(pair[0]):
					(hooks.get_or_add(pair[1], []) as Array).append(cur)
					break

		if cname == "SolarHalo" or cname == "OrbRing" or cname == "ForearmL" or cname == "Jaw":
			hooks[cname] = cur

		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			_apply_unit_lod_ranges(mi, is_focal_star, drop_lod0)
			var scount := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()
			for s in range(scount):
				var mat := mi.get_active_material(s)
				if mat is ShaderMaterial:
					var smat := mat as ShaderMaterial
					var shared_mat := _get_shared_team_material(smat, team, tcol, strip_hull)
					if shared_mat != smat:
						mi.set_surface_override_material(s, shared_mat)
					mesh_surfaces.append([mi, s, shared_mat])
		elif cur is SpringBoneSimulator3D:
			var sb := cur as SpringBoneSimulator3D
			sb.active = false
			spring_sims.append(sb)
		elif cur is AnimationPlayer:
			var ap_node := cur as AnimationPlayer
			if anim_player == null:
				anim_player = ap_node
			else:
				var extra_aps: Array = hooks.get("extra_anim_players", [])
				extra_aps.append(ap_node)
				hooks["extra_anim_players"] = extra_aps
		elif cur is AnimationTree:
			# AnimationTree is never activated (AnimationPlayer drives all clips); free it immediately to save scene-tree overhead!
			(cur as AnimationTree).active = false
			to_free.append(cur)
			continue
		elif cur is Skeleton3D and skeleton == null:
			skeleton = cur as Skeleton3D
		elif cur is CollisionObject3D:
			cur.set_meta("entity_type", "unit")
			cur.set_meta("entity_id", uid)
		for ch in cur.get_children():
			stack.append(ch)

	for fn in to_free:
		if is_instance_valid(fn):
			fn.free()

	# Attach runtime SpringBoneSimulator3D ONLY on pure decorative bones that do NOT fight NLA Walk/Run tracks!
	if skeleton != null and spring_sims.is_empty():
		_attach_runtime_spring_bones(skeleton, anim_player, spring_sims, is_focal_star or (not is_stress))

	# Resolve real Skeleton3D bone hooks (SolarHalo, OrbRing, Jaw, ForearmL, SoulOrbit, MonRing)
	var bone_hooks: Dictionary = {}
	var pose_bones: Dictionary = {}
	if skeleton != null:
		for bname in ["SolarHalo", "OrbRing", "Jaw", "ForearmL", "SoulOrbit", "MonRing", "Head"]:
			var bidx := skeleton.find_bone(bname)
			if bidx >= 0:
				bone_hooks[bname] = {
					"idx": bidx,
					"rest_rot": skeleton.get_bone_rest(bidx).basis.get_rotation_quaternion(),
				}
		for pbname in ["hip", "spine", "chest", "head", "shoulder_R", "arm_R", "forearm_R", "hand_R", "weapon_R", "prop-weapon_R", "shoulder_L", "arm_L", "forearm_L", "hand_L", "weapon_L", "prop-weapon_L", "prop-shield"]:
			var pbidx := skeleton.find_bone(pbname)
			if pbidx >= 0:
				pose_bones[pbname] = pbidx
		if not pose_bones.is_empty():
			var stance_mod := (preload("res://scripts/render/StanceSkeletonModifier.gd") as GDScript).new() as SkeletonModifier3D
			stance_mod.name = "StanceSkeletonModifier"
			stance_mod.set("pose_bones", pose_bones)
			stance_mod.set("grip_weapon_scale", 1.28 if kind == 8 else (1.08 if kind == 12 else 1.0))
			skeleton.add_child(stance_mod)
			rec["stance_mod"] = stance_mod
	rec["weapon_scale"] = 1.28 if kind == 8 else (1.08 if kind == 12 else 1.0)

	# Immediately hide raw dangling hand arrow in unit_yumi so our authentic Daikyu bow + hand-aligned arrow owns the visual cleanly!
	if kind == 3:
		var dangling_arrow := node.find_child("weap_arrow_front-Geometry_001", true, false) as Node3D
		if dangling_arrow != null:
			dangling_arrow.visible = false

	# Distinct Shumon Steppe Nomad Riders (kind 28), Outlaw Bandit Ronin (kind 26), Jorogumo Oiran Biwa (kind 19), & Ozutsu Crew+Wheels (kind 9)!
	if kind == 28 or kind == 26:
		_attach_shumon_nomad_visuals(node, skeleton, kind, team, hooks, mesh_surfaces)
	elif kind == 19:
		_attach_jorogumo_masterpiece_visuals(node, skeleton, team, tcol, strip_hull, hooks, mesh_surfaces)
	elif kind == 9:
		var is_dc_spawn := (node.find_child("Ozutsu_Armature", true, false) != null)
		hooks["is_dragon_cannon"] = is_dc_spawn
		if not is_dc_spawn:
			_prepare_ozutsu_clean_anim(anim_player)
		_attach_ozutsu_wheels_and_crew(node, skeleton, team, tcol, sc, hooks)
	elif kind == 32:
		var c_wheels: Array = []
		for wn in ["Cart_Wheel_FL", "Cart_Wheel_FR", "Cart_Wheel_RL", "Cart_Wheel_RR", "Cart_Wheel_L", "Cart_Wheel_R"]:
			var cw := node.find_child(wn, true, false)
			if cw != null:
				c_wheels.append(cw)
		hooks["cart_wheels"] = c_wheels
		# Collect all 3 rigged Ram skeletons inside the cargo bed for living breathing, head-nodding & tail-wagging!
		var cart_rams: Array = []
		for ri in range(1, 4):
			var r_arm := node.find_child("Ram_Armature_%d" % ri, true, false)
			if r_arm != null:
				var r_skel := r_arm.find_child("Skeleton3D", true, false) as Skeleton3D
				if r_skel != null:
					var b_root := r_skel.find_bone("ThreeBagsFull")
					var b_front := r_skel.find_bone("Body_Front")
					var b_rear := r_skel.find_bone("Body_Rear")
					var b_neck := r_skel.find_bone("Neck")
					var b_head := r_skel.find_bone("Head")
					var b_tail := r_skel.find_bone("Tail")
					var r_entry := {
						"skel": r_skel,
						"phase": float(ri - 1) * 2.15 + randf_range(0.0, 0.8),
						"b_root": b_root,
						"b_front": b_front,
						"b_rear": b_rear,
						"b_neck": b_neck,
						"b_head": b_head,
						"b_tail": b_tail,
						"rest_root_pos": r_skel.get_bone_rest(b_root).origin if b_root >= 0 else Vector3.ZERO,
						"rest_root_rot": r_skel.get_bone_rest(b_root).basis.get_rotation_quaternion() if b_root >= 0 else Quaternion.IDENTITY,
						"rest_front_rot": r_skel.get_bone_rest(b_front).basis.get_rotation_quaternion() if b_front >= 0 else Quaternion.IDENTITY,
						"rest_rear_rot": r_skel.get_bone_rest(b_rear).basis.get_rotation_quaternion() if b_rear >= 0 else Quaternion.IDENTITY,
						"rest_neck_rot": r_skel.get_bone_rest(b_neck).basis.get_rotation_quaternion() if b_neck >= 0 else Quaternion.IDENTITY,
						"rest_head_rot": r_skel.get_bone_rest(b_head).basis.get_rotation_quaternion() if b_head >= 0 else Quaternion.IDENTITY,
						"rest_tail_rot": r_skel.get_bone_rest(b_tail).basis.get_rotation_quaternion() if b_tail >= 0 else Quaternion.IDENTITY,
					}
					cart_rams.append(r_entry)
		hooks["cart_rams"] = cart_rams
		if hooks.has("extra_anim_players"):
			for eap_v in (hooks["extra_anim_players"] as Array):
				if eap_v is AnimationPlayer:
					_configure_anim_loops(eap_v as AnimationPlayer)

	# Immediately initialize Villager gear, tools, carry props & Jorogumo spider parts on spawn
	# so villagers NEVER draw 5 overlapping tools + 4 overlapping Era hats!
	if kind == 0 or kind == 29 or kind == 25:
		for tkey in ["Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife", "Carry_Wood", "Carry_Ore", "Carry_Grain", "ricehat", "Era2_Gear", "Era3_Gear", "Era4_Gear"]:
			_set_hook_array_visible(hooks, tkey, false)
		_set_hook_array_visible(hooks, "Era1_Gear", true)
	elif kind == 19:
		var jm := float(rec.get("joro_morph", 0.0))
		_set_hook_array_visible(hooks, "Jorogumo_MaidenSkirt", jm < 0.35)
		_set_hook_array_visible(hooks, "joro_biwa_nodes", jm < 0.35)
		_set_hook_array_visible(hooks, "Jorogumo_SpiderParts", jm >= 0.20)
		rec["last_joro_mutated"] = 1 if jm >= 0.5 else 0

	# Hero Dzumamoto golden sanctuary mandala attachment (invulnerability barrier dome is now created dynamically on EVERY shielded unit!)
	if kind == 16:
		var mandala := MeshInstance3D.new()
		mandala.name = "DzumamotoMandala"
		mandala.mesh = _mandala_mesh
		mandala.material_override = _mandala_mat
		mandala.position = Vector3(0, 0.14, 0)
		mandala.visible = false
		node.add_child(mandala)
		hooks["mandala"] = mandala

	# Hero & Demon signature living elemental aura VFX + shadowless OmniLight3D accents (zero extra shadow passes!)
	if kind == 15: # Hero Onijutsu — Demon Slayer Hinokami Kagura blazing odachi + volcanic embers + warm firelight!
		var onij_gp := _make_living_flame_emitter(_ember_particle_mesh, 26, 1.45, 0.78, 0.85, 1.75, Color(1.0, 0.82, 0.34, 0.94), Color(0.95, 0.14, 0.04, 0.0), 0.58, 1.25)
		onij_gp.position = Vector3(0.0, 1.15, 0.0)
		node.add_child(onij_gp)
		var olight := OmniLight3D.new()
		olight.name = "OnijutsuVolcanicGlow"
		olight.position = Vector3(0.0, 1.55, 0.25)
		olight.light_color = Color(1.0, 0.46, 0.14)
		olight.omni_range = 9.5
		olight.omni_attenuation = 1.40
		olight.shadow_enabled = false
		node.add_child(olight)
		_living_lights.append({ "light": olight, "base": 2.4, "amp": 0.78, "speed": 6.4, "phase": float(uid) * 0.7 })
		_attach_onijutsu_hinokami_flame_blade(node, skeleton, uid, hooks, mesh_surfaces)
	elif kind == 16: # Hero Dzumamoto — rising golden sunlight motes + soft golden OmniLight3D
		var dzu_gp := _make_living_flame_emitter(_solar_particle_mesh, 20, 1.65, 0.88, 0.58, 1.30, Color(1.0, 0.97, 0.76, 0.90), Color(1.0, 0.76, 0.20, 0.0), 0.52, 1.10)
		dzu_gp.position = Vector3(0.0, 1.35, 0.0)
		node.add_child(dzu_gp)
		var dlight := OmniLight3D.new()
		dlight.name = "DzumamotoSolarGlow"
		dlight.position = Vector3(0.0, 1.95, 0.0)
		dlight.light_color = Color(1.0, 0.86, 0.36)
		dlight.omni_range = 9.0
		dlight.omni_attenuation = 1.4
		dlight.shadow_enabled = false
		node.add_child(dlight)
		_living_lights.append({ "light": dlight, "base": 2.2, "amp": 0.42, "speed": 3.4, "phase": float(uid) * 1.1 })
	elif kind == 17 or kind == 22: # Hero Shiro / Kansai Dragon — glowing embers trailing from Dragon Kansai's jaws!
		var jaw_parent: Node3D = node
		var jaw_off := Vector3(0.0, 1.35, 0.95)
		if skeleton != null and (bone_hooks.has("Jaw") or bone_hooks.has("Head")):
			var ba := BoneAttachment3D.new()
			ba.name = "KansaiJawEmberAttach"
			ba.bone_name = "Jaw" if bone_hooks.has("Jaw") else "Head"
			skeleton.add_child(ba)
			jaw_parent = ba
			jaw_off = Vector3(0.0, 0.0, 0.18)
		var shi_gp := _make_living_flame_emitter(_ember_particle_mesh, 24, 1.30, 0.42, 0.65, 1.55, Color(1.0, 0.86, 0.38, 0.94), Color(0.95, 0.22, 0.05, 0.0), 0.52, 1.25)
		shi_gp.position = jaw_off
		jaw_parent.add_child(shi_gp)
	elif kind == 30: # Hero Tanzen — flowing river-water essence & Blood of Mujin hooks
		_attach_tanzen_water_effects(node, skeleton, uid, hooks, mesh_surfaces)
	elif kind == 31: # Hero Yukihime — glacial winter mist & crystalline naginata hooks
		_attach_yukihime_frost_effects(node, skeleton, uid, hooks, mesh_surfaces)
	elif kind == 18: # Demon Akuryo — continuous dark crimson-black soul smoke wisp trail!
		var ak_smoke := _make_living_flame_emitter(_soul_smoke_mesh, 18, 1.35, 0.48, 0.35, 0.95, Color(0.58, 0.06, 0.20, 0.86), Color(0.06, 0.02, 0.08, 0.0), 0.65, 1.45)
		ak_smoke.position = Vector3(0.0, 0.95, -0.15)
		node.add_child(ak_smoke)
	elif kind >= 19 and kind <= 21: # Demons — eerie crimson/violet spirit embers
		var dem_col := Color(0.76, 0.26, 0.98, 0.88) if kind == 19 else Color(1.0, 0.28, 0.16, 0.90)
		var dem_gp := _make_living_flame_emitter(_ember_particle_mesh, 16, 1.3, 0.55, 0.55, 1.15, dem_col, Color(0.32, 0.04, 0.12, 0.0), 0.45, 0.98)
		dem_gp.position = Vector3(0.0, 1.0, 0.0)
		node.add_child(dem_gp)
	elif kind in [11, 12, 14]: # Elite clan spirit accents (Akazonae fire / Hatamoto gold / Yamabushi aura)
		var em_mesh := _ember_particle_mesh if kind == 11 else _solar_particle_mesh
		var em_c0 := Color(1.0, 0.42, 0.14, 0.75) if kind == 11 else Color(1.0, 0.88, 0.42, 0.72)
		var cl_gp := _make_living_flame_emitter(em_mesh, 8, 1.1, 0.42, 0.45, 0.95, em_c0, Color(em_c0.r, em_c0.g, em_c0.b, 0.0), 0.38, 0.78)
		cl_gp.position = Vector3(0.0, 1.05, 0.0)
		node.add_child(cl_gp)

	# Ensure every cyclic clip loops seamlessly, one-shots do NOT loop, and desync Idle phase per unit!
	if anim_player != null:
		_configure_anim_loops(anim_player)
		if kind == 9 and bool(hooks.get("is_dragon_cannon", false)):
			_prepare_dragon_cannon_clean_anims(anim_player)
			if anim_player.has_animation("Idle"):
				anim_player.speed_scale = 1.0
				anim_player.play("Idle")
				rec["last_clip"] = "Idle"
		elif kind == 9:
			anim_player.assigned_animation = "Attack"
			anim_player.speed_scale = 0.0
			anim_player.seek(0.0, true)
			rec["last_clip"] = "Attack"
		else:
			var init_clip := _resolve_anim_clip(anim_player, int(rec["anim"]), 0.0)
			if not init_clip.is_empty():
				anim_player.play(init_clip)
				var anim_res := anim_player.get_animation(init_clip)
				if anim_res != null and anim_res.length > 0.12:
					anim_player.seek(fmod(float(uid) * 0.37, anim_res.length), true)
				anim_player.speed_scale = 0.94 + fmod(float(uid) * 0.037, 0.12)
				rec["last_clip"] = init_clip

	# Select ONLY top primary body/mount meshes for shadow casting (eliminates 10-18 tiny submesh shadow draw calls per archer/villager/cavalry!)
	var unique_mis: Array[MeshInstance3D] = []
	var seen_mi_ids: Dictionary = {}
	for entry in mesh_surfaces:
		var mi: MeshInstance3D = entry[0] as MeshInstance3D
		if is_instance_valid(mi):
			var iid := mi.get_instance_id()
			if not seen_mi_ids.has(iid):
				seen_mi_ids[iid] = true
				unique_mis.append(mi)
	var shadow_meshes: Array = []
	var max_shadow_casters := 3 if (is_focal_star or kind == 4 or kind == 9 or kind == 32) else 2
	if unique_mis.size() <= max_shadow_casters:
		for mi in unique_mis:
			if not mi.name.ends_with("_LOD2") and not mi.name.ends_with("_LOD3"):
				shadow_meshes.append(mi)
			else:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var ranked: Array = []
		for mi in unique_mis:
			if mi.name.ends_with("_LOD2") or mi.name.ends_with("_LOD3") or mi.mesh == null:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				continue
			var sz := mi.mesh.get_aabb().size
			var vol := sz.x * sz.y * sz.z + sz.length_squared() * 0.15
			ranked.append([vol, mi])
		ranked.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
		for ri in range(ranked.size()):
			var mi: MeshInstance3D = ranked[ri][1] as MeshInstance3D
			if ri < max_shadow_casters:
				shadow_meshes.append(mi)
			else:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	rec["node"] = node
	rec["mesh_surfaces"] = mesh_surfaces
	rec["shadow_meshes"] = shadow_meshes
	rec["spring_sims"] = spring_sims
	rec["anim_player"] = anim_player
	rec["anim_tree"] = anim_tree
	rec["skeleton"] = skeleton
	rec["bone_hooks"] = bone_hooks
	rec["pose_bones"] = pose_bones
	rec["stance_blend"] = 0.0
	rec["stance_w_def"] = 0.0
	rec["stance_w_stand"] = 0.0
	rec["stance_w_agg"] = 1.0
	rec["work_pose_blend"] = 0.0
	rec["work_pose_mode"] = 0
	rec["pose_last_base"] = {}
	rec["pose_last_written"] = {}
	rec["hooks"] = hooks
	rec["last_anim"] = -1
	rec["last_era"] = -1
	rec["last_tool"] = "__init__"
	rec["last_eyes"] = -1
	rec["demon_copy_applied"] = false
	rec["last_hull_mode"] = 0
	rec["prev_world_pos"] = pos

	_apply_unit_runtime_hooks(rec, kind, int(rec["anim"]), int(rec["flags"]), team)


func _attach_tanzen_water_effects(node: Node3D, _skeleton: Skeleton3D, uid: int, hooks: Dictionary, mesh_surfaces: Array = []) -> void:
	var growths := node.find_child("Tanzen_Demon_Growths", true, false) as Node3D
	if growths != null:
		growths.visible = false
		hooks["tanzen_growths"] = growths
	var marks := node.find_child("Tanzen_Face_Markings", true, false) as Node3D
	if marks != null:
		marks.visible = false
		hooks["tanzen_marks"] = marks

	if _tanzen_blade_shader == null:
		_tanzen_blade_shader = load("res://shaders/tanzen_water_blade.gdshader") as Shader

	# Collect & protect ALL water ribbon surfaces + Mat_TanzenBladeSteel surfaces (remove ribbons from mesh_surfaces so team/hit flash never overrides them!)
	var blade_mats: Array = []
	var steel_mats: Array = []
	for si in range(mesh_surfaces.size() - 1, -1, -1):
		var entry: Array = mesh_surfaces[si]
		var mi: MeshInstance3D = entry[0]
		var sidx: int = int(entry[1])
		var base_smat: ShaderMaterial = entry[2]
		if mi == null or not is_instance_valid(mi) or base_smat == null:
			continue
		var mname_low: String = str(mi.name).to_lower()
		var rname_low: String = str(base_smat.resource_name).to_lower()
		if "tanzen_water_ribbon" in mname_low:
			var dup_b := ShaderMaterial.new()
			dup_b.shader = _tanzen_blade_shader if _tanzen_blade_shader != null else base_smat.shader
			dup_b.set_shader_parameter("blood_mode", 0.0)
			dup_b.set_shader_parameter("swing_flare", 0.85)
			mi.set_surface_override_material(sidx, dup_b)
			blade_mats.append(dup_b)
			mesh_surfaces.remove_at(si)
		elif "tanzenbladesteel" in rname_low:
			var dup_st := base_smat.duplicate() as ShaderMaterial
			mi.set_surface_override_material(sidx, dup_st)
			entry[2] = dup_st
			steel_mats.append(dup_st)

	var rib := node.find_child("Tanzen_Water_Ribbon", true, false) as MeshInstance3D
	var wmat: ShaderMaterial = blade_mats[0] if not blade_mats.is_empty() else null
	if wmat == null and rib != null and rib.mesh != null and rib.mesh.get_surface_count() > 0:
		var sm := rib.get_active_material(0)
		if sm is ShaderMaterial:
			wmat = (sm as ShaderMaterial).duplicate() as ShaderMaterial
			rib.set_surface_override_material(0, wmat)
			blade_mats.append(wmat)
	if wmat == null and _tanzen_blade_shader != null:
		wmat = ShaderMaterial.new()
		wmat.shader = _tanzen_blade_shader

	# Attach living spinning 3D Hokusai wave helices + world-space water droplet/foam spray directly to the SINGLE katana (`Tanzen_Katana`)!
	var katana_mi := node.find_child("Tanzen_Katana", true, false) as MeshInstance3D
	var weapon_attach: Node3D = katana_mi if katana_mi != null else (node.find_child("prop-weapon_R", true, false) as Node3D)
	if weapon_attach == null:
		weapon_attach = node

	var blade_start := Vector3(0.0, 0.0, 0.14)
	var blade_end := Vector3(0.0, 0.0, 1.98)
	if katana_mi != null and katana_mi.mesh != null:
		var kaabb: AABB = katana_mi.mesh.get_aabb()
		var sz := kaabb.size
		if sz.y >= sz.x and sz.y >= sz.z:
			var mid_x := kaabb.position.x + sz.x * 0.5
			var mid_z := kaabb.position.z + sz.z * 0.5
			blade_start = Vector3(mid_x, kaabb.position.y + sz.y * 0.22, mid_z)
			blade_end = Vector3(mid_x, kaabb.position.y + sz.y * 0.98, mid_z)
		elif sz.x >= sz.y and sz.x >= sz.z:
			var mid_y := kaabb.position.y + sz.y * 0.5
			var mid_z2 := kaabb.position.z + sz.z * 0.5
			blade_start = Vector3(kaabb.position.x + sz.x * 0.22, mid_y, mid_z2)
			blade_end = Vector3(kaabb.position.x + sz.x * 0.98, mid_y, mid_z2)
		else:
			var mid_x2 := kaabb.position.x + sz.x * 0.5
			var mid_y2 := kaabb.position.y + sz.y * 0.5
			blade_start = Vector3(mid_x2, mid_y2, kaabb.position.z + sz.z * 0.22)
			blade_end = Vector3(mid_x2, mid_y2, kaabb.position.z + sz.z * 0.98)

	var blade_vec := blade_end - blade_start
	var blade_len := clampf(blade_vec.length(), 0.75, 3.2)
	var blade_dir := blade_vec.normalized() if blade_vec.length_squared() > 0.0001 else Vector3.UP
	var up_ref := Vector3.FORWARD if absf(blade_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var side_x := up_ref.cross(blade_dir).normalized()
	var side_z := blade_dir.cross(side_x).normalized()
	var blade_basis := Basis(side_x, blade_dir, side_z)

	var blade_fx_root := Node3D.new()
	blade_fx_root.name = "TanzenWaterBladeFX"
	blade_fx_root.transform = Transform3D(blade_basis, blade_start)
	weapon_attach.add_child(blade_fx_root)

	var tip_marker := Marker3D.new()
	tip_marker.name = "TanzenBladeTip"
	tip_marker.position = Vector3(0.0, blade_len * 0.94, 0.0)
	blade_fx_root.add_child(tip_marker)
	hooks["tanzen_blade_tip"] = tip_marker

	var helix_pivot := Node3D.new()
	helix_pivot.name = "TanzenWaterHelixPivot"
	blade_fx_root.add_child(helix_pivot)
	hooks["tanzen_water_helix"] = helix_pivot

	var helix_mat := ShaderMaterial.new()
	if _tanzen_blade_shader != null:
		helix_mat.shader = _tanzen_blade_shader
		helix_mat.set_shader_parameter("flow_speed", 6.5)
		helix_mat.set_shader_parameter("emission_strength", 4.6)
		helix_mat.set_shader_parameter("blood_mode", 0.0)
		helix_mat.set_shader_parameter("swing_flare", 0.95)
		blade_mats.append(helix_mat)

	var make_wave_helix := func(phase_off: float, rad: float, width: float, turns: float) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 24
		for si in range(segs):
			var t0 := float(si) / float(segs)
			var t1 := float(si + 1) / float(segs)
			var y0 := t0 * blade_len
			var y1 := t1 * blade_len
			var a0 := t0 * TAU * turns + phase_off
			var a1 := t1 * TAU * turns + phase_off
			var r0 := rad * (0.50 + 0.65 * sin(t0 * PI))
			var r1 := rad * (0.50 + 0.65 * sin(t1 * PI))
			var w0 := width * (0.28 + 0.82 * sin(t0 * PI))
			var w1 := width * (0.28 + 0.82 * sin(t1 * PI))
			var c0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var c1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var n0 := Vector3(cos(a0), 0.35, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), 0.35, sin(a1)).normalized()
			st.set_uv(Vector2(t0, 0.0)); st.set_normal(n0); st.add_vertex(c0 - n0 * w0)
			st.set_uv(Vector2(t0, 1.0)); st.set_normal(n0); st.add_vertex(c0 + n0 * w0)
			st.set_uv(Vector2(t1, 1.0)); st.set_normal(n1); st.add_vertex(c1 + n1 * w1)
			st.set_uv(Vector2(t0, 0.0)); st.set_normal(n0); st.add_vertex(c0 - n0 * w0)
			st.set_uv(Vector2(t1, 1.0)); st.set_normal(n1); st.add_vertex(c1 + n1 * w1)
			st.set_uv(Vector2(t1, 0.0)); st.set_normal(n1); st.add_vertex(c1 - n1 * w1)
		return st.commit()

	for hi in range(2):
		var hmi := MeshInstance3D.new()
		hmi.name = "TanzenWaterHelix_%d" % hi
		hmi.mesh = make_wave_helix.call(float(hi) * PI, 0.14 + float(hi) * 0.04, 0.13, 2.4)
		hmi.material_override = helix_mat if _tanzen_blade_shader != null else wmat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		helix_pivot.add_child(hmi)

	# Live World-Space Water & Foam Spray Trail on Katana (carves rushing ocean droplets when moving/slashing/spinning!)
	var wgrad_blue := Gradient.new()
	wgrad_blue.set_offset(0, 0.0); wgrad_blue.set_color(0, Color(0.95, 0.99, 1.0, 0.96))
	wgrad_blue.add_point(0.35, Color(0.18, 0.84, 1.0, 0.88))
	wgrad_blue.set_offset(wgrad_blue.get_point_count() - 1, 1.0); wgrad_blue.set_color(wgrad_blue.get_point_count() - 1, Color(0.04, 0.30, 0.78, 0.0))
	var gt_blue := GradientTexture1D.new(); gt_blue.gradient = wgrad_blue

	var wgrad_blood := Gradient.new()
	wgrad_blood.set_offset(0, 0.0); wgrad_blood.set_color(0, Color(1.0, 0.82, 0.78, 0.96))
	wgrad_blood.add_point(0.35, Color(0.96, 0.12, 0.16, 0.90))
	wgrad_blood.set_offset(wgrad_blood.get_point_count() - 1, 1.0); wgrad_blood.set_color(wgrad_blood.get_point_count() - 1, Color(0.35, 0.02, 0.04, 0.0))
	var gt_blood := GradientTexture1D.new(); gt_blood.gradient = wgrad_blood

	var blade_gp := GPUParticles3D.new()
	blade_gp.name = "TanzenWaterBladeParticles"
	blade_gp.amount = 44
	blade_gp.lifetime = 0.56
	blade_gp.preprocess = 0.30
	blade_gp.local_coords = false
	blade_gp.position = Vector3(0.0, blade_len * 0.54, 0.0)
	blade_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wpm := ParticleProcessMaterial.new()
	wpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	wpm.emission_box_extents = Vector3(0.10, blade_len * 0.44, 0.10)
	wpm.direction = Vector3(0.0, 1.0, 0.0)
	wpm.spread = 45.0
	wpm.gravity = Vector3(0.0, -1.6, 0.0)
	wpm.initial_velocity_min = 0.55
	wpm.initial_velocity_max = 1.75
	wpm.scale_min = 0.55
	wpm.scale_max = 1.45
	wpm.color_ramp = gt_blue
	blade_gp.process_material = wpm
	blade_gp.draw_pass_1 = _water_droplet_particle_mesh
	blade_fx_root.add_child(blade_gp)

	hooks["tanzen_blade_mat"] = wmat
	hooks["tanzen_blade_mats"] = blade_mats
	hooks["tanzen_steel_mats"] = steel_mats
	hooks["tanzen_water_particles"] = blade_gp
	hooks["tanzen_water_grad_blue"] = gt_blue
	hooks["tanzen_water_grad_blood"] = gt_blood

	# Gentle cyan water mist motes around feet/katana (NO yellow orbs, NO static TorusMesh ring!)
	var water_gp := _make_living_flame_emitter(_water_droplet_particle_mesh, 18, 1.25, 0.48, 0.50, 1.15, Color(0.28, 0.88, 1.0, 0.86), Color(0.04, 0.30, 0.72, 0.0), 0.38, 0.85)
	water_gp.position = Vector3(0.0, 1.00, 0.0)
	node.add_child(water_gp)

	var tlight := OmniLight3D.new()
	tlight.name = "TanzenWaterGlow"
	tlight.position = Vector3(0.50, 1.10, -0.25)
	tlight.light_color = Color(0.18, 0.80, 1.0)
	tlight.omni_range = 8.0
	tlight.omni_attenuation = 1.4
	tlight.shadow_enabled = false
	node.add_child(tlight)
	hooks["tanzen_light"] = tlight
	_living_lights.append({ "light": tlight, "base": 1.65, "amp": 0.45, "speed": 5.2, "phase": float(uid) * 0.8 })


func _attach_yukihime_frost_effects(node: Node3D, _skeleton: Skeleton3D, uid: int, hooks: Dictionary, mesh_surfaces: Array = []) -> void:
	if _yukihime_blade_shader == null:
		_yukihime_blade_shader = load("res://shaders/yukihime_frost_blade.gdshader") as Shader

	var fmat: ShaderMaterial = null
	for si in range(mesh_surfaces.size() - 1, -1, -1):
		var entry: Array = mesh_surfaces[si]
		var mi: MeshInstance3D = entry[0]
		var sidx: int = int(entry[1])
		var base_smat: ShaderMaterial = entry[2]
		if mi == null or not is_instance_valid(mi) or base_smat == null:
			continue
		if "yukihime_frost_ribbon" in str(mi.name).to_lower():
			fmat = ShaderMaterial.new()
			fmat.shader = _yukihime_blade_shader if _yukihime_blade_shader != null else base_smat.shader
			mi.set_surface_override_material(sidx, fmat)
			mesh_surfaces.remove_at(si)

	var rib := node.find_child("Yukihime_Frost_Ribbon", true, false) as MeshInstance3D
	if fmat == null and rib != null and rib.mesh != null and rib.mesh.get_surface_count() > 0:
		var sm := rib.get_active_material(0)
		if sm is ShaderMaterial:
			fmat = (sm as ShaderMaterial).duplicate() as ShaderMaterial
			rib.set_surface_override_material(0, fmat)
	if fmat == null and _yukihime_blade_shader != null:
		fmat = ShaderMaterial.new()
		fmat.shader = _yukihime_blade_shader
	hooks["yukihime_blade_mat"] = fmat

	# Attach freezing frost helix & live 6-point crystalline SNOWFLAKE emitter directly onto her spearhead (`Yukihime_Naginata`)!
	var nag_mi := node.find_child("Yukihime_Naginata", true, false) as MeshInstance3D
	var nag_attach: Node3D = nag_mi if nag_mi != null else (node.find_child("prop-weapon_R", true, false) as Node3D)
	if nag_attach == null:
		nag_attach = node

	var sp_start := Vector3(0.0, 0.0, 1.28)
	var sp_end := Vector3(0.0, 0.0, 2.34)
	if nag_mi != null and nag_mi.mesh != null:
		var naabb: AABB = nag_mi.mesh.get_aabb()
		var nsz := naabb.size
		if nsz.y >= nsz.x and nsz.y >= nsz.z:
			var mx := naabb.position.x + nsz.x * 0.5
			var mz := naabb.position.z + nsz.z * 0.5
			sp_start = Vector3(mx, naabb.position.y + nsz.y * 0.54, mz)
			sp_end = Vector3(mx, naabb.position.y + nsz.y * 0.99, mz)
		elif nsz.x >= nsz.y and nsz.x >= nsz.z:
			var my := naabb.position.y + nsz.y * 0.5
			var mz2 := naabb.position.z + nsz.z * 0.5
			sp_start = Vector3(naabb.position.x + nsz.x * 0.54, my, mz2)
			sp_end = Vector3(naabb.position.x + nsz.x * 0.99, my, mz2)
		else:
			var mx2 := naabb.position.x + nsz.x * 0.5
			var my2 := naabb.position.y + nsz.y * 0.5
			sp_start = Vector3(mx2, my2, naabb.position.z + nsz.z * 0.54)
			sp_end = Vector3(mx2, my2, naabb.position.z + nsz.z * 0.99)

	var sp_vec := sp_end - sp_start
	var sp_len := clampf(sp_vec.length(), 0.55, 2.2)
	var sp_dir := sp_vec.normalized() if sp_vec.length_squared() > 0.0001 else Vector3.UP
	var sp_up := Vector3.FORWARD if absf(sp_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var sp_x := sp_up.cross(sp_dir).normalized()
	var sp_z := sp_dir.cross(sp_x).normalized()

	var frost_fx_root := Node3D.new()
	frost_fx_root.name = "YukihimeSpearFrostFX"
	frost_fx_root.transform = Transform3D(Basis(sp_x, sp_dir, sp_z), sp_start)
	nag_attach.add_child(frost_fx_root)

	var f_helix := Node3D.new()
	f_helix.name = "YukihimeFrostHelixPivot"
	frost_fx_root.add_child(f_helix)
	hooks["yukihime_frost_helix"] = f_helix

	var make_frost_helix := func(phase_off: float, rad: float, width: float, turns: float) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 20
		for si in range(segs):
			var t0 := float(si) / float(segs)
			var t1 := float(si + 1) / float(segs)
			var a0 := t0 * TAU * turns + phase_off
			var a1 := t1 * TAU * turns + phase_off
			var r0 := rad * (0.45 + 0.65 * sin(t0 * PI))
			var r1 := rad * (0.45 + 0.65 * sin(t1 * PI))
			var w0 := width * (0.28 + 0.82 * sin(t0 * PI))
			var w1 := width * (0.28 + 0.82 * sin(t1 * PI))
			var c0 := Vector3(cos(a0) * r0, t0 * sp_len, sin(a0) * r0)
			var c1 := Vector3(cos(a1) * r1, t1 * sp_len, sin(a1) * r1)
			var n0 := Vector3(cos(a0), 0.35, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), 0.35, sin(a1)).normalized()
			st.set_uv(Vector2(t0, 0.0)); st.set_normal(n0); st.add_vertex(c0 - n0 * w0)
			st.set_uv(Vector2(t0, 1.0)); st.set_normal(n0); st.add_vertex(c0 + n0 * w0)
			st.set_uv(Vector2(t1, 1.0)); st.set_normal(n1); st.add_vertex(c1 + n1 * w1)
			st.set_uv(Vector2(t0, 0.0)); st.set_normal(n0); st.add_vertex(c0 - n0 * w0)
			st.set_uv(Vector2(t1, 1.0)); st.set_normal(n1); st.add_vertex(c1 + n1 * w1)
			st.set_uv(Vector2(t1, 0.0)); st.set_normal(n1); st.add_vertex(c1 - n1 * w1)
		return st.commit()

	for hi in range(2):
		var hmi := MeshInstance3D.new()
		hmi.name = "YukihimeFrostHelix_%d" % hi
		hmi.mesh = make_frost_helix.call(float(hi) * PI, 0.11 + float(hi) * 0.04, 0.10, 2.2)
		hmi.material_override = fmat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f_helix.add_child(hmi)

	# Real 6-Point Freezing Snowflakes drifting & sparkling directly off the ice spearhead (`local_coords = false`)!
	var spear_sf := GPUParticles3D.new()
	spear_sf.name = "YukihimeSpearSnowflakes"
	spear_sf.amount = 42
	spear_sf.lifetime = 1.35
	spear_sf.preprocess = 0.45
	spear_sf.local_coords = false
	spear_sf.position = Vector3(0.0, sp_len * 0.60, 0.0)
	spear_sf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spm.emission_box_extents = Vector3(0.16, sp_len * 0.48, 0.16)
	spm.direction = Vector3(0.0, 1.0, 0.0)
	spm.spread = 115.0
	spm.gravity = Vector3(0.0, -0.38, 0.0)
	spm.initial_velocity_min = 0.25
	spm.initial_velocity_max = 0.95
	spm.scale_min = 0.65
	spm.scale_max = 1.45
	var sf_grad := Gradient.new()
	sf_grad.set_offset(0, 0.0); sf_grad.set_color(0, Color(0.95, 0.99, 1.0, 0.96))
	sf_grad.add_point(0.55, Color(0.62, 0.94, 1.0, 0.85))
	sf_grad.set_offset(sf_grad.get_point_count() - 1, 1.0); sf_grad.set_color(sf_grad.get_point_count() - 1, Color(0.32, 0.80, 1.0, 0.0))
	var sf_gt := GradientTexture1D.new(); sf_gt.gradient = sf_grad
	spm.color_ramp = sf_gt
	spear_sf.process_material = spm
	spear_sf.draw_pass_1 = _snowflake_particle_mesh
	frost_fx_root.add_child(spear_sf)

	# Gentle snowflake aura drifting around her robe (using _snowflake_particle_mesh — ZERO yellow orbs!)
	var frost_gp := _make_living_flame_emitter(_snowflake_particle_mesh, 22, 1.65, 0.72, 0.22, 0.65, Color(0.92, 0.98, 1.0, 0.92), Color(0.38, 0.84, 1.0, 0.0), 0.55, 1.25)
	frost_gp.position = Vector3(0.0, 1.05, 0.0)
	node.add_child(frost_gp)

	var ylight := OmniLight3D.new()
	ylight.name = "YukihimeFrostGlow"
	ylight.position = Vector3(0.55, 1.15, -0.35)
	ylight.light_color = Color(0.58, 0.92, 1.0)
	ylight.omni_range = 8.0
	ylight.omni_attenuation = 1.4
	ylight.shadow_enabled = false
	node.add_child(ylight)
	hooks["yukihime_light"] = ylight
	_living_lights.append({ "light": ylight, "base": 1.55, "amp": 0.40, "speed": 4.0, "phase": float(uid) * 0.9 })


func _attach_onijutsu_hinokami_flame_blade(node: Node3D, skeleton: Skeleton3D, uid: int, hooks: Dictionary, mesh_surfaces: Array = []) -> void:
	# Demon Slayer (Hinokami Kagura) constantly burning, writhing dynamic fire on Hero Onijutsu's odachi!
	if _onijutsu_blade_shader == null:
		_onijutsu_blade_shader = load("res://shaders/onijutsu_hinokami_blade.gdshader") as Shader

	# 1. Override ALL flame/edge surfaces on Hero_Onijutsu_Regalia AND measure exact blade span in hand_R bone space
	#    using Skin.get_bind_pose(bind_i) (NOT get_bone_global_rest().affine_inverse(), which missed the 1.93x Biped_hip bind scale!).
	var blade_start := Vector3(0.15, 0.06, -0.35)
	var blade_end := Vector3(1.58, -0.99, -2.66)
	var hand_r_idx := skeleton.find_bone("hand_R") if skeleton != null else -1
	var regalia_mi: MeshInstance3D = node.find_child("Hero_Onijutsu_Regalia", true, false) as MeshInstance3D
	var protected_surfaces: Dictionary = {}
	if regalia_mi != null and regalia_mi.mesh != null:
		var m: Mesh = regalia_mi.mesh
		# Resolve exact inverse-bind transform from mesh Space -> hand_R Bone Space via Skin!
		var bind_xf := Transform3D.IDENTITY
		var has_bind := false
		if regalia_mi.skin != null and hand_r_idx >= 0:
			var skin := regalia_mi.skin
			for bi in range(skin.get_bind_count()):
				if skin.get_bind_bone(bi) == hand_r_idx or skin.get_bind_name(bi) == "hand_R":
					bind_xf = skin.get_bind_pose(bi)
					has_bind = true
					break
		if not has_bind and skeleton != null and hand_r_idx >= 0:
			bind_xf = skeleton.get_bone_global_rest(hand_r_idx).affine_inverse()

		for si in range(m.get_surface_count()):
			var sname: String = str(m.surface_get_name(si)) if m is ArrayMesh else ""
			var smat: Material = m.surface_get_material(si)
			var mat_name: String = smat.resource_name if smat != null else ""
			var is_blade_flame := ("BladeFlame" in sname) or ("BladeFlame" in mat_name)
			var is_molten_edge := ("MoltenEdge" in sname) or ("MoltenEdge" in mat_name)
			var is_fire_halo := ("FireRingHalo" in sname) or ("FireRingHalo" in mat_name)
			if is_blade_flame or is_molten_edge or is_fire_halo:
				protected_surfaces[si] = true
				if _onijutsu_blade_shader != null:
					var bmat := ShaderMaterial.new()
					bmat.shader = _onijutsu_blade_shader
					bmat.set_shader_parameter("flame_speed", 6.6 if is_blade_flame else (5.4 if is_molten_edge else 4.8))
					bmat.set_shader_parameter("emission_strength", 4.8 if is_blade_flame else (4.2 if is_molten_edge else 3.9))
					bmat.set_shader_parameter("sparkle_intensity", 2.4 if is_blade_flame else 1.8)
					bmat.set_shader_parameter("wave_amp", 0.044 if is_blade_flame else (0.012 if is_molten_edge else 0.028))
					bmat.set_shader_parameter("pure_flame_mix", 1.0)
					regalia_mi.set_surface_override_material(si, bmat)
				# Measure exact blade endpoints strictly from Mat_OniBladeFlame in hand_R bone-local space!
				if is_blade_flame:
					var arr := m.surface_get_arrays(si)
					if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
						var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
						if verts.size() >= 4:
							var sum_v := Vector3.ZERO
							for v in verts:
								sum_v += bind_xf * v
							var mean_v := sum_v / float(verts.size())
							var p_far_a := mean_v
							var best_d2 := -1.0
							for v in verts:
								var lv: Vector3 = bind_xf * v
								var d2 := lv.distance_squared_to(mean_v)
								if d2 > best_d2:
									best_d2 = d2
									p_far_a = lv
							var p_far_b := mean_v
							best_d2 = -1.0
							for v in verts:
								var lv: Vector3 = bind_xf * v
								var d2 := lv.distance_squared_to(p_far_a)
								if d2 > best_d2:
									best_d2 = d2
									p_far_b = lv
							if p_far_a.length_squared() <= p_far_b.length_squared():
								blade_start = p_far_a
								blade_end = p_far_b
							else:
								blade_start = p_far_b
								blade_end = p_far_a

		# CRITICAL: strip living fire surfaces from mesh_surfaces so selection/hover/hit-flash NEVER overwrites them back to static plastic!
		if not protected_surfaces.is_empty() and not mesh_surfaces.is_empty():
			for mi_i in range(mesh_surfaces.size() - 1, -1, -1):
				var entry: Array = mesh_surfaces[mi_i]
				if entry[0] == regalia_mi and protected_surfaces.has(int(entry[1])):
					mesh_surfaces.remove_at(mi_i)

	var attach_parent: Node3D = node
	if skeleton != null and hand_r_idx >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = "OnijutsuHinokamiBladeAttach"
		ba.bone_name = "hand_R"
		skeleton.add_child(ba)
		attach_parent = ba

	var blade_vec := blade_end - blade_start
	var blade_len := clampf(blade_vec.length(), 0.75, 4.5)
	var blade_dir := blade_vec.normalized() if blade_vec.length_squared() > 0.0001 else Vector3.UP
	var up_ref := Vector3.FORWARD if absf(blade_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var side_x := up_ref.cross(blade_dir).normalized()
	var side_z := blade_dir.cross(side_x).normalized()
	var blade_basis := Basis(side_x, blade_dir, side_z)
	var blade_mid := blade_start + blade_dir * (blade_len * 0.54)

	var blade_fx_root := Node3D.new()
	blade_fx_root.name = "HinokamiFlameBladeFX"
	blade_fx_root.transform = Transform3D(blade_basis, blade_start)
	attach_parent.add_child(blade_fx_root)
	hooks["hinokami_blade_fx"] = blade_fx_root

	# 2. Twin Sculpted Helical Spiraling Hinokami Kagura Flame Ribbons coiling around the entire odachi!
	var ribbon_mat := ShaderMaterial.new()
	ribbon_mat.shader = _onijutsu_blade_shader if _onijutsu_blade_shader != null else _spirit_fire_shader
	if ribbon_mat.shader == _onijutsu_blade_shader:
		ribbon_mat.set_shader_parameter("flame_speed", 6.2)
		ribbon_mat.set_shader_parameter("emission_strength", 5.6)
		ribbon_mat.set_shader_parameter("sparkle_intensity", 2.4)
	var helix_std := StandardMaterial3D.new()
	helix_std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	helix_std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	helix_std.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	helix_std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	helix_std.cull_mode = BaseMaterial3D.CULL_DISABLED
	helix_std.vertex_color_use_as_albedo = true
	helix_std.albedo_color = Color(1.0, 0.85, 0.45, 0.86)
	helix_std.emission_enabled = true
	helix_std.emission = Color(1.0, 0.46, 0.08)
	helix_std.emission_energy_multiplier = 4.4
	helix_std.render_priority = 6

	var make_helix_flame := func(phase_off: float, rad: float, width: float, turns: float) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 22
		for si in range(segs):
			var t0 := float(si) / float(segs)
			var t1 := float(si + 1) / float(segs)
			var y0 := t0 * blade_len
			var y1 := t1 * blade_len
			var a0 := t0 * TAU * turns + phase_off
			var a1 := t1 * TAU * turns + phase_off
			var r0 := rad * (0.55 + 0.65 * sin(t0 * PI))
			var r1 := rad * (0.55 + 0.65 * sin(t1 * PI))
			var w0 := width * (0.25 + 0.85 * sin(t0 * PI))
			var w1 := width * (0.25 + 0.85 * sin(t1 * PI))
			var c0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var c1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var n0 := Vector3(cos(a0), 0.35, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), 0.35, sin(a1)).normalized()
			var col0 := Color(1.0, 0.96, 0.72, 0.85 * sin(t0 * PI)).lerp(Color(1.0, 0.24, 0.04, 0.65 * sin(t0 * PI)), t0)
			var col1 := Color(1.0, 0.96, 0.72, 0.85 * sin(t1 * PI)).lerp(Color(1.0, 0.24, 0.04, 0.65 * sin(t1 * PI)), t1)
			st.set_color(col0); st.set_uv(Vector2(t0, 0.0)); st.add_vertex(c0 - n0 * w0)
			st.set_color(col0); st.set_uv(Vector2(t0, 1.0)); st.add_vertex(c0 + n0 * w0)
			st.set_color(col1); st.set_uv(Vector2(t1, 1.0)); st.add_vertex(c1 + n1 * w1)
			st.set_color(col0); st.set_uv(Vector2(t0, 0.0)); st.add_vertex(c0 - n0 * w0)
			st.set_color(col1); st.set_uv(Vector2(t1, 1.0)); st.add_vertex(c1 + n1 * w1)
			st.set_color(col1); st.set_uv(Vector2(t1, 0.0)); st.add_vertex(c1 - n1 * w1)
		return st.commit()

	var helix_pivot := Node3D.new()
	helix_pivot.name = "HinokamiHelixPivot"
	blade_fx_root.add_child(helix_pivot)
	hooks["hinokami_helix"] = helix_pivot

	for hi in range(2):
		var hmi := MeshInstance3D.new()
		hmi.mesh = make_helix_flame.call(float(hi) * PI, 0.16 + float(hi) * 0.05, 0.14, 2.35)
		hmi.material_override = helix_std
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		helix_pivot.add_child(hmi)

	# 3. Live World-Space Blazing Flame & Sparkling Golden Ember Trail (carves Demon Slayer fire arcs on every swing!)
	var fire_gp := GPUParticles3D.new()
	fire_gp.name = "HinokamiBladeFireTrail"
	fire_gp.amount = 48
	fire_gp.lifetime = 0.58
	fire_gp.preprocess = 0.35
	fire_gp.local_coords = false
	fire_gp.position = Vector3(0.0, blade_len * 0.52, 0.0)
	fire_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fpm := ParticleProcessMaterial.new()
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fpm.emission_box_extents = Vector3(0.11, blade_len * 0.44, 0.11)
	fpm.direction = Vector3(0.0, 1.0, 0.0)
	fpm.spread = 36.0
	fpm.gravity = Vector3(0.0, 2.2, 0.0)
	fpm.initial_velocity_min = 0.45
	fpm.initial_velocity_max = 1.65
	fpm.scale_min = 0.65
	fpm.scale_max = 1.65
	var fgrad := Gradient.new()
	fgrad.set_offset(0, 0.0); fgrad.set_color(0, Color(1.0, 0.98, 0.80, 0.96))
	fgrad.add_point(0.32, Color(1.0, 0.56, 0.10, 0.92))
	fgrad.set_offset(fgrad.get_point_count() - 1, 1.0); fgrad.set_color(fgrad.get_point_count() - 1, Color(0.86, 0.08, 0.03, 0.0))
	var fgt := GradientTexture1D.new(); fgt.gradient = fgrad
	fpm.color_ramp = fgt
	fire_gp.process_material = fpm
	fire_gp.draw_pass_1 = _ember_particle_mesh
	blade_fx_root.add_child(fire_gp)

	# 4. High-Sparkle Incandescent Gold Diamond Sparks spraying off the cutting edge!
	var spark_gp := GPUParticles3D.new()
	spark_gp.name = "HinokamiBladeSparks"
	spark_gp.amount = 34
	spark_gp.lifetime = 0.72
	spark_gp.preprocess = 0.35
	spark_gp.local_coords = false
	spark_gp.position = Vector3(0.0, blade_len * 0.58, 0.0)
	spark_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spm.emission_box_extents = Vector3(0.08, blade_len * 0.46, 0.08)
	spm.direction = Vector3(0.0, 1.0, 0.0)
	spm.spread = 75.0
	spm.gravity = Vector3(0.0, -2.4, 0.0)
	spm.initial_velocity_min = 1.2
	spm.initial_velocity_max = 3.2
	spm.scale_min = 0.32
	spm.scale_max = 0.78
	var sgrad := Gradient.new()
	sgrad.set_offset(0, 0.0); sgrad.set_color(0, Color(1.0, 1.0, 0.92, 1.0))
	sgrad.add_point(0.45, Color(1.0, 0.84, 0.24, 0.95))
	sgrad.set_offset(sgrad.get_point_count() - 1, 1.0); sgrad.set_color(sgrad.get_point_count() - 1, Color(1.0, 0.30, 0.04, 0.0))
	var sgt := GradientTexture1D.new(); sgt.gradient = sgrad
	spm.color_ramp = sgt
	spark_gp.process_material = spm
	spark_gp.draw_pass_1 = _solar_particle_mesh
	blade_fx_root.add_child(spark_gp)

	# 5. Blade-Mounted Flickering Firelight OmniLight3D casting golden-crimson fire onto Onijutsu's armor & ground!
	var blight := OmniLight3D.new()
	blight.name = "HinokamiBladeLight"
	blight.position = blade_mid
	blight.light_color = Color(1.0, 0.58, 0.16)
	blight.omni_range = 7.2
	blight.omni_attenuation = 1.45
	blight.shadow_enabled = false
	attach_parent.add_child(blight)
	_living_lights.append({ "light": blight, "base": 2.9, "amp": 1.15, "speed": 11.5, "phase": float(uid) * 1.9 })


func _bone_has_nla_rotation_track(ap: AnimationPlayer, bone_name: String) -> bool:
	if ap == null or bone_name.is_empty():
		return false
	var suffix := ":" + bone_name
	for aname in ap.get_animation_list():
		var short_n := String(aname).get_slice("/", String(aname).get_slice_count("/") - 1)
		if short_n != "Walk" and short_n != "Run" and short_n != "Fly" and short_n != "Idle":
			continue
		var anim := ap.get_animation(aname)
		if anim == null:
			continue
		var tcount := anim.get_track_count()
		for ti in range(tcount):
			var ttype := anim.track_get_type(ti)
			if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
				continue
			var tpath := String(anim.track_get_path(ti))
			if tpath.ends_with(suffix):
				return true
	return false


func _attach_runtime_spring_bones(skeleton: Skeleton3D, anim_player: AnimationPlayer, spring_sims: Array, allow_attach: bool) -> void:
	if not allow_attach or skeleton == null:
		return
	# Strictly pure decorative un-animated secondary chains (NEVER cape/cloak/skirt/tail bones fighting NLA Walk/Run tracks!)
	var specs := [
		["Spring_Sashimono", "Spring_Sashimono", 2.4, 0.45, 0.24, 0.03],
		["Spring_Ribbon", "Spring_Ribbon", 2.4, 0.45, 0.24, 0.03],
		["Spring_Whisker", "Spring_Whisker", 2.4, 0.45, 0.16, 0.03],
		["Spring_Hagoromo", "Spring_Hagoromo", 2.4, 0.45, 0.18, 0.03],
		["Hagoromo_L", "Hagoromo_L", 2.4, 0.45, 0.18, 0.03],
		["Hagoromo_R", "Hagoromo_R", 2.4, 0.45, 0.18, 0.03],
		["WhiskerL", "WhiskerL", 2.4, 0.45, 0.14, 0.03],
		["WhiskerR", "WhiskerR", 2.4, 0.45, 0.14, 0.03],
		["RibbonL", "RibbonL", 2.4, 0.45, 0.24, 0.03],
		["RibbonR", "RibbonR", 2.4, 0.45, 0.24, 0.03],
		["HairBack", "HairBack", 2.4, 0.45, 0.28, 0.03],
		["HairL", "HairL", 2.4, 0.45, 0.28, 0.03],
		["HairR", "HairR", 2.4, 0.45, 0.28, 0.03],
	]
	var valid_chains: Array = []
	for sp in specs:
		var rname: String = str(sp[0])
		var ename: String = str(sp[1])
		var ridx := skeleton.find_bone(rname)
		if ridx < 0:
			continue
		if _bone_has_nla_rotation_track(anim_player, rname):
			continue
		var eidx := skeleton.find_bone(ename)
		if eidx < 0 or _bone_has_nla_rotation_track(anim_player, ename):
			ename = rname
		valid_chains.append([rname, ename, float(sp[2]), float(sp[3]), float(sp[4]), float(sp[5])])
	if valid_chains.is_empty():
		return
	var sim := SpringBoneSimulator3D.new()
	sim.name = "SecondaryWindPhysics"
	skeleton.add_child(sim)
	sim.setting_count = valid_chains.size()
	for ci in range(valid_chains.size()):
		var ch: Array = valid_chains[ci]
		var rname: String = str(ch[0])
		var ename: String = str(ch[1])
		sim.set_root_bone_name(ci, rname)
		sim.set_end_bone_name(ci, ename)
		sim.set_stiffness(ci, float(ch[2]))
		sim.set_drag(ci, float(ch[3]))
		sim.set_gravity(ci, float(ch[4]))
		sim.set_gravity_direction(ci, Vector3(0.0, -1.0, 0.0))
		sim.set_radius(ci, float(ch[5]))
		if rname == ename:
			sim.set_extend_end_bone(ci, true)
			sim.set_end_bone_length(ci, 0.22)
	sim.active = false
	spring_sims.append(sim)


func _set_hook_array_visible(hooks: Dictionary, key: String, vis: bool) -> void:
	if not hooks.has(key):
		return
	var entry: Variant = hooks[key]
	if entry is Array:
		for n_var in entry:
			if n_var is Node3D:
				(n_var as Node3D).visible = vis
	elif entry is Node3D:
		(entry as Node3D).visible = vis


func _get_shared_team_material(base_mat: ShaderMaterial, team: int, tcol: Color, strip_hull: bool = false) -> ShaderMaterial:
	var upc: Variant = base_mat.get_shader_parameter("use_player_color")
	var uses_team: bool = (upc is bool) and bool(upc)
	var needs_strip: bool = strip_hull and base_mat.next_pass != null
	if not uses_team and not needs_strip:
		return base_mat
	var key := "%d_%d_%d" % [base_mat.get_instance_id(), team if uses_team else -1, 1 if needs_strip else 0]
	if _team_mat_cache.has(key):
		return _team_mat_cache[key] as ShaderMaterial
	var dup := base_mat.duplicate() as ShaderMaterial
	if uses_team:
		dup.set_shader_parameter("u_player_color", tcol)
	if needs_strip:
		dup.next_pass = null
	_team_mat_cache[key] = dup
	return dup


func _get_stealth_material() -> ShaderMaterial:
	if _stealth_mat == null:
		var sh := load(SHADER_STEALTH) as Shader
		if sh != null:
			_stealth_mat = ShaderMaterial.new()
			_stealth_mat.shader = sh
	return _stealth_mat


func _apply_unit_material_override(rec: Dictionary, is_demon_copy: bool, hull_mode: int, is_stealthed: bool = false) -> void:
	var surfaces: Array = rec["mesh_surfaces"]
	if is_stealthed:
		var smat := _get_stealth_material()
		if smat != null:
			for entry in surfaces:
				var mi: MeshInstance3D = entry[0]
				var sidx: int = int(entry[1])
				mi.set_surface_override_material(sidx, smat)
			return
	if not is_demon_copy and hull_mode == 0:
		for entry in surfaces:
			var mi: MeshInstance3D = entry[0]
			var sidx: int = int(entry[1])
			var base_m: ShaderMaterial = entry[2]
			mi.set_surface_override_material(sidx, base_m)
		return

	for entry in surfaces:
		var mi: MeshInstance3D = entry[0]
		var sidx: int = int(entry[1])
		var base_m: ShaderMaterial = entry[2]
		var dup := base_m.duplicate() as ShaderMaterial
		if is_demon_copy:
			dup.set_shader_parameter("crimson_demon_copy", true)
		if hull_mode != 0:
			var dh: ShaderMaterial = null
			if dup.next_pass is ShaderMaterial:
				dh = dup.next_pass.duplicate() as ShaderMaterial
			elif _hull_shader != null:
				dh = ShaderMaterial.new()
				dh.shader = _hull_shader
				dh.set_shader_parameter("outline_scale", 1.06)
			if dh != null:
				dh.set_shader_parameter("highlight_mode", hull_mode)
				dup.next_pass = dh
		mi.set_surface_override_material(sidx, dup)


func _update_unit_hit_flash_mats(rec: Dictionary, hf: float) -> void:
	var surfaces: Array = rec["mesh_surfaces"]
	if surfaces.is_empty():
		return
	var flash_mats: Array = rec["flash_mats"]
	if hf <= 0.01:
		if not flash_mats.is_empty():
			flash_mats.clear()
			_apply_unit_material_override(rec, bool(rec.get("demon_copy_applied", false)), int(rec.get("last_hull_mode", 0)), bool(rec.get("stealthed_applied", false)))
		return
	if flash_mats.is_empty():
		for entry in surfaces:
			var mi: MeshInstance3D = entry[0]
			var sidx: int = int(entry[1])
			var cur_m := mi.get_active_material(sidx)
			var base_m: ShaderMaterial = cur_m as ShaderMaterial if (cur_m is ShaderMaterial) else (entry[2] as ShaderMaterial)
			var dup := base_m.duplicate() as ShaderMaterial
			dup.set_shader_parameter("hit_flash", hf)
			mi.set_surface_override_material(sidx, dup)
			flash_mats.append(dup)
	else:
		for m_var in flash_mats:
			var sm: ShaderMaterial = m_var
			if sm != null:
				sm.set_shader_parameter("hit_flash", hf)


func _apply_unit_runtime_hooks(rec: Dictionary, kind: int, anim_id: int, fl: int, team: int) -> void:
	var node: Node3D = rec["node"]
	if node == null:
		return
	var hooks: Dictionary = rec["hooks"]

	# 1. Play NLA animation state via AnimationPlayer (smooth crossfade + alternating Attack/Attack2 & class juice!)
	if anim_id == 23:
		_clear_unit_additive_pose(rec, rec.get("skeleton", null) as Skeleton3D)
		_set_archer_kyudo_rig_visible(rec, hooks, false)
	var ap: AnimationPlayer = rec["anim_player"]
	if ap != null and not bool(rec["anim_paused"]) and kind != 9:
		var move_speed: float = maxf(float(rec.get("vel_horiz", 0.0)), float(rec.get("move_speed", 0.0)))
		var eff_anim_id := anim_id
		var prev_anim_id := int(rec.get("last_anim", -1))
		var is_multi_attack: bool = kind in [2, 8, 12, 15, 17, 30, 31] # Samurai, Daimyo, Hatamoto, Onijutsu, Shiro, Tanzen, Yukihime
		if anim_id == 4 and is_multi_attack and ap.has_animation("Attack2"):
			var attack_cycle_reset: bool = (prev_anim_id != 4 and prev_anim_id != 5) or (float(rec.get("attack_fx_cd", 0.0)) <= 0.0)
			if attack_cycle_reset:
				var next_p: int = 1 - int(rec.get("attack_combo_parity", 0))
				rec["attack_combo_parity"] = next_p
			if int(rec.get("attack_combo_parity", 0)) == 1:
				eff_anim_id = 5
		var loco_moving: bool = bool(rec.get("loco_moving", move_speed > 0.65))
		var clip := _resolve_anim_clip(ap, eff_anim_id, move_speed, loco_moving)
		if not clip.is_empty():
			var prev_clip := str(rec.get("last_clip", ""))
			var is_oneshot := ONESHOT_ANIM_CLIPS.has(clip) or clip == "Statue"
			# NEVER replay Death from frame 0 once already dead!
			if prev_clip == "Death" and clip == "Death":
				pass
			elif clip != prev_clip or (not is_oneshot and not ap.is_playing()):
				rec["last_clip"] = clip
				rec["last_anim"] = anim_id
				ap.play(clip, 0.16)
				# Attack / Attack2 onset -> class-specific forward lunge / recoil + weapon strike VFX!
				if (clip == "Attack" or clip == "Attack2") and prev_anim_id != anim_id:
					_trigger_melee_attack_juice(rec, kind, clip == "Attack2")
			elif (clip == "Attack" or clip == "Attack2") and float(rec.get("attack_fx_cd", 0.0)) <= 0.0:
				_trigger_melee_attack_juice(rec, kind, clip == "Attack2")

			if clip == "Walk" or clip == "Run" or clip == "Fly" or clip == "Carry":
				ap.speed_scale = _compute_locomotion_speed_scale(ap, clip, move_speed, kind)
			elif clip == "Attack" or clip == "Attack2" or clip.begins_with("Cast"):
				ap.speed_scale = _compute_combat_anim_speed_scale(ap, clip, kind)
			elif clip == "Idle":
				ap.speed_scale = 0.94 + fmod(float(int(rec["id"])) * 0.037, 0.12)
			else:
				ap.speed_scale = 1.0
			if hooks.has("extra_anim_players"):
				for eap_v in (hooks["extra_anim_players"] as Array):
					if eap_v is AnimationPlayer and is_instance_valid(eap_v):
						var eap := eap_v as AnimationPlayer
						if eap.has_animation(clip):
							if eap.current_animation != clip or (not is_oneshot and not eap.is_playing()):
								eap.play(clip, 0.16)
							eap.speed_scale = ap.speed_scale

	# 2. Lazy material override for Crimson Demon Copy + Shinobi Shadow-Cloak Stealth + Selected/Hovered hull
	if kind == 8 and hooks.has("daimyo_menpo_node"):
		var want_enemy := (team != local_team)
		if want_enemy != bool(hooks.get("daimyo_menpo_enemy", false)):
			var mn := hooks.get("daimyo_menpo_node", null) as Node3D
			if mn != null and is_instance_valid(mn):
				_apply_daimyo_gem_menpo_materials(mn, want_enemy)
				hooks["daimyo_menpo_enemy"] = want_enemy
	var is_demon_copy := (fl & FLAG_DEMON_COPY) != 0
	var is_stealthed := (fl & FLAG_STEALTHED) != 0
	var hull_mode := 0
	var uid: int = int(rec["id"])
	if selected_unit_ids.has(uid):
		hull_mode = 1 if team == local_team else 2
	elif hovered_entity_type == "unit" and hovered_entity_id == uid:
		hull_mode = 3 if team == local_team else 4
	var prev_stealthed := bool(rec.get("stealthed_applied", false))
	if is_demon_copy != bool(rec["demon_copy_applied"]) or hull_mode != int(rec["last_hull_mode"]) or is_stealthed != prev_stealthed:
		if is_stealthed and not prev_stealthed and (not is_enemy_stealthed_hidden(team, fl)) and node.visible and vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
			# Purple ninja smoke-bomb poof visible ONLY to owner when entering shadow-cloak!
			vfx_manager.call("_spawn_particles", node.position + Vector3(0.0, 0.95, 0.0), Color(0.42, 0.24, 0.78), 22, 1.4, 3.2, 0.45, 0.55, Vector3(0.0, 0.65, 0.0), 0.75, VfxManager.ParticleKind.CLOUD)
		rec["demon_copy_applied"] = is_demon_copy
		rec["stealthed_applied"] = is_stealthed
		rec["last_hull_mode"] = hull_mode
		if (rec["flash_mats"] as Array).is_empty():
			_apply_unit_material_override(rec, is_demon_copy, hull_mode, is_stealthed)

	# 3. Hero Shiro & Kansai Dragon split — grounded standing foot rig when Shiro dismounts (NEVER sits in mid-air!)
	if kind == 17 or kind == 22:
		var dismounted := (fl & FLAG_SHIRO_DISMOUNTED) != 0
		var show_rider := (kind == 17) and (not dismounted)
		var show_dragon := (kind == 22) or (kind == 17 and not dismounted)
		_set_hook_array_visible(hooks, "shiro_rider", show_rider)
		_set_hook_array_visible(hooks, "kansai_dragon", show_dragon)
		if kind == 17:
			var foot_rig: Node3D = hooks.get("shiro_foot_rig", null) as Node3D
			if dismounted:
				if foot_rig == null or not is_instance_valid(foot_rig):
					var ypref := _factory.find_prefab("unit_yumi")
					if ypref != null:
						foot_rig = ypref.instantiate() as Node3D
						if foot_rig != null:
							foot_rig.name = "ShiroFootRig"
							foot_rig.scale = Vector3.ONE * 1.14
							foot_rig.position = Vector3.ZERO
							_strip_attachment_colliders_and_hull(foot_rig, team, get_team_color(team))
							node.add_child(foot_rig)
							hooks["shiro_foot_rig"] = foot_rig
							var fap: AnimationPlayer = foot_rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
							if fap != null:
								_configure_anim_loops(fap)
								hooks["shiro_foot_ap"] = fap
				if foot_rig != null and is_instance_valid(foot_rig):
					foot_rig.visible = true
					var fap2: AnimationPlayer = hooks.get("shiro_foot_ap", null) as AnimationPlayer
					if fap2 != null and is_instance_valid(fap2):
						var fclip := _resolve_anim_clip(fap2, anim_id, float(rec.get("move_speed", 0.0)), bool(rec.get("loco_moving", false)))
						if not fclip.is_empty():
							var f_oneshot := ONESHOT_ANIM_CLIPS.has(fclip)
							if fclip != str(rec.get("shiro_foot_clip", "")) or (not f_oneshot and not fap2.is_playing()):
								rec["shiro_foot_clip"] = fclip
								fap2.play(fclip, 0.14)
			elif foot_rig != null and is_instance_valid(foot_rig):
				foot_rig.visible = false

	# 3b. Captive Hostages Tied with Rope to Wooden Stakes (Bandit Raid & Samurai's Wife quests!)
	var is_captive := (fl & FLAG_CAPTIVE_TIED) != 0
	var stake_node: Node3D = hooks.get("captive_stake", null) as Node3D
	if is_captive:
		if stake_node == null or not is_instance_valid(stake_node):
			stake_node = _make_captive_stake_and_ropes()
			node.add_child(stake_node)
			hooks["captive_stake"] = stake_node
		stake_node.visible = true
		# Tied captive MUST NEVER play Walk or Run animation while bound to the stake!
		if ap != null and is_instance_valid(ap):
			var cur_c: String = str(rec.get("last_clip", ""))
			if cur_c != "Idle" and ap.has_animation("Idle"):
				rec["last_clip"] = "Idle"
				rec["last_anim"] = 0
				ap.play("Idle", 0.08)
			ap.speed_scale = 0.35
	elif stake_node != null and is_instance_valid(stake_node):
		stake_node.queue_free()
		hooks.erase("captive_stake")
		if node.visible and vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
			vfx_manager.call("_spawn_particles", node.position + Vector3(0.0, 0.9, 0.0), Color(0.92, 0.84, 0.56), 14, 1.2, 2.6, -2.5, 0.24, Vector3(0.0, 0.8, 0.0), 0.7, VfxManager.ParticleKind.SPARK)

	# 3c. Squad Commander Ornate General Armor + Fluttering Clan Sashimono + Visual 10.5m Command Aura Ring!
	var is_commander := (fl & FLAG_SQUAD_COMMANDER) != 0
	var cmd_banner: Node3D = hooks.get("sashimono_banner", null) as Node3D
	if is_commander:
		if cmd_banner == null or not is_instance_valid(cmd_banner):
			cmd_banner = _make_squad_commander_sashimono(team, node, rec.get("skeleton", null) as Skeleton3D)
			node.add_child(cmd_banner)
			hooks["sashimono_banner"] = cmd_banner
		cmd_banner.visible = true
		if not bool(rec.get("commander_scale_applied", false)):
			rec["commander_scale_applied"] = true
			rec["base_scale"] = float(rec.get("base_scale", 1.0)) * 1.12
			node.scale = Vector3.ONE * float(rec["base_scale"])
	elif cmd_banner != null and is_instance_valid(cmd_banner):
		cmd_banner.visible = false

	# Visual Golden Valor Aura Ring under EVERY allied soldier inspired by the Commander's 10.5m Aura!
	var has_cmd_aura := (not is_commander) and ((fl & FLAG_COMMANDER_AURA) != 0)
	var cmd_buff_ring: Node3D = hooks.get("commander_buff_ring", null) as Node3D
	if has_cmd_aura:
		if cmd_buff_ring == null or not is_instance_valid(cmd_buff_ring):
			cmd_buff_ring = _make_commander_ally_aura_sigil()
			node.add_child(cmd_buff_ring)
			hooks["commander_buff_ring"] = cmd_buff_ring
		cmd_buff_ring.visible = true
	elif cmd_buff_ring != null and is_instance_valid(cmd_buff_ring):
		cmd_buff_ring.visible = false

	# 4. Hero Dzumamoto Sacred Mandala + Ornate Golden Barrier Dome (Skill 2) on EVERY shielded ally
	#    + Orbiting Golden Orbs of Harmony (Skill 1) floating above the head of EVERY regenerating ally!
	var invuln := (fl & FLAG_INVULNERABLE) != 0
	if kind == 16 and hooks.has("mandala"):
		var solar := (fl & FLAG_SOLAR_BUFF) != 0
		(hooks["mandala"] as Node3D).visible = invuln or solar

	var inv_dome: Node3D = hooks.get("invuln_dome", null) as Node3D
	if invuln:
		if inv_dome == null or not is_instance_valid(inv_dome):
			inv_dome = _make_sacred_aegis_dome_node(kind)
			node.add_child(inv_dome)
			hooks["invuln_dome"] = inv_dome
		inv_dome.visible = true
	elif inv_dome != null and is_instance_valid(inv_dome):
		inv_dome.visible = false

	var has_regen_orbs := (fl & FLAG_REGEN_ORB) != 0
	var orbs_node: Node3D = hooks.get("harmony_orbs", null) as Node3D
	if has_regen_orbs:
		if orbs_node == null or not is_instance_valid(orbs_node):
			orbs_node = _make_harmony_orbs_crown(kind)
			node.add_child(orbs_node)
			hooks["harmony_orbs"] = orbs_node
		orbs_node.visible = true
	elif orbs_node != null and is_instance_valid(orbs_node):
		orbs_node.visible = false

	# 5. Demon Jorogumo metamorphosis burst VFX on Maiden <-> Spider toggle!
	if kind == 19:
		var mut_now := 1 if (fl & FLAG_JOROGUMO_MUTATED) != 0 else 0
		var prev_mut := int(rec.get("last_joro_mutated", -1))
		if prev_mut >= 0 and mut_now != prev_mut and node.visible and vfx_manager != null:
			vfx_manager.spawn_jorogumo_morph_burst(node.position, mut_now == 1)
		rec["last_joro_mutated"] = mut_now

	# 6. Villager Era1..4_Gear + ricehat (Era 2) + Tool_* + Carry_* + Hunting Javelin across ALL teams' real Era
	var has_hunting_spear := (fl & FLAG_HUNTING_SPEAR) != 0
	if kind == 0 or kind == 29 or kind == 25:
		var era := int(_team_ages.get(team, _local_player_age if team == local_team else 1))
		if era != int(rec["last_era"]):
			rec["last_era"] = era
			for ei in range(1, 5):
				_set_hook_array_visible(hooks, "Era%d_Gear" % ei, ei == era)
			_set_hook_array_visible(hooks, "ricehat", era == 2)
		var active_tool := ""
		var show_hand_food_basket := false
		match anim_id:
			6: active_tool = "Tool_Axe"    # Chop
			7: active_tool = "Tool_Pick"   # Mine
			11: active_tool = "Tool_Hammer" # Build
			8: active_tool = "Tool_Hoe"    # Farm
			9: active_tool = ""            # Forage — NO Carry_Grain floating on back (villager already wears Era1 woven basket!)
			10: active_tool = "Tool_Knife" # Butcher
			12: # Carry — NEVER enable floating Carry_Grain; use clean hand-held woven bamboo food basket for FLAG_CARRY_FOOD!
				if (fl & FLAG_CARRY_FOOD) != 0:
					active_tool = ""
					show_hand_food_basket = true
				elif (fl & FLAG_CARRY_MINERAL) != 0:
					active_tool = "Carry_Ore"
				else:
					active_tool = "Carry_Wood"
		if has_hunting_spear and anim_id != 9 and anim_id != 12:
			active_tool = ""
		if active_tool != str(rec["last_tool"]):
			rec["last_tool"] = active_tool
			for tname in ["Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife", "Carry_Wood", "Carry_Ore", "Carry_Grain"]:
				_set_hook_array_visible(hooks, tname, tname == active_tool)

		# 6a. Clean small procedural woven bamboo Food Basket / Rice Sack tucked in right palm (hand_R) during Carry Food!
		var basket_node: Node3D = hooks.get("hand_food_basket", null) as Node3D
		if show_hand_food_basket:
			if basket_node == null or not is_instance_valid(basket_node):
				basket_node = _make_villager_food_basket_prop(rec.get("skeleton", null) as Skeleton3D, node)
				hooks["hand_food_basket"] = basket_node
			basket_node.visible = true
		elif basket_node != null and is_instance_valid(basket_node):
			basket_node.visible = false

	# 6b. Procedural 3D Bamboo Hunting Javelin prop (lazily attached to hand_R BoneAttachment3D, shown ONLY while FLAG_HUNTING_SPEAR is set!)
	var spear_node: Node3D = hooks.get("hunting_spear", null) as Node3D
	if has_hunting_spear:
		if spear_node == null or not is_instance_valid(spear_node):
			spear_node = _make_hunting_spear_prop(rec.get("skeleton", null) as Skeleton3D, node)
			hooks["hunting_spear"] = spear_node
		spear_node.visible = true
	elif spear_node != null and is_instance_valid(spear_node):
		spear_node.visible = false

	# 7. Terracotta Warrior eye ignition across ALL LOD0..LOD3 eye meshes
	if kind == 23 and hooks.has("TerracottaEyes"):
		var awakened := 1 if (fl & FLAG_EYES_AWAKENED) != 0 else 0
		if awakened != int(rec["last_eyes"]):
			rec["last_eyes"] = awakened
			var eyes_arr: Array = hooks["TerracottaEyes"] if hooks["TerracottaEyes"] is Array else [hooks["TerracottaEyes"]]
			for eye_n in eyes_arr:
				if eye_n is MeshInstance3D:
					var emi := eye_n as MeshInstance3D
					var mat := emi.get_active_material(0)
					if mat is ShaderMaterial:
						var dup := mat.duplicate() as ShaderMaterial
						dup.set_shader_parameter("emission_strength", 4.5 if awakened == 1 else 0.0)
						emi.set_surface_override_material(0, dup)

	# 8. Akuryo possession haunting twin-ring phantom sigil + 2 orbiting crimson & violet wisps (created lazily!)
	var possessed := (fl & FLAG_POSSESSED) != 0
	if possessed and not hooks.has("possess_halo"):
		var aura_grp := Node3D.new()
		aura_grp.name = "PossessHalo"
		aura_grp.position = Vector3(0.0, 2.15, -0.10)

		var outer_ring := MeshInstance3D.new()
		outer_ring.name = "OuterRing"
		outer_ring.mesh = _possess_outer_ring_mesh
		outer_ring.material_override = _possess_outer_mat
		outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura_grp.add_child(outer_ring)

		var inner_ring := MeshInstance3D.new()
		inner_ring.name = "InnerRing"
		inner_ring.mesh = _possess_inner_ring_mesh
		inner_ring.material_override = _possess_inner_mat
		inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura_grp.add_child(inner_ring)

		var wisp_crimson := MeshInstance3D.new()
		wisp_crimson.name = "WispCrimson"
		wisp_crimson.mesh = _possess_wisp_mesh
		wisp_crimson.material_override = _possess_wisp_crimson_mat
		wisp_crimson.position = Vector3(0.46, 0.0, 0.0)
		wisp_crimson.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura_grp.add_child(wisp_crimson)

		var wisp_violet := MeshInstance3D.new()
		wisp_violet.name = "WispViolet"
		wisp_violet.mesh = _possess_wisp_mesh
		wisp_violet.material_override = _possess_wisp_violet_mat
		wisp_violet.position = Vector3(-0.46, 0.0, 0.0)
		wisp_violet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura_grp.add_child(wisp_violet)

		node.add_child(aura_grp)
		hooks["possess_halo"] = aura_grp
	if hooks.has("possess_halo"):
		(hooks["possess_halo"] as Node3D).visible = possessed


func _trigger_melee_attack_juice(rec: Dictionary, kind: int, is_heavy: bool) -> void:
	# Class-specific attack lunge / recoil timing & silhouette kick!
	rec["lunge_t"] = 1.0
	rec["attack_fx_cd"] = 0.66
	if kind == 1: # Ashigaru sharp spear thrust lunge
		rec["lunge_mag"] = 0.22
		rec["lunge_speed"] = 5.8
		rec["lunge_pitch"] = 0.04
	elif kind in [4, 11, 28]: # Cavalry / Takeda Akazonae rear/charge lunge
		rec["lunge_mag"] = 0.26
		rec["lunge_speed"] = 4.2
		rec["lunge_pitch"] = -0.10
	elif kind == 9: # Ozutsu siege trebuchet MUST NOT rock or kick violently on attack!
		rec["lunge_t"] = 0.0
		rec["lunge_mag"] = 0.0
		rec["lunge_pitch"] = 0.0
		return
	elif kind in [7, 10]: # Teppo / Oda Tanegashima matchlock shoulder recoil kick
		rec["lunge_mag"] = -0.11
		rec["lunge_speed"] = 5.4
		rec["lunge_pitch"] = -0.05
	elif kind == 3: # Yumi archer subtle draw settle
		rec["lunge_mag"] = -0.05
		rec["lunge_speed"] = 5.0
		rec["lunge_pitch"] = 0.0
	else: # Samurai, Hatamoto, Daimyo, Shinobi, Sohei, Heroes, Demons
		rec["lunge_mag"] = 0.18 if is_heavy else 0.14
		rec["lunge_speed"] = 4.6
		rec["lunge_pitch"] = 0.03

	# Skip ranged bow / musket / cannon kinds for melee slash arcs (their VFX fires from projectile events)
	if kind in [3, 7, 9, 10]:
		return
	var node: Node3D = rec["node"]
	if node == null or not node.visible or vfx_manager == null:
		return
	var is_focal := bool(rec.get("is_focal_star", false))
	if not is_focal and _melee_slash_global_cd > 0.0:
		return
	_melee_slash_global_cd = 0.045
	var kkey := _get_unit_kind_key(kind)
	if not kkey.is_empty():
		vfx_manager.spawn_class_strike(node.position, node.rotation.y, kkey, is_heavy)
		return
	vfx_manager.spawn_melee_slash(node.position, node.rotation.y, Color(1.0, 0.96, 0.78), 2.15 if not is_heavy else 2.65)


func _sync_buildings(snap: Dictionary) -> void:
	var count: int = int(snap.get("building_count", 0))
	var ids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
	var teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("bldg_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("bldg_rotations", PackedFloat32Array())
	var hps: PackedFloat32Array = snap.get("bldg_hp", PackedFloat32Array())
	var max_hps: PackedFloat32Array = snap.get("bldg_max_hp", PackedFloat32Array())
	var progs: PackedFloat32Array = snap.get("bldg_progress", PackedFloat32Array())
	var flags_arr: PackedInt32Array = snap.get("bldg_flags", PackedInt32Array())
	var ent_ids: PackedInt32Array = snap.get("bldg_enterprise_ids", PackedInt32Array())
	var food_arr: PackedFloat32Array = snap.get("bldg_food_remaining", PackedFloat32Array())
	var max_food_arr: PackedFloat32Array = snap.get("bldg_max_food", PackedFloat32Array())
	var has_rally_arr: PackedInt32Array = snap.get("bldg_has_rally", PackedInt32Array())
	var rally_x_arr: PackedFloat32Array = snap.get("bldg_rally_x", PackedFloat32Array())
	var rally_z_arr: PackedFloat32Array = snap.get("bldg_rally_z", PackedFloat32Array())
	var rally_kind_arr: PackedInt32Array = snap.get("bldg_rally_kind", PackedInt32Array())

	var focus := _get_focus_world_pos()
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var seen: Dictionary = {}
	for i in range(count):
		var bid := ids[i]
		seen[bid] = true
		var kind := kinds[i]
		var team := teams[i]
		var pos := positions[i]
		var rot := rots[i]
		var hp := hps[i]
		var max_hp := maxf(1.0, max_hps[i])
		var prog := progs[i]
		var fl := flags_arr[i]

		var bmeta_f: Dictionary = buildings_meta[kind] if kind >= 0 and kind < buildings_meta.size() else {}
		var brad_f := float(bmeta_f.get("radius", 3.0))
		var b_fog_ok := (team == local_team) or reveal_all or _is_building_footprint_explored_fog(pos.x, pos.z, brad_f)
		var rec: Dictionary
		if not _bldg_pool.has(bid):
			rec = _create_building_stub(bid, kind, team, pos, rot)
			_bldg_pool[bid] = rec
			if kind == 13 or kind == 14:
				_wall_bastion_dirty = true
			if b_fog_ok and _dist_xz(pos, focus) <= 150.0:
				_materialize_building_visual(rec)
		else:
			rec = _bldg_pool[bid]

		rec["hp"] = hp
		rec["max_hp"] = max_hp
		rec["progress"] = prog
		rec["flags"] = fl
		rec["pos"] = pos
		rec["rot"] = rot
		rec["team"] = team
		rec["kind"] = kind
		rec["gate_open"] = (fl & 8) != 0
		rec["enterprise_id"] = ent_ids[i] if i < ent_ids.size() else -1
		rec["food_remaining"] = food_arr[i] if i < food_arr.size() else 0.0
		rec["max_food"] = max_food_arr[i] if i < max_food_arr.size() else 0.0
		rec["has_rally"] = (has_rally_arr[i] != 0) if i < has_rally_arr.size() else false
		rec["rally_x"] = rally_x_arr[i] if i < rally_x_arr.size() else pos.x
		rec["rally_z"] = rally_z_arr[i] if i < rally_z_arr.size() else pos.z
		rec["rally_kind"] = rally_kind_arr[i] if i < rally_kind_arr.size() else 0

		var node: Node3D = rec["node"]
		if node == null:
			continue

		var constructed := (fl & 1) != 0
		var was_constructed := bool(rec.get("was_constructed", constructed))
		var storm_damaged := (fl & 128) != 0
		# NEVER squish building Y-scale! Keep uniform base_scale on ModelRoot & smoothly rise out of earth during construction!
		var jolt_amt: float = float(_bldg_hammer_jolts.get(bid, 0.0))
		node.scale = Vector3(1.0 + jolt_amt * 0.032, 1.0 - jolt_amt * 0.028, 1.0 + jolt_amt * 0.032) if jolt_amt > 0.005 else Vector3.ONE
		var draw_pos := pos
		if bool(rec.get("is_farm", false)):
			draw_pos.y = float(rec.get("terrace_y", pos.y))
		node.position = draw_pos
		node.rotation.y = rot
		node.rotation.z = 0.048 if storm_damaged else 0.0
		var mroot: Node3D = rec.get("model_root", null)
		if mroot != null and is_instance_valid(mroot):
			var mh: float = float(rec.get("model_height", 4.0))
			mroot.position.y = 0.0 if constructed else (-mh * (1.0 - clampf(prog, 0.0, 1.0)) * 0.88)

		# Construction Bamboo Scaffolding + Nawabari Stakes + Era Crowns + Visual Upgrades + Clan Ornaments!
		_sync_building_scaffolding_and_era(rec, constructed, was_constructed, prog, draw_pos, team, kind)
		_sync_building_visual_upgrades(rec, fl, constructed, kind, team)
		var clan_orn: Node3D = rec.get("clan_orn_node", null) as Node3D
		if clan_orn != null and is_instance_valid(clan_orn):
			clan_orn.visible = constructed
		var cbast: Node3D = rec.get("corner_bastion_node", null) as Node3D
		if cbast != null and is_instance_valid(cbast):
			cbast.visible = constructed
		rec["was_constructed"] = constructed

		# Highlight hull outline on selected/hovered building (lazy override!)
		var hull_mode := 0
		if selected_building_id == bid:
			hull_mode = 1 if team == local_team else 2
		elif hovered_entity_type == "building" and hovered_entity_id == bid:
			hull_mode = 3 if team == local_team else 4
		if hull_mode != int(rec["last_hull_mode"]):
			rec["last_hull_mode"] = hull_mode
			_apply_unit_material_override(rec, false, hull_mode)

	_initial_era_synced = true

	for bid in _bldg_pool.keys():
		if not seen.has(bid):
			var dead_bkind: int = int(_bldg_pool[bid].get("kind", -1))
			if dead_bkind == 13 or dead_bkind == 14:
				_wall_bastion_dirty = true
			var old: Node3D = _bldg_pool[bid]["node"]
			if old != null and is_instance_valid(old):
				old.queue_free()
			_bldg_pool.erase(bid)
			_bldg_hammer_jolts.erase(bid)

	if _wall_bastion_dirty:
		_wall_bastion_dirty = false
		_refresh_wall_corner_bastions()


func _compute_farm_terrace_y(wx: float, wz: float, base_y: float) -> float:
	var max_h := maxf(base_y, sample_terrain_height(wx, wz))
	const OFF := 2.2
	var samples := [
		Vector2(-OFF, -OFF), Vector2(OFF, -OFF), Vector2(-OFF, OFF), Vector2(OFF, OFF),
		Vector2(-OFF, 0.0), Vector2(OFF, 0.0), Vector2(0.0, -OFF), Vector2(0.0, OFF),
	]
	for s in samples:
		max_h = maxf(max_h, sample_terrain_height(wx + s.x, wz + s.y))
	return max_h + 0.06


func _clear_grass_under_building(pos: Vector3, excl_radius: float) -> void:
	if _grass_chunks.is_empty():
		return
	var r2 := excl_radius * excl_radius
	var half := world_size * 0.5
	var chunk_size := world_size / float(GRASS_CHUNKS)
	var min_cx := clampi(int(floor((pos.x - excl_radius + half) / chunk_size)), 0, GRASS_CHUNKS - 1)
	var max_cx := clampi(int(floor((pos.x + excl_radius + half) / chunk_size)), 0, GRASS_CHUNKS - 1)
	var min_cz := clampi(int(floor((pos.z - excl_radius + half) / chunk_size)), 0, GRASS_CHUNKS - 1)
	var max_cz := clampi(int(floor((pos.z + excl_radius + half) / chunk_size)), 0, GRASS_CHUNKS - 1)
	var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -100.0, 0.0))
	for mmi in _grass_chunks:
		if not is_instance_valid(mmi) or mmi.multimesh == null:
			continue
		var parts := mmi.name.split("_")
		if parts.size() >= 3:
			var cx := int(parts[1])
			var cz := int(parts[2])
			if cx < min_cx or cx > max_cx or cz < min_cz or cz > max_cz:
				continue
		var mm := mmi.multimesh
		var cnt := mm.instance_count
		for idx in range(cnt):
			var xf := mm.get_instance_transform(idx)
			var dx := xf.origin.x - pos.x
			var dz := xf.origin.z - pos.z
			if dx * dx + dz * dz < r2:
				mm.set_instance_transform(idx, zero_xf)


func _create_building_stub(bid: int, kind: int, team: int, pos: Vector3, rot: float) -> Dictionary:
	var meta: Dictionary = buildings_meta[kind] if kind >= 0 and kind < buildings_meta.size() else {}
	var rad: float = float(meta.get("radius", 2.5))
	var mname: String = str(meta.get("model_name", ""))
	var is_farm := mname.to_lower().contains("farm") or bool(meta.get("is_farm", false))
	var terrace_y := _compute_farm_terrace_y(pos.x, pos.z, pos.y) if is_farm else pos.y
	return {
		"id": bid,
		"node": null,
		"kind": kind,
		"team": team,
		"cull_bucket": bid & 3,
		"radius": rad,
		"is_farm": is_farm,
		"terrace_y": terrace_y,
		"pos": pos,
		"rot": rot,
		"hp": float(meta.get("hp", 1000.0)),
		"max_hp": float(meta.get("hp", 1000.0)),
		"progress": 1.0,
		"flags": 1,
		"was_constructed": true,
		"scaffold_node": null,
		"era_crown_node": null,
		"era_crown_stage": 0,
		"gate_l": null,
		"gate_r": null,
		"gate_open": false,
		"gate_angle": 0.0,
		"enterprise_id": -1,
		"food_remaining": 0.0,
		"max_food": 0.0,
		"mesh_surfaces": [],
		"last_hull_mode": 0,
	}


func _materialize_building_visual(rec: Dictionary) -> void:
	if rec["node"] != null:
		return
	var bid: int = int(rec["id"])
	var kind: int = int(rec["kind"])
	var team: int = int(rec["team"])
	var pos: Vector3 = rec["pos"]
	var rot: float = float(rec["rot"])
	var rad: float = float(rec["radius"])
	var is_farm: bool = bool(rec.get("is_farm", false))
	var draw_pos := pos
	if is_farm:
		draw_pos.y = float(rec.get("terrace_y", pos.y))
	var meta: Dictionary = buildings_meta[kind] if kind >= 0 and kind < buildings_meta.size() else {}
	var mname: String = str(meta.get("model_name", "bldg_jp_house"))
	var tcol := get_team_color(team)

	var node := _factory.instantiate_building(mname, kind, tcol, rad)
	node.name = "Building_%d" % bid
	node.position = draw_pos
	node.rotation.y = rot
	node.scale = Vector3.ONE
	# Goddess Sunmo's Sacred Protective Shield Dome shimmering over the Pacifist Edoia Sanctuary (team 6 Shrine)!
	if team == 6 and kind == 10:
		var dome_m := SphereMesh.new()
		dome_m.radius = 12.5
		dome_m.height = 14.0
		dome_m.is_hemisphere = true
		dome_m.radial_segments = 32
		dome_m.rings = 14
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		dmat.albedo_color = Color(0.22, 0.92, 0.86, 0.13)
		dmat.emission_enabled = true
		dmat.emission = Color(0.26, 0.95, 0.88)
		dmat.emission_energy_multiplier = 1.45
		dmat.render_priority = 3
		var dome_mi := MeshInstance3D.new()
		dome_mi.name = "EdoiaSunmoShieldDome"
		dome_mi.mesh = dome_m
		dome_mi.material_override = dmat
		dome_mi.position = Vector3(0.0, 0.0, 0.0)
		dome_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(dome_mi)
		_edoia_shield_dome = dome_mi
	# Terraced Japanese tanada earthen-timber retaining skirt under rice paddies so slopes NEVER poke through water!
	if is_farm:
		var skirt_w := clampf(rad * 2.06, 4.4, 6.0)
		var skirt_box := BoxMesh.new()
		skirt_box.size = Vector3(skirt_w, 0.78, skirt_w)
		var skirt_mi := MeshInstance3D.new()
		skirt_mi.name = "TanadaRetainingSkirt"
		skirt_mi.mesh = skirt_box
		skirt_mi.position = Vector3(0.0, -0.39, 0.0)
		skirt_mi.material_override = _factory.make_comic_material(Color(0.39, 0.30, 0.20), false, Color.WHITE, false, 0.90, 0.02)
		skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.add_child(skirt_mi)
	_clear_grass_under_building(pos, rad + 1.05)
	var fl: int = int(rec["flags"])
	var prog: float = float(rec["progress"])
	var constructed := (fl & 1) != 0
	var base_sc: float = float(node.get_meta("base_scale", 1.0))
	var model_h: float = float(node.get_meta("model_height", 4.0))
	var mroot: Node3D = node.get_node_or_null("ModelRoot") as Node3D
	if mroot != null:
		mroot.position.y = 0.0 if constructed else (-model_h * (1.0 - clampf(prog, 0.0, 1.0)) * 0.88)
	node.set_meta("entity_type", "building")
	node.set_meta("entity_id", bid)
	_entities_root.add_child(node)

	var civ_key := _get_team_civ_key(team)
	var mesh_surfaces: Array = []
	var gate_l: Node3D = null
	var gate_r: Node3D = null
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.name == "GateDoor_L" and cur is Node3D:
			gate_l = cur as Node3D
		elif cur.name == "GateDoor_R" and cur is Node3D:
			gate_r = cur as Node3D
		elif cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			_apply_unit_lod_ranges(mi, true, false)
			var low_n := mi.name.to_lower()
			var skip_clan_tint := low_n.contains("portal") or low_n.contains("ember") or low_n.contains("chochin") or low_n.contains("flame") or low_n.contains("lantern") or low_n.contains("fire") or low_n.contains("glow") or low_n.contains("tanada")
			var scount := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()
			for s in range(scount):
				var mat := mi.get_active_material(s)
				if mat is ShaderMaterial:
					var smat := mat as ShaderMaterial
					var shared_mat: ShaderMaterial
					if not civ_key.is_empty() and not skip_clan_tint and kind != 5:
						shared_mat = _get_shared_clan_building_material(smat, team, tcol, civ_key)
					else:
						shared_mat = _get_shared_team_material(smat, team, tcol, false)
					if shared_mat != smat:
						mi.set_surface_override_material(s, shared_mat)
					mesh_surfaces.append([mi, s, shared_mat])
		elif cur is CollisionObject3D:
			cur.set_meta("entity_type", "building")
			cur.set_meta("entity_id", bid)
		for ch in cur.get_children():
			stack.append(ch)

	var clan_orn_node: Node3D = null
	if not civ_key.is_empty():
		clan_orn_node = _apply_clan_building_architecture(node, kind, team, civ_key, rad, model_h)
		if clan_orn_node != null:
			clan_orn_node.visible = constructed

	rec["node"] = node
	rec["model_root"] = mroot
	rec["base_scale"] = base_sc
	rec["model_height"] = model_h
	rec["gate_l"] = gate_l
	rec["gate_r"] = gate_r
	rec["mesh_surfaces"] = mesh_surfaces
	rec["clan_orn_node"] = clan_orn_node
	rec["last_hull_mode"] = 0
	rec["was_constructed"] = constructed
	rec["scaffold_node"] = null
	rec["era_crown_node"] = null
	rec["era_crown_stage"] = 0

	_sync_building_scaffolding_and_era(rec, constructed, constructed, prog, pos, team, kind)


func _strip_attachment_colliders_and_hull(root: Node, team: int, tcol: Color) -> void:
	var stack: Array[Node] = [root]
	var to_free: Array[Node] = []
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			to_free.append(cur)
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			_apply_unit_lod_ranges(mi, true, false)
			var scount := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()
			for s in range(scount):
				var mat := mi.get_active_material(s)
				if mat is ShaderMaterial:
					var shared_mat := _get_shared_team_material(mat as ShaderMaterial, team, tcol, false)
					if shared_mat != mat:
						mi.set_surface_override_material(s, shared_mat)
		for ch in cur.get_children():
			stack.append(ch)
	for fn in to_free:
		if is_instance_valid(fn):
			fn.free()


func _measure_node_min_y(root: Node3D) -> float:
	var has_any := false
	var min_y := 0.0
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var xf: Transform3D = item[1]
		if cur is Node3D and cur != root:
			xf = xf * (cur as Node3D).transform
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var ab := xf * (cur as MeshInstance3D).mesh.get_aabb()
			if not has_any or ab.position.y < min_y:
				min_y = ab.position.y
				has_any = true
		for ch in cur.get_children():
			stack.append([ch, xf])
	return min_y if has_any else 0.0


func _build_custom_construction_framework(kind: int, rad: float, mh: float, team: int, tcol: Color) -> Node3D:
	# Bespoke Sengoku timber/stone construction skeleton matching EACH building's real silhouette & height!
	var root := Node3D.new()
	root.name = "CustomConstructionFrame_%d" % kind
	var cedar_mat := _factory.make_comic_material(Color(0.46, 0.30, 0.16), false, Color.WHITE, false, 0.84, 0.04)
	var bamboo_mat := _factory.make_comic_material(Color(0.62, 0.52, 0.28), false, Color.WHITE, false, 0.80, 0.02)
	var stone_mat := _factory.make_comic_material(Color(0.44, 0.45, 0.48), false, Color.WHITE, false, 0.90, 0.05)
	var accent_mat := _factory.make_comic_material(tcol.lerp(Color(0.75, 0.24, 0.16), 0.35), false, Color.WHITE, false, 0.72, 0.08)

	var add_beam := func(sz: Vector3, pos_v: Vector3, mat: Material, rot_v: Vector3 = Vector3.ZERO) -> void:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos_v
		mi.rotation = rot_v
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)

	var add_post := func(r_top: float, r_bot: float, h: float, pos_v: Vector3, mat: Material, rot_v: Vector3 = Vector3.ZERO) -> void:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r_top; cm.bottom_radius = r_bot; cm.height = h; cm.radial_segments = 6
		mi.mesh = cm
		mi.material_override = mat
		mi.position = pos_v
		mi.rotation = rot_v
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)

	var hw := clampf(rad * 0.74, 1.15, 3.85)
	if kind == 5: # Rice Farm — flat irrigated paddy timber dike frame (height ~0.40m, ZERO tall scaffold!)
		var fhw := clampf(rad * 0.86, 1.8, 3.2)
		for sz_f: float in [-fhw, 0.0, fhw]:
			add_beam.call(Vector3(fhw * 2.04, 0.24, 0.22), Vector3(0.0, 0.14, sz_f), cedar_mat)
		for sx_f: float in [-fhw, 0.0, fhw]:
			add_beam.call(Vector3(0.22, 0.24, fhw * 2.04), Vector3(sx_f, 0.14, 0.0), cedar_mat)
		# Bamboo water-sluice spout on one edge
		add_post.call(0.08, 0.09, 1.35, Vector3(fhw * 0.72, 0.42, -fhw * 0.92), bamboo_mat, Vector3(0.0, 0.0, 1.32))
		return root

	if kind == 4: # Mining Camp — low rugged timber ore-shed + wooden hoist A-frame + ore cart crates (~2.35m tall!)
		var h := 2.25
		var w := clampf(rad * 0.76, 1.4, 2.35)
		var d := w * 0.82
		for sx: float in [-w, w]:
			for sz: float in [-d, d]:
				add_post.call(0.11, 0.13, h, Vector3(sx, h * 0.5, sz), cedar_mat)
		# Slanted mono-pitch mine-shed roof rafters (higher front, lower back)
		add_beam.call(Vector3(w * 2.25, 0.16, 0.16), Vector3(0.0, h + 0.18, -d), cedar_mat)
		add_beam.call(Vector3(w * 2.25, 0.16, 0.16), Vector3(0.0, h - 0.35, d), cedar_mat)
		for rx_i in range(4):
			var rx := lerpf(-w, w, float(rx_i) / 3.0)
			add_beam.call(Vector3(0.12, 0.14, d * 2.25), Vector3(rx, h - 0.08, 0.0), bamboo_mat, Vector3(0.22, 0.0, 0.0))
		# Signature Mining Hoist A-Frame & stone/ore supply crates inside the open shed
		add_beam.call(Vector3(0.16, 1.55, 0.16), Vector3(-w * 0.25, 0.78, 0.0), cedar_mat, Vector3(0.0, 0.0, -0.32))
		add_beam.call(Vector3(0.16, 1.55, 0.16), Vector3(w * 0.25, 0.78, 0.0), cedar_mat, Vector3(0.0, 0.0, 0.32))
		add_beam.call(Vector3(0.95, 0.52, 0.68), Vector3(w * 0.45, 0.28, d * 0.32), stone_mat)
		return root

	if kind == 3: # Lumber Camp — low open timber saw-shed + pitched A-frame roof + stacked cedar logs (~2.30m!)
		var h := 2.15
		var w := clampf(rad * 0.78, 1.45, 2.35)
		var d := w * 0.80
		for sx: float in [-w, w]:
			for sz: float in [-d, d]:
				add_post.call(0.10, 0.12, h, Vector3(sx, h * 0.5, sz), cedar_mat)
		add_beam.call(Vector3(w * 2.2, 0.15, 0.15), Vector3(0.0, h, -d), cedar_mat)
		add_beam.call(Vector3(w * 2.2, 0.15, 0.15), Vector3(0.0, h, d), cedar_mat)
		add_beam.call(Vector3(w * 2.3, 0.16, 0.16), Vector3(0.0, h + 0.78, 0.0), cedar_mat)
		for rx_i in range(3):
			var rx := lerpf(-w, w, float(rx_i) * 0.5)
			add_beam.call(Vector3(0.11, 0.12, d * 1.42), Vector3(rx, h + 0.38, -d * 0.5), bamboo_mat, Vector3(0.56, 0.0, 0.0))
			add_beam.call(Vector3(0.11, 0.12, d * 1.42), Vector3(rx, h + 0.38, d * 0.5), bamboo_mat, Vector3(-0.56, 0.0, 0.0))
		# Stacked freshly sawn cedar logs inside the lumber frame
		for li in range(3):
			add_post.call(0.16, 0.17, w * 1.35, Vector3(0.0, 0.22 + float(li / 2) * 0.28, -0.25 + float(li % 2) * 0.38), cedar_mat, Vector3(0.0, 0.0, PI * 0.5))
		return root

	if kind == 13 or kind == 14: # Wall (13) or Gate (14) — linear stone foundation + formwork planks & angled timber props!
		var wl := clampf(rad * 1.85, 2.2, 3.6)
		add_beam.call(Vector3(wl, 0.55, 0.92), Vector3(0.0, 0.28, 0.0), stone_mat)
		add_beam.call(Vector3(wl * 1.04, 0.16, 0.08), Vector3(0.0, 1.05, -0.52), cedar_mat)
		add_beam.call(Vector3(wl * 1.04, 0.16, 0.08), Vector3(0.0, 1.05, 0.52), cedar_mat)
		for sx: float in [-wl * 0.42, 0.0, wl * 0.42]:
			add_post.call(0.08, 0.10, 2.15 if kind == 13 else 3.35, Vector3(sx, 1.05 if kind == 13 else 1.65, -0.54), bamboo_mat)
			add_post.call(0.08, 0.10, 2.15 if kind == 13 else 3.35, Vector3(sx, 1.05 if kind == 13 else 1.65, 0.54), bamboo_mat)
		if kind == 14: # Twin tall gatehouse lintel beam
			add_beam.call(Vector3(wl * 1.08, 0.24, 1.24), Vector3(0.0, 3.25, 0.0), cedar_mat)
		return root

	if kind == 1 or kind == 2: # Minka House (1) or Mill (2) — compact 1-story Japanese timber post-and-beam cottage skeleton!
		var h := 2.45
		var w := clampf(rad * 0.72, 1.45, 2.35)
		add_beam.call(Vector3(w * 2.15, 0.26, w * 2.15), Vector3(0.0, 0.14, 0.0), stone_mat)
		for sx: float in [-w, w]:
			for sz: float in [-w, w]:
				add_post.call(0.10, 0.12, h, Vector3(sx, h * 0.5 + 0.12, sz), cedar_mat)
		for sz: float in [-w, w]:
			add_beam.call(Vector3(w * 2.12, 0.15, 0.15), Vector3(0.0, h + 0.10, sz), cedar_mat)
		for sx: float in [-w, w]:
			add_beam.call(Vector3(0.15, 0.15, w * 2.12), Vector3(sx, h + 0.10, 0.0), cedar_mat)
		# Crisp gable roof ridge & rafters
		add_beam.call(Vector3(w * 2.35, 0.18, 0.16), Vector3(0.0, h + 1.05, 0.0), cedar_mat)
		for rx_i in range(3):
			var rx := lerpf(-w, w, float(rx_i) * 0.5)
			add_beam.call(Vector3(0.11, 0.12, w * 1.48), Vector3(rx, h + 0.56, -w * 0.52), bamboo_mat, Vector3(0.62, 0.0, 0.0))
			add_beam.call(Vector3(0.11, 0.12, w * 1.48), Vector3(rx, h + 0.56, w * 0.52), bamboo_mat, Vector3(-0.62, 0.0, 0.0))
		return root

	if kind == 12: # Watch Tower — ONLY Watch Tower uses the tall narrow bamboo tower scaffolding!
		var scaf_pref := _factory.find_prefab("bldg_scaffolding")
		if scaf_pref != null:
			var sc_mesh := scaf_pref.instantiate() as Node3D
			if sc_mesh != null:
				_strip_attachment_colliders_and_hull(sc_mesh, team, tcol)
				if not _scaf_min_y_measured:
					_scaf_min_y_cache = _measure_node_min_y(sc_mesh)
					_scaf_min_y_measured = true
				var hsc := clampf(rad / 2.35, 0.58, 1.05)
				var vsc := clampf(mh / 4.4, 0.85, 1.38)
				sc_mesh.scale = Vector3(hsc, vsc, hsc)
				sc_mesh.position = Vector3(0.0, -_scaf_min_y_cache * vsc, 0.0)
				root.add_child(sc_mesh)
				return root

	if kind == 10 or kind == 16 or kind == 17: # Shrine (10), Hero Altar (16), Demon Barracks (17) — Sacred Gateway Ritual Frame!
		var is_demon := (kind == 17)
		var pillar_mat := _factory.make_comic_material(Color(0.14, 0.10, 0.18), false, Color.WHITE, false, 0.78, 0.12) if is_demon else accent_mat
		var h := clampf(mh * 0.78, 3.2, 4.4)
		add_beam.call(Vector3(hw * 2.1, 0.42, hw * 2.1), Vector3(0.0, 0.21, 0.0), stone_mat)
		for sx: float in [-hw * 0.72, hw * 0.72]:
			add_post.call(0.16, 0.20, h, Vector3(sx, h * 0.5 + 0.25, -hw * 0.45), pillar_mat)
			add_post.call(0.14, 0.17, h * 0.82, Vector3(sx, h * 0.41 + 0.25, hw * 0.55), cedar_mat)
		add_beam.call(Vector3(hw * 2.25, 0.28, 0.34), Vector3(0.0, h + 0.22, -hw * 0.45), pillar_mat)
		add_beam.call(Vector3(hw * 1.85, 0.18, 0.22), Vector3(0.0, h * 0.78 + 0.22, -hw * 0.45), bamboo_mat)
		return root

	if kind == 0 or kind == 15: # Town Center (0) & Castle (15) — Grand Stepped Ishigaki Stone Base + Two-Tier Hinoki Keep Frame!
		var h1 := 2.95
		var h2 := clampf(mh * 0.80, 4.6, 5.8)
		add_beam.call(Vector3(hw * 2.20, 0.58, hw * 2.20), Vector3(0.0, 0.29, 0.0), stone_mat)
		# Lower palace hall columns & eaves beams
		for sx: float in [-hw, 0.0, hw]:
			for sz: float in [-hw, hw]:
				add_post.call(0.14, 0.17, h1, Vector3(sx, h1 * 0.5 + 0.45, sz), cedar_mat)
		for sz: float in [-hw, hw]:
			add_beam.call(Vector3(hw * 2.18, 0.22, 0.22), Vector3(0.0, h1 + 0.45, sz), cedar_mat)
		for sx: float in [-hw, hw]:
			add_beam.call(Vector3(0.22, 0.22, hw * 2.18), Vector3(sx, h1 + 0.45, 0.0), cedar_mat)
		# Upper Tenshu keep core timber tower
		var uh := hw * 0.56
		for sx: float in [-uh, uh]:
			for sz: float in [-uh, uh]:
				add_post.call(0.12, 0.15, h2 - h1, Vector3(sx, h1 + 0.45 + (h2 - h1) * 0.5, sz), cedar_mat)
		add_beam.call(Vector3(uh * 2.25, 0.20, 0.20), Vector3(0.0, h2 + 0.40, -uh), accent_mat)
		add_beam.call(Vector3(uh * 2.25, 0.20, 0.20), Vector3(0.0, h2 + 0.40, uh), accent_mat)
		add_beam.call(Vector3(uh * 2.45, 0.24, 0.24), Vector3(0.0, h2 + 1.15, 0.0), cedar_mat)
		return root

	# Military / Crafting / Market Halls (Dojo=6, Archery=7, Stable=8, Forge=9, Market=11) — Wide Mid-Height Japanese Hall Frame!
	var hall_h := clampf(mh * 0.68, 2.55, 3.35)
	var hall_w := clampf(rad * 0.80, 1.85, 3.15)
	var hall_d := hall_w * 0.86
	add_beam.call(Vector3(hall_w * 2.12, 0.30, hall_d * 2.12), Vector3(0.0, 0.15, 0.0), stone_mat)
	for sx: float in [-hall_w, 0.0, hall_w]:
		for sz: float in [-hall_d, hall_d]:
			add_post.call(0.12, 0.14, hall_h, Vector3(sx, hall_h * 0.5 + 0.20, sz), cedar_mat)
	for sz: float in [-hall_d, hall_d]:
		add_beam.call(Vector3(hall_w * 2.15, 0.18, 0.18), Vector3(0.0, hall_h + 0.18, sz), cedar_mat)
	for sx: float in [-hall_w, hall_w]:
		add_beam.call(Vector3(0.18, 0.18, hall_d * 2.15), Vector3(sx, hall_h + 0.18, 0.0), cedar_mat)
	add_beam.call(Vector3(hall_w * 2.25, 0.20, 0.18), Vector3(0.0, hall_h + 1.05, 0.0), cedar_mat)
	for rx_i in range(4):
		var rx := lerpf(-hall_w, hall_w, float(rx_i) / 3.0)
		add_beam.call(Vector3(0.12, 0.12, hall_d * 1.48), Vector3(rx, hall_h + 0.60, -hall_d * 0.52), bamboo_mat, Vector3(0.60, 0.0, 0.0))
		add_beam.call(Vector3(0.12, 0.12, hall_d * 1.48), Vector3(rx, hall_h + 0.60, hall_d * 0.52), bamboo_mat, Vector3(-0.60, 0.0, 0.0))
	if kind == 9: # Forge stone furnace hearth base
		add_beam.call(Vector3(1.15, 1.35, 1.15), Vector3(-hall_w * 0.42, 0.72, 0.0), stone_mat)
	elif kind == 11: # Market twin cloth stall poles
		add_beam.call(Vector3(hall_w * 1.6, 0.10, 0.85), Vector3(0.0, 1.85, hall_d * 0.45), accent_mat)
	return root


func _sync_building_scaffolding_and_era(
	rec: Dictionary,
	constructed: bool,
	was_constructed: bool,
	_prog: float,
	pos: Vector3,
	team: int,
	kind: int
) -> void:
	var node: Node3D = rec["node"]
	if node == null or not is_instance_valid(node):
		return
	var tcol := get_team_color(team)
	var rad: float = float(rec["radius"])

	# 1. Multi-Stage Construction Site: Earthen Plot + Nawabari Stakes + Golden Shimenawa Rope + Bamboo Scaffolding!
	var scaf: Node3D = rec.get("scaffold_node", null)
	if not constructed:
		if scaf == null or not is_instance_valid(scaf):
			var site_root := Node3D.new()
			site_root.name = "ConstructionSiteRoot"
			var pad_mat := _factory.make_comic_material(Color(0.36, 0.28, 0.19), false, Color.WHITE, false, 0.92, 0.02)
			var stake_mat := _factory.make_comic_material(Color(0.46, 0.30, 0.16), false, Color.WHITE, false, 0.85, 0.03)
			var rope_mat := _factory.make_comic_material(Color(0.92, 0.76, 0.32), false, Color.WHITE, false, 0.55, 0.12, Color(0.95, 0.80, 0.34), 0.35)
			var plot_sz := maxf(2.2, rad * 1.88)
			var plot_z := 1.35 if kind == 13 else plot_sz
			var pad_mi := MeshInstance3D.new()
			var pad_m := BoxMesh.new()
			pad_m.size = Vector3(plot_sz, 0.10, plot_z)
			pad_mi.mesh = pad_m
			pad_mi.material_override = pad_mat
			pad_mi.position = Vector3(0.0, 0.03, 0.0)
			site_root.add_child(pad_mi)
			var half_px := plot_sz * 0.50
			var half_pz := plot_z * 0.50
			var stake_m := CylinderMesh.new()
			stake_m.top_radius = 0.055; stake_m.bottom_radius = 0.075; stake_m.height = 0.85 if kind == 5 else 1.05; stake_m.radial_segments = 6
			for sx: float in [-half_px, half_px]:
				for sz: float in [-half_pz, half_pz]:
					var st_mi := MeshInstance3D.new()
					st_mi.mesh = stake_m
					st_mi.material_override = stake_mat
					st_mi.position = Vector3(sx, stake_m.height * 0.48, sz)
					site_root.add_child(st_mi)
			# Golden Nawabari survey ropes spanning all 4 sides
			for side_idx in range(4):
				var rp_mi := MeshInstance3D.new()
				var rp_m := BoxMesh.new()
				if side_idx < 2:
					rp_m.size = Vector3(plot_sz, 0.05, 0.05)
					rp_mi.position = Vector3(0.0, 0.62 if kind == 5 else 0.76, -half_pz if side_idx == 0 else half_pz)
				else:
					rp_m.size = Vector3(0.05, 0.05, plot_z)
					rp_mi.position = Vector3(-half_px if side_idx == 2 else half_px, 0.62 if kind == 5 else 0.76, 0.0)
				rp_mi.mesh = rp_m
				rp_mi.material_override = rope_mat
				site_root.add_child(rp_mi)

			# Per-building bespoke architectural construction framework (ZERO giant watchtower scaffold on low camps/farms/walls!)
			var mh_scaf := float(rec.get("model_height", 3.6))
			var frame_root := _build_custom_construction_framework(kind, rad, mh_scaf, team, tcol)
			if frame_root != null:
				site_root.add_child(frame_root)
			node.add_child(site_root)
			rec["scaffold_node"] = site_root
	else:
		if scaf != null and is_instance_valid(scaf):
			scaf.queue_free()
			rec["scaffold_node"] = null
			if not was_constructed and vfx_manager != null and node.visible:
				vfx_manager.spawn_construction_complete_burst(pos, rad)
				_bldg_hammer_jolts[int(rec["id"])] = 1.35

	# 2. Era III (Kamakura) & Era IV (Sengoku) Architectural Crowns on constructed TC, Castles & Forges!
	if not constructed:
		return
	var team_age := int(_team_ages.get(team, _local_player_age if team == local_team else 1))
	var want_stage := 0
	var crown_prefab_name := ""
	var crown_pos := Vector3.ZERO
	var crown_scale := Vector3.ONE

	if kind == 0 or kind == 15: # Town Center (0) or Castle (15)
		if team_age >= 4:
			want_stage = 4
			crown_prefab_name = "era4_tenshu_crown"
			crown_pos = Vector3(0.0, 5.10 if kind == 0 else 6.35, 0.0)
			crown_scale = Vector3.ONE * (1.06 if kind == 0 else 1.16)
		elif team_age == 3:
			want_stage = 3
			crown_prefab_name = "era3_pagoda_tier"
			crown_pos = Vector3(0.0, 5.18 if kind == 0 else 6.30, 0.0)
			crown_scale = Vector3.ONE * (1.05 if kind == 0 else 1.12)
	elif kind == 9: # Forge (9) -> Tatara Blast Furnace at Era III+
		if team_age >= 3:
			want_stage = 3
			crown_prefab_name = "era_forge_tatara"
			crown_pos = Vector3(-2.15, 0.0, 1.45)
			crown_scale = Vector3.ONE * 1.12

	var cur_stage: int = int(rec.get("era_crown_stage", 0))
	if want_stage != cur_stage:
		var old_crown: Node3D = rec.get("era_crown_node", null)
		if old_crown != null and is_instance_valid(old_crown):
			old_crown.queue_free()
		rec["era_crown_node"] = null
		rec["era_crown_stage"] = want_stage
		if want_stage > 0 and not crown_prefab_name.is_empty():
			var cpref := _factory.find_prefab(crown_prefab_name)
			if cpref != null:
				var cinst := cpref.instantiate() as Node3D
				if cinst != null:
					cinst.name = "EraCrown_%d" % want_stage
					cinst.position = crown_pos
					cinst.scale = crown_scale
					_strip_attachment_colliders_and_hull(cinst, team, tcol)
					var crown_parent: Node3D = rec.get("model_root", node)
					if crown_parent == null or not is_instance_valid(crown_parent):
						crown_parent = node
					crown_parent.add_child(cinst)
					rec["era_crown_node"] = cinst
					if _initial_era_synced and cur_stage < want_stage and vfx_manager != null and node.visible:
						vfx_manager.spawn_era_upgrade_burst(pos)


func _make_captive_stake_and_ropes() -> Node3D:
	var root := Node3D.new()
	root.name = "CaptiveStakeAndRopes"
	var wood_mat := _factory.make_comic_material(Color(0.36, 0.24, 0.14), false, Color.WHITE, false, 0.88, 0.02)
	var rope_mat := _factory.make_comic_material(Color(0.76, 0.64, 0.38), false, Color.WHITE, false, 0.86, 0.02)
	# Thick wooden post anchored cleanly behind captive's spine
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.095; pm.bottom_radius = 0.135; pm.height = 2.45; pm.radial_segments = 8
	post.mesh = pm
	post.material_override = wood_mat
	post.position = Vector3(0.0, 1.18, -0.26)
	root.add_child(post)
	# Cross-beam near top of stake
	var crossbar := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.72, 0.11, 0.11)
	crossbar.mesh = cb
	crossbar.material_override = wood_mat
	crossbar.position = Vector3(0.0, 1.98, -0.26)
	root.add_child(crossbar)
	# 3 taut hemp rope coils wrapping chest, waist & wrists tightly around post!
	for ry: float in [0.92, 1.12, 1.32]:
		var coil := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.24; tm.outer_radius = 0.31; tm.rings = 10; tm.ring_segments = 6
		coil.mesh = tm
		coil.material_override = rope_mat
		coil.position = Vector3(0.0, ry, -0.10)
		coil.scale = Vector3(0.95, 1.0, 1.15)
		root.add_child(coil)
	return root


func _make_squad_commander_sashimono(team: int, unit_node: Node3D = null, skel: Skeleton3D = null) -> Node3D:
	var root := Node3D.new()
	root.name = "SquadCommanderSashimono"
	var tcol := get_team_color(team)
	var bamboo_mat := _factory.make_comic_material(Color(0.32, 0.24, 0.14), false, Color.WHITE, false, 0.82, 0.05)
	var gold_mat := _factory.make_comic_material(Color(0.98, 0.80, 0.24), false, Color.WHITE, false, 0.24, 0.88, Color(1.0, 0.84, 0.30), 0.55)
	var urushi_mat := _factory.make_comic_material(Color(0.10, 0.08, 0.12), false, Color.WHITE, false, 0.30, 0.55)
	var crimson_mat := _factory.make_comic_material(Color(0.82, 0.14, 0.12), false, Color.WHITE, false, 0.58, 0.12)

	# 1. Vertical bamboo back-pole + top horizontal cross-spar + golden finial
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.028; pm.bottom_radius = 0.036; pm.height = 2.75; pm.radial_segments = 6
	pole.mesh = pm; pole.material_override = bamboo_mat
	pole.position = Vector3(0.0, 1.98, -0.30)
	root.add_child(pole)

	var spar := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.022; sm.bottom_radius = 0.022; sm.height = 0.72; sm.radial_segments = 6
	spar.mesh = sm; spar.material_override = bamboo_mat
	spar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	spar.position = Vector3(0.0, 3.26, -0.30)
	root.add_child(spar)

	var finial := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.095; fm.height = 0.19; fm.radial_segments = 8; fm.rings = 4
	finial.mesh = fm; finial.material_override = gold_mat
	finial.position = Vector3(0.0, 3.40, -0.30)
	root.add_child(finial)

	# Cloth banner displaying Team Clan color + Clan Mon crest (cached material per team!)
	var ckey := "sash_%d" % team
	var cloth_mat: StandardMaterial3D
	if _sashimono_mat_cache.has(ckey):
		cloth_mat = _sashimono_mat_cache[ckey] as StandardMaterial3D
	else:
		cloth_mat = StandardMaterial3D.new()
		cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cloth_mat.albedo_color = tcol.lerp(Color(1.0, 0.94, 0.78), 0.18)
		cloth_mat.roughness = 0.76
		cloth_mat.emission_enabled = true
		cloth_mat.emission = tcol
		cloth_mat.emission_energy_multiplier = 0.25
		var mon_paths := [
			"res://assets/icons/civ_oda.png",
			"res://assets/icons/civ_takeda.png",
			"res://assets/icons/civ_tokugawa.png",
			"res://assets/icons/civ_iga.png",
			"res://assets/icons/civ_uesugi.png",
		]
		var civ_idx := clampi(team, 0, mon_paths.size() - 1)
		if ResourceLoader.exists(mon_paths[civ_idx]):
			cloth_mat.albedo_texture = load(mon_paths[civ_idx]) as Texture2D
		_sashimono_mat_cache[ckey] = cloth_mat

	var cloth := MeshInstance3D.new()
	cloth.name = "BannerCloth"
	var cm := BoxMesh.new()
	cm.size = Vector3(0.62, 1.24, 0.024)
	cloth.mesh = cm
	cloth.material_override = cloth_mat
	cloth.position = Vector3(0.0, 2.62, -0.34)
	root.add_child(cloth)

	# 2. VISIBLE 10.5m Golden Command Aura Ring on the ground + glowing inner Valor Halo under Commander's feet!
	var aura_mat := StandardMaterial3D.new()
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	aura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	aura_mat.albedo_color = Color(1.0, 0.84, 0.28, 0.42)
	aura_mat.emission_enabled = true
	aura_mat.emission = Color(1.0, 0.78, 0.22)
	aura_mat.emission_energy_multiplier = 2.4

	# Outer 10.5m radius perimeter ring (adjusted for unit ~1.12x base scale -> ~9.3m local!)
	var outer_ring := MeshInstance3D.new()
	outer_ring.name = "CommanderAuraOuterRing"
	var orm := TorusMesh.new()
	orm.inner_radius = 9.05; orm.outer_radius = 9.35; orm.rings = 64; orm.ring_segments = 6
	outer_ring.mesh = orm
	outer_ring.material_override = aura_mat
	outer_ring.position = Vector3(0.0, 0.14, 0.0)
	outer_ring.scale = Vector3(1.0, 0.18, 1.0)
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_ring)

	# Crisp inner spinning Golden Command Crest Ring right around the Commander's stance!
	var inner_ring := MeshInstance3D.new()
	inner_ring.name = "CommanderAuraInnerRing"
	var irm := TorusMesh.new()
	irm.inner_radius = 1.02; irm.outer_radius = 1.18; irm.rings = 32; irm.ring_segments = 6
	inner_ring.mesh = irm
	inner_ring.material_override = _mandala_mat
	inner_ring.position = Vector3(0.0, 0.16, 0.0)
	inner_ring.scale = Vector3(1.0, 0.22, 1.0)
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner_ring)

	# 3. ORNATE GENERAL ARMOR UPGRADES (Golden Horned Kabuto Crest + Gilded O-Sode Pauldrons + Gold Kamon Breastplate + Crimson Jinbaori War-Cape!)
	if skel != null and is_instance_valid(skel):
		# 3a. Grand Sweeping Golden Crescent Horns (Date-style Maedate) & Sun Emblem on Helmet!
		var helm_node: Node3D = unit_node.find_child("prop-helmet", true, false) as Node3D if unit_node != null else null
		if helm_node != null:
			var crest := Node3D.new()
			crest.name = "CommanderGoldenCrest"
			helm_node.add_child(crest)
			for side_s: float in [-1.0, 1.0]:
				var horn := MeshInstance3D.new()
				var hm := CylinderMesh.new()
				hm.top_radius = 0.012; hm.bottom_radius = 0.052; hm.height = 0.62; hm.radial_segments = 7
				horn.mesh = hm; horn.material_override = gold_mat
				horn.position = Vector3(side_s * 0.22, 0.36, 0.18)
				horn.rotation_degrees = Vector3(22.0, 0.0, -side_s * 38.0)
				crest.add_child(horn)
			var sun_disc := MeshInstance3D.new()
			var sdm := CylinderMesh.new()
			sdm.top_radius = 0.12; sdm.bottom_radius = 0.12; sdm.height = 0.035; sdm.radial_segments = 12
			sun_disc.mesh = sdm; sun_disc.material_override = crimson_mat
			sun_disc.position = Vector3(0.0, 0.24, 0.22)
			sun_disc.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			crest.add_child(sun_disc)

		# 3b. Heavy Gilded O-Sode Layered Shoulder Pauldrons on BOTH shoulders!
		for s_side in [["shoulder_L", 1.0], ["shoulder_R", -1.0]]:
			var sb_name: String = str(s_side[0])
			var sx_sign: float = float(s_side[1])
			if skel.find_bone(sb_name) >= 0:
				var sba := BoneAttachment3D.new()
				sba.name = "CommanderOSode_%s" % sb_name
				sba.bone_name = sb_name
				skel.add_child(sba)
				# Multi-tiered gilded urushi shoulder armor plates
				for tier in range(3):
					var plate := MeshInstance3D.new()
					var plm := BoxMesh.new()
					plm.size = Vector3(0.38 - float(tier) * 0.03, 0.12, 0.44 - float(tier) * 0.02)
					plate.mesh = plm
					plate.material_override = gold_mat if tier == 0 else (crimson_mat if tier == 2 else urushi_mat)
					plate.position = Vector3(sx_sign * (0.28 + float(tier) * 0.04), 0.18 - float(tier) * 0.13, 0.0)
					plate.rotation_degrees = Vector3(0.0, 0.0, -sx_sign * 22.0)
					sba.add_child(plate)

		# 3c. Gilded Clan Kamon Chest Medallion + Regal Crimson-and-Gold General's Jinbaori Cape!
		if skel.find_bone("chest") >= 0:
			var cba := BoneAttachment3D.new()
			cba.name = "CommanderChestRegalia"
			cba.bone_name = "chest"
			skel.add_child(cba)

			var kamon := MeshInstance3D.new()
			var km := CylinderMesh.new()
			km.top_radius = 0.20; km.bottom_radius = 0.22; km.height = 0.05; km.radial_segments = 14
			kamon.mesh = km; kamon.material_override = gold_mat
			kamon.position = Vector3(0.0, 0.12, 0.36)
			kamon.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			cba.add_child(kamon)

			var collar := MeshInstance3D.new()
			var colm := TorusMesh.new()
			colm.inner_radius = 0.22; colm.outer_radius = 0.38; colm.rings = 14; colm.ring_segments = 8
			collar.mesh = colm; collar.material_override = gold_mat
			collar.position = Vector3(0.0, 0.42, 0.0)
			collar.scale = Vector3(1.12, 0.55, 1.05)
			cba.add_child(collar)

			var cape := MeshInstance3D.new()
			var capm := BoxMesh.new()
			capm.size = Vector3(0.86, 1.48, 0.045)
			cape.mesh = capm; cape.material_override = crimson_mat
			cape.position = Vector3(0.0, -0.34, -0.42)
			cape.rotation_degrees = Vector3(14.0, 0.0, 0.0)
			cba.add_child(cape)

			var cape_trim := MeshInstance3D.new()
			var ctm := BoxMesh.new()
			ctm.size = Vector3(0.90, 0.14, 0.055)
			cape_trim.mesh = ctm; cape_trim.material_override = gold_mat
			cape_trim.position = Vector3(0.0, -0.70, 0.0)
			cape.add_child(cape_trim)

	return root


func _make_commander_ally_aura_sigil() -> Node3D:
	# Crisp luminous golden ground ring showing an allied soldier is empowered by the Commander's Aura!
	var root := Node3D.new()
	root.name = "CommanderAllyAuraSigil"
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.68; rm.outer_radius = 0.78; rm.rings = 24; rm.ring_segments = 6
	ring.mesh = rm
	ring.material_override = _mandala_mat
	ring.position = Vector3(0.0, 0.12, 0.0)
	ring.scale = Vector3(1.0, 0.20, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	return root


func _sync_building_visual_upgrades(rec: Dictionary, fl: int, constructed: bool, kind: int, team: int) -> void:
	var node: Node3D = rec.get("node", null)
	if node == null or not is_instance_valid(node):
		return
	var vis_bits := (fl & (16 | 32 | 64 | 128)) if constructed else 0
	var prev_bits := int(rec.get("last_visual_upgrade_bits", -1))
	if vis_bits == prev_bits:
		return
	rec["last_visual_upgrade_bits"] = vis_bits

	var old_upg: Node3D = rec.get("upgrade_visuals_node", null) as Node3D
	if old_upg != null and is_instance_valid(old_upg):
		old_upg.queue_free()
		rec["upgrade_visuals_node"] = null
	if vis_bits == 0:
		return

	var upg_root := Node3D.new()
	upg_root.name = "BuildingUpgradeVisuals"
	var rad: float = maxf(1.4, float(rec.get("radius", 2.4)))
	var mh: float = float(rec.get("model_height", 3.8))
	var tcol := get_team_color(team)
	var stone_mat := _factory.make_comic_material(Color(0.45, 0.47, 0.52), false, Color.WHITE, false, 0.88, 0.05)
	var bronze_mat := _factory.make_comic_material(Color(0.24, 0.21, 0.18), false, Color.WHITE, false, 0.34, 0.82)
	var wood_dark := _factory.make_comic_material(Color(0.26, 0.18, 0.12), false, Color.WHITE, false, 0.86, 0.04)
	var ember_mat := _factory.make_comic_material(Color(1.0, 0.56, 0.14), false, Color.WHITE, false, 0.35, 0.10, Color(1.0, 0.46, 0.10), 2.2)

	# BIT 16: Durability / Masonry Reinforcement — Heavy Ishigaki buttresses (NEVER attach crude gray-blue cubes onto Walls!)
	if (vis_bits & 16) != 0 and kind != 5:
		if kind == 13:
			# Subtle forged iron-studded dark cedar bracing beams tucked cleanly along the real wall timber profile!
			var beam_m := BoxMesh.new()
			beam_m.size = Vector3(0.16, minf(2.15, mh * 0.56), 0.14)
			var strap_m := BoxMesh.new()
			strap_m.size = Vector3(2.45, 0.10, 0.08)
			for sx_w: float in [-1.05, 1.05]:
				for sz_w: float in [-0.74, 0.74]:
					var post_mi := MeshInstance3D.new()
					post_mi.mesh = beam_m
					post_mi.material_override = wood_dark
					post_mi.position = Vector3(sx_w, beam_m.size.y * 0.48, sz_w)
					upg_root.add_child(post_mi)
			for sz_s: float in [-0.78, 0.78]:
				var band_mi := MeshInstance3D.new()
				band_mi.mesh = strap_m
				band_mi.material_override = bronze_mat
				band_mi.position = Vector3(0.0, minf(1.55, mh * 0.42), sz_s)
				upg_root.add_child(band_mi)
		else:
			var corner_d := rad * 0.78
			var butt_m := BoxMesh.new()
			butt_m.size = Vector3(0.68, minf(2.0, mh * 0.42), 0.68)
			for sx: float in [-corner_d, corner_d]:
				for sz: float in [-corner_d, corner_d]:
					var b_mi := MeshInstance3D.new()
					b_mi.mesh = butt_m
					b_mi.material_override = stone_mat
					b_mi.position = Vector3(sx, butt_m.size.y * 0.48, sz)
					upg_root.add_child(b_mi)

	# BIT 32: Damage / War Firepower — Defensive palisade spikes + twin flaming bronze braziers!
	if (vis_bits & 32) != 0 and kind != 5:
		var braz_d := rad * 0.84
		for sx: float in [-braz_d, braz_d]:
			var stand := MeshInstance3D.new()
			var sm := CylinderMesh.new()
			sm.top_radius = 0.26; sm.bottom_radius = 0.14; sm.height = 1.05; sm.radial_segments = 6
			stand.mesh = sm; stand.material_override = bronze_mat
			stand.position = Vector3(sx, 0.55, braz_d)
			upg_root.add_child(stand)
			var flame := MeshInstance3D.new()
			var flm := SphereMesh.new()
			flm.radius = 0.22; flm.height = 0.38; flm.radial_segments = 6; flm.rings = 4
			flame.mesh = flm; flame.material_override = ember_mat
			flame.position = Vector3(sx, 1.18, braz_d)
			upg_root.add_child(flame)

	# BIT 64: Final-Level WatchTower Swivel Cannons (4 cast-bronze Ozutsu cannons firing splash cannonballs!)
	if (vis_bits & 64) != 0 and kind == 12:
		var deck_y := clampf(mh * 0.68, 3.2, 5.8)
		var barrel_m := CylinderMesh.new()
		barrel_m.top_radius = 0.13; barrel_m.bottom_radius = 0.19; barrel_m.height = 1.48; barrel_m.radial_segments = 8
		var wheel_m := BoxMesh.new()
		wheel_m.size = Vector3(0.46, 0.28, 0.62)
		var gold_ring_m := TorusMesh.new()
		gold_ring_m.inner_radius = 0.12; gold_ring_m.outer_radius = 0.18; gold_ring_m.rings = 8; gold_ring_m.ring_segments = 6
		var gold_mat := _factory.make_comic_material(Color(0.92, 0.72, 0.22), false, Color.WHITE, false, 0.30, 0.85)
		for ci in range(4):
			var c_ang := float(ci) * (PI * 0.5)
			var c_piv := Node3D.new()
			c_piv.position = Vector3(0.0, deck_y, 0.0)
			c_piv.rotation.y = c_ang
			var carr := MeshInstance3D.new()
			carr.mesh = wheel_m; carr.material_override = wood_dark
			carr.position = Vector3(0.0, -0.06, rad * 0.65)
			c_piv.add_child(carr)
			var bar := MeshInstance3D.new()
			bar.mesh = barrel_m; bar.material_override = bronze_mat
			bar.rotation_degrees = Vector3(84.0, 0.0, 0.0)
			bar.position = Vector3(0.0, 0.12, rad * 0.88)
			c_piv.add_child(bar)
			var ring := MeshInstance3D.new()
			ring.mesh = gold_ring_m; ring.material_override = gold_mat
			ring.rotation_degrees = Vector3(84.0, 0.0, 0.0)
			ring.position = Vector3(0.0, 0.20, rad * 0.88 + 0.66)
			c_piv.add_child(ring)
			upg_root.add_child(c_piv)
		# Red/Gold Sengoku War Pennant atop the Cannon Yagura
		var flag_mi := MeshInstance3D.new()
		var fm := BoxMesh.new(); fm.size = Vector3(0.95, 0.45, 0.04)
		flag_mi.mesh = fm
		flag_mi.material_override = _factory.make_comic_material(tcol, false, Color.WHITE, false, 0.65, 0.05)
		flag_mi.position = Vector3(0.45, mh + 0.65, 0.0)
		upg_root.add_child(flag_mi)

	# BIT 128: Storm-Damaged Cracked Neutral Village Building (broken fallen timbers, dark fracture scars & rubble!)
	if (vis_bits & 128) != 0:
		var crack_mat := _factory.make_comic_material(Color(0.08, 0.07, 0.07), false, Color.WHITE, false, 0.95, 0.0)
		var rubble_mat := _factory.make_comic_material(Color(0.42, 0.36, 0.28), false, Color.WHITE, false, 0.92, 0.02)
		# Dark diagonal structural wall fracture slashes on all 4 facades
		var slash_m := BoxMesh.new()
		slash_m.size = Vector3(0.16, minf(2.1, mh * 0.55), 0.16)
		for fi in range(4):
			var fang := float(fi) * (PI * 0.5)
			var s_mi := MeshInstance3D.new()
			s_mi.mesh = slash_m
			s_mi.material_override = crack_mat
			s_mi.position = Vector3(sin(fang) * rad * 0.82, mh * 0.36, cos(fang) * rad * 0.82)
			s_mi.rotation = Vector3(0.25, fang, 0.42)
			upg_root.add_child(s_mi)
		# Fallen splintered roof beams & cracked stone debris scattered around foundation
		var beam_m := BoxMesh.new()
		beam_m.size = Vector3(1.65, 0.14, 0.18)
		for bi in range(4):
			var bang := float(bi) * 1.55 + 0.4
			var bm := MeshInstance3D.new()
			bm.mesh = beam_m; bm.material_override = wood_dark
			bm.position = Vector3(cos(bang) * (rad * 0.95), 0.14, sin(bang) * (rad * 0.95))
			bm.rotation = Vector3(0.12, bang + 0.6, 0.24)
			upg_root.add_child(bm)
		var rock_m := BoxMesh.new()
		rock_m.size = Vector3(0.48, 0.28, 0.44)
		for ri in range(5):
			var rang := float(ri) * 1.25 + 0.2
			var rm := MeshInstance3D.new()
			rm.mesh = rock_m; rm.material_override = rubble_mat
			rm.position = Vector3(cos(rang) * (rad * 1.05), 0.12, sin(rang) * (rad * 1.05))
			rm.rotation = Vector3(0.2, rang, -0.15)
			upg_root.add_child(rm)

	node.add_child(upg_root)
	rec["upgrade_visuals_node"] = upg_root


func _refresh_wall_corner_bastions() -> void:
	# Automatically mount a real 4K textured miniature Sengoku Watchtower (bldg_jp_tower) at any Wall corner!
	var walls: Array[Dictionary] = []
	for rec_v in _bldg_pool.values():
		var rec: Dictionary = rec_v
		var k: int = int(rec.get("kind", -1))
		if k == 13 or k == 14: # Wall (13) or Gate (14)
			walls.append(rec)
	if walls.is_empty():
		return
	var tower_prefab := _factory.find_prefab("bldg_jp_tower")
	if tower_prefab == null:
		tower_prefab = _factory.find_prefab("bldg_jp_watch_tower")

	for w in walls:
		if int(w.get("kind", -1)) != 13:
			continue
		var node: Node3D = w.get("node", null) as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var wp: Vector3 = w["pos"]
		var wteam: int = int(w["team"])
		var nbr_dirs: Array[Vector2] = []
		for o in walls:
			if int(o["id"]) == int(w["id"]) or int(o["team"]) != wteam:
				continue
			var op: Vector3 = o["pos"]
			var d2 := Vector2(op.x - wp.x, op.z - wp.z)
			var dist := d2.length()
			# Strictly direct adjacent walls/gates (~2.9-3.4m spacing); ignore 4.24m L-corner diagonals!
			if dist > 0.5 and dist <= 3.65:
				nbr_dirs.append(d2 / dist)
		var is_corner := false
		if nbr_dirs.size() >= 2:
			for a in range(nbr_dirs.size()):
				for b in range(a + 1, nbr_dirs.size()):
					if absf(nbr_dirs[a].dot(nbr_dirs[b])) < 0.65:
						is_corner = true
						break
				if is_corner:
					break
		var cur_bastion: Node3D = w.get("corner_bastion_node", null) as Node3D
		if is_corner:
			if cur_bastion == null or not is_instance_valid(cur_bastion):
				var b_root := Node3D.new()
				b_root.name = "WallCornerBastionTurret"
				if tower_prefab != null:
					var t_inst := tower_prefab.instantiate() as Node3D
					if t_inst != null:
						var tcol := get_team_color(wteam)
						var civ_k := _get_team_civ_key(wteam)
						var st: Array[Node] = [t_inst]
						var rem: Array[Node] = []
						while not st.is_empty():
							var cur: Node = st.pop_back()
							if cur is CollisionObject3D or cur is OccluderInstance3D:
								rem.append(cur)
								continue
							if cur is MeshInstance3D:
								var mi := cur as MeshInstance3D
								_apply_unit_lod_ranges(mi, true, false)
								var scount := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()
								for s in range(scount):
									var mat := mi.get_active_material(s)
									if mat is ShaderMaterial:
										var smat := mat as ShaderMaterial
										var shared_m := _get_shared_clan_building_material(smat, wteam, tcol, civ_k) if not civ_k.is_empty() else _get_shared_team_material(smat, wteam, tcol, false)
										if shared_m != smat:
											mi.set_surface_override_material(s, shared_m)
							for ch in cur.get_children():
								st.append(ch)
						for rn in rem:
							if is_instance_valid(rn):
								rn.free()
						# Built-in foundation extends to y=-3.5m -> sinks solidly into ground with zero floating gap!
						t_inst.scale = Vector3(0.46, 0.52, 0.46)
						t_inst.position = Vector3.ZERO
						b_root.add_child(t_inst)
				b_root.visible = (int(w.get("flags", 1)) & 1) != 0
				node.add_child(b_root)
				w["corner_bastion_node"] = b_root
		elif cur_bastion != null and is_instance_valid(cur_bastion):
			cur_bastion.queue_free()
			w["corner_bastion_node"] = null


# =============================================================================
# Clan Architectural Stylization System (Oda / Takeda / Tokugawa / Uesugi / Iga)
# =============================================================================

func _get_team_civ_key(team: int) -> String:
	if team < 0 or team >= 6:
		return "" # Neutral hamlets, enterprises & quest structures keep rustic neutral look
	if _team_civs.has(team):
		return str(_team_civs[team])
	var players_arr: Array = latest_snapshot.get("players", [])
	for p in players_arr:
		if p is Dictionary and int(p.get("team", -1)) == team:
			var ck := str(p.get("civ", "")).to_lower()
			if not ck.is_empty():
				_team_civs[team] = ck
				return ck
	const FALLBACK_CIVS := ["oda", "takeda", "tokugawa", "uesugi", "iga", "oda"]
	return FALLBACK_CIVS[team % FALLBACK_CIVS.size()]


func _get_clan_arch_spec(civ_key: String) -> Dictionary:
	match civ_key:
		"oda":
			return {
				"albedo_tint": Color(0.95, 0.93, 0.97),
				"rim": Color(1.0, 0.86, 0.44),
				"banner": Color(0.11, 0.09, 0.14),
				"trim": Color(0.96, 0.78, 0.24),
				"lantern": Color(1.0, 0.74, 0.24),
				"accent": Color(0.78, 0.16, 0.12),
			}
		"takeda":
			return {
				"albedo_tint": Color(1.14, 0.85, 0.79),
				"rim": Color(1.0, 0.54, 0.32),
				"banner": Color(0.72, 0.12, 0.10),
				"trim": Color(0.92, 0.70, 0.22),
				"lantern": Color(1.0, 0.28, 0.16),
				"accent": Color(0.32, 0.20, 0.14),
			}
		"tokugawa":
			return {
				"albedo_tint": Color(0.86, 1.05, 1.03),
				"rim": Color(0.62, 0.96, 0.82),
				"banner": Color(0.10, 0.34, 0.32),
				"trim": Color(0.96, 0.80, 0.28),
				"lantern": Color(0.42, 0.96, 0.68),
				"accent": Color(0.16, 0.46, 0.38),
			}
		"uesugi":
			return {
				"albedo_tint": Color(0.87, 0.96, 1.15),
				"rim": Color(0.76, 0.90, 1.0),
				"banner": Color(0.14, 0.28, 0.56),
				"trim": Color(0.90, 0.93, 0.98),
				"lantern": Color(0.56, 0.84, 1.0),
				"accent": Color(0.92, 0.94, 0.98),
			}
		"iga":
			return {
				"albedo_tint": Color(0.88, 0.81, 1.10),
				"rim": Color(0.76, 0.56, 1.0),
				"banner": Color(0.24, 0.12, 0.36),
				"trim": Color(0.74, 0.58, 0.94),
				"lantern": Color(0.72, 0.42, 1.0),
				"accent": Color(0.14, 0.10, 0.20),
			}
	return {}


func _get_shared_clan_building_material(base_mat: ShaderMaterial, team: int, tcol: Color, civ_key: String) -> ShaderMaterial:
	var team_mat := _get_shared_team_material(base_mat, team, tcol, false)
	var spec := _get_clan_arch_spec(civ_key)
	if spec.is_empty():
		return team_mat
	var ckey := "%d_%d_%s" % [base_mat.get_instance_id(), team, civ_key]
	if _clan_bldg_mat_cache.has(ckey):
		return _clan_bldg_mat_cache[ckey] as ShaderMaterial
	var dup := team_mat.duplicate() as ShaderMaterial
	var cur_tint_v: Variant = dup.get_shader_parameter("albedo_tint")
	var cur_tint: Color = cur_tint_v as Color if cur_tint_v is Color else Color.WHITE
	var clan_t: Color = spec["albedo_tint"] as Color
	dup.set_shader_parameter("albedo_tint", Color(cur_tint.r * clan_t.r, cur_tint.g * clan_t.g, cur_tint.b * clan_t.b, cur_tint.a))
	dup.set_shader_parameter("rim_light_color", spec["rim"] as Color)
	_clan_bldg_mat_cache[ckey] = dup
	return dup


func _get_clan_arch_mesh(mesh_key: String) -> Mesh:
	if _clan_arch_meshes.has(mesh_key):
		return _clan_arch_meshes[mesh_key] as Mesh
	var m: Mesh
	match mesh_key:
		"pole":
			var c := CylinderMesh.new()
			c.top_radius = 0.032; c.bottom_radius = 0.044; c.height = 3.05; c.radial_segments = 6
			m = c
		"crossbar":
			var cb := BoxMesh.new()
			cb.size = Vector3(0.56, 0.045, 0.045)
			m = cb
		"cloth":
			var cl := BoxMesh.new()
			cl.size = Vector3(0.48, 1.42, 0.024)
			m = cl
		"trim_bar":
			var tb := BoxMesh.new()
			tb.size = Vector3(0.50, 0.10, 0.034)
			m = tb
		"lantern_body":
			var lb := SphereMesh.new()
			lb.radius = 0.16; lb.height = 0.40; lb.radial_segments = 8; lb.rings = 5
			m = lb
		"lantern_cap":
			var lc := CylinderMesh.new()
			lc.top_radius = 0.11; lc.bottom_radius = 0.14; lc.height = 0.07; lc.radial_segments = 8
			m = lc
		"shachi_body":
			var sb := CapsuleMesh.new()
			sb.radius = 0.15; sb.height = 0.72; sb.radial_segments = 7; sb.rings = 4
			m = sb
		"shachi_tail":
			var st := CylinderMesh.new()
			st.top_radius = 0.02; st.bottom_radius = 0.17; st.height = 0.46; st.radial_segments = 5
			m = st
		"horn":
			var h := CylinderMesh.new()
			h.top_radius = 0.02; h.bottom_radius = 0.11; h.height = 0.78; h.radial_segments = 6
			m = h
		"crest_disc":
			var cd := CylinderMesh.new()
			cd.top_radius = 0.34; cd.bottom_radius = 0.34; cd.height = 0.08; cd.radial_segments = 12
			m = cd
		"spire":
			var sp := CylinderMesh.new()
			sp.top_radius = 0.015; sp.bottom_radius = 0.13; sp.height = 0.88; sp.radial_segments = 6
			m = sp
		"crescent":
			var cr := TorusMesh.new()
			cr.inner_radius = 0.16; cr.outer_radius = 0.28; cr.rings = 10; cr.ring_segments = 6
			m = cr
		_:
			var bx := BoxMesh.new()
			bx.size = Vector3(0.25, 0.25, 0.25)
			m = bx
	_clan_arch_meshes[mesh_key] = m
	return m


func _measure_building_local_aabb(node: Node3D) -> AABB:
	var has_any := false
	var merged := AABB()
	var mroot := node.get_node_or_null("ModelRoot") as Node3D
	var scan_root: Node3D = mroot if mroot != null else node
	var root_xf := scan_root.transform if scan_root != node else Transform3D.IDENTITY
	var stack: Array = [[scan_root, root_xf]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var xf: Transform3D = item[1]
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var low_n := mi.name.to_lower()
			var skip_part := low_n.contains("skirt") or low_n.contains("banner") or low_n.contains("flag") or low_n.contains("pole") or low_n.contains("smoke")
			if mi.mesh != null and not skip_part:
				var box := xf * mi.mesh.get_aabb()
				if not has_any:
					merged = box
					has_any = true
				else:
					merged = merged.merge(box)
		for ch in cur.get_children():
			var next_xf := xf * (ch as Node3D).transform if ch is Node3D else xf
			stack.append([ch, next_xf])
	if not has_any:
		return AABB(Vector3(-2.0, 0.0, -2.0), Vector3(4.0, 4.0, 4.0))
	return merged


func _apply_clan_building_architecture(
	node: Node3D,
	kind: int,
	team: int,
	civ_key: String,
	radius: float,
	height: float
) -> Node3D:
	# Skip Farm (5), Wall (13), Gate (14), DemonBarracks (17) for 3D ridge ornaments
	if kind == 5 or kind == 13 or kind == 14 or kind == 17:
		return null
	var spec := _get_clan_arch_spec(civ_key)
	if spec.is_empty():
		return null

	var orn_root := Node3D.new()
	orn_root.name = "ClanArchitectureOrnaments"
	node.add_child(orn_root)

	var aabb := _measure_building_local_aabb(node)
	var top_y := clampf(aabb.position.y + aabb.size.y, maxf(2.4, height * 0.72), maxf(height * 1.05, 9.6))
	var ridge_y := clampf(aabb.position.y + aabb.size.y * 0.84, 2.2, top_y - 0.35)
	var ridge_span := clampf(aabb.size.x * 0.11, 0.42, minf(0.95, radius * 0.28))
	var eave_y := clampf(top_y * 0.40, 1.7, 3.2)
	var eave_x := clampf(minf(aabb.size.x * 0.28, radius * 0.54), 0.85, 2.25)
	var eave_z := clampf(minf(aabb.size.z * 0.34, radius * 0.64), 0.95, 2.75)

	var tcol := get_team_color(team)
	var pole_mat := _factory.make_comic_material(Color(0.16, 0.12, 0.09), false, Color.WHITE, false, 0.82, 0.08)
	var banner_col: Color = (spec["banner"] as Color).lerp(tcol, 0.38)
	var banner_mat := _factory.make_comic_material(banner_col, false, Color.WHITE, false, 0.74, 0.04)
	var trim_mat := _factory.make_comic_material(spec["trim"] as Color, false, Color.WHITE, false, 0.30, 0.82)
	var accent_mat := _factory.make_comic_material(spec["accent"] as Color, false, Color.WHITE, false, 0.42, 0.46)
	var lan_col: Color = spec["lantern"] as Color
	var lan_mat := _factory.make_comic_material(lan_col, false, Color.WHITE, false, 0.32, 0.05, lan_col, 2.0)

	# 1. Entrance Pair of 3D Clan Nobori Banners (TC, Castle, Dojo, Archery, Stable, Market, Shrine, HeroAltar)
	if kind in [0, 6, 7, 8, 10, 11, 15, 16]:
		var nx := clampf(radius * 0.64, 1.25, 3.05)
		var nz := clampf(radius * 0.86, 1.70, 4.10)
		var pole_m := _get_clan_arch_mesh("pole")
		var bar_m := _get_clan_arch_mesh("crossbar")
		var cloth_m := _get_clan_arch_mesh("cloth")
		var trim_m := _get_clan_arch_mesh("trim_bar")
		for side: float in [-1.0, 1.0]:
			var b_piv := Node3D.new()
			b_piv.position = Vector3(side * nx, 0.0, nz)
			orn_root.add_child(b_piv)

			var pole := MeshInstance3D.new()
			pole.mesh = pole_m
			pole.material_override = pole_mat
			pole.position = Vector3(0.0, 1.18, 0.0) # Extends down to y=-0.34m so grounded on slopes!
			pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_piv.add_child(pole)

			var bar := MeshInstance3D.new()
			bar.mesh = bar_m
			bar.material_override = trim_mat
			bar.position = Vector3(side * 0.25, 2.66, 0.0)
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_piv.add_child(bar)

			var cloth := MeshInstance3D.new()
			cloth.mesh = cloth_m
			cloth.material_override = banner_mat
			cloth.position = Vector3(side * 0.25, 1.94, 0.0)
			cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_piv.add_child(cloth)

			var tbar := MeshInstance3D.new()
			tbar.mesh = trim_m
			tbar.material_override = trim_mat
			tbar.position = Vector3(0.0, 0.42, 0.0)
			tbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cloth.add_child(tbar)

			if _clan_nobori_cloths.size() < 160:
				_clan_nobori_cloths.append({ "node": cloth, "phase": randf_range(0.0, TAU) })

	# 2. Twin Glowing Clan Eaves Lanterns tucked cleanly beneath front eaves
	var lbody_m := _get_clan_arch_mesh("lantern_body")
	var lcap_m := _get_clan_arch_mesh("lantern_cap")
	for side: float in [-1.0, 1.0]:
		var lgrp := Node3D.new()
		lgrp.position = Vector3(side * eave_x, eave_y, eave_z)
		orn_root.add_child(lgrp)
		var lb := MeshInstance3D.new()
		lb.mesh = lbody_m; lb.material_override = lan_mat
		lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lgrp.add_child(lb)
		var lc := MeshInstance3D.new()
		lc.mesh = lcap_m; lc.material_override = pole_mat
		lc.position = Vector3(0.0, 0.21, 0.0)
		lc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lgrp.add_child(lc)

	# 3. Signature Clan Roof Ridge Finials — grand civic/military roofs ONLY (TC, Dojo, Shrine, Castle),
	#    seated flush into the central roof ridge beam with refined architectural proportions (ZERO floating horns!)
	if kind in [0, 6, 10, 15]:
		var base_y := ridge_y - 0.22
		var sc_f := clampf(radius / 5.2, 0.42, 0.68)
		match civ_key:
			"oda":
				# Azuchi Castle Twin Curved Imperial Golden Shachihoko Finials seated flush on roof ridge ends
				var sb_m := _get_clan_arch_mesh("shachi_body")
				var st_m := _get_clan_arch_mesh("shachi_tail")
				for side: float in [-1.0, 1.0]:
					var sh := Node3D.new()
					sh.position = Vector3(side * ridge_span, base_y, 0.0)
					sh.scale = Vector3.ONE * sc_f
					orn_root.add_child(sh)
					var b_mi := MeshInstance3D.new()
					b_mi.mesh = sb_m; b_mi.material_override = trim_mat
					b_mi.position = Vector3(0.0, 0.20, 0.0)
					b_mi.rotation_degrees = Vector3(0.0, 0.0, -side * 18.0)
					b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					sh.add_child(b_mi)
					var t_mi := MeshInstance3D.new()
					t_mi.mesh = st_m; t_mi.material_override = trim_mat
					t_mi.position = Vector3(side * 0.12, 0.56, 0.0)
					t_mi.rotation_degrees = Vector3(0.0, 0.0, side * 24.0)
					t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					sh.add_child(t_mi)
			"takeda":
				# Kofu Twin Vermilion-Gold Armored War-Horns (Kuwagata) + Central Takeda Crest Disc
				var h_m := _get_clan_arch_mesh("horn")
				var d_m := _get_clan_arch_mesh("crest_disc")
				var disc := MeshInstance3D.new()
				disc.mesh = d_m; disc.material_override = trim_mat
				disc.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				disc.position = Vector3(0.0, base_y + 0.24 * sc_f, 0.0)
				disc.scale = Vector3.ONE * sc_f
				disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				orn_root.add_child(disc)
				for side: float in [-1.0, 1.0]:
					var horn := MeshInstance3D.new()
					horn.mesh = h_m; horn.material_override = trim_mat
					horn.position = Vector3(side * 0.30 * sc_f, base_y + 0.38 * sc_f, 0.0)
					horn.rotation_degrees = Vector3(0.0, 0.0, -side * 32.0)
					horn.scale = Vector3.ONE * sc_f
					horn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					orn_root.add_child(horn)
			"tokugawa":
				# Edo Central Imperial Gold Aoi Crest Medallion flanked by Twin Jade-Bronze Ridge Spires
				var d_m := _get_clan_arch_mesh("crest_disc")
				var sp_m := _get_clan_arch_mesh("spire")
				var crest := MeshInstance3D.new()
				crest.mesh = d_m; crest.material_override = trim_mat
				crest.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				crest.position = Vector3(0.0, base_y + 0.26 * sc_f, 0.0)
				crest.scale = Vector3.ONE * (sc_f * 1.04)
				crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				orn_root.add_child(crest)
				for side: float in [-1.0, 1.0]:
					var sp := MeshInstance3D.new()
					sp.mesh = sp_m; sp.material_override = accent_mat
					sp.position = Vector3(side * ridge_span, base_y + 0.32 * sc_f, 0.0)
					sp.scale = Vector3.ONE * sc_f
					sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					orn_root.add_child(sp)
			"uesugi":
				# Echigo Sacred White-Silver & Cobalt Bishamonten Twin Ridge Spires + Gold Shrine Crest
				var sp_m := _get_clan_arch_mesh("spire")
				var d_m := _get_clan_arch_mesh("crest_disc")
				var gold_c := _factory.make_comic_material(Color(0.96, 0.80, 0.30), false, Color.WHITE, false, 0.28, 0.85)
				var crest := MeshInstance3D.new()
				crest.mesh = d_m; crest.material_override = gold_c
				crest.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				crest.position = Vector3(0.0, base_y + 0.24 * sc_f, 0.0)
				crest.scale = Vector3.ONE * (sc_f * 0.90)
				crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				orn_root.add_child(crest)
				for side: float in [-1.0, 1.0]:
					var sp := MeshInstance3D.new()
					sp.mesh = sp_m; sp.material_override = trim_mat
					sp.position = Vector3(side * ridge_span, base_y + 0.34 * sc_f, 0.0)
					sp.scale = Vector3.ONE * sc_f
					sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					orn_root.add_child(sp)
			"iga":
				# Hidden Shadow-Village Sleek Obsidian-Violet Crescent Moon Shadow Spires
				var cr_m := _get_clan_arch_mesh("crescent")
				var sp_m := _get_clan_arch_mesh("spire")
				var moon := MeshInstance3D.new()
				moon.mesh = cr_m; moon.material_override = trim_mat
				moon.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				moon.position = Vector3(0.0, base_y + 0.30 * sc_f, 0.0)
				moon.scale = Vector3(1.0, 0.72, 1.0) * sc_f
				moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				orn_root.add_child(moon)
				for side: float in [-1.0, 1.0]:
					var sp := MeshInstance3D.new()
					sp.mesh = sp_m; sp.material_override = accent_mat
					sp.position = Vector3(side * ridge_span, base_y + 0.30 * sc_f, 0.0)
					sp.rotation_degrees = Vector3(0.0, 0.0, -side * 16.0)
					sp.scale = Vector3.ONE * (sc_f * 0.92)
					sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					orn_root.add_child(sp)

	return orn_root


func _sync_animals(snap: Dictionary) -> void:
	var count: int = int(snap.get("animal_count", 0))
	var ids: PackedInt32Array = snap.get("animal_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("animal_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("animal_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("animal_rotations", PackedFloat32Array())
	var hps: PackedFloat32Array = snap.get("animal_hp", PackedFloat32Array())
	var max_hps: PackedFloat32Array = snap.get("animal_max_hp", PackedFloat32Array())
	var anims: PackedInt32Array = snap.get("animal_anims", PackedInt32Array())
	var food_rems: PackedFloat32Array = snap.get("animal_food_remaining", PackedFloat32Array())
	var deads: PackedByteArray = snap.get("animal_dead", PackedByteArray())

	var focus := _get_focus_world_pos()
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var seen: Dictionary = {}
	for i in range(count):
		var aid := ids[i]
		seen[aid] = true
		var pos := positions[i]
		var rot := rots[i]
		var ak_cur: int = kinds[i]
		var anim_id := anims[i] if i < anims.size() else 0
		var food_rem: float = food_rems[i] if i < food_rems.size() else (260.0 if ak_cur == 7 else 0.0)
		var is_dead: bool = (deads[i] != 0) if i < deads.size() else false
		if not _animal_pool.has(aid):
			var arec := {
				"id": aid, "kind": ak_cur, "node": null,
				"prev_sim_pos": pos, "prev_sim_rot": rot,
				"prev_world_pos": pos,
				"target_pos": pos, "target_rot": rot,
				"move_speed": 0.0, "vel_horiz": 0.0,
				"loco_moving": false, "idle_hold_timer": 0.0,
				"lunge_t": 0.0, "last_anim": -1,
				"hp": hps[i], "max_hp": maxf(1.0, max_hps[i]),
				"food_remaining": food_rem, "dead": is_dead,
				"anim": anim_id, "last_clip": "",
				"anim_player": null, "anim_paused": false,
				"skeleton": null,
				"spring_sims": [], "anim_tree": null,
				"springs_active": false, "tree_active": false, "cull_bucket": aid & 3
			}
			_animal_pool[aid] = arec
			var a_fog_ok := reveal_all or _is_world_pos_visible_fog(pos.x, pos.z)
			if a_fog_ok and _dist_xz(pos, focus) <= 150.0:
				_materialize_animal_visual(arec)
		else:
			var rec: Dictionary = _animal_pool[aid]
			var prev_pos: Vector3 = rec["target_pos"]
			rec["prev_sim_pos"] = prev_pos
			rec["prev_sim_rot"] = float(rec["target_rot"])
			rec["target_pos"] = pos
			rec["target_rot"] = rot
			var horiz_d := Vector2(pos.x - prev_pos.x, pos.z - prev_pos.z).length()
			var inst_spd := horiz_d / maxf(0.025, _sim_tick_dt)
			rec["move_speed"] = 0.0 if is_dead else lerpf(float(rec.get("move_speed", 0.0)), inst_spd, 0.55)
			rec["hp"] = hps[i]
			rec["max_hp"] = maxf(1.0, max_hps[i])
			rec["food_remaining"] = food_rem
			rec["dead"] = is_dead
			rec["anim"] = anim_id

		var live_rec: Dictionary = _animal_pool[aid]
		var aap: AnimationPlayer = live_rec.get("anim_player", null)
		if aap != null and not bool(live_rec.get("anim_paused", false)):
			var akind: int = int(live_rec.get("kind", 7))
			if is_dead and akind != -1:
				if aap.has_animation("Death"):
					var danim := aap.get_animation("Death")
					if danim != null:
						danim.loop_mode = Animation.LOOP_NONE
					if str(live_rec.get("last_clip", "")) != "Death":
						live_rec["last_clip"] = "Death"
						live_rec["last_anim"] = 23
						live_rec["loco_moving"] = false
						aap.speed_scale = 1.0
						aap.play("Death", 0.10)
			else:
				var mspd: float = maxf(float(live_rec.get("vel_horiz", 0.0)), float(live_rec.get("move_speed", 0.0)))
				var loco_mov: bool = bool(live_rec.get("loco_moving", mspd > 0.45))
				var clip := _resolve_anim_clip(aap, anim_id, mspd, loco_mov)
				if not clip.is_empty():
					var prev_anim_id := int(live_rec.get("last_anim", -1))
					var a_oneshot := ONESHOT_ANIM_CLIPS.has(clip)
					if clip != str(live_rec.get("last_clip", "")) or (not a_oneshot and not aap.is_playing()):
						live_rec["last_clip"] = clip
						live_rec["last_anim"] = anim_id
						aap.play(clip, 0.14 if clip == "Attack" else 0.18)
						if clip == "Attack" and prev_anim_id != anim_id:
							live_rec["lunge_t"] = 1.0
					if clip == "Walk" or clip == "Run" or clip == "Attack" or clip == "Attack2":
						aap.speed_scale = _compute_animal_speed_scale(aap, clip, mspd, akind)
					elif clip == "Idle":
						aap.speed_scale = 0.94 + fmod(float(aid) * 0.051, 0.14)
					else:
						aap.speed_scale = 1.0

	for aid in _animal_pool.keys():
		if not seen.has(aid):
			var dead_a: Dictionary = _animal_pool[aid]
			var n: Node3D = dead_a["node"]
			if n != null and is_instance_valid(n):
				if n.visible and vfx_manager != null:
					vfx_manager.spawn_death_ink_puff(n.position, int(dead_a.get("kind", 7)) >= 9)
				n.queue_free()
			_animal_pool.erase(aid)


func _materialize_animal_visual(rec: Dictionary) -> void:
	if rec["node"] != null:
		return
	var aid: int = int(rec["id"])
	var kind: int = int(rec["kind"])
	var pos: Vector3 = rec["target_pos"]
	var rot: float = float(rec["target_rot"])
	var node := _factory.instantiate_animal(kind)
	node.name = "Animal_%d" % aid
	node.position = pos
	node.rotation.y = rot
	node.set_meta("entity_type", "animal")
	node.set_meta("entity_id", aid)
	_convert_moving_pick_collider(node, "animal", aid)
	var is_mythic: bool = kind >= 9
	var sp_sims: Array = []
	var atree: AnimationTree = null
	var aap: AnimationPlayer = null
	var skel: Skeleton3D = null
	var astack: Array[Node] = [node]
	while not astack.is_empty():
		var c: Node = astack.pop_back()
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			_apply_unit_lod_ranges(mi, is_mythic)
			# Upgrade Amaterasu Wolf solar flame meshes to live animated spirit_fire shader!
			if kind == 9 and _spirit_fire_shader != null and "solarflames" in mi.name.to_lower():
				var sf := ShaderMaterial.new()
				sf.shader = _spirit_fire_shader
				sf.set_shader_parameter("core_color", Color(1.0, 0.98, 0.85))
				sf.set_shader_parameter("mid_color", Color(1.0, 0.68, 0.16))
				sf.set_shader_parameter("outer_color", Color(0.95, 0.22, 0.05))
				sf.set_shader_parameter("emission_strength", 3.2)
				sf.set_shader_parameter("flame_speed", 3.8)
				sf.set_shader_parameter("wobble_amp", 0.032)
				mi.material_override = sf
		elif c is SpringBoneSimulator3D:
			(c as SpringBoneSimulator3D).active = false
			sp_sims.append(c)
		elif c is AnimationPlayer and aap == null:
			aap = c as AnimationPlayer
		elif c is AnimationTree and atree == null:
			atree = c as AnimationTree
			atree.active = false
		elif c is Skeleton3D and skel == null:
			skel = c as Skeleton3D
		for ch in c.get_children():
			astack.append(ch)
	_entities_root.add_child(node)

	# Attach living burning Onibi / Solar / Oni elemental VFX directly to mythic yokai rigs!
	if kind == 12: # Evil Yako / Nogitsune — cursed crimson-violet Onibi flames along spectral tails!
		var attached_any := false
		if skel != null:
			var flame_bones := ["Tail0_C", "Tail2_C", "Tail4_C", "Tail6_C", "Head", "Orb0", "Orb1", "Orb2", "Orb3", "Orb4"]
			var f_idx := 0
			for bname in flame_bones:
				var bidx := skel.find_bone(bname)
				if bidx >= 0:
					var ba := BoneAttachment3D.new()
					ba.name = "FoxfireAttach_%d" % f_idx
					ba.bone_name = bname
					skel.add_child(ba)
					var orb_gp := _make_living_flame_emitter(
						_foxfire_particle_mesh, 16, 0.90, 0.12, 0.58, 1.25,
						Color(1.0, 0.28, 0.46, 0.95), Color(0.56, 0.08, 0.82, 0.0), 0.50, 1.15
					)
					ba.add_child(orb_gp)
					if f_idx == 2:
						var klight := OmniLight3D.new()
						klight.light_color = Color(0.95, 0.22, 0.48)
						klight.omni_range = 8.5
						klight.omni_attenuation = 1.4
						klight.shadow_enabled = false
						ba.add_child(klight)
						_living_lights.append({ "light": klight, "base": 2.4, "amp": 0.65, "speed": 6.4, "phase": float(aid) })
					f_idx += 1
					attached_any = true
		if not attached_any:
			var fb_gp := _make_living_flame_emitter(
				_foxfire_particle_mesh, 34, 1.0, 0.85, 0.65, 1.35,
				Color(1.0, 0.28, 0.46, 0.95), Color(0.56, 0.08, 0.82, 0.0), 0.55, 1.25
			)
			fb_gp.position = Vector3(0.0, 1.35, -0.35)
			node.add_child(fb_gp)
	elif kind == 9: # Amaterasu Wolf — living golden solar flame sparks + warm sun aura light!
		var w_gp := _make_living_flame_emitter(
			_solar_particle_mesh, 26, 1.25, 0.65, 0.65, 1.35,
			Color(1.0, 0.96, 0.72, 0.95), Color(1.0, 0.42, 0.06, 0.0), 0.50, 1.15
		)
		w_gp.position = Vector3(0.0, 1.05, 0.0)
		node.add_child(w_gp)
		var wlight := OmniLight3D.new()
		wlight.position = Vector3(0.0, 1.25, 0.0)
		wlight.light_color = Color(1.0, 0.78, 0.34)
		wlight.omni_range = 7.5
		wlight.omni_attenuation = 1.4
		wlight.shadow_enabled = false
		node.add_child(wlight)
		_living_lights.append({ "light": wlight, "base": 2.0, "amp": 0.48, "speed": 5.2, "phase": float(aid) * 1.3 })
	elif kind == 10: # Yokai Oni — rising crimson forge embers
		var o_gp := _make_living_flame_emitter(
			_ember_particle_mesh, 22, 1.35, 0.70, 0.65, 1.35,
			Color(1.0, 0.62, 0.22, 0.92), Color(0.88, 0.14, 0.04, 0.0), 0.52, 1.15
		)
		o_gp.position = Vector3(0.0, 1.35, 0.0)
		node.add_child(o_gp)
	elif kind == 11: # Yokai Tengu — swirling sky-spirit wisps
		var t_gp := _make_living_flame_emitter(
			_foxfire_particle_mesh, 16, 1.3, 0.75, 0.55, 1.15,
			Color(0.85, 0.96, 1.0, 0.75), Color(0.42, 0.78, 0.95, 0.0), 0.42, 0.92
		)
		t_gp.position = Vector3(0.0, 1.4, 0.0)
		node.add_child(t_gp)

	# Configure looping animations & play immediately with individual phase offset so every creature breathes!
	if aap != null:
		_configure_anim_loops(aap)
		if bool(rec.get("dead", false)) and kind == 7 and aap.has_animation("Death"):
			aap.play("Death")
			var d_res := aap.get_animation("Death")
			if d_res != null:
				aap.seek(d_res.length, true)
			aap.speed_scale = 1.0
			rec["last_clip"] = "Death"
			rec["last_anim"] = 23
		else:
			var init_clip := _resolve_anim_clip(aap, int(rec.get("anim", 0)), 0.0)
			if not init_clip.is_empty():
				aap.play(init_clip)
				var anim_res := aap.get_animation(init_clip)
				if anim_res != null and anim_res.length > 0.12:
					aap.seek(fmod(float(aid) * 0.37, anim_res.length), true)
				aap.speed_scale = 0.92 + fmod(float(aid) * 0.051, 0.16)
				rec["last_clip"] = init_clip

	rec["node"] = node
	rec["spring_sims"] = sp_sims
	rec["anim_tree"] = atree
	rec["anim_player"] = aap
	rec["skeleton"] = skel


func _default_resource_max_amount(kind: int) -> float:
	match kind:
		0, 1, 2, 3: return 125.0
		4: return 1100.0
		5: return 650.0
		6: return 140.0
		_: return 100.0


func _build_resource_xform(pos: Vector3, rot: float, sc: float, fall: float, pop_mult: float) -> Transform3D:
	var b := Basis(Vector3.UP, rot)
	if fall > 0.001:
		b = b.rotated(Vector3.RIGHT, clampf(fall, 0.0, 1.0) * 1.45)
	b = b.scaled(Vector3.ONE * (maxf(0.4, sc) * pop_mult))
	return Transform3D(b, pos)


func refresh_resource_hover_pop() -> void:
	# Instant O(1) MultiMesh scale pop (1.055x) on exact hovered / selected tree, mine, or berry bush!
	var want_ids: Array[int] = []
	if hovered_entity_type == "resource" and hovered_entity_id >= 0:
		want_ids.append(hovered_entity_id)
	if selected_entity_type == "resource" and selected_entity_id >= 0 and not want_ids.has(selected_entity_id):
		want_ids.append(selected_entity_id)

	# Restore previously popped instances
	for old_id in _last_popped_res_ids:
		if want_ids.has(old_id):
			continue
		if _resource_records.has(old_id):
			_write_resource_instance_transform(_resource_records[old_id] as Dictionary, 1.0)

	# Apply subtle 1.055x tactile pop to currently hovered/selected resource instances
	for new_id in want_ids:
		if _resource_records.has(new_id):
			_write_resource_instance_transform(_resource_records[new_id] as Dictionary, 1.055)

	_last_popped_res_ids = want_ids


func _write_resource_instance_transform(rrec: Dictionary, pop_mult: float) -> void:
	var k: int = int(rrec.get("kind", -1))
	var inst_idx: int = int(rrec.get("mm_inst_idx", -1))
	if inst_idx < 0 or not _res_multimeshes.has(k):
		return
	var xform := _build_resource_xform(
		rrec["pos"] as Vector3,
		float(rrec["rot"]),
		float(rrec["scale"]),
		float(rrec.get("fall", 0.0)),
		pop_mult
	)
	var entry: Variant = _res_multimeshes[k]
	if entry is Array:
		var cidx: int = int(rrec.get("mm_chunk_idx", -1))
		var chunks: Array = entry as Array
		if cidx >= 0 and cidx < chunks.size():
			var pair: Array = chunks[cidx]
			var mm_c: MultiMesh = (pair[0] as MultiMeshInstance3D).multimesh
			var mm_f: MultiMesh = (pair[1] as MultiMeshInstance3D).multimesh
			if inst_idx < mm_c.visible_instance_count:
				mm_c.set_instance_transform(inst_idx, xform)
				mm_f.set_instance_transform(inst_idx, xform)
	else:
		var mm: MultiMesh = (entry as MultiMeshInstance3D).multimesh
		if inst_idx < mm.visible_instance_count:
			mm.set_instance_transform(inst_idx, xform)


func _sync_resources(snap: Dictionary) -> void:
	var count: int = int(snap.get("resource_count", 0))
	var ids: PackedInt32Array = snap.get("res_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("res_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("res_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("res_rotations", PackedFloat32Array())
	var scales: PackedFloat32Array = snap.get("res_scales", PackedFloat32Array())
	var amounts: PackedFloat32Array = snap.get("res_amounts", PackedFloat32Array())
	var falls: PackedFloat32Array = snap.get("res_fall", PackedFloat32Array())

	var half := world_size * 0.5
	var inv_w := 1.0 / maxf(1.0, world_size)
	if _cached_gs == null:
		_cached_gs = get_node_or_null("/root/GameSettings")
	var gs := _cached_gs
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var fog_ver: int = _last_fog_version
	var hov_res_id := hovered_entity_id if hovered_entity_type == "resource" else -1
	var sel_res_id := selected_entity_id if selected_entity_type == "resource" else -1

	var any_fall := false
	for fi in range(falls.size()):
		if falls[fi] > 0.001:
			any_fall = true
			break

	# Fast dirty-diff skip: when zero trees fell/disappeared and fog/hover/selection are unchanged,
	# skip 1,340 Dictionary allocations + 5,360 MultiMesh writes (saves ~5.5ms EVERY 20Hz tick)!
	if (
		count == _last_res_count
		and fog_ver == _last_res_fog_ver
		and reveal_all == _last_res_reveal
		and hov_res_id == _last_res_hov_id
		and sel_res_id == _last_res_sel_id
		and not any_fall
		and not _last_res_had_fall
		and not _resource_records.is_empty()
	):
		if sel_res_id >= 0 and _res_id_to_idx.has(sel_res_id) and _resource_records.has(sel_res_id):
			var s_idx: int = int(_res_id_to_idx[sel_res_id])
			if s_idx < amounts.size():
				(_resource_records[sel_res_id] as Dictionary)["amount"] = amounts[s_idx]
		if hov_res_id >= 0 and hov_res_id != sel_res_id and _res_id_to_idx.has(hov_res_id) and _resource_records.has(hov_res_id):
			var h_idx: int = int(_res_id_to_idx[hov_res_id])
			if h_idx < amounts.size():
				(_resource_records[hov_res_id] as Dictionary)["amount"] = amounts[h_idx]
		return

	_last_res_count = count
	_last_res_fog_ver = fog_ver
	_last_res_reveal = reveal_all
	_last_res_hov_id = hov_res_id
	_last_res_sel_id = sel_res_id
	_last_res_had_fall = any_fall
	_res_id_to_idx.clear()

	var cursors: Dictionary = {}
	for k in _res_multimeshes.keys():
		var entry: Variant = _res_multimeshes[k]
		if entry is Array:
			var arr := PackedInt32Array()
			arr.resize((entry as Array).size())
			arr.fill(0)
			cursors[k] = arr
		else:
			cursors[k] = 0

	var new_records: Dictionary = {}
	var new_popped: Array[int] = []

	for i in range(count):
		var rid := ids[i] if i < ids.size() else i
		_res_id_to_idx[rid] = i
		var k := kinds[i]
		if not _res_multimeshes.has(k):
			continue
		var pos := positions[i]
		var rot := rots[i]
		var sc := maxf(0.4, scales[i])
		var amt := amounts[i] if i < amounts.size() else _default_resource_max_amount(k)
		var fall := falls[i] if i < falls.size() else 0.0
		var prev_max: float = float(_res_max_amounts.get(rid, 0.0))
		var max_amt: float = maxf(prev_max, maxf(amt, _default_resource_max_amount(k)))
		_res_max_amounts[rid] = max_amt

		var explored := reveal_all or _is_world_pos_explored_fog(pos.x, pos.z)
		var mm_chunk_idx := -1
		var mm_inst_idx := -1

		# Never let unexplored trees, mines, or berry bushes float over unexplored FoW parchment!
		if explored:
			var is_highlighted := (rid == hov_res_id) or (rid == sel_res_id)
			var pop_mult := 1.055 if is_highlighted else 1.0
			if is_highlighted:
				new_popped.append(rid)
			var xform := _build_resource_xform(pos, rot, sc, fall, pop_mult)
			var cap: int = int(_res_cap[k])

			var entry: Variant = _res_multimeshes[k]
			if entry is Array:
				var cx := clampi(int((pos.x + half) * inv_w * float(RES_CHUNKS)), 0, RES_CHUNKS - 1)
				var cz := clampi(int((pos.z + half) * inv_w * float(RES_CHUNKS)), 0, RES_CHUNKS - 1)
				var cidx := cz * RES_CHUNKS + cx
				var carr: PackedInt32Array = cursors[k]
				var idx := carr[cidx]
				if idx < cap:
					var pair: Array = (entry as Array)[cidx]
					var mm_c: MultiMesh = (pair[0] as MultiMeshInstance3D).multimesh
					var mm_f: MultiMesh = (pair[1] as MultiMeshInstance3D).multimesh
					mm_c.set_instance_transform(idx, xform)
					mm_f.set_instance_transform(idx, xform)
					var sh_col := Color(0.0, 0.0, 0.0, 0.0)
					if _tree_shakes.has(rid):
						var sh: Dictionary = _tree_shakes[rid] as Dictionary
						sh_col = Color(float(sh["amp"]), float(sh["lx"]), float(sh["lz"]), float(sh["phase"]))
					mm_c.set_instance_custom_data(idx, sh_col)
					mm_f.set_instance_custom_data(idx, sh_col)
					carr[cidx] = idx + 1
					cursors[k] = carr
					mm_chunk_idx = cidx
					mm_inst_idx = idx
			else:
				var idx: int = int(cursors[k])
				if idx < cap:
					(entry as MultiMeshInstance3D).multimesh.set_instance_transform(idx, xform)
					cursors[k] = idx + 1
					mm_inst_idx = idx

		new_records[rid] = {
			"id": rid,
			"kind": k,
			"pos": pos,
			"rot": rot,
			"scale": sc,
			"amount": amt,
			"max_amount": max_amt,
			"fall": fall,
			"explored": explored,
			"mm_chunk_idx": mm_chunk_idx,
			"mm_inst_idx": mm_inst_idx,
		}

	_resource_records = new_records
	_last_popped_res_ids = new_popped

	for k in _res_multimeshes.keys():
		var entry: Variant = _res_multimeshes[k]
		if entry is Array:
			var carr: PackedInt32Array = cursors[k]
			var chunks: Array = entry as Array
			for cidx in range(chunks.size()):
				var cnt := carr[cidx]
				var pair: Array = chunks[cidx]
				(pair[0] as MultiMeshInstance3D).multimesh.visible_instance_count = cnt
				(pair[1] as MultiMeshInstance3D).multimesh.visible_instance_count = cnt
		else:
			(entry as MultiMeshInstance3D).multimesh.visible_instance_count = int(cursors[k])


func _sync_projectiles(snap: Dictionary) -> void:
	if _proj_mm == null:
		return
	var count: int = int(snap.get("proj_count", 0))
	var ids: PackedInt32Array = snap.get("proj_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("proj_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("proj_positions", PackedVector3Array())
	var targets: PackedVector3Array = snap.get("proj_targets", PackedVector3Array())
	var flamings: PackedByteArray = snap.get("proj_flaming", PackedByteArray())

	var seen_p: Dictionary = {}
	for i in range(count):
		var pid: int = ids[i] if i < ids.size() else i
		seen_p[pid] = true
		var pos := positions[i]
		var dst := targets[i]
		var kind := kinds[i]
		var is_flaming := (i < flamings.size() and flamings[i] != 0)
		if _proj_interp_cache.has(pid):
			var prec: Dictionary = _proj_interp_cache[pid]
			prec["prev_pos"] = prec["cur_pos"]
			prec["cur_pos"] = pos
			prec["dst"] = dst
			prec["kind"] = kind
			prec["flaming"] = is_flaming
		else:
			_proj_interp_cache[pid] = {
				"prev_pos": pos,
				"cur_pos": pos,
				"cur_vel": (dst - pos).normalized(),
				"dst": dst,
				"kind": kind,
				"flaming": is_flaming,
			}
	for pid in _proj_interp_cache.keys():
		if not seen_p.has(pid):
			_proj_interp_cache.erase(pid)
	_interpolate_projectiles(1.0)


func _interpolate_projectiles(interp_t: float) -> void:
	if _proj_mm == null:
		return
	var arrow_mm := _proj_mm.multimesh
	var orb_mm := _proj_orb_mm.multimesh if _proj_orb_mm != null else null
	var a_idx := 0
	var o_idx := 0
	var a_cap := arrow_mm.instance_count
	var o_cap := orb_mm.instance_count if orb_mm != null else 0

	var seen_comets: Dictionary = {}
	var seen_bombs: Dictionary = {}
	var seen_cannonballs: Dictionary = {}
	var seen_solar_orbs: Dictionary = {}
	var seen_spirit_talismans: Dictionary = {}
	var seen_flame_arrows: Dictionary = {}
	for pid_v in _proj_interp_cache.keys():
		var prec: Dictionary = _proj_interp_cache[pid_v]
		var p0: Vector3 = prec["prev_pos"]
		var p1: Vector3 = prec["cur_pos"]
		var pos: Vector3 = p0.lerp(p1, interp_t)
		var vel: Vector3 = p1 - p0
		var dir: Vector3 = vel if vel.length_squared() > 0.0004 else ((prec["dst"] as Vector3) - pos)
		var kind: int = int(prec["kind"])
		var is_flaming: bool = bool(prec["flaming"])

		# Roaring 3D Blazing Dragonfire Comet for Shiro's Kansai Fireball (kind == 13)!
		if kind == 13:
			var pid: int = int(pid_v)
			seen_comets[pid] = true
			_update_dragonfire_comet(pid, pos, dir)
			continue

		# Lord Shen Dragon Cannon Explosive Black-Iron Shell (kind == 3)!
		if kind == 3:
			var cpid: int = int(pid_v)
			seen_cannonballs[cpid] = true
			_update_cannonball_comet(cpid, pos, dir)
			continue

		# Takeda Akazonae Horoku-hiya Incendiary Firebomb (kind == 16)!
		if kind == 16:
			var bpid: int = int(pid_v)
			seen_bombs[bpid] = true
			_update_firebomb_comet(bpid, pos, dir)
			continue

		# Radiant Amaterasu Solar Orb Comet for Hero Dzumamoto (kind == 12)!
		if kind == 12:
			var spid: int = int(pid_v)
			seen_solar_orbs[spid] = true
			_update_solar_orb_comet(spid, pos, dir)
			continue

		# Uesugi Yamabushi 3D Onmyoji Spirit Talisman Vortex + fluttering Ofuda (kind == 5)!
		if kind == 5:
			var ypid: int = int(pid_v)
			seen_spirit_talismans[ypid] = true
			_update_spirit_talisman_comet(ypid, pos, dir)
			continue

		var is_orb: bool = kind in [3, 9, 10, 14] # Boulder/Cannonball, Foxfire, Magma
		if is_orb and orb_mm != null:
			if o_idx >= o_cap:
				continue
			var osc := Vector3.ONE
			var ocol := Color(0.24, 0.22, 0.22)
			match kind:
				3: osc = Vector3(1.15, 1.15, 1.15); ocol = Color(0.22, 0.20, 0.20)  # Cast-Iron Cannonball / Boulder
				9, 10: osc = Vector3(1.0, 1.0, 1.0); ocol = Color(0.42, 0.92, 1.0)   # Foxfire
				14: osc = Vector3(1.5, 1.5, 1.5); ocol = Color(0.95, 0.26, 0.06)     # OniMagmaRock
			orb_mm.set_instance_transform(o_idx, Transform3D(Basis.IDENTITY.scaled(osc), pos))
			orb_mm.set_instance_color(o_idx, ocol)
			o_idx += 1
		else:
			if a_idx >= a_cap:
				continue
			var basis := Basis.IDENTITY
			if dir.length_squared() > 0.0001:
				var nd := dir.normalized()
				var up_v := Vector3.UP if absf(nd.y) < 0.96 else Vector3.RIGHT
				basis = Basis.looking_at(nd, up_v)
			var sc := Vector3(1.25, 1.25, 1.25)
			var col := Color(1.0, 0.56, 0.16) if is_flaming else Color(0.96, 0.88, 0.68)
			if kind == 4: # MusketBall
				sc = Vector3(0.85, 0.85, 0.55)
				col = Color(1.0, 0.84, 0.38)
			elif kind == 2: # Shuriken
				sc = Vector3(1.35, 0.65, 0.55)
				col = Color(0.82, 0.88, 0.96)
			elif kind == 15: # HuntingSpear
				sc = Vector3(1.55, 1.55, 2.25)
				col = Color(0.84, 0.66, 0.38)
			arrow_mm.set_instance_transform(a_idx, Transform3D(basis.scaled(sc), pos))
			arrow_mm.set_instance_color(a_idx, col)
			a_idx += 1
			# Clan Oda Flaming Arrow VFX (HDR flickering flame cone + live ember trail!)
			if kind == 1 and is_flaming:
				var fpid: int = int(pid_v)
				seen_flame_arrows[fpid] = true
				_update_flaming_arrow_fx(fpid, pos, dir)

	for cid in _dragonfire_comets.keys():
		if not seen_comets.has(cid):
			var c_rec: Dictionary = _dragonfire_comets[cid]
			var cr: Node3D = c_rec.get("root", null) as Node3D
			if cr != null and is_instance_valid(cr):
				cr.queue_free()
			_dragonfire_comets.erase(cid)

	for bid in _firebomb_comets.keys():
		if not seen_bombs.has(bid):
			var b_rec: Dictionary = _firebomb_comets[bid]
			var br: Node3D = b_rec.get("root", null) as Node3D
			if br != null and is_instance_valid(br):
				br.queue_free()
			_firebomb_comets.erase(bid)

	for cbid in _cannonball_comets.keys():
		if not seen_cannonballs.has(cbid):
			var cb_rec: Dictionary = _cannonball_comets[cbid]
			var cbr: Node3D = cb_rec.get("root", null) as Node3D
			if cbr != null and is_instance_valid(cbr):
				cbr.queue_free()
			_cannonball_comets.erase(cbid)

	for sid in _solar_orb_comets.keys():
		if not seen_solar_orbs.has(sid):
			var s_rec: Dictionary = _solar_orb_comets[sid]
			var impact_pos: Vector3 = s_rec.get("pos", Vector3.ZERO) as Vector3
			_spawn_solar_orb_impact(impact_pos)
			var sr: Node3D = s_rec.get("root", null) as Node3D
			if sr != null and is_instance_valid(sr):
				sr.queue_free()
			_solar_orb_comets.erase(sid)

	for yid in _spirit_talisman_comets.keys():
		if not seen_spirit_talismans.has(yid):
			var y_rec: Dictionary = _spirit_talisman_comets[yid]
			var yr: Node3D = y_rec.get("root", null) as Node3D
			if yr != null and is_instance_valid(yr):
				yr.queue_free()
			_spirit_talisman_comets.erase(yid)

	for fid in _flaming_arrow_fx.keys():
		if not seen_flame_arrows.has(fid):
			var f_rec: Dictionary = _flaming_arrow_fx[fid]
			var fr: Node3D = f_rec.get("root", null) as Node3D
			if fr != null and is_instance_valid(fr):
				fr.queue_free()
			_flaming_arrow_fx.erase(fid)

	arrow_mm.visible_instance_count = a_idx
	if orb_mm != null:
		orb_mm.visible_instance_count = o_idx


func _update_spirit_talisman_comet(pid: int, pos: Vector3, dir: Vector3) -> void:
	var rec: Dictionary
	if not _spirit_talisman_comets.has(pid):
		var root := Node3D.new()
		root.name = "YamabushiSpiritVortex_%d" % pid
		_entities_root.add_child(root)
		if vfx_manager != null and vfx_manager.has_method("spawn_yamabushi_talisman_cast"):
			var yaw_c := atan2(dir.x, dir.z) if dir.length_squared() > 0.0001 else 0.0
			vfx_manager.call("spawn_yamabushi_talisman_cast", pos, yaw_c)

		# Glowing golden-jade spirit core
		var cm := SphereMesh.new()
		cm.radius = 0.22; cm.height = 0.44; cm.radial_segments = 12; cm.rings = 6
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.albedo_color = Color(1.0, 0.96, 0.72)
		cmat.emission_enabled = true
		cmat.emission = Color(1.0, 0.86, 0.32)
		cmat.emission_energy_multiplier = 5.2
		var core := MeshInstance3D.new()
		core.mesh = cm
		core.material_override = cmat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(core)

		# Twin counter-rotating jade-gold seal rings
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmat.albedo_color = Color(0.38, 0.96, 0.80, 0.85)
		rmat.emission_enabled = true
		rmat.emission = Color(0.30, 0.94, 0.76)
		rmat.emission_energy_multiplier = 3.8

		var tma := TorusMesh.new()
		tma.inner_radius = 0.36; tma.outer_radius = 0.44; tma.rings = 14; tma.ring_segments = 6
		var ring_a := MeshInstance3D.new()
		ring_a.mesh = tma
		ring_a.material_override = rmat
		ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring_a)

		var tmb := TorusMesh.new()
		tmb.inner_radius = 0.48; tmb.outer_radius = 0.56; tmb.rings = 14; tmb.ring_segments = 6
		var ring_b := MeshInstance3D.new()
		ring_b.mesh = tmb
		ring_b.material_override = rmat
		ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring_b)

		# 3 orbiting vertical Ofuda paper talisman quads
		var t_pivot := Node3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.18, 0.38)
		var qmat := StandardMaterial3D.new()
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		qmat.albedo_color = Color(1.0, 0.96, 0.84)
		qmat.emission_enabled = true
		qmat.emission = Color(1.0, 0.82, 0.30)
		qmat.emission_energy_multiplier = 2.6
		for ti in range(3):
			var ang := float(ti) * TAU / 3.0
			var ofuda := MeshInstance3D.new()
			ofuda.mesh = qm
			ofuda.material_override = qmat
			ofuda.position = Vector3(cos(ang) * 0.46, 0.0, sin(ang) * 0.46)
			ofuda.rotation = Vector3(0.25, -ang, 0.18)
			ofuda.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			t_pivot.add_child(ofuda)
		root.add_child(t_pivot)

		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.88, 0.42)
		lt.light_energy = 3.6
		lt.omni_range = 8.5
		lt.shadow_enabled = false
		root.add_child(lt)

		rec = { "root": root, "ring_a": ring_a, "ring_b": ring_b, "talismans": t_pivot, "pos": pos }
		_spirit_talisman_comets[pid] = rec
	else:
		rec = _spirit_talisman_comets[pid]

	var root_n: Node3D = rec["root"] as Node3D
	if not is_instance_valid(root_n):
		return
	root_n.position = pos
	rec["pos"] = pos
	if dir.length_squared() > 0.0004:
		var nd := dir.normalized()
		var up_v := Vector3.UP if absf(nd.y) < 0.94 else Vector3.RIGHT
		root_n.basis = Basis.looking_at(nd, up_v)
	var ph := _sim_time * 10.5 + float(pid) * 1.7
	var ra: Node3D = rec["ring_a"] as Node3D
	if is_instance_valid(ra):
		ra.rotation = Vector3(0.55 + ph * 0.65, ph * 0.9, 0.35)
	var rb: Node3D = rec["ring_b"] as Node3D
	if is_instance_valid(rb):
		rb.rotation = Vector3(-0.72 - ph * 0.55, -ph * 0.8, -0.42)
	var tp: Node3D = rec["talismans"] as Node3D
	if is_instance_valid(tp):
		tp.rotation = Vector3(ph * 0.4, ph * 1.6, 0.0)


func _update_solar_orb_comet(pid: int, pos: Vector3, dir: Vector3) -> void:
	var rec: Dictionary
	if not _solar_orb_comets.has(pid):
		var root := Node3D.new()
		root.name = "SolarOrbComet_%d" % pid
		_entities_root.add_child(root)

		var sm := get_node_or_null("/root/SoundManager")
		if sm != null and sm.has_method("play"):
			sm.play("solar_orb_cast", -6.0, 0.10, 90)

		# 1. Incandescent white-gold solar core
		var core_m := SphereMesh.new()
		core_m.radius = 0.34; core_m.height = 0.68; core_m.radial_segments = 14; core_m.rings = 8
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(1.0, 0.99, 0.90)
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.96, 0.72)
		core_mat.emission_energy_multiplier = 7.0
		var core := MeshInstance3D.new()
		core.mesh = core_m
		core.material_override = core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(core)

		# 2. Pulsing additive golden corona halo
		var cor_m := SphereMesh.new()
		cor_m.radius = 0.68; cor_m.height = 1.36; cor_m.radial_segments = 14; cor_m.rings = 8
		var cor_mat := StandardMaterial3D.new()
		cor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cor_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		cor_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		cor_mat.albedo_color = Color(1.0, 0.80, 0.22, 0.56)
		cor_mat.emission_enabled = true
		cor_mat.emission = Color(1.0, 0.74, 0.14)
		cor_mat.emission_energy_multiplier = 4.2
		var corona := MeshInstance3D.new()
		corona.mesh = cor_m
		corona.material_override = cor_mat
		corona.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(corona)

		# 3. Twin counter-rotating golden Amaterasu mandala TorusMesh rings
		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		ring_mat.albedo_color = Color(1.0, 0.88, 0.34, 0.88)
		ring_mat.emission_enabled = true
		ring_mat.emission = Color(1.0, 0.82, 0.24)
		ring_mat.emission_energy_multiplier = 4.8

		var tm_a := TorusMesh.new()
		tm_a.inner_radius = 0.50; tm_a.outer_radius = 0.60; tm_a.rings = 16; tm_a.ring_segments = 8
		var ring_a := MeshInstance3D.new()
		ring_a.mesh = tm_a
		ring_a.material_override = ring_mat
		ring_a.rotation_degrees = Vector3(32.0, 0.0, 24.0)
		ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring_a)

		var tm_b := TorusMesh.new()
		tm_b.inner_radius = 0.66; tm_b.outer_radius = 0.74; tm_b.rings = 16; tm_b.ring_segments = 8
		var ring_b := MeshInstance3D.new()
		ring_b.mesh = tm_b
		ring_b.material_override = ring_mat
		ring_b.rotation_degrees = Vector3(-48.0, 18.0, -34.0)
		ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring_b)

		# 4. 4 orbiting golden star motes
		var motes_pivot := Node3D.new()
		var mote_m := SphereMesh.new()
		mote_m.radius = 0.095; mote_m.height = 0.19; mote_m.radial_segments = 8; mote_m.rings = 4
		for mi in range(4):
			var ang := float(mi) * (TAU * 0.25)
			var mote := MeshInstance3D.new()
			mote.mesh = mote_m
			mote.material_override = core_mat
			mote.position = Vector3(cos(ang) * 0.64, sin(ang * 2.0) * 0.18, sin(ang) * 0.64)
			mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			motes_pivot.add_child(mote)
		root.add_child(motes_pivot)

		# 5. Elongated luminous golden ribbon tail streaming behind (+Z in looking_at basis)
		var tail_m := CylinderMesh.new()
		tail_m.top_radius = 0.03; tail_m.bottom_radius = 0.48; tail_m.height = 2.85; tail_m.radial_segments = 10
		var tail_mat := StandardMaterial3D.new()
		tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		tail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		tail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		tail_mat.albedo_color = Color(1.0, 0.86, 0.30, 0.64)
		tail_mat.emission_enabled = true
		tail_mat.emission = Color(1.0, 0.76, 0.18)
		tail_mat.emission_energy_multiplier = 4.0
		var tail := MeshInstance3D.new()
		tail.mesh = tail_m
		tail.material_override = tail_mat
		tail.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		tail.position = Vector3(0.0, 0.0, 1.48)
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tail)

		# 6. Golden star & sakura petal trail GPUParticles3D
		var gp := GPUParticles3D.new()
		gp.amount = 34
		gp.lifetime = 0.46
		gp.local_coords = false
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.42
		pm.direction = Vector3(0.0, 1.0, 0.0)
		pm.spread = 95.0
		pm.gravity = Vector3(0.0, 1.1, 0.0)
		pm.initial_velocity_min = 0.6
		pm.initial_velocity_max = 2.1
		pm.scale_min = 0.75
		pm.scale_max = 1.65
		var gr := Gradient.new()
		gr.set_offset(0, 0.0); gr.set_color(0, Color(1.0, 0.99, 0.82, 0.98))
		gr.add_point(0.45, Color(1.0, 0.80, 0.24, 0.86))
		gr.set_offset(gr.get_point_count() - 1, 1.0); gr.set_color(gr.get_point_count() - 1, Color(1.0, 0.62, 0.32, 0.0))
		var gt := GradientTexture1D.new(); gt.gradient = gr
		pm.color_ramp = gt
		gp.process_material = pm
		gp.draw_pass_1 = _solar_particle_mesh if _solar_particle_mesh != null else _ember_particle_mesh
		root.add_child(gp)

		# 7. Shadowless warm golden OmniLight3D
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.86, 0.38)
		lt.light_energy = 5.4
		lt.omni_range = 13.0
		lt.omni_attenuation = 1.4
		lt.shadow_enabled = false
		root.add_child(lt)

		rec = {
			"root": root,
			"corona": corona,
			"ring_a": ring_a,
			"ring_b": ring_b,
			"motes": motes_pivot,
			"light": lt,
			"pos": pos,
		}
		_solar_orb_comets[pid] = rec
	else:
		rec = _solar_orb_comets[pid]

	var root_n: Node3D = rec["root"] as Node3D
	if not is_instance_valid(root_n):
		return
	root_n.position = pos
	rec["pos"] = pos
	if dir.length_squared() > 0.0004:
		var nd := dir.normalized()
		var up_v := Vector3.UP if absf(nd.y) < 0.94 else Vector3.RIGHT
		root_n.basis = Basis.looking_at(nd, up_v)
	var ph := _sim_time * 9.0 + float(pid) * 1.3
	var cor_n: Node3D = rec["corona"] as Node3D
	if is_instance_valid(cor_n):
		cor_n.scale = Vector3.ONE * (1.0 + 0.16 * sin(ph * 2.4))
	var ra: Node3D = rec["ring_a"] as Node3D
	if is_instance_valid(ra):
		ra.rotation = Vector3(0.56 + ph * 0.42, ph * 0.85, 0.42)
	var rb: Node3D = rec["ring_b"] as Node3D
	if is_instance_valid(rb):
		rb.rotation = Vector3(-0.84 - ph * 0.38, -ph * 0.72, -0.58)
	var mp: Node3D = rec["motes"] as Node3D
	if is_instance_valid(mp):
		mp.rotation = Vector3(ph * 0.55, ph * 1.15, ph * 0.32)


func _spawn_solar_orb_impact(pos: Vector3) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("solar_orb_impact", -4.5, 0.08, 70)
	if vfx_manager == null:
		return
	var gy := sample_terrain_height(pos.x, pos.z)
	var gpos := Vector3(pos.x, gy + 0.18, pos.z)
	if vfx_manager.has_method("_spawn_starburst"):
		vfx_manager.call("_spawn_starburst", pos, Color(1.0, 0.92, 0.46), 4.6, 0.38, 3.6)
		vfx_manager.call("_spawn_starburst", pos, Color(1.0, 0.76, 0.18), 3.1, 0.28, 3.2)
	if vfx_manager.has_method("_spawn_ring"):
		var mandala_tex: Texture2D = vfx_manager.get("_tex_solar_mandala") as Texture2D
		vfx_manager.call("_spawn_ring", gpos, Color(1.0, 0.86, 0.28), 0.45, 4.4, 0.58, 3.2, mandala_tex, 2.6, 0.0, true)
		vfx_manager.call("_spawn_ring", gpos + Vector3(0.0, 0.12, 0.0), Color(1.0, 0.96, 0.72), 0.30, 3.2, 0.44, 2.8, null, -3.2, 0.9, true)
	if vfx_manager.has_method("_spawn_particles"):
		vfx_manager.call("_spawn_particles", pos, Color(1.0, 0.92, 0.42), 20, 0.78, 5.2, 1.4, 0.24, Vector3(0.0, 1.0, 0.0), 0.55, VfxManager.ParticleKind.SPARK)
		vfx_manager.call("_spawn_particles", pos + Vector3(0.0, 0.25, 0.0), Color(1.0, 0.82, 0.52), 14, 1.10, 3.4, -0.85, 0.28, Vector3(0.0, 1.0, 0.0), 0.65, VfxManager.ParticleKind.PETAL)
	if vfx_manager.has_method("_spawn_light"):
		vfx_manager.call("_spawn_light", pos + Vector3(0.0, 0.5, 0.0), Color(1.0, 0.88, 0.42), 7.2, 14.0, 0.45)


func _update_flaming_arrow_fx(pid: int, pos: Vector3, dir: Vector3) -> void:
	var rec: Dictionary
	if not _flaming_arrow_fx.has(pid):
		var root := Node3D.new()
		root.name = "FlamingArrowFx_%d" % pid
		_entities_root.add_child(root)

		# Bright HDR orange-gold flickering flame cone enveloping the arrowhead (-Z forward in looking_at basis)
		var cone_m := CylinderMesh.new()
		cone_m.top_radius = 0.012; cone_m.bottom_radius = 0.145; cone_m.height = 0.62; cone_m.radial_segments = 8
		var cone_mat := StandardMaterial3D.new()
		cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		cone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cone_mat.albedo_color = Color(1.0, 0.56, 0.10, 0.90)
		cone_mat.emission_enabled = true
		cone_mat.emission = Color(1.0, 0.48, 0.06)
		cone_mat.emission_energy_multiplier = 5.6
		var cone := MeshInstance3D.new()
		cone.mesh = cone_m
		cone.material_override = cone_mat
		cone.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		cone.position = Vector3(0.0, 0.0, -0.18)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cone)

		# White-gold inner tip spark heart
		var inner_m := SphereMesh.new()
		inner_m.radius = 0.08; inner_m.height = 0.18; inner_m.radial_segments = 8; inner_m.rings = 4
		var inner_mat := StandardMaterial3D.new()
		inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		inner_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		inner_mat.albedo_color = Color(1.0, 0.95, 0.68, 0.96)
		inner_mat.emission_enabled = true
		inner_mat.emission = Color(1.0, 0.92, 0.48)
		inner_mat.emission_energy_multiplier = 6.2
		var inner := MeshInstance3D.new()
		inner.mesh = inner_m
		inner.material_override = inner_mat
		inner.position = Vector3(0.0, 0.0, -0.44)
		inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(inner)

		# Continuous ember spark trail streaming along arrow trajectory
		var gp := GPUParticles3D.new()
		gp.amount = 18
		gp.lifetime = 0.30
		gp.local_coords = false
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
		pm.direction = Vector3(0.0, 0.4, 1.0)
		pm.spread = 38.0
		pm.gravity = Vector3(0.0, -1.6, 0.0)
		pm.initial_velocity_min = 0.4
		pm.initial_velocity_max = 1.6
		pm.scale_min = 0.45
		pm.scale_max = 1.10
		var gr := Gradient.new()
		gr.set_offset(0, 0.0); gr.set_color(0, Color(1.0, 0.92, 0.52, 0.96))
		gr.add_point(0.45, Color(1.0, 0.44, 0.08, 0.85))
		gr.set_offset(gr.get_point_count() - 1, 1.0); gr.set_color(gr.get_point_count() - 1, Color(0.55, 0.08, 0.02, 0.0))
		var gt := GradientTexture1D.new(); gt.gradient = gr
		pm.color_ramp = gt
		gp.process_material = pm
		gp.draw_pass_1 = _ember_particle_mesh
		root.add_child(gp)

		rec = { "root": root, "cone": cone, "inner": inner, "pos": pos }
		_flaming_arrow_fx[pid] = rec
	else:
		rec = _flaming_arrow_fx[pid]

	var root_n: Node3D = rec["root"] as Node3D
	if not is_instance_valid(root_n):
		return
	root_n.position = pos
	rec["pos"] = pos
	if dir.length_squared() > 0.0004:
		var nd := dir.normalized()
		var up_v := Vector3.UP if absf(nd.y) < 0.94 else Vector3.RIGHT
		root_n.basis = Basis.looking_at(nd, up_v)
	var flk := 0.84 + 0.28 * sin(_sim_time * 38.0 + float(pid) * 2.1)
	var cone_n: Node3D = rec["cone"] as Node3D
	if is_instance_valid(cone_n):
		cone_n.scale = Vector3(flk, 0.92 + 0.22 * cos(_sim_time * 31.0 + float(pid)), flk)
	var in_n: Node3D = rec["inner"] as Node3D
	if is_instance_valid(in_n):
		in_n.scale = Vector3.ONE * (0.88 + 0.24 * sin(_sim_time * 44.0 + float(pid)))


func _update_dragonfire_comet(pid: int, pos: Vector3, dir: Vector3) -> void:
	var rec: Dictionary
	if not _dragonfire_comets.has(pid):
		var root := Node3D.new()
		root.name = "DragonfireComet_%d" % pid
		_entities_root.add_child(root)

		# Incandescent white-gold dragonfire core
		var core_m := SphereMesh.new()
		core_m.radius = 0.52; core_m.height = 1.04; core_m.radial_segments = 14; core_m.rings = 8
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(1.0, 0.98, 0.82)
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.92, 0.55)
		core_mat.emission_energy_multiplier = 6.2
		var core := MeshInstance3D.new()
		core.mesh = core_m
		core.material_override = core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(core)

		# Swirling outer vermilion-orange corona shell
		var aura_m := SphereMesh.new()
		aura_m.radius = 0.92; aura_m.height = 1.84; aura_m.radial_segments = 14; aura_m.rings = 8
		var aura_mat := StandardMaterial3D.new()
		aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		aura_mat.albedo_color = Color(1.0, 0.42, 0.08, 0.62)
		aura_mat.emission_enabled = true
		aura_mat.emission = Color(1.0, 0.34, 0.05)
		aura_mat.emission_energy_multiplier = 3.8
		var aura := MeshInstance3D.new()
		aura.mesh = aura_m
		aura.material_override = aura_mat
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(aura)

		# Tapered blazing dragonfire comet tail streaming behind (-Z in looking_at basis -> +Z behind!)
		var tail_m := CylinderMesh.new()
		tail_m.top_radius = 0.04; tail_m.bottom_radius = 0.78; tail_m.height = 3.4; tail_m.radial_segments = 12
		var tail_mat := StandardMaterial3D.new()
		tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		tail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		tail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		tail_mat.albedo_color = Color(1.0, 0.46, 0.08, 0.72)
		tail_mat.emission_enabled = true
		tail_mat.emission = Color(1.0, 0.38, 0.06)
		tail_mat.emission_energy_multiplier = 4.2
		var tail := MeshInstance3D.new()
		tail.mesh = tail_m
		tail.material_override = tail_mat
		tail.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		tail.position = Vector3(0.0, 0.0, 1.75)
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tail)

		# Live world-space roaring fire & spark comet trail
		var gp := GPUParticles3D.new()
		gp.amount = 42
		gp.lifetime = 0.42
		gp.local_coords = false
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.55
		pm.direction = Vector3(0.0, 1.0, 0.0)
		pm.spread = 85.0
		pm.gravity = Vector3(0.0, 1.8, 0.0)
		pm.initial_velocity_min = 0.8
		pm.initial_velocity_max = 2.6
		pm.scale_min = 1.1
		pm.scale_max = 2.4
		var gr := Gradient.new()
		gr.set_offset(0, 0.0); gr.set_color(0, Color(1.0, 0.96, 0.72, 0.98))
		gr.add_point(0.35, Color(1.0, 0.46, 0.08, 0.88))
		gr.set_offset(gr.get_point_count() - 1, 1.0); gr.set_color(gr.get_point_count() - 1, Color(0.55, 0.08, 0.04, 0.0))
		var gt := GradientTexture1D.new(); gt.gradient = gr
		pm.color_ramp = gt
		gp.process_material = pm
		gp.draw_pass_1 = _ember_particle_mesh
		root.add_child(gp)

		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.52, 0.14)
		lt.light_energy = 7.5
		lt.omni_range = 16.0
		lt.omni_attenuation = 1.35
		lt.shadow_enabled = false
		root.add_child(lt)

		rec = { "root": root, "aura": aura, "tail": tail, "light": lt, "trail_cd": 0.0 }
		_dragonfire_comets[pid] = rec
	else:
		rec = _dragonfire_comets[pid]

	var root_n: Node3D = rec["root"]
	if not is_instance_valid(root_n):
		return
	root_n.position = pos
	if dir.length_squared() > 0.0004:
		var nd := dir.normalized()
		var up_v := Vector3.UP if absf(nd.y) < 0.94 else Vector3.RIGHT
		root_n.basis = Basis.looking_at(nd, up_v)
	var pulse := 1.0 + 0.16 * sin(_sim_time * 28.0 + float(pid))
	var aura_n: Node3D = rec["aura"]
	if is_instance_valid(aura_n):
		aura_n.scale = Vector3.ONE * pulse
	var tail_n: Node3D = rec["tail"]
	if is_instance_valid(tail_n):
		tail_n.scale = Vector3(pulse, 0.88 + 0.24 * pulse, pulse)
	var lt_n: OmniLight3D = rec["light"]
	if is_instance_valid(lt_n):
		lt_n.light_energy = 6.8 + 2.2 * sin(_sim_time * 34.0 + float(pid))


var _treasure_chest_mesh: ArrayMesh = null
var _treasure_glint_tex: ImageTexture = null


func _get_or_build_treasure_chest_mesh() -> ArrayMesh:
	if _treasure_chest_mesh != null:
		return _treasure_chest_mesh
	# Sculpted Japanese Lacquered Koban Treasure Chest (Tansu / Hasamibako) with arched lid & gold clasps!
	var lacquer_mat := _factory.make_comic_material(Color(0.24, 0.08, 0.06), false, Color.WHITE, false, 0.36, 0.14)
	var gold_mat := _factory.make_comic_material(Color(0.95, 0.76, 0.22), false, Color.WHITE, false, 0.24, 0.85, Color(1.0, 0.82, 0.28), 0.35)
	var crimson_mat := _factory.make_comic_material(Color(0.84, 0.14, 0.12), false, Color.WHITE, false, 0.65, 0.04)

	# Surface 0: Dark cedar-lacquer chest body + arched curved lid + corner feet
	var body_st := SurfaceTool.new()
	body_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_box := BoxMesh.new(); base_box.size = Vector3(1.16, 0.56, 0.78)
	body_st.append_from(base_box, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.32, 0.0)))
	# 4 short carved wooden feet
	for fx in [-0.50, 0.50]:
		for fz in [-0.31, 0.31]:
			var ft := BoxMesh.new(); ft.size = Vector3(0.14, 0.08, 0.14)
			body_st.append_from(ft, 0, Transform3D(Basis.IDENTITY, Vector3(fx, 0.04, fz)))
	# Arched curved top lid (half-cylinder along X)
	var lid := CylinderMesh.new(); lid.top_radius = 0.39; lid.bottom_radius = 0.39; lid.height = 1.20; lid.radial_segments = 10
	body_st.append_from(lid, 0, Transform3D(Basis(Vector3.FORWARD, deg_to_rad(90.0)).scaled(Vector3(0.55, 1.0, 1.0)), Vector3(0.0, 0.58, 0.0)))
	body_st.generate_normals()
	var m := body_st.commit()
	m.surface_set_material(0, lacquer_mat)

	# Surface 1: Burnished gold ironwork bands, corner clasps, handles & front kamon lockplate
	var gold_st := SurfaceTool.new()
	gold_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bx in [-0.42, 0.42]:
		var strap := BoxMesh.new(); strap.size = Vector3(0.09, 0.60, 0.82)
		gold_st.append_from(strap, 0, Transform3D(Basis.IDENTITY, Vector3(bx, 0.33, 0.0)))
		var arch_band := CylinderMesh.new(); arch_band.top_radius = 0.415; arch_band.bottom_radius = 0.415; arch_band.height = 0.095; arch_band.radial_segments = 10
		gold_st.append_from(arch_band, 0, Transform3D(Basis(Vector3.FORWARD, deg_to_rad(90.0)).scaled(Vector3(0.56, 1.0, 1.0)), Vector3(bx, 0.58, 0.0)))
	var rim_band := BoxMesh.new(); rim_band.size = Vector3(1.22, 0.06, 0.84)
	gold_st.append_from(rim_band, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.58, 0.0)))
	# Front circular kamon lockplate & latch
	var lockplate := CylinderMesh.new(); lockplate.top_radius = 0.14; lockplate.bottom_radius = 0.14; lockplate.height = 0.05; lockplate.radial_segments = 10
	gold_st.append_from(lockplate, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3(0.0, 0.54, 0.40)))
	gold_st.generate_normals()
	gold_st.commit(m)
	m.surface_set_material(1, gold_mat)

	# Surface 2: Crimson braided silk tie cord across lid
	var cord_st := SurfaceTool.new()
	cord_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cord := BoxMesh.new(); cord.size = Vector3(0.065, 0.10, 0.85)
	cord_st.append_from(cord, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.77, 0.0)))
	var knot := SphereMesh.new(); knot.radius = 0.085; knot.height = 0.12; knot.radial_segments = 8; knot.rings = 4
	cord_st.append_from(knot, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.82, 0.0)))
	cord_st.generate_normals()
	cord_st.commit(m)
	m.surface_set_material(2, crimson_mat)

	_treasure_chest_mesh = m
	return _treasure_chest_mesh


func _get_or_build_treasure_glint_tex() -> ImageTexture:
	if _treasure_glint_tex != null:
		return _treasure_glint_tex
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var h := float(sz) * 0.5
	for py in range(sz):
		var dy := (float(py) + 0.5 - h) / h
		for px in range(sz):
			var dx := (float(px) + 0.5 - h) / h
			var r := sqrt(dx * dx + dy * dy)
			var star := exp(-absf(dx) * 8.0 - absf(dy) * 1.8) + exp(-absf(dy) * 8.0 - absf(dx) * 1.8)
			var halo := exp(-r * r * 6.5) * 0.75
			var a := clampf((star * 0.65 + halo) * (1.0 - smoothstep(0.82, 1.0, r)), 0.0, 1.0)
			img.set_pixel(px, py, Color(1.0, 0.92, 0.48, a))
	_treasure_glint_tex = ImageTexture.create_from_image(img)
	return _treasure_glint_tex


func _sync_treasures(snap: Dictionary) -> void:
	var treas: Array = snap.get("treasures", [])
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var seen: Dictionary = {}
	var new_records: Dictionary = {}
	for t in treas:
		var tid: int = int(t.get("id", -1))
		var claimed: bool = bool(t.get("claimed", false))
		if claimed or tid < 0:
			continue
		seen[tid] = true
		var pos: Vector3 = t.get("pos", Vector3.ZERO)
		var explored := reveal_all or _is_world_pos_explored_fog(pos.x, pos.z)
		new_records[tid] = {
			"id": tid,
			"kind": int(t.get("kind", 0)),
			"pos": pos,
			"rotation": float(t.get("rotation", 0.0)),
			"claimed": false,
			"claimed_by": int(t.get("claimed_by", -1)),
			"explored": explored,
		}
		if not _treasure_pool.has(tid):
			var root := Node3D.new()
			root.name = "TreasureChest_%d" % tid
			root.set_meta("entity_type", "treasure")
			root.set_meta("entity_id", tid)
			var chest := MeshInstance3D.new()
			chest.mesh = _get_or_build_treasure_chest_mesh()
			chest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			root.add_child(chest)

			# Subtle floating golden starlight glint so chests read crisply without looking like yellow blocks!
			var glint := MeshInstance3D.new()
			var gq := QuadMesh.new(); gq.size = Vector2(0.75, 0.75)
			var gmat := StandardMaterial3D.new()
			gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			gmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			gmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			gmat.albedo_texture = _get_or_build_treasure_glint_tex()
			gmat.albedo_color = Color(1.0, 0.92, 0.48, 0.78)
			gq.material = gmat
			glint.mesh = gq
			glint.position = Vector3(0.0, 1.15, 0.0)
			glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(glint)

			# Layer-2 PickCollider Area3D so treasures are effortlessly hoverable & clickable!
			var area := Area3D.new()
			area.name = "PickCollider"
			area.monitoring = false
			area.monitorable = true
			area.collision_layer = 2
			area.collision_mask = 0
			area.set_meta("entity_type", "treasure")
			area.set_meta("entity_id", tid)
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 1.05
			cyl.height = 1.65
			cs.shape = cyl
			cs.position = Vector3(0.0, 0.80, 0.0)
			area.add_child(cs)
			root.add_child(area)

			root.position = pos
			root.rotation.y = float(t.get("rotation", 0.0))
			_entities_root.add_child(root)
			_treasure_pool[tid] = root
		var tnode: Node3D = _treasure_pool[tid]
		if tnode != null and is_instance_valid(tnode):
			tnode.visible = explored

	_treasure_records = new_records
	for tid in _treasure_pool.keys():
		if not seen.has(tid):
			var n: Node3D = _treasure_pool[tid]
			if is_instance_valid(n):
				n.queue_free()
			_treasure_pool.erase(tid)


func _sync_enterprises(snap: Dictionary) -> void:
	var ents_raw: Variant = snap.get("enterprises", [])
	_enterprises_by_id.clear()
	_enterprises_by_bldg.clear()
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var seen: Dictionary = {}

	if ents_raw is Array:
		for ev in (ents_raw as Array):
			if not (ev is Dictionary):
				continue
			var ent: Dictionary = ev as Dictionary
			var eid: int = int(ent.get("id", -1))
			if eid < 0:
				continue
			seen[eid] = true
			_enterprises_by_id[eid] = ent
			var mbid: int = int(ent.get("building_id", -1))
			if mbid >= 0:
				_enterprises_by_bldg[mbid] = ent

			if _enterprise_emblems_root == null:
				continue
			var ex: float = float(ent.get("x", 0.0))
			var ez: float = float(ent.get("z", 0.0))
			var ey: float = sample_terrain_height(ex, ez)
			var estatus: int = int(ent.get("status", 0))
			var ally_team: int = int(ent.get("allied_team", -1))
			var explored := reveal_all or _is_world_pos_explored_fog(ex, ez)

			if not _enterprise_emblems.has(eid):
				var eroot := Node3D.new()
				eroot.name = "EnterpriseEmblem_%d" % eid
				eroot.position = Vector3(ex, ey + 5.6, ez)

				var badge_lbl := Label3D.new()
				badge_lbl.name = "SealGlyph"
				badge_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				badge_lbl.pixel_size = 0.022
				badge_lbl.font_size = 54
				badge_lbl.outline_size = 12
				badge_lbl.outline_modulate = Color(0.06, 0.05, 0.07, 0.96)
				badge_lbl.modulate = Color(1.0, 0.84, 0.28, 0.96)
				badge_lbl.no_depth_test = false
				badge_lbl.text = "!"
				eroot.add_child(badge_lbl)

				var sub_lbl := Label3D.new()
				sub_lbl.name = "SubGlyph"
				sub_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				sub_lbl.pixel_size = 0.015
				sub_lbl.font_size = 28
				sub_lbl.outline_size = 8
				sub_lbl.outline_modulate = Color(0.05, 0.05, 0.07, 0.94)
				sub_lbl.modulate = Color(0.98, 0.94, 0.82, 0.92)
				sub_lbl.position = Vector3(0.0, -0.78, 0.0)
				sub_lbl.text = ""
				eroot.add_child(sub_lbl)

				_enterprise_emblems_root.add_child(eroot)
				_enterprise_emblems[eid] = {
					"root": eroot,
					"base_pos": Vector3(ex, ey + 5.6, ez),
					"badge_lbl": badge_lbl,
					"sub_lbl": sub_lbl,
					"status": -1,
					"ally_team": -99,
				}

			var em: Dictionary = _enterprise_emblems[eid]
			var em_root: Node3D = em["root"]
			em_root.visible = explored and estatus != 3
			var etask: String = str(ent.get("task_kind", "")).to_lower()
			var ethreats: int = int(ent.get("threats_alive", 0))
			var em_sig := "%d_%d_%s_%d" % [estatus, ally_team, etask, ethreats]
			if str(em.get("sig", "")) != em_sig:
				em["sig"] = em_sig
				em["status"] = estatus
				em["ally_team"] = ally_team
				var bl: Label3D = em["badge_lbl"]
				var sl: Label3D = em["sub_lbl"]
				if estatus == 0:
					bl.text = "!"
					bl.modulate = Color(1.0, 0.84, 0.28, 0.96)
					sl.text = "Помочь"
					sl.modulate = Color(0.99, 0.92, 0.68, 0.90)
				elif estatus == 1:
					if etask == "repair":
						bl.text = "⚒"
						bl.modulate = Color(1.0, 0.82, 0.32, 0.96)
						sl.text = "Ремонт"
						sl.modulate = Color(1.0, 0.90, 0.60, 0.94)
					elif ethreats > 0:
						bl.text = "⚔"
						bl.modulate = Color(1.0, 0.44, 0.26, 0.96)
						sl.text = "Угроза (%d)" % ethreats
						sl.modulate = Color(1.0, 0.72, 0.56, 0.92)
					else:
						bl.text = "!"
						bl.modulate = Color(1.0, 0.84, 0.28, 0.96)
						sl.text = "Помочь"
						sl.modulate = Color(0.99, 0.92, 0.68, 0.90)
				elif estatus == 2:
					if ally_team == local_team:
						bl.text = "✓"
						bl.modulate = Color(0.32, 0.96, 0.58, 0.96)
						sl.text = "+35%"
						sl.modulate = Color(1.0, 0.88, 0.42, 0.94)
					else:
						bl.text = "旗"
						var tcol := get_team_color(ally_team)
						bl.modulate = Color(tcol.r, tcol.g, tcol.b, 0.90)
						sl.text = ""

	# Link all building pool records that carry enterprise_id to their enterprise dict
	for bid_v in _bldg_pool.keys():
		var brec: Dictionary = _bldg_pool[bid_v]
		var beid: int = int(brec.get("enterprise_id", -1))
		if beid >= 0 and _enterprises_by_id.has(beid):
			_enterprises_by_bldg[int(bid_v)] = _enterprises_by_id[beid]

	for eid in _enterprise_emblems.keys():
		if not seen.has(eid):
			var em_old: Dictionary = _enterprise_emblems[eid]
			var r_old: Node3D = em_old["root"]
			if r_old != null and is_instance_valid(r_old):
				r_old.queue_free()
			_enterprise_emblems.erase(eid)


func _validate_inspected_entity() -> void:
	if selected_entity_type.is_empty() or selected_entity_id < 0:
		return
	var valid := true
	match selected_entity_type:
		"resource":
			valid = _resource_records.has(selected_entity_id)
		"animal":
			valid = _animal_pool.has(selected_entity_id)
		"treasure":
			valid = _treasure_records.has(selected_entity_id)
		"building":
			valid = _bldg_pool.has(selected_entity_id)
		"unit":
			valid = _unit_pool.has(selected_entity_id)
	if not valid:
		set_selection(PackedInt32Array(), -1)


func _interpolate_entities(delta: float) -> void:
	# Silky tick-to-tick interpolation (0 -> 1 across each 50ms C# sim tick, zero stair-stepping!)
	var interp_t := clampf(_tick_elapsed / maxf(0.025, _sim_tick_dt), 0.0, 1.05)
	var smooth_alpha := 1.0 - exp(-26.0 * delta)
	var rot_alpha := 1.0 - exp(-18.0 * delta)
	var inv_dt := 1.0 / maxf(delta, 0.004)
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else _get_focus_world_pos()
	var focus_pos := _get_focus_world_pos()
	var sm := get_node_or_null("/root/SoundManager")
	var local_unit_fighting := false

	# Build active demon-devour victim set FIRST so we NEVER overwrite hoisted corpse pos/rot/scale!
	_active_devour_victims.clear()
	for d_scan in _unit_pool.values():
		if int(d_scan["anim"]) == 23:
			continue
		var d_vid: int = int(d_scan.get("devour_victim_id", -1))
		var d_prog: float = float(d_scan.get("devour_progress", 0.0))
		if d_vid >= 0 and d_prog > 0.001:
			_active_devour_victims[d_vid] = true

	for rec in _unit_pool.values():
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		var uid_i: int = int(rec["id"])
		var kind: int = int(rec["kind"])
		var team: int = int(rec.get("team", -1))
		var fl: int = int(rec["flags"])
		var anim_id: int = int(rec["anim"])
		if team == local_team and (anim_id == 4 or anim_id == 5 or anim_id == 10 or anim_id == 11 or anim_id == 12 or anim_id == 13 or anim_id == 22):
			local_unit_fighting = true
		var base_sc: float = float(rec["base_scale"])
		var uid_f := float(uid_i)
		var is_dead_anim: bool = (anim_id == 23)
		var possessing_id: int = int(rec.get("possessing_target_id", -1))
		var being_possessed_by: int = int(rec.get("being_possessed_by", -1))
		var is_akuryo_diving: bool = (not is_dead_anim) and (kind == 18 and possessing_id >= 0)
		var is_victim_possessed: bool = (not is_dead_anim) and (being_possessed_by >= 0)

		# Hit-flash decay (0.45 -> 0 over 0.14s, ZERO positional jitter)
		var hf: float = float(rec.get("hit_flash", 0.0))
		if hf > 0.0 or bool(rec.get("hit_flash_dirty", false)):
			hf = maxf(0.0, hf - delta * (0.45 / 0.14))
			rec["hit_flash"] = hf
			rec["hit_flash_dirty"] = hf > 0.0
			_update_unit_hit_flash_mats(rec, hf)

		# Victim actively hoisted & swallowed by a living Demon: yield 100% of transform control!
		if _active_devour_victims.has(uid_i):
			var d_skel: Skeleton3D = rec["skeleton"]
			if d_skel != null and not (rec.get("pose_last_written", {}) as Dictionary).is_empty():
				_clear_unit_additive_pose(rec, d_skel)
			continue

		var p0: Vector3 = rec.get("prev_sim_pos", rec["target_pos"])
		var p1: Vector3 = rec["target_pos"]
		var tgt_pos: Vector3 = p1 if p0.distance_squared_to(p1) > 36.0 else p0.lerp(p1, interp_t)

		# Class-specific attack lunge / cannon recoil (damage recoil removed!)
		var recoil: Vector3 = rec.get("recoil_vec", Vector3.ZERO)
		if recoil.length_squared() > 0.0001:
			recoil = recoil.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
			rec["recoil_vec"] = recoil
			tgt_pos += recoil

		var lunge_t: float = float(rec.get("lunge_t", 0.0))
		var lunge_pitch_add: float = 0.0
		if lunge_t > 0.0 and not is_dead_anim:
			var lspd: float = float(rec.get("lunge_speed", 4.5))
			lunge_t = maxf(0.0, lunge_t - delta * lspd)
			rec["lunge_t"] = lunge_t
			var sin_l := sin(lunge_t * PI)
			var lunge_env := sin_l * float(rec.get("lunge_mag", 0.14))
			lunge_pitch_add = sin_l * float(rec.get("lunge_pitch", 0.0))
			var fwd_lunge := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
			tgt_pos += fwd_lunge * lunge_env

		var afx_cd: float = float(rec.get("attack_fx_cd", 0.0))
		if afx_cd > 0.0:
			rec["attack_fx_cd"] = maxf(0.0, afx_cd - delta)

		# Runtime vertical elevation & signature Hero/Demon motion hooks (SKIP ALL hover when anim_id == 23 Dead!)
		var is_flying := (not is_dead_anim) and ((fl & FLAG_FLYING) != 0)
		var is_dancing_trance := (not is_dead_anim) and (((fl & FLAG_DANCING_TRANCE) != 0) or (int(rec.get("dance_drained_by", -1)) >= 0))
		var is_captive_tied := (not is_dead_anim) and ((fl & FLAG_CAPTIVE_TIED) != 0)
		if is_dead_anim:
			tgt_pos.y = sample_terrain_height(tgt_pos.x, tgt_pos.z)
		elif anim_id == 22: # Demon Suuiba high vaulting backline Leap!
			# Preserve exact C# parabolic vault Y directly with zero lag!
			node.position.y = tgt_pos.y
			if vfx_manager != null and fmod(_sim_time * 30.0 + uid_f, 3.0) < 1.0 and vfx_manager.has_method("_spawn_particles"):
				vfx_manager.call("_spawn_particles", tgt_pos + Vector3(0.0, 0.6, 0.0), Color(0.95, 0.14, 0.18), 2, 0.6, 1.4, -1.8, 0.24, Vector3.ZERO, 0.38, VfxManager.ParticleKind.SPARK)
		elif is_flying:
			var wing_bob := 0.34 * sin(_sim_time * 4.8 + uid_f)
			tgt_pos.y += 2.6 + wing_bob
		elif (kind == 17 and (fl & FLAG_SHIRO_DISMOUNTED) == 0) or kind == 22:
			# Mounted Shiro / Dragon Kansai rhythmic wingbeat hover bob
			tgt_pos.y += 0.24 + 0.18 * sin(_sim_time * 5.2 + uid_f)
		elif kind == 16: # Hero Dzumamoto serene Zenyatta levitation hover
			tgt_pos.y += 0.24 + 0.12 * sin(_sim_time * 2.3 + uid_f)
		elif is_akuryo_diving:
			var p := clampf(float(rec.get("possess_progress", 0.0)), 0.0, 1.0)
			if p < 0.28:
				var rear := p / 0.28
				tgt_pos.y += 0.45 * rear
			else:
				var dive := clampf((p - 0.28) / 0.72, 0.0, 1.0)
				tgt_pos.y += sin(dive * PI) * 0.85 + dive * 0.95
		elif kind == 18: # Demon Akuryo eerie Shadow Fiend hover
			tgt_pos.y += 0.26 + 0.14 * sin(_sim_time * 3.2 + uid_f)
		elif is_victim_possessed: # Terrified victim levitation during Akuryo possession
			tgt_pos.y += 0.38
		elif is_dancing_trance: # Demon Ondeko entranced victim grounded festival step bounce (never mid-air limp!)
			tgt_pos.y += absf(sin(_sim_time * 9.5 + uid_f)) * 0.06
		elif kind == 23 and anim_id == 16: # Terracotta Emerge rise
			tgt_pos.y -= 0.45
		elif (kind == 0 or kind == 25 or kind == 29) and anim_id == 10: # Villager Butcher kneeling crouch over deer carcass!
			tgt_pos.y -= 0.14

		var prev_wpos: Vector3 = rec.get("prev_world_pos", node.position)
		# Direct tick-interpolated XZ placement (ZERO double-lerp moonwalk!);
		# for dead units, live root-bone grounding owns node.position.y so hovering Death clips rest flat on terrain!
		if bool(rec.get("blast_active", false)):
			var bvel: Vector3 = rec.get("blast_vel", Vector3.ZERO) as Vector3
			var bpos: Vector3 = rec.get("blast_pos", node.position) as Vector3
			var brot: Vector3 = rec.get("blast_rot", Vector3.ZERO) as Vector3
			var bang: Vector3 = rec.get("blast_ang_vel", Vector3.ZERO) as Vector3
			bvel.y -= 23.0 * delta
			bpos += bvel * delta
			brot += bang * delta
			var gy_u := sample_terrain_height(bpos.x, bpos.z)
			if bpos.y <= gy_u + 0.06:
				bpos.y = gy_u + 0.06
				if not bool(rec.get("blast_bounced", false)) and absf(bvel.y) > 3.2:
					rec["blast_bounced"] = true
					bvel.y = absf(bvel.y) * 0.28
					bvel.x *= 0.45
					bvel.z *= 0.45
					bang *= 0.45
					if vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
						vfx_manager.call("_spawn_particles", Vector3(bpos.x, gy_u + 0.15, bpos.z), Color(0.55, 0.48, 0.38), 6, 1.2, 2.0, -4.0, 0.22, Vector3(0, 0.8, 0), 0.35, VfxManager.ParticleKind.CLOUD)
				else:
					bvel = Vector3.ZERO
					rec["blast_active"] = false
					rec["blast_landed"] = true
					bpos.y = gy_u + 0.14
					rec["blast_land_pos"] = bpos
					var lrot := Vector3(-1.38, node.rotation.y, 0.0)
					rec["blast_land_rot"] = lrot
					node.rotation = lrot
			rec["blast_vel"] = bvel
			rec["blast_pos"] = bpos
			rec["blast_rot"] = brot
			node.position = bpos
			if bool(rec.get("blast_active", false)):
				node.rotation = Vector3(brot.x, node.rotation.y, brot.z)
		elif bool(rec.get("blast_landed", false)):
			node.position = rec.get("blast_land_pos", node.position) as Vector3
			node.rotation = rec.get("blast_land_rot", node.rotation) as Vector3
		elif is_dead_anim:
			node.position.x = tgt_pos.x
			node.position.z = tgt_pos.z
			_ground_dead_corpse_by_root_bone(node, rec["skeleton"] as Skeleton3D, tgt_pos.y, delta, rec)
		else:
			var is_grounded_walk := (not is_flying) and anim_id != 22 and not is_akuryo_diving and not is_victim_possessed and not is_dancing_trance and kind != 16 and kind != 17 and kind != 18 and kind != 22
			if is_grounded_walk:
				var g_y := sample_terrain_height(tgt_pos.x, tgt_pos.z)
				if kind == 23 and anim_id == 16:
					g_y -= 0.45
				elif (kind == 0 or kind == 25 or kind == 29) and anim_id == 10:
					g_y -= 0.14
				tgt_pos.y = g_y
			var y_alpha := 1.0 - exp(-15.0 * delta) if is_grounded_walk else smooth_alpha
			node.position = Vector3(tgt_pos.x, lerpf(node.position.y, tgt_pos.y, y_alpha), tgt_pos.z)
		# Measure live horizontal velocity v_horiz & apply 0.18s Walk<->Idle hysteresis (zero stop-skating or jitter!)
		var v_horiz_inst := Vector2(node.position.x - prev_wpos.x, node.position.z - prev_wpos.z).length() * inv_dt
		var v_horiz := lerpf(float(rec.get("vel_horiz", 0.0)), clampf(v_horiz_inst, 0.0, 14.0), 1.0 - exp(-12.0 * delta))
		rec["vel_horiz"] = v_horiz
		rec["prev_world_pos"] = node.position

		var sim_spd: float = float(rec.get("move_speed", 0.0))
		var eff_vel := maxf(v_horiz, sim_spd)
		var was_moving: bool = bool(rec.get("loco_moving", false))
		var idle_hold: float = float(rec.get("idle_hold_timer", 0.0))
		if anim_id == 1 or anim_id == 2 or anim_id == 3 or anim_id == 12 or eff_vel > 0.65:
			was_moving = true
			idle_hold = 0.0
		elif eff_vel < 0.25:
			idle_hold += delta
			if idle_hold >= 0.18:
				was_moving = false
		rec["loco_moving"] = was_moving
		rec["idle_hold_timer"] = idle_hold

		# Sprint 3B: Terrain-aware Footprints/Hoofprints/Clawprints, River Ford Splashes & Footstep Audio (< 46m)
		if (not is_flying) and (not is_enemy_stealthed_hidden(team, fl)) and v_horiz > 0.35 and kind != 16 and kind != 18 and vfx_manager != null:
			var dfx := node.position.x - focus_pos.x
			var dfz := node.position.z - focus_pos.z
			if dfx * dfx + dfz * dfz <= 2116.0: # 46m radius
				var is_cav_stride: bool = kind in [4, 11, 28]
				var is_heavy_stride: bool = kind in [9, 15, 19, 20, 21, 23]
				var stride_int: float = 0.30 if is_cav_stride else (0.48 if is_heavy_stride else 0.42)
				var sacc: float = float(rec.get("stride_acc", 0.0)) + delta
				if sacc >= stride_int:
					sacc -= stride_int
					var gh := sample_terrain_height(node.position.x, node.position.z)
					var cam_d2 := cam_pos.distance_squared_to(node.position)
					if kind == 31:
						# Hero Yukihime: frosty cyan crystal snow trail & light icy footprints
						vfx_manager.call("_spawn_particles", Vector3(node.position.x, gh + 0.14, node.position.z), Color(0.84, 0.97, 1.0), 4, 0.35, 1.6, -1.2, 0.24, Vector3(0.0, 0.8, 0.0), 0.38, VfxManager.ParticleKind.SHARD)
					if gh <= 0.28:
						vfx_manager.spawn_water_footstep(Vector3(node.position.x, maxf(0.02, gh), node.position.z), 1.25 if is_cav_stride else 0.92)
						if _ripple_cooldown <= 0.0:
							_spawn_water_ripple(node.position.x, node.position.z, 0.78 if is_cav_stride else 0.62)
							_ripple_cooldown = 0.16
						if sm != null and cam_d2 < 900.0 and sm.has_method("play"): # < 30m
							sm.play("footstep_water", -13.0, 0.14, 150)
					else:
						if not _is_inside_paved_building_footprint(node.position):
							var ptype := "hoof" if is_cav_stride else ("claw" if (kind in [15, 19, 20, 21]) else "sandal")
							vfx_manager.spawn_footprint_decal(Vector3(node.position.x, gh, node.position.z), node.rotation.y, ptype)
							if (is_cav_stride or v_horiz > 3.2) and _dust_spawn_cd <= 0.0:
								_spawn_dust_puff(Vector3(node.position.x, gh, node.position.z), 1.32 if is_cav_stride else 0.68)
								_dust_spawn_cd = 0.08 if is_cav_stride else 0.14
						if sm != null and cam_d2 < 784.0 and sm.has_method("play"): # < 28m
							if is_cav_stride:
								sm.play("hoof_gallop", -14.0, 0.14, 150)
							else:
								sm.play("footstep_earth", -17.5, 0.16, 180)
				rec["stride_acc"] = sacc

		var ap: AnimationPlayer = rec["anim_player"]
		var is_frozen_unit: bool = (fl & FLAG_FROZEN) != 0 and not is_dead_anim
		var hooks_fx: Dictionary = rec["hooks"]
		if is_frozen_unit and vfx_manager != null:
			var ft_n := hooks_fx.get("frozen_tomb", null) as Node3D
			if (ft_n == null or not is_instance_valid(ft_n)) and vfx_manager.has_method("create_frozen_tomb_mesh"):
				ft_n = vfx_manager.call("create_frozen_tomb_mesh") as Node3D
				if ft_n != null:
					var ft_sc := clampf(float(rec.get("radius", 0.5)) * 1.65, 0.88, 1.75)
					ft_n.scale = Vector3.ONE * ft_sc
					node.add_child(ft_n)
					hooks_fx["frozen_tomb"] = ft_n
			if ft_n != null and is_instance_valid(ft_n):
				ft_n.visible = true
			rec["was_frozen_tomb"] = true
		elif bool(rec.get("was_frozen_tomb", false)):
			rec["was_frozen_tomb"] = false
			var ft_n_off := hooks_fx.get("frozen_tomb", null) as Node3D
			if ft_n_off != null and is_instance_valid(ft_n_off):
				ft_n_off.visible = false
			if vfx_manager != null and vfx_manager.has_method("spawn_frozen_shatter"):
				vfx_manager.call("spawn_frozen_shatter", node.position)
		if ap != null and not bool(rec["anim_paused"]):
			if is_frozen_unit:
				ap.speed_scale = 0.0
				rec["was_frozen_anim"] = true
			else:
				if bool(rec.get("was_frozen_anim", false)):
					ap.speed_scale = 1.0
					rec["was_frozen_anim"] = false
				var cur_clip: String = str(rec.get("last_clip", ""))
				if cur_clip == "Walk" or cur_clip == "Run" or cur_clip == "Fly" or cur_clip == "Carry":
					var target_spd := _compute_locomotion_speed_scale(ap, cur_clip, eff_vel, kind)
					ap.speed_scale = lerpf(ap.speed_scale, target_spd, 1.0 - exp(-9.0 * delta))

		var is_blast_controlled := bool(rec.get("blast_active", false)) or bool(rec.get("blast_landed", false))
		var r1: float = float(rec["target_rot"])
		if not is_blast_controlled:
			var r0: float = float(rec.get("prev_sim_rot", r1))
			var expected_rot := lerp_angle(r0, r1, interp_t)
			node.rotation.y = lerp_angle(node.rotation.y, expected_rot, rot_alpha)

		# Akuryo 0.72s two-phase cinematic possession dive, normal Akuryo float/bank, victim shudder, or flying bank
		if is_blast_controlled:
			pass
		elif is_dead_anim:
			node.rotation.x = lerpf(node.rotation.x, 0.0, rot_alpha)
			node.rotation.z = lerpf(node.rotation.z, 0.0, rot_alpha)
		elif is_akuryo_diving:
			var target_pos := p1
			if _unit_pool.has(possessing_id):
				var trec: Dictionary = _unit_pool[possessing_id]
				var tnode: Node3D = trec["node"]
				target_pos = tnode.position if (tnode != null and tnode.visible) else (trec["target_pos"] as Vector3)
			var dx := target_pos.x - node.position.x
			var dz := target_pos.z - node.position.z
			if dx * dx + dz * dz > 0.0025:
				node.rotation.y = atan2(dx, dz)

			var p := clampf(float(rec.get("possess_progress", 0.0)), 0.0, 1.0)
			if p < 0.28:
				var rear := p / 0.28
				node.rotation.x = -0.35
				node.rotation.z = lerpf(node.rotation.z, 0.0, rot_alpha)
				node.scale = Vector3.ONE * (base_sc * (1.0 + 0.18 * rear))
				var bcd := float(rec.get("possess_beam_cd", 0.0)) - delta
				if bcd <= 0.0:
					bcd = 0.11
					if vfx_manager != null:
						vfx_manager.spawn_possess_beam(
							node.position + Vector3(0.0, 0.9, 0.0),
							target_pos + Vector3(0.0, 1.0, 0.0)
						)
				rec["possess_beam_cd"] = bcd
			else:
				var dive := clampf((p - 0.28) / 0.72, 0.0, 1.0)
				node.scale = Vector3(
					base_sc * (1.0 - dive * 0.55),
					base_sc * (1.0 - dive * 0.45),
					base_sc * (1.0 + dive * 1.45)
				)
				node.rotation.x = 0.42 * dive
				node.rotation.z = dive * PI * 3.0
		elif kind == 18:
			rec["possess_beam_cd"] = 0.0
			node.scale = Vector3.ONE * base_sc
			node.rotation.x = lerpf(node.rotation.x, 0.0, rot_alpha)
			var rot_diff := angle_difference(node.rotation.y, r1)
			node.rotation.z = lerpf(node.rotation.z, clampf(-rot_diff * 0.65, -0.45, 0.45), rot_alpha)
		elif is_victim_possessed:
			node.rotation.x = -0.32
			node.rotation.z = sin(_sim_time * 42.0 + uid_f) * 0.18
		else:
			node.rotation.x = lerpf(node.rotation.x, lunge_pitch_add, rot_alpha)
			if is_flying or kind == 17 or kind == 22:
				var rot_diff := angle_difference(node.rotation.y, r1)
				var bank_gain := 0.70 if is_flying else 0.40
				node.rotation.z = lerpf(node.rotation.z, clampf(-rot_diff * bank_gain, -0.45, 0.45), rot_alpha)
			else:
				node.rotation.z = lerpf(node.rotation.z, 0.0, rot_alpha)
			# Hero Onijutsu dramatic scale-pulse on CastSlam (anim_id == 13)
			if kind == 15:
				if anim_id == 13:
					var slam_sc := 1.0 + 0.16 * absf(sin(_sim_time * 13.0))
					node.scale = Vector3.ONE * (base_sc * slam_sc)
				else:
					node.scale = node.scale.lerp(Vector3.ONE * base_sc, smooth_alpha)

		var hooks: Dictionary = rec["hooks"]
		var bone_hooks: Dictionary = rec.get("bone_hooks", {})
		var skel: Skeleton3D = rec["skeleton"]

		# Hero Tanzen: grounded neck-slice windup/decapitation, sword-carved wave tornado spin (NO static Torus ring!), & Blood of Mujin!
		if kind == 30 and not is_dead_anim:
			var is_windup: bool = (fl & FLAG_TANZEN_WINDUP) != 0
			var is_spin: bool = (fl & FLAG_TANZEN_SPINNING) != 0
			var is_blood: bool = (fl & FLAG_TANZEN_DEMON_BLOOD) != 0
			var t_helix := hooks.get("tanzen_water_helix", null) as Node3D
			if t_helix != null and is_instance_valid(t_helix):
				t_helix.rotate_y(delta * (11.5 if is_spin else 6.8))
			if is_windup:
				node.rotation.x = lerpf(node.rotation.x, 0.24, rot_alpha)
				node.position.y -= 0.14
			var was_spin: bool = bool(rec.get("tanzen_was_spin", false))
			rec["tanzen_was_spin"] = is_spin
			if is_spin:
				var syaw := wrapf(float(rec.get("tanzen_spin_yaw", node.rotation.y)) + delta * 13.5, -PI, PI)
				rec["tanzen_spin_yaw"] = syaw
				node.rotation.y = syaw
				node.rotation.z = lerpf(node.rotation.z, sin(_sim_time * 9.0 + uid_f) * 0.12, rot_alpha)
				# Extend right sword arm out horizontally so the single katana visibly carves the wave ring!
				var spin_pose_bones: Dictionary = rec.get("pose_bones", {})
				if skel != null and not spin_pose_bones.is_empty():
					var sp_eulers := {
						"chest": Vector3(0.08, 0.34, 0.0),
						"shoulder_R": Vector3(0.0, -0.35, -0.52),
						"arm_R": Vector3(0.0, -0.25, -1.12),
						"forearm_R": Vector3(0.14, 0.0, -0.15),
					}
					_apply_unit_additive_pose(rec, skel, spin_pose_bones, sp_eulers, 0.92)
				# Emit live curved crashing wave arcs & foam spray straight from the spinning katana tip!
				var arc_cd: float = float(rec.get("tanzen_spin_arc_cd", 0.0)) - delta
				if arc_cd <= 0.0:
					arc_cd = 0.045
					if vfx_manager != null:
						var tip_m := hooks.get("tanzen_blade_tip", null) as Node3D
						var tip_pos := tip_m.global_position if (tip_m != null and is_instance_valid(tip_m)) else (node.global_position + Vector3(cos(syaw) * 1.9, 1.05, sin(syaw) * 1.9))
						var tang_dir := Vector3(cos(syaw), 0.0, -sin(syaw)).normalized()
						vfx_manager.call("spawn_tanzen_sword_wave_arc", tip_pos, tang_dir, is_blood)
				rec["tanzen_spin_arc_cd"] = arc_cd
			elif was_spin and skel != null:
				_clear_unit_additive_pose(rec, skel)
			var w_gp := hooks.get("tanzen_water_particles", null) as GPUParticles3D
			if w_gp != null and is_instance_valid(w_gp) and bool(rec.get("tanzen_was_blood", false)) != is_blood:
				rec["tanzen_was_blood"] = is_blood
				var wpm_r := w_gp.process_material as ParticleProcessMaterial
				if wpm_r != null:
					wpm_r.color_ramp = hooks.get("tanzen_water_grad_blood" if is_blood else "tanzen_water_grad_blue", null) as GradientTexture1D
			var t_growths := hooks.get("tanzen_growths", null) as Node3D
			if t_growths != null and is_instance_valid(t_growths):
				t_growths.visible = is_blood
			var t_marks := hooks.get("tanzen_marks", null) as Node3D
			if t_marks != null and is_instance_valid(t_marks):
				t_marks.visible = is_blood
			var want_blood := 1.0 if is_blood else 0.0
			var b_blend := lerpf(float(rec.get("tanzen_blood_blend", want_blood)), want_blood, minf(1.0, delta * 5.5))
			rec["tanzen_blood_blend"] = b_blend
			var want_flare := 2.2 if (is_spin or anim_id == 22) else (1.5 if (anim_id == 4 or anim_id == 5 or is_windup) else 0.0)
			var s_flare := lerpf(float(rec.get("tanzen_flare", 0.0)), want_flare, minf(1.0, delta * 10.0))
			rec["tanzen_flare"] = s_flare
			var b_mats: Array = hooks.get("tanzen_blade_mats", [])
			for bm_v in b_mats:
				var bm_s := bm_v as ShaderMaterial
				if bm_s != null:
					bm_s.set_shader_parameter("blood_mode", b_blend)
					bm_s.set_shader_parameter("swing_flare", s_flare)
			var tmat := hooks.get("tanzen_blade_mat", null) as ShaderMaterial
			if tmat != null and b_mats.is_empty():
				tmat.set_shader_parameter("blood_mode", b_blend)
				tmat.set_shader_parameter("swing_flare", s_flare)
			var st_mats: Array = hooks.get("tanzen_steel_mats", [])
			var blade_tint := Color(0.86, 0.90, 0.96, 1.0).lerp(Color(0.92, 0.08, 0.14, 1.0), b_blend)
			for sm_v in st_mats:
				var sm_s := sm_v as ShaderMaterial
				if sm_s != null:
					sm_s.set_shader_parameter("albedo_tint", blade_tint)
					sm_s.set_shader_parameter("emission_tint", Color(1.0, 0.12, 0.18, 1.0))
					sm_s.set_shader_parameter("emission_strength", 2.6 * b_blend)
			var tlight := hooks.get("tanzen_light", null) as OmniLight3D
			if tlight != null and is_instance_valid(tlight):
				tlight.light_color = Color(0.18, 0.80, 1.0).lerp(Color(0.98, 0.14, 0.16), b_blend)
			var target_sc := base_sc * (1.07 if is_blood else 1.0)
			node.scale = node.scale.lerp(Vector3.ONE * target_sc, smooth_alpha)

		# Hero Yukihime: frost naginata flare + spinning spear frost helix
		if kind == 31 and not is_dead_anim:
			var yf_helix := hooks.get("yukihime_frost_helix", null) as Node3D
			if yf_helix != null and is_instance_valid(yf_helix):
				yf_helix.rotate_y(delta * 5.2)
			var y_flare_t := 2.0 if (anim_id == 4 or anim_id == 5 or anim_id == 13 or anim_id == 14) else 0.0
			var y_flare := lerpf(float(rec.get("yuki_flare", 0.0)), y_flare_t, minf(1.0, delta * 10.0))
			rec["yuki_flare"] = y_flare
			var ymat := hooks.get("yukihime_blade_mat", null) as ShaderMaterial
			if ymat != null:
				ymat.set_shader_parameter("swing_flare", y_flare)

		# Trojan Ram Bomb Cart: hide completely if detonated, roll wheels smoothly, animate breathing/moving rams, & emit ambient bleats
		if kind == 32:
			if bool(rec.get("cart_exploded", false)):
				node.visible = false
			else:
				var cart_moving := (not is_dead_anim) and (was_moving or v_horiz > 0.15)
				if cart_moving:
					var w_ang := float(rec.get("cart_wheel_ang", 0.0)) - eff_vel * delta / 0.50
					rec["cart_wheel_ang"] = wrapf(w_ang, -TAU, TAU)
					for wv in (hooks.get("cart_wheels", []) as Array):
						if wv is Node3D and is_instance_valid(wv):
							(wv as Node3D).rotation.x = w_ang
				# Living, breathing, head-turning & tail-wagging rams inside the wagon bed!
				if not is_dead_anim and node.visible:
					var r_t := float(rec.get("ram_anim_t", 0.0)) + delta
					rec["ram_anim_t"] = r_t
					var move_jostle := 1.0 if cart_moving else 0.0
					for re_v in (hooks.get("cart_rams", []) as Array):
						if not (re_v is Dictionary):
							continue
						var re: Dictionary = re_v as Dictionary
						var r_skel := re.get("skel", null) as Skeleton3D
						if r_skel == null or not is_instance_valid(r_skel):
							continue
						var ph := float(re["phase"])
						var breath := sin(r_t * 2.45 + ph)
						var look_yaw := sin(r_t * 1.15 + ph * 1.7) * 0.32 + sin(r_t * 0.48 + ph) * 0.18
						var look_pitch := sin(r_t * 1.72 + ph * 0.9) * 0.18 + breath * 0.06
						var jostle_y := sin(r_t * 9.5 + ph) * 0.025 * move_jostle
						var b_root: int = int(re["b_root"])
						if b_root >= 0:
							r_skel.set_bone_pose_position(b_root, (re["rest_root_pos"] as Vector3) + Vector3(0.0, breath * 0.018 + jostle_y, 0.0))
							r_skel.set_bone_pose_scale(b_root, Vector3(1.0 + breath * 0.055, 1.0 + breath * 0.045, 1.0 + breath * 0.032))
						var b_front: int = int(re["b_front"])
						if b_front >= 0:
							r_skel.set_bone_pose_scale(b_front, Vector3(1.0 + breath * 0.065, 1.0 + breath * 0.055, 1.0 + breath * 0.035))
							r_skel.set_bone_pose_rotation(b_front, (re["rest_front_rot"] as Quaternion) * Quaternion.from_euler(Vector3(breath * 0.045, 0.0, sin(r_t * 1.6 + ph) * 0.04)))
						var b_rear: int = int(re["b_rear"])
						if b_rear >= 0:
							r_skel.set_bone_pose_scale(b_rear, Vector3(1.0 + breath * 0.048, 1.0 + breath * 0.038, 1.0 + breath * 0.025))
						var b_neck: int = int(re["b_neck"])
						if b_neck >= 0:
							r_skel.set_bone_pose_rotation(b_neck, (re["rest_neck_rot"] as Quaternion) * Quaternion.from_euler(Vector3(look_pitch * 0.55, look_yaw * 0.55, 0.0)))
						var b_head: int = int(re["b_head"])
						if b_head >= 0:
							r_skel.set_bone_pose_rotation(b_head, (re["rest_head_rot"] as Quaternion) * Quaternion.from_euler(Vector3(look_pitch, look_yaw, sin(r_t * 2.1 + ph) * 0.11)))
						var b_tail: int = int(re["b_tail"])
						if b_tail >= 0:
							var wag := sin(r_t * 7.8 + ph * 2.3) * 0.42
							r_skel.set_bone_pose_rotation(b_tail, (re["rest_tail_rot"] as Quaternion) * Quaternion.from_euler(Vector3(0.08, wag, wag * 0.5)))
				if not is_dead_anim and node.visible and sm != null and sm.has_method("play"):
					var bleat_cd := float(rec.get("bleat_cd", randf_range(3.5, 8.5))) - delta
					if bleat_cd <= 0.0:
						bleat_cd = randf_range(6.5, 12.5)
						if node.position.distance_squared_to(focus_pos) <= 1156.0: # <= 34m
							sm.play("sheep_bleat", -11.0, 0.08, 4500)
					rec["bleat_cd"] = bleat_cd

		# Ozutsu Siege Trebuchet: 4 rolling wheels, boulder, live crew soldiers & jitter-free single-shot scrub!
		if kind == 9:
			_update_ozutsu_crew_and_wheels(rec, hooks, anim_id, was_moving, eff_vel, v_horiz, float(rec.get("attack_progress", 0.0)), delta)

		# Demon Jorogumo smooth progressive maiden <-> giant spider metamorphosis (60+ FPS)
		if kind == 19:
			var target_morph := 1.0 if (fl & FLAG_JOROGUMO_MUTATED) != 0 else 0.0
			var cur_morph := float(rec.get("joro_morph", target_morph))
			var next_morph := cur_morph + (target_morph - cur_morph) * minf(1.0, delta * 3.8)
			rec["joro_morph"] = next_morph
			var show_maiden := next_morph < 0.35
			var show_spider := next_morph >= 0.20
			_set_hook_array_visible(hooks, "Jorogumo_MaidenSkirt", show_maiden)
			_set_hook_array_visible(hooks, "joro_biwa_nodes", show_maiden)
			if hooks.has("Jorogumo_SpiderParts"):
				var spider_sc := clampf((next_morph - 0.20) / 0.80, 0.15, 1.0)
				var sp_entry: Variant = hooks["Jorogumo_SpiderParts"]
				if sp_entry is Array:
					for sn_var in sp_entry:
						if sn_var is Node3D:
							var sn := sn_var as Node3D
							sn.visible = show_spider
							sn.scale = Vector3.ONE * spider_sc
				elif sp_entry is Node3D:
					var sn := sp_entry as Node3D
					sn.visible = show_spider
					sn.scale = Vector3.ONE * spider_sc
			node.scale = Vector3.ONE * (base_sc * (1.0 + 0.52 * next_morph))

		# Possessed Host haunting orbiting twin-ring phantom sigil
		if (fl & FLAG_POSSESSED) != 0 and hooks.has("possess_halo"):
			var phalo := hooks["possess_halo"] as Node3D
			if phalo != null and phalo.visible:
				phalo.position = Vector3(0.0, 2.15 + sin(_sim_time * 4.2 + uid_f) * 0.12, -0.10)
				phalo.rotation = Vector3(
					0.36 + sin(_sim_time * 2.4 + uid_f) * 0.10,
					_sim_time * 3.1 + uid_f,
					_sim_time * 1.4
				)

		# Hero Dzumamoto SolarHalo & OrbRing continuous spin (supports BOTH Skeleton3D bones & Node3D!)
		if kind == 16:
			if hooks.has("SolarHalo"):
				(hooks["SolarHalo"] as Node3D).rotate_z(delta * 1.5)
			elif skel != null and bone_hooks.has("SolarHalo"):
				var sh_info: Dictionary = bone_hooks["SolarHalo"]
				var sh_q: Quaternion = (sh_info["rest_rot"] as Quaternion) * Quaternion(Vector3.FORWARD, _sim_time * 1.5 + uid_f)
				skel.set_bone_pose_rotation(int(sh_info["idx"]), sh_q)
			if hooks.has("OrbRing"):
				(hooks["OrbRing"] as Node3D).rotate_y(delta * 2.4)
			elif skel != null and bone_hooks.has("OrbRing"):
				var or_info: Dictionary = bone_hooks["OrbRing"]
				var or_q: Quaternion = (or_info["rest_rot"] as Quaternion) * Quaternion(Vector3.UP, _sim_time * 2.4 + uid_f)
				skel.set_bone_pose_rotation(int(or_info["idx"]), or_q)
			if hooks.has("mandala") and (hooks["mandala"] as Node3D).visible:
				(hooks["mandala"] as Node3D).rotate_y(delta * 0.9)

		# Animate Sacred Amaterasu Barrier Dome (Skill 2) & Orbiting Harmony Orbs Crown (Skill 1) on EVERY buffed ally!
		if hooks.has("invuln_dome"):
			var idome: Node3D = hooks["invuln_dome"] as Node3D
			if idome != null and is_instance_valid(idome) and idome.visible:
				var ring_n := idome.get_node_or_null("AegisHaloRing") as Node3D
				if ring_n != null:
					ring_n.rotate_y(delta * 1.85)
				var base_dsc: float = float(idome.get_meta("base_scale", 1.0))
				var dpulse := 1.0 + 0.025 * sin(_sim_time * 4.5 + uid_f)
				idome.scale = Vector3.ONE * (base_dsc * dpulse)
		if hooks.has("harmony_orbs"):
			var horbs: Node3D = hooks["harmony_orbs"] as Node3D
			if horbs != null and is_instance_valid(horbs) and horbs.visible:
				horbs.rotate_y(delta * 2.8)
				var base_oy: float = float(horbs.get_meta("base_y", 2.25))
				horbs.position.y = base_oy + sin(_sim_time * 3.4 + uid_f) * 0.08

		# Spin Onijutsu's Hinokami Kagura spiraling fire ribbons continuously around the odachi!
		if kind == 15 and hooks.has("hinokami_helix"):
			var hh: Node3D = hooks["hinokami_helix"] as Node3D
			if hh != null and is_instance_valid(hh):
				hh.rotate_y(delta * 5.6)

		# Visceral 3-Stage Demon Devour / Swallow Animation:
		# - Hero Onijutsu (kind == 15) swallows exclusively on 3rd skill CastDevour (anim_id == 15)
		# - Regular Demons (18..21) swallow strictly ONE freshly slain fighter after a kill (anim_id == 20 Eat)
		var dev_vic_id: int = int(rec.get("devour_victim_id", -1))
		var dev_prog: float = clampf(float(rec.get("devour_progress", 0.0)), 0.0, 1.0)
		var is_hero_devour := (not is_dead_anim) and (kind == 15 and (anim_id == 15 or dev_vic_id >= 0))
		var is_demon_feast := (not is_dead_anim) and (kind >= 18 and kind <= 21 and (anim_id == 20 or dev_vic_id >= 0))
		if is_hero_devour or is_demon_feast:
			_animate_demon_swallow_sequence(rec, node, skel, hooks, bone_hooks, kind, base_sc, uid_f, dev_vic_id, dev_prog, is_hero_devour, delta)
		else:
			rec["devour_has_start"] = false
			rec["devour_burst_fired"] = false
			if hooks.has("devour_maw"):
				var dm_hide: Node3D = hooks["devour_maw"] as Node3D
				if dm_hide != null and is_instance_valid(dm_hide):
					dm_hide.visible = false

		# Demon Akuryo orbiting SoulOrbit bone
		if kind == 18 and skel != null and bone_hooks.has("SoulOrbit"):
			var so_info: Dictionary = bone_hooks["SoulOrbit"]
			skel.set_bone_pose_rotation(int(so_info["idx"]), (so_info["rest_rot"] as Quaternion) * Quaternion(Vector3.UP, _sim_time * 2.8 + uid_f))

		# Demon Ondeko silky-smooth MonRing rotation (accumulated phase -> ZERO stutter!) + soundwave pulse
		if kind == 20:
			var is_spinning := (fl & FLAG_ONDEKO_SPINNING) != 0 or anim_id == 21
			if skel != null and bone_hooks.has("MonRing"):
				var mr_info: Dictionary = bone_hooks["MonRing"]
				var spin_spd := 7.2 if is_spinning else 1.75
				var mr_ang := float(rec.get("monring_angle", uid_f)) + delta * spin_spd
				rec["monring_angle"] = mr_ang
				skel.set_bone_pose_rotation(int(mr_info["idx"]), (mr_info["rest_rot"] as Quaternion) * Quaternion(Vector3.FORWARD, mr_ang))
			if is_spinning:
				node.rotate_y(delta * 9.5)
				var drum_beat := 1.0 + 0.12 * absf(sin(_sim_time * 16.0 + uid_f))
				node.scale = Vector3.ONE * (base_sc * drum_beat)
				var ocd := float(rec.get("ondeko_pulse_cd", 0.0)) - delta
				if ocd <= 0.0:
					ocd = 0.42
					if vfx_manager != null:
						vfx_manager.spawn_ondeko_pulse(node.position)
				rec["ondeko_pulse_cd"] = ocd
			else:
				node.scale = node.scale.lerp(Vector3.ONE * base_sc, smooth_alpha)

		# Entranced Dancing Victim festival groove pose + spin + continuous glowing soul-drain stream into Demon Ondeko!
		if is_dancing_trance:
			node.rotate_y(delta * 4.4)
			node.rotation.z = lerpf(node.rotation.z, sin(_sim_time * 7.5 + uid_f) * 0.16, rot_alpha)
			if skel != null:
				var d_bones: Dictionary = rec.get("pose_bones", {})
				if not d_bones.is_empty():
					var beat := sin(_sim_time * 9.5 + uid_f)
					var sw := cos(_sim_time * 4.75 + uid_f)
					var d_eulers := {
						"hip": Vector3(0.06 * absf(beat), sw * 0.22, sw * 0.14),
						"spine": Vector3(0.08 * beat, sw * 0.18, -sw * 0.10),
						"chest": Vector3(0.10 * absf(beat), -sw * 0.26, sw * 0.12),
						"head": Vector3(0.12 * beat, sw * 0.28, -sw * 0.14),
						"arm_R": Vector3(-0.78 + beat * 0.36, 0.28 * sw, 0.62 + beat * 0.22),
						"forearm_R": Vector3(-0.62 + beat * 0.28, 0.0, -0.25),
						"arm_L": Vector3(-0.78 - beat * 0.36, -0.28 * sw, -0.62 - beat * 0.22),
						"forearm_L": Vector3(-0.62 - beat * 0.28, 0.0, 0.25),
					}
					_apply_unit_additive_pose(rec, skel, d_bones, d_eulers, 1.0)
			var drainer_id: int = int(rec.get("dance_drained_by", -1))
			if drainer_id >= 0 and _unit_pool.has(drainer_id) and vfx_manager != null:
				var dcd := float(rec.get("dance_beam_cd", 0.0)) - delta
				if dcd <= 0.0:
					dcd = 0.24
					var drec: Dictionary = _unit_pool[drainer_id]
					var dnode: Node3D = drec.get("node", null) as Node3D
					var dst_p: Vector3 = dnode.position if (dnode != null and dnode.visible) else (drec["target_pos"] as Vector3)
					vfx_manager.spawn_possess_beam(
						node.position + Vector3(0.0, 1.15, 0.0),
						dst_p + Vector3(0.0, 1.45, 0.0)
					)
				rec["dance_beam_cd"] = dcd
		elif is_captive_tied:
			# Bound hostage gentle distressed struggle against ropes
			node.rotation.z = sin(_sim_time * 4.2 + uid_f) * 0.075
		elif anim_id == 22 and kind != 30: # Suuiba forward leaping predator pitch (Tanzen never leaps on decapitate)
			node.rotation.x = 0.42

		if skel != null and bool(rec.get("decapitated", false)):
			var h_idx_live := skel.find_bone("Head")
			if h_idx_live < 0:
				h_idx_live = skel.find_bone("head")
			if h_idx_live >= 0:
				skel.set_bone_pose_scale(h_idx_live, Vector3(0.01, 0.01, 0.01))

		# Squad Commander fluttering cloth Sashimono breeze wave
		if hooks.has("sashimono_banner"):
			var sb_node := hooks["sashimono_banner"] as Node3D
			if sb_node != null and sb_node.visible:
				var cloth_n := sb_node.get_node_or_null("BannerCloth") as Node3D
				if cloth_n != null:
					cloth_n.rotation.y = sin(_sim_time * 6.5 + uid_f) * 0.20

		# Visually distinct 3D Skeletal Stance Poses (Defensive Block / Aggressive Ready / Stand Ground At Ease),
		# Authentic Kyudo Bow-Draw & Release on ALL Archers, Bound Captive Pinning, & Villager Work Poses!
		if skel != null and is_captive_tied:
			_set_archer_kyudo_rig_visible(rec, hooks, false)
			var c_bones: Dictionary = rec.get("pose_bones", {})
			if not c_bones.is_empty():
				var struggle := sin(_sim_time * 4.4 + uid_f)
				var head_shake := sin(_sim_time * 3.1 + uid_f * 1.7)
				var c_eulers := {
					"spine": Vector3(-0.08 + struggle * 0.04, struggle * 0.06, 0.0),
					"chest": Vector3(-0.10, -struggle * 0.04, 0.0),
					"head": Vector3(0.18, head_shake * 0.34, head_shake * 0.10),
					"arm_R": Vector3(0.52, -0.45, -0.32),
					"forearm_R": Vector3(-0.42, -0.35, 0.0),
					"arm_L": Vector3(0.52, 0.45, 0.32),
					"forearm_L": Vector3(-0.42, 0.35, 0.0),
				}
				_apply_unit_additive_pose(rec, skel, c_bones, c_eulers, 1.0)
		elif anim_id == 23: # Dead unit — keep skeleton modifier 100% off and hide bow rigs so corpses lie cleanly flat!
			_set_archer_kyudo_rig_visible(rec, hooks, false)
			if skel != null and not (rec.get("pose_last_written", {}) as Dictionary).is_empty():
				_clear_unit_additive_pose(rec, skel)
		elif skel != null and kind == 11 and not is_dancing_trance and not is_victim_possessed and _animate_akazonae_bomb_throw(rec, node, skel, hooks, anim_id, uid_f, delta):
			pass
		elif skel != null and (kind == 3 or kind == 17) and (is_dancing_trance or is_victim_possessed):
			_set_archer_kyudo_rig_visible(rec, hooks, false)
		elif skel != null and (kind == 3 or kind == 17) and not is_dancing_trance and not is_victim_possessed:
			_animate_archer_kyudo_draw(rec, node, skel, hooks, kind, anim_id, fl, was_moving, uid_f, delta)
		elif skel != null and not is_captive_tied and not is_dancing_trance and not is_victim_possessed and kind != 15 and kind != 16 and kind != 18 and kind != 19 and kind != 20 and kind != 21 and kind != 22 and kind != 26 and kind != 30 and kind != 31 and kind != 32:
			var pose_bones: Dictionary = rec.get("pose_bones", {})
			if not pose_bones.is_empty():
				var is_villager_rig := (kind == 0 or kind == 25 or kind == 29)
				if is_villager_rig:
					var want_work := (anim_id == 9 or anim_id == 10)
					var w_blend: float = lerpf(float(rec.get("work_pose_blend", 0.0)), 1.0 if want_work else 0.0, minf(1.0, delta * 8.5))
					rec["work_pose_blend"] = w_blend
					if want_work:
						rec["work_pose_mode"] = anim_id
					var w_mode: int = int(rec.get("work_pose_mode", 0))
					if w_blend > 0.004 and (w_mode == 9 or w_mode == 10):
						var wt := _sim_time + uid_f * 1.37
						var w_eulers: Dictionary
						if w_mode == 9: # Forage — forward stoop + lowered arms reaching DOWN into berry bush branches!
							w_eulers = {
								"spine": Vector3(0.36 + 0.06 * sin(wt * 3.8), 0.0, 0.0),
								"chest": Vector3(0.22, 0.0, 0.0),
								"head": Vector3(0.12, 0.0, 0.0),
								"arm_R": Vector3(-0.36 + 0.14 * sin(wt * 5.2), 0.16, 0.0),
								"forearm_R": Vector3(-0.24 + 0.14 * cos(wt * 5.2), 0.14, 0.0),
								"arm_L": Vector3(-0.32 - 0.14 * sin(wt * 5.2), -0.16, 0.0),
								"forearm_L": Vector3(-0.22, -0.12, 0.0),
							}
						else: # Butcher — kneeling/low stoop carving venison off fallen deer carcass
							w_eulers = {
								"spine": Vector3(0.56, 0.0, 0.0),
								"chest": Vector3(0.28, 0.0, 0.0),
								"head": Vector3(0.16, 0.0, 0.0),
								"arm_R": Vector3(-0.98 + 0.30 * sin(wt * 7.2), 0.22, 0.0),
								"forearm_R": Vector3(-0.52, 0.18, 0.0),
								"arm_L": Vector3(-0.86, -0.18, 0.0),
							}
						_apply_unit_additive_pose(rec, skel, pose_bones, w_eulers, w_blend)
					elif not (rec.get("pose_last_written", {}) as Dictionary).is_empty():
						_clear_unit_additive_pose(rec, skel)
				else:
					# Dedicated Palm-Center Analytic 2-Bone IK Weapon Grips + Attack/Idle Hip-Spine Stabilizer:
					# 1 = katana (Samurai 2, Daimyo 8, Tokugawa Hatamoto 12)
					# 2 = polearm (Ashigaru 1 yari+shield, Sohei 6 naginata, Uesugi Yamabushi 14 shakujo)
					# 3 = arquebus (Teppo 7, Oda Tanegashima 10 — horizontal aim across Idle/Walk/Run/Attack!)
					# 4 = dual_blade (Shinobi 5, Iga Jonin 13)
					# 5 = cavalry (Kiba Cavalry 4, Takeda Akazonae 11, Shumon Rider 28)
					var g_mode: int = 0
					if kind in [2, 8, 12]:
						g_mode = 1
					elif kind in [1, 6, 14]:
						g_mode = 2
					elif kind in [7, 10]:
						g_mode = 3
					elif kind in [5, 13]:
						g_mode = 4
					elif kind in [4, 11, 28]:
						g_mode = 5

					var is_def := (fl & FLAG_STANCE_DEFENSIVE) != 0
					var is_stand := (not is_def) and ((fl & FLAG_STANCE_STAND_GROUND) != 0)
					var is_agg := (not is_def) and (not is_stand)
					var sw_alpha := minf(1.0, delta * 8.5)
					var def_w: float = lerpf(float(rec.get("stance_w_def", 0.0)), 1.0 if is_def else 0.0, sw_alpha)
					var stand_w: float = lerpf(float(rec.get("stance_w_stand", 0.0)), 1.0 if is_stand else 0.0, sw_alpha)
					var agg_w: float = lerpf(float(rec.get("stance_w_agg", 1.0)), 1.0 if is_agg else 0.0, sw_alpha)
					var w_sum := def_w + stand_w + agg_w
					if w_sum > 0.001:
						def_w /= w_sum
						stand_w /= w_sum
						agg_w /= w_sum
					rec["stance_w_def"] = def_w
					rec["stance_w_stand"] = stand_w
					rec["stance_w_agg"] = agg_w

					var is_atk_anim := (anim_id == 4 or anim_id == 5)
					var want_grip := false
					if g_mode == 3:
						# Arquebus gunners aim horizontally forward across Idle, Walk, Run, AND Attack!
						want_grip = (anim_id == 0 or anim_id == 1 or anim_id == 2 or is_atk_anim)
					elif g_mode > 0:
						# Melee / polearm / dual-blade / cavalry lock palms cleanly during Idle, Walk, Run; release for NLA strike clips!
						want_grip = (anim_id == 0 or anim_id == 1 or anim_id == 2)

					var want_stab: float = 0.0
					if is_atk_anim:
						want_stab = 1.0
					elif g_mode == 3 and anim_id == 0:
						want_stab = 1.0
					elif g_mode in [1, 2, 4] and anim_id == 0:
						want_stab = 0.65

					var g_blend: float = lerpf(float(rec.get("stance_blend", 0.0)), 1.0 if want_grip else 0.0, minf(1.0, delta * 12.0))
					var s_stab: float = lerpf(float(rec.get("atk_stab_blend", 0.0)), want_stab, minf(1.0, delta * 14.0))
					rec["stance_blend"] = g_blend
					rec["atk_stab_blend"] = s_stab

					var smod: SkeletonModifier3D = rec.get("stance_mod", null) as SkeletonModifier3D
					if smod != null and is_instance_valid(smod):
						if (g_mode > 0 and g_blend > 0.004) or s_stab > 0.004:
							smod.set("attack_stabilize_weight", s_stab)
							smod.set("grip_mode", g_mode if g_blend > 0.004 else 0)
							smod.set("grip_weight", g_blend if g_mode > 0 else 0.0)
							smod.set("grip_has_shield", kind == 1)
							smod.set("grip_polearm_pure_z", kind in [6, 14])
							smod.set("grip_weapon_scale", float(rec.get("weapon_scale", 1.0)))
							smod.set("grip_aiming", g_mode == 3 and is_atk_anim)
							smod.set("katana_ik_enabled", g_mode == 1 and g_blend > 0.004)
							smod.set("katana_ik_weight", g_blend if g_mode == 1 else 0.0)
							smod.set("katana_w_agg", agg_w)
							smod.set("katana_w_def", def_w)
							smod.set("katana_w_stand", stand_w)
							var is_katana_moving: bool = (was_moving or anim_id == 1 or anim_id == 2)
							var k_run_blend: float = lerpf(float(rec.get("katana_run_blend", 0.0)), 1.0 if is_katana_moving else 0.0, minf(1.0, delta * 10.0))
							rec["katana_run_blend"] = k_run_blend
							smod.set("katana_moving", is_katana_moving)
							smod.set("katana_run_blend", k_run_blend)
							smod.set("katana_walk_phase", _sim_time * (8.6 if anim_id == 2 else 6.0) + uid_f * 1.7)
							smod.set("kyudo_ik_enabled", false)
							smod.set("pose_weight", 0.0)
							rec["pose_last_written"] = { "active": true }
						elif not (rec.get("pose_last_written", {}) as Dictionary).is_empty():
							_clear_unit_additive_pose(rec, skel)
		elif skel != null and not (rec.get("pose_last_written", {}) as Dictionary).is_empty():
			_clear_unit_additive_pose(rec, skel)

	# Guarantee dynamic Sengoku Battle BGM triggers & stays active whenever local units are fighting!
	if local_unit_fighting and sm != null and sm.has_method("notify_combat_event"):
		var now_cm := Time.get_ticks_msec()
		if now_cm - int(get_meta("_last_combat_bgm_pulse", 0)) >= 850:
			set_meta("_last_combat_bgm_pulse", now_cm)
			sm.call("notify_combat_event", 2)

	# Smooth 60-144 FPS Projectile flight interpolation & construction hammer recoil decay
	_interpolate_projectiles(interp_t)
	if not _bldg_hammer_jolts.is_empty():
		var expired_j: Array[int] = []
		for j_bid in _bldg_hammer_jolts.keys():
			var nv: float = maxf(0.0, float(_bldg_hammer_jolts[j_bid]) - delta * 6.5)
			if nv <= 0.005:
				expired_j.append(int(j_bid))
			else:
				_bldg_hammer_jolts[j_bid] = nv
		for eb in expired_j:
			_bldg_hammer_jolts.erase(eb)

	# Smooth Castle Gate door opening (GateDoor_L / GateDoor_R ±1.32 rad)
	for rec in _bldg_pool.values():
		var gl: Node3D = rec["gate_l"]
		var gr: Node3D = rec["gate_r"]
		if gl != null or gr != null:
			var target_ang := 1.32 if bool(rec["gate_open"]) else 0.0
			var cur_ang: float = lerpf(float(rec["gate_angle"]), target_ang, 1.0 - exp(-7.5 * delta))
			rec["gate_angle"] = cur_ang
			if gl != null:
				gl.rotation.y = cur_ang
			if gr != null:
				gr.rotation.y = -cur_ang

	# Smooth tick-to-tick Animal & Yokai interpolation (with agile quadruped stride hysteresis & wolf bite lunge!)
	for rec in _animal_pool.values():
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		if bool(rec.get("dead", false)):
			var dp: Vector3 = rec["target_pos"]
			var akind: int = int(rec.get("kind", 7))
			# Seat fallen animal carcass flush on the earth!
			# animal_deer Death clip lifts Pelvis bone from 0.88m -> 1.539m (sign-flipped Blender Z->Y export),
			# so dynamically track Pelvis bone height to smoothly lower the deer's flank onto ground_y + 0.18m!
			var ground_y := sample_terrain_height(dp.x, dp.z)
			var tgt_y := ground_y - (1.36 if akind == 7 else (0.42 if akind == 14 else 0.20))
			if akind == 7:
				var dskel: Skeleton3D = rec.get("skeleton", null)
				if dskel != null and is_instance_valid(dskel):
					var pidx: int = int(rec.get("pelvis_idx", -2))
					if pidx == -2:
						pidx = dskel.find_bone("Pelvis")
						rec["pelvis_idx"] = pidx
					if pidx >= 0:
						var pelvis_h: float = dskel.get_bone_global_pose(pidx).origin.y * node.scale.y
						var fall_t: float = clampf((pelvis_h - 0.88) / 0.659, 0.0, 1.0)
						var desired_flank_h: float = lerpf(0.88, 0.18, fall_t)
						tgt_y = ground_y + desired_flank_h - pelvis_h
				# Keep carcass PickCollider aligned on the visible grounded body so hovering/clicking hits cleanly!
				var dpc := node.get_node_or_null("PickCollider") as Node3D
				if dpc != null:
					dpc.position.y = (ground_y + 0.28) - tgt_y - 0.88
			node.position = Vector3(dp.x, lerpf(node.position.y, tgt_y, smooth_alpha), dp.z)
			rec["loco_moving"] = false
			rec["vel_horiz"] = 0.0
			continue
		var ap0: Vector3 = rec.get("prev_sim_pos", rec["target_pos"])
		var ap1: Vector3 = rec["target_pos"]
		var atgt: Vector3 = ap1 if ap0.distance_squared_to(ap1) > 36.0 else ap0.lerp(ap1, interp_t)

		var alunge: float = float(rec.get("lunge_t", 0.0))
		if alunge > 0.0:
			alunge = maxf(0.0, alunge - delta * 5.2)
			rec["lunge_t"] = alunge
			var lunge_fwd := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
			atgt += lunge_fwd * (sin(alunge * PI) * 0.22)

		var prev_awp: Vector3 = rec.get("prev_world_pos", node.position)
		node.position = Vector3(atgt.x, lerpf(node.position.y, atgt.y, smooth_alpha), atgt.z)
		var av_inst := Vector2(node.position.x - prev_awp.x, node.position.z - prev_awp.z).length() * inv_dt
		var av_h := lerpf(float(rec.get("vel_horiz", 0.0)), clampf(av_inst, 0.0, 14.0), 1.0 - exp(-12.0 * delta))
		rec["vel_horiz"] = av_h
		rec["prev_world_pos"] = node.position

		var a_anim: int = int(rec.get("anim", 0))
		var a_eff_vel := maxf(av_h, float(rec.get("move_speed", 0.0)))
		var a_moving: bool = bool(rec.get("loco_moving", false))
		var a_hold: float = float(rec.get("idle_hold_timer", 0.0))
		if a_anim == 1 or a_anim == 2 or a_eff_vel > 0.45:
			a_moving = true
			a_hold = 0.0
		elif a_eff_vel < 0.20:
			a_hold += delta
			if a_hold >= 0.16:
				a_moving = false
		rec["loco_moving"] = a_moving
		rec["idle_hold_timer"] = a_hold

		var aap: AnimationPlayer = rec.get("anim_player", null)
		if aap != null and not bool(rec.get("anim_paused", false)):
			var aclip: String = str(rec.get("last_clip", ""))
			if aclip == "Walk" or aclip == "Run":
				var tspd := _compute_animal_speed_scale(aap, aclip, a_eff_vel, int(rec.get("kind", 7)))
				aap.speed_scale = lerpf(aap.speed_scale, tspd, 1.0 - exp(-9.0 * delta))

		var ar0: float = float(rec.get("prev_sim_rot", rec["target_rot"]))
		var ar1: float = float(rec["target_rot"])
		node.rotation.y = lerp_angle(node.rotation.y, lerp_angle(ar0, ar1, interp_t), rot_alpha)


func _spawn_dust_puff(pos: Vector3, scale_mul: float = 0.85) -> void:
	if _dust_puffs.size() >= 96:
		return
	_dust_puffs.append({
		"pos": pos + Vector3(randf_range(-0.18, 0.18), 0.12, randf_range(-0.18, 0.18)),
		"vel": Vector3(randf_range(-0.35, 0.35), randf_range(0.45, 0.85), randf_range(-0.35, 0.35)),
		"age": 0.0,
		"max_age": randf_range(0.45, 0.72),
		"scale": scale_mul,
	})


func _update_building_rally_flag() -> void:
	if _rally_flag_root == null:
		return
	var show_flag := false
	var bpos := Vector3.ZERO
	var rpos := Vector3.ZERO
	var fcol := Color(0.28, 0.94, 0.64)
	if selected_building_id >= 0 and _bldg_pool.has(selected_building_id):
		var brec: Dictionary = _bldg_pool[selected_building_id]
		var bteam := int(brec.get("team", -1))
		var bkind := int(brec.get("kind", -1))
		var has_rally := bool(brec.get("has_rally", false))
		var can_rally := bkind in [0, 6, 7, 8, 10, 15, 16, 17, 18]
		if bteam == local_team and has_rally and can_rally:
			bpos = brec.get("pos", Vector3.ZERO) as Vector3
			var rx := float(brec.get("rally_x", bpos.x))
			var rz := float(brec.get("rally_z", bpos.z))
			var ry := sample_terrain_height(rx, rz)
			rpos = Vector3(rx, ry, rz)
			var rk := int(brec.get("rally_kind", 0))
			if rk == 1:
				fcol = Color(0.32, 0.96, 0.56) # Resource gather jade
			elif rk == 2:
				fcol = Color(1.0, 0.84, 0.28) # Building / Farm gold
			elif rk == 3:
				fcol = Color(1.0, 0.58, 0.22) # Hunt amber
			elif rk == 4:
				fcol = Color(1.0, 0.32, 0.26) # Unit combat crimson
			else:
				fcol = get_team_color(bteam).lerp(Color(0.36, 0.96, 0.72), 0.52)
			show_flag = true

	_rally_flag_root.visible = show_flag
	if not show_flag:
		for dmi in _rally_dots:
			if is_instance_valid(dmi):
				dmi.visible = false
		return

	_rally_flag_root.position = rpos
	# Gentle Japanese Nobori breeze flutter!
	if _rally_flag_cloth != null:
		_rally_flag_cloth.rotation.y = sin(_sim_time * 4.4) * 0.22
		_rally_flag_cloth.rotation.z = sin(_sim_time * 3.1) * 0.06
	if _rally_flag_mat != null:
		_rally_flag_mat.albedo_color = Color(fcol.r, fcol.g, fcol.b, 0.96)
		_rally_flag_mat.emission = fcol
	if _rally_ring_mat != null:
		var pulse := 0.72 + 0.28 * sin(_sim_time * 4.8)
		_rally_ring_mat.albedo_color = Color(fcol.r, fcol.g, fcol.b, 0.88 * pulse)
		_rally_ring_mat.emission = fcol
	if _rally_dot_mat != null:
		_rally_dot_mat.albedo_color = Color(fcol.r, fcol.g, fcol.b, 0.86)
		_rally_dot_mat.emission = fcol

	# Animated marching dots flowing from building door -> rally point flag!
	var n_dots := _rally_dots.size()
	var dist_xz := Vector2(rpos.x - bpos.x, rpos.z - bpos.z).length()
	var flow_off := fmod(_sim_time * 0.45, 1.0)
	for i in range(n_dots):
		var dmi := _rally_dots[i]
		if not is_instance_valid(dmi):
			continue
		if dist_xz < 1.2:
			dmi.visible = false
			continue
		var t := fmod((float(i) + flow_off) / float(n_dots), 1.0)
		var dx := lerpf(bpos.x, rpos.x, t)
		var dz := lerpf(bpos.z, rpos.z, t)
		var arc_h := sin(t * PI) * clampf(dist_xz * 0.08, 0.4, 2.2) + 0.28
		var dy := sample_terrain_height(dx, dz) + arc_h
		dmi.position = Vector3(dx, dy, dz)
		var sc := lerpf(0.65, 1.15, sin(t * PI))
		dmi.scale = Vector3.ONE * sc
		dmi.visible = true


func _update_living_world(delta: float) -> void:
	var gs_lw := get_node_or_null("/root/GameSettings")
	var reveal_all_lw: bool = bool(gs_lw.reveal_map) if gs_lw != null else false

	# 1. Organic candle-flame flicker on Stone Lanterns (strictly hidden inside unexplored Fog of War!)
	for i in range(_lantern_lights.size()):
		var omni := _lantern_lights[i]
		if not is_instance_valid(omni):
			continue
		var lp_w := omni.global_position
		var l_exp := reveal_all_lw or _is_world_pos_explored_fog(lp_w.x, lp_w.z)
		var flk := 1.0 + 0.14 * sin(_sim_time * 7.2 + float(i) * 2.1) + 0.08 * sin(_sim_time * 13.7 + float(i) * 4.3)
		var e := _lantern_base_energy * flk
		omni.light_energy = e
		omni.visible = l_exp and (_lantern_base_energy > 0.25)
		var lparent := omni.get_parent()
		if lparent is Node3D:
			(lparent as Node3D).visible = l_exp
	for i in range(_lantern_mats.size()):
		var lmat := _lantern_mats[i]
		if lmat != null:
			var flk := 1.0 + 0.16 * sin(_sim_time * 8.4 + float(i) * 1.9)
			lmat.set_shader_parameter("emission_strength", (1.2 + _lantern_base_energy * 0.75) * flk)

	# 1b. Update 3D Japanese Nobori Rally Point Flag & dotted golden path for selected production building
	_update_building_rally_flag()

	# 2. Living spirit lights (Kitsune, Amaterasu, Onijutsu Volcanic Glow, Dzumamoto Solar Glow)
	var alive_lights: Array[Dictionary] = []
	for ld in _living_lights:
		var lt: OmniLight3D = ld["light"]
		if not is_instance_valid(lt):
			continue
		alive_lights.append(ld)
		var ph: float = float(ld["phase"])
		var sp: float = float(ld["speed"])
		var flick := sin(_sim_time * sp + ph) * 0.65 + sin(_sim_time * (sp * 1.83) + ph * 2.1) * 0.35
		lt.light_energy = maxf(0.4, float(ld["base"]) + float(ld["amp"]) * flick)
	_living_lights = alive_lights

	# 3. Dynamic Ghost-of-Tsushima Valley Wind: organic surging gust waves across Grass, Reeds, Streamlines, Leaves, SpringBones & Banners!
	var wind_angle := 0.50 + 0.42 * sin(_sim_time * 0.14) + 0.22 * cos(_sim_time * 0.37)
	# Organic rolling gust front surges smoothly from gentle 0.55 lull up to sweeping 1.95 valley gust every ~5-7s!
	var gust_wave_a := 0.5 + 0.5 * sin(_sim_time * 0.92)
	var gust_wave_b := 0.5 + 0.5 * sin(_sim_time * 1.67 + 1.3)
	var gust_surge := pow(gust_wave_a, 1.8) * 1.05 + gust_wave_b * 0.35
	_wind_gust = clampf(0.55 + gust_surge, 0.52, 1.98)
	var wind_gust := _wind_gust
	_wind_dir = Vector3(cos(wind_angle), 0.0, sin(wind_angle)).normalized()
	var wind_v2 := Vector2(_wind_dir.x, _wind_dir.z)
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("cloud_wind_dir", wind_v2)
	if _grass_mat != null:
		_grass_mat.set_shader_parameter("wind_dir", wind_v2)
		_grass_mat.set_shader_parameter("wind_gust", wind_gust)
	if _reed_mat != null:
		_reed_mat.set_shader_parameter("wind_dir", wind_v2)
		_reed_mat.set_shader_parameter("wind_gust", wind_gust)
	var spring_wind := Vector3(
		_wind_dir.x * 0.36 * wind_gust + sin(_sim_time * 2.1) * 0.14,
		-1.0,
		_wind_dir.z * 0.36 * wind_gust + cos(_sim_time * 1.6) * 0.14
	).normalized()
	for rec in _unit_pool.values():
		if not bool(rec["springs_active"]):
			continue
		for sb_var in rec["spring_sims"]:
			if is_instance_valid(sb_var):
				var sb := sb_var as SpringBoneSimulator3D
				var scnt := sb.setting_count
				for si in range(scnt):
					sb.set_gravity_direction(si, spring_wind)

	# 3b. 24 True World-Space Ghost-of-Tsushima Terrain-Following Wind Streamlines (ZERO camera attachment!)
	var wind_yaw := atan2(_wind_dir.x, _wind_dir.z)
	var wind_perp := Vector2(-_wind_dir.z, _wind_dir.x)
	var wind_wrap := maxf(138.0, world_size * 0.5 - 10.0)
	for wr in _wind_ribbons:
		var rnode: MeshInstance3D = wr["node"]
		var rmat: StandardMaterial3D = wr["mat"]
		if not is_instance_valid(rnode) or rmat == null:
			continue
		var wpos: Vector2 = wr["world_pos"]
		var ph: float = float(wr["phase"])
		var wspd: float = float(wr["speed"]) * (0.68 + 0.62 * wind_gust)
		var swerve: float = cos(_sim_time * 1.45 + ph) * float(wr.get("swerve_amp", 2.0)) * wind_gust
		wpos.x += (_wind_dir.x * wspd + wind_perp.x * swerve) * delta
		wpos.y += (_wind_dir.z * wspd + wind_perp.y * swerve) * delta
		if wpos.x > wind_wrap:
			wpos.x -= wind_wrap * 2.0
		elif wpos.x < -wind_wrap:
			wpos.x += wind_wrap * 2.0
		if wpos.y > wind_wrap:
			wpos.y -= wind_wrap * 2.0
		elif wpos.y < -wind_wrap:
			wpos.y += wind_wrap * 2.0
		wr["world_pos"] = wpos
		var gy := maxf(0.2, sample_terrain_height(wpos.x, wpos.y))
		var gy_ahead := maxf(0.2, sample_terrain_height(wpos.x + _wind_dir.x * 5.0, wpos.y + _wind_dir.z * 5.0))
		var slope_pitch := clampf(-atan2(gy_ahead - gy, 5.0), -0.38, 0.38)
		var wy := gy + float(wr["height_off"]) + sin(_sim_time * 1.85 + ph) * (0.65 * wind_gust)
		rnode.position = Vector3(wpos.x, wy, wpos.y)
		var yaw_curl := sin(_sim_time * 1.35 + ph) * 0.24
		rnode.rotation = Vector3(slope_pitch, wind_yaw + yaw_curl, sin(_sim_time * 2.4 + ph) * 0.22 * wind_gust)
		# Dynamic length stretch during strong gusts for exhilarating Ghost of Tsushima sweep!
		var len_sc := lerpf(0.78, 1.36, clampf((wind_gust - 0.55) / 1.4, 0.0, 1.0))
		rnode.scale = Vector3(1.0, 1.0, len_sc)
		rnode.visible = reveal_all_lw or _is_world_pos_explored_fog(wpos.x, wpos.y)
		# Smooth lifecycle swell + valley border fade + gust visibility boost
		var edge_x := 1.0 - smoothstep(wind_wrap - 24.0, wind_wrap, absf(wpos.x))
		var edge_z := 1.0 - smoothstep(wind_wrap - 24.0, wind_wrap, absf(wpos.y))
		var life_t := 0.5 + 0.5 * sin(_sim_time * float(wr.get("life_freq", 0.4)) + float(wr.get("life_phase", ph)))
		var life_env := smoothstep(0.08, 0.45, life_t) * (1.0 - smoothstep(0.72, 1.0, life_t))
		var gust_vis := clampf(0.45 + 0.65 * wind_gust, 0.45, 1.55)
		var base_a: float = float(wr.get("base_alpha", 0.30))
		var final_a := clampf(base_a * edge_x * edge_z * (0.30 + 0.70 * life_env) * gust_vis, 0.0, 0.62)
		rmat.albedo_color = Color(0.95, 0.99, 1.0, final_a)

	# 3c. Gently steer drifting Sakura / Momiji Maple / Bamboo leaf emitters DOWNWARD with live _wind_dir (NEVER upward!)
	if _sakura_particles != null and _sakura_particles.process_material is ParticleProcessMaterial:
		(_sakura_particles.process_material as ParticleProcessMaterial).gravity = Vector3(_wind_dir.x * 0.95 * wind_gust, -1.28, _wind_dir.z * 0.95 * wind_gust)
	if _maple_particles != null and _maple_particles.process_material is ParticleProcessMaterial:
		(_maple_particles.process_material as ParticleProcessMaterial).gravity = Vector3(_wind_dir.x * 1.05 * wind_gust, -1.35, _wind_dir.z * 1.05 * wind_gust)
	if _bamboo_particles != null and _bamboo_particles.process_material is ParticleProcessMaterial:
		(_bamboo_particles.process_material as ParticleProcessMaterial).gravity = Vector3(_wind_dir.x * 1.15 * wind_gust, -1.20, _wind_dir.z * 1.15 * wind_gust)

	# 4. Cinematic Death Queue with live root-bone corpse grounding (yields seamlessly when a Demon hoists the corpse!)
	if not _dying_pool.is_empty():
		var still_dying: Array[Dictionary] = []
		for drec in _dying_pool:
			var dnode: Node3D = drec["node"]
			if not is_instance_valid(dnode):
				continue
			var age: float = float(drec["age"]) + delta
			var max_a: float = float(drec["max_age"])
			if age >= max_a:
				dnode.queue_free()
				continue
			drec["age"] = age
			var d_uid: int = int(drec.get("uid", -1))
			var is_claimed: bool = bool(drec.get("claimed_by_demon", false)) or _active_devour_victims.has(d_uid)
			if is_claimed:
				drec["blast_active"] = false
			elif bool(drec.get("blast_active", false)):
				var bvel: Vector3 = drec.get("blast_vel", Vector3.ZERO) as Vector3
				var bpos: Vector3 = drec.get("blast_pos", dnode.position) as Vector3
				var brot: Vector3 = drec.get("blast_rot", Vector3.ZERO) as Vector3
				var bang: Vector3 = drec.get("blast_ang_vel", Vector3.ZERO) as Vector3
				bvel.y -= 23.0 * delta
				bpos += bvel * delta
				brot += bang * delta
				var gy_b := sample_terrain_height(bpos.x, bpos.z)
				if bpos.y <= gy_b + 0.06:
					bpos.y = gy_b + 0.06
					if not bool(drec.get("blast_bounced", false)) and absf(bvel.y) > 3.2:
						drec["blast_bounced"] = true
						bvel.y = absf(bvel.y) * 0.28
						bvel.x *= 0.45
						bvel.z *= 0.45
						bang *= 0.45
						if vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
							vfx_manager.call("_spawn_particles", Vector3(bpos.x, gy_b + 0.15, bpos.z), Color(0.55, 0.48, 0.38), 6, 1.2, 2.0, -4.0, 0.22, Vector3(0, 0.8, 0), 0.35, VfxManager.ParticleKind.CLOUD)
					else:
						bvel = Vector3.ZERO
						drec["blast_active"] = false
						drec["blast_landed"] = true
						bpos.y = gy_b + 0.14
						drec["blast_land_pos"] = bpos
						var lrot_d := Vector3(-1.38, dnode.rotation.y, 0.0)
						drec["blast_land_rot"] = lrot_d
						drec["ground_y"] = gy_b
						drec["base_y"] = bpos.y
						dnode.rotation = lrot_d
				drec["blast_vel"] = bvel
				drec["blast_pos"] = bpos
				drec["blast_rot"] = brot
				dnode.position = bpos
				if bool(drec.get("blast_active", false)):
					dnode.rotation = Vector3(brot.x, dnode.rotation.y, brot.z)
			else:
				var t := age / max_a
				var gy_d: float = float(drec.get("ground_y", drec["base_y"]))
				if bool(drec.get("blast_landed", false)):
					var blp: Vector3 = drec.get("blast_land_pos", dnode.position) as Vector3
					dnode.position.x = blp.x
					dnode.position.z = blp.z
					dnode.rotation = drec.get("blast_land_rot", dnode.rotation) as Vector3
				else:
					_ground_dead_corpse_by_root_bone(dnode, drec.get("skeleton", null) as Skeleton3D, gy_d, delta, drec)
				if t > 0.78:
					var sink_t := clampf((t - 0.78) / 0.22, 0.0, 1.0)
					var ease_s := sink_t * sink_t
					dnode.position.y = lerpf(dnode.position.y, gy_d - 0.18 * ease_s, minf(1.0, delta * 10.0))
					dnode.scale = (drec["base_scale"] as Vector3) * lerpf(1.0, 0.58, ease_s)
			still_dying.append(drec)
		_dying_pool = still_dying

	# 5. Soaring Japanese Red-Crowned Cranes (Tsuru) gliding high across y = 24..35m
	for cr in _cranes:
		var cnode: Node3D = cr["node"]
		if not is_instance_valid(cnode):
			continue
		var ang: float = float(cr["phase"]) + _sim_time * float(cr["speed"])
		var rad: float = float(cr["radius"])
		var ctr: Vector3 = cr["center"]
		var cx := ctr.x + cos(ang) * rad
		var cz := ctr.z + sin(ang) * rad
		var cy := ctr.y + sin(ang * 2.0 + float(cr["phase"])) * 1.5
		cnode.position = Vector3(cx, cy, cz)
		var tangent := Vector3(-sin(ang), 0.0, cos(ang)) * signf(float(cr["speed"]))
		cnode.rotation.y = atan2(tangent.x, tangent.z)
		cnode.rotation.z = -0.18 * signf(float(cr["speed"]))
		if not bool(cr.get("has_anim_clip", false)):
			var wl_node: Node3D = cr["wl"]
			var wr_node: Node3D = cr["wr"]
			if wl_node != null and wr_node != null:
				var flap_wave := sin(_sim_time * float(cr["flap_speed"]) + float(cr["phase"]))
				var glide_env := clampf(0.28 + 0.72 * sin(_sim_time * 0.72 + float(cr["phase"])), 0.12, 1.0)
				var wing_ang := flap_wave * 0.48 * glide_env
				wl_node.rotation.z = wing_ang
				wr_node.rotation.z = -wing_ang

	# 6. Drifting Hokusai River Mist Ribbons (gliding above river water, peaking at Dawn/Sunset/Night!)
	for mr in _mist_ribbons:
		var mnode: MeshInstance3D = mr["node"]
		var mmat: StandardMaterial3D = mr["mat"]
		if not is_instance_valid(mnode) or mmat == null:
			continue
		var ph: float = float(mr["phase"])
		var ddir: Vector2 = mr["drift_dir"]
		var damp: float = float(mr["drift_amp"])
		var dspd: float = float(mr["drift_speed"])
		var bpos: Vector3 = mr["base_pos"]
		var offset_s := sin(_sim_time * dspd + ph) * damp
		mnode.position = Vector3(
			bpos.x + ddir.x * offset_s,
			bpos.y + sin(_sim_time * 0.65 + ph) * 0.22,
			bpos.z + ddir.y * offset_s
		)
		var pulse_a := _mist_alpha_target * (0.82 + 0.18 * sin(_sim_time * 0.55 + ph * 1.4))
		mmat.albedo_color = Color(0.92, 0.94, 0.98, clampf(pulse_a, 0.04, 0.55))

	# 7. Rich Chimney, Hearth, Forge & Cursed Demon Brazier Smoke Wisps (pooled & capped!)
	if _chimney_smoke_cd <= 0.0 and vfx_manager != null and not _bldg_pool.is_empty():
		_chimney_smoke_cd = 0.56
		var cam := get_viewport().get_camera_3d()
		var cam_pos := cam.global_position if cam != null else _get_focus_world_pos()
		var bvals := _bldg_pool.values()
		var btotal := bvals.size()
		var emitted := 0
		for step_i in range(mini(btotal, 20)):
			var idx := (_chimney_cursor + step_i) % btotal
			var brec: Dictionary = bvals[idx]
			var bnode: Node3D = brec["node"]
			if bnode == null or not bnode.visible:
				continue
			if (int(brec["flags"]) & 1) == 0: # skip unconstructed
				continue
			var bkind: int = int(brec["kind"])
			if bkind != 9 and bkind != 0 and bkind != 1 and bkind != 17: # Forge(9), TC(0), House(1), DemonBarracks(17)
				continue
			var bpos: Vector3 = brec["pos"]
			if cam_pos.distance_squared_to(bpos) > 8100.0: # 90m radius
				continue
			var smoke_off := Vector3(0.8, 6.6, -0.6)
			if bkind == 9:
				smoke_off = Vector3(-1.8, 4.4, 1.2)
			elif bkind == 1:
				smoke_off = Vector3(0.45, 3.65, -0.35)
			elif bkind == 17:
				smoke_off = Vector3(0.0, 5.1, 0.0)
			vfx_manager.spawn_chimney_smoke(bpos + smoke_off, bkind != 17)
			if bkind == 9:
				vfx_manager.spawn_forge_sparks(bpos + smoke_off - Vector3(0.0, 0.35, 0.0))
			emitted += 1
			if emitted >= 2:
				break
		_chimney_cursor = (_chimney_cursor + 3) % maxi(1, btotal)

	# 7b. Live Burning / Ignition VFX Sync (FLAG_BURNING units + damaged/demon-burning buildings, max 32 pooled!)
	if _burn_sync_cd <= 0.0 and vfx_manager != null:
		_burn_sync_cd = 0.14
		var b_cam := get_viewport().get_camera_3d()
		var b_cam_pos := b_cam.global_position if b_cam != null else _get_focus_world_pos()
		var burn_targets: Array = []
		for urec in _unit_pool.values():
			if burn_targets.size() >= 32:
				break
			var un: Node3D = urec["node"]
			if un == null or not un.visible:
				continue
			if (int(urec["flags"]) & FLAG_BURNING) != 0:
				if b_cam_pos.distance_squared_to(un.position) <= 9216.0: # 96m
					burn_targets.append({
						"id": "u_%d" % int(urec["id"]),
						"pos": un.position + Vector3(0.0, 0.85, 0.0),
						"scale": clampf(float(urec["base_scale"]) * 0.92, 0.72, 1.65),
						"is_building": false,
					})
		for brec in _bldg_pool.values():
			if burn_targets.size() >= 32:
				break
			var bn: Node3D = brec["node"]
			if bn == null or not bn.visible:
				continue
			var bfl: int = int(brec["flags"])
			var is_const := (bfl & 1) != 0
			var demon_burn := (bfl & 2) != 0
			var bhp: float = float(brec["hp"])
			var bmax: float = maxf(1.0, float(brec["max_hp"]))
			if is_const and (demon_burn or bhp < bmax * 0.55):
				var bp: Vector3 = brec["pos"]
				if b_cam_pos.distance_squared_to(bp) <= 11664.0: # 108m
					burn_targets.append({
						"id": "b_%d" % int(brec["id"]),
						"pos": bp + Vector3(0.0, 2.2, 0.0),
						"scale": clampf(float(brec["radius"]) * 0.52, 1.15, 2.25),
						"is_building": true,
					})
		var sm := get_node_or_null("/root/SoundManager")
		vfx_manager.sync_burning_targets(burn_targets, sm, b_cam_pos)

	# 8. Pooled footstep / hoof dust puffs
	if _dust_mm != null and _dust_mm.multimesh != null:
		var mm := _dust_mm.multimesh
		var keep: Array[Dictionary] = []
		var idx := 0
		for pf in _dust_puffs:
			var age: float = float(pf["age"]) + delta
			var max_a: float = float(pf["max_age"])
			if age >= max_a:
				continue
			pf["age"] = age
			var pos: Vector3 = (pf["pos"] as Vector3) + (pf["vel"] as Vector3) * delta
			pf["pos"] = pos
			var t := age / max_a
			var sc := float(pf["scale"]) * lerpf(0.45, 1.65, t)
			if idx < mm.instance_count:
				mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc * 0.7, sc)), pos))
				mm.set_instance_color(idx, Color(0.86, 0.80, 0.68, (1.0 - t) * 0.42))
				idx += 1
			keep.append(pf)
		_dust_puffs = keep
		mm.visible_instance_count = idx

	# 9. Gentle hover float on Explored Neutral Enterprise 3D status emblems
	for eid_v in _enterprise_emblems.keys():
		var em: Dictionary = _enterprise_emblems[eid_v]
		var em_root: Node3D = em["root"]
		if em_root == null or not is_instance_valid(em_root) or not em_root.visible:
			continue
		var bp: Vector3 = em["base_pos"]
		em_root.position = Vector3(bp.x, bp.y + sin(_sim_time * 2.6 + float(int(eid_v)) * 1.4) * 0.24, bp.z)

	# 10. Active Goddess Sunmo Peace Radiance (NEVER show awkward blurry yellow ground ring! Keep warm glow + drifting golden-ivory petals!)
	var sunmo_t: float = float(latest_snapshot.get("sunmo_peace_timer", 0.0))
	if _sunmo_burst_timer > 0.0:
		_sunmo_burst_timer = maxf(0.0, _sunmo_burst_timer - delta)
	if _sunmo_aura_root != null and _sunmo_aura_root.visible:
		_sunmo_aura_root.visible = false
	if sunmo_t > 0.05 or _sunmo_burst_timer > 0.05:
		var wave := 0.5 + 0.5 * sin(_sim_time * 2.4)
		if env != null:
			env.glow_intensity = lerpf(env.glow_intensity, _base_glow_intensity + 0.14 + 0.06 * wave, 1.0 - exp(-3.5 * delta))
		_sunmo_petal_cd -= delta
		if _sunmo_petal_cd <= 0.0:
			_sunmo_petal_cd = 0.25
			var fpos := _get_focus_world_pos()
			for _pi in range(2):
				var sx := fpos.x + randf_range(-19.0, 19.0)
				var sz := fpos.z + randf_range(-17.0, 17.0)
				var sy := maxf(0.3, sample_terrain_height(sx, sz)) + randf_range(5.8, 10.2)
				var pcol := Color(1.0, 0.94, 0.72, 0.94) if (_pi == 0) else Color(1.0, 0.88, 0.84, 0.92)
				_spawn_falling_leaf(
					Vector3(sx, sy, sz),
					pcol,
					Vector3(randf_range(0.35, 0.95), randf_range(-0.35, -0.10), randf_range(0.15, 0.65)),
					randf_range(3.8, 5.2),
					randf_range(0.95, 1.38)
				)
			if vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
				var vx := fpos.x + randf_range(-15.0, 15.0)
				var vz := fpos.z + randf_range(-13.0, 13.0)
				var vy := maxf(0.3, sample_terrain_height(vx, vz)) + randf_range(6.0, 9.5)
				vfx_manager.call("_spawn_particles", Vector3(vx, vy, vz), Color(1.0, 0.94, 0.74), 6, 3.6, 1.15, -0.62, 0.28, Vector3(0.45, -0.30, 0.25), 5.0, VfxManager.ParticleKind.PETAL)
	else:
		_sunmo_petal_cd = 0.0
		if env != null and absf(env.glow_intensity - _base_glow_intensity) > 0.002:
			env.glow_intensity = lerpf(env.glow_intensity, _base_glow_intensity, 1.0 - exp(-4.0 * delta))

	# 11. Independent Ambient Falling Tree Petals/Leaves (Sakura & Maple within 38m of camera focus, throttled 0.18s!)
	_tree_petal_drop_cd -= delta
	if _tree_petal_drop_cd <= 0.0 and not _resource_records.is_empty():
		_tree_petal_drop_cd = 0.18
		var fpos_t := _get_focus_world_pos()
		var keys_arr := _resource_records.keys()
		var total_r := keys_arr.size()
		var scan_budget := mini(total_r, 42)
		var spawned_trees := 0
		for _si in range(scan_budget):
			if _tree_petal_scan_cursor >= total_r:
				_tree_petal_scan_cursor = 0
			var rk_id: Variant = keys_arr[_tree_petal_scan_cursor]
			_tree_petal_scan_cursor += 1
			var rrec: Dictionary = _resource_records[rk_id] as Dictionary
			var rk: int = int(rrec.get("kind", -1))
			if rk != 0 and rk != 1 and rk != 2: # Sakura (0), Bamboo (1), or Maple (2)
				continue
			if not bool(rrec.get("explored", false)):
				continue
			var tp: Vector3 = rrec.get("pos", Vector3.ZERO) as Vector3
			if not reveal_all_lw and not _is_world_pos_explored_fog(tp.x, tp.z):
				continue
			var dx := tp.x - fpos_t.x
			var dz := tp.z - fpos_t.z
			if dx * dx + dz * dz > 38.0 * 38.0:
				continue
			var tsc := maxf(0.85, float(rrec.get("scale", 1.0)))
			var pcol := Color(0.98, 0.72, 0.82, 0.94) if rk == 0 else (Color(0.32, 0.80, 0.42, 0.92) if rk == 1 else Color(0.92, 0.34, 0.16, 0.94))
			var drop_cnt := randi_range(2, 4) if rk == 0 else randi_range(1, 2)
			for _di in range(drop_cnt):
				var a_t := randf_range(0.0, TAU)
				var rad_t := randf_range(0.35, 1.55) * tsc
				var lpos := tp + Vector3(cos(a_t) * rad_t, randf_range(3.0, 4.9) * tsc, sin(a_t) * rad_t)
				var lvel := Vector3(_wind_dir.x * randf_range(0.28, 0.65) + randf_range(-0.25, 0.25), randf_range(-1.15, -0.72), _wind_dir.z * randf_range(0.28, 0.65) + randf_range(-0.25, 0.25))
				_spawn_falling_leaf(lpos, pcol, lvel, randf_range(11.0, 15.0), randf_range(0.85, 1.22))
			spawned_trees += 1
			if spawned_trees >= 3:
				break

	# 12. Update & upload Independent Falling Tree Leaves MultiMesh (steady gentle fall ALL the way to the grass + resting petal carpet!)
	if _falling_leaves_mm != null and _falling_leaves_mm.multimesh != null:
		var lmm := _falling_leaves_mm.multimesh
		var keep_leaves: Array[Dictionary] = []
		var l_idx := 0
		for lf in _falling_leaves:
			var age: float = float(lf["age"]) + delta
			var life: float = float(lf["life"])
			if age >= life:
				continue
			lf["age"] = age
			var pos: Vector3 = lf["pos"] as Vector3
			var vel: Vector3 = lf["vel"] as Vector3
			var rot: Vector3 = lf["rot"] as Vector3
			var spin: Vector3 = lf["spin"] as Vector3
			var landed: bool = bool(lf["landed"])
			if not landed:
				var sway_f: float = float(lf["sway_freq"])
				var sway_p: float = float(lf["sway_phase"])
				var sway_a: float = float(lf["sway_amp"])
				var sway_x := sin(age * sway_f + sway_p) * sway_a * (0.65 + 0.35 * _wind_gust)
				var sway_z := cos(age * sway_f * 0.82 + sway_p) * sway_a * 0.72 * (0.65 + 0.35 * _wind_gust)
				# Always fall smoothly downward onto the grass (ZERO upward updraft float-away!)
				vel.y = clampf(vel.y - 0.95 * delta, -1.55, -0.58)
				var wind_push := 0.45 + 0.65 * _wind_gust
				vel.x = lerpf(vel.x, _wind_dir.x * wind_push + sway_x, minf(1.0, delta * 2.4))
				vel.z = lerpf(vel.z, _wind_dir.z * wind_push + sway_z, minf(1.0, delta * 2.4))
				pos += vel * delta
				rot += spin * (0.75 + 0.35 * _wind_gust) * delta
				# Sample live terrain elevation at drifted XZ so petals settle flush onto hills & slopes!
				var gy := maxf(0.16, sample_terrain_height(pos.x, pos.z)) + 0.045
				if pos.y <= gy:
					pos.y = gy
					lf["landed"] = true
					rot.x = PI * 0.5
					rot.z = 0.0
					# Rest visibly flat on the green grass for 4.5-6.5 seconds before gently dissolving!
					lf["life"] = age + randf_range(4.5, 6.5)
					life = float(lf["life"])
			lf["pos"] = pos
			lf["vel"] = vel
			lf["rot"] = rot

			var remain := life - age
			var fade_in := smoothstep(0.0, 0.22, age)
			var fade_out := smoothstep(0.0, 0.95, remain)
			var alpha_l := clampf(fade_in * fade_out, 0.0, 1.0)
			var sc_l: float = float(lf["scale"]) * lerpf(0.75, 1.0, fade_out)
			var basis_l := Basis.from_euler(rot).scaled(Vector3.ONE * sc_l)
			var col_l: Color = lf["col"] as Color
			if l_idx < lmm.instance_count:
				lmm.set_instance_transform(l_idx, Transform3D(basis_l, pos))
				lmm.set_instance_color(l_idx, Color(col_l.r, col_l.g, col_l.b, col_l.a * alpha_l))
				l_idx += 1
			keep_leaves.append(lf)
		_falling_leaves = keep_leaves
		lmm.visible_instance_count = l_idx

	# 13. Dynamic gust wave on Clan Nobori entrance banners + Edoia Sunmo Shield shimmer
	if not _clan_nobori_cloths.is_empty():
		var alive_banners: Array[Dictionary] = []
		for nb in _clan_nobori_cloths:
			var bn: Node3D = nb["node"] as Node3D
			if bn == null or not is_instance_valid(bn):
				continue
			alive_banners.append(nb)
			if bn.is_visible_in_tree():
				bn.rotation.y = sin(_sim_time * (3.4 + _wind_gust * 1.6) + float(nb["phase"])) * (0.14 * _wind_gust)
		if alive_banners.size() != _clan_nobori_cloths.size():
			_clan_nobori_cloths = alive_banners
	if _edoia_shield_dome != null and is_instance_valid(_edoia_shield_dome):
		_edoia_shield_dome.rotate_y(delta * 0.24)
		var es_p := 1.0 + 0.018 * sin(_sim_time * 2.1)
		_edoia_shield_dome.scale = Vector3(es_p, es_p, es_p)


func _animate_demon_swallow_sequence(
	rec: Dictionary, node: Node3D, skel: Skeleton3D, hooks: Dictionary, bone_hooks: Dictionary,
	kind: int, base_sc: float, uid_f: float, dev_vic_id: int, dev_prog: float, is_hero: bool, delta: float
) -> void:
	var p := clampf(dev_prog, 0.0, 1.0)
	var fwd := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
	var mouth_h := 2.25 if is_hero else (1.55 if kind == 19 else 1.32)
	var mouth_local := Vector3(0.0, mouth_h, 0.62 if is_hero else 0.48)
	var mouth_world := node.position + fwd * mouth_local.z + Vector3(0.0, mouth_h, 0.0)

	# 1. Lazy glowing crimson-obsidian Demonic Maw Vortex right at the demon's gaping jaws!
	var maw_n: Node3D = hooks.get("devour_maw", null) as Node3D
	if maw_n == null or not is_instance_valid(maw_n):
		if _devour_maw_mesh == null:
			_devour_maw_mesh = SphereMesh.new()
			_devour_maw_mesh.radius = 0.42; _devour_maw_mesh.height = 0.84; _devour_maw_mesh.radial_segments = 14; _devour_maw_mesh.rings = 8
		if _devour_maw_mat == null:
			_devour_maw_mat = StandardMaterial3D.new()
			_devour_maw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_devour_maw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_devour_maw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_devour_maw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			_devour_maw_mat.albedo_color = Color(1.0, 0.14, 0.20, 0.82)
			_devour_maw_mat.emission_enabled = true
			_devour_maw_mat.emission = Color(1.0, 0.10, 0.16)
			_devour_maw_mat.emission_energy_multiplier = 4.6
			_devour_maw_mat.render_priority = 7
		maw_n = Node3D.new()
		maw_n.name = "DevourMawVortex"
		var core_m := MeshInstance3D.new()
		core_m.mesh = _devour_maw_mesh
		var dark_mat := StandardMaterial3D.new()
		dark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark_mat.albedo_color = Color(0.06, 0.01, 0.03)
		core_m.material_override = dark_mat
		core_m.scale = Vector3(0.72, 0.85, 0.55)
		core_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		maw_n.add_child(core_m)
		var ring_m := MeshInstance3D.new()
		ring_m.mesh = _devour_maw_mesh
		ring_m.material_override = _devour_maw_mat
		ring_m.scale = Vector3(1.18, 1.30, 0.80)
		ring_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		maw_n.add_child(ring_m)
		node.add_child(maw_n)
		hooks["devour_maw"] = maw_n

	var maw_open := smoothstep(0.28, 0.52, p) * (1.0 - smoothstep(0.74, 0.90, p))
	maw_n.visible = maw_open > 0.02
	if maw_n.visible:
		maw_n.position = mouth_local
		var m_sc := (1.35 if is_hero else 0.92) * maw_open * (1.0 + 0.14 * sin(_sim_time * 26.0 + uid_f))
		maw_n.scale = Vector3(m_sc, m_sc, m_sc)

	# 2. Demon body lunge -> wide jaw chomp -> throat-gulp swell!
	var lunge_pitch := 0.0
	var gulp_scale := 1.0
	if p < 0.42:
		lunge_pitch = smoothstep(0.0, 0.35, p) * 0.24
	elif p < 0.76:
		var ch_t := (p - 0.42) / 0.34
		lunge_pitch = lerpf(0.24, -0.22, ch_t) + sin(ch_t * PI * 3.0) * 0.12
		gulp_scale = 1.0 + 0.11 * sin(ch_t * PI)
	else:
		var g_t := (p - 0.76) / 0.24
		lunge_pitch = lerpf(-0.22, 0.0, g_t)
		gulp_scale = 1.0 + 0.16 * sin(g_t * PI)
	node.rotation.x = lunge_pitch
	if kind == 19:
		var jm_f := float(rec.get("joro_morph", 1.0))
		node.scale = Vector3.ONE * (base_sc * (1.0 + 0.52 * jm_f) * gulp_scale)
	else:
		node.scale = Vector3.ONE * (base_sc * gulp_scale)

	# Animate Jaw, ForearmL & arm/claw reach bones across ALL 4 demon rigs (18..21) + Hero Onijutsu (15)!
	var reach_env := smoothstep(0.0, 0.45, p) * (1.0 - smoothstep(0.75, 1.0, p))
	var jaw_ang := maw_open * 0.72 + (0.18 * absf(sin(_sim_time * 22.0)) if (p >= 0.42 and p <= 0.78) else 0.0)
	if hooks.has("Jaw"):
		(hooks["Jaw"] as Node3D).rotation.x = jaw_ang
	elif skel != null and bone_hooks.has("Jaw"):
		var ji: Dictionary = bone_hooks["Jaw"]
		skel.set_bone_pose_rotation(int(ji["idx"]), (ji["rest_rot"] as Quaternion) * Quaternion(Vector3.RIGHT, jaw_ang))
	if hooks.has("ForearmL"):
		(hooks["ForearmL"] as Node3D).rotation.x = -0.85 * reach_env
	elif skel != null and bone_hooks.has("ForearmL"):
		var fi: Dictionary = bone_hooks["ForearmL"]
		skel.set_bone_pose_rotation(int(fi["idx"]), (fi["rest_rot"] as Quaternion) * Quaternion(Vector3.RIGHT, -0.85 * reach_env))
	if skel != null and reach_env > 0.01:
		if not rec.has("devour_arm_bones"):
			var dab: Array = []
			for ab_name in ["arm_R", "arm_L", "Arm_R", "Arm_L", "UpperArm_R", "UpperArm_L", "ArmR", "ArmL", "ForearmR", "forearm_R", "forearm_L", "Claw_R", "Claw_L"]:
				var abi := skel.find_bone(ab_name)
				if abi >= 0:
					dab.append({
						"idx": abi,
						"rest": skel.get_bone_rest(abi).basis.orthonormalized().get_rotation_quaternion(),
						"is_left": ab_name.ends_with("L"),
					})
			rec["devour_arm_bones"] = dab
		var reach_ang := -0.78 * reach_env
		for ab_info in rec["devour_arm_bones"]:
			var ab_idx: int = int(ab_info["idx"])
			var ab_rest: Quaternion = ab_info["rest"] as Quaternion
			var yaw_in: float = 0.24 * reach_env if bool(ab_info["is_left"]) else -0.24 * reach_env
			skel.set_bone_pose_rotation(ab_idx, (ab_rest * Quaternion(Vector3.RIGHT, reach_ang) * Quaternion(Vector3.UP, yaw_in)).normalized())

	# 3. Physically hoist & swallow the victim's 3D body straight into the demon's jaws!
	if dev_vic_id >= 0:
		var vnode: Node3D = null
		var drec: Dictionary = {}
		if _unit_pool.has(dev_vic_id):
			vnode = _unit_pool[dev_vic_id].get("node", null) as Node3D
		else:
			drec = _find_dying_corpse_rec(dev_vic_id)
			if not drec.is_empty():
				drec["claimed_by_demon"] = true
				drec["max_age"] = maxf(float(drec["max_age"]), float(drec["age"]) + 0.50)
				vnode = drec.get("node", null) as Node3D
		if vnode != null and is_instance_valid(vnode):
			if not bool(rec.get("devour_has_start", false)):
				rec["devour_has_start"] = true
				rec["devour_start_pos"] = vnode.position
			var start_p: Vector3 = rec.get("devour_start_pos", node.position + fwd * 1.45) as Vector3
			var hover_p: Vector3 = mouth_world + fwd * 0.55 + Vector3(0.0, 0.18, 0.0)
			var base_v_sc: Vector3 = (drec.get("base_scale", Vector3.ONE) as Vector3) if not drec.is_empty() else (Vector3.ONE * float(_unit_pool.get(dev_vic_id, {}).get("base_scale", 1.0)))
			if p < 0.44:
				# Stage 1: Yank fighter off the ground straight up in front of the demon's face!
				var lift_t := smoothstep(0.0, 0.44, p)
				var arc_y := sin(lift_t * PI) * 0.55
				vnode.position = start_p.lerp(hover_p, lift_t) + Vector3(0.0, arc_y, 0.0)
				vnode.rotation.x = lerpf(0.0, 0.45, lift_t) + sin(_sim_time * 19.0) * 0.22
				vnode.rotation.z = sin(_sim_time * 24.0 + uid_f) * 0.32
				vnode.scale = base_v_sc
				vnode.visible = true
			elif p < 0.78:
				# Stage 2: Pull & shrink fighter head-first straight INTO the demon's gaping jaws!
				var suck_t := clampf((p - 0.44) / 0.34, 0.0, 1.0)
				var ease_suck := suck_t * suck_t
				vnode.position = hover_p.lerp(mouth_world - fwd * 0.18, ease_suck)
				vnode.rotation.x = lerpf(0.45, 1.55, ease_suck)
				vnode.rotation.y += delta * 9.5
				var sc_mul := lerpf(1.0, 0.05, ease_suck)
				vnode.scale = base_v_sc * sc_mul
				vnode.visible = true
			else:
				# Stage 3: Swallowed whole! Hide corpse cleanly & schedule immediate cleanup
				vnode.visible = false
				if not drec.is_empty():
					drec["age"] = float(drec["max_age"])

	# 4. Fire visceral crimson crunch + soul-heal VFX at exact swallow climax (p >= 0.68)!
	if p >= 0.68 and not bool(rec.get("devour_burst_fired", false)):
		rec["devour_burst_fired"] = true
		if vfx_manager != null and vfx_manager.has_method("spawn_demon_swallow_burst"):
			vfx_manager.call("spawn_demon_swallow_burst", mouth_world, node.position, is_hero)
	elif p >= 0.32 and p < 0.74:
		var fp_cd: float = float(rec.get("feast_pulse_cd", 0.0)) - delta
		if fp_cd <= 0.0 and vfx_manager != null:
			fp_cd = 0.22
			vfx_manager.spawn_blood_spray(mouth_world, fwd, 1.05 if is_hero else 0.85)
		rec["feast_pulse_cd"] = fp_cd


func _ensure_archer_kyudo_rig(rec: Dictionary, node: Node3D, skel: Skeleton3D, hooks: Dictionary, kind: int) -> Dictionary:
	var rig: Dictionary = hooks.get("kyudo_rig", {}) as Dictionary
	if not rig.is_empty():
		var rroot: Node3D = rig.get("root", null) as Node3D
		if rroot != null and is_instance_valid(rroot):
			return rig

	# Attach cleanly to the unit root node and track LIVE hand_L & hand_R skeleton bone positions every frame!
	# This eliminates the misaligned weapon_bow rest axis and guarantees the tall asymmetric Japanese Daikyu bow,
	# taut linen bowstring, and nocked bamboo arrow are 100% geometrically connected between BOTH hands at all times!
	var root := Node3D.new()
	root.name = "KyudoBowArrowRig"
	node.add_child(root)

	# 1. Authentic Sculpted 2.05m Asymmetric Japanese Daikyu (Yumi) Lacquered Bamboo Bow!
	#    Upper limb = 1.24m (iconic 2:1 Japanese upper-to-lower ratio!), lower limb = 0.72m,
	#    curved reflex tips (yahazu), crimson-lacquered wrapped grip (nigiri), and brass tips!
	var bow_root := Node3D.new()
	bow_root.name = "DaikyuBowMesh"
	root.add_child(bow_root)

	var limb_mat := StandardMaterial3D.new()
	limb_mat.albedo_color = Color(0.18, 0.08, 0.05) # Deep urushi dark-chestnut lacquered bamboo
	limb_mat.roughness = 0.36
	limb_mat.metallic = 0.06
	var grip_mat := StandardMaterial3D.new()
	grip_mat.albedo_color = Color(0.68, 0.14, 0.10) # Crimson silk-wrapped nigiri grip
	grip_mat.roughness = 0.55
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.86, 0.68, 0.26) # Gold-brass yahazu nock caps
	brass_mat.roughness = 0.28
	brass_mat.metallic = 0.82

	# Control points in bow_root local space (+Y = up along bow, +Z = forward toward target, -Z = back toward archer)
	# Realistic 1.30m in-scale asymmetric Daikyu (~60/40 upper-to-lower ratio)
	var bow_pts: Array[Vector3] = [
		Vector3(0.0, -0.48, -0.15), # Lower tip (moto-hazu)
		Vector3(0.0, -0.37, -0.04), # Lower reflex curve
		Vector3(0.0, -0.20, 0.03),  # Lower belly
		Vector3(0.0,  0.00, 0.04),  # Nigiri grip (held right in hand_L!)
		Vector3(0.0,  0.23, 0.05),  # Upper belly
		Vector3(0.0,  0.49, -0.02), # Upper arc
		Vector3(0.0,  0.69, -0.10), # Upper recurve knee
		Vector3(0.0,  0.82, -0.17), # Upper tip (ura-hazu)
	]
	for seg_i in range(bow_pts.size() - 1):
		var p0 := bow_pts[seg_i]
		var p1 := bow_pts[seg_i + 1]
		var seg_v := p1 - p0
		var seg_l := seg_v.length()
		var t_mid := (float(seg_i) + 0.5) / float(bow_pts.size() - 1)
		var rad := lerpf(0.022, 0.012, absf(t_mid - 0.42) * 1.85)
		var cm := CylinderMesh.new()
		cm.top_radius = rad * 0.94
		cm.bottom_radius = rad
		cm.height = seg_l + 0.014
		cm.radial_segments = 7
		var smi := MeshInstance3D.new()
		smi.mesh = cm
		smi.material_override = grip_mat if seg_i == 2 or seg_i == 3 else limb_mat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dir_y := seg_v.normalized()
		var side_x := Vector3.RIGHT
		var fwd_z := side_x.cross(dir_y).normalized()
		smi.transform = Transform3D(Basis(side_x, dir_y, fwd_z), (p0 + p1) * 0.5)
		bow_root.add_child(smi)

	# Decorative crimson to-maki lacquer bands & brass tips at both ends
	for tip_p: Vector3 in [bow_pts[0], bow_pts[bow_pts.size() - 1]]:
		var cap_m := SphereMesh.new()
		cap_m.radius = 0.022; cap_m.height = 0.044; cap_m.radial_segments = 8; cap_m.rings = 4
		var cap_mi := MeshInstance3D.new()
		cap_mi.mesh = cap_m
		cap_mi.material_override = brass_mat
		cap_mi.position = tip_p
		cap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bow_root.add_child(cap_mi)

	# 2. Dynamic Taut Bowstring (ImmediateMesh spanning LIVE upper tip -> drawing nock -> lower tip!)
	var str_im := ImmediateMesh.new()
	var str_mat := StandardMaterial3D.new()
	str_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	str_mat.albedo_color = Color(0.96, 0.92, 0.80)
	var str_mi := MeshInstance3D.new()
	str_mi.name = "KyudoBowstring"
	str_mi.mesh = str_im
	str_mi.material_override = str_mat
	str_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(str_mi)

	# 3. Crisp Bamboo Nocked Arrow (tail strictly at nock/hand_R, tip aimed straight across bow grip at enemy!)
	var arrow_root := Node3D.new()
	arrow_root.name = "KyudoNockedArrow"
	arrow_root.visible = false
	root.add_child(arrow_root)

	# Arrow extends along -Z in Godot looking_at convention (0 = nock tail, -0.80 = iron broadhead tip!)
	var shaft_m := CylinderMesh.new()
	shaft_m.top_radius = 0.012; shaft_m.bottom_radius = 0.012; shaft_m.height = 0.80; shaft_m.radial_segments = 6
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.albedo_color = Color(0.78, 0.58, 0.30)
	var shaft_mi := MeshInstance3D.new()
	shaft_mi.mesh = shaft_m
	shaft_mi.material_override = shaft_mat
	shaft_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	shaft_mi.position = Vector3(0.0, 0.0, -0.40)
	shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow_root.add_child(shaft_mi)

	var head_m := CylinderMesh.new()
	head_m.top_radius = 0.002; head_m.bottom_radius = 0.028; head_m.height = 0.11; head_m.radial_segments = 4
	var head_mat := StandardMaterial3D.new()
	head_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	head_mat.albedo_color = Color(0.86, 0.90, 0.96)
	var head_mi := MeshInstance3D.new()
	head_mi.mesh = head_m
	head_mi.material_override = head_mat
	head_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	head_mi.position = Vector3(0.0, 0.0, -0.84)
	head_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow_root.add_child(head_mi)

	var fletch_m := BoxMesh.new()
	fletch_m.size = Vector3(0.068, 0.014, 0.15)
	var fletch_mat := StandardMaterial3D.new()
	fletch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fletch_mat.albedo_color = Color(0.98, 0.95, 0.90)
	var fletch_mi := MeshInstance3D.new()
	fletch_mi.mesh = fletch_m
	fletch_mi.material_override = fletch_mat
	fletch_mi.position = Vector3(0.0, 0.0, -0.09)
	fletch_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow_root.add_child(fletch_mi)

	var flame_m := SphereMesh.new()
	flame_m.radius = 0.030; flame_m.height = 0.085; flame_m.radial_segments = 8; flame_m.rings = 5
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.albedo_color = Color(1.0, 0.72, 0.18, 0.95)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.48, 0.08)
	flame_mat.emission_energy_multiplier = 3.2
	var flame_mi := MeshInstance3D.new()
	flame_mi.mesh = flame_m
	flame_mi.material_override = flame_mat
	flame_mi.position = Vector3(0.0, 0.0, -0.86)
	flame_mi.visible = false
	flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow_root.add_child(flame_mi)

	var hl_i := skel.find_bone("hand_L") if skel != null else -1
	var hr_i := skel.find_bone("hand_R") if skel != null else -1
	var pl_i := -1
	var pr_i := -1
	var palm_off_l := Vector3(0.0, 0.08, 0.0)
	var palm_off_r := Vector3(0.0, 0.08, 0.0)
	if skel != null:
		pl_i = skel.find_bone("prop-weapon_L")
		if pl_i < 0:
			pl_i = skel.find_bone("weapon_L")
		pr_i = skel.find_bone("prop-weapon_R")
		if pr_i < 0:
			pr_i = skel.find_bone("weapon_R")
		if hr_i >= 0 and pr_i >= 0:
			var offr := skel.get_bone_global_rest(hr_i).affine_inverse() * skel.get_bone_global_rest(pr_i).origin
			if offr.length() > 0.002 and offr.length() < 0.45:
				palm_off_r = offr
				palm_off_l = Vector3(-offr.x, offr.y, offr.z)
		if hl_i >= 0 and pl_i >= 0:
			var offl := skel.get_bone_global_rest(hl_i).affine_inverse() * skel.get_bone_global_rest(pl_i).origin
			if offl.length() > 0.002 and offl.length() < 0.45:
				palm_off_l = offl

	rig = {
		"root": root,
		"bow_root": bow_root,
		"top_tip_local": bow_pts[bow_pts.size() - 1],
		"bot_tip_local": bow_pts[0],
		"str_im": str_im,
		"str_mi": str_mi,
		"arrow_root": arrow_root,
		"flame_mi": flame_mi,
		"hand_l_idx": hl_i,
		"hand_r_idx": hr_i,
		"prop_l_idx": pl_i,
		"prop_r_idx": pr_i,
		"palm_off_l": palm_off_l,
		"palm_off_r": palm_off_r,
	}
	hooks["kyudo_rig"] = rig
	return rig


func _set_archer_kyudo_rig_visible(rec: Dictionary, hooks: Dictionary, vis: bool) -> void:
	for r_var in [hooks.get("kyudo_rig", {}), hooks.get("shiro_foot_rig_kyudo", {})]:
		if r_var is Dictionary and not (r_var as Dictionary).is_empty():
			var rroot: Node3D = (r_var as Dictionary).get("root", null) as Node3D
			if rroot != null and is_instance_valid(rroot):
				rroot.visible = vis
	var rig_var: Variant = hooks.get("kyudo_rig", {})
	if rig_var is Dictionary:
		var rr: Node3D = (rig_var as Dictionary).get("root", null) as Node3D
		if rr != null and is_instance_valid(rr):
			rr.visible = vis
	if not vis:
		for smod_v in [rec.get("stance_mod", null), hooks.get("shiro_foot_smod", null)]:
			var smod := smod_v as SkeletonModifier3D
			if smod != null and is_instance_valid(smod):
				smod.set("kyudo_ik_enabled", false)
				smod.set("kyudo_aim_blend", 0.0)


func _animate_archer_kyudo_draw(
	rec: Dictionary, node: Node3D, skel: Skeleton3D, hooks: Dictionary,
	kind: int, anim_id: int, fl: int, was_moving: bool, uid_f: float, delta: float
) -> void:
	# Support dismounted Shiro's foot rig skeleton seamlessly!
	var active_skel: Skeleton3D = skel
	var active_node: Node3D = node
	var is_dismounted_shiro := (kind == 17 and (fl & FLAG_SHIRO_DISMOUNTED) != 0)
	if is_dismounted_shiro:
		var foot_rig: Node3D = hooks.get("shiro_foot_rig", null) as Node3D
		if foot_rig != null and is_instance_valid(foot_rig) and foot_rig.visible:
			active_node = foot_rig
			var fs: Skeleton3D = hooks.get("shiro_foot_skel", null) as Skeleton3D
			if fs == null or not is_instance_valid(fs):
				fs = foot_rig.find_child("Skeleton3D", true, false) as Skeleton3D
				if fs != null:
					hooks["shiro_foot_skel"] = fs
					var fdang := foot_rig.find_child("weap_arrow_front-Geometry_001", true, false) as Node3D
					if fdang != null:
						fdang.visible = false
			if fs != null:
				active_skel = fs

	var atk_prog: float = float(rec.get("attack_progress", 0.0))
	# Fallback smooth synthetic Kyudo draw cycle on MP clients when anim_id == 4 but attack_progress isn't streamed
	if anim_id == 4 and atk_prog <= 0.005:
		var syn_t: float = fposmod(float(rec.get("kyudo_syn_t", 0.0)) + delta * 0.92, 1.35)
		rec["kyudo_syn_t"] = syn_t
		atk_prog = syn_t if syn_t < 1.0 else (1.0 + (syn_t - 1.0) / 0.35 * 0.95)
	elif anim_id != 4:
		rec["kyudo_syn_t"] = 0.0

	var is_drawing: bool = (atk_prog > 0.005 and atk_prog < 1.0)
	var is_releasing: bool = (atk_prog >= 1.0 and atk_prog < 1.98)
	var active_shot: bool = is_drawing or is_releasing or (anim_id == 4)

	var aim_hold: float = float(rec.get("kyudo_aim_hold", 0.0))
	if active_shot:
		aim_hold = 0.85
	else:
		aim_hold = maxf(0.0, aim_hold - delta)
	rec["kyudo_aim_hold"] = aim_hold
	var target_aim: float = 1.0 if (active_shot or aim_hold > 0.001) else 0.0
	var aim_b: float = lerpf(float(rec.get("kyudo_aim_blend", 0.0)), target_aim, clampf(delta * (8.0 if target_aim > 0.5 else 4.2), 0.0, 1.0))
	rec["kyudo_aim_blend"] = aim_b

	var draw_t := 0.0
	var rel_t := 0.0
	if is_drawing:
		draw_t = smoothstep(0.0, 0.86, atk_prog)
		rec["kyudo_last_draw"] = draw_t
	elif is_releasing:
		rel_t = clampf(atk_prog - 1.0, 0.0, 1.0)
		draw_t = lerpf(1.0, 0.0, smoothstep(0.0, 0.45, rel_t))
		rec["kyudo_last_draw"] = draw_t
	else:
		draw_t = lerpf(float(rec.get("kyudo_last_draw", 0.0)), 0.0, minf(1.0, delta * 12.0))
		rec["kyudo_last_draw"] = draw_t

	# 1. Analytic 2-Bone IK Kyudo Arm Pose via StanceSkeletonModifier (for Yumi archers & foot Shiro; NOT mounted dragon Shiro!)
	var use_ik := (kind == 3) or is_dismounted_shiro
	if use_ik:
		var smod: SkeletonModifier3D = rec.get("stance_mod", null) as SkeletonModifier3D
		if is_dismounted_shiro and active_skel != skel:
			smod = hooks.get("shiro_foot_smod", null) as SkeletonModifier3D
			if smod == null or not is_instance_valid(smod):
				var fpb := {}
				for bn in ["hip", "spine", "chest", "head", "shoulder_R", "arm_R", "forearm_R", "hand_R", "weapon_R", "prop-weapon_R", "shoulder_L", "arm_L", "forearm_L", "hand_L", "weapon_L", "prop-weapon_L"]:
					var bi := active_skel.find_bone(bn)
					if bi >= 0:
						fpb[bn] = bi
				smod = (preload("res://scripts/render/StanceSkeletonModifier.gd") as GDScript).new() as SkeletonModifier3D
				smod.name = "ShiroFootStanceModifier"
				smod.set("pose_bones", fpb)
				active_skel.add_child(smod)
				hooks["shiro_foot_smod"] = smod
		if smod != null and is_instance_valid(smod):
			var want_k := (anim_id != 23)
			var k_w: float = lerpf(float(rec.get("kyudo_blend", 0.0)), 1.0 if want_k else 0.0, minf(1.0, delta * 14.0))
			rec["kyudo_blend"] = k_w
			var tremble := sin(_sim_time * 36.0 + uid_f) * 0.015 if (is_drawing and atk_prog > 0.72) else 0.0
			smod.set("attack_stabilize_weight", 0.0)
			smod.set("grip_mode", 0)
			smod.set("grip_weight", 0.0)
			smod.set("katana_ik_enabled", false)
			smod.set("pose_weight", 0.0)
			smod.set("kyudo_ik_enabled", want_k)
			smod.set("kyudo_ik_weight", k_w)
			smod.set("kyudo_aim_blend", aim_b)
			smod.set("kyudo_active_shot", active_shot)
			smod.set("kyudo_draw_t", draw_t)
			smod.set("kyudo_release_t", rel_t)
			smod.set("kyudo_moving", was_moving or anim_id == 1 or anim_id == 2)
			smod.set("kyudo_walk_phase", _sim_time * (8.4 if anim_id == 2 else 6.0) + uid_f * 1.4)
			smod.set("kyudo_tremble", tremble)
			rec["pose_last_written"] = { "active": want_k }

	# 2. Live 3D Positioning of Authentic Daikyu Bow + Hand-Connected Bowstring + Nocked Arrow!
	var rig := _ensure_archer_kyudo_rig(rec, active_node, active_skel, hooks, kind)
	var rig_root: Node3D = rig.get("root", null) as Node3D
	var bow_root: Node3D = rig.get("bow_root", null) as Node3D
	var str_im: ImmediateMesh = rig.get("str_im", null) as ImmediateMesh
	var str_mi: MeshInstance3D = rig.get("str_mi", null) as MeshInstance3D
	var arrow_root: Node3D = rig.get("arrow_root", null) as Node3D
	var flame_mi: MeshInstance3D = rig.get("flame_mi", null) as MeshInstance3D
	if rig_root == null or not is_instance_valid(rig_root):
		return

	# Hide bow cleanly if archer is dead
	var is_dead := (anim_id == 23)
	if is_dead:
		_set_archer_kyudo_rig_visible(rec, hooks, false)
		return
	rig_root.visible = true

	# Compute live palm-center positions (prop-weapon_L/R bone if present, else hand + rest palm offset) in active_node local space!
	var hl_idx: int = int(rig.get("hand_l_idx", -1))
	var hr_idx: int = int(rig.get("hand_r_idx", -1))
	var pl_idx: int = int(rig.get("prop_l_idx", -1))
	var pr_idx: int = int(rig.get("prop_r_idx", -1))
	var poff_l: Vector3 = rig.get("palm_off_l", Vector3(0.0, 0.08, 0.0)) as Vector3
	var poff_r: Vector3 = rig.get("palm_off_r", Vector3(0.0, 0.08, 0.0)) as Vector3
	var p_hl := Vector3(0.32, 1.04, 0.28).lerp(Vector3(0.22, 1.32, 0.56), aim_b)
	var p_hr := Vector3(-0.24, 0.98, 0.16).lerp(Vector3(-0.14, 1.36, lerpf(0.40, 0.04, draw_t)), aim_b)
	if kind == 17 and not is_dismounted_shiro:
		p_hl = Vector3(0.18, 2.24, 0.62)
		p_hr = Vector3(-0.14, 2.28, lerpf(0.46, 0.08, draw_t))
	elif active_skel != null and is_instance_valid(active_skel) and (pl_idx >= 0 or hl_idx >= 0) and (pr_idx >= 0 or hr_idx >= 0):
		var node_inv: Transform3D = active_node.global_transform.affine_inverse()
		var skel_g: Transform3D = active_skel.global_transform
		if pl_idx >= 0:
			p_hl = node_inv * (skel_g * active_skel.get_bone_global_pose(pl_idx).origin)
		else:
			var hl_xf: Transform3D = active_skel.get_bone_global_pose(hl_idx)
			p_hl = node_inv * (skel_g * (hl_xf.origin + hl_xf.basis.orthonormalized() * poff_l))
		if pr_idx >= 0:
			p_hr = node_inv * (skel_g * active_skel.get_bone_global_pose(pr_idx).origin)
		else:
			var hr_xf: Transform3D = active_skel.get_bone_global_pose(hr_idx)
			p_hr = node_inv * (skel_g * (hr_xf.origin + hr_xf.basis.orthonormalized() * poff_r))

	# Keep the Daikyu bow upright right in the archer's left hand!
	# Smooth transition between carry cant and crisp vertical aim!
	var bow_pitch := lerpf(0.34 if was_moving else 0.16, 0.0, aim_b)
	var bow_roll := lerpf(0.12, 0.04, aim_b)
	var bow_xf := Transform3D(Basis.from_euler(Vector3(bow_pitch, 0.0, bow_roll)), p_hl)
	if bow_root != null and is_instance_valid(bow_root):
		bow_root.transform = bow_xf

	# Compute live upper & lower bow tips in active_node local space
	var top_tip: Vector3 = bow_xf * (rig["top_tip_local"] as Vector3)
	var bot_tip: Vector3 = bow_xf * (rig["bot_tip_local"] as Vector3)
	var rest_mid: Vector3 = top_tip.lerp(bot_tip, 0.63) # Matches asymmetric Daikyu grip height!

	# Bowstring is ALWAYS visible (taut straight line in idle/walk, pulled smoothly to right hand during draw, twanging on release!)
	var nock_p: Vector3 = rest_mid
	if is_drawing:
		# Pull cleanly along bow->right_hand axis clamped to authentic full draw (0.64m max draw length)
		var pull_v := p_hr - rest_mid
		var pull_len := clampf(pull_v.length(), 0.04, 0.66)
		var aim_back := Vector3(0.0, 0.02, -1.0)
		var blend_dir := (pull_v.normalized() if pull_v.length_squared() > 0.0004 else aim_back).lerp(aim_back, 0.35).normalized()
		nock_p = rest_mid + blend_dir * (pull_len * clampf(0.25 + 0.75 * draw_t, 0.0, 1.0))
	elif is_releasing:
		var twang := sin(rel_t * 36.0) * exp(-rel_t * 7.2) * 0.11
		nock_p = rest_mid + Vector3(0.0, 0.0, twang)

	if str_mi != null and is_instance_valid(str_mi):
		str_mi.visible = true
	if str_im != null:
		str_im.clear_surfaces()
		str_im.surface_begin(Mesh.PRIMITIVE_LINES)
		str_im.surface_add_vertex(top_tip); str_im.surface_add_vertex(nock_p)
		str_im.surface_add_vertex(nock_p); str_im.surface_add_vertex(bot_tip)
		str_im.surface_end()

	# Nocked Bamboo Arrow spans strictly from nock_p (right hand) straight across the bow grip (p_hl) pointing at the enemy!
	if arrow_root != null and is_instance_valid(arrow_root):
		arrow_root.visible = is_drawing
		if is_drawing:
			var arrow_rest_p: Vector3 = bow_xf * Vector3(-0.025, 0.06, 0.07)
			var shoot_dir := (arrow_rest_p - nock_p)
			if shoot_dir.length_squared() < 0.002:
				shoot_dir = Vector3(0.0, 0.0, 1.0)
			else:
				shoot_dir = shoot_dir.normalized()
			var up_a := Vector3.UP if absf(shoot_dir.y) < 0.96 else Vector3.RIGHT
			arrow_root.transform = Transform3D(Basis.looking_at(shoot_dir, up_a), nock_p)
			if flame_mi != null and is_instance_valid(flame_mi):
				var u_team: int = int(rec.get("team", 0))
				var u_age: int = int(_team_ages.get(u_team, 1))
				var is_oda_archer: bool = (kind == 3 and _get_team_civ_key(u_team) == "oda")
				flame_mi.visible = (u_age >= 3 or kind == 17 or is_oda_archer)
				if flame_mi.visible:
					var fs_p := (0.92 + 0.30 * sin(_sim_time * 32.0 + uid_f)) * (1.18 if is_oda_archer else 1.0)
					flame_mi.scale = Vector3(fs_p * 0.92, fs_p * 0.92, fs_p * 1.24)


func _make_sacred_aegis_dome_node(unit_kind: int) -> Node3D:
	# Ornate Japanese Shinto Golden Barrier Dome (Skill 2 — Щит Аматэрасу) on EVERY protected unit!
	var is_mounted := unit_kind in [4, 11, 17, 22, 28]
	var is_hero := unit_kind in [15, 16, 17, 30, 31]
	var rad := 1.85 if unit_kind == 16 else (1.72 if is_mounted else (1.58 if is_hero else 1.18))
	var center_y := 1.48 if is_mounted else (1.35 if is_hero else 1.06)

	var root := Node3D.new()
	root.name = "SacredAegisBarrier"
	root.position = Vector3(0.0, center_y, 0.0)
	root.scale = Vector3.ONE * rad
	root.set_meta("base_scale", rad)

	var shell := MeshInstance3D.new()
	shell.name = "AegisDomeShell"
	shell.mesh = _dome_mesh
	shell.material_override = _dome_mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shell)

	# Rotating golden Shinto seal ring orbiting around the barrier equator!
	var ring := MeshInstance3D.new()
	ring.name = "AegisHaloRing"
	ring.mesh = _dome_ring_mesh
	ring.material_override = _mandala_mat
	ring.rotation_degrees = Vector3(14.0, 0.0, -10.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	# Delicate secondary counter-tilted golden ring near the crown for an unmistakable premium Okami look
	var crown := MeshInstance3D.new()
	crown.name = "AegisCrownRing"
	crown.mesh = _dome_ring_mesh
	crown.material_override = _mandala_mat
	crown.position = Vector3(0.0, 0.56, 0.0)
	crown.scale = Vector3.ONE * 0.62
	crown.rotation_degrees = Vector3(-12.0, 0.0, 12.0)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crown)

	return root


func _make_harmony_orbs_crown(unit_kind: int) -> Node3D:
	# 3 Luminous Golden-Jade Orbs of Harmony + thin golden orbital halo hovering above unit's head (Dzumamoto Skill 1)!
	var is_mounted := unit_kind in [4, 11, 17, 22, 28]
	var is_tall := unit_kind in [8, 15, 16, 17, 20, 21, 30, 31]
	var crown_y := 2.85 if is_mounted else (2.55 if is_tall else 2.22)

	var root := Node3D.new()
	root.name = "DzumamotoHarmonyOrbs"
	root.position = Vector3(0.0, crown_y, 0.0)
	root.set_meta("base_y", crown_y)

	var ring := MeshInstance3D.new()
	ring.mesh = _harmony_ring_mesh
	ring.material_override = _mandala_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	for oi in range(3):
		var a := float(oi) * (TAU / 3.0)
		var orb := MeshInstance3D.new()
		orb.mesh = _harmony_orb_mesh
		orb.material_override = _harmony_orb_mat
		orb.position = Vector3(cos(a) * 0.40, 0.0, sin(a) * 0.40)
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(orb)

	return root


func _attach_shumon_nomad_visuals(node: Node3D, skel: Skeleton3D, kind: int, _team: int, _hooks: Dictionary, _mesh_surfaces: Array) -> void:
	# Gives Shumon Steppe Nomad Riders (kind 28) & Outlaw Bandit Ronin (kind 26) an unmistakably distinct
	# non-samurai silhouette (wolf-fur steppe helm, horsetail Tug war-standard, round bronze-studded nomad shield,
	# dark fur shoulder pelt, or ragged outlaw Ronin Kasa + crimson face mask)!
	if skel == null:
		return
	var fur_mat := _factory.make_comic_material(Color(0.14, 0.11, 0.10), false, Color.WHITE, false, 0.88, 0.04)
	var iron_mat := _factory.make_comic_material(Color(0.28, 0.26, 0.30), false, Color.WHITE, false, 0.38, 0.65)
	var bronze_mat := _factory.make_comic_material(Color(0.76, 0.56, 0.24), false, Color.WHITE, false, 0.34, 0.72)
	var crimson_mat := _factory.make_comic_material(Color(0.74, 0.12, 0.10), false, Color.WHITE, false, 0.72, 0.06)
	var leather_mat := _factory.make_comic_material(Color(0.42, 0.24, 0.14), false, Color.WHITE, false, 0.78, 0.08)

	if kind == 28: # Shumon Steppe Nomad Raider (mounted)
		# Hide Japanese Samurai helmet, maedate crest & square Sashimono flag!
		for hide_name in ["Cylinder_012", "Cav_Maedate", "Cav_Sashimono"]:
			var hn := node.find_child(hide_name, true, false) as Node3D
			if hn != null:
				hn.visible = false

		# 1. Pointed Spiked Steppe Iron Helm (Shishak) with thick wolf-fur trim & flowing crimson horsehair plume!
		var helm_parent := node.find_child("prop-helmet", true, false) as Node3D
		if helm_parent != null:
			var helm_root := Node3D.new()
			helm_root.name = "ShumonSteppeHelm"
			helm_parent.add_child(helm_root)

			var fur_brim := MeshInstance3D.new()
			var fb_m := TorusMesh.new()
			fb_m.inner_radius = 0.20; fb_m.outer_radius = 0.34; fb_m.rings = 14; fb_m.ring_segments = 8
			fur_brim.mesh = fb_m
			fur_brim.material_override = fur_mat
			fur_brim.position = Vector3(0.0, 0.06, 0.0)
			helm_root.add_child(fur_brim)

			var cone := MeshInstance3D.new()
			var c_m := CylinderMesh.new()
			c_m.top_radius = 0.03; c_m.bottom_radius = 0.27; c_m.height = 0.44; c_m.radial_segments = 10
			cone.mesh = c_m
			cone.material_override = iron_mat
			cone.position = Vector3(0.0, 0.28, 0.0)
			helm_root.add_child(cone)

			var spike := MeshInstance3D.new()
			var sp_m := CylinderMesh.new()
			sp_m.top_radius = 0.008; sp_m.bottom_radius = 0.032; sp_m.height = 0.24; sp_m.radial_segments = 6
			spike.mesh = sp_m
			spike.material_override = bronze_mat
			spike.position = Vector3(0.0, 0.58, 0.0)
			helm_root.add_child(spike)

			# Flowing crimson horsehair top-plume trailing behind helm
			var plume := MeshInstance3D.new()
			var pl_m := CylinderMesh.new()
			pl_m.top_radius = 0.06; pl_m.bottom_radius = 0.02; pl_m.height = 0.52; pl_m.radial_segments = 7
			plume.mesh = pl_m
			plume.material_override = crimson_mat
			plume.position = Vector3(0.0, 0.56, -0.22)
			plume.rotation_degrees = Vector3(-56.0, 0.0, 0.0)
			helm_root.add_child(plume)

		# 2. Towering Steppe Horsetail War-Standard (Tug) with black/crimson yak hair & bronze crescent finial!
		var back_parent := node.find_child("prop-back", true, false) as Node3D
		if back_parent != null:
			var tug := Node3D.new()
			tug.name = "ShumonSteppeTug"
			back_parent.add_child(tug)

			var pole := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.025; pm.bottom_radius = 0.035; pm.height = 2.35; pm.radial_segments = 6
			pole.mesh = pm
			pole.material_override = leather_mat
			pole.position = Vector3(0.0, 1.05, -0.18)
			pole.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
			tug.add_child(pole)

			var finial := MeshInstance3D.new()
			var fm := TorusMesh.new()
			fm.inner_radius = 0.08; fm.outer_radius = 0.14; fm.rings = 12; fm.ring_segments = 6
			finial.mesh = fm
			finial.material_override = bronze_mat
			finial.position = Vector3(0.0, 2.26, -0.44)
			finial.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			tug.add_child(finial)

			# Twin horsetail hair tufts hanging beneath the bronze crescent
			for ti in range(2):
				var tuft := MeshInstance3D.new()
				var tm := CylinderMesh.new()
				tm.top_radius = 0.05; tm.bottom_radius = 0.15; tm.height = 0.58; tm.radial_segments = 8
				tuft.mesh = tm
				tuft.material_override = crimson_mat if ti == 0 else fur_mat
				tuft.position = Vector3(0.0, 1.88 - float(ti) * 0.42, -0.36 + float(ti) * 0.08)
				tug.add_child(tuft)

		# 3. Round Bronze-Studded Steppe Nomad Leather Shield on left forearm!
		var fl_idx := skel.find_bone("forearm_L")
		if fl_idx >= 0:
			var sba := BoneAttachment3D.new()
			sba.name = "ShumonShieldAttach"
			sba.bone_name = "forearm_L"
			skel.add_child(sba)
			var shield := MeshInstance3D.new()
			var shm := CylinderMesh.new()
			shm.top_radius = 0.46; shm.bottom_radius = 0.48; shm.height = 0.07; shm.radial_segments = 14
			shield.mesh = shm
			shield.material_override = leather_mat
			shield.position = Vector3(0.16, 0.28, 0.12)
			shield.rotation_degrees = Vector3(0.0, 0.0, 82.0)
			sba.add_child(shield)
			var boss := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.14; bm.height = 0.20; bm.radial_segments = 10; bm.rings = 6
			boss.mesh = bm
			boss.material_override = bronze_mat
			boss.position = Vector3(0.0, 0.04, 0.0)
			shield.add_child(boss)

		# 4. Thick dark wolf-fur shoulder cloak draped over chest!
		var ch_idx := skel.find_bone("chest")
		if ch_idx >= 0:
			var cba := BoneAttachment3D.new()
			cba.name = "ShumonFurCloakAttach"
			cba.bone_name = "chest"
			skel.add_child(cba)
			var pelt := MeshInstance3D.new()
			var plm := TorusMesh.new()
			plm.inner_radius = 0.24; plm.outer_radius = 0.56; plm.rings = 14; plm.ring_segments = 8
			pelt.mesh = plm
			pelt.material_override = fur_mat
			pelt.position = Vector3(0.0, 0.34, -0.06)
			pelt.scale = Vector3(1.18, 0.65, 1.05)
			cba.add_child(pelt)

	elif kind == 26: # Outlaw Bandit Ronin (on foot)
		var old_hat := node.find_child("chin_ricehat_001-mesh_002", true, false) as Node3D
		if old_hat != null:
			old_hat.visible = false
		var helm_parent := node.find_child("prop-helmet", true, false) as Node3D
		if helm_parent != null:
			# Wide weathered bamboo outlaw Ronin Kasa (iconic broad conical ronin hat)
			var kasa := MeshInstance3D.new()
			kasa.name = "BanditRoninKasa"
			var km := CylinderMesh.new()
			km.top_radius = 0.04; km.bottom_radius = 0.66; km.height = 0.28; km.radial_segments = 14
			kasa.mesh = km
			kasa.material_override = _factory.make_comic_material(Color(0.56, 0.42, 0.22), false, Color.WHITE, false, 0.86, 0.04)
			kasa.position = Vector3(0.0, 0.16, 0.02)
			helm_parent.add_child(kasa)
		var ch_idx := skel.find_bone("chest")
		if ch_idx >= 0:
			var cba := BoneAttachment3D.new()
			cba.name = "BanditScarfAttach"
			cba.bone_name = "chest"
			skel.add_child(cba)
			var scar := MeshInstance3D.new()
			scar.name = "BanditCollarScarf"
			var sm := TorusMesh.new()
			sm.inner_radius = 0.22; sm.outer_radius = 0.46; sm.rings = 12; sm.ring_segments = 7
			scar.mesh = sm
			scar.material_override = crimson_mat
			scar.position = Vector3(0.0, 0.38, 0.0)
			scar.scale = Vector3(1.1, 0.7, 1.05)
			cba.add_child(scar)


func _get_samurai_katana_info() -> Dictionary:
	if not _samurai_katana_cache.is_empty():
		return _samurai_katana_cache
	var pref := _factory.find_prefab("unit_samurai")
	if pref == null:
		return {}
	var tmp := pref.instantiate() as Node3D
	if tmp == null:
		return {}
	var dao := tmp.find_child("curved_dao", true, false) as MeshInstance3D
	if dao != null and dao.mesh != null:
		_samurai_katana_cache = {
			"mesh": dao.mesh,
			"transform": dao.transform,
		}
	tmp.free()
	return _samurai_katana_cache


func _add_comic_surface(st: SurfaceTool, mesh: ArrayMesh, col: Color, rough: float, metal: float, _unused_ds: bool = false) -> void:
	st.generate_normals()
	var mat := _factory.make_comic_material(col, false, Color.WHITE, false, rough, metal)
	st.set_material(mat)
	st.commit(mesh)


func _append_box_to_st(st: SurfaceTool, center: Vector3, half: Vector3, euler_deg: Vector3 = Vector3.ZERO) -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z)))
	var c := [
		Vector3(-half.x, -half.y, -half.z), Vector3(half.x, -half.y, -half.z),
		Vector3(half.x, half.y, -half.z), Vector3(-half.x, half.y, -half.z),
		Vector3(-half.x, -half.y, half.z), Vector3(half.x, -half.y, half.z),
		Vector3(half.x, half.y, half.z), Vector3(-half.x, half.y, half.z),
	]
	for i in range(8):
		c[i] = center + b * c[i]
	var faces := [
		[4, 5, 6, 7], [1, 0, 3, 2], [0, 4, 7, 3], [5, 1, 2, 6], [3, 7, 6, 2], [0, 1, 5, 4]
	]
	for f in faces:
		st.set_uv(Vector2(0, 0)); st.add_vertex(c[f[0]])
		st.set_uv(Vector2(1, 0)); st.add_vertex(c[f[1]])
		st.set_uv(Vector2(1, 1)); st.add_vertex(c[f[2]])
		st.set_uv(Vector2(0, 0)); st.add_vertex(c[f[0]])
		st.set_uv(Vector2(1, 1)); st.add_vertex(c[f[2]])
		st.set_uv(Vector2(0, 1)); st.add_vertex(c[f[3]])


func _append_tapered_tube_to_st(st: SurfaceTool, pts: Array, r0: float, r1: float, segs: int = 8) -> void:
	if pts.size() < 2:
		return
	var rings: Array = []
	for i in range(pts.size()):
		var t: float = float(i) / float(pts.size() - 1)
		var r: float = lerpf(r0, r1, t)
		var p: Vector3 = pts[i]
		var tang: Vector3
		if i == 0:
			tang = ((pts[1] as Vector3) - p).normalized()
		elif i == pts.size() - 1:
			tang = (p - (pts[i - 1] as Vector3)).normalized()
		else:
			tang = ((pts[i + 1] as Vector3) - (pts[i - 1] as Vector3)).normalized()
		if tang.length_squared() < 1e-6:
			tang = Vector3.RIGHT
		var up_ref := Vector3.UP if absf(tang.dot(Vector3.UP)) < 0.92 else Vector3.FORWARD
		var u_ax := tang.cross(up_ref).normalized()
		var v_ax := tang.cross(u_ax).normalized()
		var ring: Array = []
		for s in range(segs + 1):
			var a: float = TAU * float(s) / float(segs)
			ring.append(p + (u_ax * cos(a) + v_ax * sin(a)) * r)
		rings.append(ring)
	for i in range(rings.size() - 1):
		var r_a: Array = rings[i]
		var r_b: Array = rings[i + 1]
		for s in range(segs):
			var a0: Vector3 = r_a[s]
			var a1: Vector3 = r_a[s + 1]
			var b0: Vector3 = r_b[s]
			var b1: Vector3 = r_b[s + 1]
			st.set_uv(Vector2(0, 0)); st.add_vertex(a0)
			st.set_uv(Vector2(1, 0)); st.add_vertex(b0)
			st.set_uv(Vector2(1, 1)); st.add_vertex(b1)
			st.set_uv(Vector2(0, 0)); st.add_vertex(a0)
			st.set_uv(Vector2(1, 1)); st.add_vertex(b1)
			st.set_uv(Vector2(0, 1)); st.add_vertex(a1)


func _get_or_build_menpo_mesh(variant: String) -> ArrayMesh:
	if _menpo_mesh_cache.has(variant):
		return _menpo_mesh_cache[variant] as ArrayMesh
	var mesh := ArrayMesh.new()
	var lacquer_col := Color(0.46, 0.10, 0.09) if variant == "daimyo" else Color(0.66, 0.12, 0.10)
	var gold_col := Color(0.92, 0.72, 0.24)
	var tooth_col := Color(0.94, 0.89, 0.72)

	# Surface 0: Sculpted Lacquered Menpo Cheek, Nose & Jaw Plate (x in [-0.21..+0.21], y in [-0.075..+0.24], z proud in front +0.20..+0.45)
	var st_plate := SurfaceTool.new()
	st_plate.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 20
	var rows: int = 12
	var grid: Array = []
	for iy in range(rows + 1):
		var v: float = float(iy) / float(rows) # 0=chin, 1=cheekbones/nose bridge
		var row_pts: Array = []
		for ix in range(cols + 1):
			var u: float = (float(ix) / float(cols)) * 2.0 - 1.0 # -1..+1
			var au: float = absf(u)
			var half_w: float = lerpf(0.118, 0.212, pow(v, 0.62)) * (1.0 - 0.06 * maxf(0.0, v - 0.85))
			var px: float = u * half_w
			var nose_peak: float = exp(-u * u * 16.0) * smoothstep(0.48, 0.92, v) * 0.048
			var cheek_scoop: float = -exp(-pow(au - 0.56, 2.0) * 14.0) * smoothstep(0.75, 1.0, v) * 0.022
			var py: float = lerpf(-0.078, 0.205, v) + nose_peak + cheek_scoop
			var wrap_z: float = 0.376 - (au * au) * 0.155
			var chin_proj: float = exp(-v * v * 28.0) * (1.0 - au * 0.6) * 0.036
			var cheek_ridge: float = exp(-pow(v - 0.62, 2.0) * 20.0) * exp(-pow(au - 0.42, 2.0) * 9.0) * 0.030
			var nose_proj: float = exp(-u * u * 22.0) * smoothstep(0.42, 0.96, v) * 0.058
			var mouth_recess: float = -exp(-pow((v - 0.28) / 0.14, 2.0)) * exp(-pow(u / 0.36, 2.0)) * 0.026
			var pz: float = wrap_z + chin_proj + cheek_ridge + nose_proj + mouth_recess
			row_pts.append(Vector3(px, py, pz))
		grid.append(row_pts)
	var thick_back := Vector3(0.0, 0.0, -0.024)
	for iy in range(rows):
		var r0: Array = grid[iy]
		var r1: Array = grid[iy + 1]
		for ix in range(cols):
			var p00: Vector3 = r0[ix]; var p10: Vector3 = r0[ix + 1]
			var p01: Vector3 = r1[ix]; var p11: Vector3 = r1[ix + 1]
			# Outward CW winding (+Z normal toward viewer)
			st_plate.set_uv(Vector2(0, 0)); st_plate.add_vertex(p00)
			st_plate.set_uv(Vector2(0, 1)); st_plate.add_vertex(p01)
			st_plate.set_uv(Vector2(1, 1)); st_plate.add_vertex(p11)
			st_plate.set_uv(Vector2(0, 0)); st_plate.add_vertex(p00)
			st_plate.set_uv(Vector2(1, 1)); st_plate.add_vertex(p11)
			st_plate.set_uv(Vector2(1, 0)); st_plate.add_vertex(p10)
			# Inner shell
			st_plate.set_uv(Vector2(0, 0)); st_plate.add_vertex(p00 + thick_back)
			st_plate.set_uv(Vector2(1, 0)); st_plate.add_vertex(p10 + thick_back)
			st_plate.set_uv(Vector2(1, 1)); st_plate.add_vertex(p11 + thick_back)
			st_plate.set_uv(Vector2(0, 0)); st_plate.add_vertex(p00 + thick_back)
			st_plate.set_uv(Vector2(1, 1)); st_plate.add_vertex(p11 + thick_back)
			st_plate.set_uv(Vector2(0, 1)); st_plate.add_vertex(p01 + thick_back)
	# Layered urushi chin/throat guard (Yodarekake) tiers below chin
	for tier in range(2):
		var ty: float = -0.095 - float(tier) * 0.036
		var tw: float = 0.132 + float(tier) * 0.024
		var tz: float = 0.332 - float(tier) * 0.022
		for side in [-1.0, 1.0]:
			var seg_pts := [
				Vector3(0.0, ty, tz + 0.015),
				Vector3(side * tw * 0.55, ty + 0.005, tz),
				Vector3(side * tw, ty + 0.015, tz - 0.045),
			]
			_append_tapered_tube_to_st(st_plate, seg_pts, 0.015, 0.012, 7)
	_add_comic_surface(st_plate, mesh, lacquer_col, 0.36, 0.18, true)

	# Surface 1: Gilded Gold Sweeping Kuchihige Mustache, Nose/Cheek Trim & Yodarekake Gold Rivet Rim
	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var must_pts := [
			Vector3(side * 0.016, 0.042, 0.412),
			Vector3(side * 0.068, 0.048, 0.398),
			Vector3(side * 0.132, 0.068, 0.362),
			Vector3(side * 0.188, 0.108, 0.312),
			Vector3(side * 0.214, 0.155, 0.270),
		]
		_append_tapered_tube_to_st(st_gold, must_pts, 0.016, 0.005, 8)
		var trim_pts := [
			Vector3(0.0, 0.242, 0.416),
			Vector3(side * 0.055, 0.200, 0.392),
			Vector3(side * 0.125, 0.180, 0.346),
			Vector3(side * 0.195, 0.188, 0.270),
		]
		_append_tapered_tube_to_st(st_gold, trim_pts, 0.010, 0.008, 7)
	_append_tapered_tube_to_st(st_gold, [
		Vector3(-0.105, -0.026, 0.368),
		Vector3(-0.045, -0.049, 0.396),
		Vector3(0.0, -0.056, 0.404),
		Vector3(0.045, -0.049, 0.396),
		Vector3(0.105, -0.026, 0.368),
	], 0.011, 0.011, 7)
	_append_tapered_tube_to_st(st_gold, [
		Vector3(-0.152, -0.122, 0.262),
		Vector3(-0.078, -0.136, 0.310),
		Vector3(0.0, -0.144, 0.326),
		Vector3(0.078, -0.136, 0.310),
		Vector3(0.152, -0.122, 0.262),
	], 0.010, 0.010, 7)
	_add_comic_surface(st_gold, mesh, gold_col, 0.24, 0.82)

	# Surface 2: Curved Sculpted Ivory-Gold Oni Fangs + Teeth Row
	var st_fang := SurfaceTool.new()
	st_fang.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		_append_tapered_tube_to_st(st_fang, [
			Vector3(side * 0.046, -0.020, 0.376),
			Vector3(side * 0.048, 0.008, 0.392),
			Vector3(side * 0.042, 0.036, 0.388),
		], 0.013, 0.002, 7)
	_append_tapered_tube_to_st(st_fang, [
		Vector3(-0.034, -0.008, 0.376),
		Vector3(0.0, -0.011, 0.384),
		Vector3(0.034, -0.008, 0.376),
	], 0.008, 0.008, 6)
	_add_comic_surface(st_fang, mesh, tooth_col, 0.38, 0.15)

	_menpo_mesh_cache[variant] = mesh
	return mesh


func _upgrade_unit_weapons_and_masks(node: Node3D, kind: int, hooks: Dictionary, is_enemy: bool = false) -> void:
	# 1. Swap cleaver curved_dao -> real Samurai curved katana/odachi/tachi mesh!
	var kat_info := _get_samurai_katana_info()
	if not kat_info.is_empty():
		var dao := node.find_child("curved_dao", true, false) as MeshInstance3D
		if dao != null:
			var sam_mesh: Mesh = kat_info["mesh"] as Mesh
			var sam_xf: Transform3D = kat_info["transform"] as Transform3D
			dao.mesh = sam_mesh
			for si in range(dao.get_surface_override_material_count()):
				dao.set_surface_override_material(si, null)
			if kind == 8: # Daimyo Odachi (+36% longer than regular Samurai katana!)
				dao.transform = Transform3D(sam_xf.basis.scaled_local(Vector3(1.16, 1.36, 1.18)), Vector3.ZERO)
			elif kind == 12: # Tokugawa Hatamoto refined elite katana
				dao.transform = Transform3D(sam_xf.basis.scaled_local(Vector3(1.06, 1.12, 1.06)), Vector3.ZERO)
			elif kind == 11: # Takeda Akazonae — centered palm grip & clean forward-upward Tachi basis!
				var aka_b := Basis(Quaternion(0.707, 0.028, -0.028, 0.707).normalized()).scaled_local(Vector3(1.05, 1.12, 1.05))
				dao.transform = Transform3D(aka_b, Vector3.ZERO)
				hooks["akazonae_sword"] = dao
			elif kind == 4: # Kiba Cavalry — centered palm grip & clean forward-upward Tachi basis!
				var cav_b := Basis(Quaternion(0.707, 0.028, -0.028, 0.707).normalized()).scaled_local(Vector3(1.0, 1.05, 1.0))
				dao.transform = Transform3D(cav_b, Vector3.ZERO)

	# 2. Hide ugly blocky Daimyo chest overlay (leaving sculpted red & gold laced armor cleanly visible)
	#    & mount anatomical Samurai Menpō face mask (Ruby for enemy Daimyo, Sapphire Blue for friendly Daimyo)!
	var sculpted_menpo_scene := load("res://assets/raw_glb/units/prop_samurai_menpo.glb") as PackedScene
	if kind == 8:
		var ugly_chest := node.find_child("Daimyo_OYoroiArmor", true, false) as MeshInstance3D
		if ugly_chest != null:
			ugly_chest.visible = false
		var old_mask := node.find_child("Daimyo_OniWarMask", true, false) as MeshInstance3D
		if old_mask != null and old_mask.get_parent() != null:
			old_mask.visible = false
			if sculpted_menpo_scene != null:
				var m_inst := sculpted_menpo_scene.instantiate() as Node3D
				if m_inst != null:
					m_inst.name = "Daimyo_SculptedMenpo"
					_apply_daimyo_gem_menpo_materials(m_inst, is_enemy)
					m_inst.transform = old_mask.transform
					old_mask.get_parent().add_child(m_inst)
					hooks["daimyo_menpo_node"] = m_inst
					hooks["daimyo_menpo_enemy"] = is_enemy
			else:
				var menpo := MeshInstance3D.new()
				menpo.name = "Daimyo_SculptedMenpo"
				var plate_c := Color(0.95, 0.09, 0.24) if is_enemy else Color(0.10, 0.48, 1.00)
				menpo.mesh = _get_or_build_menpo_mesh("daimyo_%s" % ("ruby" if is_enemy else "sapphire"))
				var fallback_mat := _factory.make_comic_material(plate_c, false, Color.WHITE, false, 0.14, 0.62, plate_c, 0.42)
				menpo.set_surface_override_material(0, fallback_mat)
				menpo.transform = old_mask.transform
				old_mask.get_parent().add_child(menpo)
	elif kind == 11:
		var head_att := node.find_child("prop-head", true, false) as Node3D
		if head_att != null:
			var face_mi := head_att.find_child("Cube_020", true, false) as MeshInstance3D
			if face_mi != null:
				if sculpted_menpo_scene != null:
					var m_inst_a := sculpted_menpo_scene.instantiate() as Node3D
					if m_inst_a != null:
						m_inst_a.name = "Akazonae_SculptedMenpo"
						_apply_akazonae_menpo_materials(m_inst_a)
						m_inst_a.transform = face_mi.transform * Transform3D(Basis.from_scale(Vector3(0.94, 0.94, 0.94)), Vector3(0.0, 0.0, 0.075))
						head_att.add_child(m_inst_a)
				else:
					var menpo_a := MeshInstance3D.new()
					menpo_a.name = "Akazonae_SculptedMenpo"
					menpo_a.mesh = _get_or_build_menpo_mesh("akazonae")
					menpo_a.transform = face_mi.transform * Transform3D(Basis.from_scale(Vector3(0.94, 0.94, 0.94)), Vector3(0.0, 0.0, 0.075))
					head_att.add_child(menpo_a)


func _make_menpo_surface_mat(
	src_mat: Material, tint: Color, rough: float, metal: float,
	rim_col: Color, rim_str: float, em_col: Color, em_str: float, vibrance: float = 1.40
) -> ShaderMaterial:
	var sm: ShaderMaterial
	if src_mat is ShaderMaterial:
		sm = (src_mat as ShaderMaterial).duplicate() as ShaderMaterial
	else:
		sm = _factory.make_comic_material(tint, false, Color.WHITE, false, rough, metal, em_col, em_str).duplicate() as ShaderMaterial
	# Preserve sculpted normal map from GLB while replacing dark charcoal albedo tex with pure _white_tex so jewel color glows cleanly!
	if _factory != null and _factory._white_tex != null:
		sm.set_shader_parameter("tex_albedo", _factory._white_tex)
		sm.set_shader_parameter("tex_emission", _factory._white_tex)
	sm.set_shader_parameter("albedo_tint", tint)
	sm.set_shader_parameter("roughness_default", rough)
	sm.set_shader_parameter("metallic_default", metal)
	sm.set_shader_parameter("use_player_color", false)
	sm.set_shader_parameter("rim_light_color", rim_col)
	sm.set_shader_parameter("rim_strength", rim_str)
	sm.set_shader_parameter("emission_tint", em_col)
	sm.set_shader_parameter("emission_strength", em_str)
	sm.set_shader_parameter("pigment_vibrance", vibrance)
	sm.set_shader_parameter("cavity_ink_strength", 0.28)
	if sm.next_pass is ShaderMaterial:
		var np := (sm.next_pass as ShaderMaterial).duplicate() as ShaderMaterial
		np.set_shader_parameter("outline_scale", 0.96)
		sm.next_pass = np
	return sm


func _apply_daimyo_gem_menpo_materials(root_n: Node, is_enemy: bool) -> void:
	# Enemy Daimyo -> faceted crimson Ruby gemstone Menpō; Player/Allied Daimyo -> royal Sapphire Blue gemstone Menpō!
	var face_col := Color(0.96, 0.09, 0.24) if is_enemy else Color(0.10, 0.48, 1.00)
	var face_rim := Color(1.00, 0.46, 0.58) if is_enemy else Color(0.50, 0.88, 1.00)
	var face_em := Color(0.90, 0.05, 0.18) if is_enemy else Color(0.08, 0.36, 0.98)
	var lame_col := Color(0.72, 0.05, 0.16) if is_enemy else Color(0.06, 0.28, 0.86)
	var lame_rim := Color(1.00, 0.38, 0.48) if is_enemy else Color(0.40, 0.80, 1.00)
	var lame_em := Color(0.72, 0.04, 0.14) if is_enemy else Color(0.05, 0.24, 0.82)

	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.material_override = null
			if mi.mesh != null:
				var scnt := mi.mesh.get_surface_count()
				for si in range(scnt):
					var sname: String = str(mi.mesh.surface_get_name(si)).to_lower()
					var src_m := mi.mesh.surface_get_material(si)
					var out_m: ShaderMaterial
					if "gold" in sname or "hair" in sname:
						out_m = _make_menpo_surface_mat(src_m, Color(1.00, 0.82, 0.28), 0.18, 0.88, Color(1.0, 0.92, 0.55), 1.35, Color(0.96, 0.72, 0.18), 0.18, 1.25)
					elif "teeth" in sname or "ivory" in sname or "fang" in sname:
						out_m = _make_menpo_surface_mat(src_m, Color(0.97, 0.93, 0.84), 0.26, 0.04, Color(1.0, 0.96, 0.88), 0.90, Color(0.95, 0.90, 0.78), 0.08, 1.15)
					elif "crimson" in sname or "lacquer" in sname or si == 1:
						out_m = _make_menpo_surface_mat(src_m, lame_col, 0.14, 0.48, lame_rim, 1.55, lame_em, 0.32, 1.45)
					else:
						out_m = _make_menpo_surface_mat(src_m, face_col, 0.10, 0.62, face_rim, 1.75, face_em, 0.48, 1.50)
					mi.set_surface_override_material(si, out_m)
		for ch in cur.get_children():
			stack.append(ch)


func _apply_akazonae_menpo_materials(root_n: Node) -> void:
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.material_override = null
			if mi.mesh != null:
				var scnt := mi.mesh.get_surface_count()
				for si in range(scnt):
					var sname: String = str(mi.mesh.surface_get_name(si)).to_lower()
					var src_m := mi.mesh.surface_get_material(si)
					var out_m: ShaderMaterial
					if "gold" in sname or "hair" in sname:
						out_m = _make_menpo_surface_mat(src_m, Color(0.96, 0.76, 0.24), 0.22, 0.86, Color(1.0, 0.90, 0.50), 1.15, Color(0.90, 0.66, 0.16), 0.12, 1.25)
					elif "teeth" in sname or "ivory" in sname or "fang" in sname:
						out_m = _make_menpo_surface_mat(src_m, Color(0.95, 0.90, 0.78), 0.32, 0.04, Color(1.0, 0.95, 0.85), 0.75, Color.BLACK, 0.0, 1.15)
					elif "crimson" in sname or "lacquer" in sname or si == 1:
						out_m = _make_menpo_surface_mat(src_m, Color(0.66, 0.08, 0.08), 0.22, 0.18, Color(0.98, 0.35, 0.30), 1.10, Color(0.55, 0.05, 0.05), 0.14, 1.35)
					else:
						out_m = _make_menpo_surface_mat(src_m, Color(0.54, 0.11, 0.10), 0.28, 0.54, Color(0.95, 0.34, 0.28), 1.05, Color(0.45, 0.06, 0.06), 0.12, 1.30)
					mi.set_surface_override_material(si, out_m)
		for ch in cur.get_children():
			stack.append(ch)


func _rebuild_mesh_keeping_surfaces(src: ArrayMesh, keep_indices: Array[int]) -> ArrayMesh:
	var dst := ArrayMesh.new()
	if src == null:
		return dst
	for si in keep_indices:
		if si < 0 or si >= src.get_surface_count():
			continue
		var arr := src.surface_get_arrays(si)
		var fmt := src.surface_get_format(si)
		var new_idx := dst.get_surface_count()
		dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
		var mat := src.surface_get_material(si)
		if mat != null:
			dst.surface_set_material(new_idx, mat)
		dst.surface_set_name(new_idx, src.surface_get_name(si))
	return dst


func _prepare_jorogumo_clean_meshes(node: Node3D) -> void:
	var skirt_mi := node.find_child("Jorogumo_MaidenSkirt", true, false) as MeshInstance3D
	if skirt_mi != null and skirt_mi.mesh is ArrayMesh:
		if _joro_skirt_clean_mesh == null:
			_joro_skirt_clean_mesh = _rebuild_mesh_keeping_surfaces(skirt_mi.mesh as ArrayMesh, [0])
		skirt_mi.mesh = _joro_skirt_clean_mesh
		for si in range(skirt_mi.get_surface_override_material_count()):
			skirt_mi.set_surface_override_material(si, null)

	var body_mi := node.find_child("Jorogumo_Body", true, false) as MeshInstance3D
	if body_mi != null and body_mi.mesh is ArrayMesh:
		if _joro_body_clean_mesh == null:
			var keep: Array[int] = []
			var src_b := body_mi.mesh as ArrayMesh
			for bi in range(src_b.get_surface_count()):
				if src_b.surface_get_name(bi) != "Joro_Eye" and bi != 3:
					keep.append(bi)
			_joro_body_clean_mesh = _rebuild_mesh_keeping_surfaces(src_b, keep)
		body_mi.mesh = _joro_body_clean_mesh
		for si in range(body_mi.get_surface_override_material_count()):
			body_mi.set_surface_override_material(si, null)


func _eval_joro_face_pt(u: float, v: float) -> Vector3:
	var au: float = absf(u)
	var width_env: float = lerpf(0.038, 0.082, pow(sin(v * PI * 0.78), 0.68))
	var px: float = u * width_env
	var py: float = lerpf(-0.074, 0.096, v)
	var arch: float = sqrt(maxf(0.02, 1.0 - au * au * 0.85))
	var nose: float = exp(-u * u * 12.0) * smoothstep(0.30, 0.56, v) * smoothstep(0.84, 0.58, v) * 0.011
	var cheek_lift: float = exp(-pow(au - 0.42, 2.0) * 14.0) * exp(-pow(v - 0.50, 2.0) * 18.0) * 0.006
	var forehead_tuck: float = -smoothstep(0.72, 1.0, v) * 0.038
	var pz: float = 0.082 + arch * 0.056 + nose + cheek_lift + forehead_tuck
	return Vector3(px, py, pz)


func _get_or_build_joro_face_mesh() -> ArrayMesh:
	if _joro_face_mesh != null:
		return _joro_face_mesh
	var mesh := ArrayMesh.new()
	# Surface 0: Sculpted Alabaster Porcelain Oiran Face Contour (smooth oval hairline, proud of low-poly geometry)
	var st_skin := SurfaceTool.new()
	st_skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 26
	var rows: int = 20
	var grid: Array = []
	for iy in range(rows + 1):
		var v: float = float(iy) / float(rows)
		var rpts: Array = []
		for ix in range(cols + 1):
			var u: float = (float(ix) / float(cols)) * 2.0 - 1.0
			rpts.append(_eval_joro_face_pt(u, v))
		grid.append(rpts)
	for iy in range(rows):
		var r0: Array = grid[iy]; var r1: Array = grid[iy + 1]
		for ix in range(cols):
			st_skin.set_uv(Vector2(0, 0)); st_skin.add_vertex(r0[ix])
			st_skin.set_uv(Vector2(0, 1)); st_skin.add_vertex(r1[ix])
			st_skin.set_uv(Vector2(1, 1)); st_skin.add_vertex(r1[ix + 1])
			st_skin.set_uv(Vector2(0, 0)); st_skin.add_vertex(r0[ix])
			st_skin.set_uv(Vector2(1, 1)); st_skin.add_vertex(r1[ix + 1])
			st_skin.set_uv(Vector2(1, 0)); st_skin.add_vertex(r0[ix + 1])
	_add_comic_surface(st_skin, mesh, Color(0.95, 0.90, 0.86), 0.58, 0.0, true)

	# Helper closure via exact (u, v) sampling so facial features sit +0.0045m proud of skin with ZERO burial!
	var dz_feat := Vector3(0.0, 0.0, 0.0045)

	# Surface 1: Slender Sumi-e Arched Eyebrows & Graceful Winged Eyeliner
	var st_ink := SurfaceTool.new()
	st_ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		_append_tapered_tube_to_st(st_ink, [
			_eval_joro_face_pt(side * 0.16, 0.72) + dz_feat,
			_eval_joro_face_pt(side * 0.36, 0.76) + dz_feat,
			_eval_joro_face_pt(side * 0.56, 0.72) + dz_feat,
		], 0.0020, 0.0008, 6)
		_append_tapered_tube_to_st(st_ink, [
			_eval_joro_face_pt(side * 0.17, 0.60) + dz_feat,
			_eval_joro_face_pt(side * 0.34, 0.63) + dz_feat,
			_eval_joro_face_pt(side * 0.55, 0.65) + dz_feat,
		], 0.0026, 0.0009, 6)
	_add_comic_surface(st_ink, mesh, Color(0.08, 0.05, 0.07), 0.42, 0.05)

	# Surface 2: Haunting Golden-Amber Catlike Irises (clearly proud on upper cheek slope!)
	var st_iris := SurfaceTool.new()
	st_iris.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		_append_tapered_tube_to_st(st_iris, [
			_eval_joro_face_pt(side * 0.27, 0.58) + dz_feat,
			_eval_joro_face_pt(side * 0.38, 0.60) + dz_feat,
		], 0.0042, 0.0042, 7)
	_add_comic_surface(st_iris, mesh, Color(0.86, 0.62, 0.20), 0.25, 0.10)

	# Surface 3: Delicate Vermilion Rosebud Beni Lips
	var st_lips := SurfaceTool.new()
	st_lips.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_tapered_tube_to_st(st_lips, [
		_eval_joro_face_pt(-0.15, 0.26) + dz_feat,
		_eval_joro_face_pt(-0.06, 0.28) + dz_feat,
		_eval_joro_face_pt(0.0, 0.275) + dz_feat,
		_eval_joro_face_pt(0.06, 0.28) + dz_feat,
		_eval_joro_face_pt(0.15, 0.26) + dz_feat,
	], 0.0032, 0.0032, 6)
	_append_tapered_tube_to_st(st_lips, [
		_eval_joro_face_pt(-0.12, 0.245) + dz_feat,
		_eval_joro_face_pt(0.0, 0.235) + dz_feat,
		_eval_joro_face_pt(0.12, 0.245) + dz_feat,
	], 0.0034, 0.0034, 6)
	_add_comic_surface(st_lips, mesh, Color(0.78, 0.12, 0.18), 0.35, 0.05)

	_joro_face_mesh = mesh
	return mesh


func _get_or_build_joro_biwa_mesh() -> ArrayMesh:
	if _joro_biwa_mesh != null:
		return _joro_biwa_mesh
	var mesh := ArrayMesh.new()
	# Local Biwa coords: Y along neck/body axis (-0.28 base -> +0.50 scroll), X width, Z forward face
	# Surface 0: Deep Lacquered Rosewood Body & Angled Ebikubi Pegbox
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: int = 16
	var cols: int = 18
	var bgrid: Array = []
	for iy in range(rows + 1):
		var v: float = float(iy) / float(rows) # 0..1 across pear body y in [-0.26..+0.24]
		var py: float = lerpf(-0.26, 0.24, v)
		# Classic Japanese Biwa pear profile: broad round lower bowl peaking at v=0.30, graceful narrow waist into neck
		var profile_w: float = sin(pow(v, 0.72) * PI) * lerpf(0.205, 0.042, smoothstep(0.35, 1.0, v))
		profile_w = maxf(0.028, profile_w)
		var bowl_d: float = sin(pow(v, 0.65) * PI) * 0.058 + 0.012
		var rpts: Array = []
		for ix in range(cols + 1):
			var th: float = TAU * float(ix) / float(cols)
			var sx: float = cos(th) * profile_w
			var sz: float = -absf(sin(th)) * bowl_d if sin(th) < 0.0 else sin(th) * 0.014
			rpts.append(Vector3(sx, py, sz))
		bgrid.append(rpts)
	for iy in range(rows):
		var r0: Array = bgrid[iy]; var r1: Array = bgrid[iy + 1]
		for ix in range(cols):
			st_wood.set_uv(Vector2(0, 0)); st_wood.add_vertex(r0[ix])
			st_wood.set_uv(Vector2(1, 0)); st_wood.add_vertex(r1[ix])
			st_wood.set_uv(Vector2(1, 1)); st_wood.add_vertex(r1[ix + 1])
			st_wood.set_uv(Vector2(0, 0)); st_wood.add_vertex(r0[ix])
			st_wood.set_uv(Vector2(1, 1)); st_wood.add_vertex(r1[ix + 1])
			st_wood.set_uv(Vector2(0, 1)); st_wood.add_vertex(r0[ix + 1])
	# Tapered neck (Sao) & bent pegbox head (Ebikubi)
	_append_box_to_st(st_wood, Vector3(0.0, 0.34, 0.002), Vector3(0.022, 0.145, 0.014))
	_append_box_to_st(st_wood, Vector3(0.0, 0.505, -0.028), Vector3(0.024, 0.052, 0.018), Vector3(38.0, 0.0, 0.0))
	# Rosewood tailpiece bridge (Fukuju) at lower bowl
	_append_box_to_st(st_wood, Vector3(0.0, -0.17, 0.022), Vector3(0.044, 0.016, 0.012))
	_add_comic_surface(st_wood, mesh, Color(0.24, 0.075, 0.055), 0.34, 0.12)

	# Surface 1: Warm Cream Paulownia Wood Soundboard Face (clearly in front of bowl at +0.020!)
	var st_board := SurfaceTool.new()
	st_board.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iy in range(rows):
		var v0: float = float(iy) / float(rows)
		var v1: float = float(iy + 1) / float(rows)
		var y0: float = lerpf(-0.24, 0.22, v0); var y1: float = lerpf(-0.24, 0.22, v1)
		var w0: float = maxf(0.022, sin(pow(v0, 0.72) * PI) * lerpf(0.186, 0.036, smoothstep(0.35, 1.0, v0)))
		var w1: float = maxf(0.022, sin(pow(v1, 0.72) * PI) * lerpf(0.186, 0.036, smoothstep(0.35, 1.0, v1)))
		st_board.set_uv(Vector2(0, v0)); st_board.add_vertex(Vector3(-w0, y0, 0.021))
		st_board.set_uv(Vector2(0, v1)); st_board.add_vertex(Vector3(-w1, y1, 0.021))
		st_board.set_uv(Vector2(1, v1)); st_board.add_vertex(Vector3(w1, y1, 0.021))
		st_board.set_uv(Vector2(0, v0)); st_board.add_vertex(Vector3(-w0, y0, 0.021))
		st_board.set_uv(Vector2(1, v1)); st_board.add_vertex(Vector3(w1, y1, 0.021))
		st_board.set_uv(Vector2(1, v0)); st_board.add_vertex(Vector3(w0, y0, 0.021))
	_add_comic_surface(st_board, mesh, Color(0.86, 0.73, 0.52), 0.56, 0.0, true)

	# Surface 2: Crimson & Gold Bachigawa Pickguard + Crescent Soundholes + Silk Tassel
	var st_crim := SurfaceTool.new()
	st_crim.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box_to_st(st_crim, Vector3(0.0, -0.025, 0.024), Vector3(0.092, 0.064, 0.004))
	for sx in [-0.072, 0.072]:
		_append_tapered_tube_to_st(st_crim, [
			Vector3(sx - 0.014, 0.072, 0.024),
			Vector3(sx, 0.088, 0.025),
			Vector3(sx + 0.014, 0.072, 0.024),
		], 0.006, 0.004, 6)
	_append_tapered_tube_to_st(st_crim, [
		Vector3(0.0, -0.25, 0.0),
		Vector3(-0.012, -0.33, 0.012),
		Vector3(-0.024, -0.42, 0.020),
	], 0.011, 0.004, 7)
	_add_comic_surface(st_crim, mesh, Color(0.72, 0.11, 0.14), 0.42, 0.10)

	# Surface 3: Ivory Frets (Ji) & Turned Pegs (Tenju) + Bone Nut
	var st_ivory := SurfaceTool.new()
	st_ivory.begin(Mesh.PRIMITIVE_TRIANGLES)
	for fi in range(5):
		_append_box_to_st(st_ivory, Vector3(0.0, 0.19 + float(fi) * 0.052, 0.024), Vector3(0.026, 0.0055, 0.005))
	for pi in range(4):
		var side := -1.0 if (pi % 2 == 0) else 1.0
		var py: float = 0.478 + float(pi / 2) * 0.038
		var pz: float = -0.018 - float(pi / 2) * 0.018
		_append_tapered_tube_to_st(st_ivory, [
			Vector3(side * 0.020, py, pz),
			Vector3(side * 0.072, py + 0.006, pz),
		], 0.0055, 0.010, 7)
	_add_comic_surface(st_ivory, mesh, Color(0.95, 0.91, 0.80), 0.36, 0.05)

	# Surface 4: 4 Taut Golden Silk Strings & Gilded Bachigawa Trim
	var st_str := SurfaceTool.new()
	st_str.begin(Mesh.PRIMITIVE_TRIANGLES)
	for si in range(4):
		var x_bot: float = lerpf(-0.021, 0.021, float(si) / 3.0)
		var x_top: float = lerpf(-0.013, 0.013, float(si) / 3.0)
		_append_tapered_tube_to_st(st_str, [
			Vector3(x_bot, -0.17, 0.031),
			Vector3(x_top, 0.46, 0.025),
		], 0.0024, 0.0022, 5)
	_add_comic_surface(st_str, mesh, Color(0.92, 0.74, 0.26), 0.24, 0.82)

	_joro_biwa_mesh = mesh
	return mesh


func _attach_jorogumo_masterpiece_visuals(
	node: Node3D, skeleton: Skeleton3D, team: int, tcol: Color,
	strip_hull: bool, hooks: Dictionary, mesh_surfaces: Array
) -> void:
	if skeleton == null:
		return
	# 1. Sculpted Porcelain Oiran Face on Head bone (replaces creepy orange cube blobs cleanly!)
	if skeleton.find_bone("Head") >= 0:
		var hba := BoneAttachment3D.new()
		hba.name = "JorogumoOiranFaceAttach"
		hba.bone_name = "Head"
		skeleton.add_child(hba)
		var face_mi := MeshInstance3D.new()
		face_mi.name = "Jorogumo_OiranFace"
		face_mi.mesh = _get_or_build_joro_face_mesh()
		_apply_unit_lod_ranges(face_mi, true, false)
		for s in range(face_mi.mesh.get_surface_count()):
			var mat := face_mi.get_active_material(s)
			if mat is ShaderMaterial:
				var shared_m := _get_shared_team_material(mat as ShaderMaterial, team, tcol, strip_hull)
				if shared_m != mat:
					face_mi.set_surface_override_material(s, shared_m)
				mesh_surfaces.append([face_mi, s, shared_m])
		hba.add_child(face_mi)

	# 2. High Layered Crimson-Gold Silk Kimono Collar (Eri) on Neck bone
	if skeleton.find_bone("Neck") >= 0:
		var nba := BoneAttachment3D.new()
		nba.name = "JorogumoCollarAttach"
		nba.bone_name = "Neck"
		skeleton.add_child(nba)
		var collar_mi := MeshInstance3D.new()
		collar_mi.name = "Jorogumo_SilkCollar"
		var cmesh := ArrayMesh.new()
		var st_c := SurfaceTool.new()
		st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			_append_tapered_tube_to_st(st_c, [
				Vector3(0.0, -0.055, 0.088),
				Vector3(side * 0.058, 0.008, 0.068),
				Vector3(side * 0.072, 0.055, -0.048),
				Vector3(0.0, 0.068, -0.082),
			], 0.022, 0.022, 8)
		_add_comic_surface(st_c, cmesh, Color(0.58, 0.08, 0.13), 0.45, 0.08)
		var st_cg := SurfaceTool.new()
		st_cg.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			_append_tapered_tube_to_st(st_cg, [
				Vector3(0.0, -0.046, 0.094),
				Vector3(side * 0.050, 0.012, 0.074),
				Vector3(side * 0.062, 0.056, -0.040),
			], 0.008, 0.008, 6)
		_add_comic_surface(st_cg, cmesh, Color(0.88, 0.68, 0.22), 0.25, 0.78)
		collar_mi.mesh = cmesh
		_apply_unit_lod_ranges(collar_mi, true, false)
		for s in range(cmesh.get_surface_count()):
			var mat := collar_mi.get_active_material(s)
			if mat is ShaderMaterial:
				var shared_m := _get_shared_team_material(mat as ShaderMaterial, team, tcol, strip_hull)
				if shared_m != mat:
					collar_mi.set_surface_override_material(s, shared_m)
				mesh_surfaces.append([collar_mi, s, shared_m])
		nba.add_child(collar_mi)

	# 3. Ornate Pear-Shaped Japanese Biwa Lute (Chest) + Ivory Bachi Plectrum (HandR)
	var biwa_nodes: Array = []
	if skeleton.find_bone("Chest") >= 0:
		var bba := BoneAttachment3D.new()
		bba.name = "JorogumoBiwaAttach"
		bba.bone_name = "Chest"
		skeleton.add_child(bba)
		var biwa_mi := MeshInstance3D.new()
		biwa_mi.name = "Jorogumo_OrnateBiwa"
		biwa_mi.mesh = _get_or_build_joro_biwa_mesh()
		biwa_mi.position = Vector3(0.08, 0.04, 0.25)
		biwa_mi.rotation_degrees = Vector3(-14.0, 16.0, -34.0)
		_apply_unit_lod_ranges(biwa_mi, true, false)
		for s in range(biwa_mi.mesh.get_surface_count()):
			var mat := biwa_mi.get_active_material(s)
			if mat is ShaderMaterial:
				var shared_m := _get_shared_team_material(mat as ShaderMaterial, team, tcol, strip_hull)
				if shared_m != mat:
					biwa_mi.set_surface_override_material(s, shared_m)
				mesh_surfaces.append([biwa_mi, s, shared_m])
		bba.add_child(biwa_mi)
		biwa_nodes.append(biwa_mi)

	if skeleton.find_bone("HandR") >= 0:
		var rba := BoneAttachment3D.new()
		rba.name = "JorogumoBachiAttach"
		rba.bone_name = "HandR"
		skeleton.add_child(rba)
		var bachi_mi := MeshInstance3D.new()
		bachi_mi.name = "Jorogumo_IvoryBachi"
		var bmesh := ArrayMesh.new()
		var st_b := SurfaceTool.new()
		st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_box_to_st(st_b, Vector3(0.0, 0.055, 0.025), Vector3(0.011, 0.055, 0.005))
		_append_box_to_st(st_b, Vector3(0.0, 0.115, 0.032), Vector3(0.042, 0.028, 0.004), Vector3(12.0, 0.0, 0.0))
		_add_comic_surface(st_b, bmesh, Color(0.95, 0.91, 0.80), 0.34, 0.05)
		bachi_mi.mesh = bmesh
		bachi_mi.rotation_degrees = Vector3(24.0, -18.0, 12.0)
		_apply_unit_lod_ranges(bachi_mi, true, false)
		for s in range(bmesh.get_surface_count()):
			var mat := bachi_mi.get_active_material(s)
			if mat is ShaderMaterial:
				var shared_m := _get_shared_team_material(mat as ShaderMaterial, team, tcol, strip_hull)
				if shared_m != mat:
					bachi_mi.set_surface_override_material(s, shared_m)
				mesh_surfaces.append([bachi_mi, s, shared_m])
		rba.add_child(bachi_mi)
		biwa_nodes.append(bachi_mi)
	if not biwa_nodes.is_empty():
		hooks["joro_biwa_nodes"] = biwa_nodes


func _prepare_dragon_cannon_clean_anims(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	var lib_name := &""
	var lib := ap.get_animation_library(lib_name)
	if lib == null:
		return
	var cloned_lib := lib.duplicate(false) as AnimationLibrary
	var changed := false
	for raw_name in ["Idle", "Walk", "Run", "Attack"]:
		if not cloned_lib.has_animation(raw_name):
			continue
		var src := cloned_lib.get_animation(raw_name)
		if src == null:
			continue
		var clean := src.duplicate(true) as Animation
		if raw_name == "Attack":
			clean.loop_mode = Animation.LOOP_NONE
		else:
			clean.loop_mode = Animation.LOOP_LINEAR
			# Strip jittery Cannon_Root / Barrel_Recoil bobbing & broken Wheel_FL..RR flip tracks
			for ti in range(clean.get_track_count()):
				var tp := String(clean.track_get_path(ti))
				if tp.ends_with(":Wheel_FL") or tp.ends_with(":Wheel_FR") or tp.ends_with(":Wheel_RL") or tp.ends_with(":Wheel_RR") or tp.ends_with(":Cannon_Root") or tp.ends_with(":Barrel_Recoil"):
					clean.track_set_enabled(ti, false)
		cloned_lib.add_animation(StringName(raw_name), clean)
		changed = true
	if changed:
		ap.remove_animation_library(lib_name)
		ap.add_animation_library(lib_name, cloned_lib)


func _prepare_ozutsu_clean_anim(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	if not ap.has_animation("Attack"):
		return
	var src_anim := ap.get_animation("Attack")
	if src_anim == null:
		return
	var clean := src_anim.duplicate(true) as Animation
	clean.loop_mode = Animation.LOOP_NONE
	# Disable Tb_Root position bounce (track 0 jumps 1.33m vertically/backwards!) so the siege carriage stays rock-solid!
	if clean.get_track_count() > 0:
		clean.track_set_enabled(0, false)
	var lib_name := &""
	var lib := ap.get_animation_library(lib_name)
	if lib != null:
		var cloned_lib := lib.duplicate(false) as AnimationLibrary
		cloned_lib.add_animation(&"Attack", clean)
		ap.remove_animation_library(lib_name)
		ap.add_animation_library(lib_name, cloned_lib)
	ap.speed_scale = 0.0


func _build_ozutsu_wheel_mesh(oak_mat: Material, iron_mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var r_rim := 0.355
	var st_oak := SurfaceTool.new()
	st_oak.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Oak wooden wheel rim ring (in YZ plane with axle along X)
	var rim_segs: int = 18
	for i in range(rim_segs):
		var a0: float = TAU * float(i) / float(rim_segs)
		var a1: float = TAU * float(i + 1) / float(rim_segs)
		var p0 := Vector3(0.0, cos(a0) * r_rim, sin(a0) * r_rim)
		var p1 := Vector3(0.0, cos(a1) * r_rim, sin(a1) * r_rim)
		_append_tapered_tube_to_st(st_oak, [p0, p1], 0.044, 0.044, 6)
	# 6 heavy oak spokes radiating from hub
	for sp in range(6):
		var sa: float = TAU * float(sp) / 6.0
		_append_tapered_tube_to_st(st_oak, [
			Vector3(0.0, 0.0, 0.0),
			Vector3(0.0, cos(sa) * (r_rim - 0.02), sin(sa) * (r_rim - 0.02)),
		], 0.032, 0.025, 6)
	st_oak.generate_normals()
	st_oak.set_material(oak_mat)
	st_oak.commit(mesh)

	var st_iron := SurfaceTool.new()
	st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Outer forged iron tire band + central iron hub cap
	for i in range(rim_segs):
		var a0: float = TAU * float(i) / float(rim_segs)
		var a1: float = TAU * float(i + 1) / float(rim_segs)
		_append_tapered_tube_to_st(st_iron, [
			Vector3(0.0, cos(a0) * (r_rim + 0.026), sin(a0) * (r_rim + 0.026)),
			Vector3(0.0, cos(a1) * (r_rim + 0.026), sin(a1) * (r_rim + 0.026)),
		], 0.024, 0.024, 6)
	_append_tapered_tube_to_st(st_iron, [Vector3(-0.07, 0.0, 0.0), Vector3(0.07, 0.0, 0.0)], 0.088, 0.088, 10)
	st_iron.generate_normals()
	st_iron.set_material(iron_mat)
	st_iron.commit(mesh)
	return mesh


func _attach_ozutsu_wheels_and_crew(node: Node3D, skeleton: Skeleton3D, team: int, tcol: Color, base_sc: float, hooks: Dictionary) -> void:
	var is_dragon_cannon := (node.find_child("Ozutsu_Armature", true, false) != null)
	hooks["is_dragon_cannon"] = is_dragon_cannon
	if not is_dragon_cannon:
		# Legacy trebuchet fallback: lift carriage + add programmatic wheels & boulder
		var tb_root := node.find_child("Trebuchet_Armature_Tb_Root", true, false) as Node3D
		if tb_root != null:
			tb_root.position.y += 0.26

		var oak_mat := _factory.make_comic_material(Color(0.36, 0.22, 0.11), false, Color.WHITE, false, 0.80, 0.04)
		var iron_mat := _factory.make_comic_material(Color(0.18, 0.19, 0.21), false, Color.WHITE, false, 0.44, 0.72)
		var wheel_mesh := _build_ozutsu_wheel_mesh(oak_mat, iron_mat)

		var rig := Node3D.new()
		rig.name = "OzutsuWheelsRig"
		node.add_child(rig)

		var wheel_nodes: Array = []
		var wheel_positions := [
			Vector3(-0.82, 0.36, 0.92), Vector3(0.82, 0.36, 0.92),
			Vector3(-0.82, 0.36, -2.45), Vector3(0.82, 0.36, -2.45),
		]
		for wi in range(wheel_positions.size()):
			var wmi := MeshInstance3D.new()
			wmi.name = "OzutsuWheel_%d" % wi
			wmi.mesh = wheel_mesh
			wmi.position = wheel_positions[wi]
			_apply_unit_lod_ranges(wmi, true, false)
			rig.add_child(wmi)
			wheel_nodes.append(wmi)
		hooks["ozutsu_wheels"] = wheel_nodes

		var beam_mesh := ArrayMesh.new()
		var st_beams := SurfaceTool.new()
		st_beams.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_tapered_tube_to_st(st_beams, [Vector3(-0.86, 0.36, 0.92), Vector3(0.86, 0.36, 0.92)], 0.055, 0.055, 8)
		_append_tapered_tube_to_st(st_beams, [Vector3(-0.86, 0.36, -2.45), Vector3(0.86, 0.36, -2.45)], 0.055, 0.055, 8)
		for side in [-1.0, 1.0]:
			_append_tapered_tube_to_st(st_beams, [
				Vector3(side * 0.56, 0.52, 0.92),
				Vector3(side * 0.58, 0.62, 1.98),
			], 0.044, 0.036, 7)
		_append_tapered_tube_to_st(st_beams, [Vector3(-0.62, 0.61, 1.92), Vector3(0.62, 0.61, 1.92)], 0.030, 0.030, 7)
		st_beams.generate_normals()
		st_beams.set_material(oak_mat)
		st_beams.commit(beam_mesh)
		var beams_mi := MeshInstance3D.new()
		beams_mi.name = "OzutsuAxlesAndShafts"
		beams_mi.mesh = beam_mesh
		_apply_unit_lod_ranges(beams_mi, true, false)
		rig.add_child(beams_mi)

		if skeleton != null and skeleton.find_bone("prop_projectile") >= 0:
			var pba := BoneAttachment3D.new()
			pba.name = "OzutsuBoulderAttach"
			pba.bone_name = "prop_projectile"
			skeleton.add_child(pba)
			var bmi := MeshInstance3D.new()
			bmi.name = "OzutsuLoadedBoulder"
			var bsm := SphereMesh.new()
			bsm.radius = 0.72; bsm.height = 1.44; bsm.radial_segments = 8; bsm.rings = 5
			bmi.mesh = bsm
			bmi.material_override = _factory.make_comic_material(Color(0.38, 0.37, 0.35), false, Color.WHITE, false, 0.92, 0.02)
			bmi.visible = false
			pba.add_child(bmi)
			hooks["ozutsu_boulder"] = bmi
	else:
		# Lord Shen Imperial Dragon Cannon: cache Wheel_FL..RR bone indices & rest rotations for smooth procedural spin!
		if skeleton != null:
			var dc_wb: Array = []
			for wn in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
				var bi := skeleton.find_bone(wn)
				if bi >= 0:
					dc_wb.append([bi, skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()])
			if not dc_wb.is_empty():
				hooks["dc_wheel_bones"] = dc_wb

	# 3. 2 Live Clan Crew Soldiers (unit_ashigaru, scaled back to real human stature 1.0 / base_sc, spears hidden)
	var crew_pref := _factory.find_prefab("unit_ashigaru")
	if crew_pref != null:
		var crew_list: Array = []
		var crew_scale: float = 1.0 / maxf(0.5, base_sc)
		for ci in range(2):
			var c_node := crew_pref.instantiate() as Node3D
			if c_node == null:
				continue
			c_node.name = "OzutsuCrew_%d" % ci
			c_node.scale = Vector3.ONE * crew_scale
			_strip_attachment_colliders_and_hull(c_node, team, tcol)
			# Hide spear and shield so crew uses hands for shafts, loading & pulling ropes!
			for hide_name in ["Cylinder_001", "han_shield_02"]:
				var hn := c_node.find_child(hide_name, true, false) as Node3D
				if hn != null:
					hn.visible = false
			var side_s: float = -1.0 if ci == 0 else 1.0
			c_node.position = Vector3(side_s * 1.16, 0.0, -0.50)
			c_node.rotation.y = -side_s * 0.35
			var c_ap := c_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
			var c_at := c_node.find_child("AnimationTree", true, false) as AnimationTree
			if c_at != null:
				c_at.active = false
			if c_ap != null:
				_configure_anim_loops(c_ap)
				if c_ap.has_animation("Idle"):
					c_ap.play("Idle")
					c_ap.seek(float(ci) * 0.45, true)
			node.add_child(c_node)
			crew_list.append({
				"node": c_node,
				"ap": c_ap,
				"side": side_s,
				"last_clip": "Idle",
			})
		if not crew_list.is_empty():
			hooks["ozutsu_crew"] = crew_list


func _update_ozutsu_crew_and_wheels(
	rec: Dictionary, hooks: Dictionary, anim_id: int, was_moving: bool,
	eff_vel: float, v_horiz: float, atk_prog: float, delta: float
) -> void:
	var is_dc := bool(hooks.get("is_dragon_cannon", false))
	var dc_moving := was_moving
	if is_dc:
		var prev_dc_mv := bool(hooks.get("dc_moving", false))
		if anim_id == 1 or anim_id == 2 or v_horiz > 0.35:
			dc_moving = true
		elif v_horiz < 0.12 and anim_id != 1 and anim_id != 2:
			dc_moving = false
		else:
			dc_moving = prev_dc_mv
		hooks["dc_moving"] = dc_moving

	# 1. Smoothly spin all 4 oak-and-iron wheels proportionally to ground travel!
	if hooks.has("ozutsu_wheels"):
		var spin: float = float(rec.get("ozutsu_wheel_spin", 0.0)) + (v_horiz * delta) / 0.36
		rec["ozutsu_wheel_spin"] = spin
		for wv in (hooks["ozutsu_wheels"] as Array):
			if wv is Node3D and is_instance_valid(wv):
				(wv as Node3D).rotation.x = spin
	if is_dc and hooks.has("dc_wheel_bones"):
		var sk_dc: Skeleton3D = rec.get("skeleton", null) as Skeleton3D
		if sk_dc != null and is_instance_valid(sk_dc):
			var spin_dc: float = float(hooks.get("dc_wheel_spin", 0.0))
			if dc_moving and anim_id != 23:
				spin_dc += (maxf(v_horiz, 0.8 if (anim_id == 1 or anim_id == 2) else 0.0) * delta) / 0.36
				hooks["dc_wheel_spin"] = spin_dc
			var rot_x := Quaternion(Vector3.RIGHT, spin_dc)
			for wb in (hooks["dc_wheel_bones"] as Array):
				var arr_wb := wb as Array
				var bi: int = int(arr_wb[0])
				var rq: Quaternion = arr_wb[1] as Quaternion
				sk_dc.set_bone_pose_rotation(bi, rot_x * rq)

	# 2. Scrub / play cannon animation cleanly
	var ap: AnimationPlayer = rec.get("anim_player", null) as AnimationPlayer
	if ap != null and is_instance_valid(ap):
		if anim_id == 23:
			if str(rec.get("last_clip", "")) != "Death" and ap.has_animation("Death"):
				rec["last_clip"] = "Death"
				ap.speed_scale = 1.0
				ap.play("Death", 0.12)
		elif is_dc:
			if dc_moving:
				var mclip := "Run" if (anim_id == 2 and ap.has_animation("Run")) else "Walk"
				if str(rec.get("last_clip", "")) != mclip and ap.has_animation(mclip):
					rec["last_clip"] = mclip
					ap.speed_scale = clampf(eff_vel / 2.2, 0.75, 1.45)
					ap.play(mclip, 0.12)
			else:
				if atk_prog < 0.35 or anim_id != 4:
					rec["ozutsu_shot_armed"] = true
				if atk_prog > 0.82 and bool(rec.get("ozutsu_shot_armed", true)) and ap.has_animation("Attack"):
					rec["ozutsu_shot_armed"] = false
					rec["last_clip"] = "Attack"
					ap.speed_scale = 1.0
					ap.play("Attack", 0.05)
					ap.seek(0.0, true)
				elif str(rec.get("last_clip", "")) != "Idle" and ap.has_animation("Idle"):
					if str(rec.get("last_clip", "")) != "Attack" or not ap.is_playing():
						rec["last_clip"] = "Idle"
						ap.speed_scale = 1.0
						ap.play("Idle", 0.18)
		elif ap.has_animation("Attack"):
			if ap.assigned_animation != "Attack":
				ap.assigned_animation = "Attack"
			ap.speed_scale = 0.0
			var seek_t: float = 0.0
			if atk_prog > 0.005:
				if atk_prog <= 1.0:
					seek_t = smoothstep(0.0, 1.0, atk_prog) * 0.233
				else:
					seek_t = lerpf(0.233, 0.56, smoothstep(0.0, 1.0, atk_prog - 1.0))
			ap.seek(seek_t, true)
			rec["last_clip"] = "Attack"

	# 3. Loaded boulder sits visibly inside sling during windup until launch (0.02..0.92)
	if hooks.has("ozutsu_boulder"):
		var bmi := hooks["ozutsu_boulder"] as Node3D
		if bmi != null and is_instance_valid(bmi):
			bmi.visible = (anim_id != 23) and (atk_prog > 0.02) and (atk_prog < 0.92)

	# 4. Animate the 2 live clan crew soldiers pulling, loading/firing & dying smoothly!
	if hooks.has("ozutsu_crew"):
		var crew_arr: Array = hooks["ozutsu_crew"] as Array
		var lerp_t: float = minf(1.0, delta * 7.5)
		var want_attack := (atk_prog > 0.005) or (anim_id == 4)
		for ce_var in crew_arr:
			var ce: Dictionary = ce_var
			var cn: Node3D = ce["node"] as Node3D
			var cap: AnimationPlayer = ce["ap"] as AnimationPlayer
			var s_sign: float = float(ce["side"])
			if cn == null or not is_instance_valid(cn):
				continue
			var tgt_pos: Vector3
			var tgt_yaw: float
			var tgt_pitch: float = 0.0
			var want_clip: String = "Idle"
			var want_spd: float = 1.0
			if anim_id == 23:
				tgt_pos = cn.position
				tgt_yaw = cn.rotation.y
				want_clip = "Death"
			elif (dc_moving if is_dc else was_moving):
				tgt_pos = Vector3(s_sign * 0.72, 0.0, 1.56)
				tgt_yaw = 0.0
				tgt_pitch = 0.14
				want_clip = "Walk"
				want_spd = clampf(eff_vel / 2.2, 0.75, 1.45)
			elif want_attack:
				tgt_pos = Vector3(s_sign * 1.38, 0.0, -1.45)
				tgt_yaw = -s_sign * 1.25
				want_clip = "Attack" if (cap != null and cap.has_animation("Attack")) else "Work"
				want_spd = 0.85
			else:
				tgt_pos = Vector3(s_sign * 1.16, 0.0, -0.50)
				tgt_yaw = -s_sign * 0.35
				want_clip = "Idle"
				want_spd = 0.95

			if anim_id != 23:
				cn.position = cn.position.lerp(tgt_pos, lerp_t)
				cn.rotation.y = lerp_angle(cn.rotation.y, tgt_yaw, lerp_t)
				cn.rotation.x = lerpf(cn.rotation.x, tgt_pitch, lerp_t)
			else:
				cn.rotation.x = lerpf(cn.rotation.x, 0.0, lerp_t)

			if cap != null and is_instance_valid(cap):
				var resolved := want_clip if cap.has_animation(want_clip) else ("Idle" if cap.has_animation("Idle") else "")
				if not resolved.is_empty():
					var last_c: String = str(ce.get("last_clip", ""))
					if resolved == "Death":
						if last_c != "Death":
							ce["last_clip"] = "Death"
							cap.play("Death", 0.12)
							cap.speed_scale = 1.0
					elif resolved != last_c or not cap.is_playing():
						ce["last_clip"] = resolved
						cap.play(resolved, 0.16)
						cap.speed_scale = want_spd
					else:
						cap.speed_scale = want_spd


func _ensure_akazonae_bomb_prop(node: Node3D, skel: Skeleton3D, hooks: Dictionary) -> Node3D:
	var existing: Node3D = hooks.get("akazonae_bomb_prop", null) as Node3D
	if existing != null and is_instance_valid(existing):
		return existing
	var parent_n: Node3D = node
	if skel != null and skel.find_bone("hand_R") >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = "AkazonaeBombHandAttach"
		ba.bone_name = "hand_R"
		skel.add_child(ba)
		parent_n = ba
	var root := Node3D.new()
	root.name = "HorokuHiyaFirebomb"
	root.position = Vector3(0.0, 0.18, 0.06)
	root.visible = false
	parent_n.add_child(root)

	# Black-lacquered cast-iron Horoku-hiya ceramic grenade with crimson band & blazing fuse spark!
	var body := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.24; bm.height = 0.48; bm.radial_segments = 10; bm.rings = 6
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.14, 0.08, 0.08)
	bmat.emission_enabled = true
	bmat.emission = Color(0.92, 0.24, 0.04)
	bmat.emission_energy_multiplier = 1.6
	body.mesh = bm
	body.material_override = bmat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)

	var fuse := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.14; fm.height = 0.28; fm.radial_segments = 8; fm.rings = 5
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.94, 0.55)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.58, 0.12)
	fmat.emission_energy_multiplier = 4.6
	fuse.mesh = fm
	fuse.material_override = fmat
	fuse.position = Vector3(0.0, 0.26, 0.0)
	fuse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fuse)

	hooks["akazonae_bomb_prop"] = root
	return root


func _animate_akazonae_bomb_throw(
	rec: Dictionary, node: Node3D, skel: Skeleton3D, hooks: Dictionary,
	anim_id: int, uid_f: float, delta: float
) -> bool:
	var atk_prog: float = float(rec.get("attack_progress", 0.0))
	var is_throwing := (anim_id == 24)
	var throw_hold: float = float(rec.get("bomb_throw_hold", 0.0))
	if is_throwing:
		throw_hold = 0.34
		rec["bomb_throw_hold"] = throw_hold
	elif throw_hold > 0.0:
		throw_hold = maxf(0.0, throw_hold - delta)
		rec["bomb_throw_hold"] = throw_hold

	var sword_n: Node3D = hooks.get("akazonae_sword", null) as Node3D
	if sword_n == null:
		sword_n = node.find_child("curved_dao", true, false) as Node3D
		if sword_n != null:
			hooks["akazonae_sword"] = sword_n

	var active := is_throwing or (throw_hold > 0.005)
	if not active:
		var bp_hide: Node3D = hooks.get("akazonae_bomb_prop", null) as Node3D
		if bp_hide != null and is_instance_valid(bp_hide):
			bp_hide.visible = false
		if sword_n != null and is_instance_valid(sword_n):
			sword_n.visible = true
		return false

	var bomb_prop := _ensure_akazonae_bomb_prop(node, skel, hooks)
	var in_windup := is_throwing and (atk_prog < 1.0)
	var windup_t := clampf(atk_prog, 0.0, 1.0) if in_windup else 1.0
	var follow_t := clampf(1.0 - throw_hold / 0.34, 0.0, 1.0) if not in_windup else 0.0

	# Show glowing ceramic firebomb in right hand during windup, vanish on release, restore sword after follow-through!
	if bomb_prop != null and is_instance_valid(bomb_prop):
		bomb_prop.visible = in_windup
		if in_windup:
			var sc_b := 0.92 + 0.16 * sin(_sim_time * 32.0 + uid_f)
			bomb_prop.scale = Vector3.ONE * sc_b
	if sword_n != null and is_instance_valid(sword_n):
		sword_n.visible = (not in_windup) and (follow_t > 0.65)

	# Expressive 2-phase horseback bomb throw:
	# Windup: rider twists torso back-right & hoists blazing bomb high overhead -> Release: whip torso & arm forward!
	var pose_bones: Dictionary = rec.get("pose_bones", {})
	if not pose_bones.is_empty():
		var eulers: Dictionary
		if in_windup:
			var w := smoothstep(0.0, 0.85, windup_t)
			eulers = {
				"spine": Vector3(-0.22 * w, -0.36 * w, 0.0),
				"chest": Vector3(-0.18 * w, -0.28 * w, 0.0),
				"head": Vector3(0.08 * w, 0.42 * w, 0.0),
				"arm_R": Vector3(-2.35 * w, -0.45 * w, -0.35 * w),
				"forearm_R": Vector3(-0.65 * w, 0.25 * w, 0.0),
				"arm_L": Vector3(-0.45 * w, -0.22 * w, 0.15 * w),
			}
		else:
			var f := smoothstep(0.0, 0.55, follow_t)
			var decay := 1.0 - smoothstep(0.55, 1.0, follow_t)
			eulers = {
				"spine": Vector3(0.32 * f, 0.34 * f, 0.0) * decay,
				"chest": Vector3(0.24 * f, 0.26 * f, 0.0) * decay,
				"head": Vector3(-0.10 * f, -0.34 * f, 0.0) * decay,
				"arm_R": Vector3(lerpf(-2.1, -0.45, f), lerpf(-0.35, 0.42, f), -0.15) * decay,
				"forearm_R": Vector3(lerpf(-0.55, -0.10, f), 0.12, 0.0) * decay,
			}
		_apply_unit_additive_pose(rec, skel, pose_bones, eulers, 1.0)
	return true


func _update_firebomb_comet(pid: int, pos: Vector3, dir: Vector3) -> void:
	var rec: Dictionary
	if not _firebomb_comets.has(pid):
		var root := Node3D.new()
		root.name = "AkazonaeFirebomb_%d" % pid
		_entities_root.add_child(root)

		var bomb_m := SphereMesh.new()
		bomb_m.radius = 0.22; bomb_m.height = 0.44; bomb_m.radial_segments = 10; bomb_m.rings = 6
		var bomb_mat := StandardMaterial3D.new()
		bomb_mat.albedo_color = Color(0.14, 0.07, 0.07)
		bomb_mat.emission_enabled = true
		bomb_mat.emission = Color(0.95, 0.26, 0.04)
		bomb_mat.emission_energy_multiplier = 2.0
		var bomb := MeshInstance3D.new()
		bomb.mesh = bomb_m
		bomb.material_override = bomb_mat
		bomb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bomb)

		var glow_m := SphereMesh.new()
		glow_m.radius = 0.34; glow_m.height = 0.68; glow_m.radial_segments = 10; glow_m.rings = 6
		var glow_mat := StandardMaterial3D.new()
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow_mat.albedo_color = Color(1.0, 0.56, 0.10, 0.72)
		glow_mat.emission_enabled = true
		glow_mat.emission = Color(1.0, 0.44, 0.06)
		glow_mat.emission_energy_multiplier = 4.2
		var glow := MeshInstance3D.new()
		glow.mesh = glow_m
		glow.material_override = glow_mat
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(glow)

		rec = { "root": root, "spark_cd": 0.0 }
		_firebomb_comets[pid] = rec
	else:
		rec = _firebomb_comets[pid]

	var r: Node3D = rec["root"] as Node3D
	if r != null and is_instance_valid(r):
		r.position = pos
		r.rotate_x(0.28)
		r.rotate_z(0.19)
		var scd := float(rec.get("spark_cd", 0.0)) - 0.016
		if scd <= 0.0 and vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
			scd = 0.032
			vfx_manager.call("_spawn_particles", pos, Color(1.0, 0.56, 0.14), 2, 0.32, 1.35, -2.0, 0.24, -dir.normalized() * 0.4, 0.14, VfxManager.ParticleKind.FLAME)
			vfx_manager.call("_spawn_particles", pos, Color(0.26, 0.20, 0.22), 1, 0.46, 0.85, 0.55, 0.30, Vector3(0, 0.4, 0), 0.16, VfxManager.ParticleKind.CLOUD)
		rec["spark_cd"] = scd


func _update_cannonball_comet(pid: int, pos: Vector3, dir: Vector3) -> void:
	var rec: Dictionary
	if not _cannonball_comets.has(pid):
		var root := Node3D.new()
		root.name = "DragonCannonShell_%d" % pid
		_entities_root.add_child(root)

		var shell_m := SphereMesh.new()
		shell_m.radius = 0.28; shell_m.height = 0.56; shell_m.radial_segments = 12; shell_m.rings = 8
		var shell_mat := StandardMaterial3D.new()
		shell_mat.albedo_color = Color(0.11, 0.11, 0.13)
		shell_mat.metallic = 0.85
		shell_mat.roughness = 0.35
		shell_mat.emission_enabled = true
		shell_mat.emission = Color(1.0, 0.32, 0.06)
		shell_mat.emission_energy_multiplier = 1.6
		var shell := MeshInstance3D.new()
		shell.mesh = shell_m
		shell.material_override = shell_mat
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(shell)

		var fuse_m := SphereMesh.new()
		fuse_m.radius = 0.42; fuse_m.height = 0.84; fuse_m.radial_segments = 10; fuse_m.rings = 6
		var fuse_mat := StandardMaterial3D.new()
		fuse_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fuse_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fuse_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fuse_mat.albedo_color = Color(1.0, 0.52, 0.10, 0.78)
		fuse_mat.emission_enabled = true
		fuse_mat.emission = Color(1.0, 0.46, 0.08)
		fuse_mat.emission_energy_multiplier = 4.6
		var fuse := MeshInstance3D.new()
		fuse.mesh = fuse_m
		fuse.material_override = fuse_mat
		fuse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fuse)

		rec = { "root": root, "spark_cd": 0.0 }
		_cannonball_comets[pid] = rec
	else:
		rec = _cannonball_comets[pid]

	var r: Node3D = rec["root"] as Node3D
	if r != null and is_instance_valid(r):
		r.position = pos
		r.rotate_x(0.32)
		r.rotate_z(0.24)
		var scd := float(rec.get("spark_cd", 0.0)) - 0.016
		if scd <= 0.0 and vfx_manager != null and vfx_manager.has_method("_spawn_particles"):
			scd = 0.024
			var nd := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
			vfx_manager.call("_spawn_particles", pos, Color(1.0, 0.62, 0.14), 3, 0.45, 1.8, -2.5, 0.28, -nd * 0.6, 0.22, VfxManager.ParticleKind.FLAME)
			vfx_manager.call("_spawn_particles", pos, Color(0.24, 0.22, 0.24), 2, 0.65, 1.1, 0.65, 0.36, -nd * 0.3 + Vector3(0, 0.4, 0), 0.32, VfxManager.ParticleKind.CLOUD)
		rec["spark_cd"] = scd


func find_animal_position_by_kind(target_kind: int) -> Vector3:
	for arec in _animal_pool.values():
		if int(arec.get("kind", -1)) == target_kind:
			return arec.get("target_pos", Vector3.ZERO) as Vector3
	return Vector3(99999.0, 0.0, 0.0)


func find_local_unit_cluster_center() -> Vector3:
	var sum := Vector3.ZERO
	var cnt := 0
	for urec in _unit_pool.values():
		if int(urec.get("team", -1)) == local_team and not bool(urec.get("garrisoned", false)):
			sum += urec.get("target_pos", Vector3.ZERO) as Vector3
			cnt += 1
	if cnt > 0:
		return sum / float(cnt)
	return Vector3(99999.0, 0.0, 0.0)


func _has_selected_local_villagers() -> bool:
	for uid in selected_unit_ids:
		var rec: Dictionary = _unit_pool.get(uid, {})
		if not rec.is_empty() and int(rec.get("kind", -1)) == 0 and int(rec.get("team", -1)) == local_team:
			return true
	return false


func _get_entity_highlight_visual_spec(entity_type: String, entity_id: int) -> Dictionary:
	# Returns { "valid": bool, "pos": Vector3, "radius": float, "height": float, "color": Color, "gatherable": bool, "is_tree": bool }
	if entity_type.is_empty() or entity_id < 0:
		return { "valid": false }
	match entity_type:
		"resource":
			var rrec: Dictionary = _resource_records.get(entity_id, {})
			if rrec.is_empty() or not bool(rrec.get("explored", false)):
				return { "valid": false }
			var rk: int = int(rrec.get("kind", 0))
			var sc: float = float(rrec.get("scale", 1.0))
			var col := Color(0.30, 0.94, 0.56) # Jade Emerald for trees
			var rad := 1.45 * sc
			var h := 3.6 * sc
			var is_tree := true
			if rk == 4: # GoldMine
				col = Color(1.0, 0.84, 0.28)
				rad = 2.15 * sc
				h = 2.4 * sc
				is_tree = false
			elif rk == 5: # StoneMine
				col = Color(0.68, 0.80, 0.95)
				rad = 2.05 * sc
				h = 2.2 * sc
				is_tree = false
			elif rk == 6: # BerryBush
				col = Color(0.76, 0.92, 0.36)
				rad = 1.35 * sc
				h = 1.5 * sc
				is_tree = false
			return {
				"valid": true, "pos": rrec["pos"] as Vector3,
				"radius": rad, "height": h, "color": col,
				"gatherable": true, "is_tree": is_tree,
			}
		"animal":
			var arec: Dictionary = _animal_pool.get(entity_id, {})
			if arec.is_empty():
				return { "valid": false }
			var anode: Node3D = arec["node"]
			if anode == null or not anode.visible:
				return { "valid": false }
			var ak: int = int(arec.get("kind", 7))
			var col := Color(0.76, 0.92, 0.36) # Deer/Fox harvestable
			var rad := 1.15
			var h := 1.85
			if ak == 9: # Amaterasu Wolf
				col = Color(0.34, 0.90, 1.0)
				rad = 1.45
				h = 2.1
			elif ak == 14 or (ak >= 10 and ak <= 13): # Dire Wolf & Hostile Yokai
				col = Color(0.96, 0.24, 0.18)
				rad = 1.38 if ak == 14 else 1.55
				h = 2.05 if ak == 14 else 2.6
			return {
				"valid": true, "pos": anode.position,
				"radius": rad, "height": h, "color": col,
				"gatherable": ak == 7 or ak == 8 or ak == 14, "is_tree": false,
			}
		"treasure":
			var trec: Dictionary = _treasure_records.get(entity_id, {})
			if trec.is_empty() or not bool(trec.get("explored", false)):
				return { "valid": false }
			return {
				"valid": true, "pos": trec["pos"] as Vector3,
				"radius": 1.35, "height": 1.65,
				"color": Color(1.0, 0.84, 0.28),
				"gatherable": false, "is_tree": false,
			}
		"sacred_site":
			var srec := get_sacred_site_record(entity_id)
			if srec.is_empty():
				return { "valid": false }
			var sx: float = float(srec.get("x", 0.0))
			var sz: float = float(srec.get("z", 0.0))
			var sy: float = float(srec.get("y", sample_terrain_height(sx, sz)))
			var contested := bool(srec.get("contested", false))
			var col := Color(0.96, 0.24, 0.18) if contested else Color(0.34, 0.90, 1.0)
			return {
				"valid": true, "pos": Vector3(sx, sy, sz),
				"radius": 4.2, "height": 5.2, "color": col,
				"gatherable": false, "is_tree": false,
			}
		"building":
			var brec: Dictionary = _bldg_pool.get(entity_id, {})
			if brec.is_empty():
				return { "valid": false }
			var bnode: Node3D = brec["node"]
			if bnode == null or not bnode.visible:
				return { "valid": false }
			var bteam: int = int(brec.get("team", -1))
			var bkind: int = int(brec.get("kind", 0))
			var brad: float = maxf(1.5, float(brec.get("radius", 2.5)) * 1.15)
			var bh: float = float(brec.get("model_height", 4.0))
			var ent := get_enterprise_for_building(entity_id)
			var col := Color(1.0, 0.84, 0.28)
			var can_gath := false
			if not ent.is_empty():
				var estatus := int(ent.get("status", 0))
				var ally_t := int(ent.get("allied_team", -1))
				var ekind := int(ent.get("kind", 0))
				if estatus == 2 and ally_t == local_team:
					can_gath = true
					col = Color(0.30, 0.94, 0.56) if ekind == 0 else (Color(1.0, 0.84, 0.28) if ekind == 1 else Color(0.76, 0.92, 0.36))
				else:
					col = Color(0.34, 0.90, 1.0)
			elif bteam == local_team:
				col = Color(0.76, 0.92, 0.36) if bkind == 5 else Color(1.0, 0.84, 0.28)
				can_gath = (bkind == 5)
			elif is_allied_team(bteam):
				col = Color(0.28, 0.80, 1.0)
			elif is_neutral_peace_team(bteam):
				col = Color(0.34, 0.90, 1.0)
			else:
				col = Color(0.96, 0.24, 0.18)
			return {
				"valid": true, "pos": brec["pos"] as Vector3,
				"radius": brad, "height": bh, "color": col,
				"gatherable": can_gath, "is_tree": false,
			}
		"unit":
			var urec: Dictionary = _unit_pool.get(entity_id, {})
			if urec.is_empty():
				return { "valid": false }
			var unode: Node3D = urec["node"]
			if unode == null or not unode.visible:
				return { "valid": false }
			var uteam: int = int(urec.get("team", -1))
			var col := Color(1.0, 0.84, 0.28) if uteam == local_team else (
				Color(0.28, 0.80, 1.0) if is_allied_team(uteam) else (
					Color(0.34, 0.90, 1.0) if is_neutral_peace_team(uteam) else Color(0.96, 0.24, 0.18)
				)
			)
			return {
				"valid": true, "pos": unode.position,
				"radius": maxf(0.65, float(urec.get("radius", 0.5)) * 1.25),
				"height": 2.1, "color": col,
				"gatherable": false, "is_tree": false,
			}
	return { "valid": false }


func _update_selection_and_hp_overlays() -> void:
	if _sel_ring_mm == null:
		return
	var rmm := _sel_ring_mm.multimesh
	var tmm: MultiMesh = _team_ring_mm.multimesh if _team_ring_mm != null else null
	var csmm: MultiMesh = _contact_shadow_mm.multimesh if _contact_shadow_mm != null else null
	var r_idx := 0
	var t_idx := 0
	var cs_idx := 0

	var shadow_col := Color(0.08, 0.09, 0.18, 0.42)
	var sel_set: Dictionary = {}
	for su in selected_unit_ids:
		sel_set[su] = true

	for uid_var in _unit_pool:
		var uid: int = int(uid_var)
		var rec: Dictionary = _unit_pool[uid]
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		var is_sel: bool = sel_set.has(uid)
		var is_hov: bool = hovered_entity_type == "unit" and hovered_entity_id == uid
		var base_rad: float = float(rec["radius"])
		var rad: float = maxf(0.55, base_rad * 1.25)
		var team: int = int(rec["team"])
		var kind: int = int(rec["kind"])
		var ground_y: float = float((rec["target_pos"] as Vector3).y)

		# 1. Soft indigo contact AO shadow disc directly beneath every visible unit
		if csmm != null and cs_idx < csmm.instance_count:
			var cs_rad := maxf(0.45, base_rad * 1.05)
			var cs_pos := Vector3(node.position.x, ground_y + 0.05, node.position.z)
			csmm.set_instance_transform(cs_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(cs_rad, 1.0, cs_rad)), cs_pos))
			csmm.set_instance_color(cs_idx, shadow_col)
			cs_idx += 1

		# 2. Permanent delicate calligraphic Sumi-e clan brush ring under visible combat units
		if tmm != null and kind != 0 and t_idx < tmm.instance_count:
			var tpos := Vector3(node.position.x, ground_y + 0.08, node.position.z)
			var trad := maxf(0.56, base_rad * 1.18)
			tmm.set_instance_transform(t_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(trad, 1.0, trad)), tpos))
			if is_sel:
				var sel_c := Color(1.0, 0.84, 0.28, 0.72) if team == local_team else (
					Color(0.28, 0.80, 1.0, 0.72) if is_allied_team(team) else (
						Color(0.34, 0.90, 1.0, 0.72) if is_neutral_peace_team(team) else Color(0.96, 0.24, 0.18, 0.72)
					)
				)
				tmm.set_instance_color(t_idx, sel_c)
			else:
				var tcol := get_team_color(team)
				tmm.set_instance_color(t_idx, Color(tcol.r, tcol.g, tcol.b, 0.36))
			t_idx += 1

		# 3. Calligraphic Sumi-e Enso (円相) selection / hover brush circle
		if (is_sel or is_hov) and r_idx < rmm.instance_count:
			var pos := Vector3(node.position.x, ground_y + 0.12, node.position.z)
			var enso_rot := _sim_time * 0.42 + float(uid) * 0.73
			var enso_pulse := 1.0 + 0.03 * sin(_sim_time * 3.2 + float(uid))
			var enso_r := rad * enso_pulse
			rmm.set_instance_transform(r_idx, Transform3D(Basis(Vector3.UP, enso_rot).scaled(Vector3(enso_r, 1.0, enso_r)), pos))
			var is_own := team == local_team
			var is_ally := is_allied_team(team)
			var is_neutral := is_neutral_peace_team(team)
			var rcol := Color(1.0, 0.84, 0.28, 0.92) if (is_sel and is_own) else (
				Color(0.28, 0.80, 1.0, 0.92) if is_ally else (
					Color(0.34, 0.90, 1.0, 0.90) if is_neutral else (
						Color(0.96, 0.24, 0.18, 0.92) if (not is_own) else Color(1.0, 0.95, 0.78, 0.78)
					)
				)
			)
			rmm.set_instance_color(r_idx, rcol)
			r_idx += 1

	# Contact AO shadows + Enso rings under visible animals / wolves / yokai
	for aid_v in _animal_pool.keys():
		var aid: int = int(aid_v)
		var arec: Dictionary = _animal_pool[aid]
		var anode: Node3D = arec["node"]
		if anode == null or not anode.visible:
			continue
		if csmm != null and cs_idx < csmm.instance_count:
			var apos := Vector3(anode.position.x, anode.position.y + 0.05, anode.position.z)
			csmm.set_instance_transform(cs_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 1.0, 0.85)), apos))
			csmm.set_instance_color(cs_idx, shadow_col)
			cs_idx += 1
		var is_asel := (selected_entity_type == "animal" and selected_entity_id == aid)
		var is_ahov := (hovered_entity_type == "animal" and hovered_entity_id == aid)
		if (is_asel or is_ahov) and r_idx < rmm.instance_count:
			var ak: int = int(arec.get("kind", 7))
			var arad := (1.42 if ak == 14 or ak == 9 else (1.55 if ak >= 10 else 1.15)) * (1.0 + 0.04 * sin(_sim_time * 4.0 + float(aid)))
			var acol := Color(0.34, 0.90, 1.0, 0.92) if ak == 9 else (
				Color(0.96, 0.24, 0.18, 0.94) if (ak == 14 or ak >= 10) else Color(0.76, 0.92, 0.36, 0.90)
			)
			if not is_asel:
				acol.a *= 0.80
			rmm.set_instance_transform(r_idx, Transform3D(Basis(Vector3.UP, _sim_time * 0.55 + float(aid)).scaled(Vector3(arad, 1.0, arad)), Vector3(anode.position.x, anode.position.y + 0.13, anode.position.z)))
			rmm.set_instance_color(r_idx, acol)
			r_idx += 1

	for bid_var in _bldg_pool.keys():
		var bid: int = int(bid_var)
		var rec: Dictionary = _bldg_pool[bid]
		var bnode: Node3D = rec["node"]
		if bnode == null or not bnode.visible:
			continue
		var is_sel: bool = (selected_building_id == bid)
		var is_hov: bool = hovered_entity_type == "building" and hovered_entity_id == bid
		var base_rad: float = float(rec["radius"])
		var rad: float = maxf(1.5, base_rad * 1.15)
		var bpos: Vector3 = rec["pos"]

		# Grounding contact AO disc beneath every visible building
		if csmm != null and cs_idx < csmm.instance_count:
			var bcs_rad := maxf(1.5, base_rad * 1.08)
			csmm.set_instance_transform(cs_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(bcs_rad, 1.0, bcs_rad)), bpos + Vector3(0.0, 0.05, 0.0)))
			csmm.set_instance_color(cs_idx, shadow_col)
			cs_idx += 1

		if (is_sel or is_hov) and r_idx < rmm.instance_count:
			var b_rot := _sim_time * 0.25 + float(bid) * 0.5
			var bspec := _get_entity_highlight_visual_spec("building", bid)
			var bcol: Color = bspec.get("color", Color(1.0, 0.84, 0.28)) as Color
			bcol.a = 0.92 if is_sel else 0.78
			rmm.set_instance_transform(r_idx, Transform3D(Basis(Vector3.UP, b_rot).scaled(Vector3(rad, 1.0, rad)), bpos + Vector3(0, 0.14, 0)))
			rmm.set_instance_color(r_idx, bcol)
			r_idx += 1

	# Calligraphic Enso ground rings for hovered/selected Resources (trees/mines/berries), Treasures & Sacred Sites!
	var extra_targets: Array = []
	if selected_entity_type in ["resource", "treasure", "sacred_site"] and selected_entity_id >= 0:
		extra_targets.append([selected_entity_type, selected_entity_id, true])
	if hovered_entity_type in ["resource", "treasure", "sacred_site"] and hovered_entity_id >= 0:
		if not (hovered_entity_type == selected_entity_type and hovered_entity_id == selected_entity_id):
			extra_targets.append([hovered_entity_type, hovered_entity_id, false])

	for item in extra_targets:
		if r_idx >= rmm.instance_count:
			break
		var et: String = str(item[0])
		var eid: int = int(item[1])
		var is_sel_e: bool = bool(item[2])
		var spec := _get_entity_highlight_visual_spec(et, eid)
		if not bool(spec.get("valid", false)):
			continue
		var epos: Vector3 = spec["pos"]
		var erad: float = float(spec["radius"]) * (1.0 + 0.045 * sin(_sim_time * 4.4))
		var ecol: Color = spec["color"]
		ecol.a = 0.94 if is_sel_e else 0.82
		var ey := maxf(epos.y, sample_terrain_height(epos.x, epos.z)) + 0.15
		rmm.set_instance_transform(r_idx, Transform3D(Basis(Vector3.UP, _sim_time * 0.65).scaled(Vector3(erad, 1.0, erad)), Vector3(epos.x, ey, epos.z)))
		rmm.set_instance_color(r_idx, ecol)
		r_idx += 1

	# Floating Universal Hover Halo & Soft Shimmer Collar (for ALL 6 entity classes!)
	var has_vills := _has_selected_local_villagers()
	var hov_spec := _get_entity_highlight_visual_spec(hovered_entity_type, hovered_entity_id)
	if _hover_halo_root != null:
		if bool(hov_spec.get("valid", false)):
			var hp: Vector3 = hov_spec["pos"]
			var hr: float = float(hov_spec["radius"])
			var hh: float = float(hov_spec["height"])
			var hc: Color = hov_spec["color"]
			var hgy := maxf(hp.y, sample_terrain_height(hp.x, hp.z))
			var pulse := 1.0 + 0.05 * sin(_sim_time * 5.2)
			_hover_halo_root.visible = true
			_hover_halo_root.position = Vector3(hp.x, hgy, hp.z)
			_hover_halo_ring.position = Vector3(0.0, 0.34 + 0.10 * sin(_sim_time * 4.2), 0.0)
			_hover_halo_ring.scale = Vector3(hr * 0.92 * pulse, 0.25, hr * 0.92 * pulse)
			_hover_halo_ring.rotation.y = _sim_time * 0.9
			_hover_halo_mat.albedo_color = Color(hc.r, hc.g, hc.b, 0.72)

			var show_pillar: bool = hovered_entity_type in ["resource", "treasure", "sacred_site", "animal"]
			_hover_pillar_mi.visible = show_pillar
			if show_pillar:
				var p_h := clampf(hh * 0.68, 1.2, 3.6)
				_hover_pillar_mi.position = Vector3(0.0, p_h * 0.5 + 0.10, 0.0)
				_hover_pillar_mi.scale = Vector3(hr * 0.66 * pulse, p_h, hr * 0.66 * pulse)
				_hover_pillar_mat.albedo_color = Color(hc.r, hc.g, hc.b, 0.13 + 0.05 * sin(_sim_time * 5.0))
		else:
			_hover_halo_root.visible = false

	# Steady Floating Inspected Halo (for clicked non-unit/non-building entities so player clearly tracks what's inspected!)
	if _selected_halo_root != null:
		if selected_entity_type in ["resource", "animal", "treasure", "sacred_site"] and selected_entity_id >= 0:
			var sel_spec := _get_entity_highlight_visual_spec(selected_entity_type, selected_entity_id)
			if bool(sel_spec.get("valid", false)):
				var sp: Vector3 = sel_spec["pos"]
				var sr: float = float(sel_spec["radius"])
				var sh: float = float(sel_spec["height"])
				var sc: Color = sel_spec["color"]
				var sgy := maxf(sp.y, sample_terrain_height(sp.x, sp.z))
				_selected_halo_root.visible = true
				# Keep floating inspection ring cleanly above tall trees/sites and subtly framing animals at ground-collar height (never bisecting wolves!)
				var ring_y := (sgy + 0.22) if selected_entity_type == "animal" else (sgy + minf(sh * 0.58, 2.35) + 0.10 * sin(_sim_time * 3.0))
				var ring_r := (sr * 1.18) if selected_entity_type == "animal" else (sr * 0.92)
				_selected_halo_root.position = Vector3(sp.x, ring_y, sp.z)
				_selected_halo_ring.scale = Vector3(ring_r, 0.20, ring_r)
				_selected_halo_ring.rotation.y = -_sim_time * 0.7
				_selected_halo_mat.albedo_color = Color(sc.r, sc.g, sc.b, 0.68 if selected_entity_type == "animal" else 0.85)
			else:
				_selected_halo_root.visible = false
		else:
			_selected_halo_root.visible = false

	# Vertical Glowing Canopy/Trunk Accent Ring when hovering a gatherable resource/enterprise with villagers selected!
	if _gather_guide_root != null:
		var show_gather := has_vills and bool(hov_spec.get("valid", false)) and bool(hov_spec.get("gatherable", false))
		_gather_guide_root.visible = show_gather
		if show_gather:
			var gp: Vector3 = hov_spec["pos"]
			var gr: float = float(hov_spec["radius"])
			var gh: float = float(hov_spec["height"])
			var gc: Color = hov_spec["color"]
			var ggy := maxf(gp.y, sample_terrain_height(gp.x, gp.z))
			var gp_pulse := 1.0 + 0.08 * sin(_sim_time * 6.5)
			_gather_guide_root.position = Vector3(gp.x, ggy, gp.z)
			_gather_guide_ring.position = Vector3(0.0, 0.28, 0.0)
			_gather_guide_ring.scale = Vector3(gr * 1.38 * gp_pulse, 0.30, gr * 1.38 * gp_pulse)
			# Crisp vertical canopy/trunk framing ring orbiting around the exact tree/mine/enterprise!
			_gather_guide_crown.position = Vector3(0.0, clampf(gh * 0.64, 1.3, 3.3), 0.0)
			var crown_r := clampf(gr * 1.15, 1.25, 3.1) * gp_pulse
			_gather_guide_crown.scale = Vector3(crown_r, 0.24, crown_r)
			_gather_guide_crown.rotation = Vector3(deg_to_rad(90.0), _sim_time * 1.35, 0.0)
			_gather_guide_mat.albedo_color = Color(gc.r, gc.g, gc.b, 0.92)

	rmm.visible_instance_count = r_idx
	if tmm != null:
		tmm.visible_instance_count = t_idx
	if csmm != null:
		csmm.visible_instance_count = cs_idx
	if _hp_bar_mm != null and _hp_bar_mm.multimesh != null:
		_hp_bar_mm.multimesh.visible_instance_count = 0
	if _hp_bg_mm != null and _hp_bg_mm.multimesh != null:
		_hp_bg_mm.multimesh.visible_instance_count = 0


func set_selection(unit_ids: PackedInt32Array, building_id: int) -> void:
	selected_unit_ids = unit_ids
	selected_building_id = building_id
	if not selected_unit_ids.is_empty():
		selected_entity_type = "unit"
		selected_entity_id = int(selected_unit_ids[0])
	elif selected_building_id >= 0:
		selected_entity_type = "building"
		selected_entity_id = selected_building_id
	else:
		selected_entity_type = ""
		selected_entity_id = -1
	refresh_resource_hover_pop()
	selection_changed.emit(selected_unit_ids, selected_building_id)
	entity_inspected.emit(selected_entity_type, selected_entity_id)


func set_inspected_entity(entity_type: String, entity_id: int) -> void:
	selected_unit_ids = PackedInt32Array()
	selected_building_id = -1
	selected_entity_type = entity_type if entity_id >= 0 else ""
	selected_entity_id = entity_id if not selected_entity_type.is_empty() else -1
	refresh_resource_hover_pop()
	selection_changed.emit(selected_unit_ids, selected_building_id)
	entity_inspected.emit(selected_entity_type, selected_entity_id)


func get_unit_record(uid: int) -> Dictionary:
	return _unit_pool.get(uid, {})


func get_building_record(bid: int) -> Dictionary:
	return _bldg_pool.get(bid, {})


func get_resource_record(rid: int) -> Dictionary:
	return _resource_records.get(rid, {})


func get_all_resource_records() -> Dictionary:
	return _resource_records


func get_animal_record(aid: int) -> Dictionary:
	return _animal_pool.get(aid, {})


func get_all_animal_records() -> Dictionary:
	return _animal_pool


func get_treasure_record(tid: int) -> Dictionary:
	return _treasure_records.get(tid, {})


func get_all_treasure_records() -> Dictionary:
	return _treasure_records


func get_sacred_site_record(sid: int) -> Dictionary:
	for sv in _get_effective_sacred_sites():
		if sv is Dictionary and int((sv as Dictionary).get("id", -1)) == sid:
			return sv as Dictionary
	return {}


func get_enterprise_by_id(eid: int) -> Dictionary:
	return _enterprises_by_id.get(eid, {})


func get_enterprise_for_building(bid: int) -> Dictionary:
	if _enterprises_by_bldg.has(bid):
		return _enterprises_by_bldg[bid] as Dictionary
	var brec: Dictionary = _bldg_pool.get(bid, {})
	if not brec.is_empty():
		var eid: int = int(brec.get("enterprise_id", -1))
		if eid >= 0 and _enterprises_by_id.has(eid):
			return _enterprises_by_id[eid] as Dictionary
	return {}


func get_all_unit_records() -> Dictionary:
	return _unit_pool


func get_all_building_records() -> Dictionary:
	return _bldg_pool


func get_entity_inspect_info(entity_type: String, entity_id: int) -> Dictionary:
	if entity_type.is_empty() or entity_id < 0:
		return {}
	match entity_type:
		"resource":
			var rrec := get_resource_record(entity_id)
			if rrec.is_empty():
				return {}
			var rk: int = int(rrec.get("kind", 0))
			var amt: float = float(rrec.get("amount", 0.0))
			var max_amt: float = maxf(1.0, float(rrec.get("max_amount", _default_resource_max_amount(rk))))
			var rname := "Дерево"
			var kanji := "木"
			var cat := "Лесной ресурс"
			var res_lbl := "Древесина"
			var desc := "Выделите крестьян и нажмите ПКМ, чтобы рубить древесину для строительства и армии."
			var icon := "res://assets/icons/tech_bamboo_forestry.png"
			var col := Color(0.30, 0.94, 0.56)
			match rk:
				0:
					rname = "Сакура"
					kanji = "桜"
					desc = "Цветущая японская вишня. Источник качественной древесины — крестьяне собирают лес быстрее рядом с лесопилкой."
				1:
					rname = "Бамбуковая роща"
					kanji = "竹"
					desc = "Густые стебли горного бамбука. Надёжный источник древесины для домов, лучников и укреплений."
				2:
					rname = "Осенний клён"
					kanji = "楓"
					icon = "res://assets/icons/tech_double_bit_axe.png"
					desc = "Алый клён момидзи. Даёт прочную древесину для военных построек и осадных орудий."
				3:
					rname = "Горная сосна"
					kanji = "松"
					icon = "res://assets/icons/tech_double_bit_axe.png"
					desc = "Вековая японская сосна. Крепкий строевой лес для крепостей, додзё и башен."
				4:
					rname = "Золотая жила"
					kanji = "金"
					cat = "Золотой рудник"
					res_lbl = "Золото"
					icon = "res://assets/icons/tech_market_koban.png"
					col = Color(1.0, 0.84, 0.28)
					desc = "Богатая золотоносная жила. Необходима для найма самураев, стрелков, героев, технологий и перехода в новую эпоху."
				5:
					rname = "Каменоломня"
					kanji = "石"
					cat = "Залежи камня"
					res_lbl = "Камень"
					icon = "res://assets/icons/tech_mining_pick.png"
					col = Color(0.68, 0.80, 0.95)
					desc = "Крепкий горный гранит. Используется для строительства замков, сторожевых башен, ворот и каменных стен."
				6:
					rname = "Ягодный куст"
					kanji = "実"
					cat = "Дикий урожай"
					res_lbl = "Провизия"
					icon = "res://assets/icons/tech_rice_harvest.png"
					col = Color(0.76, 0.92, 0.36)
					desc = "Спелые лесные ягоды. Быстрый источник стартовой провизии без постройки рисовых полей."
			return {
				"type": "resource", "id": entity_id,
				"name": rname, "kanji": kanji, "category": cat, "desc": desc,
				"hp": 0.0, "max_hp": 0.0,
				"res_cur": amt, "res_max": max_amt, "res_label": res_lbl,
				"icon_path": icon, "accent_col": col,
				"can_gather": true, "is_hostile": false,
				"enterprise": {}, "team": -1, "pos": rrec.get("pos", Vector3.ZERO),
			}
		"animal":
			var arec := get_animal_record(entity_id)
			if arec.is_empty():
				return {}
			var ak: int = int(arec.get("kind", 7))
			var hp: float = float(arec.get("hp", 50.0))
			var mhp: float = maxf(1.0, float(arec.get("max_hp", 50.0)))
			var aname := "Дикий зверь"
			var kanji := "獣"
			var cat := "Дикая фауна"
			var desc := "Обитатель долины Сэнгоку."
			var icon := "res://assets/icons/tech_rice_harvest.png"
			var col := Color(0.76, 0.92, 0.36)
			var can_gath := false
			var hostile := false
			var res_cur := 0.0
			var res_max := 0.0
			var res_lbl := ""
			var is_dead_animal := bool(arec.get("dead", false))
			match ak:
				7:
					var food_rem: float = float(arec.get("food_remaining", 260.0))
					kanji = "鹿"
					can_gath = true
					res_cur = food_rem; res_max = 260.0; res_lbl = "Мясо"
					if is_dead_animal:
						aname = "Тушка оленя"
						cat = "Добыча (Мясо)"
						desc = "Поверженный олень. Отправьте крестьян ПКМ для быстрой разделки мяса."
						hp = 0.0
						mhp = 0.0
					else:
						aname = "Олень"
						cat = "Дикая фауна"
						desc = "Пугливый лесной олень. Крестьяне могут охотиться на него ради богатого запаса провизии (260 мяса)."
				8:
					aname = "Лисица"
					kanji = "狐"
					cat = "Дикая фауна"
					icon = "res://assets/icons/yokai_kitsune.png"
					col = Color(0.96, 0.62, 0.24)
					desc = "Проворная рыжая лисица. Охота принесёт провизию (110 мяса)."
					can_gath = true
					res_cur = 110.0; res_max = 110.0; res_lbl = "Мясо"
				9:
					aname = "Аматэрасу · Священная волчица"
					kanji = "天照"
					cat = "Священный дух"
					icon = "res://assets/icons/brush_bloom.png"
					col = Color(0.34, 0.90, 1.0)
					desc = "Воплощение богини солнца! Подойдите воинами, чтобы получить священное благословение, исцеление и +Кицунэ карму. Атака на неё навлечёт гнев богов!"
				10:
					aname = "Ёкай Они"
					kanji = "鬼"
					cat = "Враждебный ёкай"
					icon = "res://assets/icons/yokai_oni.png"
					col = Color(0.96, 0.24, 0.18)
					hostile = true
					desc = "Могучий рогатый демон с каменной палицей и огненным ударом по площади. Победа принесёт щедрую награду и опыт герою!"
				11:
					aname = "Тэнгу"
					kanji = "天狗"
					cat = "Враждебный ёкай"
					icon = "res://assets/icons/yokai_tengu.png"
					col = Color(0.96, 0.24, 0.18)
					hostile = true
					desc = "Крылатый горный дух, повелевающий клинками ветра и вихрями. Опасен для плотных построений."
				12:
					aname = "Яко (Ногицунэ)"
					kanji = "野狐"
					cat = "Проклятый Лис-Ёкай"
					icon = "res://assets/icons/yokai_kitsune.png"
					col = Color(0.96, 0.24, 0.18)
					hostile = true
					desc = "Злобный проклятый лис-оборотень Ногицунэ, окутанный багрово-фиолетовым огнём Ониби. Свирепый страж древних руин!"
				13:
					aname = "Каппа"
					kanji = "河童"
					cat = "Враждебный ёкай"
					icon = "res://assets/icons/yokai_kappa.png"
					col = Color(0.96, 0.24, 0.18)
					hostile = true
					desc = "Коварный речной дух, хватающий воинов у бродов. Не подпускайте одиночных крестьян!"
				14:
					aname = "Лютый волк"
					kanji = "狼"
					cat = "Свирепый хищник"
					icon = "res://assets/icons/animal_wolf.png"
					col = Color(0.96, 0.24, 0.18)
					hostile = true
					can_gath = true
					res_cur = 160.0; res_max = 160.0; res_lbl = "Мясо"
					desc = "Агрессивный дикий волк с острыми клыками! Нападает на путников и скот. Уничтожьте стаю, чтобы защитить крестьян и предприятия."
			return {
				"type": "animal", "id": entity_id,
				"name": aname, "kanji": kanji, "category": cat, "desc": desc,
				"hp": hp, "max_hp": mhp,
				"res_cur": res_cur, "res_max": res_max, "res_label": res_lbl,
				"icon_path": icon, "accent_col": col,
				"can_gather": can_gath, "is_hostile": hostile, "is_dead": is_dead_animal,
				"enterprise": {}, "team": -1, "pos": arec.get("target_pos", Vector3.ZERO),
			}
		"treasure":
			var trec := get_treasure_record(entity_id)
			if trec.is_empty():
				return {}
			var tk: int = int(trec.get("kind", 0))
			var tname := "Сундук Кобан"
			var kanji := "小判"
			var desc := "Подведите любого воина или крестьянина, чтобы забрать сокровище в казну клана!"
			var icon := "res://assets/icons/tech_market_koban.png"
			match tk:
				0:
					tname = "Сундук Кобан"
					kanji = "小判"
					desc = "Лакированный сундук с золотыми монетами кобан. Подведите юнита, чтобы мгновенно пополнить казну клана."
				1:
					tname = "Реликварий Священной Сакуры"
					kanji = "桜宝"
					icon = "res://assets/icons/brush_bloom.png"
					desc = "Древний реликварий лепестков сакуры. Дарует запас Духа, ресурсы и благосклонность Кицунэ."
				2:
					tname = "Оружейная Сёгуна"
					kanji = "武具"
					icon = "res://assets/icons/tech_tamahagane.png"
					desc = "Трофейный ларец самурайского снаряжения. Приносит золото, древесину и опыт ближайшим героям."
				3:
					tname = "Талисман Ками"
					kanji = "神符"
					icon = "res://assets/icons/tech_shinto_blessing.png"
					desc = "Освящённый свиток ками. Восполняет священный Дух для Кисти Аматэрасу и дарит ресурсы."
				4:
					tname = "Нефритовая Пагода"
					kanji = "玉塔"
					icon = "res://assets/icons/bldg_jp_shrine.png"
					desc = "Редчайшая реликвия древней империи. Приносит крупный клад золота, камня и священного Духа."
			return {
				"type": "treasure", "id": entity_id,
				"name": tname, "kanji": kanji, "category": "Сокровище", "desc": desc,
				"hp": 0.0, "max_hp": 0.0,
				"res_cur": 0.0, "res_max": 0.0, "res_label": "Трофей",
				"icon_path": icon, "accent_col": Color(1.0, 0.84, 0.28),
				"can_gather": false, "is_hostile": false,
				"enterprise": {}, "team": -1, "pos": trec.get("pos", Vector3.ZERO),
			}
		"sacred_site":
			var srec := get_sacred_site_record(entity_id)
			if srec.is_empty():
				return {}
			var sx: float = float(srec.get("x", 0.0))
			var sz: float = float(srec.get("z", 0.0))
			var sy: float = float(srec.get("y", sample_terrain_height(sx, sz)))
			var owner_t: int = int(srec.get("owner_team", -1))
			var prog_pct: float = clampf(float(srec.get("progress", 0.0)) * 100.0, 0.0, 100.0)
			var contested := bool(srec.get("contested", false))
			var state_txt := "Свободно — удерживайте воинами для захвата."
			if contested:
				state_txt = "Оспаривается в бою!"
			elif owner_t == local_team:
				state_txt = "Под контролем вашего клана (+золото и +Дух пассивно)."
			elif owner_t >= 0:
				state_txt = "Контролируется соперником (Клан %d)." % (owner_t + 1)
			var desc := "%s Контроль всех 3 Священных Тории запускает 180-секундный отсчёт Вознесения к победе!" % state_txt
			var col := Color(0.96, 0.24, 0.18) if contested else (get_team_color(owner_t) if owner_t >= 0 else Color(0.34, 0.90, 1.0))
			return {
				"type": "sacred_site", "id": entity_id,
				"name": str(srec.get("name", "Священные Тории")), "kanji": "鳥居",
				"category": "Священное место", "desc": desc,
				"hp": 0.0, "max_hp": 0.0,
				"res_cur": prog_pct, "res_max": 100.0, "res_label": "Захват %",
				"icon_path": "res://assets/icons/bldg_jp_shrine.png", "accent_col": col,
				"can_gather": false, "is_hostile": owner_t >= 0 and owner_t != local_team,
				"enterprise": {}, "team": owner_t, "pos": Vector3(sx, sy, sz),
			}
		"building":
			var brec := get_building_record(entity_id)
			if brec.is_empty():
				return {}
			var bk: int = int(brec.get("kind", 0))
			var bteam: int = int(brec.get("team", -1))
			var meta: Dictionary = buildings_meta[bk] if bk >= 0 and bk < buildings_meta.size() else {}
			var bname: String = str(meta.get("name", "Постройка"))
			var bdesc: String = str(meta.get("description", ""))
			var icon_p: String = str(meta.get("icon_path", "res://assets/icons/bldg_jp_house.png"))
			if not icon_p.begins_with("res://") and not icon_p.is_empty():
				icon_p = "res://assets/" + icon_p
			var kanji := "建"
			var is_b_ally := is_allied_team(bteam)
			var is_b_neu := is_neutral_peace_team(bteam)
			var cat := "Постройка клана" if bteam == local_team else ("Постройка союзника" if is_b_ally else ("Нейтральная постройка" if is_b_neu else "Вражеская постройка"))
			var col := Color(1.0, 0.84, 0.28) if bteam == local_team else (Color(0.28, 0.80, 1.0) if is_b_ally else (Color(0.34, 0.90, 1.0) if is_b_neu else Color(0.96, 0.24, 0.18)))
			var res_cur := 0.0
			var res_max := 0.0
			var res_lbl := ""
			var can_gath := false
			var ent := get_enterprise_for_building(entity_id)

			if not ent.is_empty():
				var ek: int = int(ent.get("kind", 0))
				var estatus: int = int(ent.get("status", 0))
				var ally_t: int = int(ent.get("allied_team", -1))
				bname = str(ent.get("name", bname))
				cat = "Мирное предприятие"
				kanji = "材" if ek == 0 else ("金" if ek == 1 else "牧")
				res_lbl = "Древесина" if ek == 0 else ("Золото" if ek == 1 else "Провизия")
				res_cur = float(ent.get("resource_remaining", 2000.0))
				res_max = maxf(1.0, float(ent.get("max_resource", 2000.0)))
				if estatus == 2 and ally_t == local_team:
					can_gath = true
					col = Color(0.30, 0.94, 0.56) if ek == 0 else (Color(1.0, 0.84, 0.28) if ek == 1 else Color(0.76, 0.92, 0.36))
					bdesc = "Союзное предприятие вашего клана! Направьте крестьян ПКМ: +35% скорость добычи и мгновенная сдача в казну (осталось %d/%d)." % [int(res_cur), int(res_max)]
				elif estatus == 2:
					col = get_team_color(ally_t)
					bdesc = "Это предприятие заключило союз с Кланом %d." % (ally_t + 1)
				elif estatus == 1:
					col = Color(0.34, 0.90, 1.0)
					var alive_t: int = int(ent.get("threats_alive", 0))
					bdesc = "%s\nАктивное задание: уничтожьте оставшихся врагов (%d), чтобы получить +35%% к добыче!" % [str(ent.get("desc", "")), alive_t]
				elif estatus == 3:
					col = Color(0.55, 0.52, 0.50)
					bdesc = "Предприятие разрушено."
				else:
					col = Color(0.34, 0.90, 1.0)
					bdesc = "%s\nПодведите любой отряд, чтобы принять задание помощи и открыть +35%% к добыче!" % str(ent.get("desc", ""))
			elif bk == 5: # Rice Farm
				kanji = "田"
				res_cur = float(brec.get("food_remaining", 0.0))
				res_max = float(brec.get("max_food", 0.0))
				res_lbl = "Рис"
				can_gath = (bteam == local_team)
				if bteam == local_team:
					col = Color(0.76, 0.92, 0.36)
			elif bteam == 6:
				kanji = "和"
				cat = "Город племени Эдуя"
				bdesc = "Мирный город последователей Богини Суньмо под священным щитом. Подведите воинов, чтобы помочь им против кочевников Шумонов."
			elif bteam == 8:
				kanji = "侍"
				cat = "Усадьба задания"
				bdesc = "Усадьба благородного самурая. Подведите воина, чтобы узнать о похищенной жене."
			elif bteam == 7:
				kanji = "賊"
				cat = "Лагерь Шумонов"

			return {
				"type": "building", "id": entity_id,
				"name": bname, "kanji": kanji, "category": cat, "desc": bdesc,
				"hp": float(brec.get("hp", 0.0)), "max_hp": maxf(1.0, float(brec.get("max_hp", 1.0))),
				"res_cur": res_cur, "res_max": res_max, "res_label": res_lbl,
				"icon_path": icon_p, "accent_col": col,
				"can_gather": can_gath, "is_hostile": is_hostile_team(bteam),
				"enterprise": ent, "team": bteam, "pos": brec.get("pos", Vector3.ZERO),
			}
		"unit":
			var urec := get_unit_record(entity_id)
			if urec.is_empty():
				return {}
			var uk: int = int(urec.get("kind", 0))
			var uteam: int = int(urec.get("team", -1))
			var meta: Dictionary = units_meta[uk] if uk >= 0 and uk < units_meta.size() else {}
			var uname: String = str(meta.get("name", "Воин"))
			var udesc: String = str(meta.get("description", ""))
			var icon_p: String = str(meta.get("icon_path", "res://assets/icons/unit_samurai.png"))
			if not icon_p.begins_with("res://") and not icon_p.is_empty():
				icon_p = "res://" + icon_p if icon_p.begins_with("assets/") else "res://assets/" + icon_p
			var is_neutral := is_neutral_peace_team(uteam)
			var is_ally := is_allied_team(uteam)
			var is_hostile := is_hostile_team(uteam)
			var kanji := "兵"
			var cat := "Отряд клана" if uteam == local_team else ("Отряд союзника" if is_ally else ("Нейтральный персонаж" if is_neutral else "Вражеский воин"))
			var col := Color(1.0, 0.84, 0.28) if uteam == local_team else (Color(0.28, 0.80, 1.0) if is_ally else (Color(0.34, 0.90, 1.0) if is_neutral else Color(0.96, 0.24, 0.18)))
			if uk == 0:
				kanji = "農"; cat = "Рабочий"
			elif uk in [15, 16, 17, 22, 30, 31]:
				kanji = "英"; cat = "Легендарный герой"
			elif uk == 32:
				kanji = "羊"; cat = "Осадная диверсия"
			elif uk in [18, 19, 20, 21]:
				kanji = "鬼"; cat = "Демон преисподней"
			elif uk == 24:
				kanji = "侍"; cat = "Квестовый самурай"
				var sqp := int(latest_snapshot.get("samurai_quest_phase", 0))
				if sqp == 0:
					udesc = "Благородный самурай ждёт помощи у своего дома. Подойдите любым воином, чтобы начать квест спасения его жены!"
				elif sqp == 1:
					udesc = "Перебейте разбойников в их лагере и проводите жену самурая обратно к дому!"
				elif sqp == 2:
					udesc = "Его жена освобождена! Приведите её сюда, чтобы получить +450 Золота, +350 Еды, +250 Дерева и +100 Кицунэ!"
				elif sqp == 5:
					cat = "Обезумевший мститель"; col = Color(0.96, 0.24, 0.18); is_hostile = true
			elif uk == 25:
				kanji = "姫"; cat = "Пленница (Квест)"
				udesc = "Похищенная жена самурая. Освободите её от разбойников и проводите живой к дому самурая!"
			elif uk == 26:
				kanji = "賊"; cat = "Разбойник"
			elif uk == 27:
				kanji = "和"; cat = "Племя Эдуя (Щит Суньмо)"
				udesc = "Мирный житель племени Эдуя под неуязвимым щитом богини Суньмо. Разгромите Шумонов и вернитесь сюда, чтобы открыть Дар Суньмо [U]!"
			elif uk == 28:
				kanji = "騎"; cat = "Кочевник Шумонов"
			elif uk == 29:
				kanji = "民"; cat = "Мирный житель долины"
				udesc = "Миролюбивый крестьянин долины. Помогите соседним предприятиям, чтобы заключить выгодный союз (+35% добычи)!"
			return {
				"type": "unit", "id": entity_id,
				"name": uname, "kanji": kanji, "category": cat, "desc": udesc,
				"hp": float(urec.get("hp", 0.0)), "max_hp": maxf(1.0, float(urec.get("max_hp", 1.0))),
				"res_cur": float(urec.get("hero_mana", 0.0)), "res_max": float(urec.get("hero_max_mana", 0.0)),
				"res_label": "Мана" if float(urec.get("hero_max_mana", 0.0)) > 0.0 else "",
				"icon_path": icon_p, "accent_col": col,
				"can_gather": false, "is_hostile": is_hostile,
				"enterprise": {}, "team": uteam, "pos": urec.get("target_pos", Vector3.ZERO),
			}
	return {}


func find_nearest_resource_id(world_pos: Vector3, max_dist: float = 4.2) -> int:
	var best_id := -1
	var best_d2 := max_dist * max_dist
	if not _resource_records.is_empty():
		for rid_v in _resource_records.keys():
			var rrec: Dictionary = _resource_records[rid_v]
			if not bool(rrec.get("explored", false)):
				continue
			var p: Vector3 = rrec["pos"]
			var d2 := Vector2(p.x - world_pos.x, p.z - world_pos.z).length_squared()
			if d2 < best_d2:
				best_d2 = d2
				best_id = int(rid_v)
		return best_id
	var count: int = int(latest_snapshot.get("resource_count", 0))
	var ids: PackedInt32Array = latest_snapshot.get("res_ids", PackedInt32Array())
	var positions: PackedVector3Array = latest_snapshot.get("res_positions", PackedVector3Array())
	for i in range(count):
		var p := positions[i]
		var d2 := Vector2(p.x - world_pos.x, p.z - world_pos.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best_id = ids[i]
	return best_id


func _set_collider_meta(root: Node, etype: String, eid: int) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			cur.set_meta("entity_type", etype)
			cur.set_meta("entity_id", eid)
		for ch in cur.get_children():
			stack.append(ch)


# =============================================================================
# 8. Celestial Brush Overlay Accessor, 3-Torii Sacred Sites & QA Masterpiece Hooks
# =============================================================================

func get_brush_overlay() -> Node:
	return brush_overlay


func get_sacred_sites() -> Array:
	return _get_effective_sacred_sites()


func get_first_sacred_site_position() -> Vector3:
	var sites := _get_effective_sacred_sites()
	if sites.is_empty():
		return Vector3(99999.0, 0.0, 0.0)
	var base := get_local_base_position()
	var best_pos := Vector3(99999.0, 0.0, 0.0)
	var best_d2 := 1e14
	for s_v in sites:
		if not (s_v is Dictionary):
			continue
		var s: Dictionary = s_v
		var sx: float = float(s.get("x", 0.0))
		var sz: float = float(s.get("z", 0.0))
		var sy: float = float(s.get("y", sample_terrain_height(sx, sz)))
		var p := Vector3(sx, maxf(0.0, sy), sz)
		var d2 := Vector2(p.x - base.x, p.z - base.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best_pos = p
	return best_pos


func _get_effective_sacred_sites() -> Array:
	if not _cached_sacred_sites.is_empty():
		if _qa_sacred_capture and not _qa_sacred_ascension:
			var base := get_local_base_position()
			var best_idx := -1
			var best_d2 := 1e14
			for i in range(_cached_sacred_sites.size()):
				var sv: Variant = _cached_sacred_sites[i]
				if sv is Dictionary:
					var d2 := Vector2(float(sv.get("x", 0.0)) - base.x, float(sv.get("z", 0.0)) - base.z).length_squared()
					if d2 < best_d2:
						best_d2 = d2
						best_idx = i
			var out: Array = []
			for i in range(_cached_sacred_sites.size()):
				var sv: Variant = _cached_sacred_sites[i]
				if sv is Dictionary and i == best_idx:
					var d: Dictionary = (sv as Dictionary).duplicate()
					d["owner_team"] = -1
					d["capturing_team"] = local_team
					d["progress"] = 0.78
					d["contested"] = false
					out.append(d)
				else:
					out.append(sv)
			return out
		return _cached_sacred_sites
	# Only synthesize preview sites when explicit QA CLI flag is passed and C# has not returned sites yet
	if _qa_sacred_ascension or _qa_sacred_capture:
		var base := get_local_base_position()
		var p0 := Vector3(clampf(base.x + 14.0, -96.0, 96.0), 0.0, clampf(base.z + 10.0, -96.0, 96.0))
		var p1 := Vector3(0.0, 0.0, 0.0)
		var p2 := Vector3(-p0.x, 0.0, -p0.z)
		var cap_p := 0.78 if (_qa_sacred_capture and not _qa_sacred_ascension) else 1.0
		var cap_owner := -1 if (_qa_sacred_capture and not _qa_sacred_ascension) else local_team
		return [
			{ "id": 101, "x": p0.x, "z": p0.z, "y": sample_terrain_height(p0.x, p0.z), "name": "Священные Тории Зари", "owner_team": cap_owner, "capturing_team": local_team, "progress": cap_p, "contested": false, "radius": 7.5 },
			{ "id": 102, "x": p1.x, "z": p1.z, "y": sample_terrain_height(p1.x, p1.z), "name": "Священные Тории Долины", "owner_team": local_team, "capturing_team": local_team, "progress": 1.0, "contested": false, "radius": 7.5 },
			{ "id": 103, "x": p2.x, "z": p2.z, "y": sample_terrain_height(p2.x, p2.z), "name": "Священные Тории Небес", "owner_team": local_team if _qa_sacred_ascension else -1, "capturing_team": local_team if _qa_sacred_ascension else -1, "progress": 1.0 if _qa_sacred_ascension else 0.0, "contested": false, "radius": 7.5 },
		]
	return []


func sync_sacred_sites(delta: float) -> void:
	if _sacred_sites_root == null:
		return
	var sites := _get_effective_sacred_sites()
	var ascension_active: bool = (_sacred_victory_team >= 0) or _qa_sacred_ascension
	var active_ids: Dictionary = {}

	# Identify closest site to local base so --qa-sacred-capture deterministically previews live capture on it
	var qa_cap_target_sid := -1
	if _qa_sacred_capture and not _qa_sacred_ascension and not sites.is_empty():
		var base := get_local_base_position()
		var best_d2 := 1e14
		for s_check in sites:
			if s_check is Dictionary:
				var d2 := Vector2(float(s_check.get("x", 0.0)) - base.x, float(s_check.get("z", 0.0)) - base.z).length_squared()
				if d2 < best_d2:
					best_d2 = d2
					qa_cap_target_sid = int(s_check.get("id", -1))

	for s_v in sites:
		if not (s_v is Dictionary):
			continue
		var site: Dictionary = s_v
		var sid: int = int(site.get("id", -1))
		if sid < 0:
			continue
		active_ids[sid] = true

		var vis: Dictionary
		if _sacred_site_visuals.has(sid):
			vis = _sacred_site_visuals[sid]
		else:
			vis = _create_sacred_site_visual(site)
			_sacred_site_visuals[sid] = vis

		var owner_team: int = int(site.get("owner_team", -1))
		var cap_team: int = int(site.get("capturing_team", owner_team))
		var progress: float = clampf(float(site.get("progress", 0.0)), 0.0, 1.0)
		var contested: bool = bool(site.get("contested", false))
		var rad: float = clampf(float(site.get("radius", 7.5)), 4.0, 14.0)

		if _qa_sacred_capture and sid == qa_cap_target_sid and not _qa_sacred_ascension:
			owner_team = -1
			cap_team = local_team
			progress = 0.78
			contested = false

		var neutral_col := Color(0.96, 0.84, 0.52)
		var owner_col := get_team_color(owner_team) if owner_team >= 0 else neutral_col
		var cap_col := get_team_color(cap_team) if cap_team >= 0 else owner_col
		if _qa_sacred_ascension and owner_team < 0:
			owner_col = get_team_color(local_team)
			cap_col = owner_col
			progress = 1.0

		var is_capturing: bool = (progress > 0.01) and (progress < 0.995) and (not contested)
		var is_owned: bool = (owner_team >= 0)
		var root_node: Node3D = vis["root"]
		var site_world_pos: Vector3 = root_node.position

		# Detect owner transition fallback burst (deduped in VfxManager so never double-fires on events!)
		var prev_owner: int = int(vis.get("prev_owner", owner_team))
		if prev_owner != owner_team and owner_team >= 0:
			if vfx_manager != null and vfx_manager.has_method("spawn_sacred_site_captured_burst"):
				vfx_manager.call("spawn_sacred_site_captured_burst", site_world_pos, owner_col)
		vis["prev_owner"] = owner_team

		# 1. Animated Hoisting & Billowing Twin Clan Nobori Banners (rise along flagpoles by progress!)
		var banner_mat: ShaderMaterial = vis.get("banner_mat", null) as ShaderMaterial
		if banner_mat != null:
			var bcol := owner_col if is_owned else (cap_col.lerp(Color(0.92, 0.88, 0.78), 1.0 - clampf(progress, 0.0, 1.0)) if progress > 0.05 else Color(0.92, 0.88, 0.78))
			banner_mat.set_shader_parameter("albedo_tint", bcol)
		var banners: Array = vis.get("banners", [])
		var target_banner_y := lerpf(1.25, 3.10, progress if (is_capturing or is_owned) else 0.0)
		var cur_banner_y: float = float(vis.get("banner_y", target_banner_y))
		cur_banner_y = lerpf(cur_banner_y, target_banner_y, 1.0 - exp(-5.2 * delta))
		vis["banner_y"] = cur_banner_y
		for bi in range(banners.size()):
			var cloth: MeshInstance3D = banners[bi]
			if is_instance_valid(cloth):
				var b_phase := float(sid) * 1.7 + float(bi) * 2.1
				cloth.position.y = cur_banner_y
				cloth.rotation.z = sin(_sim_time * 3.6 + b_phase) * 0.085
				cloth.rotation.y = cos(_sim_time * 2.7 + b_phase) * 0.15

		# 2. Delicate Softly Pulsing Terrain-Conforming Outer Shinto Boundary Ring (ZERO terrain clipping!)
		var outer_ring: MeshInstance3D = vis["outer_ring"]
		var outer_mat: StandardMaterial3D = vis["outer_mat"]
		var ring_breath := 1.0 + (0.012 * sin(_sim_time * 3.2 + float(sid)) if (is_capturing or is_owned or contested) else 0.0)
		outer_ring.scale = Vector3(ring_breath, 1.0, ring_breath)
		if contested:
			var cpulse := 0.65 + 0.35 * sin(_sim_time * 7.2 + float(sid))
			outer_mat.albedo_color = Color(1.0 * 1.9, 0.16 * 1.9, 0.14 * 1.9, 0.66 * cpulse)
		elif ascension_active:
			var gpulse := 0.85 + 0.15 * sin(_sim_time * 4.2 + float(sid))
			outer_mat.albedo_color = Color(1.0 * 2.0, 0.80 * 2.0, 0.24 * 2.0, 0.68 * gpulse)
		else:
			var rc := (cap_col if is_capturing else owner_col).lerp(Color(1.0, 0.90, 0.56), 0.35)
			var opulse := 0.86 + 0.14 * sin(_sim_time * 2.8 + float(sid))
			outer_mat.albedo_color = Color(rc.r * 1.35, rc.g * 1.35, rc.b * 1.35, 0.48 * opulse)

		# 3. Sleek Glowing Calligraphic Terrain-Conforming Radial Capture Arc (rad * 0.905 .. rad * 0.945)
		var arc_mi: MeshInstance3D = vis["arc_mi"]
		var arc_im: ImmediateMesh = vis["arc_im"]
		var arc_mat: StandardMaterial3D = vis["arc_mat"]
		var last_p: float = float(vis.get("last_progress", -1.0))
		if absf(progress - last_p) > 0.004 or absf(rad - float(vis.get("last_rad", -1.0))) > 0.05:
			_rebuild_capture_arc_mesh(arc_im, site_world_pos.x, site_world_pos.z, site_world_pos.y, rad * 0.905, rad * 0.945, progress, 0.24)
			vis["last_progress"] = progress
			vis["last_rad"] = rad
		arc_mi.visible = progress > 0.01
		var arc_shimmer := 0.84 + 0.16 * sin(_sim_time * 4.6 + float(sid) * 1.3)
		var acol := Color(1.0, 0.82, 0.26) if ascension_active else cap_col.lerp(Color(1.0, 0.92, 0.58), 0.38)
		arc_mat.albedo_color = Color(acol.r * 1.55 * arc_shimmer, acol.g * 1.55 * arc_shimmer, acol.b * 1.55 * arc_shimmer, 0.62 * arc_shimmer)

		# 4. Terrain-Conforming UV-Rotating Inner Shinto Solar Mandala Disc (mesh locked to slope, UV spins!)
		var shrine_mandala_mat: ShaderMaterial = vis["shrine_mandala_mat"]
		var m_spin := 0.95 if is_capturing else (0.35 if is_owned else 0.14)
		var cur_spin: float = float(vis.get("mandala_spin", 0.0)) + delta * m_spin
		vis["mandala_spin"] = cur_spin
		var m_alpha := lerpf(0.18, 0.40, progress) if (is_capturing or is_owned) else 0.14
		var m_shimmer := 0.88 + 0.12 * sin(_sim_time * 3.8 + float(sid) * 2.0)
		var m_col := Color(1.0, 0.24, 0.18) if contested else (cap_col if is_capturing else owner_col).lerp(Color(1.0, 0.84, 0.34), 0.52)
		shrine_mandala_mat.set_shader_parameter("spin_angle", cur_spin)
		shrine_mandala_mat.set_shader_parameter("tint_color", Color(m_col.r * 1.55, m_col.g * 1.55, m_col.b * 1.55, m_alpha * m_shimmer))

		# 5. Leading Capture Spirit Orb gliding smoothly along the terrain-conforming capture arc tip!
		var orb_root: Node3D = vis["capture_orb"]
		var orb_core_mat: StandardMaterial3D = vis["orb_core_mat"]
		var orb_halo_mat: StandardMaterial3D = vis["orb_halo_mat"]
		var show_orb := progress > 0.01 and progress < 0.995
		orb_root.visible = show_orb
		if show_orb:
			var orb_ang := progress * TAU
			var orb_r := rad * 0.925
			var ox := cos(orb_ang) * orb_r
			var oz := sin(orb_ang) * orb_r
			var orb_gy := _sample_safe_ring_height(site_world_pos.x + ox, site_world_pos.z + oz) - site_world_pos.y
			var bob := 0.12 * sin(_sim_time * 6.4 + float(sid))
			orb_root.position = Vector3(ox, orb_gy + 0.38 + bob, oz)
			var opulse := 0.86 + 0.20 * sin(_sim_time * 8.2 + float(sid))
			orb_root.scale = Vector3.ONE * opulse
			var ocol := Color(1.0, 0.26, 0.18) if contested else cap_col.lerp(Color(1.0, 0.94, 0.64), 0.58)
			orb_core_mat.albedo_color = Color(ocol.r * 2.6, ocol.g * 2.6, ocol.b * 2.6, 0.95)
			orb_halo_mat.albedo_color = Color(ocol.r * 1.8, ocol.g * 1.8, ocol.b * 1.8, 0.38)

		# 6. Warm Ambient Shrine Lantern Glow under Torii crossbar (0.4 neutral -> 2.2 capturing/owned!)
		var shrine_light: OmniLight3D = vis["shrine_light"]
		var l_target := 2.2 if (is_capturing or is_owned) else 0.4
		var l_pulse := 1.0 + 0.12 * sin(_sim_time * 3.4 + float(sid) * 1.6)
		shrine_light.light_energy = l_target * l_pulse
		var l_col := Color(1.0, 0.28, 0.20) if contested else Color(1.0, 0.84, 0.44).lerp(cap_col if is_capturing else owner_col, 0.24 if (is_capturing or is_owned) else 0.0)
		shrine_light.light_color = l_col

		# 7. Periodic Ambient Kami Spirit Particles (throttled per-site, ultra-lightweight!)
		if vfx_manager != null and vfx_manager.has_method("spawn_sacred_site_ambient"):
			var amb_cd: float = float(vis.get("ambient_cd", 0.25)) - delta
			if amb_cd <= 0.0:
				if is_capturing:
					vfx_manager.call("spawn_sacred_site_ambient", site_world_pos, cap_col, true)
					amb_cd = 0.42
				elif is_owned and not contested:
					vfx_manager.call("spawn_sacred_site_ambient", site_world_pos, owner_col, false)
					amb_cd = 0.85
				else:
					amb_cd = 0.35
			vis["ambient_cd"] = amb_cd

		# 8. Contested pulsing terrain-conforming crimson warning ring
		var contested_ring: MeshInstance3D = vis["contested_ring"]
		var contested_mat: StandardMaterial3D = vis["contested_mat"]
		contested_ring.visible = contested
		if contested:
			var pulse_c := 0.5 + 0.5 * sin(_sim_time * 8.4 + float(sid) * 1.9)
			var csc := lerpf(0.96, 1.04, pulse_c)
			contested_ring.scale = Vector3(csc, 1.0, csc)
			contested_mat.albedo_color = Color(2.4, 0.26, 0.22, lerpf(0.45, 0.95, pulse_c))

		# 9. Amplified Golden Ascension Halo + Luminous Sky Light Pillar when Sacred Victory is active!
		var asc_group: Node3D = vis["ascension_group"]
		asc_group.visible = ascension_active
		if ascension_active:
			var shimmer := 0.86 + 0.14 * sin(_sim_time * 4.8 + float(sid) * 2.1)
			var halo_low: MeshInstance3D = vis["halo_low"]
			var halo_high: MeshInstance3D = vis["halo_high"]
			var pillar_outer: MeshInstance3D = vis["pillar_outer"]
			var pillar_core: MeshInstance3D = vis["pillar_core"]
			var halo_low_mat: StandardMaterial3D = vis["halo_low_mat"]
			var halo_high_mat: StandardMaterial3D = vis["halo_high_mat"]
			var pillar_outer_mat: StandardMaterial3D = vis["pillar_outer_mat"]
			var pillar_core_mat: StandardMaterial3D = vis["pillar_core_mat"]
			var asc_light: OmniLight3D = vis["asc_light"]

			halo_low.rotate_y(delta * 0.65)
			halo_high.rotate_y(-delta * 1.05)
			halo_high.position.y = 7.3 + 0.35 * sin(_sim_time * 2.4 + float(sid))
			pillar_outer.rotate_y(delta * 0.45)
			pillar_core.rotate_y(-delta * 0.80)

			halo_low_mat.albedo_color = Color(1.95 * shimmer, 1.48 * shimmer, 0.42 * shimmer, 0.76)
			halo_high_mat.albedo_color = Color(2.25 * shimmer, 1.78 * shimmer, 0.58 * shimmer, 0.84)
			pillar_outer_mat.albedo_color = Color(1.45 * shimmer, 1.06 * shimmer, 0.28 * shimmer, 0.20)
			pillar_core_mat.albedo_color = Color(1.85 * shimmer, 1.56 * shimmer, 0.78 * shimmer, 0.28)
			asc_light.light_energy = 5.2 * shimmer

	for sid in _sacred_site_visuals.keys():
		if not active_ids.has(sid):
			var old_vis: Dictionary = _sacred_site_visuals[sid]
			var old_root: Node3D = old_vis.get("root", null) as Node3D
			if old_root != null and is_instance_valid(old_root):
				old_root.queue_free()
			_sacred_site_visuals.erase(sid)


func _create_sacred_site_visual(site: Dictionary) -> Dictionary:
	var sx: float = float(site.get("x", 0.0))
	var sz: float = float(site.get("z", 0.0))
	var sy: float = float(site.get("y", sample_terrain_height(sx, sz)))
	var rad: float = clampf(float(site.get("radius", 7.5)), 4.0, 14.0)
	var init_owner: int = int(site.get("owner_team", -1))
	var init_prog: float = clampf(float(site.get("progress", 0.0)), 0.0, 1.0)

	var sid: int = int(site.get("id", 0))
	var root := Node3D.new()
	root.name = "SacredSite_%d" % sid
	root.position = Vector3(sx, sy, sz)
	root.set_meta("entity_type", "sacred_site")
	root.set_meta("entity_id", sid)
	_sacred_sites_root.add_child(root)

	# Layer-2 PickCollider Area3D so Sacred Torii Sites are effortlessly hoverable & clickable!
	var s_area := Area3D.new()
	s_area.name = "PickCollider"
	s_area.monitoring = false
	s_area.monitorable = true
	s_area.collision_layer = 2
	s_area.collision_mask = 0
	s_area.set_meta("entity_type", "sacred_site")
	s_area.set_meta("entity_id", sid)
	var s_cs := CollisionShape3D.new()
	var s_cyl := CylinderShape3D.new()
	s_cyl.radius = 3.2
	s_cyl.height = 5.6
	s_cs.shape = s_cyl
	s_cs.position = Vector3(0.0, 2.8, 0.0)
	s_area.add_child(s_cs)
	root.add_child(s_area)

	# Reuse existing decorative prop_torii_gate if within 4.5m AND hide any other decorative Torii within 36m
	# so TWO identical red Torii arches NEVER stand awkwardly side-by-side!
	var bound_existing := false
	for lnode in _landmark_torii_nodes:
		if is_instance_valid(lnode):
			var d2 := Vector2(lnode.position.x - sx, lnode.position.z - sz).length_squared()
			if d2 <= 20.25 and not bound_existing:
				bound_existing = true
			elif d2 <= 1296.0: # 36m exclusion zone around any capturable Sacred Torii
				lnode.visible = false

	if not bound_existing:
		var torii_prefab := _factory.find_prefab("prop_torii_gate")
		var gate: Node3D
		if torii_prefab != null:
			gate = torii_prefab.instantiate() as Node3D
			_normalize_static_lod_ranges(gate)
		else:
			var verm := _factory.make_comic_material(Color(0.88, 0.14, 0.10), false, Color.WHITE, false, 0.42, 0.08)
			var lacq := _factory.make_comic_material(Color(0.08, 0.07, 0.11), false, Color.WHITE, false, 0.30, 0.18)
			gate = _make_procedural_torii(vermilion_or_default(verm), lacq)
		gate.scale = Vector3.ONE * 1.16
		gate.rotation.y = atan2(-sx, -sz)
		root.add_child(gate)

	# Ceremonial twin Clan Nobori banners flanking the Sacred Torii (hoist by progress + billowing wind sway!)
	var banner_mat := ShaderMaterial.new()
	banner_mat.shader = load(SHADER_MASTER) as Shader
	banner_mat.set_shader_parameter("albedo_tint", Color(0.92, 0.88, 0.78))
	banner_mat.set_shader_parameter("roughness_default", 0.78)
	banner_mat.set_shader_parameter("metallic_default", 0.02)
	banner_mat.set_shader_parameter("wind_sway", true)
	banner_mat.set_shader_parameter("wind_amp", 0.14)
	banner_mat.set_shader_parameter("wind_speed", 2.6)
	var pole_mat := _factory.make_comic_material(Color(0.18, 0.12, 0.08), false, Color.WHITE, false, 0.76, 0.06)
	var banners: Array[MeshInstance3D] = []
	var init_banner_y := lerpf(1.25, 3.10, init_prog)
	for side_x: float in [-3.4, 3.4]:
		var pole := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.055; pc.bottom_radius = 0.075; pc.height = 4.4; pc.radial_segments = 8
		pole.mesh = pc
		pole.material_override = pole_mat
		pole.position = Vector3(side_x, 2.2, 0.45)
		root.add_child(pole)

		var cloth := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(0.68, 2.15, 0.04)
		cloth.mesh = cb
		cloth.material_override = banner_mat
		cloth.position = Vector3(side_x + (0.36 if side_x > 0.0 else -0.36), init_banner_y, 0.45)
		root.add_child(cloth)
		banners.append(cloth)

	var mandala_tex: Texture2D = vfx_manager._tex_solar_mandala if (vfx_manager != null and vfx_manager._tex_solar_mandala != null) else null
	var halo_plane := PlaneMesh.new()
	halo_plane.size = Vector2(2.0, 2.0)

	# 1. Delicate Terrain-Conforming Outer Ground Capture Ring (hugs hills/slopes with ZERO clipping!)
	var outer_mesh := _build_terrain_ring_mesh(sx, sz, sy, rad * 0.962, rad * 1.0, 0.20, 72)
	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	outer_mat.render_priority = 2
	var outer_ring := MeshInstance3D.new()
	outer_ring.mesh = outer_mesh
	outer_ring.material_override = outer_mat
	outer_ring.position = Vector3.ZERO
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_ring)

	# 2. Terrain-Conforming UV-Rotating Inner Shinto Solar Mandala Disc (rad * 0.72, ZERO terrain clipping!)
	var shrine_mandala_mat := ShaderMaterial.new()
	shrine_mandala_mat.shader = _get_or_build_mandala_spin_shader()
	shrine_mandala_mat.set_shader_parameter("albedo_tex", mandala_tex)
	shrine_mandala_mat.set_shader_parameter("spin_angle", 0.0)
	shrine_mandala_mat.set_shader_parameter("tint_color", Color(1.0, 0.88, 0.48, 0.14))
	shrine_mandala_mat.render_priority = 2
	var shrine_mandala := MeshInstance3D.new()
	shrine_mandala.mesh = _build_terrain_disc_mesh(sx, sz, sy, rad * 0.72, 0.26, 8, 44)
	shrine_mandala.material_override = shrine_mandala_mat
	shrine_mandala.position = Vector3.ZERO
	shrine_mandala.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shrine_mandala)

	# 3. Sleek Glowing Calligraphic Terrain-Conforming Radial Capture Progress Arc (rad * 0.905 .. rad * 0.945)
	var arc_im := ImmediateMesh.new()
	var arc_mat := StandardMaterial3D.new()
	arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	arc_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	arc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	arc_mat.render_priority = 3
	var arc_mi := MeshInstance3D.new()
	arc_mi.mesh = arc_im
	arc_mi.material_override = arc_mat
	arc_mi.position = Vector3.ZERO
	arc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arc_mi)

	# 4. Leading Capture Spirit Orb (bright r=0.28m core + soft halo gliding at arc tip!)
	var orb_root := Node3D.new()
	orb_root.name = "CaptureSpiritOrb"
	orb_root.visible = false
	var orb_core_mesh := SphereMesh.new()
	orb_core_mesh.radius = 0.28
	orb_core_mesh.height = 0.56
	orb_core_mesh.radial_segments = 14
	orb_core_mesh.rings = 8
	var orb_core_mat := StandardMaterial3D.new()
	orb_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	orb_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	orb_core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	orb_core_mat.render_priority = 5
	var orb_core_mi := MeshInstance3D.new()
	orb_core_mi.mesh = orb_core_mesh
	orb_core_mi.material_override = orb_core_mat
	orb_core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb_root.add_child(orb_core_mi)

	var orb_halo_mesh := SphereMesh.new()
	orb_halo_mesh.radius = 0.58
	orb_halo_mesh.height = 1.16
	orb_halo_mesh.radial_segments = 12
	orb_halo_mesh.rings = 6
	var orb_halo_mat := StandardMaterial3D.new()
	orb_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	orb_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	orb_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	orb_halo_mat.render_priority = 4
	var orb_halo_mi := MeshInstance3D.new()
	orb_halo_mi.mesh = orb_halo_mesh
	orb_halo_mi.material_override = orb_halo_mat
	orb_halo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb_root.add_child(orb_halo_mi)
	root.add_child(orb_root)

	# 5. Subtle Warm Shrine Lantern Light under Torii crossbar (Forward+ cluster-safe!)
	var shrine_light := OmniLight3D.new()
	shrine_light.position = Vector3(0.0, 4.35, 0.0)
	shrine_light.light_color = Color(1.0, 0.84, 0.44)
	shrine_light.omni_range = 9.5
	shrine_light.omni_attenuation = 1.6
	shrine_light.light_energy = 0.4
	shrine_light.shadow_enabled = false
	root.add_child(shrine_light)

	# 6. Contested Terrain-Conforming Crimson Pulse Ring
	var contested_mesh := _build_terrain_ring_mesh(sx, sz, sy, rad * 0.78, rad * 0.85, 0.25, 56)
	var contested_mat := StandardMaterial3D.new()
	contested_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	contested_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	contested_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	contested_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	contested_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	contested_mat.render_priority = 4
	var contested_ring := MeshInstance3D.new()
	contested_ring.mesh = contested_mesh
	contested_ring.material_override = contested_mat
	contested_ring.position = Vector3.ZERO
	contested_ring.visible = false
	contested_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(contested_ring)

	# 7. Golden Ascension Halo + Luminous 42m Sky Light Pillar (visible during 180s Sacred Victory countdown!)
	var asc_group := Node3D.new()
	asc_group.name = "AscensionHaloGroup"
	asc_group.visible = false
	root.add_child(asc_group)

	var halo_low_mat := StandardMaterial3D.new()
	halo_low_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_low_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_low_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_low_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_low_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo_low_mat.albedo_texture = mandala_tex
	halo_low_mat.render_priority = 4
	var halo_low := MeshInstance3D.new()
	halo_low.mesh = halo_plane
	halo_low.material_override = halo_low_mat
	halo_low.position = Vector3(0.0, 0.30, 0.0)
	halo_low.scale = Vector3(rad * 1.12, 1.0, rad * 1.12)
	halo_low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	asc_group.add_child(halo_low)

	var halo_high_mat := StandardMaterial3D.new()
	halo_high_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_high_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_high_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_high_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_high_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo_high_mat.albedo_texture = mandala_tex
	halo_high_mat.render_priority = 5
	var halo_high := MeshInstance3D.new()
	halo_high.mesh = halo_plane
	halo_high.material_override = halo_high_mat
	halo_high.position = Vector3(0.0, 7.3, 0.0)
	halo_high.scale = Vector3(5.6, 1.0, 5.6)
	halo_high.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	asc_group.add_child(halo_high)

	var pillar_outer_mesh := CylinderMesh.new()
	pillar_outer_mesh.top_radius = 1.05
	pillar_outer_mesh.bottom_radius = 2.55
	pillar_outer_mesh.height = 42.0
	pillar_outer_mesh.radial_segments = 16
	pillar_outer_mesh.cap_top = false
	pillar_outer_mesh.cap_bottom = false
	var pillar_outer_mat := StandardMaterial3D.new()
	pillar_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pillar_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pillar_outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pillar_outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	pillar_outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pillar_outer_mat.render_priority = 4
	var pillar_outer := MeshInstance3D.new()
	pillar_outer.mesh = pillar_outer_mesh
	pillar_outer.material_override = pillar_outer_mat
	pillar_outer.position = Vector3(0.0, 21.0, 0.0)
	pillar_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	asc_group.add_child(pillar_outer)

	var pillar_core_mesh := CylinderMesh.new()
	pillar_core_mesh.top_radius = 0.36
	pillar_core_mesh.bottom_radius = 0.98
	pillar_core_mesh.height = 46.0
	pillar_core_mesh.radial_segments = 12
	pillar_core_mesh.cap_top = false
	pillar_core_mesh.cap_bottom = false
	var pillar_core_mat := StandardMaterial3D.new()
	pillar_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pillar_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pillar_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pillar_core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	pillar_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pillar_core_mat.render_priority = 5
	var pillar_core := MeshInstance3D.new()
	pillar_core.mesh = pillar_core_mesh
	pillar_core.material_override = pillar_core_mat
	pillar_core.position = Vector3(0.0, 23.0, 0.0)
	pillar_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	asc_group.add_child(pillar_core)

	var asc_light := OmniLight3D.new()
	asc_light.position = Vector3(0.0, 5.2, 0.0)
	asc_light.light_color = Color(1.0, 0.84, 0.36)
	asc_light.omni_range = 24.0
	asc_light.light_energy = 5.6
	asc_light.shadow_enabled = false
	asc_group.add_child(asc_light)

	return {
		"root": root,
		"banner_mat": banner_mat,
		"banners": banners,
		"banner_y": init_banner_y,
		"outer_ring": outer_ring,
		"outer_mat": outer_mat,
		"shrine_mandala": shrine_mandala,
		"shrine_mandala_mat": shrine_mandala_mat,
		"arc_mi": arc_mi,
		"arc_im": arc_im,
		"arc_mat": arc_mat,
		"capture_orb": orb_root,
		"orb_core_mat": orb_core_mat,
		"orb_halo_mat": orb_halo_mat,
		"shrine_light": shrine_light,
		"contested_ring": contested_ring,
		"contested_mat": contested_mat,
		"ascension_group": asc_group,
		"halo_low": halo_low,
		"halo_high": halo_high,
		"pillar_outer": pillar_outer,
		"pillar_core": pillar_core,
		"halo_low_mat": halo_low_mat,
		"halo_high_mat": halo_high_mat,
		"pillar_outer_mat": pillar_outer_mat,
		"pillar_core_mat": pillar_core_mat,
		"asc_light": asc_light,
		"prev_owner": init_owner,
		"ambient_cd": 0.25,
		"last_progress": -1.0,
		"last_rad": -1.0,
	}


func vermilion_or_default(m: Material) -> Material:
	return m


func _sample_safe_ring_height(wx: float, wz: float) -> float:
	# Take the local maximum over a 0.65m stencil so terrain triangle ridges NEVER slice through ground rings!
	var h := sample_terrain_height(wx, wz)
	h = maxf(h, sample_terrain_height(wx + 0.65, wz))
	h = maxf(h, sample_terrain_height(wx - 0.65, wz))
	h = maxf(h, sample_terrain_height(wx, wz + 0.65))
	h = maxf(h, sample_terrain_height(wx, wz - 0.65))
	return h


func _get_or_build_mandala_spin_shader() -> Shader:
	if _mandala_spin_shader != null:
		return _mandala_spin_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform vec4 tint_color : source_color = vec4(1.0, 0.88, 0.48, 0.22);
uniform float spin_angle = 0.0;
void fragment() {
	vec2 p = UV - vec2(0.5);
	float c = cos(spin_angle);
	float s = sin(spin_angle);
	vec2 ruv = vec2(p.x * c - p.y * s, p.x * s + p.y * c) + vec2(0.5);
	vec4 tex = texture(albedo_tex, ruv);
	float radial = 1.0 - smoothstep(0.46, 0.50, length(p));
	ALBEDO = tex.rgb * tint_color.rgb;
	ALPHA = tex.a * tint_color.a * radial;
}
"""
	_mandala_spin_shader = sh
	return sh


func _build_terrain_ring_mesh(cx: float, cz: float, base_y: float, inner_r: float, outer_r: float, y_lift: float, segs: int = 72) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var x0i := c0 * inner_r; var z0i := s0 * inner_r
		var x0o := c0 * outer_r; var z0o := s0 * outer_r
		var x1o := c1 * outer_r; var z1o := s1 * outer_r
		var x1i := c1 * inner_r; var z1i := s1 * inner_r
		var p0 := Vector3(x0i, _sample_safe_ring_height(cx + x0i, cz + z0i) - base_y + y_lift, z0i)
		var p1 := Vector3(x0o, _sample_safe_ring_height(cx + x0o, cz + z0o) - base_y + y_lift, z0o)
		var p2 := Vector3(x1o, _sample_safe_ring_height(cx + x1o, cz + z1o) - base_y + y_lift, z1o)
		var p3 := Vector3(x1i, _sample_safe_ring_height(cx + x1i, cz + z1i) - base_y + y_lift, z1i)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
		st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p3)
	st.generate_normals()
	return st.commit()


func _build_terrain_disc_mesh(cx: float, cz: float, base_y: float, radius: float, y_lift: float, rad_steps: int = 5, segs: int = 40) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in range(rad_steps):
		var t0 := float(ri) / float(rad_steps)
		var t1 := float(ri + 1) / float(rad_steps)
		var r0 := radius * t0
		var r1 := radius * t1
		for si in range(segs):
			var a0 := (float(si) / float(segs)) * TAU
			var a1 := (float(si + 1) / float(segs)) * TAU
			var c0 := cos(a0); var s0 := sin(a0)
			var c1 := cos(a1); var s1 := sin(a1)
			var x00 := c0 * r0; var z00 := s0 * r0
			var x10 := c0 * r1; var z10 := s0 * r1
			var x11 := c1 * r1; var z11 := s1 * r1
			var x01 := c1 * r0; var z01 := s1 * r0
			var p00 := Vector3(x00, _sample_safe_ring_height(cx + x00, cz + z00) - base_y + y_lift, z00)
			var p10 := Vector3(x10, _sample_safe_ring_height(cx + x10, cz + z10) - base_y + y_lift, z10)
			var p11 := Vector3(x11, _sample_safe_ring_height(cx + x11, cz + z11) - base_y + y_lift, z11)
			var p01 := Vector3(x01, _sample_safe_ring_height(cx + x01, cz + z01) - base_y + y_lift, z01)
			var uv00 := Vector2(0.5 + c0 * 0.5 * t0, 0.5 + s0 * 0.5 * t0)
			var uv10 := Vector2(0.5 + c0 * 0.5 * t1, 0.5 + s0 * 0.5 * t1)
			var uv11 := Vector2(0.5 + c1 * 0.5 * t1, 0.5 + s1 * 0.5 * t1)
			var uv01 := Vector2(0.5 + c1 * 0.5 * t0, 0.5 + s1 * 0.5 * t0)
			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv10); st.add_vertex(p10)
			st.set_uv(uv11); st.add_vertex(p11)
			if ri > 0:
				st.set_uv(uv00); st.add_vertex(p00)
				st.set_uv(uv11); st.add_vertex(p11)
				st.set_uv(uv01); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


func _rebuild_capture_arc_mesh(im: ImmediateMesh, cx: float, cz: float, base_y: float, inner_r: float, outer_r: float, progress: float, y_lift: float = 0.24) -> void:
	im.clear_surfaces()
	var p := clampf(progress, 0.0, 1.0)
	if p <= 0.005:
		return
	var segs := maxi(6, int(ceil(64.0 * p)))
	var max_ang := p * TAU
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var a0 := (float(i) / float(segs)) * max_ang
		var a1 := (float(i + 1) / float(segs)) * max_ang
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var x0i := c0 * inner_r; var z0i := s0 * inner_r
		var x0o := c0 * outer_r; var z0o := s0 * outer_r
		var x1o := c1 * outer_r; var z1o := s1 * outer_r
		var x1i := c1 * inner_r; var z1i := s1 * inner_r
		var p0 := Vector3(x0i, _sample_safe_ring_height(cx + x0i, cz + z0i) - base_y + y_lift, z0i)
		var p1 := Vector3(x0o, _sample_safe_ring_height(cx + x0o, cz + z0o) - base_y + y_lift, z0o)
		var p2 := Vector3(x1o, _sample_safe_ring_height(cx + x1o, cz + z1o) - base_y + y_lift, z1o)
		var p3 := Vector3(x1i, _sample_safe_ring_height(cx + x1i, cz + z1i) - base_y + y_lift, z1i)
		im.surface_add_vertex(p0)
		im.surface_add_vertex(p1)
		im.surface_add_vertex(p2)
		im.surface_add_vertex(p0)
		im.surface_add_vertex(p2)
		im.surface_add_vertex(p3)
	im.surface_end()


func _parse_qa_masterpiece_flags() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-brush-arm="):
			_qa_brush_arm_power = arg.substr(15).strip_edges().to_lower()
		elif arg.begins_with("--qa-brush-cast="):
			_qa_brush_cast_power = arg.substr(16).strip_edges().to_lower()
		elif arg == "--qa-sacred-ascension":
			_qa_sacred_ascension = true
		elif arg == "--qa-sacred-capture":
			_qa_sacred_capture = true


func _tick_qa_masterpiece_hooks() -> void:
	if _qa_brush_arm_power.is_empty() and _qa_brush_cast_power.is_empty() and not _qa_sacred_ascension and not _qa_sacred_capture:
		return
	_qa_frame_count += 1

	# Fire primary QA preview triggers once camera, HUD & CelestialBrushOverlay are fully ready
	if not _qa_actions_done and _qa_frame_count >= 16:
		_qa_actions_done = true
		var parent_n := get_parent()
		var cam_in: Node = parent_n.get_node_or_null("RtsCameraInput") if parent_n != null else null
		var hud_n: Node = parent_n.get_node_or_null("RtsHud") if parent_n != null else null

		if _qa_sacred_ascension:
			_sacred_victory_team = local_team
			_sacred_victory_timer = 179.0
			if hud_n != null and hud_n.has_method("set_qa_sacred_ascension_preview"):
				hud_n.call("set_qa_sacred_ascension_preview", local_team, 179.0)
			var gs := get_node_or_null("/root/GameSettings")
			var has_explicit_focus := gs != null and not str(gs.qa_focus_target).is_empty()
			if not has_explicit_focus and cam_in != null and cam_in.has_method("jump_to_world"):
				var sp := get_first_sacred_site_position()
				if sp != Vector3(99999.0, 0.0, 0.0):
					cam_in.call("jump_to_world", sp)
		elif _qa_sacred_capture:
			var gs_c := get_node_or_null("/root/GameSettings")
			var has_explicit_focus_c := gs_c != null and not str(gs_c.qa_focus_target).is_empty()
			if not has_explicit_focus_c and cam_in != null and cam_in.has_method("jump_to_world"):
				var sp_c := get_first_sacred_site_position()
				if sp_c != Vector3(99999.0, 0.0, 0.0):
					cam_in.call("jump_to_world", sp_c)

		if not _qa_brush_arm_power.is_empty():
			if cam_in != null and cam_in.has_method("start_brush_mode"):
				cam_in.call("start_brush_mode", _qa_brush_arm_power, true)
			elif brush_overlay != null and brush_overlay.has_method("set_active_power"):
				brush_overlay.call("set_active_power", _qa_brush_arm_power)
			if brush_overlay != null and brush_overlay.has_method("qa_paint_demo_stroke"):
				brush_overlay.call("qa_paint_demo_stroke", _qa_brush_arm_power)

		if not _qa_brush_cast_power.is_empty():
			var base := get_local_base_position()
			var cast_pos := Vector3(base.x, sample_terrain_height(base.x, base.z), base.z)
			if vfx_manager != null:
				if _qa_brush_cast_power == "sunrise":
					vfx_manager.spawn_brush_sunrise(cast_pos)
					vfx_manager.sync_solar_reveals([
						{ "id": 9999, "team": -1, "x": cast_pos.x, "z": cast_pos.z, "y": cast_pos.y, "radius": 16.5, "time_remaining": 14.0 }
					], Callable(self, "sample_terrain_height"), 0.016, local_team)
				else:
					vfx_manager._dispatch_event("brush_" + _qa_brush_cast_power, cast_pos)
			if brush_overlay != null and brush_overlay.has_method("trigger_cast_stamp"):
				var vp := get_viewport()
				var scr := (vp.get_visible_rect().size * 0.5) if vp != null else Vector2(960.0, 540.0)
				if vp != null and vp.get_camera_3d() != null and not vp.get_camera_3d().is_position_behind(cast_pos):
					scr = vp.get_camera_3d().unproject_position(cast_pos + Vector3(0.0, 2.2, 0.0))
				brush_overlay.call("trigger_cast_stamp", _qa_brush_cast_power, scr)


# =============================================================================
# Procedural Bamboo Hunting Javelin, Additive Skeletal Poses & RMB Formation Preview
# =============================================================================

func _make_hunting_spear_prop(skel: Skeleton3D, unit_node: Node3D) -> Node3D:
	if _hunting_spear_bamboo_mat == null:
		_hunting_spear_bamboo_mat = _factory.make_comic_material(Color(0.76, 0.58, 0.30), false, Color.WHITE, false, 0.72, 0.05)
	if _hunting_spear_steel_mat == null:
		_hunting_spear_steel_mat = _factory.make_comic_material(Color(0.24, 0.27, 0.32), false, Color.WHITE, false, 0.28, 0.80)
	if _hunting_spear_wrap_mat == null:
		_hunting_spear_wrap_mat = _factory.make_comic_material(Color(0.46, 0.14, 0.10), false, Color.WHITE, false, 0.82, 0.04)

	var spear_root := Node3D.new()
	spear_root.name = "HuntingJavelinRoot"

	# 1.65m tapered bamboo shaft (origin at grip slightly aft of balance point)
	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.014
	sm.bottom_radius = 0.022
	sm.height = 1.65
	sm.radial_segments = 6
	shaft.mesh = sm
	shaft.material_override = _hunting_spear_bamboo_mat
	shaft.position = Vector3(0.0, 0.16, 0.0)
	spear_root.add_child(shaft)

	# Crimson-lacquered hemp binding collar below spearhead
	var wrap := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.024
	wm.bottom_radius = 0.024
	wm.height = 0.11
	wm.radial_segments = 6
	wrap.mesh = wm
	wrap.material_override = _hunting_spear_wrap_mat
	wrap.position = Vector3(0.0, 0.94, 0.0)
	spear_root.add_child(wrap)

	# Forged dark steel leaf spearhead (0.26m tapered flat leaf blade)
	var blade := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.002
	bm.bottom_radius = 0.044
	bm.height = 0.26
	bm.radial_segments = 4
	blade.mesh = bm
	blade.material_override = _hunting_spear_steel_mat
	blade.scale = Vector3(0.42, 1.0, 1.0)
	blade.position = Vector3(0.0, 1.12, 0.0)
	spear_root.add_child(blade)

	# Attach to right hand BoneAttachment3D on hand_R (with exact skeleton scale compensation), else unit root right side
	var hand_idx := skel.find_bone("hand_R") if skel != null else -1
	if skel != null and hand_idx >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = "HuntingSpearAttach"
		ba.bone_name = "hand_R"
		skel.add_child(ba)
		var skel_scale := 1.0
		var cur_n: Node = skel
		while cur_n != null and cur_n != unit_node:
			if cur_n is Node3D:
				skel_scale *= (cur_n as Node3D).scale.x
			cur_n = cur_n.get_parent()
		var inv_s := 1.0 / maxf(0.18, skel_scale)
		spear_root.scale = Vector3.ONE * inv_s
		spear_root.position = Vector3(0.04, 0.10, 0.02) * inv_s
		spear_root.rotation_degrees = Vector3(80.0, 0.0, 0.0)
		ba.add_child(spear_root)
	else:
		spear_root.position = Vector3(0.32, 1.18, 0.22)
		spear_root.rotation_degrees = Vector3(68.0, 0.0, -8.0)
		unit_node.add_child(spear_root)

	return spear_root


func _make_villager_food_basket_prop(skel: Skeleton3D, unit_node: Node3D) -> Node3D:
	if _food_basket_weave_mat == null:
		_food_basket_weave_mat = _factory.make_comic_material(Color(0.76, 0.58, 0.32), false, Color.WHITE, false, 0.86, 0.02)
	if _food_basket_rim_mat == null:
		_food_basket_rim_mat = _factory.make_comic_material(Color(0.46, 0.30, 0.15), false, Color.WHITE, false, 0.84, 0.04)
	if _food_basket_fill_mat == null:
		_food_basket_fill_mat = _factory.make_comic_material(Color(0.95, 0.90, 0.74), false, Color.WHITE, false, 0.88, 0.0)
	if _food_basket_berry_mat == null:
		_food_basket_berry_mat = _factory.make_comic_material(Color(0.84, 0.16, 0.24), false, Color.WHITE, false, 0.55, 0.05)

	var basket_root := Node3D.new()
	basket_root.name = "VillagerHandFoodBasket"

	# Compact woven bamboo hand basket body (0.28m wide, tucked cleanly in right palm)
	var body := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.145; bm.bottom_radius = 0.105; bm.height = 0.19; bm.radial_segments = 10
	body.mesh = bm
	body.material_override = _food_basket_weave_mat
	body.position = Vector3(0.0, -0.10, 0.0)
	basket_root.add_child(body)

	# Dark woven bamboo rim ring
	var rim := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.128; rm.outer_radius = 0.154; rm.rings = 10; rm.ring_segments = 6
	rim.mesh = rm
	rim.material_override = _food_basket_rim_mat
	rim.position = Vector3(0.0, -0.01, 0.0)
	basket_root.add_child(rim)

	# Plump rice & berry harvest mound peeking over the rim
	var mound := MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 0.125; mm.height = 0.11; mm.radial_segments = 8; mm.rings = 4
	mound.mesh = mm
	mound.material_override = _food_basket_fill_mat
	mound.position = Vector3(0.0, 0.01, 0.0)
	basket_root.add_child(mound)

	for b_off: Vector3 in [Vector3(0.04, 0.055, 0.03), Vector3(-0.045, 0.05, -0.025), Vector3(0.01, 0.06, -0.04)]:
		var pip := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 0.026; pm.height = 0.048; pm.radial_segments = 6; pm.rings = 3
		pip.mesh = pm
		pip.material_override = _food_basket_berry_mat
		pip.position = b_off
		basket_root.add_child(pip)

	# Arched bamboo handle resting right inside hand_R grip
	var handle := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = 0.11; hm.outer_radius = 0.128; hm.rings = 10; hm.ring_segments = 5
	handle.mesh = hm
	handle.material_override = _food_basket_rim_mat
	handle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	handle.position = Vector3(0.0, 0.01, 0.0)
	basket_root.add_child(handle)

	# Attach directly to hand_R BoneAttachment3D with exact skeleton scale compensation!
	var hand_idx := skel.find_bone("hand_R") if skel != null else -1
	if skel != null and hand_idx >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = "FoodBasketAttach"
		ba.bone_name = "hand_R"
		skel.add_child(ba)
		var skel_scale := 1.0
		var cur_n: Node = skel
		while cur_n != null and cur_n != unit_node:
			if cur_n is Node3D:
				skel_scale *= (cur_n as Node3D).scale.x
			cur_n = cur_n.get_parent()
		var inv_s := 1.0 / maxf(0.18, skel_scale)
		basket_root.scale = Vector3.ONE * inv_s
		basket_root.position = Vector3(0.02, 0.08, 0.03) * inv_s
		ba.add_child(basket_root)
	else:
		basket_root.position = Vector3(0.28, 0.92, 0.18)
		unit_node.add_child(basket_root)

	return basket_root


func _calibrate_unit_weapon_attachments(node: Node3D, kind: int) -> void:
	# Runtime safeguard matching our .tscn weapon fixes so EVERY unit's weapon/tool sits dead-center in the palm!
	match kind:
		2, 8, 12: # Samurai, Daimyo, Tokugawa Hatamoto
			var dao := node.find_child("curved_dao", true, false) as Node3D
			if dao != null:
				dao.position = Vector3.ZERO
		1: # Ashigaru (yari spear + shield)
			for nname in ["Cylinder_001", "han_shield_02"]:
				var pn := node.find_child(nname, true, false) as Node3D
				if pn != null:
					pn.position = Vector3.ZERO
		5, 13: # Shinobi, Iga Jonin (dual wakizashi)
			for nname in ["curved_dao", "curved_dao_001"]:
				var pn := node.find_child(nname, true, false) as Node3D
				if pn != null:
					pn.position = Vector3.ZERO
		0, 25, 29: # Villager (all 7 hand-held tools & carry bundles)
			for nname in ["Tool_Axe", "Tool_Hammer", "Tool_Hoe", "Tool_Knife", "Tool_Pick", "Carry_Wood", "Carry_Ore"]:
				var pn := node.find_child(nname, true, false) as Node3D
				if pn != null:
					pn.position = Vector3.ZERO
		4, 11, 28: # Cavalry, Takeda Akazonae, Shumon Rider
			var cdao := node.find_child("curved_dao", true, false) as Node3D
			if cdao != null:
				var cur_sc := cdao.transform.basis.get_scale()
				if cur_sc.length_squared() < 0.01:
					cur_sc = Vector3.ONE
				var cav_basis := Basis(Quaternion(0.707, 0.028, -0.028, 0.707).normalized()).scaled_local(cur_sc)
				cdao.transform = Transform3D(cav_basis, Vector3.ZERO)
		7, 10: # Teppo, Oda Tanegashima — aim barrel (+Z) horizontally forward along KATANA_BLADE_LOCAL with top sight (+Y) upright!
			var gun := node.find_child("Teppo_Arquebus", true, false) as Node3D
			if gun != null:
				var gun_basis := Basis(
					Vector3(0.996898, 0.0, -0.0785865),
					Vector3(0.0, 1.0, 0.0),
					Vector3(0.0785865, 0.0, 0.996898)
				)
				gun.transform = Transform3D(gun_basis, Vector3.ZERO)
		3: # Yumi Archer — hide dangling hand arrow cleanly
			var d_arr := node.find_child("weap_arrow_front-Geometry_001", true, false) as Node3D
			if d_arr != null:
				d_arr.position = Vector3.ZERO
				d_arr.visible = false


func _ground_dead_corpse_by_root_bone(node: Node3D, skel: Skeleton3D, ground_y: float, delta: float, cache_dict: Dictionary) -> void:
	if node == null or not is_instance_valid(node) or bool(cache_dict.get("blast_active", false)) or bool(cache_dict.get("blast_landed", false)):
		return
	var g_alpha := 1.0 - exp(-12.0 * delta)
	var kind: int = int(cache_dict.get("kind", -1))
	var is_hover_corpse := kind in [16, 17, 18, 19, 20, 21, 22]
	if not is_hover_corpse:
		# Ordinary grounded human/cavalry corpses collapse onto terrain cleanly and MUST NEVER sink below ground_y!
		node.position.y = lerpf(node.position.y, ground_y, g_alpha)
		return

	# Hovering Heroes & Demons wait >= 0.45s for their Death clip collapse before clamping root bone cleanly above ground_y
	var d_age: float = float(cache_dict.get("death_ground_age", 0.0)) + delta
	cache_dict["death_ground_age"] = d_age
	var target_y := maxf(ground_y, node.position.y)
	if d_age >= 0.45 and skel != null and is_instance_valid(skel):
		var ridx: int = int(cache_dict.get("corpse_root_bone", -2))
		if ridx == -2:
			ridx = -1
			for cname in ["hip", "Pelvis", "Spine_Low", "DragonRoot"]:
				var bi := skel.find_bone(cname)
				if bi >= 0:
					ridx = bi
					break
			cache_dict["corpse_root_bone"] = ridx
		if ridx >= 0:
			var bone_world_y: float = (skel.global_transform * skel.get_bone_global_pose(ridx).origin).y
			if bone_world_y > ground_y + 0.36:
				target_y = node.position.y - (bone_world_y - (ground_y + 0.24))
			elif bone_world_y < ground_y + 0.14:
				target_y = node.position.y + ((ground_y + 0.18) - bone_world_y)
			target_y = clampf(target_y, ground_y - 0.18, ground_y + 0.25)
	node.position.y = lerpf(node.position.y, target_y, g_alpha)


func _apply_unit_additive_pose(rec: Dictionary, _skel: Skeleton3D, _pose_bones: Dictionary, bone_eulers: Dictionary, weight: float) -> void:
	var smod: SkeletonModifier3D = rec.get("stance_mod", null) as SkeletonModifier3D
	if smod != null and is_instance_valid(smod):
		smod.set("attack_stabilize_weight", 0.0)
		smod.set("grip_mode", 0)
		smod.set("grip_weight", 0.0)
		smod.set("grip_aiming", false)
		smod.set("katana_ik_enabled", false)
		smod.set("kyudo_ik_enabled", false)
		smod.set("bone_eulers", bone_eulers)
		smod.set("pose_weight", weight)
		rec["pose_last_written"] = { "active": true }


func _clear_unit_additive_pose(rec: Dictionary, _skel: Skeleton3D) -> void:
	var smod: SkeletonModifier3D = rec.get("stance_mod", null) as SkeletonModifier3D
	if smod != null and is_instance_valid(smod):
		smod.set("attack_stabilize_weight", 0.0)
		smod.set("grip_mode", 0)
		smod.set("grip_weight", 0.0)
		smod.set("grip_aiming", false)
		smod.set("katana_ik_enabled", false)
		smod.set("katana_ik_weight", 0.0)
		smod.set("kyudo_ik_enabled", false)
		smod.set("kyudo_ik_weight", 0.0)
		smod.set("pose_weight", 0.0)
		smod.set("bone_eulers", {})
	rec["pose_last_written"] = {}


func _build_tactical_slot_disc_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 20
	var r_in := 0.25
	var r_out := 0.44
	var r_dot := 0.11
	var col_ring := Color(1.0, 1.0, 1.0, 0.94)
	var col_dot := Color(1.0, 1.0, 1.0, 0.72)
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var p_in0 := Vector3(c0 * r_in, 0.0, s0 * r_in)
		var p_out0 := Vector3(c0 * r_out, 0.0, s0 * r_out)
		var p_in1 := Vector3(c1 * r_in, 0.0, s1 * r_in)
		var p_out1 := Vector3(c1 * r_out, 0.0, s1 * r_out)
		st.set_normal(Vector3.UP); st.set_color(col_ring); st.add_vertex(p_in0)
		st.set_normal(Vector3.UP); st.set_color(col_ring); st.add_vertex(p_out0)
		st.set_normal(Vector3.UP); st.set_color(col_ring); st.add_vertex(p_out1)
		st.set_normal(Vector3.UP); st.set_color(col_ring); st.add_vertex(p_in0)
		st.set_normal(Vector3.UP); st.set_color(col_ring); st.add_vertex(p_out1)
		st.set_normal(Vector3.UP); st.set_color(col_ring); st.add_vertex(p_in1)
		# Crisp center dot
		st.set_normal(Vector3.UP); st.set_color(col_dot); st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP); st.set_color(col_dot); st.add_vertex(Vector3(c0 * r_dot, 0.0, s0 * r_dot))
		st.set_normal(Vector3.UP); st.set_color(col_dot); st.add_vertex(Vector3(c1 * r_dot, 0.0, s1 * r_dot))
	return st.commit()


func _build_tactical_chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_tip := Color(1.0, 1.0, 1.0, 1.0)
	var col_wing := Color(1.0, 1.0, 1.0, 0.85)
	var tip := Vector3(0.0, 0.0, 0.98)
	var wing_l := Vector3(-0.34, 0.0, 0.56)
	var wing_r := Vector3(0.34, 0.0, 0.56)
	var notch := Vector3(0.0, 0.0, 0.72)
	# Left blade of forward directional chevron
	st.set_normal(Vector3.UP); st.set_color(col_tip); st.add_vertex(tip)
	st.set_normal(Vector3.UP); st.set_color(col_wing); st.add_vertex(wing_l)
	st.set_normal(Vector3.UP); st.set_color(col_wing); st.add_vertex(notch)
	# Right blade of forward directional chevron
	st.set_normal(Vector3.UP); st.set_color(col_tip); st.add_vertex(tip)
	st.set_normal(Vector3.UP); st.set_color(col_wing); st.add_vertex(notch)
	st.set_normal(Vector3.UP); st.set_color(col_wing); st.add_vertex(wing_r)
	return st.commit()


func _ensure_rmb_formation_preview() -> void:
	if _rmb_preview_root != null and is_instance_valid(_rmb_preview_root):
		return
	_rmb_preview_root = Node3D.new()
	_rmb_preview_root.name = "RmbFormationPreviewRoot"
	_rmb_preview_root.visible = false
	add_child(_rmb_preview_root)

	# 1. Sumi-e Luminous Calligraphy Brush Ribbon (ImmediateMesh)
	_rmb_ribbon_mesh = ImmediateMesh.new()
	_rmb_ribbon_mat = StandardMaterial3D.new()
	_rmb_ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rmb_ribbon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rmb_ribbon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rmb_ribbon_mat.vertex_color_use_as_albedo = true
	_rmb_ribbon_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_rmb_ribbon_mat.render_priority = 4
	_rmb_ribbon_mi = MeshInstance3D.new()
	_rmb_ribbon_mi.name = "SumieBrushRibbon"
	_rmb_ribbon_mi.mesh = _rmb_ribbon_mesh
	_rmb_ribbon_mi.material_override = _rmb_ribbon_mat
	_rmb_ribbon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rmb_preview_root.add_child(_rmb_ribbon_mi)

	# 2. Pooled Tactical Slot Discs (MultiMeshInstance3D, capacity 128, zero per-frame allocs!)
	_rmb_slot_disc_mat = StandardMaterial3D.new()
	_rmb_slot_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rmb_slot_disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rmb_slot_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rmb_slot_disc_mat.vertex_color_use_as_albedo = true
	_rmb_slot_disc_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_rmb_slot_disc_mat.render_priority = 5
	var disc_mm := MultiMesh.new()
	disc_mm.transform_format = MultiMesh.TRANSFORM_3D
	disc_mm.use_colors = true
	disc_mm.mesh = _build_tactical_slot_disc_mesh()
	disc_mm.instance_count = 128
	disc_mm.visible_instance_count = 0
	_rmb_slot_disc_mm = MultiMeshInstance3D.new()
	_rmb_slot_disc_mm.name = "FormationSlotDiscs"
	_rmb_slot_disc_mm.multimesh = disc_mm
	_rmb_slot_disc_mm.material_override = _rmb_slot_disc_mat
	_rmb_slot_disc_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rmb_preview_root.add_child(_rmb_slot_disc_mm)

	# 3. Pooled Forward Directional Arrow Chevrons (MultiMeshInstance3D, capacity 128)
	_rmb_slot_chevron_mat = StandardMaterial3D.new()
	_rmb_slot_chevron_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rmb_slot_chevron_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rmb_slot_chevron_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rmb_slot_chevron_mat.vertex_color_use_as_albedo = true
	_rmb_slot_chevron_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_rmb_slot_chevron_mat.render_priority = 6
	var chev_mm := MultiMesh.new()
	chev_mm.transform_format = MultiMesh.TRANSFORM_3D
	chev_mm.use_colors = true
	chev_mm.mesh = _build_tactical_chevron_mesh()
	chev_mm.instance_count = 128
	chev_mm.visible_instance_count = 0
	_rmb_slot_chevron_mm = MultiMeshInstance3D.new()
	_rmb_slot_chevron_mm.name = "FormationSlotChevrons"
	_rmb_slot_chevron_mm.multimesh = chev_mm
	_rmb_slot_chevron_mm.material_override = _rmb_slot_chevron_mat
	_rmb_slot_chevron_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rmb_preview_root.add_child(_rmb_slot_chevron_mm)


func update_rmb_formation_preview(stroke_pts: PackedVector3Array, slot_positions: PackedVector3Array, slot_facings: PackedFloat32Array, is_freehand: bool) -> void:
	_ensure_rmb_formation_preview()
	_rmb_preview_fade_t = 0.0
	_rmb_preview_fade_dur = 0.0
	_rmb_preview_root.visible = true
	_rmb_ribbon_mat.albedo_color.a = 1.0
	_rmb_slot_disc_mat.albedo_color.a = 1.0
	_rmb_slot_chevron_mat.albedo_color.a = 1.0

	# Rebuild luminous Sumi-e calligraphy ribbon hugging terrain at y + 0.14
	_rmb_ribbon_mesh.clear_surfaces()
	var n_pts := stroke_pts.size()
	if n_pts >= 2:
		var world_pts := PackedVector3Array()
		world_pts.resize(n_pts)
		for i in range(n_pts):
			var sp := stroke_pts[i]
			world_pts[i] = Vector3(sp.x, maxf(0.0, sample_terrain_height(sp.x, sp.z)) + 0.14, sp.z)

		var base_half_w := 0.34 if is_freehand else 0.24
		var core_ratio := 0.48
		var col_a := Color(1.0, 0.38, 0.15, 0.92) if is_freehand else Color(0.98, 0.78, 0.26, 0.84)
		var col_b := Color(1.0, 0.86, 0.32, 0.94) if is_freehand else Color(1.0, 0.92, 0.52, 0.90)

		var left_out := PackedVector3Array(); left_out.resize(n_pts)
		var left_in := PackedVector3Array(); left_in.resize(n_pts)
		var right_in := PackedVector3Array(); right_in.resize(n_pts)
		var right_out := PackedVector3Array(); right_out.resize(n_pts)
		var cols_core := PackedColorArray(); cols_core.resize(n_pts)
		var cols_edge := PackedColorArray(); cols_edge.resize(n_pts)

		for i in range(n_pts):
			var tan_v := Vector3.ZERO
			if i == 0:
				tan_v = world_pts[1] - world_pts[0]
			elif i == n_pts - 1:
				tan_v = world_pts[n_pts - 1] - world_pts[n_pts - 2]
			else:
				var t0 := world_pts[i] - world_pts[i - 1]
				var t1 := world_pts[i + 1] - world_pts[i]
				t0.y = 0.0; t1.y = 0.0
				if t0.length_squared() > 0.0001:
					t0 = t0.normalized()
				if t1.length_squared() > 0.0001:
					t1 = t1.normalized()
				tan_v = t0 + t1
				if tan_v.length_squared() < 0.0004:
					tan_v = t1 if t1.length_squared() > 0.0001 else Vector3.RIGHT
			tan_v.y = 0.0
			if tan_v.length_squared() < 0.0001:
				tan_v = Vector3.RIGHT
			else:
				tan_v = tan_v.normalized()
			var side := Vector3(-tan_v.z, 0.0, tan_v.x)
			var u := float(i) / float(maxi(1, n_pts - 1))
			var taper := 0.26 + 0.74 * pow(sin(clampf(u, 0.0, 1.0) * PI), 0.52)
			var hw := base_half_w * taper
			var cw := hw * core_ratio
			var p := world_pts[i]
			left_out[i] = p - side * hw
			left_in[i] = p - side * cw
			right_in[i] = p + side * cw
			right_out[i] = p + side * hw
			var blend_c := col_a.lerp(col_b, 0.5 + 0.5 * sin(u * PI * 2.0 - _sim_time * 3.0))
			cols_core[i] = blend_c
			cols_edge[i] = Color(blend_c.r, blend_c.g, blend_c.b, 0.0)

		_rmb_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(n_pts - 1):
			var j := i + 1
			var cc0 := cols_core[i]; var cc1 := cols_core[j]
			var ce0 := cols_edge[i]; var ce1 := cols_edge[j]
			# Left soft halo strip
			_rmb_ribbon_mesh.surface_set_color(ce0); _rmb_ribbon_mesh.surface_add_vertex(left_out[i])
			_rmb_ribbon_mesh.surface_set_color(cc0); _rmb_ribbon_mesh.surface_add_vertex(left_in[i])
			_rmb_ribbon_mesh.surface_set_color(cc1); _rmb_ribbon_mesh.surface_add_vertex(left_in[j])
			_rmb_ribbon_mesh.surface_set_color(ce0); _rmb_ribbon_mesh.surface_add_vertex(left_out[i])
			_rmb_ribbon_mesh.surface_set_color(cc1); _rmb_ribbon_mesh.surface_add_vertex(left_in[j])
			_rmb_ribbon_mesh.surface_set_color(ce1); _rmb_ribbon_mesh.surface_add_vertex(left_out[j])
			# Core luminous calligraphy ribbon
			_rmb_ribbon_mesh.surface_set_color(cc0); _rmb_ribbon_mesh.surface_add_vertex(left_in[i])
			_rmb_ribbon_mesh.surface_set_color(cc0); _rmb_ribbon_mesh.surface_add_vertex(right_in[i])
			_rmb_ribbon_mesh.surface_set_color(cc1); _rmb_ribbon_mesh.surface_add_vertex(right_in[j])
			_rmb_ribbon_mesh.surface_set_color(cc0); _rmb_ribbon_mesh.surface_add_vertex(left_in[i])
			_rmb_ribbon_mesh.surface_set_color(cc1); _rmb_ribbon_mesh.surface_add_vertex(right_in[j])
			_rmb_ribbon_mesh.surface_set_color(cc1); _rmb_ribbon_mesh.surface_add_vertex(left_in[j])
			# Right soft halo strip
			_rmb_ribbon_mesh.surface_set_color(cc0); _rmb_ribbon_mesh.surface_add_vertex(right_in[i])
			_rmb_ribbon_mesh.surface_set_color(ce0); _rmb_ribbon_mesh.surface_add_vertex(right_out[i])
			_rmb_ribbon_mesh.surface_set_color(ce1); _rmb_ribbon_mesh.surface_add_vertex(right_out[j])
			_rmb_ribbon_mesh.surface_set_color(cc0); _rmb_ribbon_mesh.surface_add_vertex(right_in[i])
			_rmb_ribbon_mesh.surface_set_color(ce1); _rmb_ribbon_mesh.surface_add_vertex(right_out[j])
			_rmb_ribbon_mesh.surface_set_color(cc1); _rmb_ribbon_mesh.surface_add_vertex(right_in[j])
		_rmb_ribbon_mesh.surface_end()

	# Update pooled MultiMesh tactical slot discs + directional chevrons
	var disc_mm := _rmb_slot_disc_mm.multimesh
	var chev_mm := _rmb_slot_chevron_mm.multimesh
	var n_slots := mini(128, slot_positions.size())
	var disc_col := Color(1.0, 0.48, 0.20, 0.94) if is_freehand else Color(1.0, 0.86, 0.34, 0.92)
	var chev_col := Color(1.0, 0.92, 0.46, 0.98) if is_freehand else Color(1.0, 0.96, 0.66, 0.98)
	for i in range(n_slots):
		var sp := slot_positions[i]
		var sy := maxf(0.0, sample_terrain_height(sp.x, sp.z)) + 0.16
		var yaw := slot_facings[i] if i < slot_facings.size() else 0.0
		var xform := Transform3D(Basis(Vector3.UP, yaw), Vector3(sp.x, sy, sp.z))
		disc_mm.set_instance_transform(i, xform)
		disc_mm.set_instance_color(i, disc_col)
		chev_mm.set_instance_transform(i, xform)
		chev_mm.set_instance_color(i, chev_col)
	disc_mm.visible_instance_count = n_slots
	chev_mm.visible_instance_count = n_slots


func fade_out_rmb_formation_preview(duration: float = 0.62) -> void:
	if _rmb_preview_root == null or not is_instance_valid(_rmb_preview_root) or not _rmb_preview_root.visible:
		return
	_rmb_preview_fade_dur = maxf(0.08, duration)
	_rmb_preview_fade_t = _rmb_preview_fade_dur


func clear_rmb_formation_preview(soft_fade: bool = false) -> void:
	if _rmb_preview_root == null or not is_instance_valid(_rmb_preview_root):
		return
	if soft_fade:
		fade_out_rmb_formation_preview(0.62)
		return
	_rmb_preview_fade_t = 0.0
	_rmb_preview_fade_dur = 0.0
	_rmb_preview_root.visible = false
	if _rmb_ribbon_mesh != null:
		_rmb_ribbon_mesh.clear_surfaces()
	if _rmb_slot_disc_mm != null and _rmb_slot_disc_mm.multimesh != null:
		_rmb_slot_disc_mm.multimesh.visible_instance_count = 0
	if _rmb_slot_chevron_mm != null and _rmb_slot_chevron_mm.multimesh != null:
		_rmb_slot_chevron_mm.multimesh.visible_instance_count = 0


func _update_rmb_formation_preview_fade(dt: float) -> void:
	if _rmb_preview_fade_t <= 0.0 or _rmb_preview_root == null or not is_instance_valid(_rmb_preview_root):
		return
	_rmb_preview_fade_t -= dt
	if _rmb_preview_fade_t <= 0.0:
		clear_rmb_formation_preview(false)
		return
	var a := clampf(_rmb_preview_fade_t / maxf(0.08, _rmb_preview_fade_dur), 0.0, 1.0)
	var ease_a := a * a
	if _rmb_ribbon_mat != null:
		_rmb_ribbon_mat.albedo_color.a = ease_a
	if _rmb_slot_disc_mat != null:
		_rmb_slot_disc_mat.albedo_color.a = ease_a * 0.85
	if _rmb_slot_chevron_mat != null:
		_rmb_slot_chevron_mat.albedo_color.a = ease_a


func notify_custom_formation_drawn(unit_count: int) -> void:
	if _sim_time - _last_custom_form_toast_t < 4.5:
		return
	_last_custom_form_toast_t = _sim_time
	_on_vfx_toast_notice("Рисунок строя запечатлён (%d) — отряд сохранит форму в марше!" % unit_count)

	# Continuously trace graceful curved Sumi-e brush strokes while --qa-brush-arm is active so any --shot-frame captures live ink!
	if not _qa_brush_arm_power.is_empty() and _qa_frame_count >= 20:
		var vp := get_viewport()
		if vp != null:
			var sz := vp.get_visible_rect().size
			var phase := float(_qa_sample_stroke_step) * 0.14
			var sx := sz.x * (0.50 + 0.24 * sin(phase))
			var sy := sz.y * (0.44 + 0.14 * sin(phase * 2.0))
			var ev := InputEventMouseMotion.new()
			ev.position = Vector2(sx, sy)
			ev.relative = Vector2(cos(phase) * 18.0, cos(phase * 2.0) * 14.0)
			if brush_overlay != null and brush_overlay.has_method("_input"):
				brush_overlay.call("_input", ev)
			else:
				vp.push_input(ev)
		_qa_sample_stroke_step += 1

	# Re-fire Sunrise burst ~22 frames before configured QA shot_frame so rings, shafts, cranes & 日輪!! are at peak glory!
	var gs_qa := get_node_or_null("/root/GameSettings")
	var target_shot_f: int = int(gs_qa.shot_frame) if gs_qa != null else 140
	var peak_burst_f := maxi(28, target_shot_f - 22)
	if not _qa_brush_cast_power.is_empty() and _qa_frame_count == peak_burst_f:
		var base := get_local_base_position()
		var cast_pos := Vector3(base.x, sample_terrain_height(base.x, base.z), base.z)
		if vfx_manager != null and _qa_brush_cast_power == "sunrise":
			vfx_manager.spawn_brush_sunrise(cast_pos)
		if brush_overlay != null and brush_overlay.has_method("trigger_cast_stamp"):
			var vp := get_viewport()
			var scr := (vp.get_visible_rect().size * 0.5) if vp != null else Vector2(960.0, 540.0)
			if vp != null and vp.get_camera_3d() != null and not vp.get_camera_3d().is_position_behind(cast_pos):
				scr = vp.get_camera_3d().unproject_position(cast_pos + Vector3(0.0, 2.2, 0.0))
			brush_overlay.call("trigger_cast_stamp", _qa_brush_cast_power, scr)
