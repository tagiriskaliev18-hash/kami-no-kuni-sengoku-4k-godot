extends CanvasLayer
class_name CelestialBrushOverlay

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Interactive Sumi-e Celestial Brush Canvas
# Inspired by Okami's Celestial Brush & game/src/ui/CelestialBrushOverlay.ts:
#   - layer = 45; EVERY child Control uses MOUSE_FILTER_IGNORE (NEVER blocks clicks!)
#   - Warm gilded Washi-parchment edge vignette (0.18s smooth ramp; center 100% clear)
#   - Breathing calligraphic Kanji watermark (桜 / 雷 / 風 / 陽)
#   - Live tapered dry-brush sumi-e ink ribbon + bristle strands + organic droplets (0.45s fade)
#   - Calligraphic Cast Ensō circle burst (0.52s) + 12 droplets + Hanko stamp (0.85s)
#   - Public API:
#       set_active_power(power: String) -> void
#       trigger_cast_stamp(power: String, screen_pos: Vector2) -> void
#       qa_paint_demo_stroke(power: String) -> void
# =============================================================================

const TRAIL_FADE_SEC := 0.45
const ENSO_DURATION_SEC := 0.52
const STAMP_DURATION_SEC := 0.85
const VEIL_RAMP_IN_SEC := 0.18
const VEIL_RAMP_OUT_SEC := 0.22
const MAX_TRAIL_POINTS := 96

const POWER_META := {
	"bloom": {
		"glow": Color(1.0, 0.478, 0.659, 1.0),   # #ff7aa8
		"kanji": "桜",
		"stamp": "桜花!!",
		"label": "Цветение сакуры",
	},
	"thunder": {
		"glow": Color(1.0, 0.839, 0.310, 1.0),   # #ffd64f
		"kanji": "雷",
		"stamp": "迅雷!!",
		"label": "Небесная гроза",
	},
	"gale": {
		"glow": Color(0.302, 0.878, 0.800, 1.0), # #4de0cc
		"kanji": "風",
		"stamp": "疾風!!",
		"label": "Вихрь Аматэрасу",
	},
	"sunrise": {
		"glow": Color(1.0, 0.722, 0.220, 1.0),   # #ffb838
		"kanji": "陽",
		"stamp": "日輪!!",
		"label": "Рассвет Аматэрасу",
	},
}

var _stage: Control
var _canvas: _SumiCanvasControl
var _kanji_lbl: Label
var _stamp_box: PanelContainer
var _stamp_lbl: Label

var _active_power: String = ""
var _visual_power: String = "sunrise"
var _veil_alpha: float = 0.0
var _time_sec: float = 0.0

# Dynamic sumi-e ink geometry
var _trail_points: Array[Dictionary] = []
var _spatters: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []
var _has_last_move: bool = false
var _last_move_pos: Vector2 = Vector2.ZERO

# Hanko cast stamp animation state
var _stamp_active: bool = false
var _stamp_age: float = 0.0
var _stamp_anchor_pos: Vector2 = Vector2.ZERO
var _stamp_power: String = "sunrise"

# Deterministic QA demo hold timer (keeps demo stroke crisp across screenshot frame windows)
var _qa_demo_hold_sec: float = 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "CelestialBrushOverlay"
	layer = 45


func _ready() -> void:
	layer = 45
	_rng.seed = 20261203
	_build_overlay_nodes()


