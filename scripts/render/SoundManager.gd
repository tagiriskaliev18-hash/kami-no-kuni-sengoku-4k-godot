extends Node

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Studio Orchestral & Foley Audio Engine
#   - Dual-deck crossfading Orchestral OGG BGM (Valley Peace <-> Sengoku Battle)
#   - 25 bespoke studio unit select/order cues + 36 acoustic/foley SFX
#   - Master bus AudioEffectLimiter + strict 4-voice combat polyphony cap
#   - Generous per-category cooldowns for StressTest400+ ear safety
# =============================================================================

const AUDIO_DIR := "res://assets/audio/"
const COMBAT_POOL_SIZE := 4
const UI_POOL_SIZE := 6

const BGM_MENU_PATH := AUDIO_DIR + "bgm_main_menu.ogg"
const BGM_PEACE_PATH := AUDIO_DIR + "bgm_valley_peace.ogg"
const BGM_BATTLE_PATH := AUDIO_DIR + "bgm_sengoku_battle.ogg"

const DEFAULT_MUSIC_VOL := 0.50
const SFX_MIX_SCALE := 0.65 # Keeps GameSettings default 0.85 * 0.65 ~= 0.55 warm mix

const BATTLE_WINDOW_MS := 6000
const BATTLE_TRIGGER_EVENTS := 2
const BATTLE_COOLDOWN_MS := 13000

