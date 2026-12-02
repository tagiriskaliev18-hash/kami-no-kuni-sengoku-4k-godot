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

const SHADER_TERRAIN := "res://shaders/terrain_4k_pom.gdshader"
const SHADER_WATER := "res://shaders/hokusai_water_4k.gdshader"
const SHADER_MASTER := "res://shaders/okami_comic_master.gdshader"
const SHADER_HULL := "res://shaders/hero_hull_outline.gdshader"
const SIM_BRIDGE_CS := "res://scripts/sim/SimBridge.cs"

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

const CYCLE_DURATION := 180.0
const MAX_GRASS_TOTAL := 40000
const GRASS_CHUNKS := 4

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
var _fireflies: GPUParticles3D
var _sakura_particles: GPUParticles3D
var _grass_chunks: Array[MultiMeshInstance3D] = []
var _grass_chunk_totals: Array[int] = []

# Day/Night state (0.0=Dawn, 0.25=Day, 0.55=Sunset, 0.80=Night)
var day_cycle_time: float = 45.0 # Starts bright morning/day unless start_at_night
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

# Visual pools (id -> Dictionary)
var _unit_pool: Dictionary = {}
var _bldg_pool: Dictionary = {}
var _animal_pool: Dictionary = {}
var _treasure_pool: Dictionary = {}

# Batched MultiMeshes
var _res_multimeshes: Dictionary = {} # nature_kind -> MultiMeshInstance3D
var _res_cap: Dictionary = {}
var _proj_mm: MultiMeshInstance3D
var _sel_ring_mm: MultiMeshInstance3D
var _hp_bar_mm: MultiMeshInstance3D

# Special Hero/Demon overlay meshes
var _mandala_mesh: TorusMesh
var _dome_mesh: SphereMesh
var _mandala_mat: StandardMaterial3D
var _dome_mat: StandardMaterial3D
var _possess_halo_mat: StandardMaterial3D

var _entities_root: Node3D
var _env_root: Node3D
var _last_sim_tick: int = -1
var _poll_accum: float = 0.0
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

	_build_shared_aura_assets()
	_init_sim_bridge()
	_build_lighting_and_sky()
	_build_terrain_4k()
	_build_hokusai_water()
	_build_landmarks_and_lanterns()
	_build_chunked_grass()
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
	if sim_bridge != null and sim_bridge.has_method("StopMatch"):
		sim_bridge.StopMatch()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_sim_time += dt
	_ripple_cooldown = maxf(0.0, _ripple_cooldown - dt)

	_update_day_night(dt)
	_poll_accum += dt
	if _poll_accum >= 0.038 or _last_sim_tick < 0:
		_poll_accum = 0.0
		_poll_and_sync_snapshot(dt)
	_cull_units_staggered()
	_interpolate_entities(dt)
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

	var grass_ratio: float = gs.get_grass_ratio()
	for i in range(_grass_chunks.size()):
		var mm := _grass_chunks[i].multimesh
		if mm != null:
			mm.visible_instance_count = int(round(float(_grass_chunk_totals[i]) * grass_ratio))

	if _sakura_particles != null:
		var count: int = gs.get_sakura_count()
		_sakura_particles.amount_ratio = clampf(float(count) / 10000.0, 0.05, 1.0)


func cycle_time_of_day() -> void:
	var norm := fmod(day_cycle_time / CYCLE_DURATION, 1.0)
	if norm < 0.18:
		day_cycle_time = CYCLE_DURATION * 0.28 # Day
	elif norm < 0.48:
		day_cycle_time = CYCLE_DURATION * 0.56 # Sunset
	elif norm < 0.72:
		day_cycle_time = CYCLE_DURATION * 0.82 # Night
	else:
		day_cycle_time = CYCLE_DURATION * 0.05 # Dawn
	_update_day_night(0.0)


func get_time_phase_name() -> String:
	return _last_phase_name


func _build_lighting_and_sky() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 20.0
	sky_mat.ground_bottom_color = Color(0.14, 0.19, 0.15)
	sky_mat.ground_horizon_color = Color(0.68, 0.72, 0.65)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.08
	env.tonemap_white = 1.12

	env.sdfgi_enabled = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.45
	env.sdfgi_bounce_feedback = 0.60
	env.sdfgi_use_occlusion = true

	env.ssao_enabled = true
	env.ssao_radius = 1.25
	env.ssao_intensity = 1.35
	env.ssil_enabled = true
	env.ssil_intensity = 0.80

	env.glow_enabled = true
	env.glow_intensity = 0.52
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 1.06

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0036
	env.volumetric_fog_anisotropy = 0.68
	env.volumetric_fog_length = 175.0

	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.05

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment4K"
	world_env.environment = env
	_env_root.add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "SunDirectionalLight"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.52
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 195.0
	sun.shadow_bias = 0.045
	sun.shadow_normal_bias = 1.45
	sun.light_volumetric_fog_energy = 1.85
	_env_root.add_child(sun)

	fill_light = DirectionalLight3D.new()
	fill_light.name = "SkyBounceFill"
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-36.0, -142.0, 0.0)
	_env_root.add_child(fill_light)


