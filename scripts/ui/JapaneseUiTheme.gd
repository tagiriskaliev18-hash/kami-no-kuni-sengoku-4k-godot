extends RefCounted
class_name JapaneseUiTheme

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Studio-Ghibli × Vagabond × Okami UI System
# Bundled high-DPI classical Edo editorial fonts (Palatino Linotype + Yu Gothic),
# 9-slice Edo lacquer & sunlit cream Washi scroll builders, transparent
# hand-painted watercolor resource icons, warm woodblock portrait medallions,
# dead-centered fade-only modal reveal, and animated Kanji Calligraphy Banner.
# =============================================================================

const UI_DIR := "res://assets/ui/"
const FONT_DIR := "res://assets/fonts/"

# Core Edo Craftsmanship Palette
const COL_GOLD_BRIGHT := Color(0.992, 0.890, 0.560, 1.0)
const COL_GOLD_LINE := Color(0.840, 0.690, 0.375, 0.92)
const COL_GOLD_SOFT := Color(0.820, 0.675, 0.375, 0.42)
const COL_HEADING := Color(0.992, 0.965, 0.898, 1.0)
const COL_IVORY := Color(0.935, 0.902, 0.828, 1.0)
const COL_MUTED := Color(0.755, 0.715, 0.635, 1.0)

# Sunlit Washi Scroll Ink Palette (high contrast dark sumi on #F5ECD8 parchment)
const COL_WASHI_CREAM := Color(0.961, 0.925, 0.847, 1.0)
const COL_WASHI_CARD := Color(0.985, 0.960, 0.902, 1.0)
const COL_SUMI_INK := Color(0.102, 0.075, 0.055, 1.0)
const COL_SUMI_SUB := Color(0.245, 0.192, 0.148, 1.0)
const COL_INDIGO_INK := Color(0.118, 0.243, 0.447, 1.0)
const COL_CRIMSON_INK := Color(0.545, 0.106, 0.071, 1.0)
const COL_AMBER_INK := Color(0.540, 0.345, 0.045, 1.0)

const COL_VERMILION := Color(0.790, 0.195, 0.150, 1.0)
const COL_LACQUER_FALLBACK := Color(0.068, 0.060, 0.082, 0.95)
const COL_WASHI_FALLBACK := Color(0.961, 0.925, 0.847, 0.99)

# Clean Russian Graphics Preset Names (zero parentheses or developer jargon)
const CLEAN_PRESET_NAMES := ["Низкие", "Средние", "Высокие", "Ультра"]

const RES_ICON_MAP := {
	"wood": "ico_res_wood.png",
	"food": "ico_res_rice.png",
	"rice": "ico_res_rice.png",
	"gold": "ico_res_gold.png",
	"stone": "ico_res_stone.png",
	"pop": "ico_res_pop.png",
	"spirit": "ico_res_spirit.png",
}

static var _tex_cache: Dictionary = {}
static var _font_cache: Dictionary = {}
static var _master_theme_cache: Theme = null


# =============================================================================
# 0. Editorial Typography & Master High-DPI Theme (Palatino + Yu Gothic)
# =============================================================================

static func _load_font_file(filename: String) -> FontFile:
	if _font_cache.has(filename):
		return _font_cache[filename] as FontFile

	var res_path := FONT_DIR + filename
	var ff: FontFile = null
	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path)
		if loaded is FontFile:
			ff = loaded as FontFile

	if ff == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var dyn := FontFile.new()
			var err := dyn.load_dynamic_font(abs_path)
			if err == OK:
				ff = dyn

	if ff != null:
		ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		ff.generate_mipmaps = false

	_font_cache[filename] = ff
	return ff


static func _make_composed_font(primary_file: String, fallback_file: String, cache_key: String) -> Font:
	if _font_cache.has(cache_key):
		return _font_cache[cache_key] as Font

	var primary := _load_font_file(primary_file)
	var fallback := _load_font_file(fallback_file)
	if primary == null:
		_font_cache[cache_key] = fallback
		return fallback

	var fv := FontVariation.new()
	fv.base_font = primary
	if fallback != null:
		fv.fallbacks = [fallback]
	_font_cache[cache_key] = fv
	return fv


static func get_display_font() -> Font:
	return _make_composed_font("palab.ttf", "YuGothB.ttc", "_disp_bold")


static func get_display_regular_font() -> Font:
	return _make_composed_font("pala.ttf", "YuGothB.ttc", "_disp_reg")


static func get_ui_bold_font() -> Font:
	return _make_composed_font("palab.ttf", "YuGothB.ttc", "_ui_bold")