const SFX_FILES := {
	"katana_clash_1": "sfx_katana_clash_1.wav",
	"katana_clash_2": "sfx_katana_clash_2.wav",
	"katana_clash_3": "sfx_katana_clash_3.wav",
	"iaido_crit": "sfx_iaido_crit.wav",
	"spear_thrust": "sfx_spear_thrust.wav",
	"armor_hit_1": "sfx_armor_hit_1.wav",
	"armor_hit_2": "sfx_armor_hit_2.wav",
	"bow_twang_1": "sfx_bow_twang_1.wav",
	"bow_twang_2": "sfx_bow_twang_2.wav",
	"teppo_crack_1": "sfx_teppo_crack_1.wav",
	"teppo_crack_2": "sfx_teppo_crack_2.wav",
	"ozutsu_cannon": "sfx_ozutsu_cannon.wav",
	"taiko_boom": "sfx_taiko_boom.wav",
	"koto_chime": "sfx_koto_chime.wav",
	"ui_click": "sfx_ui_click.wav",
	"thunder_strike": "sfx_thunder_strike.wav",
	"dragon_roar": "sfx_dragon_roar.wav",
	"brush_bloom": "sfx_brush_bloom.wav",
	"brush_gale": "sfx_brush_gale.wav",
	"brush_arm": "sfx_brush_arm.wav",
	"brush_sunrise": "sfx_brush_sunrise.wav",
	"horagai_ascension": "sfx_horagai_ascension.wav",
	"solar_orb_cast": "sfx_solar_orb_cast.wav",
	"solar_orb_impact": "sfx_solar_orb_impact.wav",
	"demon_summon": "sfx_demon_summon.wav",
	"demon_feast": "sfx_demon_feast.wav",
	"blood_slash": "sfx_blood_slash.wav",
	"footstep_earth": "sfx_footstep_earth.wav",
	"footstep_water": "sfx_footstep_water.wav",
	"hoof_gallop": "sfx_hoof_gallop.wav",
	"fire_crackle": "sfx_fire_crackle.wav",
	"wood_chop": "sfx_wood_chop.wav",
	"build_hammer": "sfx_build_hammer.wav",
	"mine_hit": "sfx_mine_hit.wav",
	"villager_hit": "sfx_villager_hit.wav",
	"demon_claw": "sfx_demon_claw.wav",
	"horse_neigh_1": "sfx_horse_neigh_1.wav",
	"horse_neigh_2": "sfx_horse_neigh_2.wav",
	# 25 x 3 = 75 Spoken Japanese Studio Unit Voice Lines
	"unit_villager_1": "units/sfx_unit_villager_1.wav",
	"unit_villager_2": "units/sfx_unit_villager_2.wav",
	"unit_villager_3": "units/sfx_unit_villager_3.wav",
	"unit_ashigaru_1": "units/sfx_unit_ashigaru_1.wav",
	"unit_ashigaru_2": "units/sfx_unit_ashigaru_2.wav",
	"unit_ashigaru_3": "units/sfx_unit_ashigaru_3.wav",
	"unit_samurai_1": "units/sfx_unit_samurai_1.wav",
	"unit_samurai_2": "units/sfx_unit_samurai_2.wav",
	"unit_samurai_3": "units/sfx_unit_samurai_3.wav",
	"unit_yumi_1": "units/sfx_unit_yumi_1.wav",
	"unit_yumi_2": "units/sfx_unit_yumi_2.wav",
	"unit_yumi_3": "units/sfx_unit_yumi_3.wav",
	"unit_cavalry_1": "units/sfx_unit_cavalry_1.wav",
	"unit_cavalry_2": "units/sfx_unit_cavalry_2.wav",
	"unit_cavalry_3": "units/sfx_unit_cavalry_3.wav",
	"unit_shinobi_1": "units/sfx_unit_shinobi_1.wav",
	"unit_shinobi_2": "units/sfx_unit_shinobi_2.wav",
	"unit_shinobi_3": "units/sfx_unit_shinobi_3.wav",
	"unit_sohei_1": "units/sfx_unit_sohei_1.wav",
	"unit_sohei_2": "units/sfx_unit_sohei_2.wav",
	"unit_sohei_3": "units/sfx_unit_sohei_3.wav",
	"unit_teppo_1": "units/sfx_unit_teppo_1.wav",
	"unit_teppo_2": "units/sfx_unit_teppo_2.wav",
	"unit_teppo_3": "units/sfx_unit_teppo_3.wav",
	"unit_daimyo_1": "units/sfx_unit_daimyo_1.wav",
	"unit_daimyo_2": "units/sfx_unit_daimyo_2.wav",
	"unit_daimyo_3": "units/sfx_unit_daimyo_3.wav",
	"unit_ozutsu_1": "units/sfx_unit_ozutsu_1.wav",
	"unit_ozutsu_2": "units/sfx_unit_ozutsu_2.wav",
	"unit_ozutsu_3": "units/sfx_unit_ozutsu_3.wav",
	"unit_oda_tanegashima_1": "units/sfx_unit_oda_tanegashima_1.wav",
	"unit_oda_tanegashima_2": "units/sfx_unit_oda_tanegashima_2.wav",
	"unit_oda_tanegashima_3": "units/sfx_unit_oda_tanegashima_3.wav",
	"unit_takeda_akazonae_1": "units/sfx_unit_takeda_akazonae_1.wav",
	"unit_takeda_akazonae_2": "units/sfx_unit_takeda_akazonae_2.wav",
	"unit_takeda_akazonae_3": "units/sfx_unit_takeda_akazonae_3.wav",
	"unit_tokugawa_hatamoto_1": "units/sfx_unit_tokugawa_hatamoto_1.wav",
	"unit_tokugawa_hatamoto_2": "units/sfx_unit_tokugawa_hatamoto_2.wav",
	"unit_tokugawa_hatamoto_3": "units/sfx_unit_tokugawa_hatamoto_3.wav",
	"unit_iga_jonin_1": "units/sfx_unit_iga_jonin_1.wav",
	"unit_iga_jonin_2": "units/sfx_unit_iga_jonin_2.wav",
	"unit_iga_jonin_3": "units/sfx_unit_iga_jonin_3.wav",
	"unit_uesugi_yamabushi_1": "units/sfx_unit_uesugi_yamabushi_1.wav",
	"unit_uesugi_yamabushi_2": "units/sfx_unit_uesugi_yamabushi_2.wav",
	"unit_uesugi_yamabushi_3": "units/sfx_unit_uesugi_yamabushi_3.wav",
	"unit_hero_onijutsu_1": "units/sfx_unit_hero_onijutsu_1.wav",
	"unit_hero_onijutsu_2": "units/sfx_unit_hero_onijutsu_2.wav",
	"unit_hero_onijutsu_3": "units/sfx_unit_hero_onijutsu_3.wav",
	"unit_hero_dzumamoto_1": "units/sfx_unit_hero_dzumamoto_1.wav",
	"unit_hero_dzumamoto_2": "units/sfx_unit_hero_dzumamoto_2.wav",
	"unit_hero_dzumamoto_3": "units/sfx_unit_hero_dzumamoto_3.wav",
	"unit_hero_shiro_1": "units/sfx_unit_hero_shiro_1.wav",
	"unit_hero_shiro_2": "units/sfx_unit_hero_shiro_2.wav",
	"unit_hero_shiro_3": "units/sfx_unit_hero_shiro_3.wav",
	"unit_demon_akuryo_1": "units/sfx_unit_demon_akuryo_1.wav",
	"unit_demon_akuryo_2": "units/sfx_unit_demon_akuryo_2.wav",
	"unit_demon_akuryo_3": "units/sfx_unit_demon_akuryo_3.wav",
	"unit_demon_jorogumo_1": "units/sfx_unit_demon_jorogumo_1.wav",
	"unit_demon_jorogumo_2": "units/sfx_unit_demon_jorogumo_2.wav",
	"unit_demon_jorogumo_3": "units/sfx_unit_demon_jorogumo_3.wav",
	"unit_demon_ondeko_1": "units/sfx_unit_demon_ondeko_1.wav",
	"unit_demon_ondeko_2": "units/sfx_unit_demon_ondeko_2.wav",
	"unit_demon_ondeko_3": "units/sfx_unit_demon_ondeko_3.wav",
	"unit_demon_suuiba_1": "units/sfx_unit_demon_suuiba_1.wav",
	"unit_demon_suuiba_2": "units/sfx_unit_demon_suuiba_2.wav",
	"unit_demon_suuiba_3": "units/sfx_unit_demon_suuiba_3.wav",
	"unit_kansai_dragon_1": "units/sfx_unit_kansai_dragon_1.wav",
	"unit_kansai_dragon_2": "units/sfx_unit_kansai_dragon_2.wav",
	"unit_kansai_dragon_3": "units/sfx_unit_kansai_dragon_3.wav",
	"unit_terracotta_1": "units/sfx_unit_terracotta_1.wav",
	"unit_terracotta_2": "units/sfx_unit_terracotta_2.wav",
	"unit_terracotta_3": "units/sfx_unit_terracotta_3.wav",
	"unit_bandit_1": "units/sfx_unit_bandit_1.wav",
	"unit_bandit_2": "units/sfx_unit_bandit_2.wav",
	"unit_bandit_3": "units/sfx_unit_bandit_3.wav",
	"sheep_bleat_1": "units/sfx_sheep_bleat_1.wav",
	"sheep_bleat_2": "units/sfx_sheep_bleat_2.wav",
	"sheep_bleat_3": "units/sfx_sheep_bleat_3.wav",
	# v1.2.4 Tanzen Water+Katana, Yukihime Frost Suite, Quiet Unit & Demon Monster Deaths
	"tanzen_water_slash_1": "sfx_tanzen_water_slash_1.wav",
	"tanzen_water_slash_2": "sfx_tanzen_water_slash_2.wav",
	"tanzen_water_slash_3": "sfx_tanzen_water_slash_3.wav",
	"yukihime_ice_slash_1": "sfx_yukihime_ice_slash_1.wav",
	"yukihime_ice_slash_2": "sfx_yukihime_ice_slash_2.wav",
	"yukihime_lance": "sfx_yukihime_lance.wav",
	"yukihime_ward": "sfx_yukihime_ward.wav",
	"yukihime_blizzard": "sfx_yukihime_blizzard.wav",
	"yukihime_zero": "sfx_yukihime_zero.wav",
	"unit_death_1": "sfx_unit_death_1.wav",
	"unit_death_2": "sfx_unit_death_2.wav",
	"unit_death_3": "sfx_unit_death_3.wav",
	"demon_death_1": "sfx_demon_death_1.wav",
	"demon_death_2": "sfx_demon_death_2.wav",
	"demon_death_3": "sfx_demon_death_3.wav",
}

