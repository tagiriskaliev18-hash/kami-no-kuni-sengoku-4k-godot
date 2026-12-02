extends RefCounted
class_name JapaneseUiTheme

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Edo Lacquer, Washi & Calligraphy UI Theme
# Shared 9-slice StyleBoxTexture factory, tactile Koto/spring button micro-motion,
# and Okami / Shogun 2-style animated Kanji Calligraphy Event Callout Overlay.
# =============================================================================

const UI_DIR := "res://assets/ui/"

# Core Edo Craftsmanship Palette
const COL_GOLD_BRIGHT := Color(0.985, 0.875, 0.525, 1.0)
const COL_GOLD_LINE := Color(0.840, 0.690, 0.375, 0.92)
const COL_GOLD_SOFT := Color(0.820, 0.675, 0.375, 0.38)
const COL_HEADING := Color(0.985, 0.955, 0.880, 1.0)
const COL_IVORY := Color(0.915, 0.878, 0.798, 1.0)
const COL_MUTED := Color(0.685, 0.640, 0.555, 1.0)
const COL_SUMI_INK := Color(0.110, 0.082, 0.070, 1.0)
const COL_SUMI_SUB := Color(0.285, 0.220, 0.175, 1.0)
const COL_VERMILION := Color(0.790, 0.195, 0.150, 1.0)
const COL_LACQUER_FALLBACK := Color(0.068, 0.060, 0.082, 0.95)
const COL_WASHI_FALLBACK := Color(0.935, 0.888, 0.795, 0.98)

static var _tex_cache: Dictionary = {}


static func load_ui_tex(filename: String) -> Texture2D:
	if filename.is_empty():
		return null
	if _tex_cache.has(filename):
		return _tex_cache[filename] as Texture2D

	var res_path := filename if filename.begins_with("res://") else (UI_DIR + filename)
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D

	# Safe direct PNG load fallback if Godot hasn't stamped .ctex yet
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)

	_tex_cache[filename] = tex
	return tex


# =============================================================================
# 1. 9-Slice Edo StyleBoxTexture Factories (Safe StyleBoxFlat Fallback)
# =============================================================================

static func make_urushi_panel(
	pad_x: int = 14,
	pad_y: int = 12,
	tint: Color = Color(1.0, 1.0, 1.0, 0.97),
	tile_center: bool = true
) -> StyleBox:
	var tex := load_ui_tex("panel_urushi_gold.png")
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 36.0
		st.texture_margin_right = 36.0
		st.texture_margin_top = 36.0
		st.texture_margin_bottom = 36.0
		st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE if tile_center else StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE if tile_center else StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.modulate_color = tint
		return st
	return _make_fallback_flat(COL_LACQUER_FALLBACK * tint, COL_GOLD_LINE, 8, 2, pad_x, pad_y)


static func make_washi_scroll(
	pad_x: int = 24,
	pad_y: int = 18,
	tint: Color = Color.WHITE
) -> StyleBox:
	var tex := load_ui_tex("panel_washi_scroll.png")
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 40.0
		st.texture_margin_right = 40.0
		st.texture_margin_top = 40.0
		st.texture_margin_bottom = 40.0
		st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.modulate_color = tint
		return st
	return _make_fallback_flat(COL_WASHI_FALLBACK, COL_VERMILION, 8, 3, pad_x, pad_y)


static func make_urushi_btn(
	state: String = "normal",
	pad_x: int = 10,
	pad_y: int = 5,
	tint: Color = Color.WHITE
) -> StyleBox:
	var fname := "btn_urushi_normal.png"
	if state == "hover":
		fname = "btn_urushi_hover.png"
	elif state == "pressed":
		fname = "btn_urushi_pressed.png"

	var tex := load_ui_tex(fname)
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 20.0
		st.texture_margin_right = 20.0
		st.texture_margin_top = 20.0
		st.texture_margin_bottom = 20.0
		st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.modulate_color = tint
		return st

	var bg := Color(0.14, 0.11, 0.17, 0.94) if state == "normal" else (Color(0.22, 0.18, 0.25, 0.96) if state == "hover" else Color(0.08, 0.06, 0.10, 0.96))
	return _make_fallback_flat(bg * tint, COL_GOLD_BRIGHT if state == "hover" else COL_GOLD_LINE, 6, 2 if state == "hover" else 1, pad_x, pad_y)