func _build_overlay_nodes() -> void:
	_stage = Control.new()
	_stage.name = "BrushOverlayStage"
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_canvas = _SumiCanvasControl.new()
	_canvas.name = "SumiStrokeCanvas"
	_canvas.owner_overlay = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_canvas)

	# Breathing calligraphic Kanji watermark near upper-right margin (clear of Top Bar!)
	_kanji_lbl = Label.new()
	_kanji_lbl.name = "BrushVeilKanji"
	_kanji_lbl.anchor_left = 1.0
	_kanji_lbl.anchor_right = 1.0
	_kanji_lbl.anchor_top = 0.0
	_kanji_lbl.anchor_bottom = 0.0
	_kanji_lbl.offset_left = -220.0
	_kanji_lbl.offset_right = -36.0
	_kanji_lbl.offset_top = 86.0
	_kanji_lbl.offset_bottom = 266.0
	_kanji_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kanji_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_kanji_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kanji_lbl.visible = false
	var kf := JapaneseUiTheme.get_kanji_font()
	if kf != null:
		_kanji_lbl.add_theme_font_override("font", kf)
	_kanji_lbl.add_theme_font_size_override("font_size", 132)
	_kanji_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.68, 0.24))
	_kanji_lbl.add_theme_color_override("font_shadow_color", Color(0.06, 0.04, 0.03, 0.45))
	_kanji_lbl.add_theme_constant_override("shadow_offset_x", 3)
	_kanji_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_stage.add_child(_kanji_lbl)

	# Dramatic Calligraphic Cast Hanko Stamp (positioned dynamically on trigger_cast_stamp)
	_stamp_box = PanelContainer.new()
	_stamp_box.name = "BrushCastHankoStamp"
	_stamp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_box.visible = false
	var sst := StyleBoxFlat.new()
	sst.bg_color = Color(0.09, 0.055, 0.045, 0.88)
	sst.border_color = Color(1.0, 0.72, 0.22, 0.96)
	sst.set_border_width_all(3)
	sst.set_corner_radius_all(8)
	sst.content_margin_left = 18
	sst.content_margin_right = 18
	sst.content_margin_top = 8
	sst.content_margin_bottom = 8
	_stamp_box.add_theme_stylebox_override("panel", sst)
	_stage.add_child(_stamp_box)

	_stamp_lbl = Label.new()
	_stamp_lbl.text = "日輪!!"
	_stamp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kf != null:
		_stamp_lbl.add_theme_font_override("font", kf)
	_stamp_lbl.add_theme_font_size_override("font_size", 42)
	_stamp_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76, 1.0))
	_stamp_lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.03, 0.96))
	_stamp_lbl.add_theme_constant_override("outline_size", 6)
	_stamp_lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.02, 0.90))
	_stamp_lbl.add_theme_constant_override("shadow_offset_x", 3)
	_stamp_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_stamp_box.add_child(_stamp_lbl)


# =============================================================================
# Public API (Consumed by WorldController.gd, RtsCameraInput.gd & QA Harness)
# =============================================================================

func set_active_power(power: String) -> void:
	var clean := power.strip_edges().to_lower()
	if not POWER_META.has(clean):
		clean = ""
	if _active_power == clean:
		return

	_active_power = clean
	_qa_demo_hold_sec = 0.0
	if not clean.is_empty():
		_visual_power = clean
		var meta: Dictionary = POWER_META[clean]
		if _kanji_lbl != null:
			_kanji_lbl.text = str(meta["kanji"])
			_kanji_lbl.visible = true
		_trail_points.clear()
		_has_last_move = false
	else:
		_has_last_move = false
	if _canvas != null:
		_canvas.queue_redraw()


func trigger_cast_stamp(power: String, screen_pos: Vector2) -> void:
	var clean := power.strip_edges().to_lower()
	if not POWER_META.has(clean):
		clean = _visual_power if POWER_META.has(_visual_power) else "sunrise"
	var meta: Dictionary = POWER_META[clean]
	var glow: Color = meta["glow"] as Color

	var vp := get_viewport()
	var vp_sz := vp.get_visible_rect().size if vp != null else Vector2(1920.0, 1080.0)
	var pos := screen_pos
	if not is_finite(pos.x) or not is_finite(pos.y) or pos == Vector2.ZERO:
		pos = vp_sz * 0.5

	# 1. Immediate glowing calligraphic Ensō ink circle burst (0.52s)
	_bursts.append({
		"pos": pos,
		"power": clean,
		"age": 0.0,
		"duration": ENSO_DURATION_SEC,
		"base_radius": 46.0,
		"start_angle": -PI * 0.65 + _rng.randf_range(-0.30, 0.30),
	})

	# 2. 12 celebratory organic sumi-e ink droplets radiating outward
	for i in range(12):
		var angle := (float(i) / 12.0) * TAU + _rng.randf_range(-0.22, 0.22)
		var speed := _rng.randf_range(75.0, 220.0)
		var r_off := _rng.randf_range(18.0, 32.0)
		_spatters.append({
			"pos": pos + Vector2(cos(angle), sin(angle)) * r_off,
			"vel": Vector2(cos(angle), sin(angle)) * speed,
			"radius": _rng.randf_range(1.6, 4.2),
			"age": 0.0,
			"life": _rng.randf_range(0.36, 0.58),
			"power": clean,
		})

	# 3. Bold Japanese Hanko calligraphic stamp near cursor (0.85s slam-in & float-fade)
	if _stamp_box != null and _stamp_lbl != null:
		_stamp_power = clean
		_stamp_active = true
		_stamp_age = 0.0
		_stamp_anchor_pos = Vector2(
			clampf(pos.x, 120.0, maxf(120.0, vp_sz.x - 120.0)),
			clampf(pos.y - 26.0, 96.0, maxf(96.0, vp_sz.y - 110.0))
		)
		_stamp_lbl.text = str(meta["stamp"])
		_stamp_lbl.add_theme_color_override("font_color", glow.lerp(Color(1.0, 0.97, 0.88), 0.45))

		var sb := _stamp_box.get_theme_stylebox("panel")
		if sb is StyleBoxFlat:
			var dup := sb.duplicate() as StyleBoxFlat
			dup.border_color = glow
			dup.shadow_color = Color(glow.r, glow.g, glow.b, 0.52)
			dup.shadow_size = 12
			_stamp_box.add_theme_stylebox_override("panel", dup)

		_stamp_box.visible = true
		_stamp_box.reset_size()
		_update_stamp_visuals()

	if _canvas != null:
		_canvas.queue_redraw()