const VARIATION_POOLS := {
	"katana_clash": ["katana_clash_1", "katana_clash_2", "katana_clash_3"],
	"armor_hit": ["armor_hit_1", "armor_hit_2"],
	"bow_twang": ["bow_twang_1", "bow_twang_2"],
	"teppo_crack": ["teppo_crack_1", "teppo_crack_2"],
	"horse_neigh": ["horse_neigh_1", "horse_neigh_2"],
	"sheep_bleat": ["sheep_bleat_1", "sheep_bleat_2", "sheep_bleat_3"],
	"tanzen_water_slash": ["tanzen_water_slash_1", "tanzen_water_slash_2", "tanzen_water_slash_3"],
	"yukihime_ice_slash": ["yukihime_ice_slash_1", "yukihime_ice_slash_2"],
	"unit_death": ["unit_death_1", "unit_death_2", "unit_death_3"],
	"demon_death": ["demon_death_1", "demon_death_2", "demon_death_3"],
}

const UNIT_VOICE_POOLS := {
	"unit_villager": ["unit_villager_1", "unit_villager_2", "unit_villager_3"],
	"unit_ashigaru": ["unit_ashigaru_1", "unit_ashigaru_2", "unit_ashigaru_3"],
	"unit_samurai": ["unit_samurai_1", "unit_samurai_2", "unit_samurai_3"],
	"unit_yumi": ["unit_yumi_1", "unit_yumi_2", "unit_yumi_3"],
	"unit_cavalry": ["unit_cavalry_1", "unit_cavalry_2", "unit_cavalry_3"],
	"unit_shinobi": ["unit_shinobi_1", "unit_shinobi_2", "unit_shinobi_3"],
	"unit_sohei": ["unit_sohei_1", "unit_sohei_2", "unit_sohei_3"],
	"unit_teppo": ["unit_teppo_1", "unit_teppo_2", "unit_teppo_3"],
	"unit_daimyo": ["unit_daimyo_1", "unit_daimyo_2", "unit_daimyo_3"],
	"unit_ozutsu": ["unit_ozutsu_1", "unit_ozutsu_2", "unit_ozutsu_3"],
	"unit_oda_tanegashima": ["unit_oda_tanegashima_1", "unit_oda_tanegashima_2", "unit_oda_tanegashima_3"],
	"unit_takeda_akazonae": ["unit_takeda_akazonae_1", "unit_takeda_akazonae_2", "unit_takeda_akazonae_3"],
	"unit_tokugawa_hatamoto": ["unit_tokugawa_hatamoto_1", "unit_tokugawa_hatamoto_2", "unit_tokugawa_hatamoto_3"],
	"unit_iga_jonin": ["unit_iga_jonin_1", "unit_iga_jonin_2", "unit_iga_jonin_3"],
	"unit_uesugi_yamabushi": ["unit_uesugi_yamabushi_1", "unit_uesugi_yamabushi_2", "unit_uesugi_yamabushi_3"],
	"unit_hero_onijutsu": ["unit_hero_onijutsu_1", "unit_hero_onijutsu_2", "unit_hero_onijutsu_3"],
	"unit_hero_dzumamoto": ["unit_hero_dzumamoto_1", "unit_hero_dzumamoto_2", "unit_hero_dzumamoto_3"],
	"unit_hero_shiro": ["unit_hero_shiro_1", "unit_hero_shiro_2", "unit_hero_shiro_3"],
	"unit_hero_tanzen": ["unit_samurai_1", "unit_samurai_2", "unit_samurai_3"],
	"unit_hero_yukihime": ["unit_hero_dzumamoto_1", "unit_hero_dzumamoto_2", "unit_hero_dzumamoto_3"],
	"unit_ram_bomb_cart": ["sheep_bleat_1", "sheep_bleat_2", "sheep_bleat_3"],
	"unit_demon_akuryo": ["unit_demon_akuryo_1", "unit_demon_akuryo_2", "unit_demon_akuryo_3"],
	"unit_demon_jorogumo": ["unit_demon_jorogumo_1", "unit_demon_jorogumo_2", "unit_demon_jorogumo_3"],
	"unit_demon_ondeko": ["unit_demon_ondeko_1", "unit_demon_ondeko_2", "unit_demon_ondeko_3"],
	"unit_demon_suuiba": ["unit_demon_suuiba_1", "unit_demon_suuiba_2", "unit_demon_suuiba_3"],
	"unit_kansai_dragon": ["unit_kansai_dragon_1", "unit_kansai_dragon_2", "unit_kansai_dragon_3"],
	"unit_terracotta": ["unit_terracotta_1", "unit_terracotta_2", "unit_terracotta_3"],
	"unit_bandit": ["unit_bandit_1", "unit_bandit_2", "unit_bandit_3"],
}

const CUE_ALIASES := {
	"demon_feast_crunch": "demon_feast",
}

