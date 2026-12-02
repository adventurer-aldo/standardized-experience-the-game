class_name UI
extends RefCounted

## Shared look for screens built in code, so they line up with each other: one palette,
## one spacing scale, Bootstrap-like buttons (primary / secondary / danger / link) and cards.
## On phones the same calls give the iOS look instead (see themes/mobile.tres): system colors,
## larger touch-sized type and spacing, capsule buttons that sink when pressed.

## Phone (iOS-style) look. Same rule as Main.is_mobile(), usable before Main exists.
static var IOS:= OS.has_feature("mobile") || "--mobile" in OS.get_cmdline_user_args() || "--desktop-next" in OS.get_cmdline_user_args()

static var PRIMARY:= Color("007aff") if IOS else Color("0b57c3")
static var PRIMARY_DARK:= Color("0062cc") if IOS else Color("08408f")
static var SECONDARY:= Color("8e8e93") if IOS else Color("5f6b7d")
static var DANGER:= Color("ff3b30") if IOS else Color("c62828")
static var SUCCESS:= Color("34c759") if IOS else Color("1f8a3b")
static var INK:= Color.BLACK if IOS else Color("1d2a44")
static var MUTED:= Color(0.235, 0.235, 0.263, 0.6) if IOS else Color(0.11, 0.16, 0.27, 0.55)
static var SURFACE:= Color.WHITE if IOS else Color(1, 1, 1, 0.92)
static var LINE:= Color(0.235, 0.235, 0.263, 0.16) if IOS else Color("d5dce8")

## Spacing scale (px).
static var GAP_S:= 10 if IOS else 6
static var GAP:= 20 if IOS else 12
static var GAP_L:= 32 if IOS else 20
static var RADIUS:= 22 if IOS else 8
## Type scale: desktop sizes are multiplied by this on phones.
static var TYPE_SCALE:= 1.75 if IOS else 1.0

const PRESS_FEEDBACK = "res://scenes/mobile/ui/press_feedback.gd"

enum Kind { PRIMARY, SECONDARY, DANGER, LINK }

static func button(text: String, callback: Callable = Callable(), kind:= Kind.PRIMARY) -> Button:
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size.y = 36 if !IOS else 0
	style_button(b, kind)
	if callback.is_valid(): b.pressed.connect(callback)
	return b

static func style_button(b: Button, kind:= Kind.PRIMARY) -> void:
	if IOS:
		# The phone theme has a variation for each kind; the button sinks when pressed.
		b.theme_type_variation = {Kind.PRIMARY: &"FilledButton", Kind.SECONDARY: &"Button",
			Kind.DANGER: &"DestructiveButton", Kind.LINK: &"PlainButton"}[kind]
		if !b.get_children().any(func (c): return c.get_script() != null && c.get_script().resource_path == PRESS_FEEDBACK):
			b.add_child(load(PRESS_FEEDBACK).new())
		return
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
	l.add_theme_font_size_override("font_size", int(size * TYPE_SCALE))
	l.add_theme_color_override("font_color", color)
	return l

static func card_style(bg:= SURFACE, border:= LINE, radius:= RADIUS * 1.5) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	if IOS:
		# Inset-grouped cell: white, rounded, a whisper of shadow instead of a border.
		style.bg_color = bg
		style.set_corner_radius_all(int(radius))
		style.corner_detail = 10
		style.shadow_color = Color(0.11, 0.12, 0.2, 0.06)
		style.shadow_size = 16
		style.shadow_offset = Vector2(0, 5)
		style.set_content_margin_all(GAP + 4)
		return style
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
	if IOS: return edit # The phone theme draws iOS fields.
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