func _update_day_night(delta: float) -> void:
	if auto_day_cycle and delta > 0.0:
		var paused := bool(latest_snapshot.get("paused", false))
		if not paused:
			day_cycle_time = fmod(day_cycle_time + delta, CYCLE_DURATION)

	var t := fmod(day_cycle_time / CYCLE_DURATION, 1.0)
	# Smoothstep 4-phase weights (Dawn 0.0..0.18, Day 0.18..0.48, Sunset 0.48..0.72, Night 0.72..1.0)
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
		sun_col = Color(1.0, 0.64, 0.44).lerp(Color(1.0, 0.93, 0.78), k)
		sun_energy = lerpf(1.85, 2.45, k)
		sun_rot = Vector3(lerpf(-24.0, -52.0, k), lerpf(64.0, 38.0, k), 0.0)
		fill_col = Color(0.92, 0.70, 0.66).lerp(Color(0.58, 0.76, 0.96), k)
		fill_energy = lerpf(0.36, 0.44, k)
		sky_top = Color(0.40, 0.48, 0.76).lerp(Color(0.22, 0.56, 0.90), k)
		sky_hor = Color(1.0, 0.74, 0.64).lerp(Color(0.88, 0.90, 0.84), k)
		fog_col = Color(1.0, 0.82, 0.74).lerp(Color(0.95, 0.92, 0.82), k)
		fog_dens = lerpf(0.0062, 0.0032, k)
		water_ref = Color(0.88, 0.66, 0.70).lerp(Color(0.32, 0.64, 0.86), k)
		lantern_e = lerpf(1.8, 0.15, k)
		phase_name = "Рассвет (Сакура)"
	elif t < 0.48:
		var k := smoothstep(0.18, 0.48, t)
		sun_col = Color(1.0, 0.93, 0.78).lerp(Color(1.0, 0.84, 0.62), k)
		sun_energy = lerpf(2.45, 2.35, k)
		sun_rot = Vector3(lerpf(-52.0, -38.0, k), lerpf(38.0, -24.0, k), 0.0)
		fill_col = Color(0.58, 0.76, 0.96).lerp(Color(0.72, 0.68, 0.84), k)
		fill_energy = 0.42
		sky_top = Color(0.22, 0.56, 0.90).lerp(Color(0.28, 0.44, 0.74), k)
		sky_hor = Color(0.88, 0.90, 0.84).lerp(Color(0.96, 0.78, 0.56), k)
		fog_col = Color(0.95, 0.92, 0.82).lerp(Color(0.98, 0.80, 0.62), k)
		fog_dens = lerpf(0.0032, 0.0044, k)
		water_ref = Color(0.32, 0.64, 0.86).lerp(Color(0.68, 0.58, 0.52), k)
		lantern_e = lerpf(0.15, 0.6, k)
		phase_name = "День (Синсю)"
	elif t < 0.72:
		var k := smoothstep(0.48, 0.72, t)
		sun_col = Color(1.0, 0.48, 0.22).lerp(Color(0.56, 0.68, 0.96), k)
		sun_energy = lerpf(2.20, 0.92, k)
		sun_rot = Vector3(lerpf(-22.0, -48.0, k), lerpf(-66.0, 42.0, k), 0.0)
		fill_col = Color(0.76, 0.48, 0.66).lerp(Color(0.24, 0.34, 0.58), k)
		fill_energy = lerpf(0.36, 0.28, k)
		sky_top = Color(0.32, 0.20, 0.48).lerp(Color(0.05, 0.08, 0.18), k)
		sky_hor = Color(0.98, 0.50, 0.26).lerp(Color(0.14, 0.20, 0.36), k)
		fog_col = Color(0.98, 0.58, 0.38).lerp(Color(0.20, 0.28, 0.50), k)
		fog_dens = lerpf(0.0058, 0.0066, k)
		water_ref = Color(0.92, 0.46, 0.30).lerp(Color(0.16, 0.28, 0.52), k)
		lantern_e = lerpf(2.4, 4.6, k)
		phase_name = "Закат (Багряный Эдо)"
	else:
		var k := smoothstep(0.72, 1.0, t)
		sun_col = Color(0.56, 0.70, 0.98).lerp(Color(0.96, 0.62, 0.46), k)
		sun_energy = lerpf(0.92, 1.75, k)
		sun_rot = Vector3(lerpf(-48.0, -24.0, k), lerpf(42.0, 64.0, k), 0.0)
		fill_col = Color(0.24, 0.34, 0.58).lerp(Color(0.84, 0.66, 0.66), k)
		fill_energy = lerpf(0.28, 0.36, k)
		sky_top = Color(0.05, 0.08, 0.18).lerp(Color(0.38, 0.46, 0.74), k)
		sky_hor = Color(0.14, 0.20, 0.36).lerp(Color(0.96, 0.72, 0.62), k)
		fog_col = Color(0.20, 0.28, 0.50).lerp(Color(0.96, 0.80, 0.72), k)
		fog_dens = lerpf(0.0066, 0.0062, k)
		water_ref = Color(0.16, 0.28, 0.52).lerp(Color(0.84, 0.64, 0.68), k)
		lantern_e = lerpf(4.8, 1.8, k)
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

	for omni in _lantern_lights:
		if is_instance_valid(omni):
			omni.light_energy = lantern_e
			omni.visible = lantern_e > 0.35
	for lmat in _lantern_mats:
		if lmat != null:
			lmat.set_shader_parameter("emission_strength", 0.6 + lantern_e * 0.9)

	if _fireflies != null:
		_fireflies.emitting = lantern_e > 1.9
		_fireflies.visible = lantern_e > 1.5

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
	_env_root.add_child(terrain_mi)

	# Scenic mountain horizon skirt extending seamlessly from ±150m to ±235m
	_build_horizon_skirt(half, 235.0)