# Category cooldowns (ms) + routing metadata
const CATEGORY_COOLDOWNS_MS := {
	"melee_hit": 320,
	"melee_flesh": 360,
	"melee_armor": 360,
	"horse_neigh": 900,
	"bow_twang": 280,
	"teppo_crack": 300,
	"footsteps": 380,
	"demon_feast": 420,
	"gather": 280,
	"ozutsu": 280,
	"ui": 55,
	"unit_select": 450,
	"unit_order": 550,
	"brush_arm": 45,
	"brush_sunrise": 450,
	"horagai_ascension": 1800,
	"solar_orb": 180,
	"hero_water": 180,
	"hero_frost": 180,
	"unit_death": 360,
	"stinger": 180,
}

var _streams: Dictionary = {}
var _bgm_menu_stream: AudioStream = null
var _bgm_peace_stream: AudioStream = null
var _bgm_battle_stream: AudioStream = null

var _bgm_menu_player: AudioStreamPlayer = null
var _bgm_peace_player: AudioStreamPlayer = null
var _bgm_battle_player: AudioStreamPlayer = null
var _combat_players: Array[AudioStreamPlayer] = []
var _ui_players: Array[AudioStreamPlayer] = []
var _ui_cursor: int = 0

var _last_category_msec: Dictionary = {}
var _last_cue_msec: Dictionary = {}
var _last_variant_idx: Dictionary = {}
var _audio_available: bool = true

var _bgm_bus_name: String = "Master"
var _sfx_bus_name: String = "Master"
var _bgm_fade_in: float = 0.0
var _menu_blend: float = 1.0
var _battle_blend: float = 0.0
var _in_battle_music: bool = false
var _last_combat_msec: int = 0
var _combat_timestamps: Array[int] = []
var _last_scene_id: int = 0
var _force_peace_menu: bool = true


func _ready() -> void:
	var driver := AudioServer.get_driver_name()
	_audio_available = not driver.is_empty()

	_setup_audio_buses_and_limiter()
	_setup_bgm_decks()
	_setup_sfx_pools()
	_load_all_streams()
	_start_peace_bgm()

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_signal("audio_settings_changed"):
		gs.audio_settings_changed.connect(_sync_volume)
	_sync_volume()


func _exit_tree() -> void:
	for p in [_bgm_menu_player, _bgm_peace_player, _bgm_battle_player]:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _combat_players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _ui_players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	_streams.clear()
	_bgm_menu_stream = null
	_bgm_peace_stream = null
	_bgm_battle_stream = null


func _process(delta: float) -> void:
	if not _audio_available:
		return

	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		var sid := tree.current_scene.get_instance_id()
		if sid != _last_scene_id:
			_last_scene_id = sid
			var sname := tree.current_scene.name.to_lower()
			var sfile := tree.current_scene.scene_file_path.to_lower()
			_force_peace_menu = ("main_menu" in sfile) or ("mainmenu" in sname) or ("loading" in sfile) or ("loading" in sname)
			if _force_peace_menu:
				_in_battle_music = false
				_combat_timestamps.clear()

	if _bgm_fade_in < 1.0:
		_bgm_fade_in = minf(1.0, _bgm_fade_in + delta / 1.5)

	var target_menu := 1.0 if _force_peace_menu else 0.0
	if _menu_blend < target_menu:
		_menu_blend = minf(target_menu, _menu_blend + delta / 1.6)
	elif _menu_blend > target_menu:
		_menu_blend = maxf(target_menu, _menu_blend - delta / 1.8)

	var now := Time.get_ticks_msec()
	if _in_battle_music and (now - _last_combat_msec > BATTLE_COOLDOWN_MS):
		_in_battle_music = false

	var target_blend := 1.0 if (_in_battle_music and not _force_peace_menu) else 0.0
	if _battle_blend < target_blend:
		_battle_blend = minf(target_blend, _battle_blend + delta / 1.35)
	elif _battle_blend > target_blend:
		_battle_blend = maxf(target_blend, _battle_blend - delta / 4.2)

	_apply_bgm_deck_mix()


func _setup_audio_buses_and_limiter() -> void:
	# Install Master soft limiter so 400+ units can NEVER clip or blast ears
	var has_limiter := false
	for i in range(AudioServer.get_bus_effect_count(0)):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			has_limiter = true
			break
	if not has_limiter:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -2.0
		limiter.threshold_db = -8.0
		limiter.soft_clip_db = 2.0
		limiter.soft_clip_ratio = 10.0
		AudioServer.add_bus_effect(0, limiter, 0)

	if AudioServer.get_bus_index("BGM") < 0:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "BGM")
		AudioServer.set_bus_send(idx, "Master")
	if AudioServer.get_bus_index("SFX") < 0:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")

	_bgm_bus_name = "BGM" if AudioServer.get_bus_index("BGM") >= 0 else "Master"
	_sfx_bus_name = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"


func _setup_bgm_decks() -> void:
	_bgm_menu_player = AudioStreamPlayer.new()
	_bgm_menu_player.name = "BgmMenuDeck"
	_bgm_menu_player.bus = _bgm_bus_name
	_bgm_menu_player.volume_db = -60.0
	add_child(_bgm_menu_player)

	_bgm_peace_player = AudioStreamPlayer.new()
	_bgm_peace_player.name = "BgmPeaceDeck"
	_bgm_peace_player.bus = _bgm_bus_name
	_bgm_peace_player.volume_db = -80.0
	add_child(_bgm_peace_player)

	_bgm_battle_player = AudioStreamPlayer.new()
	_bgm_battle_player.name = "BgmBattleDeck"
	_bgm_battle_player.bus = _bgm_bus_name
	_bgm_battle_player.volume_db = -80.0
	add_child(_bgm_battle_player)


