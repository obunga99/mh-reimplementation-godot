class_name UITheme
extends RefCounted
## Shared procedural UI theme (clean-room, flat colors). Applied at the App root.

static var _cached: Theme = null

const COL_BG := Color(0.035, 0.042, 0.055)
const COL_PANEL := Color(0.055, 0.065, 0.082, 0.94)
const COL_TEXT := Color(0.88, 0.91, 0.95)
const COL_DIM := Color(0.58, 0.63, 0.7)
const COL_ACCENT := Color(0.95, 0.72, 0.3)
const COL_ACCENT_SOFT := Color(0.95, 0.72, 0.3, 0.22)
const COL_GOOD := Color(0.5, 0.88, 0.6)
const COL_BAD := Color(0.92, 0.36, 0.32)


static func theme() -> Theme:
	if _cached != null:
		return _cached
	var t := Theme.new()
	t.default_font_size = 20

	t.set_stylebox("normal", "Button", _box(Color(0.1, 0.115, 0.14, 0.95), Color(0.3, 0.34, 0.4), 1, 6, 16, 10))
	t.set_stylebox("hover", "Button", _box(Color(0.16, 0.19, 0.23, 0.98), COL_ACCENT, 2, 6, 16, 10))
	t.set_stylebox("pressed", "Button", _box(Color(0.07, 0.08, 0.1, 1.0), COL_ACCENT, 2, 6, 16, 10))
	t.set_stylebox("disabled", "Button", _box(Color(0.065, 0.07, 0.085, 0.8), Color(0.16, 0.18, 0.2), 1, 6, 16, 10))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), COL_ACCENT, 2, 6, 16, 10))
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.95, 0.82))
	t.set_color("font_pressed_color", "Button", COL_ACCENT)
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.46, 0.5))
	t.set_color("font_focus_color", "Button", Color(1.0, 0.95, 0.82))
	t.set_font_size("font_size", "Button", 20)

	t.set_stylebox("panel", "PanelContainer", _box(COL_PANEL, Color(0.32, 0.37, 0.44, 0.8), 1, 10, 20, 18))
	t.set_stylebox("panel", "Panel", _box(COL_PANEL, Color(0.32, 0.37, 0.44, 0.8), 1, 10, 20, 18))
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_color("font_color", "RichTextLabel", COL_TEXT)
	t.set_font_size("font_size", "Label", 20)

	t.set_color("font_color", "CheckButton", COL_TEXT)
	t.set_color("font_hover_color", "CheckButton", Color(1.0, 0.95, 0.82))
	t.set_color("font_pressed_color", "CheckButton", COL_ACCENT)
	t.set_color("font_focus_color", "CheckButton", Color(1.0, 0.95, 0.82))
	t.set_font_size("font_size", "CheckButton", 20)

	t.set_stylebox("panel", "PopupMenu", _box(Color(0.07, 0.08, 0.1, 0.98), Color(0.35, 0.4, 0.46), 1, 6, 8, 8))
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color(1.0, 0.95, 0.82))

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.14, 0.16, 0.2)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	t.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.85, 0.62, 0.24)
	fill.set_corner_radius_all(4)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.12, 0.14, 0.17)
	pb_bg.set_corner_radius_all(4)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = COL_ACCENT
	pb_fill.set_corner_radius_all(4)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	_cached = t
	return t


static func _box(bg: Color, border: Color, border_width: int, radius: int, margin_h: int, margin_v: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(margin_h)
	sb.content_margin_right = float(margin_h)
	sb.content_margin_top = float(margin_v)
	sb.content_margin_bottom = float(margin_v)
	return sb


static func label(text: String, size: int = 20, color: Color = COL_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	return l


static func button(text: String, min_width: float = 0.0, min_height: float = 54.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, min_height)
	b.focus_mode = Control.FOCUS_ALL
	return b


static func title(text: String, size: int = 54, color: Color = COL_TEXT) -> Label:
	var l := label(text, size, color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 8)
	return l


static func fmt_time(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	return "%02d:%02d" % [total / 60, total % 60]


static func make_backdrop(parent: Control, dim: float = 1.0) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(COL_BG.r, COL_BG.g, COL_BG.b, dim)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return bg
