class_name UIStyle
extends RefCounted
## Shared look for menus: translucent deep-sea glass panels, cyan accents.

const ACCENT := Color(0.35, 0.9, 1.0)
const TEXT := Color(0.88, 0.95, 1.0)
const DIM := Color(0.6, 0.72, 0.8)

static var _theme: Theme


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 18
	# buttons
	var bn := _box(Color(0.06, 0.16, 0.22, 0.55), Color(0.35, 0.9, 1.0, 0.0), 6)
	var bh := _box(Color(0.1, 0.3, 0.4, 0.75), Color(0.35, 0.9, 1.0, 0.9), 6)
	var bp := _box(Color(0.15, 0.45, 0.55, 0.85), Color(0.5, 1.0, 1.0, 1.0), 6)
	for st in [bn, bh, bp]:
		st.content_margin_left = 18
		st.content_margin_right = 18
		st.content_margin_top = 10
		st.content_margin_bottom = 10
	bh.border_width_left = 3
	bp.border_width_left = 3
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("focus", "Button", bh)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_font_size("font_size", "Button", 20)
	# labels
	t.set_color("font_color", "Label", TEXT)
	# sliders
	var track := _box(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := _box(Color(ACCENT, 0.75), Color(0, 0, 0, 0), 3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _dot(16, ACCENT))
	t.set_icon("grabber_highlight", "HSlider", _dot(18, Color.WHITE))
	# option button / popup
	t.set_stylebox("normal", "OptionButton", bn)
	t.set_stylebox("hover", "OptionButton", bh)
	t.set_stylebox("pressed", "OptionButton", bp)
	t.set_stylebox("focus", "OptionButton", bh)
	t.set_stylebox("panel", "PopupMenu", _box(Color(0.03, 0.1, 0.14, 0.97), Color(ACCENT, 0.5), 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("hover", "PopupMenu", _box(Color(0.1, 0.3, 0.4, 0.9), Color(0, 0, 0, 0), 4))
	# check buttons
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", Color.WHITE)
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	var cb_n := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4)
	cb_n.content_margin_top = 6
	cb_n.content_margin_bottom = 6
	var cb_h := _box(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 4)
	cb_h.content_margin_top = 6
	cb_h.content_margin_bottom = 6
	for s in ["normal", "pressed", "hover_pressed"]:
		t.set_stylebox(s, "CheckButton", cb_n)
	t.set_stylebox("hover", "CheckButton", cb_h)
	t.set_stylebox("hover_pressed", "CheckButton", cb_h)
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	t.set_color("font_hover_pressed_color", "CheckButton", Color.WHITE)
	t.set_font_size("font_size", "CheckButton", 16)
	# scroll bars
	t.set_stylebox("scroll", "VScrollBar", _box(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 4))
	t.set_stylebox("grabber", "VScrollBar", _box(Color(ACCENT, 0.4), Color(0, 0, 0, 0), 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(Color(ACCENT, 0.7), Color(0, 0, 0, 0), 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", _box(Color(ACCENT, 0.9), Color(0, 0, 0, 0), 4))
	_theme = t
	return t


static func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_corner_radius_all(radius)
	return s


static func _dot(size: int, c: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(c, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Glass side panel (left edge, full height) returning the inner VBox.
static func side_panel(parent: Control, width := 460.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.offset_right = width
	var sb := _box(Color(0.015, 0.06, 0.09, 0.72), Color(ACCENT, 0.45), 0)
	sb.border_width_right = 2
	sb.content_margin_left = 40
	sb.content_margin_right = 36
	sb.content_margin_top = 44
	sb.content_margin_bottom = 32
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	return vb


static func label(text: String, size: int, color := TEXT, spacing := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if spacing != 0:
		var fv := FontVariation.new()
		fv.base_font = ThemeDB.fallback_font
		fv.spacing_glyph = spacing
		fv.variation_embolden = 0.6 if size >= 40 else 0.0
		l.add_theme_font_override("font", fv)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


static func divider() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(ACCENT, 0.3)
	r.custom_minimum_size = Vector2(0, 1)
	return r


static func blur_backdrop(parent: Control, lod: float, side_shade := 0.0) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ui_blur.gdshader")
	m.set_shader_parameter("lod", lod)
	m.set_shader_parameter("side_shade", side_shade)
	r.material = m
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(r)
	return r