func _setup_sfx_pools() -> void:
	for i in range(COMBAT_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "CombatVoice_%d" % i
		p.bus = _sfx_bus_name
		add_child(p)
		_combat_players.append(p)

	for i in range(UI_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "UiStingerVoice_%d" % i
		p.bus = _sfx_bus_name
		add_child(p)
		_ui_players.append(p)


func _load_audio_stream(res_path: String, enable_loop: bool = false) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(res_path):
		stream = ResourceLoader.load(res_path) as AudioStream
	else:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			if res_path.to_lower().ends_with(".ogg"):
				stream = AudioStreamOggVorbis.load_from_file(abs_path)
			else:
				stream = AudioStreamWAV.load_from_file(abs_path)

	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = enable_loop
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if enable_loop:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var total_samples := int(round(wav.get_length() * float(wav.mix_rate)))
			if total_samples > 0:
				wav.loop_end = total_samples
	return stream


func _load_all_streams() -> void:
	_bgm_menu_stream = _load_audio_stream(BGM_MENU_PATH, true)
	_bgm_peace_stream = _load_audio_stream(BGM_PEACE_PATH, true)
	_bgm_battle_stream = _load_audio_stream(BGM_BATTLE_PATH, true)

	for key in SFX_FILES.keys():
		var file_name: String = str(SFX_FILES[key])
		var st := _load_audio_stream(AUDIO_DIR + file_name, false)
		if st != null:
			_streams[key] = st


func _start_peace_bgm() -> void:
	if not _audio_available:
		return
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		var sname := tree.current_scene.name.to_lower()
		var sfile := tree.current_scene.scene_file_path.to_lower()
		_force_peace_menu = ("main_menu" in sfile) or ("mainmenu" in sname) or ("loading" in sfile) or ("loading" in sname)
		_menu_blend = 1.0 if _force_peace_menu else 0.0
	if _bgm_menu_stream != null and _bgm_menu_player != null:
		_bgm_menu_player.stream = _bgm_menu_stream
		if _force_peace_menu:
			_bgm_menu_player.play()
	if _bgm_peace_stream != null and _bgm_peace_player != null:
		_bgm_peace_player.stream = _bgm_peace_stream
		if not _force_peace_menu:
			_bgm_peace_player.play()
	if _bgm_battle_stream != null and _bgm_battle_player != null:
		_bgm_battle_player.stream = _bgm_battle_stream
	_apply_bgm_deck_mix()


func _apply_bgm_deck_mix() -> void:
	if _bgm_peace_player == null or _bgm_battle_player == null:
		return
	var menu_lin := sin(_menu_blend * PI * 0.5) * _bgm_fade_in if _bgm_menu_stream != null else 0.0
	var game_weight := cos(_menu_blend * PI * 0.5) if _bgm_menu_stream != null else 1.0
	var peace_lin := cos(_battle_blend * PI * 0.5) * game_weight * _bgm_fade_in
	var battle_lin := sin(_battle_blend * PI * 0.5) * game_weight * _bgm_fade_in

	if _bgm_menu_player != null:
		_bgm_menu_player.volume_db = linear_to_db(maxf(menu_lin, 0.0001)) - 1.5 if menu_lin > 0.002 else -80.0
		if _bgm_menu_stream != null:
			if menu_lin > 0.004 and not _bgm_menu_player.playing:
				_bgm_menu_player.play()
			elif menu_lin <= 0.001 and _bgm_menu_player.playing:
				_bgm_menu_player.stop()

	_bgm_peace_player.volume_db = linear_to_db(maxf(peace_lin, 0.0001)) - 2.2 if peace_lin > 0.002 else -80.0
	_bgm_battle_player.volume_db = linear_to_db(maxf(battle_lin, 0.0001)) - 0.5 if battle_lin > 0.002 else -80.0

	if _bgm_peace_stream != null:
		if peace_lin > 0.004 and not _bgm_peace_player.playing:
			_bgm_peace_player.play()
		elif peace_lin <= 0.001 and _bgm_peace_player.playing:
			_bgm_peace_player.stop()
	if _bgm_battle_stream != null:
		if battle_lin > 0.002 and not _bgm_battle_player.playing:
			_bgm_battle_player.play()
		elif battle_lin <= 0.001 and _bgm_battle_player.playing:
			_bgm_battle_player.stop()


func _sync_volume() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	var muted := bool(gs.muted)
	var master_lin: float = 0.0 if muted else clampf(float(gs.master_volume), 0.0, 1.0)
	var sfx_raw: float = clampf(float(gs.sfx_volume), 0.0, 1.0)
	var sfx_lin: float = 0.0 if muted else clampf(sfx_raw * SFX_MIX_SCALE, 0.0, 1.0)
	var mv_var: Variant = gs.get("music_volume")
	var music_raw: float = DEFAULT_MUSIC_VOL if mv_var == null else clampf(float(mv_var), 0.0, 1.0)
	var music_lin: float = 0.0 if muted else music_raw

	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_lin, 0.0001)) if master_lin > 0.001 else -80.0)
	AudioServer.set_bus_mute(0, muted)

	var bgm_idx := AudioServer.get_bus_index(_bgm_bus_name)
	if bgm_idx > 0:
		AudioServer.set_bus_volume_db(bgm_idx, linear_to_db(maxf(music_lin, 0.0001)) if music_lin > 0.001 else -80.0)
		AudioServer.set_bus_mute(bgm_idx, muted)

	var sfx_idx := AudioServer.get_bus_index(_sfx_bus_name)
	if sfx_idx > 0:
		AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(maxf(sfx_lin, 0.0001)) if sfx_lin > 0.001 else -80.0)
		AudioServer.set_bus_mute(sfx_idx, muted)