static func get_ui_font() -> Font:
	return _make_composed_font("pala.ttf", "YuGothB.ttc", "_ui_reg")


static func get_kanji_font() -> Font:
	return _make_composed_font("YuGothB.ttc", "palab.ttf", "_kanji_bold")


static func format_clan_count(count: int) -> String:
	if count == 1:
		return "1 клан"
	if count >= 2 and count <= 4:
		return "%d клана" % count
	return "%d кланов" % count


static func get_clean_preset_name(idx: int) -> String:
	return CLEAN_PRESET_NAMES[clampi(idx, 0, CLEAN_PRESET_NAMES.size() - 1)]


static func create_master_theme() -> Theme:
	if _master_theme_cache != null:
		return _master_theme_cache

	var th := Theme.new()
	var ui_reg := get_ui_font()
	var ui_bold := get_ui_bold_font()
	if ui_reg != null:
		th.default_font = ui_reg
	th.default_font_size = 15

	# Crisp Button / CheckBox / OptionButton typography
	if ui_bold != null:
		th.set_font("font", "Button", ui_bold)
		th.set_font("font", "OptionButton", ui_bold)
	if ui_reg != null:
		th.set_font("font", "Label", ui_reg)
		th.set_font("font", "CheckBox", ui_reg)
		th.set_font("font", "LineEdit", ui_reg)
		th.set_font("font", "PopupMenu", ui_reg)
		th.set_font("normal_font", "RichTextLabel", ui_reg)
		th.set_font("bold_font", "RichTextLabel", ui_bold if ui_bold != null else ui_reg)

	th.set_font_size("font_size", "Label", 15)
	th.set_font_size("font_size", "Button", 15)
	th.set_font_size("font_size", "CheckBox", 15)
	th.set_font_size("font_size", "OptionButton", 15)
	th.set_font_size("font_size", "PopupMenu", 15)
	th.set_font_size("font_size", "LineEdit", 15)
	th.set_font_size("font_size", "TooltipLabel", 14)

	# Edo Urushi PopupMenu (for OptionButton dropdowns)
	var pop_bg := _make_fallback_flat(Color(0.085, 0.072, 0.105, 0.98), COL_GOLD_LINE, 6, 2, 6, 6)
	var pop_hov := _make_fallback_flat(Color(0.38, 0.14, 0.12, 0.96), COL_GOLD_BRIGHT, 4, 1, 6, 4)
	th.set_stylebox("panel", "PopupMenu", pop_bg)
	th.set_stylebox("hover", "PopupMenu", pop_hov)
	th.set_color("font_color", "PopupMenu", COL_HEADING)
	th.set_color("font_hover_color", "PopupMenu", COL_GOLD_BRIGHT)
	th.set_color("font_separator_color", "PopupMenu", COL_GOLD_LINE)

	# Edo Tooltip Styling (high contrast, generous padding)
	var tip_bg := _make_fallback_flat(Color(0.070, 0.060, 0.088, 0.97), COL_GOLD_LINE, 7, 2, 12, 8)
	th.set_stylebox("panel", "TooltipPanel", tip_bg)
	th.set_color("font_color", "TooltipLabel", COL_HEADING)

	# Crisp LineEdit styling
	var le_norm := _make_fallback_flat(Color(0.075, 0.065, 0.095, 0.96), COL_GOLD_SOFT, 6, 1, 10, 6)
	var le_foc := _make_fallback_flat(Color(0.10, 0.085, 0.125, 0.98), COL_GOLD_BRIGHT, 6, 2, 10, 6)
	th.set_stylebox("normal", "LineEdit", le_norm)
	th.set_stylebox("focus", "LineEdit", le_foc)
	th.set_color("font_color", "LineEdit", COL_HEADING)
	th.set_color("font_placeholder_color", "LineEdit", COL_MUTED)
	th.set_color("caret_color", "LineEdit", COL_GOLD_BRIGHT)

	# Crisp HSlider styling (burnished gold track & fill)
	var sl_bg := _make_fallback_flat(Color(0.08, 0.07, 0.10, 0.95), COL_GOLD_SOFT, 4, 1, 0, 4)
	var sl_fill := _make_fallback_flat(Color(0.84, 0.66, 0.28, 0.95), COL_GOLD_BRIGHT, 4, 0, 0, 4)
	th.set_stylebox("slider", "HSlider", sl_bg)
	th.set_stylebox("grabber_area", "HSlider", sl_fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)

	# CheckBox focus-free clean tint + crisp procedural Edo gold-framed icons (visible on dark urushi!)
	var cb_empty := StyleBoxEmpty.new()
	th.set_stylebox("focus", "CheckBox", cb_empty)
	th.set_icon("unchecked", "CheckBox", _make_checkbox_icon(false, false))
	th.set_icon("checked", "CheckBox", _make_checkbox_icon(true, false))
	th.set_icon("unchecked_disabled", "CheckBox", _make_checkbox_icon(false, false))
	th.set_icon("checked_disabled", "CheckBox", _make_checkbox_icon(true, false))
	th.set_constant("h_separation", "CheckBox", 9)
	th.set_color("font_color", "CheckBox", COL_HEADING)
	th.set_color("font_hover_color", "CheckBox", COL_GOLD_BRIGHT)
	th.set_color("font_pressed_color", "CheckBox", COL_GOLD_BRIGHT)
	th.set_color("font_hover_pressed_color", "CheckBox", COL_GOLD_BRIGHT)

	_master_theme_cache = th
	return th