static func make_hanko_btn(
	state: String = "normal",
	pad_x: int = 14,
	pad_y: int = 6,
	tint: Color = Color.WHITE
) -> StyleBox:
	var fname := "btn_hanko_vermilion_hover.png" if state == "hover" else "btn_hanko_vermilion.png"
	var tex := load_ui_tex(fname)
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 20.0
		st.texture_margin_right = 20.0
		st.texture_margin_top = 20.0
		st.texture_margin_bottom = 20.0
		st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.modulate_color = tint.darkened(0.16) if state == "pressed" else tint
		return st

	var bg := Color(0.76, 0.19, 0.15, 0.98) if state != "hover" else Color(0.88, 0.24, 0.18, 1.0)
	if state == "pressed":
		bg = bg.darkened(0.18)
	return _make_fallback_flat(bg * tint, COL_GOLD_BRIGHT, 6, 2, pad_x, pad_y)


static func make_minimap_frame(pad: int = 12) -> StyleBox:
	var tex := load_ui_tex("minimap_scroll_frame.png")
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 28.0
		st.texture_margin_right = 28.0
		st.texture_margin_top = 28.0
		st.texture_margin_bottom = 28.0
		st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.content_margin_left = pad
		st.content_margin_right = pad
		st.content_margin_top = pad
		st.content_margin_bottom = pad
		return st
	return _make_fallback_flat(Color(0.05, 0.045, 0.06, 0.97), COL_GOLD_LINE, 8, 2, pad, pad)


static func _make_fallback_flat(
	bg: Color,
	border: Color,
	radius: int,
	border_w: int,
	pad_x: int,
	pad_y: int
) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(radius)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


# =============================================================================
# 2. High-Level Button Stylers & Ornament Widgets
# =============================================================================

static func apply_urushi_button(
	btn: Button,
	tint: Color = Color.WHITE,
	pad_x: int = 10,
	pad_y: int = 5,
	active: bool = false,
	with_juice: bool = true
) -> void:
	var norm_state := "hover" if active else "normal"
	var norm_tint := Color(1.08, 0.97, 0.78, 1.0) if active else tint
	btn.add_theme_stylebox_override("normal", make_urushi_btn(norm_state, pad_x, pad_y, norm_tint))
	btn.add_theme_stylebox_override("hover", make_urushi_btn("hover", pad_x, pad_y, tint.lightened(0.06)))
	btn.add_theme_stylebox_override("pressed", make_urushi_btn("pressed", pad_x, pad_y, tint))
	btn.add_theme_stylebox_override("focus", make_urushi_btn("hover", pad_x, pad_y, norm_tint))
	btn.add_theme_stylebox_override("disabled", make_urushi_btn("normal", pad_x, pad_y, Color(0.55, 0.52, 0.56, 0.60)))

	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT if active else COL_HEADING)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", Color(0.54, 0.50, 0.45, 0.72))

	if with_juice:
		attach_button_juice(btn, 1.03, 0.97)


static func apply_hanko_button(
	btn: Button,
	pad_x: int = 14,
	pad_y: int = 6,
	tint: Color = Color.WHITE,
	with_juice: bool = true
) -> void:
	btn.add_theme_stylebox_override("normal", make_hanko_btn("normal", pad_x, pad_y, tint))
	btn.add_theme_stylebox_override("hover", make_hanko_btn("hover", pad_x, pad_y, tint))
	btn.add_theme_stylebox_override("pressed", make_hanko_btn("pressed", pad_x, pad_y, tint))
	btn.add_theme_stylebox_override("focus", make_hanko_btn("hover", pad_x, pad_y, tint))
	btn.add_theme_stylebox_override("disabled", make_hanko_btn("normal", pad_x, pad_y, Color(0.55, 0.45, 0.45, 0.58)))

	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_color_override("font_color", Color(1.0, 0.965, 0.875))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.92))
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", Color(0.75, 0.65, 0.60, 0.70))

	if with_juice:
		attach_button_juice(btn, 1.03, 0.97)