func _build_horizon_skirt(inner_half: float, outer_half: float) -> void:
	var segs := 64
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := [
		[Vector2(-inner_half, -inner_half), Vector2(inner_half, -inner_half), Vector2(0, -1)],
		[Vector2(inner_half, -inner_half), Vector2(inner_half, inner_half), Vector2(1, 0)],
		[Vector2(inner_half, inner_half), Vector2(-inner_half, inner_half), Vector2(0, 1)],
		[Vector2(-inner_half, inner_half), Vector2(-inner_half, -inner_half), Vector2(-1, 0)],
	]
	var depth := outer_half - inner_half
	for side in sides:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var out_dir: Vector2 = side[2]
		for i in range(segs):
			var t0 := float(i) / float(segs)
			var t1 := float(i + 1) / float(segs)
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var y0 := sample_terrain_height(p0.x, p0.y)
			var y1 := sample_terrain_height(p1.x, p1.y)

			var o0 := p0 + out_dir * depth
			var o1 := p1 + out_dir * depth
			# Push corner points diagonally outward so corners join cleanly
			o0.x = clampf(o0.x * (outer_half / inner_half if absf(out_dir.x) < 0.5 else 1.0), -outer_half, outer_half)
			o0.y = clampf(o0.y * (outer_half / inner_half if absf(out_dir.y) < 0.5 else 1.0), -outer_half, outer_half)
			o1.x = clampf(o1.x * (outer_half / inner_half if absf(out_dir.x) < 0.5 else 1.0), -outer_half, outer_half)
			o1.y = clampf(o1.y * (outer_half / inner_half if absf(out_dir.y) < 0.5 else 1.0), -outer_half, outer_half)

			var my0 := 11.0 + 9.0 * sin(o0.x * 0.035 + o0.y * 0.028) + 5.0 * cos(o0.x * 0.06 - o0.y * 0.05)
			var my1 := 11.0 + 9.0 * sin(o1.x * 0.035 + o1.y * 0.028) + 5.0 * cos(o1.x * 0.06 - o1.y * 0.05)

			var v0 := Vector3(p0.x, y0 - 0.15, p0.y)
			var v1 := Vector3(p1.x, y1 - 0.15, p1.y)
			var v2 := Vector3(o1.x, my1, o1.y)
			var v3 := Vector3(o0.x, my0, o0.y)

			st.set_uv(Vector2(t0, 0.0)); st.add_vertex(v0)
			st.set_uv(Vector2(t1, 0.0)); st.add_vertex(v1)
			st.set_uv(Vector2(t1, 1.0)); st.add_vertex(v2)

			st.set_uv(Vector2(t0, 0.0)); st.add_vertex(v0)
			st.set_uv(Vector2(t1, 1.0)); st.add_vertex(v2)
			st.set_uv(Vector2(t0, 1.0)); st.add_vertex(v3)

	st.generate_normals()
	var skirt := MeshInstance3D.new()
	skirt.name = "HorizonMountainSkirt"
	skirt.mesh = st.commit()
	var smat := _factory.make_comic_material(Color(0.24, 0.34, 0.44), false, Color.WHITE, false, 0.92, 0.02)
	skirt.material_override = smat
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_env_root.add_child(skirt)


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
	plane.size = Vector2(world_size, world_size)
	plane.subdivide_width = 76
	plane.subdivide_depth = 76

	water_mat = ShaderMaterial.new()
	water_mat.shader = load(SHADER_WATER) as Shader
	water_mat.set_shader_parameter("world_size", world_size)
	water_mat.set_shader_parameter("use_fog_map", true)
	water_mat.set_shader_parameter("fog_map", _fog_tex)
	water_mat.set_shader_parameter("fog_value_scale", 255.0)
	water_mat.set_shader_parameter("flow_direction", Vector2(0.7071, 0.7071))
	water_mat.set_shader_parameter("ripples", _ripples)

	var mi := MeshInstance3D.new()
	mi.name = "HokusaiWater4K"
	mi.mesh = plane
	mi.position = Vector3(0.0, 0.0, 0.0)
	mi.material_override = water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_env_root.add_child(mi)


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
		else:
			node = _make_procedural_torii(vermilion, lacquer)
		node.position = Vector3(tx, ty, tz)
		node.rotation.y = tang
		lm_root.add_child(node)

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
			root.add_child(inst)
	else:
		var glow_mat := _factory.make_comic_material(Color(1.0, 0.88, 0.62), false, Color.WHITE, false, 0.6, 0.0, Color(1.0, 0.64, 0.24), 1.8)
		_lantern_mats.append(glow_mat)

		var post := MeshInstance3D.new()
		var pc := CylinderMesh.new(); pc.top_radius = 0.16; pc.bottom_radius = 0.26; pc.height = 1.5
		post.mesh = pc; post.material_override = stone_mat; post.position = Vector3(0, 0.75, 0)
		root.add_child(post)

		var box := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.42, 0.48, 0.42)
		box.mesh = bm; box.material_override = glow_mat; box.position = Vector3(0, 1.72, 0)
		root.add_child(box)

	var omni := OmniLight3D.new()
	omni.position = Vector3(0, 1.8, 0)
	omni.light_color = Color(1.0, 0.66, 0.28)
	omni.omni_range = 16.0
	omni.omni_attenuation = 1.35
	omni.shadow_enabled = false # 4096px 4-cascade DirectionalLight handles world shadows cleanly at 60+ FPS
	root.add_child(omni)
	_lantern_lights.append(omni)
	return root


func _build_chunked_grass() -> void:
	var grass_root := Node3D.new()
	grass_root.name = "ChunkedGrass4K"
	_env_root.add_child(grass_root)

	# Crossed stylized grass blade tuft mesh (only 4 triangles per instance!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang_deg in [0.0, 60.0, 120.0]:
		var a := deg_to_rad(ang_deg)
		var dx := cos(a) * 0.16
		var dz := sin(a) * 0.16
		st.set_normal(Vector3(0, 1, 0))
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(Vector3(-dx, 0.0, -dz))
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(Vector3(dx, 0.0, dz))
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(Vector3(dx * 0.2, 0.56, dz * 0.2))
	var tuft_mesh := st.commit()

	var gmat := _factory.make_comic_material(Color(0.36, 0.68, 0.22), false, Color.WHITE, false, 0.85, 0.0)
	gmat.set_shader_parameter("wind_sway", true)
	gmat.set_shader_parameter("wind_amp", 0.14)
	gmat.set_shader_parameter("wind_speed", 2.4)
	gmat.set_shader_parameter("cavity_ink_strength", 0.25)
	gmat.set_shader_parameter("hatch_strength", 0.15)
	tuft_mesh.surface_set_material(0, gmat)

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

			var attempts := int(per_chunk_budget * 1.45)
			for _i in range(attempts):
				if transforms.size() >= per_chunk_budget:
					break
				var wx := rng.randf_range(x_min + 0.5, x_min + chunk_size - 0.5)
				var wz := rng.randf_range(z_min + 0.5, z_min + chunk_size - 0.5)
				var wy := sample_terrain_height(wx, wz)
				if wy < 0.35 or wy > 5.8:
					continue
				# Check biome_weights: keep grass off roads/sand
				var gx := clampi(int((wx + half) / world_size * float(grid_size)), 0, grid_size - 1)
				var gz := clampi(int((wz + half) / world_size * float(grid_size)), 0, grid_size - 1)
				var b_idx := (gz * grid_size + gx) * 4
				if b_idx + 3 < biome_weights.size():
					var w_grass := biome_weights[b_idx]
					var w_road := biome_weights[b_idx + 2]
					if w_grass < 110 or w_road > 65:
						continue
				var sc := rng.randf_range(0.65, 1.38)
				var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.25), sc))
				transforms.append(Transform3D(basis, Vector3(wx, wy - 0.04, wz)))
				# Occasional pink/gold wildflower tint
				var r_fl := rng.randf()
				if r_fl > 0.94:
					colors.append(Color(1.0, 0.72, 0.84))
				elif r_fl > 0.89:
					colors.append(Color(1.0, 0.88, 0.42))
				else:
					colors.append(Color(rng.randf_range(0.75, 1.1), rng.randf_range(0.88, 1.15), rng.randf_range(0.72, 1.0)))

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
			mmi.visibility_range_end = 82.0
			mmi.visibility_range_end_margin = 10.0
			grass_root.add_child(mmi)
			_grass_chunks.append(mmi)
			_grass_chunk_totals.append(transforms.size())