static func make_washi_checkbox_icons(cb: CheckBox) -> void:
	cb.add_theme_icon_override("unchecked", _make_checkbox_icon(false, true))
	cb.add_theme_icon_override("checked", _make_checkbox_icon(true, true))
	cb.add_theme_constant_override("h_separation", 9)


static func _make_checkbox_icon(is_checked: bool, on_washi: bool) -> ImageTexture:
	var key := "_cb_%s_%s" % ["1" if is_checked else "0", "w" if on_washi else "d"]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture

	var sz := 22
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var border_col: Color
	var fill_col: Color
	if is_checked:
		border_col = COL_GOLD_BRIGHT if not on_washi else COL_CRIMSON_INK
		fill_col = COL_VERMILION
	else:
		border_col = COL_GOLD_LINE if not on_washi else Color(0.42, 0.30, 0.18, 0.95)
		fill_col = Color(0.11, 0.095, 0.145, 0.96) if not on_washi else Color(0.99, 0.96, 0.89, 1.0)

	for y in range(sz):
		for x in range(sz):
			var edge := mini(mini(x, sz - 1 - x), mini(y, sz - 1 - y))
			if edge == 0 and ((x == 0 or x == sz - 1) and (y == 0 or y == sz - 1)):
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif edge < 2:
				img.set_pixel(x, y, border_col)
			else:
				img.set_pixel(x, y, fill_col)

	if is_checked:
		var chk_col := Color(1.0, 0.97, 0.88, 1.0)
		var pts := [
			Vector2(5, 11), Vector2(6, 12), Vector2(7, 13), Vector2(8, 14), Vector2(9, 15),
			Vector2(10, 14), Vector2(11, 13), Vector2(12, 11), Vector2(13, 10),
			Vector2(14, 8), Vector2(15, 7), Vector2(16, 6),
		]
		for pt in pts:
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var px := clampi(int(pt.x) + ox, 2, sz - 3)
					var py := clampi(int(pt.y) + oy, 2, sz - 3)
					if abs(ox) + abs(oy) <= 1:
						img.set_pixel(px, py, chk_col)

	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func style_display_label(lbl: Label, sz: int, col: Color = COL_GOLD_BRIGHT, with_shadow: bool = true) -> void:
	var f := get_display_font()
	if f != null:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	if with_shadow:
		lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.03, 0.86))
		lbl.add_theme_constant_override("shadow_offset_x", 2)
		lbl.add_theme_constant_override("shadow_offset_y", 2)


static func style_ui_bold_label(lbl: Label, sz: int, col: Color = COL_HEADING, with_shadow: bool = false) -> void:
	var f := get_ui_bold_font()
	if f != null:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	if with_shadow:
		lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.03, 0.84))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)


static func style_sumi_label(lbl: Label, sz: int, col: Color = COL_SUMI_INK, bold: bool = false) -> void:
	var f := get_ui_bold_font() if bold else get_ui_font()
	if f != null:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)


# =============================================================================
# 1. Texture & Watercolor Resource Icon Loaders
# =============================================================================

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


static func load_resource_icon(res_key: String) -> Texture2D:
	var fname: String = str(RES_ICON_MAP.get(res_key.to_lower(), ""))
	if fname.is_empty():
		return null
	return load_ui_tex(fname)


# =============================================================================
# 2. 9-Slice Edo StyleBoxTexture Factories (Safe StyleBoxFlat Fallback)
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


static func make_sumi_top_ribbon(
	pad_x: int = 18,
	pad_y: int = 6,
	tint: Color = Color(1.0, 1.0, 1.0, 0.96)
) -> StyleBox:
	var tex := load_ui_tex("ribbon_sumi_top.png")
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 44.0
		st.texture_margin_right = 44.0
		st.texture_margin_top = 8.0
		st.texture_margin_bottom = 12.0
		st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.modulate_color = tint
		return st
	return _make_fallback_flat(Color(0.058, 0.052, 0.072, 0.94), COL_GOLD_LINE, 6, 1, pad_x, pad_y)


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