func qa_paint_demo_stroke(power: String = "sunrise") -> void:
	# Deterministic showcase stroke for RTX 4060 visual verification screenshots!
	var clean := power.strip_edges().to_lower()
	if not POWER_META.has(clean):
		clean = "sunrise"
	set_active_power(clean)
	_veil_alpha = 1.0
	_qa_demo_hold_sec = 2.0
	_trail_points.clear()
	_spatters.clear()

	var vp := get_viewport()
	var vp_sz := vp.get_visible_rect().size if vp != null else Vector2(1920.0, 1080.0)
	var pts_count := 44
	var p_start := Vector2(vp_sz.x * 0.30, vp_sz.y * 0.58)
	var p_ctrl1 := Vector2(vp_sz.x * 0.44, vp_sz.y * 0.28)
	var p_ctrl2 := Vector2(vp_sz.x * 0.60, vp_sz.y * 0.64)
	var p_end := Vector2(vp_sz.x * 0.72, vp_sz.y * 0.36)

	for i in range(pts_count):
		var u := float(i) / float(pts_count - 1)
		var omt := 1.0 - u
		var pt := (omt * omt * omt) * p_start \
			+ (3.0 * omt * omt * u) * p_ctrl1 \
			+ (3.0 * omt * u * u) * p_ctrl2 \
			+ (u * u * u) * p_end
		# Rich calligraphic swell in middle, tapered dry ends
		var w := 8.5 + sin(u * PI) * 8.0
		_trail_points.append({
			"pos": pt,
			"age": (1.0 - u) * 0.14,
			"width": w,
			"power": clean,
		})

	# Organic ink droplets scattered gently along the arc
	for k in range(14):
		var idx := clampi(int(float(k) * 2.8) + 4, 0, _trail_points.size() - 1)
		var base_pt: Vector2 = _trail_points[idx]["pos"] as Vector2
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(10.0, 32.0)
		_spatters.append({
			"pos": base_pt + Vector2(cos(ang), sin(ang)) * dist,
			"vel": Vector2(cos(ang), sin(ang)) * 10.0,
			"radius": _rng.randf_range(1.6, 3.8),
			"age": 0.04,
			"life": 1.6,
			"power": clean,
		})

	if _canvas != null:
		_canvas.queue_redraw()


# =============================================================================
# Passive Pointer Tracking & Per-Frame Ink Simulation (ZERO input consumption!)
# =============================================================================

func _input(event: InputEvent) -> void:
	if _active_power.is_empty():
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_record_pointer_sample(mm.position)


