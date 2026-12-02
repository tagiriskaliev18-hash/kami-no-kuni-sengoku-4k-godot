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
const COL_NEUTRAL_TEAL := Color(0.28, 0.82, 0.74, 1.0)
const COL_NEUTRAL_GOLD := Color(0.92, 0.76, 0.32, 1.0)

const COL_TRAIL_WHITE := Color(1.0, 0.97, 0.90, 0.92)
const COL_TICK_MINOR := Color(0.05, 0.04, 0.07, 0.62)
const COL_TICK_MAJOR := Color(0.04, 0.03, 0.05, 0.90)
const COL_MANA_FILL := Color(0.24, 0.68, 1.0, 1.0)
const COL_MANA_BG := Color(0.05, 0.09, 0.16, 0.92)
const COL_BUILD_PROG := Color(0.96, 0.78, 0.28, 1.0)
const COL_BADGE_TEXT := Color(1.0, 0.90, 0.50, 1.0)

var world: Node = null
var _badge_font: Font = null

# key ("u_<id>" / "b_<id>") -> { "trail": float, "last_hp": float, "dmg_age": float, "seen_frame": int }
var _trails: Dictionary = {}
var _frame_counter: int = 0
var _prune_accum: float = 0.0
var _had_visible_bars: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Meiryo", "Arial", "sans-serif"])
	sf.font_weight = 700
	_badge_font = sf


func setup(p_world: Node) -> void:
	world = p_world


func _process(delta: float) -> void:
	if world == null:
		return
	var dt := minf(delta, 0.05)
	_frame_counter += 1
	var any_active := _update_damage_trails(dt)
	_prune_accum += dt
	if _prune_accum >= 2.0:
		_prune_accum = 0.0
		_prune_stale_trails()
	if any_active or _had_visible_bars:
		queue_redraw()


func _update_damage_trails(dt: float) -> bool:
	# Zero-alloc visible-only 0.35s catch-up decay + 3.0s post-damage visibility timer
	var trail_rate := dt / 0.35
	var any_bar := false
	var sel_units: PackedInt32Array = world.get("selected_unit_ids")
	var sel_bldg: int = int(world.get("selected_building_id"))
	var hov_id: int = int(world.get("hovered_entity_id"))
	if not sel_units.is_empty() or sel_bldg >= 0 or hov_id >= 0:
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
	var u_recs: Dictionary = world.call("get_all_unit_records")
	for uid_var in u_recs:
		var uid: int = int(uid_var)
		var rec: Dictionary = u_recs[uid]
		var node: Node3D = rec.get("node", null)
		if node == null or not node.visible:
			continue
		var hp: float = float(rec.get("hp", 1.0))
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
		var joro_m: float = float(rec.get("joro_morph", 0.0))
		var head_y := _get_unit_head_y(kind, flags, joro_m)
		var anchor := Vector3(node.position.x, node.position.y + head_y, node.position.z)
		if cam.is_position_behind(anchor):
			continue
		var sp := cam.unproject_position(anchor)
		if sp.x < -90.0 or sp.x > vp_size.x + 90.0 or sp.y < -60.0 or sp.y > vp_size.y + 60.0:
			continue

		var is_altar_hero: bool = (kind == 15 or kind == 16 or kind == 17)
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


func _draw_hp_bar_rect(
	x: float, y: float, w: float, h: float,
	ratio: float, trail_ratio: float, max_hp: float, tick_step: float,
	team: int, local_team: int, emphasized: bool, s: float
) -> void:
	_had_visible_bars = true
	var is_ally := (team == local_team)
	var is_neutral := (team == 5 or team == 7 or team == 8)

	var bg_col: Color
	var border_col: Color
	var fill_col: Color
	if is_ally:
		bg_col = COL_BG_DARK
		border_col = COL_BORDER_ALLY_SEL if emphasized else COL_BORDER_ALLY
		if ratio > 0.55:
			fill_col = COL_ALLY_HIGH
		elif ratio > 0.28:
			fill_col = COL_ALLY_MID
		else:
			fill_col = COL_ALLY_LOW
	elif is_neutral:
		bg_col = COL_BG_NEUTRAL
		border_col = COL_BORDER_NEUTRAL
		fill_col = COL_NEUTRAL_GOLD if (team == 5 or team == 7) else COL_NEUTRAL_TEAL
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