static func make_minimap_frame(pad: int = 10) -> StyleBox:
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
# 3. High-Level Button Stylers, Scroll Rollers & Woodblock Portrait Frames
# =============================================================================

static func apply_urushi_button(
	btn: Button,
	tint: Color = Color.WHITE,
	pad_x: int = 12,
	pad_y: int = 6,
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
	var bf := get_ui_bold_font()
	if bf != null:
		btn.add_theme_font_override("font", bf)
	btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT if active else COL_HEADING)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", Color(0.58, 0.54, 0.49, 0.72))

	if with_juice:
		attach_button_juice(btn, 1.025, 0.975)


static func apply_hanko_button(
	btn: Button,
	pad_x: int = 16,
	pad_y: int = 7,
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
	var df := get_display_font()
	if df != null:
		btn.add_theme_font_override("font", df)
	btn.add_theme_color_override("font_color", Color(1.0, 0.975, 0.90))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.995, 0.94))
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_disabled_color", Color(0.75, 0.65, 0.60, 0.70))

	if with_juice:
		attach_button_juice(btn, 1.025, 0.975)


static func apply_washi_button(
	btn: Button,
	active: bool = false,
	accent_border: Color = COL_VERMILION,
	pad_x: int = 12,
	pad_y: int = 6
) -> void:
	var bg_norm := Color(0.94, 0.88, 0.76, 0.98) if not active else Color(0.99, 0.95, 0.85, 1.0)
	var bg_hov := Color(0.99, 0.95, 0.86, 1.0)
	var bg_prs := Color(0.88, 0.80, 0.66, 1.0)
	var bd_norm := accent_border if active else Color(0.54, 0.43, 0.28, 0.72)
	var bw := 2 if active else 1

	btn.add_theme_stylebox_override("normal", _make_fallback_flat(bg_norm, bd_norm, 6, bw, pad_x, pad_y))
	btn.add_theme_stylebox_override("hover", _make_fallback_flat(bg_hov, accent_border, 6, 2, pad_x, pad_y))
	btn.add_theme_stylebox_override("pressed", _make_fallback_flat(bg_prs, accent_border, 6, 2, pad_x, pad_y))
	btn.add_theme_stylebox_override("focus", _make_fallback_flat(bg_hov, accent_border, 6, 2, pad_x, pad_y))
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var bf := get_ui_bold_font()
	if bf != null:
		btn.add_theme_font_override("font", bf)
	btn.add_theme_color_override("font_color", COL_CRIMSON_INK if active else COL_SUMI_INK)
	btn.add_theme_color_override("font_hover_color", COL_CRIMSON_INK)
	btn.add_theme_color_override("font_pressed_color", COL_SUMI_INK)
	attach_button_juice(btn, 1.02, 0.98)


static func make_woodblock_portrait(
	icon_tex: Texture2D,
	frame_sz: float = 54.0,
	icon_sz: float = 48.0,
	border_col: Color = COL_GOLD_LINE,
	is_circle: bool = false,
	dimmed: bool = false
) -> Dictionary:
	# Warm aged washi woodblock print plaque: eliminates harsh white icon sticker boxes!
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(frame_sz, frame_sz)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var rad: int = int(frame_sz * 0.5) if is_circle else 7
	var pad: int = maxi(2, int((frame_sz - icon_sz) * 0.5))
	var bg_col := Color(0.84, 0.78, 0.67, 0.94) if dimmed else Color(0.935, 0.888, 0.780, 0.98)
	var fst := _make_fallback_flat(bg_col, border_col, rad, 2, pad, pad)
	frame.add_theme_stylebox_override("panel", fst)

	var tr := TextureRect.new()
	tr.texture = icon_tex
	tr.custom_minimum_size = Vector2(icon_sz, icon_sz)
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Warm aged cream multiply tint turns white icon backgrounds into authentic Edo woodblock paper!
	tr.modulate = Color(0.55, 0.50, 0.45, 0.72) if dimmed else Color(0.955, 0.908, 0.805, 1.0)
	frame.add_child(tr)
	return { "frame": frame, "icon": tr }


