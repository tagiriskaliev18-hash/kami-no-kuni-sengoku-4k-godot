extends Control
class_name UnitHealthOverlay

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Crisp 2D Batched Health, Mana & Level Overlay
# Drawn inside CanvasLayer (layer = 8) AFTER sobel_ink_post.gdshader and BELOW HUD:
#   - 1 single _draw() pass for ALL visible units & buildings (zero Sobel artifacts, zero Z-fighting!)
#   - Distinct Ally (emerald -> amber -> crimson, gold frame) vs Enemy (vivid crimson, crimson frame) vs Neutral (teal/gold)
#   - Dota 2 / AoE4 HP notch ticks (100 HP infantry/cav, 250 HP heroes/buildings, major 1000 HP notches)
#   - Smooth 0.35s white catch-up damage trail + 3.0s post-damage visibility window
#   - Altar Hero azure Mana bar underneath + antique-gold "Ур.N" level badge on left
#   - Per-class head_y anchors & DPI scaling (vp_h / 1080)
# =============================================================================

const FLAG_SHIRO_DISMOUNTED := 1 << 14

const COL_BG_DARK := Color(0.071, 0.055, 0.086, 0.90) # #120e16
const COL_BG_ENEMY := Color(0.115, 0.038, 0.048, 0.92)
const COL_BG_NEUTRAL := Color(0.068, 0.095, 0.112, 0.88)

const COL_BORDER_ALLY := Color(0.58, 0.48, 0.26, 0.92)
const COL_BORDER_ALLY_SEL := Color(0.98, 0.84, 0.38, 1.0)
const COL_BORDER_ENEMY := Color(0.76, 0.20, 0.24, 0.94)
const COL_BORDER_ENEMY_SEL := Color(1.0, 0.42, 0.38, 1.0)
const COL_BORDER_NEUTRAL := Color(0.45, 0.72, 0.68, 0.88)

const COL_ALLY_HIGH := Color(0.306, 0.910, 0.459, 1.0) # #4ee875
const COL_ALLY_MID := Color(0.965, 0.769, 0.271, 1.0)  # #f6c445
const COL_ALLY_LOW := Color(1.0, 0.267, 0.282, 1.0)    # #ff4448
const COL_ENEMY_HP := Color(0.910, 0.220, 0.220, 1.0)  # #e83838
const COL_ENEMY_SEL := Color(1.0, 0.32, 0.28, 1.0)
const COL_TEAMMATE_HP := Color(0.28, 0.78, 1.0, 1.0)   # Sky-Blue allied partner/teammate
const COL_TEAMMATE_SEL := Color(0.55, 0.90, 1.0, 1.0)
const COL_BORDER_TEAMMATE := Color(0.22, 0.62, 0.88, 0.94)
const COL_NEUTRAL_TEAL := Color(0.28, 0.82, 0.74, 1.0)
const COL_NEUTRAL_GOLD := Color(0.92, 0.76, 0.32, 1.0)

const COL_TRAIL_WHITE := Color(1.0, 0.97, 0.90, 0.92)
const COL_TICK_MINOR := Color(0.05, 0.04, 0.07, 0.62)
const COL_TICK_MAJOR := Color(0.04, 0.03, 0.05, 0.90)
const COL_MANA_FILL := Color(0.24, 0.68, 1.0, 1.0)
const COL_MANA_BG := Color(0.05, 0.09, 0.16, 0.92)
const COL_BUILD_PROG := Color(0.96, 0.78, 0.28, 1.0)
const COL_BADGE_TEXT := Color(1.0, 0.90, 0.50, 1.0)
const COL_TORII_BG := Color(0.062, 0.048, 0.078, 0.90)
const COL_TORII_GOLD := Color(1.0, 0.875, 0.42, 1.0)
const COL_TORII_EMERALD := Color(0.42, 0.94, 0.62, 1.0)
const COL_TORII_SPIRIT := Color(0.36, 0.93, 0.88, 1.0)
const COL_TORII_PARCHMENT := Color(0.95, 0.90, 0.78, 0.96)
const COL_TORII_CRIMSON := Color(1.0, 0.34, 0.28, 1.0)

const TORII_MAX_DRAW_DIST := 92.0
const TORII_INCOME_INTERVAL := 4.0
const TORII_POPUP_DURATION := 1.65

var world: Node = null
var _badge_font: Font = null
var _plaque_font_bold: Font = null
var _plaque_font_reg: Font = null

# key ("u_<id>" / "b_<id>") -> { "trail": float, "last_hp": float, "dmg_age": float, "seen_frame": int }
var _trails: Dictionary = {}
var _frame_counter: int = 0
var _prune_accum: float = 0.0
var _redraw_accum: float = 0.0
var _had_visible_bars: bool = false

# Sacred Torii plaques & floating +Gold / +Spirit income popups
var _time_sec: float = 0.0
var _cached_sacred_sites: Array = []
var _site_income_timers: Dictionary = {} # site_id -> float seconds
var _income_popups: Array[Dictionary] = [] # { "world_pos": Vector3, "age": float, "duration": float }
var _qa_popup_seeded: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_plaque_font_bold = JapaneseUiTheme.get_ui_bold_font()
	_plaque_font_reg = JapaneseUiTheme.get_ui_font()
	_badge_font = _plaque_font_bold
	if _badge_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Palatino Linotype", "Georgia", "Noto Serif", "serif"])
		sf.font_weight = 700
		_badge_font = sf
	if _plaque_font_bold == null:
		_plaque_font_bold = _badge_font
	if _plaque_font_reg == null:
		_plaque_font_reg = _badge_font


func setup(p_world: Node) -> void:
	world = p_world


