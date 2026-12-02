extends Node

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Procedural Japanese Sengoku Audio Engine
# Synthesizes crisp 16-bit PCM AudioStreamWAV cues in memory (zero external files):
#   Taiko war drum, Koto pentatonic chimes, Katana clash, Iaido crit, Bow twang,
#   Teppo musket crack, Ozutsu siege boom, Thunder strike, Dragon roar, Brush cues.
# =============================================================================

const SAMPLE_RATE := 22050
const VOICE_POOL_SIZE := 16

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _voice_cursor: int = 0
var _last_play_msec: Dictionary = {}
var _audio_available: bool = true


func _ready() -> void:
	# Detect headless / dummy audio gracefully while still staying zero-error
	var driver := AudioServer.get_driver_name()
	_audio_available = not driver.is_empty()

	for i in range(VOICE_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SengokuVoice_%d" % i
		add_child(p)
		_players.append(p)

	_bake_all_cues()

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_signal("audio_settings_changed"):
		gs.audio_settings_changed.connect(_sync_volume)
	_sync_volume()


func _sync_volume() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	var lin: float = 0.0 if bool(gs.muted) else float(gs.master_volume) * float(gs.sfx_volume)
	var db := linear_to_db(maxf(lin, 0.0001)) if lin > 0.001 else -80.0
	AudioServer.set_bus_volume_db(0, db)
	AudioServer.set_bus_mute(0, bool(gs.muted))


func play(cue_name: String, volume_db: float = 0.0, pitch_jitter: float = 0.06, min_interval_ms: int = 55) -> void:
	if not _audio_available:
		return
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and bool(gs.muted):
		return
	if not _streams.has(cue_name):
		return

	var now := Time.get_ticks_msec()
	var prev: int = int(_last_play_msec.get(cue_name, 0))
	if now - prev < min_interval_ms:
		return
	_last_play_msec[cue_name] = now

	var player: AudioStreamPlayer = _players[_voice_cursor]
	_voice_cursor = (_voice_cursor + 1) % VOICE_POOL_SIZE
	player.stream = _streams[cue_name] as AudioStreamWAV
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.play()


func play_sim_event(ev_type: String) -> void:
	match ev_type:
		"arrow_fired", "fire_arrow_fired", "hero_arrow_hail":
			play("bow_twang", -6.0, 0.10, 75)
		"musket_fired":
			play("teppo_crack", -3.0, 0.08, 70)
		"shuriken_fired":
			play("katana_clash", -9.0, 0.18, 80)
		"ozutsu_fired":
			play("ozutsu_cannon", 1.0, 0.06, 120)
		"melee_hit", "parry_clash":
			play("katana_clash", -7.0, 0.14, 90)
		"iaido_crit":
			play("iaido_crit", -1.5, 0.07, 110)
			play("blood_slash", -4.5, 0.10, 120)
		"charge_impact":
			play("iaido_crit", -1.5, 0.07, 110)
		"unit_died":
			play("blood_slash", -8.0, 0.14, 160)
		"demon_feast_kill", "demon_jorogumo_eat":
			play("demon_feast_crunch", -1.5, 0.09, 140)
		"wood_chop", "build_hammer":
			play("wood_chop", -10.0, 0.12, 130)
		"mine_hit":
			play("mine_hit", -9.0, 0.12, 130)
		"building_complete", "tech_researched", "unit_trained":
			play("koto_chime", -3.0, 0.04, 150)
		"building_destroyed":
			play("ozutsu_cannon", -1.0, 0.08, 160)
		"age_up", "hero_summoned", "hero_level_up", "war_cry":
			play("taiko_boom", 1.5, 0.03, 250)
			play("koto_chime", -2.0, 0.02, 250)
		"brush_bloom", "hero_solar_orbs", "hero_solar_aegis", "heal_pulse":
			play("brush_bloom", -1.0, 0.04, 140)
		"brush_thunder", "hero_solar_zenith_strike":
			play("thunder_strike", 1.5, 0.05, 160)
		"brush_gale", "yokai_tengu_gale":
			play("brush_gale", -1.5, 0.05, 150)
		"hero_dragon_flight", "hero_dragon_fireball", "hero_dragon_split":
			play("dragon_roar", 0.5, 0.05, 220)
		"demon_suuiba_blood_nova":
			play("blood_slash", -2.5, 0.08, 150)
			play("demon_summon", -1.0, 0.06, 180)
		"hero_lava_fissure", "hero_demon_legion", "hero_devour", "demon_possess", "demon_jorogumo_morph", "demon_ondeko_dance":
			play("demon_summon", 0.0, 0.06, 180)
		"under_attack":
			play("taiko_boom", -3.0, 0.04, 2200)


# =============================================================================
# Procedural 16-bit Mono PCM Waveform Synthesizers
# =============================================================================

func _bake_all_cues() -> void:
	_streams["taiko_boom"] = _synth_taiko(0.75)
	_streams["koto_chime"] = _synth_koto_chord([293.66, 329.63, 440.0, 587.33], 0.95) # D Yo pentatonic
	_streams["ui_click"] = _synth_koto_chord([587.33, 880.0], 0.22)
	_streams["order_ack"] = _synth_koto_chord([392.0, 587.33], 0.28)
	_streams["katana_clash"] = _synth_katana_clash(0.28, false)
	_streams["iaido_crit"] = _synth_katana_clash(0.55, true)
	_streams["bow_twang"] = _synth_bow_twang(0.24)
	_streams["teppo_crack"] = _synth_teppo_crack(0.36)
	_streams["ozutsu_cannon"] = _synth_ozutsu_cannon(0.85)
	_streams["thunder_strike"] = _synth_thunder(1.15)
	_streams["dragon_roar"] = _synth_dragon_roar(0.95)
	_streams["brush_bloom"] = _synth_koto_chord([523.25, 587.33, 659.25, 783.99, 1046.5], 1.1)
	_streams["brush_gale"] = _synth_gale(0.80)
	_streams["demon_summon"] = _synth_demon_summon(0.90)
	_streams["wood_chop"] = _synth_perc_knock(0.14, 190.0)
	_streams["mine_hit"] = _synth_perc_knock(0.18, 1280.0)
	_streams["footstep_earth"] = _synth_footstep_earth(0.11)
	_streams["footstep_water"] = _synth_footstep_water(0.19)
	_streams["hoof_gallop"] = _synth_hoof_gallop(0.15)
	_streams["blood_slash"] = _synth_blood_slash(0.30)
	_streams["demon_feast_crunch"] = _synth_demon_feast_crunch(0.50)
	_streams["fire_crackle"] = _synth_fire_crackle(0.34)


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := clampi(int(round(clampf(samples[i], -1.0, 1.0) * 32767.0)), -32768, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _synth_taiko(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := 56.0 + 78.0 * exp(-t * 14.0)
		phase += TAU * freq / float(SAMPLE_RATE)
		var body := sin(phase) * exp(-t * 4.2)
		var rim := sin(phase * 2.75) * 0.25 * exp(-t * 16.0)
		var hit_noise := rng.randf_range(-1.0, 1.0) * 0.32 * exp(-t * 42.0)
		var env := minf(1.0, t * 220.0)
		out[i] = clampf((body * 0.85 + rim + hit_noise) * env, -1.0, 1.0)
	return _make_wav(out)


func _synth_koto_chord(freqs: Array, dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for note_idx in range(freqs.size()):
		var f: float = float(freqs[note_idx])
		var delay := float(note_idx) * 0.048
		for i in range(n):
			var t := float(i) / float(SAMPLE_RATE) - delay
			if t < 0.0:
				continue
			var attack := minf(1.0, t * 180.0)
			var decay := exp(-t * 4.4)
			var sig := (sin(TAU * f * t) * 0.58 + sin(TAU * f * 2.0 * t) * 0.28 + sin(TAU * f * 3.01 * t) * 0.14)
			out[i] += sig * attack * decay * (0.42 / sqrt(float(freqs.size())))
	return _make_wav(out)


func _synth_katana_clash(dur: float, dramatic: bool) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909 if dramatic else 707
	var freqs := [1840.0, 2790.0, 3920.0, 5410.0] if dramatic else [1650.0, 2480.0, 3620.0]
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var s := rng.randf_range(-1.0, 1.0) * exp(-t * 36.0) * 0.45
		for fi in range(freqs.size()):
			var f: float = freqs[fi] * (1.0 + 0.04 * exp(-t * 22.0))
			s += sin(TAU * f * t) * exp(-t * (6.5 + float(fi) * 2.4)) * 0.22
		if dramatic:
			s += sin(TAU * 112.0 * t) * exp(-t * 5.0) * 0.35
		out[i] = clampf(s * minf(1.0, t * 300.0), -1.0, 1.0)
	return _make_wav(out)


func _synth_bow_twang(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := 215.0 + 180.0 * exp(-t * 28.0)
		phase += TAU * freq / float(SAMPLE_RATE)
		var twang := sin(phase) * exp(-t * 14.0) * 0.48
		var whoosh := rng.randf_range(-1.0, 1.0) * sin(minf(PI, t / dur * PI)) * exp(-t * 10.0) * 0.24
		out[i] = clampf((twang + whoosh) * minf(1.0, t * 240.0), -1.0, 1.0)
	return _make_wav(out)


func _synth_teppo_crack(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.22)
		var crack := white * exp(-t * 34.0) * 0.85
		var body := lp * exp(-t * 8.5) * 0.55 + sin(TAU * 95.0 * t) * exp(-t * 18.0) * 0.35
		out[i] = clampf((crack + body) * minf(1.0, t * 500.0), -1.0, 1.0)
	return _make_wav(out)


func _synth_ozutsu_cannon(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 818
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := 42.0 + 92.0 * exp(-t * 9.0)
		phase += TAU * freq / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.14)
		var boom := sin(phase) * exp(-t * 3.8) * 0.72
		var blast := (white * exp(-t * 22.0) * 0.55) + (lp * exp(-t * 3.4) * 0.65)
		out[i] = clampf((boom + blast) * minf(1.0, t * 380.0), -1.0, 1.0)
	return _make_wav(out)


func _synth_thunder(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.09)
		var bolt := white * exp(-t * 18.0) * (0.7 + 0.3 * sin(t * 140.0))
		var rumble := lp * (0.65 + 0.35 * sin(t * 22.0)) * exp(-t * 2.4)
		out[i] = clampf((bolt * 0.65 + rumble * 0.75) * minf(1.0, t * 400.0), -1.0, 1.0)
	return _make_wav(out)


func _synth_dragon_roar(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := sin(minf(PI, (t / dur) * PI)) * exp(-t * 1.4)
		var freq := 135.0 - 55.0 * (t / dur) + 18.0 * sin(t * 34.0)
		phase += TAU * freq / float(SAMPLE_RATE)
		var fm := sin(phase + 2.4 * sin(phase * 1.52))
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.18)
		out[i] = clampf((fm * 0.58 + lp * 0.48) * env * 1.15, -1.0, 1.0)
	return _make_wav(out)


func _synth_gale(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	var bp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		var alpha := 0.06 + 0.16 * sin(t / dur * PI)
		bp = lerpf(bp, white, alpha)
		var whistle := sin(TAU * (420.0 + 260.0 * sin(t * 5.0)) * t) * 0.12
		var env := sin(t / dur * PI)
		out[i] = clampf((bp * 0.78 + whistle) * env, -1.0, 1.0)
	return _make_wav(out)


func _synth_demon_summon(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := minf(1.0, t * 40.0) * exp(-t * 2.5)
		var drone := sin(TAU * 68.0 * t) * 0.5 + sin(TAU * 101.5 * t) * 0.32
		var bell := sin(TAU * 284.0 * t) * exp(-t * 5.2) * 0.30 + sin(TAU * 411.0 * t) * exp(-t * 6.8) * 0.20
		out[i] = clampf((drone + bell) * env, -1.0, 1.0)
	return _make_wav(out)


func _synth_perc_knock(dur: float, base_freq: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base_freq)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var s := sin(TAU * base_freq * t) * exp(-t * 28.0) * 0.55
		s += rng.randf_range(-1.0, 1.0) * exp(-t * 48.0) * 0.35
		out[i] = clampf(s * minf(1.0, t * 320.0), -1.0, 1.0)
	return _make_wav(out)


func _synth_footstep_earth(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4101
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.24)
		var thud := sin(TAU * (95.0 - t * 240.0) * t) * exp(-t * 44.0) * 0.42
		var grit := (white - lp * 0.5) * exp(-t * 32.0) * 0.32
		var env := minf(1.0, t * 380.0) * (1.0 - smoothstep(dur * 0.65, dur, t))
		out[i] = clampf((thud + grit) * env, -1.0, 1.0)
	return _make_wav(out)


func _synth_footstep_water(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4102
	var bp := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.14)
		bp = lerpf(bp, white - lp, 0.32)
		var splash := bp * exp(-t * 14.0) * 0.72
		var bubble := sin(TAU * (560.0 + 420.0 * t / maxf(0.01, dur)) * t) * exp(-t * 22.0) * 0.18
		var env := minf(1.0, t * 260.0) * (1.0 - smoothstep(dur * 0.72, dur, t))
		out[i] = clampf((splash + bubble) * env, -1.0, 1.0)
	return _make_wav(out)


func _synth_hoof_gallop(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4103
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var strike1 := (sin(TAU * 245.0 * t) * 0.45 + sin(TAU * 112.0 * t) * 0.50 + rng.randf_range(-1.0, 1.0) * 0.28) * exp(-t * 48.0)
		var t2 := maxf(0.0, t - 0.052)
		var strike2 := 0.0
		if t >= 0.052:
			strike2 = (sin(TAU * 280.0 * t2) * 0.35 + sin(TAU * 124.0 * t2) * 0.40 + rng.randf_range(-1.0, 1.0) * 0.22) * exp(-t2 * 52.0)
		var env := minf(1.0, t * 420.0)
		out[i] = clampf((strike1 + strike2) * env * 0.85, -1.0, 1.0)
	return _make_wav(out)


func _synth_blood_slash(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4104
	var lp := 0.0
	var hp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.16)
		hp = white - lp
		# Razor blade whoosh + visceral wet crimson impact + resonant low cut
		var whoosh := hp * exp(-t * 16.0) * 0.58
		var wet := lp * (0.65 + 0.35 * sin(t * 95.0)) * exp(-t * 12.0) * 0.62
		var steel := sin(TAU * (2420.0 - t * 1800.0) * t) * exp(-t * 24.0) * 0.24
		var punch := sin(TAU * (128.0 - t * 140.0) * t) * exp(-t * 22.0) * 0.40
		var env := minf(1.0, t * 480.0)
		out[i] = clampf((whoosh + wet + steel + punch) * env, -1.0, 1.0)
	return _make_wav(out)


func _synth_demon_feast_crunch(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4105
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.22)
		# Two jagged jaw crunches (0.04s & 0.22s) + dark resonant demonic soul inhale
		var c1 := exp(-absf(t - 0.045) * 46.0) * (white * 0.72 + sin(TAU * 310.0 * t) * 0.35)
		var c2 := exp(-absf(t - 0.215) * 38.0) * (white * 0.64 + sin(TAU * 260.0 * t) * 0.32)
		var freq := 74.0 + 48.0 * sin(t * 14.0) * exp(-t * 2.5)
		phase += TAU * freq / float(SAMPLE_RATE)
		var gulp := (sin(phase) * 0.45 + sin(phase * 1.49) * 0.28 + lp * 0.35) * sin(minf(PI, t / maxf(0.01, dur) * PI))
		var env := minf(1.0, t * 280.0) * exp(-t * 2.1)
		out[i] = clampf((c1 + c2 + gulp * 0.78) * env, -1.0, 1.0)
	return _make_wav(out)


func _synth_fire_crackle(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4106
	var lp := 0.0
	var pop_times := [0.03, 0.09, 0.14, 0.21, 0.27]
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.08)
		var roar := lp * 0.35 * sin(minf(PI, t / maxf(0.01, dur) * PI))
		var pops := 0.0
		for pt in pop_times:
			var dt_p := t - float(pt)
			if dt_p >= 0.0 and dt_p < 0.016:
				pops += white * exp(-dt_p * 260.0) * 0.75
		out[i] = clampf(roar + pops, -1.0, 1.0)
	return _make_wav(out)