func _build_sakura_petals() -> void:
	_sakura_particles = GPUParticles3D.new()
	_sakura_particles.name = "SakuraPetals10K"
	_sakura_particles.amount = 10000
	_sakura_particles.lifetime = 11.0
	_sakura_particles.preprocess = 3.0
	_sakura_particles.visibility_aabb = AABB(Vector3(-155, -2, -155), Vector3(310, 42, 310))
	_sakura_particles.position = Vector3(0.0, 24.0, 0.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(135.0, 7.0, 135.0)
	pmat.direction = Vector3(0.85, -0.40, 0.35)
	pmat.spread = 32.0
	pmat.initial_velocity_min = 1.6
	pmat.initial_velocity_max = 3.8
	pmat.gravity = Vector3(0.55, -1.05, 0.25)
	pmat.turbulence_enabled = true
	pmat.turbulence_noise_strength = 1.4
	pmat.turbulence_noise_scale = 3.5
	pmat.angular_velocity_min = -180.0
	pmat.angular_velocity_max = 180.0
	pmat.scale_min = 0.70
	pmat.scale_max = 1.45
	pmat.color = Color(1.0, 0.76, 0.87)
	pmat.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pmat.collision_bounce = 0.28
	_sakura_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.26)
	var petal_sh := load("res://shaders/sakura_petal.gdshader") as Shader
	if petal_sh != null:
		var smat := ShaderMaterial.new()
		smat.shader = petal_sh
		quad.material = smat
	else:
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		dmat.albedo_color = Color(1.0, 0.78, 0.88)
		quad.material = dmat
	_sakura_particles.draw_pass_1 = quad
	_env_root.add_child(_sakura_particles)

	# Ground bounce collider for drifting sakura petals
	var col := GPUParticlesCollisionBox3D.new()
	col.name = "SakuraFloorCollision"
	col.size = Vector3(310.0, 1.0, 310.0)
	col.position = Vector3(0.0, -0.2, 0.0)
	_env_root.add_child(col)


func _build_night_fireflies() -> void:
	_fireflies = GPUParticles3D.new()
	_fireflies.name = "KaguraFireflies"
	_fireflies.amount = 650
	_fireflies.lifetime = 6.5
	_fireflies.visibility_aabb = AABB(Vector3(-140, 0, -140), Vector3(280, 16, 280))
	_fireflies.position = Vector3(0.0, 3.2, 0.0)
	_fireflies.emitting = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(120.0, 2.8, 120.0)
	pm.gravity = Vector3(0.0, 0.12, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.6
	pm.color = Color(1.0, 0.92, 0.42)
	_fireflies.process_material = pm

	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.albedo_color = Color(1.0, 0.94, 0.50)
	qm.emission_enabled = true
	qm.emission = Color(1.0, 0.86, 0.32)
	qm.emission_energy_multiplier = 4.2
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
					mmi_c.visibility_range_end = 72.0
					mmi_c.visibility_range_end_margin = 6.0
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
					mmi_f.visibility_range_begin = 72.0
					mmi_f.visibility_range_begin_margin = 6.0
					mmi_f.visibility_range_end = 215.0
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
			mmi.visibility_range_end = 145.0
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
				for s in range(src_mesh.get_surface_count()):
					var arrs := src_mesh.surface_get_arrays(s)
					if arrs.is_empty():
						continue
					var surf_idx := combined.get_surface_count()
					combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
					var mat := mi.get_active_material(s)
					if mat != null:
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

	# 2. Batched Selection Ground Rings MultiMesh
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 0.84
	rmesh.outer_radius = 1.0
	rmesh.rings = 20
	rmesh.ring_segments = 6
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.vertex_color_use_as_albedo = true
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.90, 0.42)
	rmat.emission_energy_multiplier = 2.0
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
	_sel_ring_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_sel_ring_mm)

	# 3. Batched Floating HP Bars MultiMesh
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(1.15, 0.12, 0.08)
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
	_hp_bar_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entities_root.add_child(_hp_bar_mm)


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


# =============================================================================
# 6. Lock-Free Snapshot Polling, Entity Sync & Runtime Gameplay Hooks
# =============================================================================

func _poll_and_sync_snapshot(delta: float) -> void:
	if sim_bridge == null:
		return

	var snap: Dictionary = sim_bridge.PollSnapshot()
	if snap.is_empty():
		return
	latest_snapshot = snap

	# Update local player Era for Villager Era1..4_Gear hook
	var lp := get_local_player_dict()
	if not lp.is_empty():
		_local_player_age = int(lp.get("age", 1))

	# Drain simulation events -> VFX & Japanese procedural Audio
	var events: Array = sim_bridge.GetEvents()
	if not events.is_empty() and vfx_manager != null:
		var sm := get_node_or_null("/root/SoundManager")
		vfx_manager.process_events(events, sm)

	# Sync persistent hero VFX (Lava Fissures & Descending Solar Suns)
	if vfx_manager != null:
		vfx_manager.sync_persistent(
			snap.get("lava_fissures", []),
			snap.get("solar_suns", []),
			Callable(self, "sample_terrain_height"),
			delta
		)

	# Update Fog-of-War GPU texture ONLY when fog_version changes
	var fog_ver: int = int(snap.get("fog_version", -1))
	if fog_ver != _last_fog_version:
		_last_fog_version = fog_ver
		var new_fog: PackedByteArray = sim_bridge.GetFogBytes(local_team)
		if new_fog.size() == grid_size * grid_size:
			fog_bytes = new_fog
			_fog_img.set_data(grid_size, grid_size, false, Image.FORMAT_R8, fog_bytes)
			_fog_tex.update(_fog_img)

	# Only rebuild visual pools when a new C# tick arrives (20 Hz), while interpolation runs at 60-144 FPS
	var sim_tick: int = int(snap.get("tick", -1))
	if sim_tick != _last_sim_tick:
		_last_sim_tick = sim_tick
		_sync_units(snap)
		_sync_buildings(snap)
		_sync_animals(snap)
		_sync_resources(snap)
		_sync_projectiles(snap)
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
			_unit_pool[uid] = rec
			var garrisoned_init := (fl & FLAG_GARRISONED) != 0
			var fog_ok := (team == local_team) or reveal_all or _is_world_pos_visible_fog(pos.x, pos.z)
			if not garrisoned_init and fog_ok and _dist_xz(pos, focus) <= 95.0:
				_materialize_unit_visual(rec)
		else:
			rec = _unit_pool[uid]

		var prev_pos: Vector3 = rec["target_pos"]
		rec["target_pos"] = pos
		rec["target_rot"] = rot
		rec["hp"] = hp
		rec["max_hp"] = max_hp
		rec["anim"] = anim_id
		rec["flags"] = fl
		rec["team"] = team
		rec["kind"] = kind

		var garrisoned := (fl & FLAG_GARRISONED) != 0
		rec["garrisoned"] = garrisoned
		var unode: Node3D = rec["node"]
		if garrisoned and unode != null:
			unode.visible = false

		# Spawn water wading ripple when moving across river fords / shallows
		if not garrisoned and unode != null and unode.visible and _ripple_cooldown <= 0.0 and pos.y <= 0.28 and pos.distance_squared_to(prev_pos) > 0.02:
			_spawn_water_ripple(pos.x, pos.z, 0.72)
			_ripple_cooldown = 0.22

		# Apply unit animation & runtime gameplay mesh/bone hooks (only if materialized)
		if unode != null:
			_apply_unit_runtime_hooks(rec, kind, anim_id, fl, team)

	# Despawn dead/removed units
	for uid in _unit_pool.keys():
		if not seen.has(uid):
			var dead_rec: Dictionary = _unit_pool[uid]
			var n: Node3D = dead_rec["node"]
			if n != null and is_instance_valid(n):
				n.queue_free()
			_unit_pool.erase(uid)