func _process(delta: float) -> void:
	if world == null:
		return
	var dt := minf(delta, 0.05)
	_time_sec += dt
	_redraw_accum += dt
	# Throttle 2D health-bar scan + canvas redraw to 30 Hz (silky smooth while cutting CPU overhead in half!)
	if _redraw_accum < 0.032:
		return
	var step_dt := _redraw_accum
	_redraw_accum = 0.0
	_frame_counter += 1
	var any_active := _update_damage_trails(step_dt)
	var any_sacred := _update_sacred_torii_state(step_dt)
	_prune_accum += step_dt
	if _prune_accum >= 2.0:
		_prune_accum = 0.0
		_prune_stale_trails()
	if any_active or any_sacred or _had_visible_bars:
		queue_redraw()


func _update_damage_trails(dt: float) -> bool:
	# Zero-alloc visible-only 0.35s catch-up decay + 3.0s post-damage visibility timer
	var trail_rate := dt / 0.35
	var any_bar := false
	var sel_units: PackedInt32Array = world.get("selected_unit_ids")
	var sel_bldg: int = int(world.get("selected_building_id"))
	var sel_eid_v: Variant = world.get("selected_entity_id")
	var sel_eid: int = int(sel_eid_v) if sel_eid_v != null else -1
	var hov_id: int = int(world.get("hovered_entity_id"))
	if not sel_units.is_empty() or sel_bldg >= 0 or sel_eid >= 0 or hov_id >= 0:
		any_bar = true

	var u_recs: Dictionary = world.call("get_all_unit_records")
	for uid_var in u_recs:
		var rec: Dictionary = u_recs[uid_var]
		var unode: Node3D = rec.get("node", null)
		if unode == null or not unode.visible:
			continue
		var hp: float = float(rec.get("hp", 1.0))
		var max_hp: float = maxf(1.0, float(rec.get("max_hp", 1.0)))
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var key := "u_%d" % int(uid_var)
		if _step_trail_entry(key, hp, ratio, trail_rate, dt) or ratio < 0.995:
			any_bar = true

	var b_recs: Dictionary = world.call("get_all_building_records")
	for bid_var in b_recs:
		var brec: Dictionary = b_recs[bid_var]
		var bnode: Node3D = brec.get("node", null)
		if bnode == null or not bnode.visible:
			continue
		var hp: float = float(brec.get("hp", 1.0))
		var max_hp: float = maxf(1.0, float(brec.get("max_hp", 1.0)))
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var constructed: bool = (int(brec.get("flags", 1)) & 1) != 0
		var key := "b_%d" % int(bid_var)
		if _step_trail_entry(key, hp, ratio, trail_rate, dt) or ratio < 0.995 or not constructed:
			any_bar = true

	var snap_v: Variant = world.get("latest_snapshot")
	if snap_v is Dictionary:
		var snap: Dictionary = snap_v as Dictionary
		var a_ids: PackedInt32Array = snap.get("animal_ids", PackedInt32Array())
		var a_hp: PackedFloat32Array = snap.get("animal_hp", PackedFloat32Array())
		var a_mhp: PackedFloat32Array = snap.get("animal_max_hp", PackedFloat32Array())
		var a_len: int = mini(a_ids.size(), mini(a_hp.size(), a_mhp.size()))
		for ai in range(a_len):
			var hp: float = a_hp[ai]
			if hp <= 0.0:
				continue
			var max_hp: float = maxf(1.0, a_mhp[ai])
			var ratio := clampf(hp / max_hp, 0.0, 1.0)
			var akey := "a_%d" % a_ids[ai]
			if _step_trail_entry(akey, hp, ratio, trail_rate, dt) or ratio < 0.995:
				any_bar = true
		var ents: Variant = snap.get("enterprises", [])
		if ents is Array and not (ents as Array).is_empty():
			any_bar = true
	return any_bar


func _step_trail_entry(key: String, hp: float, ratio: float, trail_rate: float, dt: float) -> bool:
	if not _trails.has(key):
		_trails[key] = {
			"trail": ratio,
			"last_hp": hp,
			"last_ratio": ratio,
			"dmg_age": 99.0,
			"seen_frame": _frame_counter,
		}
		return false
	var entry: Dictionary = _trails[key]
	entry["seen_frame"] = _frame_counter
	var prev_hp: float = float(entry["last_hp"])
	var cur_trail: float = float(entry["trail"])
	if hp < prev_hp - 0.01:
		entry["dmg_age"] = 0.0
		var prev_ratio := float(entry.get("last_ratio", ratio))
		cur_trail = maxf(cur_trail, prev_ratio)
	else:
		entry["dmg_age"] = minf(99.0, float(entry["dmg_age"]) + dt)
		if ratio > cur_trail:
			cur_trail = ratio
		elif cur_trail > ratio:
			cur_trail = maxf(ratio, cur_trail - maxf(trail_rate * 0.42, (cur_trail - ratio) * (dt * 7.5)))
	entry["trail"] = cur_trail
	entry["last_hp"] = hp
	entry["last_ratio"] = ratio
	return float(entry["dmg_age"]) < 3.0


func _prune_stale_trails() -> void:
	var stale: Array[String] = []
	for k in _trails.keys():
		var e: Dictionary = _trails[k]
		if _frame_counter - int(e.get("seen_frame", 0)) > 120:
			stale.append(str(k))
	for k in stale:
		_trails.erase(k)