func _record_pointer_sample(pos: Vector2) -> void:
	if _qa_demo_hold_sec > 0.0:
		_qa_demo_hold_sec = 0.0

	if _has_last_move:
		var delta_v := pos - _last_move_pos
		var dist := delta_v.length()
		if dist < 2.2:
			return
		var speed_norm := clampf(dist / 36.0, 0.0, 1.0)
		var width := 14.5 - speed_norm * 6.8
		_trail_points.append({
			"pos": pos,
			"age": 0.0,
			"width": width,
			"power": _active_power,
		})
		while _trail_points.size() > MAX_TRAIL_POINTS:
			_trail_points.remove_at(0)

		# Brisk sweep organic ink-droplet spatters
		if dist > 10.0 and _rng.randf() < 0.42:
			var base_ang := delta_v.angle() + _rng.randf_range(-0.7, 0.7)
			var spd := _rng.randf_range(24.0, 78.0)
			_spatters.append({
				"pos": pos + Vector2(_rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0)),
				"vel": Vector2(cos(base_ang), sin(base_ang)) * spd,
				"radius": _rng.randf_range(1.0, 3.0),
				"age": 0.0,
				"life": _rng.randf_range(0.28, 0.47),
				"power": _active_power,
			})
	else:
		_trail_points.append({
			"pos": pos,
			"age": 0.0,
			"width": 12.5,
			"power": _active_power,
		})
		_has_last_move = true

	_last_move_pos = pos


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time_sec += dt

	# 1. Smoothly ramp Washi parchment vignette alpha (0.18s in / 0.22s out)
	var target_alpha := 1.0 if not _active_power.is_empty() else 0.0
	if _veil_alpha != target_alpha:
		var rate := (1.0 / VEIL_RAMP_IN_SEC) if target_alpha > _veil_alpha else (1.0 / VEIL_RAMP_OUT_SEC)
		_veil_alpha = move_toward(_veil_alpha, target_alpha, rate * dt)

	# 2. Update breathing Kanji watermark
	if _kanji_lbl != null:
		if _veil_alpha > 0.01:
			_kanji_lbl.visible = true
			var meta: Dictionary = POWER_META.get(_visual_power, POWER_META["sunrise"])
			var glow: Color = meta["glow"] as Color
			var breathe := 0.5 + 0.5 * sin(_time_sec * 2.4)
			var k_col := Color(0.98, 0.92, 0.76, 1.0).lerp(glow, 0.38)
			k_col.a = _veil_alpha * (0.17 + breathe * 0.11)
			_kanji_lbl.add_theme_color_override("font_color", k_col)
			_kanji_lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, _veil_alpha * 0.36))
			_kanji_lbl.pivot_offset = _kanji_lbl.size * 0.5
			var sc := 0.96 + breathe * 0.06
			_kanji_lbl.scale = Vector2(sc, sc)
		else:
			_kanji_lbl.visible = false

	# 3. Advance ink trail points, droplets & Ensō bursts
	var hold_demo := _qa_demo_hold_sec > 0.0
	if hold_demo:
		_qa_demo_hold_sec = maxf(0.0, _qa_demo_hold_sec - dt)

	if not hold_demo:
		var i := _trail_points.size() - 1
		while i >= 0:
			var pt: Dictionary = _trail_points[i]
			var age := float(pt["age"]) + dt
			if age >= TRAIL_FADE_SEC:
				_trail_points.remove_at(i)
			else:
				pt["age"] = age
			i -= 1

		var damp := pow(0.92, dt * 60.0)
		var j := _spatters.size() - 1
		while j >= 0:
			var sp: Dictionary = _spatters[j]
			var age := float(sp["age"]) + dt
			if age >= float(sp["life"]):
				_spatters.remove_at(j)
			else:
				sp["age"] = age
				var vel: Vector2 = sp["vel"] as Vector2
				sp["pos"] = (sp["pos"] as Vector2) + vel * dt
				sp["vel"] = vel * damp
			j -= 1

	var b_idx := _bursts.size() - 1
	while b_idx >= 0:
		var b: Dictionary = _bursts[b_idx]
		var age := float(b["age"]) + dt
		if age >= float(b["duration"]):
			_bursts.remove_at(b_idx)
		else:
			b["age"] = age
		b_idx -= 1

	# 4. Advance cast Hanko stamp animation
	if _stamp_active:
		_stamp_age += dt
		if _stamp_age >= STAMP_DURATION_SEC:
			_stamp_active = false
			if _stamp_box != null:
				_stamp_box.visible = false
		else:
			_update_stamp_visuals()

	# 5. Redraw canvas only when anything is visible or animating
	if _canvas != null and (
		_veil_alpha > 0.005
		or not _trail_points.is_empty()
		or not _spatters.is_empty()
		or not _bursts.is_empty()
	):
		_canvas.queue_redraw()


