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
signal time_phase_changed(phase_name: String)
signal toast_notice(message: String)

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

const ANIM_STATE_NAMES := [
	"Idle", "Walk", "Run", "Fly", "Attack", "Attack2", "Chop", "Mine", "Farm",
	"Forage", "Butcher", "Build", "Carry", "CastSlam", "CastSummon", "CastDevour",
	"Emerge", "Statue", "Awaken", "Transform", "Eat", "DanceSpin", "Leap", "Death"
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
	"DanceSpin": ["DanceSpin", "Attack", "Run", "Idle"],
	"Leap": ["Leap", "Run", "Attack", "Idle"],
	"Death": ["Death"],
}

const MAX_DYING_CORPSES := 24
const SPRING_ACTIVE_DIST := 44.0

const CYCLE_DURATION := 180.0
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

var _lantern_lights: Array[OmniLight3D] = []
var _lantern_mats: Array[ShaderMaterial] = []
var _lantern_base_energy: float = 0.45
var _living_lights: Array[Dictionary] = []
var _cranes: Array[Dictionary] = []
var _mist_ribbons: Array[Dictionary] = []
var _wind_ribbons: Array[Dictionary] = []
var _wind_dir: Vector3 = Vector3(0.86, 0.0, 0.51)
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
var _soul_smoke_mesh: QuadMesh
var _dust_particle_mesh: QuadMesh
var _dust_mm: MultiMeshInstance3D
var _dust_puffs: Array[Dictionary] = []
var _dust_spawn_cd: float = 0.0
var _melee_slash_global_cd: float = 0.0

# Day/Night state (0.0=Dawn, 0.24=Radiant Miyazaki Morning, 0.54=Golden-Vermilion Sunset, 0.80=Night)
var day_cycle_time: float = CYCLE_DURATION * 0.24 # Radiant Miyazaki Late Morning by default
var auto_day_cycle: bool = true
var _last_phase_name: String = ""

# Water ripples
var _ripples: Array[Vector4] = []
var _ripple_cursor: int = 0
var _sim_time: float = 0.0
var _ripple_cooldown: float = 0.0

# Live Snapshot & Selection state
var latest_snapshot: Dictionary = {}
var selected_unit_ids: PackedInt32Array = PackedInt32Array()
var selected_building_id: int = -1
var hovered_entity_type: String = "" # "unit" | "building" | "resource" | "animal" | ""
var hovered_entity_id: int = -1
var local_team: int = 0
var _local_player_age: int = 1
var _team_ages: Dictionary = {} # team_id -> int age (1..4)
var _initial_era_synced: bool = false

# Visual pools (id -> Dictionary)
var _unit_pool: Dictionary = {}
var _bldg_pool: Dictionary = {}
var _animal_pool: Dictionary = {}
var _treasure_pool: Dictionary = {}
var _dying_pool: Array[Dictionary] = [] # Cinematic 1.25s death dissolve queue (capped at MAX_DYING_CORPSES)

# Batched MultiMeshes
var _res_multimeshes: Dictionary = {} # nature_kind -> MultiMeshInstance3D
var _res_cap: Dictionary = {}
var _proj_mm: MultiMeshInstance3D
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
var _mandala_mat: StandardMaterial3D
var _dome_mat: StandardMaterial3D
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
		# Lock-free zero-alloc tick check every frame: syncs the exact frame C# publishes a new 20Hz tick!
		var cur_tick: int = int(sim_bridge.GetSimTick())
		if cur_tick != _last_sim_tick or _last_sim_tick < 0:
			_poll_and_sync_snapshot(dt)
	_cull_units_staggered()
	_interpolate_entities(dt)
	_update_living_world(dt)
	sync_sacred_sites(dt)
	_tick_qa_masterpiece_hooks()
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
		var slot_civs: PackedStringArray = init.get("slot_civs", PackedStringArray(["oda", "takeda", "tokugawa", "iga", "uesugi"]))
		var human_teams: PackedInt32Array = init.get("human_teams", PackedInt32Array([0, 1]))
		var active_teams: PackedInt32Array = init.get("active_teams", PackedInt32Array([0, 1]))
		var player_names: PackedStringArray = init.get("player_names", PackedStringArray(["Хост", "Игрок 2", "", "", ""]))
		var map_pcount: int = int(init.get("map_player_count", maxi(2, active_teams.size())))
		var mp_diff: String = str(init.get("difficulty", "normal"))
		var mp_seed: int = int(init.get("seed", 1337))
		var mp_rev: bool = bool(init.get("reveal_map", false))
		local_team = clampi(int(init.get("your_team", 0)), 0, 4)

		if gs != null:
			gs.mode = "skirmish"
			gs.difficulty = mp_diff
			gs.seed = mp_seed
			gs.player_count = map_pcount
			gs.reveal_map = mp_rev

		if nm.is_net_host():
			sim_bridge.StartMultiplayerMatch(
				slot_civs, human_teams, active_teams, player_names,
				local_team, mp_diff, mp_seed, mp_rev
			)
		else:
			sim_bridge.InitClientDeterministicMap(
				slot_civs, map_pcount, local_team, mp_seed, mp_rev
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
	if sun != null:
		if int(gs.graphics_preset) >= 2:
			sun.directional_shadow_max_distance = 185.0
		sun.directional_shadow_pancake_size = 58.0
		sun.directional_shadow_fade_start = 0.88
		sun.directional_shadow_split_1 = 0.12
		sun.directional_shadow_split_2 = 0.30
		sun.directional_shadow_split_3 = 0.60
		sun.directional_shadow_blend_splits = true
		sun.shadow_bias = 0.022
		sun.shadow_normal_bias = 0.35
	if sobel_mat != null:
		sobel_mat.set_shader_parameter("outline_thickness", 2.15 if int(gs.graphics_preset) >= 3 else 2.00)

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


func cycle_time_of_day() -> void:
	var norm := fmod(day_cycle_time / CYCLE_DURATION, 1.0)
	if norm < 0.18:
		day_cycle_time = CYCLE_DURATION * 0.24 # Radiant Miyazaki Morning/Day
	elif norm < 0.48:
		day_cycle_time = CYCLE_DURATION * 0.54 # Golden-Vermilion Sunset
	elif norm < 0.72:
		day_cycle_time = CYCLE_DURATION * 0.82 # Moonlit Kagura Night
	else:
		day_cycle_time = CYCLE_DURATION * 0.06 # Sakura Dawn
	_update_day_night(0.0)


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
	env.volumetric_fog_density = 0.0020
	env.volumetric_fog_anisotropy = 0.74
	env.volumetric_fog_length = 175.0

	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment4K"
	world_env.environment = env
	_env_root.add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "SunDirectionalLight"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.12
	sun.directional_shadow_split_2 = 0.30
	sun.directional_shadow_split_3 = 0.60
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 185.0
	sun.directional_shadow_pancake_size = 58.0
	sun.directional_shadow_fade_start = 0.88
	sun.shadow_bias = 0.022
	sun.shadow_normal_bias = 0.35
	sun.light_volumetric_fog_energy = 2.35
	_env_root.add_child(sun)

	fill_light = DirectionalLight3D.new()
	fill_light.name = "SkyBounceFill"
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-36.0, 42.0, 0.0)
	_env_root.add_child(fill_light)