func _draw() -> void:
	if world == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return

	_had_visible_bars = false
	var vp_size := vp.get_visible_rect().size
	var s := clampf(vp_size.y / 1080.0, 0.75, 2.0)
	var local_team: int = int(world.get("local_team"))
	var sel_units: PackedInt32Array = world.get("selected_unit_ids")
	var sel_set: Dictionary = {}
	for su in sel_units:
		sel_set[su] = true
	var sel_bldg: int = int(world.get("selected_building_id"))
	var hov_type: String = str(world.get("hovered_entity_type"))
	var hov_id: int = int(world.get("hovered_entity_id"))

	# 1. Draw Buildings first so unit bars render cleanly on top during sieges!
	var b_recs: Dictionary = world.call("get_all_building_records")
	for bid_var in b_recs:
		var bid: int = int(bid_var)
		var brec: Dictionary = b_recs[bid]
		var bnode: Node3D = brec.get("node", null)
		if bnode == null or not bnode.visible:
			continue
		var hp: float = float(brec.get("hp", 1.0))
		var max_hp: float = maxf(1.0, float(brec.get("max_hp", 1.0)))
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var constructed: bool = (int(brec.get("flags", 1)) & 1) != 0
		var is_sel: bool = (sel_bldg == bid)
		var is_hov: bool = (hov_type == "building" and hov_id == bid)
		var t_entry: Dictionary = _trails.get("b_%d" % bid, {})
		var dmg_age: float = float(t_entry.get("dmg_age", 99.0))
		if not (is_sel or is_hov or ratio < 0.995 or dmg_age < 3.0 or not constructed):
			continue

		var bkind: int = int(brec.get("kind", 0))
		var bpos: Vector3 = brec.get("pos", bnode.position)
		var head_y := _get_building_head_y(bkind)
		var anchor := Vector3(bpos.x, bpos.y + head_y, bpos.z)
		if cam.is_position_behind(anchor):
			continue
		var sp := cam.unproject_position(anchor)
		if sp.x < -90.0 or sp.x > vp_size.x + 90.0 or sp.y < -60.0 or sp.y > vp_size.y + 60.0:
			continue

		var bw := roundf(68.0 * s)
		var bh := roundf(8.0 * s)
		var bx := floorf(sp.x - bw * 0.5)
		var by := floorf(sp.y - bh * 0.5)
		var bteam: int = int(brec.get("team", -1))
		var trail_r: float = float(t_entry.get("trail", ratio))
		_draw_hp_bar_rect(bx, by, bw, bh, ratio, trail_r, max_hp, 250.0, bteam, local_team, is_sel or is_hov, s)

		# Sleek construction progress strip beneath HP bar while building
		if not constructed:
			var prog := clampf(float(brec.get("progress", 0.0)), 0.0, 1.0)
			var ph := maxf(2.0, roundf(3.0 * s))
			var py := by + bh + maxf(1.0, roundf(1.0 * s))
			draw_rect(Rect2(bx, py, bw, ph), COL_BG_DARK, true)
			if prog > 0.01:
				draw_rect(Rect2(bx + 1.0, py + 0.5, maxf(1.0, (bw - 2.0) * prog), maxf(1.0, ph - 1.0)), COL_BUILD_PROG, true)

	# 2. Draw Units (Infantry, Cavalry, Demons, Daimyo, Heroes + Mana + Level Badge)
	var gs_u := get_node_or_null("/root/GameSettings")
	var rev_u: bool = bool(gs_u.reveal_map) if gs_u != null else false
	var u_recs: Dictionary = world.call("get_all_unit_records")
	for uid_var in u_recs:
		var uid: int = int(uid_var)
		var rec: Dictionary = u_recs[uid]
		var node: Node3D = rec.get("node", null)
		if node == null or not is_instance_valid(node) or not node.visible:
			continue
		var hp: float = float(rec.get("hp", 1.0))
		if hp <= 0.0:
			continue
		var uteam_chk: int = int(rec.get("team", -1))
		if uteam_chk != local_team and not rev_u and world.has_method("_is_world_pos_visible_fog"):
			if not bool(world.call("_is_world_pos_visible_fog", node.position.x, node.position.z)):
				continue
		var max_hp: float = maxf(1.0, float(rec.get("max_hp", 1.0)))
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var is_sel: bool = sel_set.has(uid)
		var is_hov: bool = (hov_type == "unit" and hov_id == uid)
		var t_entry: Dictionary = _trails.get("u_%d" % uid, {})
		var dmg_age: float = float(t_entry.get("dmg_age", 99.0))
		if not (is_sel or is_hov or ratio < 0.995 or dmg_age < 3.0):
			continue

		var kind: int = int(rec.get("kind", 0))
		var flags: int = int(rec.get("flags", 0))
		if uteam_chk != local_team and (kind == 5 or kind == 13) and (flags & (1 << 5)) != 0:
			continue
		if kind == 32 and uteam_chk != local_team and ratio >= 0.995 and not is_sel:
			continue
		var joro_m: float = float(rec.get("joro_morph", 0.0))
		var head_y := _get_unit_head_y(kind, flags, joro_m)
		var anchor := Vector3(node.position.x, node.position.y + head_y, node.position.z)
		if cam.is_position_behind(anchor):
			continue
		var sp := cam.unproject_position(anchor)
		if sp.x < -90.0 or sp.x > vp_size.x + 90.0 or sp.y < -60.0 or sp.y > vp_size.y + 60.0:
			continue

		var is_altar_hero: bool = (kind == 15 or kind == 16 or kind == 17 or kind == 30 or kind == 31)
		var is_hero_tier: bool = is_altar_hero or kind == 8 or kind == 22
		var is_cav_or_demon: bool = (kind in [4, 11, 28, 18, 19, 20, 21])

		var bw: float
		var bh: float
		var tick_hp: float
		if is_hero_tier:
			bw = roundf(58.0 * s)
			bh = roundf(7.0 * s)
			tick_hp = 250.0
		elif is_cav_or_demon:
			bw = roundf(44.0 * s)
			bh = roundf(6.0 * s)
			tick_hp = 100.0
		else:
			bw = roundf(36.0 * s)
			bh = roundf(5.0 * s)
			tick_hp = 100.0

		var bx := floorf(sp.x - bw * 0.5)
		var by := floorf(sp.y - bh * 0.5)
		var team: int = int(rec.get("team", -1))
		var trail_r: float = float(t_entry.get("trail", ratio))
		_draw_hp_bar_rect(bx, by, bw, bh, ratio, trail_r, max_hp, tick_hp, team, local_team, is_sel or is_hov, s)

		# Altar Heroes: Azure Mana bar (58x3 px) underneath + Antique-Gold "Ур.N" Level Badge on left!
		if is_altar_hero:
			var max_mana: float = float(rec.get("hero_max_mana", 0.0))
			var mana: float = float(rec.get("hero_mana", 0.0))
			var mh := maxf(2.0, roundf(3.0 * s))
			var my := by + bh + maxf(1.0, roundf(1.0 * s))
			if max_mana > 1.0:
				var m_ratio := clampf(mana / max_mana, 0.0, 1.0)
				draw_rect(Rect2(bx, my, bw, mh), COL_MANA_BG, true)
				if m_ratio > 0.005:
					draw_rect(Rect2(bx + 1.0, my, maxf(1.0, (bw - 2.0) * m_ratio), mh), COL_MANA_FILL, true)
				draw_rect(Rect2(bx, my, bw, mh), COL_BORDER_ALLY if team == local_team else COL_BORDER_ENEMY, false, 1.0)

			var hlvl: int = maxi(1, int(rec.get("hero_level", 1)))
			if _badge_font != null:
				var fsz := maxi(9, int(roundf(10.0 * s)))
				var badge_txt := "Ур.%d" % hlvl
				var total_h := bh + (mh + maxf(1.0, roundf(1.0 * s)) if max_mana > 1.0 else 0.0)
				var badge_w := roundf(30.0 * s)
				var badge_x := bx - badge_w - maxf(2.0, roundf(2.0 * s))
				var badge_rect := Rect2(badge_x, by, badge_w, maxf(total_h, roundf(13.0 * s)))
				draw_rect(badge_rect, COL_BG_DARK, true)
				draw_rect(badge_rect, COL_BORDER_ALLY_SEL if team == local_team else COL_BORDER_ENEMY_SEL, false, 1.0)
				var ty := badge_rect.position.y + badge_rect.size.y * 0.5 + float(fsz) * 0.34
				draw_string(_badge_font, Vector2(badge_rect.position.x + roundf(2.0 * s), ty), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, badge_w - 2.0, fsz, COL_BADGE_TEXT)

	# 3. Draw Wild Animal / Wolf HP Bars (ONLY when damaged, selected, or hovered — zero idle clutter!)
	_draw_animal_hp_bars(cam, vp_size, local_team, hov_type, hov_id, s)

	# 4. Draw Subtle Single-Line Neutral Enterprise Status Badges (ONLY within 58m of camera!)
	_draw_neutral_enterprise_badges(cam, vp_size, local_team, s)

	# 5. Draw In-World Sacred Torii Shrine Plaques, Live Capture Progress & Floating Income Popups
	_draw_sacred_torii_plaques_and_popups(cam, vp_size, local_team, s)