func _update_stamp_visuals() -> void:
	if _stamp_box == null:
		return
	var t := clampf(_stamp_age / STAMP_DURATION_SEC, 0.0, 1.0)
	var slam := clampf(t / 0.16, 0.0, 1.0)
	# Punchy spring slam-in (1.68 -> 0.96 -> 1.03) then gentle float upward
	var sc := lerpf(1.68, 1.0, 1.0 - pow(1.0 - slam, 3.0))
	if t > 0.16:
		sc += sin(minf(1.0, (t - 0.16) / 0.14) * PI) * 0.05
	var rise := -28.0 * pow(maxf(0.0, (t - 0.14) / 0.86), 1.2)
	var alpha := 1.0 if t < 0.55 else clampf(1.0 - (t - 0.55) / 0.45, 0.0, 1.0)

	var sz := _stamp_box.size
	_stamp_box.pivot_offset = sz * 0.5
	_stamp_box.position = _stamp_anchor_pos - sz * 0.5 + Vector2(0.0, rise)
	_stamp_box.scale = Vector2(sc, sc)
	_stamp_box.rotation_degrees = -4.0 + (1.0 - slam) * -7.0
	_stamp_box.modulate.a = alpha


# =============================================================================
# Custom Non-Blocking 2D Sumi-e Drawing Surface
# =============================================================================

func _draw_overlay(ctrl: Control) -> void:
	var sz := ctrl.size
	if sz.x <= 10.0 or sz.y <= 10.0:
		return

	# 1. Warm Gilded Washi-Parchment Edge Vignette (center battlefield 100% crisp & unobstructed!)
	if _veil_alpha > 0.005:
		_draw_washi_vignette(ctrl, sz)

	# 2. Live Tapered Dry-Brush Sumi-e Ink Ribbon + Celestial Glow + Bristle Strands
	if _trail_points.size() >= 2:
		_draw_ink_trail(ctrl)

	# 3. Organic Sumi-e Ink Droplet Spatters
	for sp in _spatters:
		var life := maxf(0.01, float(sp["life"]))
		var fade := clampf(1.0 - float(sp["age"]) / life, 0.0, 1.0)
		if fade <= 0.01:
			continue
		var pos: Vector2 = sp["pos"] as Vector2
		var rad: float = float(sp["radius"]) * (0.65 + 0.35 * fade)
		var glow: Color = POWER_META.get(str(sp["power"]), POWER_META["sunrise"])["glow"] as Color
		ctrl.draw_circle(pos, rad + 2.6 * fade, Color(glow.r, glow.g, glow.b, 0.32 * fade))
		ctrl.draw_circle(pos, rad, Color(0.07, 0.05, 0.04, 0.88 * fade))

	# 4. Calligraphic Cast Ensō Ink Circle Bursts
	for b in _bursts:
		_draw_enso_burst(ctrl, b)