func _is_world_pos_visible_fog(wx: float, wz: float) -> bool:
	var n := grid_size
	if fog_bytes.size() != n * n:
		return true
	var half := world_size * 0.5
	var gx := clampi(int((wx + half) / world_size * float(n)), 0, n - 1)
	var gz := clampi(int((wz + half) / world_size * float(n)), 0, n - 1)
	return fog_bytes[gz * n + gx] >= 2


func _cull_units_staggered() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	var gs := get_node_or_null("/root/GameSettings")
	var reveal_all: bool = bool(gs.reveal_map) if gs != null else false

	var do_all := not _initial_cull_done
	_initial_cull_done = true
	var active_bucket := _cull_frame_idx
	_cull_frame_idx = (_cull_frame_idx + 1) & 3
	var spawns_left := 999 if do_all else 14

	for rec in _unit_pool.values():
		if not do_all and int(rec["cull_bucket"]) != active_bucket:
			continue
		spawns_left = _evaluate_unit_cull(rec, cam, cam_pos, reveal_all, spawns_left)

	for brec in _bldg_pool.values():
		if not do_all and int(brec["cull_bucket"]) != active_bucket:
			continue
		var bpos: Vector3 = brec["pos"]
		var bd := cam_pos.distance_to(bpos)
		var b_in_view := (bd < 132.0) and (bd < 34.0 or cam.is_position_in_frustum(bpos + Vector3(0.0, 2.5, 0.0)))
		var bnode: Node3D = brec["node"]
		if bnode == null:
			if b_in_view and spawns_left > 0:
				_materialize_building_visual(brec)
				spawns_left -= 1
				bnode = brec["node"]
		if bnode != null:
			bnode.visible = b_in_view

	for arec in _animal_pool.values():
		if not do_all and int(arec["cull_bucket"]) != active_bucket:
			continue
		var apos: Vector3 = arec["target_pos"]
		var ad := cam_pos.distance_to(apos)
		var avis := (ad < 110.0) and (ad < 26.0 or cam.is_position_in_frustum(apos + Vector3(0.0, 1.0, 0.0)))
		var anode: Node3D = arec["node"]
		if anode == null:
			if avis and spawns_left > 0:
				_materialize_animal_visual(arec)
				spawns_left -= 1
				anode = arec["node"]
		if anode == null:
			continue
		anode.visible = avis
		var sp_on := avis and ad < 38.0
		if sp_on != bool(arec["springs_active"]):
			arec["springs_active"] = sp_on
			for sb_var in arec["spring_sims"]:
				if is_instance_valid(sb_var):
					(sb_var as SpringBoneSimulator3D).active = sp_on
		var at: AnimationTree = arec["anim_tree"]
		var at_on := avis and ad < 62.0
		if at != null and at_on != bool(arec["tree_active"]):
			arec["tree_active"] = at_on
			at.active = at_on


func _evaluate_unit_cull(rec: Dictionary, cam: Camera3D, cam_pos: Vector3, reveal_all: bool, spawns_left: int = 14) -> int:
	var garrisoned: bool = bool(rec["garrisoned"])
	var pos: Vector3 = rec["target_pos"]
	var team: int = int(rec["team"])

	var fog_vis := (team == local_team) or reveal_all or _is_world_pos_visible_fog(pos.x, pos.z)
	var d := cam_pos.distance_to(pos)
	var in_view := (not garrisoned) and fog_vis and (d < 118.0) and (d < 26.0 or cam.is_position_in_frustum(pos + Vector3(0.0, 1.2, 0.0)))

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

	var spring_on := in_view and d < 38.0
	if spring_on != bool(rec["springs_active"]):
		rec["springs_active"] = spring_on
		for sb_var in rec["spring_sims"]:
			var sb: SpringBoneSimulator3D = sb_var
			if is_instance_valid(sb):
				sb.active = spring_on

	var atree: AnimationTree = rec["anim_tree"]
	var tree_on := in_view and d < 62.0
	if atree != null and tree_on != bool(rec["tree_active"]):
		rec["tree_active"] = tree_on
		atree.active = tree_on

	var ap: AnimationPlayer = rec["anim_player"]
	if ap != null:
		var should_pause := (not in_view) or (d >= 68.0)
		if should_pause != bool(rec["anim_paused"]):
			rec["anim_paused"] = should_pause
			if should_pause:
				if ap.is_playing():
					ap.pause()
			else:
				var anim_id: int = int(rec["anim"])
				var clip: String = ANIM_STATE_NAMES[anim_id] if anim_id >= 0 and anim_id < ANIM_STATE_NAMES.size() else "Idle"
				if ap.has_animation(clip):
					ap.play(clip, 0.10)
				elif ap.has_animation("Idle"):
					ap.play("Idle", 0.10)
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


