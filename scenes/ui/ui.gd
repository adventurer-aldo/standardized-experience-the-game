class_name UI
extends RefCounted

## Shared look for screens built in code, so they line up with each other: one palette,
## one spacing scale, Bootstrap-like buttons (primary / secondary / danger / link) and cards.

const PRIMARY = Color("0b57c3")
const PRIMARY_DARK = Color("08408f")
const SECONDARY = Color("5f6b7d")
const DANGER = Color("c62828")
const SUCCESS = Color("1f8a3b")
const INK = Color("1d2a44")
const MUTED = Color(0.11, 0.16, 0.27, 0.55)
const SURFACE = Color(1, 1, 1, 0.92)
const LINE = Color("d5dce8")

## Spacing scale (px).
const GAP_S = 6
const GAP = 12
const GAP_L = 20
const RADIUS = 8

enum Kind { PRIMARY, SECONDARY, DANGER, LINK }

static func button(text: String, callback: Callable = Callable(), kind:= Kind.PRIMARY) -> Button:
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size.y = 36
	style_button(b, kind)
	if callback.is_valid(): b.pressed.connect(callback)
	return b

static func style_button(b: Button, kind:= Kind.PRIMARY) -> void:
	var color = {Kind.PRIMARY: PRIMARY, Kind.SECONDARY: SECONDARY, Kind.DANGER: DANGER, Kind.LINK: Color(0, 0, 0, 0)}[kind]
	var text_color = PRIMARY if kind == Kind.LINK else Color.WHITE
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style = StyleBoxFlat.new()
		style.bg_color = color
		if state == "hover": style.bg_color = color.darkened(0.12) if kind != Kind.LINK else Color(PRIMARY, 0.08)
		if state == "pressed": style.bg_color = color.darkened(0.25) if kind != Kind.LINK else Color(PRIMARY, 0.15)
		if state == "disabled": style.bg_color = Color(color, 0.45)
		if state == "focus":
			style.bg_color = Color(0, 0, 0, 0)
			style.draw_center = false
			style.border_color = Color(PRIMARY, 0.6) if kind == Kind.LINK else Color(1, 1, 1, 0.85)
			style.set_border_width_all(2)
			style.set_expand_margin_all(1)
		style.set_corner_radius_all(RADIUS)
		style.content_margin_left = 14
		style.content_margin_right = 14
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		b.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, text_color)
	b.add_theme_color_override("font_disabled_color", Color(text_color, 0.6))

static func label(text: String, size:= 16, color:= INK, align:= HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l = Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func card_style(bg:= SURFACE, border:= LINE, radius:= RADIUS * 1.5) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(int(radius))
	style.set_content_margin_all(GAP)
	return style

static func card(bg:= SURFACE) -> PanelContainer:
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", card_style(bg))
	return panel

static func hbox(separation:= GAP) -> HBoxContainer:
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box

static func vbox(separation:= GAP) -> VBoxContainer:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box

## A margin container filling its parent.
static func page(margins:= Vector4(GAP_L, GAP_L, GAP_L, GAP_L)) -> MarginContainer:
	var m = MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", int(margins.x))
	m.add_theme_constant_override("margin_top", int(margins.y))
	m.add_theme_constant_override("margin_right", int(margins.z))
	m.add_theme_constant_override("margin_bottom", int(margins.w))
	return m

static func line_edit(placeholder: String) -> LineEdit:
	var edit = LineEdit.new()
	edit.placeholder_text = placeholder
	edit.custom_minimum_size.y = 36
	var style = card_style(Color.WHITE, LINE, RADIUS)
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	edit.add_theme_stylebox_override("normal", style)
	var focus = style.duplicate()
	focus.border_color = PRIMARY
	focus.set_border_width_all(2)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_placeholder_color", MUTED)
	edit.add_theme_color_override("caret_color", PRIMARY)
	return edit

static func spacer() -> Control:
	var c = Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c