func _draw_animal_hp_bars(cam: Camera3D, vp_size: Vector2, local_team: int, hov_type: String, hov_id: int, s: float) -> void:
	var snap_v: Variant = world.get("latest_snapshot")
	if not (snap_v is Dictionary):
		return
	var snap: Dictionary = snap_v as Dictionary
	var a_ids: PackedInt32Array = snap.get("animal_ids", PackedInt32Array())
	var a_kinds: PackedInt32Array = snap.get("animal_kinds", PackedInt32Array())
	var a_pos: PackedVector3Array = snap.get("animal_positions", PackedVector3Array())
	var a_hp: PackedFloat32Array = snap.get("animal_hp", PackedFloat32Array())
	var a_mhp: PackedFloat32Array = snap.get("animal_max_hp", PackedFloat32Array())
	var n: int = mini(a_ids.size(), mini(a_pos.size(), mini(a_hp.size(), a_mhp.size())))
	if n <= 0:
		return

	var sel_t_v: Variant = world.get("selected_entity_type")
	var sel_id_v: Variant = world.get("selected_entity_id")
	var sel_etype: String = str(sel_t_v) if sel_t_v != null else ""
	var sel_eid: int = int(sel_id_v) if sel_id_v != null else -1

	for i in range(n):
		var aid: int = a_ids[i]
		var hp: float = a_hp[i]
		if hp <= 0.0:
			continue
		var max_hp: float = maxf(1.0, a_mhp[i])
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var is_sel: bool = (sel_etype == "animal" and sel_eid == aid)
		var is_hov: bool = (hov_type == "animal" and hov_id == aid)
		var t_entry: Dictionary = _trails.get("a_%d" % aid, {})
		var dmg_age: float = float(t_entry.get("dmg_age", 99.0))
		if not (is_sel or is_hov or ratio < 0.995 or dmg_age < 3.0):
			continue

		var ak: int = a_kinds[i] if i < a_kinds.size() else 7
		var head_y: float = 1.65 if ak == 14 else (2.45 if ak in [10, 11] else 1.45)
		var pos: Vector3 = a_pos[i]
		# Never leak wild animal / oni HP bars through Fog of War!
		var gs_a := get_node_or_null("/root/GameSettings")
		var rev_a: bool = bool(gs_a.reveal_map) if gs_a != null else false
		if not rev_a and world.has_method("_is_world_pos_visible_fog"):
			if not bool(world.call("_is_world_pos_visible_fog", pos.x, pos.z)):
				continue
		var anchor := Vector3(pos.x, pos.y + head_y, pos.z)
		if cam.is_position_behind(anchor):
			continue
		var sp := cam.unproject_position(anchor)
		if sp.x < -80.0 or sp.x > vp_size.x + 80.0 or sp.y < -50.0 or sp.y > vp_size.y + 50.0:
			continue

		var is_hostile: bool = ak in [10, 11, 13, 14]
		var bw := roundf((40.0 if is_hostile else 32.0) * s)
		var bh := roundf(5.0 * s)
		var bx := floorf(sp.x - bw * 0.5)
		var by := floorf(sp.y - bh * 0.5)
		var pseudo_team: int = 6 if is_hostile else 7
		var trail_r: float = float(t_entry.get("trail", ratio))
		_draw_hp_bar_rect(bx, by, bw, bh, ratio, trail_r, max_hp, 100.0, pseudo_team, local_team, is_sel or is_hov, s)