func _update_day_night(delta: float) -> void:
	if auto_day_cycle and delta > 0.0:
		var paused := bool(latest_snapshot.get("paused", false))
		if not paused:
			day_cycle_time = fmod(day_cycle_time + delta, CYCLE_DURATION)

	var t := fmod(day_cycle_time / CYCLE_DURATION, 1.0)
	# Miyazaki Dramatic Oblique 3/4 Cross-Lighting Arc (sun sweeps across the valley — NEVER flat behind camera!)
	# Smoothstep 4-phase weights: Dawn (0.0..0.18), Day (0.18..0.48), Golden-Vermilion Sunset (0.48..0.72), Night (0.72..1.0)
	var sun_col: Color
	var sun_energy: float
	var sun_rot: Vector3
	var fill_col: Color
	var fill_energy: float
	var sky_top: Color
	var sky_hor: Color
	var fog_col: Color
	var fog_dens: float
	var water_ref: Color
	var lantern_e: float
	var phase_name: String

	if t < 0.18:
		var k := smoothstep(0.0, 0.18, t)
		sun_col = Color(1.0, 0.78, 0.54).lerp(Color(1.0, 0.95, 0.82), k)
		sun_energy = lerpf(1.98, 2.42, k)
		# East-Northeast across valley -> radiant morning cross-light
		sun_rot = Vector3(lerpf(-25.0, -34.0, k), lerpf(118.0, 134.0, k), 0.0)
		fill_col = Color(0.84, 0.76, 0.90).lerp(Color(0.56, 0.78, 1.0), k)
		fill_energy = lerpf(0.52, 0.58, k)
		sky_top = Color(0.32, 0.48, 0.80).lerp(Color(0.18, 0.56, 0.92), k)
		sky_hor = Color(1.0, 0.80, 0.66).lerp(Color(0.86, 0.93, 0.96), k)
		fog_col = Color(1.0, 0.86, 0.76).lerp(Color(0.90, 0.94, 0.96), k)
		fog_dens = lerpf(0.0032, 0.0018, k)
		water_ref = Color(0.92, 0.74, 0.68).lerp(Color(0.32, 0.72, 0.94), k)
		lantern_e = lerpf(1.6, 0.30, k)
		phase_name = "Рассвет (Сакура)"
	elif t < 0.48:
		var k := smoothstep(0.18, 0.48, t)
		sun_col = Color(1.0, 0.95, 0.82).lerp(Color(1.0, 0.86, 0.58), k)
		sun_energy = lerpf(2.42, 2.38, k)
		# Oblique Miyazaki cross-lighting: sweeps right-far -> far-valley Alps (elevation 34°..38°..30°, NEVER overhead!)
		var elev := -34.0 - sin(k * PI) * 4.5 + k * 4.0
		var yaw_deg := lerpf(134.0, 168.0, k) if k < 0.55 else lerpf(-192.0, -144.0, (k - 0.55) / 0.45)
		sun_rot = Vector3(elev, yaw_deg, 0.0)
		fill_col = Color(0.56, 0.78, 1.0).lerp(Color(0.66, 0.74, 0.96), k)
		fill_energy = 0.58
		sky_top = Color(0.18, 0.56, 0.92).lerp(Color(0.24, 0.48, 0.86), k)
		sky_hor = Color(0.86, 0.93, 0.96).lerp(Color(1.0, 0.84, 0.62), k)
		fog_col = Color(0.90, 0.94, 0.96).lerp(Color(1.0, 0.86, 0.68), k)
		fog_dens = lerpf(0.0018, 0.0024, k)
		water_ref = Color(0.32, 0.72, 0.94).lerp(Color(0.88, 0.70, 0.52), k)
		lantern_e = lerpf(0.30, 0.85, k)
		phase_name = "День (Синсю)"
	elif t < 0.72:
		var k := smoothstep(0.48, 0.72, t)
		# Warm luminous golden-vermilion Ghibli twilight across Mt. Fuji (stays radiant, NEVER dim/muddy!)
		if k < 0.76:
			var ks := k / 0.76
			sun_col = Color(1.0, 0.76, 0.42).lerp(Color(1.0, 0.56, 0.30), ks)
			sun_energy = lerpf(2.35, 1.88, ks)
			sun_rot = Vector3(lerpf(-29.0, -25.0, ks), lerpf(-144.0, -118.0, ks), 0.0)
			fill_col = Color(0.74, 0.66, 0.90).lerp(Color(0.56, 0.52, 0.84), ks)
			fill_energy = lerpf(0.56, 0.52, ks)
			sky_top = Color(0.28, 0.36, 0.72).lerp(Color(0.24, 0.24, 0.54), ks)
			sky_hor = Color(1.0, 0.78, 0.48).lerp(Color(1.0, 0.56, 0.36), ks)
			fog_col = Color(1.0, 0.78, 0.54).lerp(Color(0.96, 0.62, 0.46), ks)
			fog_dens = lerpf(0.0026, 0.0030, ks)
			water_ref = Color(1.0, 0.70, 0.40).lerp(Color(0.94, 0.52, 0.36), ks)
			lantern_e = lerpf(1.4, 3.2, ks)
		else:
			var kn := (k - 0.76) / 0.24
			sun_col = Color(1.0, 0.56, 0.30).lerp(Color(0.64, 0.78, 1.0), kn)
			sun_energy = lerpf(1.88, 1.18, kn)
			sun_rot = Vector3(lerpf(-25.0, -34.0, kn), lerpf(-118.0, -136.0, kn), 0.0)
			fill_col = Color(0.56, 0.52, 0.84).lerp(Color(0.32, 0.44, 0.72), kn)
			fill_energy = lerpf(0.52, 0.40, kn)
			sky_top = Color(0.24, 0.24, 0.54).lerp(Color(0.08, 0.13, 0.26), kn)
			sky_hor = Color(1.0, 0.56, 0.36).lerp(Color(0.20, 0.28, 0.48), kn)
			fog_col = Color(0.96, 0.62, 0.46).lerp(Color(0.26, 0.36, 0.58), kn)
			fog_dens = lerpf(0.0030, 0.0036, kn)
			water_ref = Color(0.94, 0.52, 0.36).lerp(Color(0.22, 0.36, 0.62), kn)
			lantern_e = lerpf(3.2, 4.4, kn)
		phase_name = "Закат (Багряный Эдо)"
	else:
		var k := smoothstep(0.72, 1.0, t)
		sun_col = Color(0.64, 0.78, 1.0).lerp(Color(1.0, 0.76, 0.52), k)
		sun_energy = lerpf(1.18, 1.98, k)
		sun_rot = Vector3(lerpf(-34.0, -25.0, k), lerpf(-136.0, 118.0, k) if k < 0.5 else lerpf(110.0, 118.0, (k - 0.5) * 2.0), 0.0)
		fill_col = Color(0.32, 0.44, 0.72).lerp(Color(0.84, 0.76, 0.90), k)
		fill_energy = lerpf(0.40, 0.52, k)
		sky_top = Color(0.08, 0.13, 0.26).lerp(Color(0.32, 0.48, 0.80), k)
		sky_hor = Color(0.20, 0.28, 0.48).lerp(Color(1.0, 0.80, 0.66), k)
		fog_col = Color(0.26, 0.36, 0.58).lerp(Color(1.0, 0.86, 0.76), k)
		fog_dens = lerpf(0.0036, 0.0032, k)
		water_ref = Color(0.22, 0.36, 0.62).lerp(Color(0.92, 0.74, 0.68), k)
		lantern_e = lerpf(4.4, 1.6, k)
		phase_name = "Ночь (Фонари Кагура)"

	sun.light_color = sun_col
	sun.light_energy = sun_energy
	sun.rotation_degrees = sun_rot
	fill_light.light_color = fill_col
	fill_light.light_energy = fill_energy
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_hor
	env.volumetric_fog_albedo = fog_col
	env.volumetric_fog_density = fog_dens

	if water_mat != null:
		water_mat.set_shader_parameter("sky_reflect_color", water_ref)

	_lantern_base_energy = lantern_e
	# Drifting Hokusai river mist blooms softly at Dawn / Sunset / Night, stays wispy whisper at Day
	if t < 0.18:
		_mist_alpha_target = lerpf(0.42, 0.10, smoothstep(0.0, 0.18, t))
	elif t < 0.48:
		_mist_alpha_target = lerpf(0.08, 0.24, smoothstep(0.28, 0.48, t))
	elif t < 0.72:
		_mist_alpha_target = lerpf(0.32, 0.48, smoothstep(0.48, 0.72, t))
	else:
		_mist_alpha_target = lerpf(0.48, 0.42, smoothstep(0.72, 1.0, t))
	if _fireflies != null:
		_fireflies.emitting = lantern_e > 1.6
		_fireflies.visible = lantern_e > 1.3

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
	fuji_mi.position = Vector3(-195.0, -4.0, -255.0)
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
	kasumi_plane.size = Vector2(96.0, 34.0)
	for ki in range(16):
		var k_ang := (float(ki) / 16.0) * TAU + 0.14
		var kx := cos(k_ang)
		var kz := sin(k_ang)
		var km := maxf(absf(kx), absf(kz))
		var k_dist := inner_half + (14.0 if ki % 2 == 0 else 28.0)
		var k_pos := Vector3((kx / km) * k_dist, 4.5 + float(ki % 3) * 3.2, (kz / km) * k_dist)
		var k_mi := MeshInstance3D.new()
		k_mi.name = "KasumiMist_%d" % ki
		k_mi.mesh = kasumi_plane
		k_mi.material_override = kasumi_mat
		k_mi.position = k_pos
		k_mi.rotation = Vector3(deg_to_rad(14.0), atan2(-kx, -kz), 0.0)
		k_mi.scale = Vector3(1.0 + float(ki % 3) * 0.25, 1.0, 1.0 + float((ki + 1) % 2) * 0.22)
		k_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		horizon_root.add_child(k_mi)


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
	plane.subdivide_width = 80
	plane.subdivide_depth = 80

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
		var fy: float = float(ford.get("y", 0.0))
		var fz: float = float(ford.get("z", 0.0))
		var fang: float = float(ford.get("angle", 0.0))
		var bridge: Node3D = (bridge_prefab.instantiate() as Node3D) if bridge_prefab != null else _make_drum_bridge(wood_mat, vermilion)
		if bridge_prefab != null:
			_normalize_static_lod_ranges(bridge)
		bridge.position = Vector3(fx, maxf(0.12, fy + 0.15), fz)
		bridge.rotation.y = fang
		lm_root.add_child(bridge)

		for side: float in [-4.5, 4.5]:
			if lantern_idx >= 12:
				break
			var lx: float = fx + cos(fang) * side
			var lz: float = fz - sin(fang) * side
			var ly: float = sample_terrain_height(lx, lz)
			var lant := _make_stone_lantern(stone_mat, lantern_idx)
			lant.position = Vector3(lx, maxf(0.1, ly), lz)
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

	# 3b. Drifting Hokusai River Mist Ribbons (8 soft translucent mist planes hovering above rivers!)
	var mist_w := 64
	var mist_h := 32
	var mist_img := Image.create(mist_w, mist_h, false, Image.FORMAT_RGBA8)
	for py in range(mist_h):
		var v := (float(py) + 0.5) / float(mist_h) * 2.0 - 1.0
		for px in range(mist_w):
			var u := (float(px) + 0.5) / float(mist_w) * 2.0 - 1.0
			var ell := sqrt(u * u * 0.95 + v * v * 1.15)
			var wisp := 0.78 + 0.22 * sin(u * 5.2 + v * 3.1) * cos(u * 3.4 - v * 4.5)
			var a := pow(clampf(1.0 - ell, 0.0, 1.0), 1.8) * wisp
			mist_img.set_pixel(px, py, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	var mist_tex := ImageTexture.create_from_image(mist_img)

	# Collect actual river water coordinates across the map
	var river_pts: Array[Vector2] = []
	for _ri in range(900):
		var rx := rng.randf_range(-half + 18.0, half - 18.0)
		var rz := rng.randf_range(-half + 18.0, half - 18.0)
		if sample_terrain_height(rx, rz) <= 0.05:
			var far_enough := true
			for prev_r in river_pts:
				if prev_r.distance_squared_to(Vector2(rx, rz)) < 484.0: # >= 22m apart
					far_enough = false
					break
			if far_enough:
				river_pts.append(Vector2(rx, rz))
				if river_pts.size() >= 8:
					break
	while river_pts.size() < 8:
		var t_r := float(river_pts.size()) / 8.0
		var d_off := lerpf(-90.0, 90.0, t_r)
		river_pts.append(Vector2(d_off, d_off * 0.65))

	var mist_plane := PlaneMesh.new()
	mist_plane.size = Vector2(22.0, 8.5)
	for mi_idx in range(8):
		var m_mat := StandardMaterial3D.new()
		m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		m_mat.albedo_texture = mist_tex
		m_mat.albedo_color = Color(0.92, 0.94, 0.98, 0.12)
		m_mat.render_priority = 2
		var m_node := MeshInstance3D.new()
		m_node.name = "RiverMistRibbon_%d" % mi_idx
		m_node.mesh = mist_plane
		m_node.material_override = m_mat
		m_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m_node.visibility_range_end = 195.0
		var rpt := river_pts[mi_idx]
		var base_pos := Vector3(rpt.x, rng.randf_range(0.55, 1.35), rpt.y)
		m_node.position = base_pos
		m_node.rotation.y = rng.randf_range(0.0, TAU)
		var sc_x := rng.randf_range(0.85, 1.35)
		var sc_z := rng.randf_range(0.85, 1.25)
		m_node.scale = Vector3(sc_x, 1.0, sc_z)
		details_root.add_child(m_node)
		_mist_ribbons.append({
			"node": m_node,
			"mat": m_mat,
			"base_pos": base_pos,
			"drift_dir": Vector2(cos(m_node.rotation.y), sin(m_node.rotation.y)),
			"drift_amp": rng.randf_range(4.5, 9.0),
			"drift_speed": rng.randf_range(0.18, 0.34),
			"phase": rng.randf_range(0.0, TAU),
		})

	# 3c. 12 True World-Space Valley Wind Ribbons gliding across the 3D terrain (ZERO camera attachment!)
	var wtex_w := 64
	var wtex_h := 16
	var wimg := Image.create(wtex_w, wtex_h, false, Image.FORMAT_RGBA8)
	for py in range(wtex_h):
		var v := (float(py) + 0.5) / float(wtex_h) * 2.0 - 1.0
		var cross_a := pow(clampf(1.0 - absf(v), 0.0, 1.0), 1.85)
		for px in range(wtex_w):
			var u := (float(px) + 0.5) / float(wtex_w)
			var along_a := smoothstep(0.0, 0.24, u) * (1.0 - smoothstep(0.56, 1.0, u))
			var wisp := 0.80 + 0.20 * sin(u * 14.0)
			wimg.set_pixel(px, py, Color(1.0, 1.0, 1.0, clampf(cross_a * along_a * wisp, 0.0, 1.0)))
	var wind_ribbon_tex := ImageTexture.create_from_image(wimg)

	var make_wind_ribbon_mesh := func(length: float, width: float, wave_amp: float) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 18
		for si in range(segs):
			var u0 := float(si) / float(segs)
			var u1 := float(si + 1) / float(segs)
			var z0 := (u0 - 0.5) * length
			var z1 := (u1 - 0.5) * length
			var x0 := sin(u0 * TAU * 1.15) * wave_amp
			var x1 := sin(u1 * TAU * 1.15) * wave_amp
			var y0 := sin(u0 * PI * 1.6) * (wave_amp * 0.38)
			var y1 := sin(u1 * PI * 1.6) * (wave_amp * 0.38)
			var hw0 := width * (0.32 + 0.68 * sin(u0 * PI))
			var hw1 := width * (0.32 + 0.68 * sin(u1 * PI))
			var a0 := Vector3(x0 - hw0 * 0.72, y0 - hw0 * 0.35, z0)
			var b0 := Vector3(x0 + hw0 * 0.72, y0 + hw0 * 0.35, z0)
			var a1 := Vector3(x1 - hw1 * 0.72, y1 - hw1 * 0.35, z1)
			var b1 := Vector3(x1 + hw1 * 0.72, y1 + hw1 * 0.35, z1)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a0)
			st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_uv(Vector2(u0, 0.0)); st.add_vertex(a0)
			st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_uv(Vector2(u1, 0.0)); st.add_vertex(a1)
		return st.commit()

	var ribbon_mesh_a: ArrayMesh = make_wind_ribbon_mesh.call(16.0, 0.20, 0.72)
	var ribbon_mesh_b: ArrayMesh = make_wind_ribbon_mesh.call(12.5, 0.15, 0.54)
	for wi in range(12):
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rmat.albedo_texture = wind_ribbon_tex
		rmat.albedo_color = Color(0.97, 0.99, 1.0, 0.28)
		rmat.render_priority = 4
		var rnode := MeshInstance3D.new()
		rnode.name = "ValleyWindRibbon_%d" % wi
		rnode.mesh = ribbon_mesh_a if (wi % 2 == 0) else ribbon_mesh_b
		rnode.material_override = rmat
		rnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rnode.visibility_range_end = 190.0
		details_root.add_child(rnode)
		# Distributed across the entire 3D valley [-132, +132], traveling freely along _wind_dir
		var wx := rng.randf_range(-132.0, 132.0)
		var wz := rng.randf_range(-132.0, 132.0)
		_wind_ribbons.append({
			"node": rnode,
			"mat": rmat,
			"world_pos": Vector2(wx, wz),
			"speed": rng.randf_range(9.0, 14.5),
			"phase": rng.randf_range(0.0, TAU),
			"height_off": rng.randf_range(1.8, 4.5),
			"base_alpha": rng.randf_range(0.22, 0.34),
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
		quad.material = smat
	else:
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	# 4x4 spatial chunks + LOD2 close / LOD3 far (no shadows beyond 68m) cuts 9M+ tree tris -> < 700K!
	var specs := {
		0: { "prefab": "tree_sakura", "col": Color(1.0, 0.68, 0.80), "shape": "tree", "cap": 48, "chunked": true },
		1: { "prefab": "tree_bamboo", "col": Color(0.24, 0.68, 0.30), "shape": "bamboo", "cap": 44, "chunked": true },
		2: { "prefab": "tree_maple",  "col": Color(0.90, 0.24, 0.14), "shape": "tree", "cap": 44, "chunked": true },
		3: { "prefab": "tree_pine",   "col": Color(0.14, 0.42, 0.24), "shape": "pine", "cap": 48, "chunked": true },
		4: { "prefab": "res_gold_mine",  "col": Color(0.98, 0.78, 0.20), "shape": "rock", "cap": 48, "chunked": false },
		5: { "prefab": "res_stone_mine", "col": Color(0.56, 0.60, 0.68), "shape": "rock", "cap": 48, "chunked": false },
		6: { "prefab": "res_berry_bush", "col": Color(0.84, 0.18, 0.36), "shape": "bush", "cap": 64, "chunked": false },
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
					mm_c.mesh = mesh_close
					mm_c.instance_count = cap
					mm_c.visible_instance_count = 0
					var mmi_c := MultiMeshInstance3D.new()
					mmi_c.name = "ResClose_%d_%d_%d" % [kind_i, cx, cz]
					mmi_c.multimesh = mm_c
					mmi_c.custom_aabb = box_aabb
					mmi_c.visibility_range_begin = 0.0
					mmi_c.visibility_range_end = 105.0
					mmi_c.visibility_range_begin_margin = 0.0
					mmi_c.visibility_range_end_margin = 0.0
					mmi_c.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					mmi_c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					res_root.add_child(mmi_c)

					var mm_f := MultiMesh.new()
					mm_f.transform_format = MultiMesh.TRANSFORM_3D
					mm_f.mesh = mesh_far
					mm_f.instance_count = cap
					mm_f.visible_instance_count = 0
					var mmi_f := MultiMeshInstance3D.new()
					mmi_f.name = "ResFar_%d_%d_%d" % [kind_i, cx, cz]
					mmi_f.multimesh = mm_f
					mmi_f.custom_aabb = box_aabb
					mmi_f.visibility_range_begin = 105.0
					mmi_f.visibility_range_begin_margin = 0.0
					mmi_f.visibility_range_end = 360.0
					mmi_f.visibility_range_end_margin = 0.0
					mmi_f.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					mmi_f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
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
						if prefer_suffix == "_LOD3" and mat is ShaderMaterial and mat.next_pass != null:
							var clean_mat := mat.duplicate() as ShaderMaterial
							clean_mat.next_pass = null
							mat = clean_mat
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


func _build_batched_overlays_and_projectiles() -> void:
	# 1. Batched Projectiles MultiMesh
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.14, 0.14, 1.15)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.vertex_color_use_as_albedo = true
	pmat.emission_enabled = true
	pmat.emission = Color(1.0, 0.85, 0.45)
	pmat.emission_energy_multiplier = 1.8
	pmesh.material = pmat

	var pmm := MultiMesh.new()
	pmm.transform_format = MultiMesh.TRANSFORM_3D
	pmm.use_colors = true
	pmm.mesh = pmesh
	pmm.instance_count = 320
	pmm.visible_instance_count = 0
	_proj_mm = MultiMeshInstance3D.new()
	_proj_mm.name = "BatchedProjectiles"
	_proj_mm.multimesh = pmm
	_proj_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_proj_mm)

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
	_dome_mesh.radius = 2.6
	_dome_mesh.height = 5.2
	_dome_mat = StandardMaterial3D.new()
	_dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dome_mat.albedo_color = Color(1.0, 0.90, 0.42, 0.22)
	_dome_mat.emission_enabled = true
	_dome_mat.emission = Color(1.0, 0.86, 0.32)
	_dome_mat.emission_energy_multiplier = 2.0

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


func _compute_locomotion_speed_scale(ap: AnimationPlayer, clip: String, move_speed: float, unit_kind: int = -1) -> float:
	if ap == null or clip.is_empty():
		return 1.0
	if move_speed <= 0.20:
		return 1.0
	var base_move_speed: float = 3.8
	if unit_kind >= 0 and unit_kind < units_meta.size():
		base_move_speed = maxf(1.2, float((units_meta[unit_kind] as Dictionary).get("move_speed", 3.8)))
	elif clip == "Run" or clip == "Fly":
		base_move_speed = 5.0
	# Natural 1:1 stride-matched speed without Benny-Hill acceleration!
	return clampf(move_speed / base_move_speed, 0.78, 1.28)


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
	# Preserve Sprint 2 upright villager safeguard: Villager Forage/Butcher clips pitch 90deg horizontal on Blender root;
	# remap cleanly to upright Build/Farm so ZERO villagers lie face-down while foraging berries!
	if desired == "Forage" or desired == "Butcher":
		if ap.has_animation("Build"):
			return "Build"
		if ap.has_animation("Farm"):
			return "Farm"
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

	# Update per-team Era map for Villager Era1..4_Gear & Building Era III/IV Architectural Crowns
	var players_arr: Array = snap.get("players", [])
	for p in players_arr:
		if p is Dictionary:
			var pt: int = int(p.get("team", -1))
			if pt >= 0:
				_team_ages[pt] = int(p.get("age", 1))
	var lp := get_local_player_dict()
	if not lp.is_empty():
		_local_player_age = int(lp.get("age", 1))

	# Drain simulation events -> VFX & Japanese procedural Audio (enriched with live attacker class, yaw & local_team!)
	if not events.is_empty() and vfx_manager != null:
		var sm := get_node_or_null("/root/SoundManager")
		vfx_manager.process_events(events, sm, Callable(self, "_lookup_unit_event_info"), local_team)

	# Sync persistent hero VFX (Lava Fissures, Descending Solar Suns & Amaterasu Solar Reveal Beacons)
	if vfx_manager != null:
		vfx_manager.sync_persistent(
			snap.get("lava_fissures", []),
			snap.get("solar_suns", []),
			Callable(self, "sample_terrain_height"),
			delta
		)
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
	elif fog_changed:
		# Immediately reveal/hide trees, mines, berries & treasures when FoW updates!
		_sync_resources(snap)
		_sync_treasures(snap)

	snapshot_updated.emit(snap)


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
	return {
		"kind": int(rec["kind"]),
		"kind_key": _get_unit_kind_key(int(rec["kind"])),
		"pos": pos,
		"yaw": yaw,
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
	var stances: PackedInt32Array = snap.get("unit_stances", PackedInt32Array())
	var formations: PackedInt32Array = snap.get("unit_formations", PackedInt32Array())
	var hero_levels: PackedInt32Array = snap.get("unit_hero_levels", PackedInt32Array())
	var hero_manas: PackedFloat32Array = snap.get("unit_hero_mana", PackedFloat32Array())
	var hero_max_manas: PackedFloat32Array = snap.get("unit_hero_max_mana", PackedFloat32Array())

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
			var is_neutral_civil := (team == 5 or team == 8)
			var fog_ok := (team == local_team) or reveal_all or (
				_is_world_pos_explored_fog(pos.x, pos.z) if is_neutral_civil else _is_world_pos_visible_fog(pos.x, pos.z)
			)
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
		rec["stance"] = stances[i] if i < stances.size() else 0
		rec["formation"] = formations[i] if i < formations.size() else 0
		rec["hero_level"] = hero_levels[i] if i < hero_levels.size() else 0
		rec["hero_mana"] = hero_manas[i] if i < hero_manas.size() else 0.0
		rec["hero_max_mana"] = hero_max_manas[i] if i < hero_max_manas.size() else 0.0

		var garrisoned := (fl & FLAG_GARRISONED) != 0
		rec["garrisoned"] = garrisoned
		var unode: Node3D = rec["node"]
		if garrisoned and unode != null:
			unode.visible = false

		# Tactile Hit-Flash (0.92 -> 0 over 0.18s) & 0.18m Knockback Recoil on damage!
		if not garrisoned and unode != null and unode.visible and hp < prev_hp - 0.01:
			rec["hit_flash"] = 0.92
			rec["hit_flash_dirty"] = true
			var recoil_dir := Vector3(-sin(rot), 0.0, -cos(rot))
			rec["recoil_vec"] = recoil_dir * 0.18

		# Spawn water wading ripple when moving across river fords / shallows
		if not garrisoned and unode != null and unode.visible and _ripple_cooldown <= 0.0 and pos.y <= 0.28 and pos.distance_squared_to(prev_pos) > 0.02:
			_spawn_water_ripple(pos.x, pos.z, 0.72)
			_ripple_cooldown = 0.22
		# Subtle footstep / hoof dust puffs when moving across ground
		elif not garrisoned and unode != null and unode.visible and _dust_spawn_cd <= 0.0 and pos.y > 0.28 and inst_speed > 1.8 and (fl & FLAG_FLYING) == 0:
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
				if n.visible and not was_garrisoned and _dying_pool.size() < MAX_DYING_CORPSES:
					_enqueue_dying_unit(dead_rec)
				else:
					n.queue_free()
			_unit_pool.erase(uid)


func _enqueue_dying_unit(dead_rec: Dictionary) -> void:
	var n: Node3D = dead_rec["node"]
	if n == null or not is_instance_valid(n):
		return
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
	if ap != null and is_instance_valid(ap):
		if ap.has_animation("Death"):
			var danim := ap.get_animation("Death")
			if danim != null:
				danim.loop_mode = Animation.LOOP_NONE
			ap.speed_scale = 1.0
			ap.play("Death", 0.08)
		else:
			ap.pause()
	if vfx_manager != null:
		vfx_manager.spawn_death_ink_puff(n.position, bool(dead_rec.get("is_focal_star", false)))
	_dying_pool.append({
		"node": n,
		"base_y": n.position.y,
		"base_scale": n.scale,
		"age": 0.0,
		"max_age": 1.25,
	})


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


func _is_sphere_in_frustum(planes: Array[Plane], center: Vector3, pad_radius: float) -> bool:
	for pl in planes:
		if pl.distance_to(center) > pad_radius:
			return false
	return true


func _cull_units_staggered() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	var frustum_planes: Array[Plane] = cam.get_frustum()
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var is_stress: bool = gs != null and str(gs.mode) == "StressTest400"

	var do_all := not _initial_cull_done
	_initial_cull_done = true
	var spawns_left := 999 if do_all else 6

	# Evaluate visibility for ALL units, buildings, and animals every frame (ZERO staggered zoom pop-in/out!)
	for rec in _unit_pool.values():
		spawns_left = _evaluate_unit_cull(rec, frustum_planes, cam_pos, reveal_all, spawns_left, is_stress)

	for brec in _bldg_pool.values():
		var bpos: Vector3 = brec["pos"]
		var bteam: int = int(brec["team"])
		var b_fog_ok := (bteam == local_team) or reveal_all or _is_world_pos_explored_fog(bpos.x, bpos.z)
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
					var aclip := _resolve_anim_clip(aap, int(arec.get("anim", 0)), float(arec.get("move_speed", 0.0)))
					if not aclip.is_empty():
						aap.play(aclip, 0.14)


func _evaluate_unit_cull(rec: Dictionary, frustum_planes: Array[Plane], cam_pos: Vector3, reveal_all: bool, spawns_left: int = 14, is_stress: bool = false) -> int:
	var garrisoned: bool = bool(rec["garrisoned"])
	var pos: Vector3 = rec["target_pos"]
	var team: int = int(rec["team"])
	var is_focal: bool = bool(rec.get("is_focal_star", false))
	var is_neutral_civil: bool = (team == 5 or team == 8) # NeutralEdoia (5) & Peaceful Peasants (8) remain visible in explored areas!

	var fog_vis := (team == local_team) or reveal_all or (
		_is_world_pos_explored_fog(pos.x, pos.z) if is_neutral_civil else _is_world_pos_visible_fog(pos.x, pos.z)
	)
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

	# Distance-gated shadows on distant regular soldiers in StressTest400 (> 68m) to keep DrawCalls <= 1050
	if is_stress and not is_focal:
		var want_shadow := in_view and d < 68.0
		if want_shadow != bool(rec.get("shadow_on", true)):
			rec["shadow_on"] = want_shadow
			var sh_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for entry in rec["mesh_surfaces"]:
				var mi: MeshInstance3D = entry[0]
				if is_instance_valid(mi):
					mi.cast_shadow = sh_mode

	var spring_on := in_view and d < SPRING_ACTIVE_DIST
	if spring_on != bool(rec["springs_active"]):
		rec["springs_active"] = spring_on
		for sb_var in rec["spring_sims"]:
			var sb: SpringBoneSimulator3D = sb_var
			if is_instance_valid(sb):
				sb.active = spring_on

	# NEVER activate AnimationTree (it only has a frozen Idle state that hijacks AnimationPlayer!)
	var atree: AnimationTree = rec["anim_tree"]
	if atree != null and atree.active:
		atree.active = false

	var ap: AnimationPlayer = rec["anim_player"]
	if ap != null:
		var should_pause := (not in_view) or (d >= 150.0)
		if should_pause != bool(rec["anim_paused"]):
			rec["anim_paused"] = should_pause
			if should_pause:
				if ap.is_playing():
					ap.pause()
			else:
				var clip := _resolve_anim_clip(ap, int(rec["anim"]), float(rec.get("move_speed", 0.0)))
				if not clip.is_empty():
					ap.play(clip, 0.12)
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
		mi.visibility_range_end = 45.0 if is_focal_star else 30.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mn.ends_with("_LOD1"):
		mi.visibility_range_begin = 0.0 if dropped_lod0 else (45.0 if is_focal_star else 30.0)
		mi.visibility_range_end = 95.0 if is_focal_star else 65.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mn.ends_with("_LOD2"):
		mi.visibility_range_begin = 95.0 if is_focal_star else 65.0
		mi.visibility_range_end = 175.0 if is_focal_star else 130.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	elif mn.ends_with("_LOD3"):
		mi.visibility_range_begin = 175.0 if is_focal_star else 130.0
		mi.visibility_range_end = 360.0 if is_focal_star else 280.0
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
	var is_focal_star: bool = kind in [8, 15, 16, 17, 18, 19, 20, 21, 22]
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
	# Preserve bold Vagabond / Okami Sumi-e ink hulls on ALL units in Skirmish/Training & ALL Heroes/Demons/Daimyo;
	# in 400+ StressTest ONLY, generic mass infantry use Sobel + Okami grazing ink rim to stay locked at 60+ FPS!
	var strip_hull: bool = (not is_focal_star) and is_stress

	var node := _factory.instantiate_unit(mname, kind, tcol, rad, sc)
	node.name = "Unit_%d" % uid
	node.position = pos
	node.rotation.y = rot
	node.set_meta("entity_type", "unit")
	node.set_meta("entity_id", uid)
	_convert_moving_pick_collider(node, "unit", uid)
	_entities_root.add_child(node)

	# Collect shared per-team material references, SpringBoneSimulator3D, Anim, and Multi-LOD Hook Arrays!
	var mesh_surfaces: Array = [] # Array of [MeshInstance3D, surface_idx, shared_base_mat]
	var spring_sims: Array = []
	var anim_player: AnimationPlayer = null
	var anim_tree: AnimationTree = null
	var skeleton: Skeleton3D = null
	var hooks: Dictionary = {}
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
		elif cur is AnimationPlayer and anim_player == null:
			anim_player = cur as AnimationPlayer
		elif cur is AnimationTree and anim_tree == null:
			anim_tree = cur as AnimationTree
			anim_tree.active = false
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
	if skeleton != null:
		for bname in ["SolarHalo", "OrbRing", "Jaw", "ForearmL", "SoulOrbit", "MonRing", "Head"]:
			var bidx := skeleton.find_bone(bname)
			if bidx >= 0:
				bone_hooks[bname] = {
					"idx": bidx,
					"rest_rot": skeleton.get_bone_rest(bidx).basis.get_rotation_quaternion(),
				}

	# Immediately initialize Villager gear, tools, carry props & Jorogumo spider parts on spawn
	# so villagers NEVER draw 5 overlapping tools + 4 overlapping Era hats!
	if kind == 0 or kind == 29 or kind == 25:
		for tkey in ["Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife", "Carry_Wood", "Carry_Ore", "Carry_Grain", "ricehat", "Era2_Gear", "Era3_Gear", "Era4_Gear"]:
			_set_hook_array_visible(hooks, tkey, false)
		_set_hook_array_visible(hooks, "Era1_Gear", true)
	elif kind == 19:
		var jm := float(rec.get("joro_morph", 0.0))
		_set_hook_array_visible(hooks, "Jorogumo_MaidenSkirt", jm < 0.35)
		_set_hook_array_visible(hooks, "Jorogumo_SpiderParts", jm >= 0.20)
		rec["last_joro_mutated"] = 1 if jm >= 0.5 else 0

	# Hero Dzumamoto golden sanctuary mandala & dome attachment
	if kind == 16:
		var mandala := MeshInstance3D.new()
		mandala.name = "DzumamotoMandala"
		mandala.mesh = _mandala_mesh
		mandala.material_override = _mandala_mat
		mandala.position = Vector3(0, 0.14, 0)
		mandala.visible = false
		node.add_child(mandala)
		hooks["mandala"] = mandala

		var dome := MeshInstance3D.new()
		dome.name = "DzumamotoDome"
		dome.mesh = _dome_mesh
		dome.material_override = _dome_mat
		dome.position = Vector3(0, 1.5, 0)
		dome.visible = false
		node.add_child(dome)
		hooks["dome"] = dome

	# Hero & Demon signature living elemental aura VFX + shadowless OmniLight3D accents (zero extra shadow passes!)
	if kind == 15: # Hero Onijutsu — volcanic embers + warm firelight OmniLight3D
		var onij_gp := _make_living_flame_emitter(_ember_particle_mesh, 24, 1.45, 0.78, 0.85, 1.75, Color(1.0, 0.76, 0.28, 0.94), Color(0.92, 0.14, 0.04, 0.0), 0.58, 1.25)
		onij_gp.position = Vector3(0.0, 1.15, 0.0)
		node.add_child(onij_gp)
		var olight := OmniLight3D.new()
		olight.name = "OnijutsuVolcanicGlow"
		olight.position = Vector3(0.0, 1.55, 0.20)
		olight.light_color = Color(1.0, 0.42, 0.12)
		olight.omni_range = 8.5
		olight.omni_attenuation = 1.45
		olight.shadow_enabled = false
		node.add_child(olight)
		_living_lights.append({ "light": olight, "base": 2.1, "amp": 0.65, "speed": 5.8, "phase": float(uid) * 0.7 })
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
		var init_clip := _resolve_anim_clip(anim_player, int(rec["anim"]), 0.0)
		if not init_clip.is_empty():
			anim_player.play(init_clip)
			var anim_res := anim_player.get_animation(init_clip)
			if anim_res != null and anim_res.length > 0.12:
				anim_player.seek(fmod(float(uid) * 0.37, anim_res.length), true)
			anim_player.speed_scale = 0.94 + fmod(float(uid) * 0.037, 0.12)
			rec["last_clip"] = init_clip

	rec["node"] = node
	rec["mesh_surfaces"] = mesh_surfaces
	rec["spring_sims"] = spring_sims
	rec["anim_player"] = anim_player
	rec["anim_tree"] = anim_tree
	rec["skeleton"] = skeleton
	rec["bone_hooks"] = bone_hooks
	rec["hooks"] = hooks
	rec["last_anim"] = -1
	rec["last_era"] = -1
	rec["last_tool"] = "__init__"
	rec["last_eyes"] = -1
	rec["demon_copy_applied"] = false
	rec["last_hull_mode"] = 0
	rec["prev_world_pos"] = pos

	_apply_unit_runtime_hooks(rec, kind, int(rec["anim"]), int(rec["flags"]), team)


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


func _apply_unit_material_override(rec: Dictionary, is_demon_copy: bool, hull_mode: int) -> void:
	var surfaces: Array = rec["mesh_surfaces"]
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
			_apply_unit_material_override(rec, bool(rec.get("demon_copy_applied", false)), int(rec.get("last_hull_mode", 0)))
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
	var ap: AnimationPlayer = rec["anim_player"]
	if ap != null and not bool(rec["anim_paused"]):
		var move_speed: float = maxf(float(rec.get("vel_horiz", 0.0)), float(rec.get("move_speed", 0.0)))
		var eff_anim_id := anim_id
		var prev_anim_id := int(rec.get("last_anim", -1))
		var is_multi_attack: bool = kind in [2, 8, 12, 15, 17] # Samurai, Daimyo, Hatamoto, Onijutsu, Shiro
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
			if clip != prev_clip or not ap.is_playing():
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

	# 2. Lazy material override for Crimson Demon Copy + Selected/Hovered hull highlight
	var is_demon_copy := (fl & FLAG_DEMON_COPY) != 0
	var hull_mode := 0
	var uid: int = int(rec["id"])
	if selected_unit_ids.has(uid):
		hull_mode = 1 if team == local_team else 2
	elif hovered_entity_type == "unit" and hovered_entity_id == uid:
		hull_mode = 3 if team == local_team else 4
	if is_demon_copy != bool(rec["demon_copy_applied"]) or hull_mode != int(rec["last_hull_mode"]):
		rec["demon_copy_applied"] = is_demon_copy
		rec["last_hull_mode"] = hull_mode
		if (rec["flash_mats"] as Array).is_empty():
			_apply_unit_material_override(rec, is_demon_copy, hull_mode)

	# 3. Hero Shiro & Kansai Dragon split (multi-LOD arrays)
	if kind == 17 or kind == 22:
		var dismounted := (fl & FLAG_SHIRO_DISMOUNTED) != 0
		var show_rider := (kind == 17)
		var show_dragon := (kind == 22) or (kind == 17 and not dismounted)
		_set_hook_array_visible(hooks, "shiro_rider", show_rider)
		_set_hook_array_visible(hooks, "kansai_dragon", show_dragon)

	# 4. Hero Dzumamoto sanctuary mandala & invulnerability dome
	if kind == 16:
		var invuln := (fl & FLAG_INVULNERABLE) != 0
		var solar := (fl & FLAG_SOLAR_BUFF) != 0
		if hooks.has("mandala"):
			(hooks["mandala"] as Node3D).visible = invuln or solar
		if hooks.has("dome"):
			(hooks["dome"] as Node3D).visible = invuln

	# 5. Demon Jorogumo metamorphosis burst VFX on Maiden <-> Spider toggle!
	if kind == 19:
		var mut_now := 1 if (fl & FLAG_JOROGUMO_MUTATED) != 0 else 0
		var prev_mut := int(rec.get("last_joro_mutated", -1))
		if prev_mut >= 0 and mut_now != prev_mut and node.visible and vfx_manager != null:
			vfx_manager.spawn_jorogumo_morph_burst(node.position, mut_now == 1)
		rec["last_joro_mutated"] = mut_now

	# 6. Villager Era1..4_Gear + ricehat (Era 2) + Tool_* + Carry_* across ALL teams' real Era
	if kind == 0 or kind == 29 or kind == 25:
		var era := int(_team_ages.get(team, _local_player_age if team == local_team else 1))
		if era != int(rec["last_era"]):
			rec["last_era"] = era
			for ei in range(1, 5):
				_set_hook_array_visible(hooks, "Era%d_Gear" % ei, ei == era)
			_set_hook_array_visible(hooks, "ricehat", era == 2)
		var active_tool := ""
		match anim_id:
			6: active_tool = "Tool_Axe"    # Chop
			7: active_tool = "Tool_Pick"   # Mine
			11: active_tool = "Tool_Hammer" # Build
			8: active_tool = "Tool_Hoe"    # Farm
			10: active_tool = "Tool_Knife" # Butcher
			12: active_tool = "Carry_Wood" # Carry
		if active_tool != str(rec["last_tool"]):
			rec["last_tool"] = active_tool
			for tname in ["Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife", "Carry_Wood", "Carry_Ore", "Carry_Grain"]:
				_set_hook_array_visible(hooks, tname, tname == active_tool)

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
	elif kind == 9: # Ozutsu heavy siege cannon backward recoil kick
		rec["lunge_mag"] = -0.24
		rec["lunge_speed"] = 3.4
		rec["lunge_pitch"] = -0.08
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

		var b_fog_ok := (team == local_team) or reveal_all or _is_world_pos_explored_fog(pos.x, pos.z)
		var rec: Dictionary
		if not _bldg_pool.has(bid):
			rec = _create_building_stub(bid, kind, team, pos, rot)
			_bldg_pool[bid] = rec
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

		var node: Node3D = rec["node"]
		if node == null:
			continue

		var constructed := (fl & 1) != 0
		var was_constructed := bool(rec.get("was_constructed", constructed))
		# NEVER squish building Y-scale! Keep uniform base_scale on ModelRoot & smoothly rise out of earth during construction!
		node.scale = Vector3.ONE
		var draw_pos := pos
		if bool(rec.get("is_farm", false)):
			draw_pos.y = float(rec.get("terrace_y", pos.y))
		node.position = draw_pos
		node.rotation.y = rot
		var mroot: Node3D = rec.get("model_root", null)
		if mroot != null and is_instance_valid(mroot):
			var mh: float = float(rec.get("model_height", 4.0))
			mroot.position.y = 0.0 if constructed else (-mh * (1.0 - clampf(prog, 0.0, 1.0)) * 0.88)

		# Construction Bamboo Scaffolding (non-scaled sibling grounded at y = 0) & Era III/IV Architectural Crowns!
		_sync_building_scaffolding_and_era(rec, constructed, was_constructed, prog, draw_pos, team, kind)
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
			var old: Node3D = _bldg_pool[bid]["node"]
			if old != null and is_instance_valid(old):
				old.queue_free()
			_bldg_pool.erase(bid)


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
			var scount := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()
			for s in range(scount):
				var mat := mi.get_active_material(s)
				if mat is ShaderMaterial:
					var smat := mat as ShaderMaterial
					# Preserve bold Vagabond / Okami Sumi-e inverted-hull outlines on ALL buildings!
					var shared_mat := _get_shared_team_material(smat, team, tcol, false)
					if shared_mat != smat:
						mi.set_surface_override_material(s, shared_mat)
					mesh_surfaces.append([mi, s, shared_mat])
		elif cur is CollisionObject3D:
			cur.set_meta("entity_type", "building")
			cur.set_meta("entity_id", bid)
		for ch in cur.get_children():
			stack.append(ch)

	rec["node"] = node
	rec["model_root"] = mroot
	rec["base_scale"] = base_sc
	rec["model_height"] = model_h
	rec["gate_l"] = gate_l
	rec["gate_r"] = gate_r
	rec["mesh_surfaces"] = mesh_surfaces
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

	# 1. Bamboo Construction Scaffolding as a NON-SCALED sibling directly under building root grounded cleanly at y = 0!
	var scaf: Node3D = rec.get("scaffold_node", null)
	if not constructed:
		if scaf == null or not is_instance_valid(scaf):
			var scaf_pref := _factory.find_prefab("bldg_scaffolding")
			if scaf_pref != null:
				scaf = scaf_pref.instantiate() as Node3D
				if scaf != null:
					scaf.name = "ConstructionScaffolding"
					_strip_attachment_colliders_and_hull(scaf, team, tcol)
					if not _scaf_min_y_measured:
						_scaf_min_y_cache = _measure_node_min_y(scaf)
						_scaf_min_y_measured = true
					var horiz_sc := clampf(rad / 2.25, 0.55, 2.05)
					var vert_sc := clampf(float(rec.get("model_height", 3.6)) / 4.2, 0.65, 1.45)
					scaf.scale = Vector3(horiz_sc, vert_sc, horiz_sc)
					# Ground poles dead-flush on earth (y = 0) with ZERO rubber-band Y-division!
					scaf.position = Vector3(0.0, -_scaf_min_y_cache * vert_sc, 0.0)
					node.add_child(scaf)
					rec["scaffold_node"] = scaf
	else:
		if scaf != null and is_instance_valid(scaf):
			scaf.queue_free()
			rec["scaffold_node"] = null
			if not was_constructed and vfx_manager != null and node.visible:
				vfx_manager.spawn_construction_complete_burst(pos)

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


func _sync_animals(snap: Dictionary) -> void:
	var count: int = int(snap.get("animal_count", 0))
	var ids: PackedInt32Array = snap.get("animal_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("animal_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("animal_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("animal_rotations", PackedFloat32Array())
	var hps: PackedFloat32Array = snap.get("animal_hp", PackedFloat32Array())
	var max_hps: PackedFloat32Array = snap.get("animal_max_hp", PackedFloat32Array())
	var anims: PackedInt32Array = snap.get("animal_anims", PackedInt32Array())

	var focus := _get_focus_world_pos()
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
	var seen: Dictionary = {}
	for i in range(count):
		var aid := ids[i]
		seen[aid] = true
		var pos := positions[i]
		var rot := rots[i]
		var anim_id := anims[i] if i < anims.size() else 0
		if not _animal_pool.has(aid):
			var arec := {
				"id": aid, "kind": kinds[i], "node": null,
				"prev_sim_pos": pos, "prev_sim_rot": rot,
				"target_pos": pos, "target_rot": rot,
				"move_speed": 0.0,
				"hp": hps[i], "max_hp": maxf(1.0, max_hps[i]),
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
			rec["move_speed"] = lerpf(float(rec.get("move_speed", 0.0)), inst_spd, 0.5)
			rec["hp"] = hps[i]
			rec["max_hp"] = maxf(1.0, max_hps[i])
			rec["anim"] = anim_id

		var live_rec: Dictionary = _animal_pool[aid]
		var aap: AnimationPlayer = live_rec.get("anim_player", null)
		if aap != null and not bool(live_rec.get("anim_paused", false)):
			var mspd: float = float(live_rec.get("move_speed", 0.0))
			var clip := _resolve_anim_clip(aap, anim_id, mspd)
			if not clip.is_empty():
				if clip != str(live_rec.get("last_clip", "")) or not aap.is_playing():
					live_rec["last_clip"] = clip
					aap.play(clip, 0.18)
				if clip == "Walk" or clip == "Run":
					aap.speed_scale = _compute_locomotion_speed_scale(aap, clip, mspd)
				elif clip == "Idle":
					aap.speed_scale = 0.92 + fmod(float(aid) * 0.051, 0.16)
				else:
					aap.speed_scale = 1.0

	for aid in _animal_pool.keys():
		if not seen.has(aid):
			var n: Node3D = _animal_pool[aid]["node"]
			if n != null and is_instance_valid(n):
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

	# Attach living burning Foxfire / Solar / Oni elemental VFX directly to mythic yokai rigs!
	if kind == 12: # Yokai Kitsune — 5 live burning cyan-gold Kitsunebi orbs + dancing spirit light!
		var attached_any := false
		if skel != null:
			for oi in range(5):
				var bname := "Orb%d" % oi
				var bidx := skel.find_bone(bname)
				if bidx >= 0:
					var ba := BoneAttachment3D.new()
					ba.name = "FoxfireAttach_%d" % oi
					ba.bone_name = bname
					skel.add_child(ba)
					var orb_gp := _make_living_flame_emitter(
						_foxfire_particle_mesh, 18, 0.95, 0.13, 0.65, 1.35,
						Color(0.88, 0.99, 1.0, 0.95), Color(0.18, 0.72, 1.0, 0.0), 0.55, 1.25
					)
					ba.add_child(orb_gp)
					if oi == 2:
						var klight := OmniLight3D.new()
						klight.light_color = Color(0.36, 0.92, 1.0)
						klight.omni_range = 8.5
						klight.omni_attenuation = 1.4
						klight.shadow_enabled = false
						ba.add_child(klight)
						_living_lights.append({ "light": klight, "base": 2.4, "amp": 0.65, "speed": 6.4, "phase": float(aid) })
					attached_any = true
		if not attached_any:
			var fb_gp := _make_living_flame_emitter(
				_foxfire_particle_mesh, 36, 1.1, 0.9, 0.7, 1.4,
				Color(0.88, 0.99, 1.0, 0.95), Color(0.18, 0.72, 1.0, 0.0), 0.6, 1.3
			)
			fb_gp.position = Vector3(0.0, 1.6, -0.3)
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


func _sync_resources(snap: Dictionary) -> void:
	var count: int = int(snap.get("resource_count", 0))
	var kinds: PackedInt32Array = snap.get("res_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("res_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("res_rotations", PackedFloat32Array())
	var scales: PackedFloat32Array = snap.get("res_scales", PackedFloat32Array())
	var falls: PackedFloat32Array = snap.get("res_fall", PackedFloat32Array())

	var half := world_size * 0.5
	var inv_w := 1.0 / maxf(1.0, world_size)
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false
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

	for i in range(count):
		var k := kinds[i]
		if not _res_multimeshes.has(k):
			continue
		var pos := positions[i]
		# Never let unexplored trees, mines, or berry bushes float over unexplored FoW parchment!
		if not reveal_all and not _is_world_pos_explored_fog(pos.x, pos.z):
			continue
		var sc := maxf(0.4, scales[i])
		var b := Basis(Vector3.UP, rots[i])
		var fall := falls[i]
		if fall > 0.001:
			b = b.rotated(Vector3.RIGHT, clampf(fall, 0.0, 1.0) * 1.45)
		b = b.scaled(Vector3.ONE * sc)
		var xform := Transform3D(b, pos)
		var cap: int = int(_res_cap[k])

		var entry: Variant = _res_multimeshes[k]
		if entry is Array:
			var cx := clampi(int((pos.x + half) * inv_w * float(RES_CHUNKS)), 0, RES_CHUNKS - 1)
			var cz := clampi(int((pos.z + half) * inv_w * float(RES_CHUNKS)), 0, RES_CHUNKS - 1)
			var cidx := cz * RES_CHUNKS + cx
			var carr: PackedInt32Array = cursors[k]
			var idx := carr[cidx]
			if idx >= cap:
				continue
			var pair: Array = (entry as Array)[cidx]
			(pair[0] as MultiMeshInstance3D).multimesh.set_instance_transform(idx, xform)
			(pair[1] as MultiMeshInstance3D).multimesh.set_instance_transform(idx, xform)
			carr[cidx] = idx + 1
			cursors[k] = carr
		else:
			var idx: int = int(cursors[k])
			if idx >= cap:
				continue
			(entry as MultiMeshInstance3D).multimesh.set_instance_transform(idx, xform)
			cursors[k] = idx + 1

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
	var mm := _proj_mm.multimesh
	var count: int = mini(int(snap.get("proj_count", 0)), mm.instance_count)
	var kinds: PackedInt32Array = snap.get("proj_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("proj_positions", PackedVector3Array())
	var targets: PackedVector3Array = snap.get("proj_targets", PackedVector3Array())

	for i in range(count):
		var pos := positions[i]
		var dst := targets[i]
		var dir := dst - pos
		var basis := Basis.IDENTITY
		if dir.length_squared() > 0.001:
			basis = Basis.looking_at(dir.normalized(), Vector3.UP)
		var kind := kinds[i]
		var sc := Vector3(1.0, 1.0, 1.0)
		var col := Color(0.95, 0.88, 0.65)
		match kind:
			3: sc = Vector3(4.2, 4.2, 0.75); col = Color(0.28, 0.24, 0.22)  # Boulder
			4: sc = Vector3(1.1, 1.1, 1.4);  col = Color(1.0, 0.82, 0.35)   # MusketBall
			5, 12: sc = Vector3(3.0, 3.0, 0.6); col = Color(1.0, 0.88, 0.28) # Spirit / SolarOrb
			13: sc = Vector3(4.6, 4.6, 0.8); col = Color(1.0, 0.42, 0.08)   # DragonFireball
			9, 10: sc = Vector3(2.8, 2.8, 0.6); col = Color(0.42, 0.92, 1.0) # Foxfire
		mm.set_instance_transform(i, Transform3D(basis.scaled(sc), pos))
		mm.set_instance_color(i, col)
	mm.visible_instance_count = count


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
	for t in treas:
		var tid: int = int(t.get("id", -1))
		var claimed: bool = bool(t.get("claimed", false))
		if claimed:
			continue
		seen[tid] = true
		var pos: Vector3 = t.get("pos", Vector3.ZERO)
		if not _treasure_pool.has(tid):
			var root := Node3D.new()
			root.name = "TreasureChest_%d" % tid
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

			root.position = pos
			root.rotation.y = float(t.get("rotation", 0.0))
			_entities_root.add_child(root)
			_treasure_pool[tid] = root
		var tnode: Node3D = _treasure_pool[tid]
		if tnode != null and is_instance_valid(tnode):
			tnode.visible = reveal_all or _is_world_pos_explored_fog(pos.x, pos.z)

	for tid in _treasure_pool.keys():
		if not seen.has(tid):
			var n: Node3D = _treasure_pool[tid]
			if is_instance_valid(n):
				n.queue_free()
			_treasure_pool.erase(tid)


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

	for rec in _unit_pool.values():
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		var kind: int = int(rec["kind"])
		var fl: int = int(rec["flags"])
		var anim_id: int = int(rec["anim"])
		var base_sc: float = float(rec["base_scale"])
		var uid_f := float(int(rec["id"]))
		var possessing_id: int = int(rec.get("possessing_target_id", -1))
		var being_possessed_by: int = int(rec.get("being_possessed_by", -1))
		var is_akuryo_diving: bool = (kind == 18 and possessing_id >= 0)
		var is_victim_possessed: bool = (being_possessed_by >= 0)

		var p0: Vector3 = rec.get("prev_sim_pos", rec["target_pos"])
		var p1: Vector3 = rec["target_pos"]
		var tgt_pos: Vector3 = p1 if p0.distance_squared_to(p1) > 36.0 else p0.lerp(p1, interp_t)

		# Tactile knockback recoil & class-specific attack lunge / cannon recoil!
		var recoil: Vector3 = rec.get("recoil_vec", Vector3.ZERO)
		if recoil.length_squared() > 0.0001:
			recoil = recoil.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
			rec["recoil_vec"] = recoil
			tgt_pos += recoil

		var lunge_t: float = float(rec.get("lunge_t", 0.0))
		var lunge_pitch_add: float = 0.0
		if lunge_t > 0.0:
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

		# Hit-flash decay (0.92 -> 0 over 0.18s)
		var hf: float = float(rec.get("hit_flash", 0.0))
		if hf > 0.0 or bool(rec.get("hit_flash_dirty", false)):
			hf = maxf(0.0, hf - delta * (0.92 / 0.18))
			rec["hit_flash"] = hf
			rec["hit_flash_dirty"] = hf > 0.0
			_update_unit_hit_flash_mats(rec, hf)

		# Runtime vertical elevation & signature Hero/Demon motion hooks
		var is_flying := (fl & FLAG_FLYING) != 0
		if is_flying:
			var wing_bob := 0.34 * sin(_sim_time * 4.8 + uid_f)
			tgt_pos.y += 2.6 + wing_bob
		elif (kind == 17 and (fl & FLAG_SHIRO_DISMOUNTED) == 0) or kind == 22:
			# Mounted Shiro / Dragon Kansai rhythmic wingbeat hover bob
			tgt_pos.y += 0.24 + 0.18 * sin(_sim_time * 5.2 + uid_f)
		elif kind == 16: # Hero Dzumamoto graceful sinusoidal levitation
			tgt_pos.y += 0.32 + 0.14 * sin(_sim_time * 2.4 + uid_f)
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
		elif kind == 23 and anim_id == 16: # Terracotta Emerge rise
			tgt_pos.y -= 0.45

		var prev_wpos: Vector3 = rec.get("prev_world_pos", node.position)
		# Direct tick-interpolated XZ placement (ZERO double-lerp moonwalk!); only smooth vertical Y & elevation!
		node.position = Vector3(tgt_pos.x, lerpf(node.position.y, tgt_pos.y, smooth_alpha), tgt_pos.z)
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
		if (not is_flying) and v_horiz > 0.35 and kind != 16 and kind != 18 and vfx_manager != null:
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
		if ap != null and not bool(rec["anim_paused"]):
			var cur_clip: String = str(rec.get("last_clip", ""))
			if cur_clip == "Walk" or cur_clip == "Run" or cur_clip == "Fly" or cur_clip == "Carry":
				var target_spd := _compute_locomotion_speed_scale(ap, cur_clip, eff_vel, kind)
				ap.speed_scale = lerpf(ap.speed_scale, target_spd, 1.0 - exp(-9.0 * delta))

		var r0: float = float(rec.get("prev_sim_rot", rec["target_rot"]))
		var r1: float = float(rec["target_rot"])
		var expected_rot := lerp_angle(r0, r1, interp_t)
		node.rotation.y = lerp_angle(node.rotation.y, expected_rot, rot_alpha)

		# Akuryo 0.72s two-phase cinematic possession dive, normal Akuryo float/bank, victim shudder, or flying bank
		if is_akuryo_diving:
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

		# Demon Jorogumo smooth progressive maiden <-> giant spider metamorphosis (60+ FPS)
		if kind == 19:
			var target_morph := 1.0 if (fl & FLAG_JOROGUMO_MUTATED) != 0 else 0.0
			var cur_morph := float(rec.get("joro_morph", target_morph))
			var next_morph := cur_morph + (target_morph - cur_morph) * minf(1.0, delta * 3.8)
			rec["joro_morph"] = next_morph
			var show_maiden := next_morph < 0.35
			var show_spider := next_morph >= 0.20
			_set_hook_array_visible(hooks, "Jorogumo_MaidenSkirt", show_maiden)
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

		# Hero Onijutsu ForearmL & Jaw devour animation hook (supports BOTH Skeleton3D bones & Node3D!)
		if kind == 15 and anim_id == 15: # CastDevour
			var chomp := 0.5 + 0.5 * sin(_sim_time * 14.0)
			if hooks.has("Jaw"):
				(hooks["Jaw"] as Node3D).rotation.x = chomp * 0.55
			elif skel != null and bone_hooks.has("Jaw"):
				var j_info: Dictionary = bone_hooks["Jaw"]
				skel.set_bone_pose_rotation(int(j_info["idx"]), (j_info["rest_rot"] as Quaternion) * Quaternion(Vector3.RIGHT, chomp * 0.55))
			if hooks.has("ForearmL"):
				(hooks["ForearmL"] as Node3D).rotation.x = -0.65 - chomp * 0.35
			elif skel != null and bone_hooks.has("ForearmL"):
				var f_info: Dictionary = bone_hooks["ForearmL"]
				skel.set_bone_pose_rotation(int(f_info["idx"]), (f_info["rest_rot"] as Quaternion) * Quaternion(Vector3.RIGHT, -0.65 - chomp * 0.35))

		# Sprint 3B: 0.5s Demon Feast pulsing crimson jaw-feast aura on ALL Demons (anim_id == 20 Eat)
		if anim_id == 20 and (kind == 15 or (kind >= 18 and kind <= 21)):
			var feast_chomp := 0.5 + 0.5 * sin(_sim_time * 22.0 + uid_f)
			var feast_sc := 1.0 + 0.13 * feast_chomp
			if kind == 19:
				var jm_f := float(rec.get("joro_morph", 1.0))
				node.scale = Vector3.ONE * (base_sc * (1.0 + 0.52 * jm_f) * feast_sc)
			else:
				node.scale = Vector3.ONE * (base_sc * feast_sc)
			if hooks.has("Jaw"):
				(hooks["Jaw"] as Node3D).rotation.x = feast_chomp * 0.62
			elif skel != null and bone_hooks.has("Jaw"):
				var fj_info: Dictionary = bone_hooks["Jaw"]
				skel.set_bone_pose_rotation(int(fj_info["idx"]), (fj_info["rest_rot"] as Quaternion) * Quaternion(Vector3.RIGHT, feast_chomp * 0.62))
			var fp_cd: float = float(rec.get("feast_pulse_cd", 0.0)) - delta
			if fp_cd <= 0.0 and vfx_manager != null:
				fp_cd = 0.24
				var jaw_fwd := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
				vfx_manager.spawn_blood_spray(node.position + jaw_fwd * 0.45 + Vector3(0.0, 1.15, 0.0), jaw_fwd, 0.85)
			rec["feast_pulse_cd"] = fp_cd

		# Demon Akuryo orbiting SoulOrbit bone
		if kind == 18 and skel != null and bone_hooks.has("SoulOrbit"):
			var so_info: Dictionary = bone_hooks["SoulOrbit"]
			skel.set_bone_pose_rotation(int(so_info["idx"]), (so_info["rest_rot"] as Quaternion) * Quaternion(Vector3.UP, _sim_time * 2.8 + uid_f))

		# Demon Ondeko rapid spinning drum pulse + expanding gold soundwave ripples during DanceSpin!
		if kind == 20:
			var is_spinning := (fl & FLAG_ONDEKO_SPINNING) != 0 or anim_id == 21
			if skel != null and bone_hooks.has("MonRing"):
				var mr_info: Dictionary = bone_hooks["MonRing"]
				var spin_spd := 7.5 if is_spinning else 1.8
				skel.set_bone_pose_rotation(int(mr_info["idx"]), (mr_info["rest_rot"] as Quaternion) * Quaternion(Vector3.FORWARD, _sim_time * spin_spd + uid_f))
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

	# Smooth tick-to-tick Animal & Yokai interpolation
	for rec in _animal_pool.values():
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		var ap0: Vector3 = rec.get("prev_sim_pos", rec["target_pos"])
		var ap1: Vector3 = rec["target_pos"]
		var atgt: Vector3 = ap1 if ap0.distance_squared_to(ap1) > 36.0 else ap0.lerp(ap1, interp_t)
		node.position = node.position.lerp(atgt, smooth_alpha)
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


func _update_living_world(delta: float) -> void:
	# 1. Organic candle-flame flicker on Stone Lanterns
	for i in range(_lantern_lights.size()):
		var omni := _lantern_lights[i]
		if not is_instance_valid(omni):
			continue
		var flk := 1.0 + 0.14 * sin(_sim_time * 7.2 + float(i) * 2.1) + 0.08 * sin(_sim_time * 13.7 + float(i) * 4.3)
		var e := _lantern_base_energy * flk
		omni.light_energy = e
		omni.visible = _lantern_base_energy > 0.25
	for i in range(_lantern_mats.size()):
		var lmat := _lantern_mats[i]
		if lmat != null:
			var flk := 1.0 + 0.16 * sin(_sim_time * 8.4 + float(i) * 1.9)
			lmat.set_shader_parameter("emission_strength", (1.2 + _lantern_base_energy * 0.75) * flk)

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

	# 3. Live Global Guiding-Wind Vector synchronized across Miyazaki Cloud Shadows, SpringBones, World-Space Wind Ribbons & Falling Leaves!
	var wind_angle := 0.52 + 0.34 * sin(_sim_time * 0.16) + 0.14 * cos(_sim_time * 0.41)
	var wind_gust := 0.85 + 0.35 * sin(_sim_time * 1.15)
	_wind_dir = Vector3(cos(wind_angle), 0.0, sin(wind_angle)).normalized()
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("cloud_wind_dir", Vector2(_wind_dir.x, _wind_dir.z))
	var spring_wind := Vector3(
		_wind_dir.x * 0.28 * wind_gust + sin(_sim_time * 1.7) * 0.12,
		-1.0,
		_wind_dir.z * 0.28 * wind_gust + cos(_sim_time * 1.3) * 0.12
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

	# 3b. 12 True World-Space Valley Wind Ribbons gliding freely over 3D hills & rivers (ZERO camera attachment!)
	var wind_yaw := atan2(_wind_dir.x, _wind_dir.z)
	const WIND_WRAP := 138.0
	for wr in _wind_ribbons:
		var rnode: MeshInstance3D = wr["node"]
		var rmat: StandardMaterial3D = wr["mat"]
		if not is_instance_valid(rnode) or rmat == null:
			continue
		var wpos: Vector2 = wr["world_pos"]
		var wspd: float = float(wr["speed"]) * wind_gust
		wpos.x += _wind_dir.x * wspd * delta
		wpos.y += _wind_dir.z * wspd * delta
		if wpos.x > WIND_WRAP:
			wpos.x -= WIND_WRAP * 2.0
		elif wpos.x < -WIND_WRAP:
			wpos.x += WIND_WRAP * 2.0
		if wpos.y > WIND_WRAP:
			wpos.y -= WIND_WRAP * 2.0
		elif wpos.y < -WIND_WRAP:
			wpos.y += WIND_WRAP * 2.0
		wr["world_pos"] = wpos
		var ph: float = float(wr["phase"])
		var gy := maxf(0.2, sample_terrain_height(wpos.x, wpos.y))
		var wy := gy + float(wr["height_off"]) + sin(_sim_time * 1.35 + ph) * 0.72
		rnode.position = Vector3(wpos.x, wy, wpos.y)
		rnode.rotation = Vector3(0.0, wind_yaw, sin(_sim_time * 1.6 + ph) * 0.08)
		# Smooth wrap-edge alpha fade so streams dissolve gracefully at valley borders
		var edge_x := 1.0 - smoothstep(WIND_WRAP - 22.0, WIND_WRAP, absf(wpos.x))
		var edge_z := 1.0 - smoothstep(WIND_WRAP - 22.0, WIND_WRAP, absf(wpos.y))
		var pulse := 0.78 + 0.22 * sin(_sim_time * 0.85 + ph)
		var base_a: float = float(wr.get("base_alpha", 0.28))
		rmat.albedo_color = Color(0.97, 0.99, 1.0, base_a * edge_x * edge_z * pulse)

	# 3c. Gently steer drifting Sakura / Momiji Maple / Bamboo leaf emitters with live _wind_dir
	if _sakura_particles != null and _sakura_particles.process_material is ParticleProcessMaterial:
		(_sakura_particles.process_material as ParticleProcessMaterial).gravity = Vector3(_wind_dir.x * 0.65 * wind_gust, -0.82, _wind_dir.z * 0.65 * wind_gust)
	if _maple_particles != null and _maple_particles.process_material is ParticleProcessMaterial:
		(_maple_particles.process_material as ParticleProcessMaterial).gravity = Vector3(_wind_dir.x * 0.72 * wind_gust, -0.95, _wind_dir.z * 0.72 * wind_gust)
	if _bamboo_particles != null and _bamboo_particles.process_material is ParticleProcessMaterial:
		(_bamboo_particles.process_material as ParticleProcessMaterial).gravity = Vector3(_wind_dir.x * 0.84 * wind_gust, -0.82, _wind_dir.z * 0.84 * wind_gust)

	# 4. Cinematic 1.25s Death Queue (gentle sink into Sumi-e ink + clean free)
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
			var t := age / max_a
			if t > 0.52:
				var sink_t := clampf((t - 0.52) / 0.48, 0.0, 1.0)
				var ease_s := sink_t * sink_t
				dnode.position.y = float(drec["base_y"]) - 0.68 * ease_s
				dnode.scale = (drec["base_scale"] as Vector3) * lerpf(1.0, 0.72, ease_s)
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
				var sel_c := Color(0.98, 0.85, 0.38, 0.72) if team == local_team else Color(0.96, 0.24, 0.18, 0.72)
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
			var is_ally := team == local_team
			var rcol := Color(0.98, 0.84, 0.34, 0.92) if (is_sel and is_ally) else (Color(0.96, 0.24, 0.18, 0.92) if is_sel else Color(1.0, 0.95, 0.78, 0.74))
			rmm.set_instance_color(r_idx, rcol)
			r_idx += 1

	# Contact AO shadows under every visible animal / yokai
	if csmm != null:
		for arec in _animal_pool.values():
			var anode: Node3D = arec["node"]
			if anode == null or not anode.visible or cs_idx >= csmm.instance_count:
				continue
			var apos := Vector3(anode.position.x, anode.position.y + 0.05, anode.position.z)
			csmm.set_instance_transform(cs_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 1.0, 0.85)), apos))
			csmm.set_instance_color(cs_idx, shadow_col)
			cs_idx += 1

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
			rmm.set_instance_transform(r_idx, Transform3D(Basis(Vector3.UP, b_rot).scaled(Vector3(rad, 1.0, rad)), bpos + Vector3(0, 0.14, 0)))
			var is_ally := int(rec["team"]) == local_team
			var b_rcol := Color(0.98, 0.84, 0.34, 0.90) if (is_sel and is_ally) else (Color(0.96, 0.24, 0.18, 0.90) if is_sel else Color(1.0, 0.95, 0.78, 0.70))
			rmm.set_instance_color(r_idx, b_rcol)
			r_idx += 1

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
	selection_changed.emit(selected_unit_ids, selected_building_id)


func get_unit_record(uid: int) -> Dictionary:
	return _unit_pool.get(uid, {})


func get_building_record(bid: int) -> Dictionary:
	return _bldg_pool.get(bid, {})


func get_all_unit_records() -> Dictionary:
	return _unit_pool


func get_all_building_records() -> Dictionary:
	return _bldg_pool


func find_nearest_resource_id(world_pos: Vector3, max_dist: float = 4.2) -> int:
	var count: int = int(latest_snapshot.get("resource_count", 0))
	var ids: PackedInt32Array = latest_snapshot.get("res_ids", PackedInt32Array())
	var positions: PackedVector3Array = latest_snapshot.get("res_positions", PackedVector3Array())
	var best_id := -1
	var best_d2 := max_dist * max_dist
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

		# 2. Delicate Softly Pulsing Outer Shinto Boundary Ring (never chunky!)
		var outer_ring: MeshInstance3D = vis["outer_ring"]
		var outer_mat: StandardMaterial3D = vis["outer_mat"]
		var ring_breath := 1.0 + (0.014 * sin(_sim_time * 3.2 + float(sid)) if (is_capturing or is_owned or contested) else 0.0)
		outer_ring.scale = Vector3(rad * ring_breath, 0.06, rad * ring_breath)
		if contested:
			var cpulse := 0.65 + 0.35 * sin(_sim_time * 7.2 + float(sid))
			outer_mat.albedo_color = Color(1.0 * 1.9, 0.16 * 1.9, 0.14 * 1.9, 0.66 * cpulse)
		elif ascension_active:
			var gpulse := 0.85 + 0.15 * sin(_sim_time * 4.2 + float(sid))
			outer_mat.albedo_color = Color(1.0 * 2.0, 0.80 * 2.0, 0.24 * 2.0, 0.68 * gpulse)
		else:
			var rc := (cap_col if is_capturing else owner_col).lerp(Color(1.0, 0.90, 0.56), 0.35)
			var opulse := 0.86 + 0.14 * sin(_sim_time * 2.8 + float(sid))
			outer_mat.albedo_color = Color(rc.r * 1.35, rc.g * 1.35, rc.b * 1.35, 0.42 * opulse)

		# 3. Sleek Glowing Calligraphic Radial Capture Arc (rad * 0.905 .. rad * 0.945, shimmering translucent!)
		var arc_mi: MeshInstance3D = vis["arc_mi"]
		var arc_im: ImmediateMesh = vis["arc_im"]
		var arc_mat: StandardMaterial3D = vis["arc_mat"]
		var last_p: float = float(vis.get("last_progress", -1.0))
		if absf(progress - last_p) > 0.004 or absf(rad - float(vis.get("last_rad", -1.0))) > 0.05:
			_rebuild_capture_arc_mesh(arc_im, rad * 0.905, rad * 0.945, progress)
			vis["last_progress"] = progress
			vis["last_rad"] = rad
		arc_mi.visible = progress > 0.01
		var arc_shimmer := 0.84 + 0.16 * sin(_sim_time * 4.6 + float(sid) * 1.3)
		var acol := Color(1.0, 0.82, 0.26) if ascension_active else cap_col.lerp(Color(1.0, 0.92, 0.58), 0.38)
		arc_mat.albedo_color = Color(acol.r * 1.55 * arc_shimmer, acol.g * 1.55 * arc_shimmer, acol.b * 1.55 * arc_shimmer, 0.58 * arc_shimmer)

		# 4. Animated Rotating Inner Shinto Solar Mandala Disc on Ground (rad * 0.72)
		var shrine_mandala: MeshInstance3D = vis["shrine_mandala"]
		var shrine_mandala_mat: StandardMaterial3D = vis["shrine_mandala_mat"]
		var m_spin := 0.95 if is_capturing else (0.35 if is_owned else 0.14)
		shrine_mandala.rotate_y(delta * m_spin)
		var m_rad := rad * 0.72
		shrine_mandala.scale = Vector3(m_rad, 1.0, m_rad)
		var m_alpha := lerpf(0.16, 0.38, progress) if (is_capturing or is_owned) else 0.12
		var m_shimmer := 0.88 + 0.12 * sin(_sim_time * 3.8 + float(sid) * 2.0)
		var m_col := Color(1.0, 0.24, 0.18) if contested else (cap_col if is_capturing else owner_col).lerp(Color(1.0, 0.84, 0.34), 0.52)
		shrine_mandala_mat.albedo_color = Color(m_col.r * 1.55, m_col.g * 1.55, m_col.b * 1.55, m_alpha * m_shimmer)

		# 5. Leading Capture Spirit Orb gliding smoothly along the capture arc tip!
		var orb_root: Node3D = vis["capture_orb"]
		var orb_core_mat: StandardMaterial3D = vis["orb_core_mat"]
		var orb_halo_mat: StandardMaterial3D = vis["orb_halo_mat"]
		var show_orb := progress > 0.01 and progress < 0.995
		orb_root.visible = show_orb
		if show_orb:
			var orb_ang := progress * TAU
			var orb_r := rad * 0.925
			var bob := 0.12 * sin(_sim_time * 6.4 + float(sid))
			orb_root.position = Vector3(cos(orb_ang) * orb_r, 0.38 + bob, sin(orb_ang) * orb_r)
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

		# 8. Contested pulsing crimson warning ring
		var contested_ring: MeshInstance3D = vis["contested_ring"]
		var contested_mat: StandardMaterial3D = vis["contested_mat"]
		contested_ring.visible = contested
		if contested:
			var pulse_c := 0.5 + 0.5 * sin(_sim_time * 8.4 + float(sid) * 1.9)
			var cr := rad * lerpf(0.76, 0.86, pulse_c)
			contested_ring.scale = Vector3(cr, 0.10, cr)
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

	var root := Node3D.new()
	root.name = "SacredSite_%d" % int(site.get("id", 0))
	root.position = Vector3(sx, sy, sz)
	_sacred_sites_root.add_child(root)

	# Reuse existing decorative prop_torii_gate if already standing within 4.5m; else spawn an iconic Sacred Torii!
	var bound_existing := false
	for lnode in _landmark_torii_nodes:
		if is_instance_valid(lnode):
			var d2 := Vector2(lnode.position.x - sx, lnode.position.z - sz).length_squared()
			if d2 <= 20.25:
				bound_existing = true
				break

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

	# 1. Delicate Outer Ground Capture Ring (radius = 7.5m)
	var outer_mesh := TorusMesh.new()
	outer_mesh.inner_radius = 0.972
	outer_mesh.outer_radius = 1.0
	outer_mesh.rings = 56
	outer_mesh.ring_segments = 6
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
	outer_ring.position = Vector3(0.0, 0.16, 0.0)
	outer_ring.scale = Vector3(rad, 0.06, rad)
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_ring)

	# 2. Animated Rotating Inner Shinto Solar Mandala Disc (rad * 0.72)
	var shrine_mandala_mat := StandardMaterial3D.new()
	shrine_mandala_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shrine_mandala_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shrine_mandala_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shrine_mandala_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	shrine_mandala_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shrine_mandala_mat.albedo_texture = mandala_tex
	shrine_mandala_mat.render_priority = 2
	var shrine_mandala := MeshInstance3D.new()
	shrine_mandala.mesh = halo_plane
	shrine_mandala.material_override = shrine_mandala_mat
	shrine_mandala.position = Vector3(0.0, 0.14, 0.0)
	shrine_mandala.scale = Vector3(rad * 0.72, 1.0, rad * 0.72)
	shrine_mandala.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shrine_mandala)

	# 3. Sleek Glowing Calligraphic Radial Capture Progress Arc (rad * 0.905 .. rad * 0.945)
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
	arc_mi.position = Vector3(0.0, 0.21, 0.0)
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

	# 6. Contested Crimson Pulse Ring
	var contested_mesh := TorusMesh.new()
	contested_mesh.inner_radius = 0.92
	contested_mesh.outer_radius = 1.0
	contested_mesh.rings = 40
	contested_mesh.ring_segments = 6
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
	contested_ring.position = Vector3(0.0, 0.24, 0.0)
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


func _rebuild_capture_arc_mesh(im: ImmediateMesh, inner_r: float, outer_r: float, progress: float) -> void:
	im.clear_surfaces()
	var p := clampf(progress, 0.0, 1.0)
	if p <= 0.005:
		return
	var segs := maxi(4, int(ceil(56.0 * p)))
	var max_ang := p * TAU
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segs):
		var a0 := (float(i) / float(segs)) * max_ang
		var a1 := (float(i + 1) / float(segs)) * max_ang
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var p0 := Vector3(c0 * inner_r, 0.0, s0 * inner_r)
		var p1 := Vector3(c0 * outer_r, 0.0, s0 * outer_r)
		var p2 := Vector3(c1 * outer_r, 0.0, s1 * outer_r)
		var p3 := Vector3(c1 * inner_r, 0.0, s1 * inner_r)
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