func set_music_state(state: String) -> void:
	if state == "battle":
		_force_peace_menu = false
		_in_battle_music = true
		_last_combat_msec = Time.get_ticks_msec()
	else:
		_in_battle_music = false
		_combat_timestamps.clear()


func notify_combat_event(weight: int = 1) -> void:
	if _force_peace_menu:
		return
	var now := Time.get_ticks_msec()
	_last_combat_msec = now
	for _i in range(maxi(1, weight)):
		_combat_timestamps.append(now)
	while not _combat_timestamps.is_empty() and (now - _combat_timestamps[0] > BATTLE_WINDOW_MS):
		_combat_timestamps.remove_at(0)
	if _combat_timestamps.size() >= BATTLE_TRIGGER_EVENTS:
		_in_battle_music = true


func get_loaded_stream_count() -> int:
	var count := _streams.size()
	if _bgm_menu_stream != null:
		count += 1
	if _bgm_peace_stream != null:
		count += 1
	if _bgm_battle_stream != null:
		count += 1
	return count


func get_missing_streams() -> Array[String]:
	var missing: Array[String] = []
	if _bgm_menu_stream == null:
		missing.append("bgm_main_menu.ogg")
	if _bgm_peace_stream == null:
		missing.append("bgm_valley_peace.ogg")
	if _bgm_battle_stream == null:
		missing.append("bgm_sengoku_battle.ogg")
	for key in SFX_FILES.keys():
		if not _streams.has(key):
			missing.append(str(SFX_FILES[key]))
	return missing


func _cue_category(base_cue: String) -> String:
	if base_cue.begins_with("unit_"):
		if base_cue.begins_with("unit_death"):
			return "unit_death"
		return "unit_select"
	match base_cue:
		"katana_clash", "katana_clash_1", "katana_clash_2", "katana_clash_3", \
		"villager_hit", "spear_thrust", "demon_claw", "iaido_crit":
			return "melee_hit"
		"tanzen_water_slash", "tanzen_water_slash_1", "tanzen_water_slash_2", "tanzen_water_slash_3":
			return "hero_water"
		"yukihime_ice_slash", "yukihime_ice_slash_1", "yukihime_ice_slash_2", \
		"yukihime_lance", "yukihime_ward", "yukihime_blizzard", "yukihime_zero":
			return "hero_frost"
		"demon_death", "demon_death_1", "demon_death_2", "demon_death_3":
			return "unit_death"
		"blood_slash":
			return "melee_flesh"
		"armor_hit", "armor_hit_1", "armor_hit_2":
			return "melee_armor"
		"horse_neigh", "horse_neigh_1", "horse_neigh_2":
			return "horse_neigh"
		"bow_twang", "bow_twang_1", "bow_twang_2":
			return "bow_twang"
		"teppo_crack", "teppo_crack_1", "teppo_crack_2":
			return "teppo_crack"
		"footstep_earth", "footstep_water", "hoof_gallop":
			return "footsteps"
		"demon_feast", "demon_feast_crunch":
			return "demon_feast"
		"wood_chop", "build_hammer", "mine_hit", "fire_crackle":
			return "gather"
		"ozutsu_cannon":
			return "ozutsu"
		"ui_click":
			return "ui"
		"brush_arm":
			return "brush_arm"
		"brush_sunrise":
			return "brush_sunrise"
		"horagai_ascension":
			return "horagai_ascension"
		"solar_orb_cast", "solar_orb_impact":
			return "solar_orb"
		_:
			return "stinger"


func _is_ui_or_stinger_category(cat: String) -> bool:
	return cat in ["ui", "unit_select", "unit_order", "brush_arm", "brush_sunrise", "horagai_ascension", "solar_orb", "hero_water", "hero_frost", "stinger"]


func _resolve_cue_key(cue_name: String) -> String:
	var resolved: String = str(CUE_ALIASES.get(cue_name, cue_name))
	var pool: Array = []
	if UNIT_VOICE_POOLS.has(resolved):
		pool = UNIT_VOICE_POOLS[resolved]
	elif VARIATION_POOLS.has(resolved):
		pool = VARIATION_POOLS[resolved]
	if pool.size() > 1:
		var prev_idx: int = int(_last_variant_idx.get(resolved, -1))
		var idx := randi() % pool.size()
		if idx == prev_idx:
			idx = (idx + 1) % pool.size()
		_last_variant_idx[resolved] = idx
		return str(pool[idx])
	elif pool.size() == 1:
		return str(pool[0])
	return resolved


func _unit_cue_for_kind(unit_kind: int) -> String:
	match unit_kind:
		0, 25, 27, 29:
			return "unit_villager"
		1:
			return "unit_ashigaru"
		2, 24:
			return "unit_samurai"
		3:
			return "unit_yumi"
		4, 28:
			return "unit_cavalry"
		5:
			return "unit_shinobi"
		6:
			return "unit_sohei"
		7:
			return "unit_teppo"
		8:
			return "unit_daimyo"
		9:
			return "unit_ozutsu"
		10:
			return "unit_oda_tanegashima"
		11:
			return "unit_takeda_akazonae"
		12:
			return "unit_tokugawa_hatamoto"
		13:
			return "unit_iga_jonin"
		14:
			return "unit_uesugi_yamabushi"
		15:
			return "unit_hero_onijutsu"
		16:
			return "unit_hero_dzumamoto"
		17:
			return "unit_hero_shiro"
		18:
			return "unit_demon_akuryo"
		19:
			return "unit_demon_jorogumo"
		20:
			return "unit_demon_ondeko"
		21:
			return "unit_demon_suuiba"
		22:
			return "unit_kansai_dragon"
		23:
			return "unit_terracotta"
		26:
			return "unit_bandit"
		30:
			return "unit_hero_tanzen"
		31:
			return "unit_hero_yukihime"
		32:
			return "unit_ram_bomb_cart"
		_:
			return "unit_samurai"