func _draw_neutral_enterprise_badges(cam: Camera3D, vp_size: Vector2, local_team: int, s: float) -> void:
	var f_bold: Font = _plaque_font_bold if _plaque_font_bold != null else _badge_font
	if f_bold == null:
		return
	var snap_v: Variant = world.get("latest_snapshot")
	if not (snap_v is Dictionary):
		return
	var ents_v: Variant = (snap_v as Dictionary).get("enterprises", [])
	if not (ents_v is Array):
		return

	var b_recs: Dictionary = world.call("get_all_building_records")
	for ev in (ents_v as Array):
		if not (ev is Dictionary):
			continue
		var ent: Dictionary = ev as Dictionary
		var status: int = int(ent.get("status", 0))
		var allied_team: int = int(ent.get("allied_team", -1))
		if status == 3 or (status == 2 and allied_team != local_team):
			continue

		var bid: int = int(ent.get("building_id", -1))
		if bid >= 0 and b_recs.has(bid):
			var bn: Node3D = (b_recs[bid] as Dictionary).get("node", null)
			if bn != null and not bn.visible:
				continue

		var ex: float = float(ent.get("x", 0.0))
		var ez: float = float(ent.get("z", 0.0))
		var ey: float = float(world.call("sample_terrain_height", ex, ez)) if world.has_method("sample_terrain_height") else 0.0
		var anchor := Vector3(ex, ey + 5.1, ez)
		if cam.is_position_behind(anchor):
			continue
		if cam.global_position.distance_to(anchor) > 58.0:
			continue
		var sp := cam.unproject_position(anchor)
		if sp.x < -140.0 or sp.x > vp_size.x + 140.0 or sp.y < 68.0 or sp.y > vp_size.y - 120.0:
			continue

		var ename: String = str(ent.get("name", "Предприятие")).strip_edges()
		var tag_txt: String
		var border_col: Color
		var txt_col: Color
		if status == 0:
			tag_txt = "%s · Помочь" % ename
			border_col = Color(0.92, 0.76, 0.36, 0.90)
			txt_col = Color(1.0, 0.90, 0.56, 0.96)
		elif status == 1:
			var th: int = int(ent.get("threats_alive", 0))
			tag_txt = "%s · Угроз: %d" % [ename, th]
			border_col = Color(0.96, 0.54, 0.26, 0.92)
			txt_col = Color(1.0, 0.80, 0.54, 0.96)
		else:
			tag_txt = "%s · +35%%" % ename
			border_col = Color(0.38, 0.88, 0.72, 0.92)
			txt_col = Color(0.56, 0.96, 0.78, 0.98)

		var fsz := maxi(10, int(roundf(11.0 * s)))
		var tw := f_bold.get_string_size(tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var pad_x := roundf(8.0 * s)
		var pad_y := roundf(4.0 * s)
		var pw := tw + pad_x * 2.0
		var ph := float(fsz) + pad_y * 2.0 + 2.0
		var px := floorf(sp.x - pw * 0.5)
		var py := floorf(sp.y - ph)
		var prect := Rect2(px, py, pw, ph)
		_had_visible_bars = true
		draw_rect(prect, Color(0.058, 0.052, 0.072, 0.86), true)
		draw_rect(prect, border_col, false, 1.0)
		var ty := py + pad_y + float(fsz) * 0.88
		draw_string(f_bold, Vector2(px + pad_x + 1.0, ty + 1.0), tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.02, 0.01, 0.02, 0.82))
		draw_string(f_bold, Vector2(px + pad_x, ty), tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, txt_col)


func _draw_hp_bar_rect(
	x: float, y: float, w: float, h: float,
	ratio: float, trail_ratio: float, max_hp: float, tick_step: float,
	team: int, local_team: int, emphasized: bool, s: float
) -> void:
	_had_visible_bars = true
	var is_mine := (team == local_team)
	var is_teammate: bool = (not is_mine) and team >= 0 and team < 6 and world != null and world.has_method("is_allied_team") and bool(world.call("is_allied_team", team))
	var is_neutral := (team == 6 or team == 7 or team == 8 or team == 9)

	var bg_col: Color
	var border_col: Color
	var fill_col: Color
	if is_mine:
		bg_col = COL_BG_DARK
		border_col = COL_BORDER_ALLY_SEL if emphasized else COL_BORDER_ALLY
		if ratio > 0.55:
			fill_col = COL_ALLY_HIGH
		elif ratio > 0.28:
			fill_col = COL_ALLY_MID
		else:
			fill_col = COL_ALLY_LOW
	elif is_teammate:
		bg_col = COL_BG_DARK
		border_col = COL_TEAMMATE_SEL if emphasized else COL_BORDER_TEAMMATE
		fill_col = COL_TEAMMATE_SEL if emphasized else COL_TEAMMATE_HP
	elif is_neutral:
		bg_col = COL_BG_NEUTRAL
		border_col = COL_BORDER_NEUTRAL
		fill_col = COL_NEUTRAL_GOLD if (team == 6 or team == 8) else COL_NEUTRAL_TEAL
	else:
		bg_col = COL_BG_ENEMY
		border_col = COL_BORDER_ENEMY_SEL if emphasized else COL_BORDER_ENEMY
		fill_col = COL_ENEMY_SEL if emphasized else COL_ENEMY_HP

	# Dark shadow backing
	draw_rect(Rect2(x, y, w, h), bg_col, true)

	var inner_x := x + 1.0
	var inner_y := y + 1.0
	var inner_w := maxf(1.0, w - 2.0)
	var inner_h := maxf(1.0, h - 2.0)

	# Smooth 0.35s white catch-up damage trail
	if trail_ratio > ratio + 0.004:
		var tr_x := inner_x + inner_w * ratio
		var tr_w := maxf(1.0, inner_w * (trail_ratio - ratio))
		draw_rect(Rect2(tr_x, inner_y, tr_w, inner_h), COL_TRAIL_WHITE, true)

	# Live HP fill
	if ratio > 0.002:
		var fw := maxf(1.0, inner_w * ratio)
		draw_rect(Rect2(inner_x, inner_y, fw, inner_h), fill_col, true)
		# Crisp 1px specular top highlight strip for jewel-like clarity
		if inner_h >= 3.0:
			draw_rect(Rect2(inner_x, inner_y, fw, 1.0), Color(1.0, 1.0, 1.0, 0.24), true)

	# Dota 2 / AoE4 HP divider ticks (every 100 HP infantry/cav, every 250 HP heroes/buildings)
	if max_hp > tick_step * 1.15:
		var step := tick_step
		while (max_hp / step) > 16.0:
			step *= 2.0
		var hp_mark := step
		while hp_mark < max_hp - 1.0:
			var frac := hp_mark / max_hp
			var tx := floorf(inner_x + inner_w * frac)
			var is_major := (fmod(hp_mark, 1000.0) < 0.5)
			var tw := maxf(1.0, roundf((1.5 if is_major else 1.0) * s))
			var th := inner_h if is_major else maxf(1.0, inner_h * 0.72)
			draw_rect(Rect2(tx, inner_y, tw, th), COL_TICK_MAJOR if is_major else COL_TICK_MINOR, true)
			hp_mark += step

	# Crisp outer frame
	draw_rect(Rect2(x, y, w, h), border_col, false, 1.0)