func _apply_unit_lod_ranges(mi: MeshInstance3D, is_focal_star: bool, dropped_lod0: bool = false) -> void:
	var mn := mi.name
	if mn.ends_with("_LOD0"):
		mi.visibility_range_begin = 0.0
		mi.visibility_range_end = 26.0 if is_focal_star else 18.0
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 1.5 if is_focal_star else 1.2
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	elif mn.ends_with("_LOD1"):
		mi.visibility_range_begin = 0.0 if dropped_lod0 else (26.0 if is_focal_star else 18.0)
		mi.visibility_range_end = 56.0 if is_focal_star else 34.0
		mi.visibility_range_begin_margin = 0.0 if dropped_lod0 else (1.5 if is_focal_star else 1.2)
		mi.visibility_range_end_margin = 2.0 if is_focal_star else 1.8
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	elif mn.ends_with("_LOD2"):
		mi.visibility_range_begin = 56.0 if is_focal_star else 34.0
		mi.visibility_range_end = 120.0 if is_focal_star else 75.0
		mi.visibility_range_begin_margin = 2.0 if is_focal_star else 1.8
		mi.visibility_range_end_margin = 4.0 if is_focal_star else 3.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	elif mn.ends_with("_LOD3"):
		mi.visibility_range_begin = 120.0 if is_focal_star else 75.0
		mi.visibility_range_end = 360.0 if is_focal_star else 260.0
		mi.visibility_range_begin_margin = 4.0 if is_focal_star else 3.0
		mi.visibility_range_end_margin = 8.0 if is_focal_star else 6.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _create_unit_stub(uid: int, kind: int, team: int, pos: Vector3, rot: float) -> Dictionary:
	var meta: Dictionary = units_meta[kind] if kind >= 0 and kind < units_meta.size() else {}
	var rad: float = float(meta.get("radius", 0.5))
	var sc: float = float(meta.get("scale", 1.0))
	var is_focal_star: bool = kind in [8, 15, 16, 17, 18, 19, 20, 21, 22]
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
		"base_scale": sc,
		"radius": rad,
		"target_pos": pos,
		"target_rot": rot,
		"hp": float(meta.get("hp", 100.0)),
		"max_hp": float(meta.get("hp", 100.0)),
		"anim": 0,
		"last_anim": -1,
		"flags": 0,
		"mesh_surfaces": [],
		"spring_sims": [],
		"anim_player": null,
		"anim_tree": null,
		"skeleton": null,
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
	var drop_lod0: bool = (not is_focal_star) and gs != null and str(gs.mode) == "StressTest400"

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
					var shared_mat := _get_shared_team_material(smat, team, tcol)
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

	# Immediately initialize Villager gear, tools, carry props & Jorogumo spider parts on spawn
	# so villagers NEVER draw 5 overlapping tools + 4 overlapping Era hats!
	if kind == 0 or kind == 29 or kind == 25:
		for tkey in ["Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife", "Carry_Wood", "Carry_Ore", "Carry_Grain", "ricehat", "Era2_Gear", "Era3_Gear", "Era4_Gear"]:
			_set_hook_array_visible(hooks, tkey, false)
		_set_hook_array_visible(hooks, "Era1_Gear", true)
	elif kind == 19:
		_set_hook_array_visible(hooks, "Jorogumo_MaidenSkirt", true)
		_set_hook_array_visible(hooks, "Jorogumo_SpiderParts", false)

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

	rec["node"] = node
	rec["mesh_surfaces"] = mesh_surfaces
	rec["spring_sims"] = spring_sims
	rec["anim_player"] = anim_player
	rec["anim_tree"] = anim_tree
	rec["skeleton"] = skeleton
	rec["hooks"] = hooks
	rec["last_anim"] = -1
	rec["last_era"] = -1
	rec["last_tool"] = "__init__"
	rec["last_eyes"] = -1
	rec["demon_copy_applied"] = false
	rec["last_hull_mode"] = 0

	_apply_unit_runtime_hooks(rec, kind, int(rec["anim"]), int(rec["flags"]), team)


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


func _get_shared_team_material(base_mat: ShaderMaterial, team: int, tcol: Color) -> ShaderMaterial:
	if not bool(base_mat.get_shader_parameter("use_player_color")):
		return base_mat
	var key := "%d_%d" % [base_mat.get_instance_id(), team]
	if _team_mat_cache.has(key):
		return _team_mat_cache[key] as ShaderMaterial
	var dup := base_mat.duplicate() as ShaderMaterial
	dup.set_shader_parameter("u_player_color", tcol)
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
		if dup.next_pass is ShaderMaterial:
			var dh := dup.next_pass.duplicate() as ShaderMaterial
			dh.set_shader_parameter("highlight_mode", hull_mode)
			dup.next_pass = dh
		mi.set_surface_override_material(sidx, dup)


func _apply_unit_runtime_hooks(rec: Dictionary, kind: int, anim_id: int, fl: int, team: int) -> void:
	var node: Node3D = rec["node"]
	if node == null:
		return
	var hooks: Dictionary = rec["hooks"]

	# 1. Play NLA animation state via AnimationPlayer (only if not paused/culled!)
	if anim_id != int(rec["last_anim"]):
		rec["last_anim"] = anim_id
		if not bool(rec["anim_paused"]):
			var clip: String = ANIM_STATE_NAMES[anim_id] if anim_id >= 0 and anim_id < ANIM_STATE_NAMES.size() else "Idle"
			var ap: AnimationPlayer = rec["anim_player"]
			if ap != null:
				if ap.has_animation(clip):
					if ap.current_animation != clip:
						ap.play(clip, 0.14)
				elif ap.has_animation("Idle") and ap.current_animation != "Idle":
					ap.play("Idle", 0.18)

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

	# 5. Demon Jorogumo maiden <-> spider morph (ALL LOD0..LOD3 meshes) + 1.52x scale
	if kind == 19:
		var mutated := (fl & FLAG_JOROGUMO_MUTATED) != 0
		_set_hook_array_visible(hooks, "Jorogumo_MaidenSkirt", not mutated)
		_set_hook_array_visible(hooks, "Jorogumo_SpiderParts", mutated)
		var target_sc := float(rec["base_scale"]) * (1.52 if mutated else 1.0)
		node.scale = node.scale.lerp(Vector3.ONE * target_sc, 0.25)

	# 6. Villager Era1..4_Gear + ricehat (Era 2) + Tool_* + Carry_* across ALL LOD0..LOD3 meshes
	if kind == 0 or kind == 29 or kind == 25:
		var era := _local_player_age if team == local_team else 1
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

	# 8. Akuryo possession crimson halo on victim (created lazily only if possessed!)
	var possessed := (fl & FLAG_POSSESSED) != 0
	if possessed and not hooks.has("possess_halo"):
		var phalo := MeshInstance3D.new()
		phalo.name = "PossessHalo"
		phalo.mesh = _sel_ring_mm.multimesh.mesh if _sel_ring_mm != null else TorusMesh.new()
		phalo.material_override = _possess_halo_mat
		phalo.position = Vector3(0, 2.35, 0)
		phalo.scale = Vector3(0.52, 0.52, 0.52)
		node.add_child(phalo)
		hooks["possess_halo"] = phalo
	if hooks.has("possess_halo"):
		(hooks["possess_halo"] as Node3D).visible = possessed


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

		var rec: Dictionary
		if not _bldg_pool.has(bid):
			rec = _create_building_stub(bid, kind, team, pos, rot)
			_bldg_pool[bid] = rec
			if _dist_xz(pos, focus) <= 115.0:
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
		# Smooth construction rise-from-earth visual
		var y_scale := 1.0 if constructed else clampf(0.18 + prog * 0.82, 0.18, 1.0)
		node.scale = Vector3(1.0, y_scale, 1.0)
		node.position = pos
		node.rotation.y = rot

		# Highlight hull outline on selected/hovered building (lazy override!)
		var hull_mode := 0
		if selected_building_id == bid:
			hull_mode = 1 if team == local_team else 2
		elif hovered_entity_type == "building" and hovered_entity_id == bid:
			hull_mode = 3 if team == local_team else 4
		if hull_mode != int(rec["last_hull_mode"]):
			rec["last_hull_mode"] = hull_mode
			_apply_unit_material_override(rec, false, hull_mode)

	for bid in _bldg_pool.keys():
		if not seen.has(bid):
			var old: Node3D = _bldg_pool[bid]["node"]
			if old != null and is_instance_valid(old):
				old.queue_free()
			_bldg_pool.erase(bid)