func play_unit_select(unit_kind: int) -> void:
	var cue := _unit_cue_for_kind(unit_kind)
	_play_with_category(cue, "unit_select", -5.0, 0.02, 450, 1.0)


func play_unit_order(unit_kind: int) -> void:
	var cue := _unit_cue_for_kind(unit_kind)
	_play_with_category(cue, "unit_order", -6.5, 0.02, 550, 1.0)


func play(cue_name: String, volume_db: float = 0.0, pitch_jitter: float = 0.06, min_interval_ms: int = 55) -> void:
	if cue_name == "order_ack":
		return
	var cat := _cue_category(cue_name)
	_play_with_category(cue_name, cat, volume_db, pitch_jitter, min_interval_ms, 1.0)


func _play_with_category(
	cue_name: String,
	cat: String,
	volume_db: float,
	pitch_jitter: float,
	min_interval_ms: int,
	base_pitch: float
) -> void:
	if not _audio_available:
		return
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and bool(gs.muted):
		return

	var cat_min_ms: int = int(CATEGORY_COOLDOWNS_MS.get(cat, min_interval_ms))
	var eff_interval := maxi(min_interval_ms, cat_min_ms)
	var now := Time.get_ticks_msec()

	var prev_cat: int = int(_last_category_msec.get(cat, -100000))
	if now - prev_cat < eff_interval:
		return

	var prev_cue: int = int(_last_cue_msec.get(cue_name, -100000))
	if now - prev_cue < eff_interval:
		return

	var key := _resolve_cue_key(cue_name)
	if not _streams.has(key):
		return

	var player: AudioStreamPlayer = null
	var eff_vol_db := volume_db
	if _is_ui_or_stinger_category(cat):
		player = _ui_players[_ui_cursor]
		_ui_cursor = (_ui_cursor + 1) % UI_POOL_SIZE
		eff_vol_db = clampf(volume_db, -28.0, -2.0)
	else:
		# Strict hard polyphony cap: at most COMBAT_POOL_SIZE (4) simultaneous combat voices!
		for cp in _combat_players:
			if not cp.playing:
				player = cp
				break
		if player == null:
			return
		var max_db := -7.5 if cat == "ozutsu" else (-8.5 if cat == "horse_neigh" else -10.5)
		eff_vol_db = clampf(volume_db, -26.0, max_db)

	_last_category_msec[cat] = now
	_last_cue_msec[cue_name] = now

	player.stream = _streams[key] as AudioStream
	player.volume_db = eff_vol_db
	player.pitch_scale = base_pitch + randf_range(-pitch_jitter, pitch_jitter)
	player.play()


func play_brush_arm() -> void:
	play("brush_arm", -9.5, 0.04, 45)


func on_sim_event(ev_type: String, detail: String = "") -> void:
	play_sim_event(ev_type, detail)