static func make_brush_divider(height: float = 12.0, tint: Color = Color.WHITE) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load_ui_tex("brush_divider_gold.png")
	tr.custom_minimum_size = Vector2(0.0, height)
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func make_hanko_stamp(sz: Vector2 = Vector2(44.0, 44.0), rot_deg: float = -4.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load_ui_tex("hanko_seal_kami.png")
	tr.custom_minimum_size = sz
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.pivot_offset = sz * 0.5
	tr.rotation_degrees = rot_deg
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


# =============================================================================
# 3. Tactile Spring Button Micro-Motion + Soft Koto Hover Tick
# =============================================================================

static func attach_button_juice(btn: BaseButton, hover_scale: float = 1.03, press_scale: float = 0.97) -> void:
	if btn == null or btn.get_meta("_jp_juice_attached", false):
		return
	btn.set_meta("_jp_juice_attached", true)
	btn.set_meta("_jp_hovered", false)

	var sync_pivot := func() -> void:
		if is_instance_valid(btn):
			btn.pivot_offset = btn.size * 0.5

	btn.resized.connect(sync_pivot)
	btn.call_deferred("set", "pivot_offset", btn.size * 0.5)

	var animate_scale := func(target: Vector2, dur: float, trans: Tween.TransitionType) -> void:
		if not is_instance_valid(btn) or not btn.is_inside_tree():
			return
		btn.pivot_offset = btn.size * 0.5
		var prev_var: Variant = btn.get_meta("_jp_tween", null)
		if prev_var is Tween and (prev_var as Tween).is_valid():
			(prev_var as Tween).kill()
		var tw := btn.create_tween()
		tw.set_trans(trans).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", target, dur)
		btn.set_meta("_jp_tween", tw)

	btn.mouse_entered.connect(func() -> void:
		if not is_instance_valid(btn) or btn.disabled:
			return
		btn.set_meta("_jp_hovered", true)
		animate_scale.call(Vector2.ONE * hover_scale, 0.12, Tween.TRANS_BACK)
		if btn.is_inside_tree():
			var sm := btn.get_tree().root.get_node_or_null("SoundManager")
			if sm != null and sm.has_method("play"):
				sm.play("ui_click", -15.5, 0.09, 75)
	)

	btn.mouse_exited.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		btn.set_meta("_jp_hovered", false)
		animate_scale.call(Vector2.ONE, 0.14, Tween.TRANS_QUAD)
	)

	btn.button_down.connect(func() -> void:
		if not is_instance_valid(btn) or btn.disabled:
			return
		animate_scale.call(Vector2.ONE * press_scale, 0.07, Tween.TRANS_QUAD)
	)

	btn.button_up.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		var target_s := (Vector2.ONE * hover_scale) if bool(btn.get_meta("_jp_hovered", false)) and not btn.disabled else Vector2.ONE
		animate_scale.call(target_s, 0.13, Tween.TRANS_BACK)
	)


# =============================================================================
# 4. Okami / Shogun 2 Animated Kanji Calligraphy Event Callout Overlay
# =============================================================================

static func create_calligraphy_banner() -> CalligraphyBanner:
	return CalligraphyBanner.new()