func _get_unit_head_y(kind: int, flags: int, joro_morph: float) -> float:
	match kind:
		0, 25, 27, 29: # Villager, QuestWife, EdoiaVillager, PeacefulPeasant
			return 1.95
		4, 11, 28: # Cavalry, TakedaAkazonae, ShumonRider
			return 2.85
		8: # Daimyo
			return 2.75
		15, 16: # Hero Onijutsu, Hero Dzumamoto
			return 3.05
		17: # Hero Shiro (mounted vs dismounted; node.position.y already includes live flight_alt!)
			return 2.35 if (flags & FLAG_SHIRO_DISMOUNTED) != 0 else 3.45
		22: # Dragon Kansai
			return 3.10
		19: # Demon Jorogumo (rises cleanly during giant spider morph)
			return 2.65 + 0.45 * clampf(joro_morph, 0.0, 1.0)
		18, 20, 21: # Demon Akuryo, Ondeko, Suuiba
			return 2.65
		_:
			return 2.15


# =============================================================================
# Sacred Torii In-World Plaques, Capture Bars & Floating +Gold / +Spirit Popups
# =============================================================================

func _collect_sacred_sites() -> Array:
	if world == null:
		return []
	var sites: Array = []
	if world.has_method("get_sacred_sites"):
		var raw: Variant = world.call("get_sacred_sites")
		if raw is Array:
			sites = raw as Array
	if sites.is_empty():
		var snap_v: Variant = world.get("latest_snapshot")
		if snap_v is Dictionary:
			var snap_sites: Variant = (snap_v as Dictionary).get("sacred_sites", [])
			if snap_sites is Array:
				sites = snap_sites as Array
	return sites


func _update_sacred_torii_state(dt: float) -> bool:
	_cached_sacred_sites = _collect_sacred_sites()

	# Advance floating +6 Золота / +2.4 Духа income popups
	var p_idx := _income_popups.size() - 1
	while p_idx >= 0:
		var pop: Dictionary = _income_popups[p_idx]
		var age := float(pop["age"]) + dt
		if age >= float(pop["duration"]):
			_income_popups.remove_at(p_idx)
		else:
			pop["age"] = age
		p_idx -= 1

	var local_team: int = int(world.get("local_team"))
	var qa_asc: bool = bool(world.get("_qa_sacred_ascension"))
	var qa_cap: bool = bool(world.get("_qa_sacred_capture"))
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1920.0, 1080.0)

	for s_var in _cached_sacred_sites:
		if not (s_var is Dictionary):
			continue
		var s: Dictionary = s_var as Dictionary
		var sid: int = int(s.get("id", -1))
		if sid < 0:
			continue
		var owner_team: int = int(s.get("owner_team", -1))
		var contested: bool = bool(s.get("contested", false))
		if qa_asc and owner_team < 0:
			owner_team = local_team

		if owner_team == local_team and not contested:
			var t_acc: float = float(_site_income_timers.get(sid, 0.0)) + dt
			var trigger_now: bool = t_acc >= TORII_INCOME_INTERVAL
			if (qa_asc or qa_cap) and not _qa_popup_seeded and t_acc >= 0.25:
				trigger_now = true
			if trigger_now:
				t_acc = 0.0
				var sx := float(s.get("x", 0.0))
				var sz := float(s.get("z", 0.0))
				var sy := float(s.get("y", 0.0))
				if sy <= 0.01 and world.has_method("sample_terrain_height"):
					sy = float(world.call("sample_terrain_height", sx, sz))
				var wpos := Vector3(sx, sy + 5.6, sz)
				if cam != null and not cam.is_position_behind(wpos):
					var dist := cam.global_position.distance_to(wpos)
					var sp := cam.unproject_position(wpos)
					if dist < TORII_MAX_DRAW_DIST and sp.x >= -40.0 and sp.x <= vp_size.x + 40.0 and sp.y >= -40.0 and sp.y <= vp_size.y + 40.0:
						_income_popups.append({
							"world_pos": wpos,
							"age": 0.42 if (qa_asc or qa_cap) and not _qa_popup_seeded else 0.0,
							"duration": TORII_POPUP_DURATION,
						})
						if qa_asc or qa_cap:
							_qa_popup_seeded = true
			_site_income_timers[sid] = t_acc
		else:
			_site_income_timers[sid] = 0.0

	return (not _cached_sacred_sites.is_empty()) or (not _income_popups.is_empty())