func _draw_washi_vignette(ctrl: Control, sz: Vector2) -> void:
	var meta: Dictionary = POWER_META.get(_visual_power, POWER_META["sunrise"])
	var glow: Color = meta["glow"] as Color
	var pulse := 0.88 + 0.12 * sin(_time_sec * 2.8)
	var a := _veil_alpha * pulse

	# Warm aged Washi parchment tint blended subtly with power aura along outer edges ONLY
	var parchment := Color(0.955, 0.880, 0.705, 1.0).lerp(glow, 0.24)
	var edge_x := clampf(sz.x * 0.085, 64.0, 148.0)
	var edge_y := clampf(sz.y * 0.090, 52.0, 108.0)
	var c_out := Color(parchment.r, parchment.g, parchment.b, 0.34 * a)
	var c_mid := Color(parchment.r, parchment.g, parchment.b, 0.12 * a)
	var c_zero := Color(parchment.r, parchment.g, parchment.b, 0.0)

	# Top gradient band (two strips for silky falloff)
	_draw_grad_quad(ctrl, Vector2(0, 0), Vector2(sz.x, 0), Vector2(sz.x, edge_y * 0.45), Vector2(0, edge_y * 0.45), c_out, c_out, c_mid, c_mid)
	_draw_grad_quad(ctrl, Vector2(0, edge_y * 0.45), Vector2(sz.x, edge_y * 0.45), Vector2(sz.x, edge_y), Vector2(0, edge_y), c_mid, c_mid, c_zero, c_zero)
	# Bottom gradient band
	_draw_grad_quad(ctrl, Vector2(0, sz.y - edge_y), Vector2(sz.x, sz.y - edge_y), Vector2(sz.x, sz.y - edge_y * 0.45), Vector2(0, sz.y - edge_y * 0.45), c_zero, c_zero, c_mid, c_mid)
	_draw_grad_quad(ctrl, Vector2(0, sz.y - edge_y * 0.45), Vector2(sz.x, sz.y - edge_y * 0.45), Vector2(sz.x, sz.y), Vector2(0, sz.y), c_mid, c_mid, c_out, c_out)
	# Left gradient band
	_draw_grad_quad(ctrl, Vector2(0, 0), Vector2(edge_x * 0.45, 0), Vector2(edge_x * 0.45, sz.y), Vector2(0, sz.y), c_out, c_mid, c_mid, c_out)
	_draw_grad_quad(ctrl, Vector2(edge_x * 0.45, 0), Vector2(edge_x, 0), Vector2(edge_x, sz.y), Vector2(edge_x * 0.45, sz.y), c_mid, c_zero, c_zero, c_mid)
	# Right gradient band
	_draw_grad_quad(ctrl, Vector2(sz.x - edge_x, 0), Vector2(sz.x - edge_x * 0.45, 0), Vector2(sz.x - edge_x * 0.45, sz.y), Vector2(sz.x - edge_x, sz.y), c_zero, c_mid, c_mid, c_zero)
	_draw_grad_quad(ctrl, Vector2(sz.x - edge_x * 0.45, 0), Vector2(sz.x, 0), Vector2(sz.x, sz.y), Vector2(sz.x - edge_x * 0.45, sz.y), c_mid, c_out, c_out, c_mid)

	# Delicate gilded sumi-gold framing hairline + 4 Edo corner brackets
	var pad := 10.0
	var line_col := Color(glow.r, glow.g, glow.b, 0.58 * a).lerp(Color(0.98, 0.86, 0.52, 0.58 * a), 0.5)
	ctrl.draw_rect(Rect2(Vector2(pad, pad), sz - Vector2(pad * 2.0, pad * 2.0)), line_col, false, 2.0)

	var tick := 26.0
	var hi_col := Color(glow.r, glow.g, glow.b, 0.88 * a).lerp(Color(1.0, 0.94, 0.72, 0.88 * a), 0.35)
	var p2 := pad + 4.0
	ctrl.draw_line(Vector2(p2, p2), Vector2(p2 + tick, p2), hi_col, 2.6, true)
	ctrl.draw_line(Vector2(p2, p2), Vector2(p2, p2 + tick), hi_col, 2.6, true)
	ctrl.draw_line(Vector2(sz.x - p2, p2), Vector2(sz.x - p2 - tick, p2), hi_col, 2.6, true)
	ctrl.draw_line(Vector2(sz.x - p2, p2), Vector2(sz.x - p2, p2 + tick), hi_col, 2.6, true)
	ctrl.draw_line(Vector2(p2, sz.y - p2), Vector2(p2 + tick, sz.y - p2), hi_col, 2.6, true)
	ctrl.draw_line(Vector2(p2, sz.y - p2), Vector2(p2, sz.y - p2 - tick), hi_col, 2.6, true)
	ctrl.draw_line(Vector2(sz.x - p2, sz.y - p2), Vector2(sz.x - p2 - tick, sz.y - p2), hi_col, 2.6, true)
	ctrl.draw_line(Vector2(sz.x - p2, sz.y - p2), Vector2(sz.x - p2, sz.y - p2 - tick), hi_col, 2.6, true)


func _draw_grad_quad(
	ctrl: Control,
	p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
	c0: Color, c1: Color, c2: Color, c3: Color
) -> void:
	ctrl.draw_polygon(
		PackedVector2Array([p0, p1, p2, p3]),
		PackedColorArray([c0, c1, c2, c3])
	)