class CalligraphyBanner extends Control:
	var _wrap: Control
	var _bg_rect: TextureRect
	var _kanji_lbl: Label
	var _headline_lbl: Label
	var _sub_lbl: Label
	var _divider_rect: TextureRect
	var _hanko_rect: TextureRect
	var _active_tween: Tween
	var _queue: Array[Dictionary] = []
	var _is_showing: bool = false

	func _ready() -> void:
		name = "JapaneseCalligraphyBanner"
		anchor_left = 0.5
		anchor_right = 0.5
		anchor_top = 0.0
		anchor_bottom = 0.0
		offset_left = -360.0
		offset_right = 360.0
		offset_top = 62.0
		offset_bottom = 186.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

		_wrap = Control.new()
		_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
		_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.pivot_offset = Vector2(360.0, 62.0)
		add_child(_wrap)

		# Sweeping horizontal sumi-ink fude brushstroke smear
		_bg_rect = TextureRect.new()
		_bg_rect.texture = JapaneseUiTheme.load_ui_tex("banner_calligraphy_bg.png")
		_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.add_child(_bg_rect)

		# Giant translucent Kanji watermark behind the Russian headline
		_kanji_lbl = Label.new()
		_kanji_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		_kanji_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_kanji_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_kanji_lbl.add_theme_font_size_override("font_size", 82)
		_kanji_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.44, 0.23))
		_kanji_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.add_child(_kanji_lbl)

		# Centered headline + gold brush divider + subtitle stack
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 74.0
		vb.offset_right = -74.0
		vb.offset_top = 18.0
		vb.offset_bottom = -16.0
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 3)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.add_child(vb)

		_headline_lbl = Label.new()
		_headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_headline_lbl.add_theme_font_size_override("font_size", 25)
		_headline_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.74, 1.0))
		_headline_lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.04, 0.92))
		_headline_lbl.add_theme_constant_override("shadow_offset_x", 2)
		_headline_lbl.add_theme_constant_override("shadow_offset_y", 2)
		_headline_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.04, 0.90))
		_headline_lbl.add_theme_constant_override("outline_size", 4)
		_headline_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(_headline_lbl)

		_divider_rect = JapaneseUiTheme.make_brush_divider(8.0, Color(1.0, 0.92, 0.65, 0.92))
		_divider_rect.custom_minimum_size = Vector2(260.0, 8.0)
		_divider_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(_divider_rect)

		_sub_lbl = Label.new()
		_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sub_lbl.add_theme_font_size_override("font_size", 13)
		_sub_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.82, 0.96))
		_sub_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.90))
		_sub_lbl.add_theme_constant_override("shadow_offset_x", 1)
		_sub_lbl.add_theme_constant_override("shadow_offset_y", 1)
		_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(_sub_lbl)

		# Authentic vermilion Hanko seal wax stamp on the right edge of the brushstroke
		_hanko_rect = JapaneseUiTheme.make_hanko_stamp(Vector2(54.0, 54.0), -7.0)
		_hanko_rect.anchor_left = 1.0
		_hanko_rect.anchor_right = 1.0
		_hanko_rect.anchor_top = 0.5
		_hanko_rect.anchor_bottom = 0.5
		_hanko_rect.offset_left = -104.0
		_hanko_rect.offset_right = -50.0
		_hanko_rect.offset_top = -27.0
		_hanko_rect.offset_bottom = 27.0
		_hanko_rect.pivot_offset = Vector2(27.0, 27.0)
		_wrap.add_child(_hanko_rect)

	func show_callout(
		kanji: String,
		headline: String,
		subtitle: String = "",
		accent: Color = Color(1.0, 0.86, 0.44),
		hold_sec: float = 1.85,
		priority: bool = false
	) -> void:
		var item := {
			"kanji": kanji,
			"headline": headline,
			"subtitle": subtitle,
			"accent": accent,
			"hold": hold_sec,
		}
		if priority:
			_queue.clear()
			_play_item(item)
			return
		if _is_showing:
			if _queue.size() < 3:
				_queue.append(item)
			return
		_play_item(item)

	func _play_item(item: Dictionary) -> void:
		if not is_inside_tree():
			return
		if _active_tween != null and _active_tween.is_valid():
			_active_tween.kill()

		_is_showing = true
		visible = true

		var accent: Color = item["accent"] as Color
		_kanji_lbl.text = str(item["kanji"])
		_kanji_lbl.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.34))
		_headline_lbl.text = str(item["headline"])
		_headline_lbl.add_theme_color_override("font_color", accent.lerp(Color(1.0, 0.97, 0.88), 0.48))
		var sub_txt: String = str(item["subtitle"])
		_sub_lbl.text = sub_txt
		_sub_lbl.visible = not sub_txt.is_empty()
		_divider_rect.modulate = Color(accent.r, accent.g, accent.b, 0.95)
		_bg_rect.modulate = Color(1.0, 1.0, 1.0, 0.99).lerp(Color(accent.r, accent.g, accent.b, 0.99), 0.12)

		_wrap.pivot_offset = _wrap.size * 0.5 if _wrap.size.x > 10.0 else Vector2(360.0, 62.0)
		_wrap.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_wrap.scale = Vector2(0.84, 0.84)
		_wrap.position = Vector2(0.0, -14.0)

		_hanko_rect.scale = Vector2(1.48, 1.48)
		_hanko_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)

		var hold_t: float = maxf(0.6, float(item["hold"]))
		_active_tween = create_tween()
		# Snappy 0.22s calligraphic brush-in with back-out spring
		_active_tween.set_parallel(true)
		_active_tween.tween_property(_wrap, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_wrap, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_wrap, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		# Crisp hanko wax-stamp slam slightly delayed by 0.08s
		_active_tween.tween_property(_hanko_rect, "modulate:a", 1.0, 0.14).set_delay(0.08)
		_active_tween.tween_property(_hanko_rect, "scale", Vector2.ONE, 0.18).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		# Hold, then 0.45s graceful fade & upward drift
		_active_tween.chain().tween_interval(hold_t)
		_active_tween.chain().set_parallel(true)
		_active_tween.tween_property(_wrap, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_active_tween.tween_property(_wrap, "position:y", -18.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_active_tween.chain().tween_callback(func() -> void:
			_is_showing = false
			if not _queue.is_empty():
				var nxt: Dictionary = _queue.pop_front()
				_play_item(nxt)
			else:
				visible = false
		)