func play_sim_event(ev_type: String, detail: String = "") -> void:
	var d := detail.to_lower()
	match ev_type:
		"arrow_fired", "fire_arrow_fired", "hero_arrow_hail":
			notify_combat_event(1)
			play("bow_twang", -13.5, 0.08, 280)
		"musket_fired":
			notify_combat_event(1)
			play("teppo_crack", -11.5, 0.07, 300)
		"shuriken_fired":
			notify_combat_event(1)
			play("spear_thrust", -14.0, 0.12, 280)
		"ozutsu_fired", "cannon_explode", "ram_cart_explode":
			notify_combat_event(3)
			if ev_type == "ram_cart_explode":
				play("sheep_bleat", -4.5, 0.08, 180)
			play("ozutsu_cannon", -6.5 if ev_type == "ram_cart_explode" else -7.5, 0.05, 220 if ev_type == "ram_cart_explode" else 280)
		"ram_cart_defused":
			play("wood_chop", -10.5, 0.08, 220)
		"hero_tanzen_windup", "hero_tanzen_leap", "hero_tanzen_water_slash", "hero_tanzen_spin", "hero_tanzen_tsunami":
			notify_combat_event(2)
			play("katana_clash", -9.5, 0.07, 190)
			play("tanzen_water_slash", -8.0, 0.06, 190)
			if ev_type == "hero_tanzen_tsunami":
				play("brush_gale", -7.5, 0.05, 320)
		"hero_tanzen_decapitate", "hero_tanzen_blood_ult", "hero_tanzen_blood_eat":
			notify_combat_event(2)
			play("iaido_crit", -9.0, 0.05, 240)
			play("tanzen_water_slash", -8.5, 0.06, 220)
			play("blood_slash", -10.0, 0.06, 280)
		"hero_tanzen_deflect":
			notify_combat_event(1)
			play("katana_clash", -9.5, 0.06, 180)
			play("tanzen_water_slash", -10.5, 0.07, 200)
		"hero_yukihime_slash":
			notify_combat_event(2)
			play("yukihime_ice_slash", -8.5, 0.06, 200)
		"hero_yukihime_lance":
			notify_combat_event(2)
			play("yukihime_lance", -7.0, 0.05, 220)
		"hero_yukihime_ward":
			notify_combat_event(2)
			play("yukihime_ward", -7.0, 0.04, 240)
		"hero_yukihime_blizzard":
			notify_combat_event(2)
			play("yukihime_blizzard", -6.5, 0.05, 260)
		"hero_yukihime_zero":
			notify_combat_event(3)
			play("yukihime_zero", -5.5, 0.03, 300)
		"under_attack":
			notify_combat_event(2)
		"projectile_hit":
			if d == "cannon_explode":
				notify_combat_event(3)
				play("ozutsu_cannon", -6.5, 0.05, 200)
		"melee_hit":
			notify_combat_event(1)
			if "tanzen" in d:
				# Simultaneous katana steel + rushing water slash on EVERY Tanzen strike!
				play("katana_clash", -10.0, 0.07, 220)
				play("tanzen_water_slash", -8.2, 0.06, 220)
			elif "yukihime" in d:
				play("yukihime_ice_slash", -9.0, 0.06, 220)
			elif ("cavalry" in d) or ("akazonae" in d) or ("shumon" in d) or ("horse" in d):
				play("horse_neigh", -9.5, 0.07, 900)
				play("spear_thrust", -12.0, 0.08, 320)
				play("armor_hit", -12.5, 0.08, 360)
			elif d in ["villager", "peaceful_peasant", "edoia_villager"]:
				play("villager_hit", -12.0, 0.08, 320)
				play("blood_slash", -13.5, 0.08, 360)
			elif ("ashigaru" in d) or ("yari" in d) or ("spear" in d) or ("naginata" in d):
				play("spear_thrust", -12.0, 0.08, 320)
				play("armor_hit", -13.0, 0.08, 360)
			elif ("sohei" in d) or ("yamabushi" in d) or ("monk" in d):
				play("villager_hit", -12.0, 0.07, 320)
				play("armor_hit", -13.0, 0.08, 360)
			elif d.begins_with("demon") or ("oni" in d) or ("yokai" in d):
				play("demon_claw", -11.5, 0.09, 320)
				play("blood_slash", -12.5, 0.08, 360)
			else:
				play("katana_clash", -11.5, 0.08, 320)
				play("blood_slash", -12.5, 0.08, 360)
		"parry_clash":
			notify_combat_event(1)
			play("katana_clash", -11.5, 0.09, 320)
		"charge_impact":
			notify_combat_event(2)
			play("iaido_crit", -10.5, 0.06, 320)
			play("horse_neigh", -9.0, 0.07, 900)
		"iaido_crit", "yokai_oni_slam":
			notify_combat_event(2)
			play("iaido_crit", -10.5, 0.06, 320)
			play("blood_slash", -11.5, 0.07, 360)
		"unit_died":
			notify_combat_event(2)
			if d.begins_with("demon") or ("onijutsu" in d) or ("yokai" in d) or ("oni" in d):
				play("demon_death", -14.0, 0.08, 360)
			else:
				play("unit_death", -16.5, 0.09, 360)
		"demon_feast_kill", "demon_jorogumo_eat":
			notify_combat_event(2)
			play("demon_feast", -10.5, 0.07, 420)
		"wood_chop", "tree_fell":
			play("wood_chop", -15.0, 0.08, 280)
		"build_hammer":
			play("build_hammer", -15.0, 0.08, 280)
		"mine_hit":
			play("mine_hit", -15.0, 0.08, 280)
		"building_complete", "tech_researched", "quest_completed", "treasure_claimed":
			play("koto_chime", -6.5, 0.03, 240)
		"unit_trained":
			# Every newly trained unit announces its arrival into the world with its signature voice + gentle chime!
			if not d.is_empty():
				var u_cue := "unit_" + d
				if UNIT_VOICE_POOLS.has(u_cue):
					_play_with_category(u_cue, "unit_select", -6.5, 0.03, 220, 1.0)
			play("koto_chime", -10.5, 0.03, 240)
		"building_destroyed":
			if d == "farm_depleted":
				play("wood_chop", -15.0, 0.08, 220)
				return
			notify_combat_event(3)
			play("ozutsu_cannon", -8.0, 0.06, 300)
		"age_up", "hero_summoned", "hero_level_up", "war_cry":
			if ev_type == "war_cry":
				notify_combat_event(2)
			play("taiko_boom", -5.5, 0.03, 300)
			play("koto_chime", -6.5, 0.02, 300)
		"brush_bloom", "hero_solar_aegis", "heal_pulse", "amaterasu_blessing", "sunmo_gift":
			play("brush_bloom", -6.5, 0.03, 220)
		"hero_solar_orbs", "solar_orb_cast":
			play("solar_orb_cast", -6.5, 0.04, 180)
		"solar_orb_impact":
			notify_combat_event(1)
			play("solar_orb_impact", -7.0, 0.04, 180)
		"brush_sunrise":
			play("brush_sunrise", -5.5, 0.03, 450)
		"sacred_site_captured":
			play("brush_bloom", -6.0, 0.03, 300)
		"sacred_victory_started":
			play("horagai_ascension", -4.0, 0.02, 1800)
		"sacred_victory_broken":
			notify_combat_event(2)
			play("taiko_boom", -6.5, 0.03, 600)
		"brush_thunder", "hero_solar_zenith_strike":
			notify_combat_event(2)
			play("thunder_strike", -6.5, 0.05, 250)
		"brush_gale", "yokai_tengu_gale":
			notify_combat_event(1)
			play("brush_gale", -8.0, 0.05, 240)
		"hero_dragon_flight", "hero_dragon_fireball", "hero_dragon_split":
			notify_combat_event(2)
			play("dragon_roar", -6.5, 0.05, 280)
		"demon_suuiba_blood_nova", "hero_lava_fissure", "hero_demon_legion", "hero_devour", \
		"hero_devour_grab", "demon_possess", "demon_possess_start", "demon_jorogumo_morph", \
		"demon_ondeko_dance", "yokai_kitsune_fire":
			notify_combat_event(2)
			play("demon_summon", -7.0, 0.05, 260)
		"under_attack":
			notify_combat_event(3)
			play("taiko_boom", -7.0, 0.03, 2400)
		"shumon_raid":
			notify_combat_event(3)
			play("taiko_boom", -7.0, 0.03, 2400)
			play("horse_neigh", -8.5, 0.06, 900)