func _draw_sacred_torii_plaques_and_popups(cam: Camera3D, vp_size: Vector2, local_team: int, s: float) -> void:
	var f_bold: Font = _plaque_font_bold if _plaque_font_bold != null else _badge_font
	var f_reg: Font = _plaque_font_reg if _plaque_font_reg != null else _badge_font
	if f_bold == null or f_reg == null:
		return

	var qa_asc: bool = bool(world.get("_qa_sacred_ascension"))
	var pulse_warn := 0.5 + 0.5 * sin(_time_sec * 8.0)

	# 1. Crisp Urushi-Lacquer Shrine Plaques above each Sacred Torii
	for s_var in _cached_sacred_sites:
		if not (s_var is Dictionary):
			continue
		var site: Dictionary = s_var as Dictionary
		var sx := float(site.get("x", 0.0))
		var sz := float(site.get("z", 0.0))
		# Hide Sacred Torii world plaque while the shrine is still inside unexplored Fog of War!
		var gs_s := get_node_or_null("/root/GameSettings")
		var rev_s: bool = bool(gs_s.reveal_map) if gs_s != null else false
		if not rev_s and not qa_asc and world.has_method("_is_world_pos_explored_fog"):
			if not bool(world.call("_is_world_pos_explored_fog", sx, sz)):
				continue
		var sy := float(site.get("y", 0.0))
		if sy <= 0.01 and world.has_method("sample_terrain_height"):
			sy = float(world.call("sample_terrain_height", sx, sz))
		var anchor := Vector3(sx, sy + 4.9, sz)
		if cam.is_position_behind(anchor):
			continue
		var dist := cam.global_position.distance_to(anchor)
		if dist > TORII_MAX_DRAW_DIST:
			continue
		var sp := cam.unproject_position(anchor)
		var base_anchor := Vector3(sx, sy, sz)
		var base_visible := (not cam.is_position_behind(base_anchor))
		var base_sp := cam.unproject_position(base_anchor) if base_visible else sp
		if sp.x < -180.0 or sp.x > vp_size.x + 180.0 or sp.y < -140.0 or sp.y > vp_size.y + 90.0:
			continue

		var sname: String = str(site.get("name", "Священные Тории")).strip_edges()
		if sname.is_empty():
			sname = "Священные Тории"
		var owner_team: int = int(site.get("owner_team", -1))
		var cap_team: int = int(site.get("capturing_team", -1))
		var prog: float = clampf(float(site.get("progress", 0.0)), 0.0, 1.0)
		var contested: bool = bool(site.get("contested", false))

		if qa_asc and owner_team < 0:
			owner_team = local_team
			cap_team = local_team
			prog = 1.0

		var is_capturing: bool = (not contested) and (prog > 0.01 and prog < 0.995)
		var sub_txt: String
		var sub_col: Color
		var border_col: Color
		var bg_col: Color = COL_TORII_BG
		var torii_accent: Color = Color(0.90, 0.25, 0.16, 1.0)

		if contested:
			sub_txt = "ОСПОРЕНО! · Сражение за святилище"
			sub_col = COL_TORII_CRIMSON.lerp(Color(1.0, 0.84, 0.72, 1.0), pulse_warn * 0.35)
			border_col = COL_TORII_CRIMSON
			bg_col = Color(0.18 + 0.06 * pulse_warn, 0.035, 0.042, 0.94)
			torii_accent = COL_TORII_CRIMSON
		elif is_capturing:
			var pct := clampi(int(round(prog * 100.0)), 1, 99)
			sub_txt = "Захват %d%% · +1.5 Зол/с · +1.15 Духа/с" % pct
			sub_col = COL_TORII_GOLD
			border_col = COL_TORII_GOLD
			torii_accent = COL_TORII_GOLD
		elif owner_team == local_team:
			sub_txt = "Под контролем · +1.5 Зол/с · +1.15 Духа/с"
			sub_col = COL_TORII_EMERALD
			border_col = COL_TORII_GOLD
			bg_col = Color(0.068, 0.072, 0.062, 0.92)
			torii_accent = COL_TORII_GOLD
		elif owner_team >= 0:
			sub_txt = "Под контролем врага · Отбейте Тории"
			sub_col = Color(1.0, 0.56, 0.52, 1.0)
			border_col = COL_TORII_CRIMSON
			bg_col = Color(0.135, 0.038, 0.046, 0.92)
			torii_accent = COL_TORII_CRIMSON
		else:
			sub_txt = "Святилище · Захватите для +1.5 Зол/с · +1.15 Духа/с"
			sub_col = COL_TORII_PARCHMENT
			border_col = Color(0.84, 0.68, 0.36, 0.90)

		var fsz_title := maxi(11, int(roundf(13.0 * s)))
		var fsz_sub := maxi(10, int(roundf(11.0 * s)))
		var title_w := f_bold.get_string_size(sname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_title).x
		var sub_w := f_reg.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_sub).x
		var icon_pad := roundf(22.0 * s)
		var pad_x := roundf(11.0 * s)
		var pad_y := roundf(6.0 * s)
		var bar_h := roundf(7.0 * s) if is_capturing else 0.0
		var bar_gap := roundf(5.0 * s) if is_capturing else 0.0

		var plaque_w := clampf(maxf(title_w + icon_pad, sub_w) + pad_x * 2.0, roundf(176.0 * s), roundf(360.0 * s))
		var plaque_h := roundf(float(fsz_title) + float(fsz_sub) + pad_y * 2.0 + 7.0 * s) + bar_h + bar_gap
		var px := floorf(sp.x - plaque_w * 0.5)
		var py := floorf(sp.y - plaque_h)
		if base_visible and base_sp.y > 0.0 and base_sp.y < vp_size.y - 140.0:
			py = maxf(70.0, py)
			px = clampf(px, 14.0, maxf(14.0, vp_size.x - plaque_w - 14.0))
		var prect := Rect2(px, py, plaque_w, plaque_h)

		# Urushi lacquer card + top accent strip + border
		draw_rect(Rect2(px + 2.0, py + 2.0, plaque_w, plaque_h), Color(0.01, 0.01, 0.02, 0.48), true)
		draw_rect(prect, bg_col, true)
		draw_rect(Rect2(px + 1.0, py + 1.0, plaque_w - 2.0, maxf(2.0, roundf(2.0 * s))), border_col, true)
		draw_rect(prect, border_col, false, 1.5)

		# Miniature drawn vector Torii mark left of title (ZERO emojis!)
		var title_row_w := title_w + roundf(18.0 * s)
		var t_start_x := px + (plaque_w - title_row_w) * 0.5
		var t_base_y := py + pad_y + float(fsz_title)
		_draw_mini_torii_glyph(Vector2(t_start_x, t_base_y - float(fsz_title) * 0.88), roundf(13.0 * s), torii_accent)

		# Line 1: Shrine Name
		var title_x := t_start_x + roundf(18.0 * s)
		draw_string(f_bold, Vector2(title_x + 1.0, t_base_y + 1.0), sname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_title, Color(0.02, 0.01, 0.02, 0.85))
		draw_string(f_bold, Vector2(title_x, t_base_y), sname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_title, COL_TORII_GOLD)

		var cur_y := t_base_y + roundf(5.0 * s)

		# Optional Horizontal Capture Progress Bar (0..100%)
		if is_capturing:
			var bx := px + pad_x
			var bw := plaque_w - pad_x * 2.0
			var fill_col: Color = COL_TORII_GOLD
			if cap_team >= 0 and world.has_method("get_team_color"):
				fill_col = world.call("get_team_color", cap_team) as Color
			elif owner_team >= 0 and world.has_method("get_team_color"):
				fill_col = world.call("get_team_color", owner_team) as Color
			draw_rect(Rect2(bx, cur_y, bw, bar_h), Color(0.03, 0.03, 0.05, 0.94), true)
			var fw := maxf(2.0, (bw - 2.0) * prog)
			draw_rect(Rect2(bx + 1.0, cur_y + 1.0, fw, maxf(1.0, bar_h - 2.0)), fill_col, true)
			draw_rect(Rect2(bx + 1.0, cur_y + 1.0, fw, 1.0), Color(1.0, 1.0, 1.0, 0.35), true)
			draw_rect(Rect2(bx, cur_y, bw, bar_h), border_col, false, 1.0)
			cur_y += bar_h + bar_gap

		# Line 2: Concrete Status & Ongoing Reward Text
		var sub_y := cur_y + float(fsz_sub) * 0.92
		var sub_x := px + (plaque_w - sub_w) * 0.5
		draw_string(f_bold if contested else f_reg, Vector2(sub_x + 1.0, sub_y + 1.0), sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_sub, Color(0.02, 0.01, 0.02, 0.85))
		draw_string(f_bold if contested else f_reg, Vector2(sub_x, sub_y), sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_sub, sub_col)

	# 2. Rising Floating Income Popups ("+6 Золота   +2.4 Духа") over player-held Sacred Torii
	for pop in _income_popups:
		var dur := maxf(0.1, float(pop["duration"]))
		var t := clampf(float(pop["age"]) / dur, 0.0, 1.0)
		var ease_out := 1.0 - pow(1.0 - t, 2.2)
		var alpha := clampf(t / 0.14, 0.0, 1.0) if t < 0.14 else (1.0 if t < 0.58 else clampf(1.0 - (t - 0.58) / 0.42, 0.0, 1.0))
		if alpha <= 0.01:
			continue
		var wpos: Vector3 = pop["world_pos"] as Vector3
		if cam.is_position_behind(wpos):
			continue
		var sp := cam.unproject_position(wpos)
		var rise := 42.0 * s * ease_out
		var fsz_pop := maxi(12, int(roundf(14.0 * s)))
		var g_txt := "+6 Золота"
		var sp_txt := "+2.4 Духа"
		var gap := roundf(12.0 * s)
		var gw := f_bold.get_string_size(g_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_pop).x
		var sw := f_bold.get_string_size(sp_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_pop).x
		var total_w := gw + gap + sw
		var gx := floorf(sp.x - total_w * 0.5)
		var gy := floorf(sp.y - roundf(48.0 * s) - rise)
		var sh_col := Color(0.02, 0.015, 0.03, 0.88 * alpha)
		var g_col := Color(1.0, 0.88, 0.34, alpha)
		var s_col := Color(0.36, 0.94, 0.88, alpha)

		draw_string(f_bold, Vector2(gx + 1.5, gy + 1.5), g_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_pop, sh_col)
		draw_string(f_bold, Vector2(gx, gy), g_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_pop, g_col)
		draw_string(f_bold, Vector2(gx + gw + gap + 1.5, gy + 1.5), sp_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_pop, sh_col)
		draw_string(f_bold, Vector2(gx + gw + gap, gy), sp_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz_pop, s_col)