func _create_building_stub(bid: int, kind: int, team: int, pos: Vector3, rot: float) -> Dictionary:
	var meta: Dictionary = buildings_meta[kind] if kind >= 0 and kind < buildings_meta.size() else {}
	var rad: float = float(meta.get("radius", 2.5))
	return {
		"id": bid,
		"node": null,
		"kind": kind,
		"team": team,
		"cull_bucket": bid & 3,
		"radius": rad,
		"pos": pos,
		"rot": rot,
		"hp": float(meta.get("hp", 1000.0)),
		"max_hp": float(meta.get("hp", 1000.0)),
		"progress": 1.0,
		"flags": 1,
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
	var meta: Dictionary = buildings_meta[kind] if kind >= 0 and kind < buildings_meta.size() else {}
	var mname: String = str(meta.get("model_name", "bldg_jp_house"))
	var tcol := get_team_color(team)

	var node := _factory.instantiate_building(mname, kind, tcol, rad)
	node.name = "Building_%d" % bid
	node.position = pos
	node.rotation.y = rot
	var fl: int = int(rec["flags"])
	var prog: float = float(rec["progress"])
	var constructed := (fl & 1) != 0
	var y_scale := 1.0 if constructed else clampf(0.18 + prog * 0.82, 0.18, 1.0)
	node.scale = Vector3(1.0, y_scale, 1.0)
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
			if mi.name.ends_with("_LOD3"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var scount := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()
			for s in range(scount):
				var mat := mi.get_active_material(s)
				if mat is ShaderMaterial:
					var smat := mat as ShaderMaterial
					var shared_mat := _get_shared_team_material(smat, team, tcol)
					if shared_mat != smat:
						mi.set_surface_override_material(s, shared_mat)
					mesh_surfaces.append([mi, s, shared_mat])
		elif cur is CollisionObject3D:
			cur.set_meta("entity_type", "building")
			cur.set_meta("entity_id", bid)
		for ch in cur.get_children():
			stack.append(ch)

	rec["node"] = node
	rec["gate_l"] = gate_l
	rec["gate_r"] = gate_r
	rec["mesh_surfaces"] = mesh_surfaces
	rec["last_hull_mode"] = 0


func _sync_animals(snap: Dictionary) -> void:
	var count: int = int(snap.get("animal_count", 0))
	var ids: PackedInt32Array = snap.get("animal_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("animal_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("animal_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("animal_rotations", PackedFloat32Array())
	var hps: PackedFloat32Array = snap.get("animal_hp", PackedFloat32Array())
	var max_hps: PackedFloat32Array = snap.get("animal_max_hp", PackedFloat32Array())

	var focus := _get_focus_world_pos()
	var seen: Dictionary = {}
	for i in range(count):
		var aid := ids[i]
		seen[aid] = true
		var pos := positions[i]
		var rot := rots[i]
		if not _animal_pool.has(aid):
			var arec := {
				"id": aid, "kind": kinds[i], "node": null,
				"target_pos": pos, "target_rot": rot,
				"hp": hps[i], "max_hp": maxf(1.0, max_hps[i]),
				"spring_sims": [], "anim_tree": null,
				"springs_active": false, "tree_active": false, "cull_bucket": aid & 3
			}
			_animal_pool[aid] = arec
			if _dist_xz(pos, focus) <= 92.0:
				_materialize_animal_visual(arec)
		else:
			var rec: Dictionary = _animal_pool[aid]
			rec["target_pos"] = pos
			rec["target_rot"] = rot
			rec["hp"] = hps[i]
			rec["max_hp"] = maxf(1.0, max_hps[i])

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
	var astack: Array[Node] = [node]
	while not astack.is_empty():
		var c: Node = astack.pop_back()
		if c is MeshInstance3D:
			_apply_unit_lod_ranges(c as MeshInstance3D, is_mythic)
		elif c is SpringBoneSimulator3D:
			(c as SpringBoneSimulator3D).active = false
			sp_sims.append(c)
		elif c is AnimationTree and atree == null:
			atree = c as AnimationTree
			atree.active = false
		for ch in c.get_children():
			astack.append(ch)
	_entities_root.add_child(node)
	rec["node"] = node
	rec["spring_sims"] = sp_sims
	rec["anim_tree"] = atree


func _sync_resources(snap: Dictionary) -> void:
	var count: int = int(snap.get("resource_count", 0))
	var kinds: PackedInt32Array = snap.get("res_kinds", PackedInt32Array())
	var positions: PackedVector3Array = snap.get("res_positions", PackedVector3Array())
	var rots: PackedFloat32Array = snap.get("res_rotations", PackedFloat32Array())
	var scales: PackedFloat32Array = snap.get("res_scales", PackedFloat32Array())
	var falls: PackedFloat32Array = snap.get("res_fall", PackedFloat32Array())

	var half := world_size * 0.5
	var inv_w := 1.0 / maxf(1.0, world_size)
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


func _sync_treasures(snap: Dictionary) -> void:
	var treas: Array = snap.get("treasures", [])
	var seen: Dictionary = {}
	for t in treas:
		var tid: int = int(t.get("id", -1))
		var claimed: bool = bool(t.get("claimed", false))
		if claimed:
			continue
		seen[tid] = true
		if not _treasure_pool.has(tid):
			var chest := MeshInstance3D.new()
			var bm := BoxMesh.new(); bm.size = Vector3(1.1, 0.75, 0.8)
			chest.mesh = bm
			chest.material_override = _factory.make_comic_material(Color(0.98, 0.78, 0.20), false, Color.WHITE, false, 0.28, 0.78, Color(1.0, 0.82, 0.26), 1.4)
			var pos: Vector3 = t.get("pos", Vector3.ZERO)
			chest.position = pos + Vector3(0, 0.38, 0)
			chest.rotation.y = float(t.get("rotation", 0.0))
			_entities_root.add_child(chest)
			_treasure_pool[tid] = chest

	for tid in _treasure_pool.keys():
		if not seen.has(tid):
			var n: Node3D = _treasure_pool[tid]
			if is_instance_valid(n):
				n.queue_free()
			_treasure_pool.erase(tid)


func _interpolate_entities(delta: float) -> void:
	var alpha := 1.0 - exp(-18.0 * delta)

	for rec in _unit_pool.values():
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		var kind: int = int(rec["kind"])
		var fl: int = int(rec["flags"])
		var anim_id: int = int(rec["anim"])
		var tgt_pos: Vector3 = rec["target_pos"]

		# Runtime vertical elevation & motion hooks
		if (fl & FLAG_FLYING) != 0:
			tgt_pos.y += 2.6 + 0.35 * sin(_sim_time * 3.8 + float(rec["id"]))
		elif kind == 18: # Akuryo floating bob
			tgt_pos.y += 0.55 + 0.25 * sin(_sim_time * 4.5 + float(rec["id"]))
		elif kind == 23 and anim_id == 16: # Terracotta Emerge rise
			tgt_pos.y -= 0.45

		node.position = node.position.lerp(tgt_pos, alpha)
		node.rotation.y = lerp_angle(node.rotation.y, float(rec["target_rot"]), alpha)

		# Banking roll for flying Shiro/Kansai & Akuryo
		if (fl & FLAG_FLYING) != 0 or kind == 18:
			var rot_diff := angle_difference(node.rotation.y, float(rec["target_rot"]))
			node.rotation.z = lerpf(node.rotation.z, clampf(-rot_diff * 0.6, -0.45, 0.45), alpha)
		else:
			node.rotation.z = lerpf(node.rotation.z, 0.0, alpha)

		# Hero Dzumamoto SolarHalo & OrbRing continuous spin
		var hooks: Dictionary = rec["hooks"]
		if kind == 16:
			if hooks.has("SolarHalo"):
				(hooks["SolarHalo"] as Node3D).rotate_z(delta * 1.4)
			if hooks.has("OrbRing"):
				(hooks["OrbRing"] as Node3D).rotate_y(delta * 2.2)
			if hooks.has("mandala") and (hooks["mandala"] as Node3D).visible:
				(hooks["mandala"] as Node3D).rotate_y(delta * 0.8)

		# Hero Onijutsu ForearmL & Jaw devour animation hook
		if kind == 15 and anim_id == 15: # CastDevour
			var chomp := 0.5 + 0.5 * sin(_sim_time * 14.0)
			if hooks.has("Jaw"):
				(hooks["Jaw"] as Node3D).rotation.x = chomp * 0.55
			if hooks.has("ForearmL"):
				(hooks["ForearmL"] as Node3D).rotation.x = -0.65 - chomp * 0.35

		# Demon Ondeko dance spin
		if kind == 20 and (fl & FLAG_ONDEKO_SPINNING) != 0:
			node.rotate_y(delta * 9.5)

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

	# Smooth Animal interpolation
	for rec in _animal_pool.values():
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		node.position = node.position.lerp(rec["target_pos"], alpha)
		node.rotation.y = lerp_angle(node.rotation.y, float(rec["target_rot"]), alpha)


func _update_selection_and_hp_overlays() -> void:
	if _sel_ring_mm == null or _hp_bar_mm == null:
		return
	var rmm := _sel_ring_mm.multimesh
	var hmm := _hp_bar_mm.multimesh
	var r_idx := 0
	var h_idx := 0

	var cam := get_viewport().get_camera_3d()
	var cam_yaw := cam.global_rotation.y if cam != null else 0.0
	var hp_basis := Basis(Vector3.UP, cam_yaw)

	for uid_var in _unit_pool.keys():
		var uid: int = int(uid_var)
		var rec: Dictionary = _unit_pool[uid]
		var node: Node3D = rec["node"]
		if node == null or not node.visible:
			continue
		var is_sel: bool = selected_unit_ids.has(uid)
		var is_hov: bool = hovered_entity_type == "unit" and hovered_entity_id == uid
		var hp: float = float(rec["hp"])
		var max_hp: float = float(rec["max_hp"])
		var ratio := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
		var rad: float = maxf(0.55, float(rec["radius"]) * 1.25)

		if (is_sel or is_hov) and r_idx < rmm.instance_count:
			var pos := node.position + Vector3(0, 0.14, 0)
			rmm.set_instance_transform(r_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(rad, 1.0, rad)), pos))
			var is_ally := int(rec["team"]) == local_team
			var rcol := Color(1.0, 0.86, 0.28) if (is_sel and is_ally) else (Color(1.0, 0.24, 0.18) if is_sel else Color(1.0, 0.96, 0.72))
			rmm.set_instance_color(r_idx, rcol)
			r_idx += 1

		if (is_sel or ratio < 0.99) and h_idx < hmm.instance_count:
			var hpos := node.position + Vector3(0, 2.55 * float(rec["base_scale"]), 0)
			hmm.set_instance_transform(h_idx, Transform3D(hp_basis.scaled(Vector3(maxf(0.08, ratio), 1.0, 1.0)), hpos))
			var hcol := Color(0.24, 0.92, 0.36) if ratio > 0.5 else (Color(0.98, 0.76, 0.16) if ratio > 0.25 else Color(0.95, 0.18, 0.16))
			hmm.set_instance_color(h_idx, hcol)
			h_idx += 1

	for bid_var in _bldg_pool.keys():
		var bid: int = int(bid_var)
		var rec: Dictionary = _bldg_pool[bid]
		var bnode: Node3D = rec["node"]
		if bnode == null or not bnode.visible:
			continue
		var is_sel: bool = (selected_building_id == bid)
		var is_hov: bool = hovered_entity_type == "building" and hovered_entity_id == bid
		var hp: float = float(rec["hp"])
		var max_hp: float = float(rec["max_hp"])
		var ratio := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
		var rad: float = maxf(1.5, float(rec["radius"]) * 1.15)
		var bpos: Vector3 = rec["pos"]

		if (is_sel or is_hov) and r_idx < rmm.instance_count:
			rmm.set_instance_transform(r_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(rad, 1.0, rad)), bpos + Vector3(0, 0.18, 0)))
			var is_ally := int(rec["team"]) == local_team
			rmm.set_instance_color(r_idx, Color(1.0, 0.86, 0.28) if is_ally else Color(1.0, 0.25, 0.18))
			r_idx += 1

		if (is_sel or ratio < 0.99) and h_idx < hmm.instance_count:
			hmm.set_instance_transform(h_idx, Transform3D(hp_basis.scaled(Vector3(maxf(0.12, ratio * 2.4), 1.4, 1.0)), bpos + Vector3(0, 5.2, 0)))
			var hcol := Color(0.24, 0.92, 0.36) if ratio > 0.5 else Color(0.95, 0.24, 0.18)
			hmm.set_instance_color(h_idx, hcol)
			h_idx += 1

	rmm.visible_instance_count = r_idx
	hmm.visible_instance_count = h_idx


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