func _draw_ink_trail(ctrl: Control) -> void:
	var n := _trail_points.size()
	for i in range(1, n):
		var p0_d: Dictionary = _trail_points[i - 1]
		var p1_d: Dictionary = _trail_points[i]
		var fade := clampf(1.0 - float(p1_d["age"]) / TRAIL_FADE_SEC, 0.0, 1.0)
		if fade <= 0.01:
			continue
		var p0: Vector2 = p0_d["pos"] as Vector2
		var p1: Vector2 = p1_d["pos"] as Vector2
		var seg := p1 - p0
		var seg_dist := seg.length()
		if seg_dist < 0.5 or seg_dist > 160.0:
			continue

		var taper := (float(i) / float(n)) * fade
		var w := maxf(1.4, float(p1_d["width"]) * taper)
		var glow: Color = POWER_META.get(str(p1_d["power"]), POWER_META["sunrise"])["glow"] as Color

		# Outer celestial power aura (soft double-pass glow)
		ctrl.draw_line(p0, p1, Color(glow.r, glow.g, glow.b, 0.20 * fade), w + 11.0 * fade, true)
		ctrl.draw_line(p0, p1, Color(glow.r, glow.g, glow.b, 0.38 * fade), w + 4.5 * fade, true)

		# Deep sumi-e ink core + silky round joint dot
		var ink_col := Color(0.071, 0.051, 0.043, 0.88 * fade)
		ctrl.draw_line(p0, p1, ink_col, w, true)
		ctrl.draw_circle(p1, w * 0.48, ink_col)

		# Dry-brush split bristle side strands for authentic Japanese fude paper texture
		if w > 4.2:
			var perp := Vector2(-seg.y, seg.x) / seg_dist
			var off := perp * (w * 0.44)
			var bristle_col := Color(0.11, 0.082, 0.070, 0.42 * fade)
			ctrl.draw_line(p0 + off, p1 + off, bristle_col, maxf(0.9, w * 0.24), true)
			if w > 7.2:
				var off2 := -perp * (w * 0.50)
				ctrl.draw_line(p0 + off2, p1 + off2, Color(0.11, 0.082, 0.070, 0.26 * fade), maxf(0.8, w * 0.16), true)


func _draw_enso_burst(ctrl: Control, b: Dictionary) -> void:
	var dur := maxf(0.01, float(b["duration"]))
	var t := clampf(float(b["age"]) / dur, 0.0, 1.0)
	var ease_out := 1.0 - pow(1.0 - t, 3.0)
	var fade := 1.0 if t < 0.2 else clampf(1.0 - (t - 0.2) / 0.8, 0.0, 1.0)
	if fade <= 0.01:
		return

	var center: Vector2 = b["pos"] as Vector2
	var radius := float(b["base_radius"]) * (0.72 + ease_out * 0.72)
	var start_ang := float(b["start_angle"])
	var sweep := PI * 1.88 * minf(1.0, t * 2.4)
	var glow: Color = POWER_META.get(str(b["power"]), POWER_META["sunrise"])["glow"] as Color

	# Outer celestial glow arc
	ctrl.draw_arc(center, radius, start_ang, start_ang + sweep, 28, Color(glow.r, glow.g, glow.b, 0.34 * fade), 15.0 * fade, true)

	# 16-segment tapered calligraphic Ensō brushstroke (thick ink attack -> dry tapering tail)
	var steps := 16
	for s in range(steps):
		var f0 := float(s) / float(steps)
		var f1 := float(s + 1) / float(steps)
		var a0 := start_ang + sweep * f0
		var a1 := start_ang + sweep * f1
		var profile := sin(PI * (0.15 + f0 * 0.82))
		var seg_w := maxf(1.8, (11.5 - t * 3.5) * profile)
		var seg_col := Color(0.063, 0.043, 0.035, 0.92 * fade * (1.0 - f0 * 0.25))
		ctrl.draw_arc(center, radius, a0, a1, 4, seg_col, seg_w, true)

	# Inner luminous celestial ring flash
	ctrl.draw_arc(center, radius * 0.92, start_ang, start_ang + sweep, 28, Color(glow.r, glow.g, glow.b, 0.70 * fade), 2.5, true)


class _SumiCanvasControl extends Control:
	var owner_overlay: CelestialBrushOverlay

	func _draw() -> void:
		if owner_overlay != null:
			owner_overlay._draw_overlay(self)