func _draw_mini_torii_glyph(top_left: Vector2, sz: float, col: Color) -> void:
	var rim := Color(1.0, 0.92, 0.56, 0.96)
	var x := top_left.x
	var y := top_left.y
	draw_line(Vector2(x + sz * 0.05, y + sz * 0.22), Vector2(x + sz * 0.95, y + sz * 0.22), col, 2.0, true)
	draw_line(Vector2(x + sz * 0.12, y + sz * 0.14), Vector2(x + sz * 0.88, y + sz * 0.14), rim, 1.0, true)
	draw_line(Vector2(x + sz * 0.16, y + sz * 0.42), Vector2(x + sz * 0.84, y + sz * 0.42), col, 1.5, true)
	draw_line(Vector2(x + sz * 0.28, y + sz * 0.22), Vector2(x + sz * 0.25, y + sz * 0.94), col, 1.8, true)
	draw_line(Vector2(x + sz * 0.72, y + sz * 0.22), Vector2(x + sz * 0.75, y + sz * 0.94), col, 1.8, true)


func _get_building_head_y(kind: int) -> float:
	match kind:
		5, 13: # Farm, Wall
			return 2.1
		1: # Minka House
			return 3.6
		0, 15: # TownCenter, Castle
			return 6.6
		12, 14, 16, 17: # WatchTower, Gate, HeroAltar, DemonBarracks
			return 5.2
		_:
			return 4.3