static func make_jiku_roller(width: float = 20.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load_ui_tex("scroll_jiku_cap.png")
	tr.custom_minimum_size = Vector2(width, 0.0)
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func make_brush_divider(height: float = 10.0, tint: Color = Color.WHITE) -> TextureRect:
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


static func reveal_modal_centered(node: CanvasItem, dur: float = 0.16) -> void:
	# Pure opacity fade — NEVER scales a CenterContainer child (prevents top-left pivot shift bug!)
	if node == null or not node.is_inside_tree():
		return
	node.modulate.a = 0.0
	var tw := node.create_tween()
	tw.tween_property(node, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# =============================================================================
# 4. Tactile Spring Button Micro-Motion + Soft Koto Hover Tick
# =============================================================================

static func attach_button_juice(btn: BaseButton, hover_scale: float = 1.025, press_scale: float = 0.975) -> void:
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
		var prev_var: Variant = btn.get_meta("_jp_tween") if btn.has_meta("_jp_tween") else null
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
# 5. Okami / Shogun 2 Animated Kanji Calligraphy Event Callout Overlay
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
		offset_left = -470.0
		offset_right = 470.0
		offset_top = 74.0
		offset_bottom = 198.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

		_wrap = Control.new()
		_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
		_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.pivot_offset = Vector2(470.0, 62.0)
		add_child(_wrap)

		_bg_rect = TextureRect.new()
		_bg_rect.texture = JapaneseUiTheme.load_ui_tex("banner_calligraphy_bg.png")
		_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.add_child(_bg_rect)

		_kanji_lbl = Label.new()
		_kanji_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		_kanji_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_kanji_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var kf := JapaneseUiTheme.get_kanji_font()
		if kf != null:
			_kanji_lbl.add_theme_font_override("font", kf)
		_kanji_lbl.add_theme_font_size_override("font_size", 82)
		_kanji_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.44, 0.25))
		_kanji_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.add_child(_kanji_lbl)

		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 108.0
		vb.offset_right = -108.0
		vb.offset_top = 18.0
		vb.offset_bottom = -16.0
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 4)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wrap.add_child(vb)

		_headline_lbl = Label.new()
		_headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_headline_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		JapaneseUiTheme.style_display_label(_headline_lbl, 25, Color(1.0, 0.94, 0.74, 1.0), true)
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
		JapaneseUiTheme.style_ui_bold_label(_sub_lbl, 14, Color(0.96, 0.92, 0.84, 0.96), true)
		_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(_sub_lbl)

		# Place red Hanko seal cleanly outside the right text safe-margin so long Russian headlines NEVER overlap it!
		_hanko_rect = JapaneseUiTheme.make_hanko_stamp(Vector2(48.0, 48.0), -6.0)
		_hanko_rect.anchor_left = 1.0
		_hanko_rect.anchor_right = 1.0
		_hanko_rect.anchor_top = 0.5
		_hanko_rect.anchor_bottom = 0.5
		_hanko_rect.offset_left = -84.0
		_hanko_rect.offset_right = -36.0
		_hanko_rect.offset_top = -24.0
		_hanko_rect.offset_bottom = 24.0
		_hanko_rect.pivot_offset = Vector2(24.0, 24.0)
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
		var h_txt: String = str(item["headline"])
		_headline_lbl.text = h_txt
		var h_sz: int = 25 if h_txt.length() <= 34 else (21 if h_txt.length() <= 52 else 18)
		_headline_lbl.add_theme_font_size_override("font_size", h_sz)
		_headline_lbl.add_theme_color_override("font_color", accent.lerp(Color(1.0, 0.97, 0.88), 0.48))
		var sub_txt: String = str(item["subtitle"])
		_sub_lbl.text = sub_txt
		_sub_lbl.visible = not sub_txt.is_empty()
		_divider_rect.modulate = Color(accent.r, accent.g, accent.b, 0.95)
		_bg_rect.modulate = Color(1.0, 1.0, 1.0, 0.99).lerp(Color(accent.r, accent.g, accent.b, 0.99), 0.12)

		_wrap.pivot_offset = _wrap.size * 0.5 if _wrap.size.x > 10.0 else Vector2(360.0, 62.0)
		_wrap.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_wrap.scale = Vector2(0.86, 0.86)
		_wrap.position = Vector2(0.0, -14.0)

		_hanko_rect.scale = Vector2(1.45, 1.45)
		_hanko_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)

		var hold_t: float = maxf(0.6, float(item["hold"]))
		_active_tween = create_tween()
		_active_tween.set_parallel(true)
		_active_tween.tween_property(_wrap, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_wrap, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_wrap, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(_hanko_rect, "modulate:a", 1.0, 0.14).set_delay(0.08)
		_active_tween.tween_property(_hanko_rect, "scale", Vector2.ONE, 0.18).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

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
