class_name SubjectLook
extends RefCounted

## A subject's icon and base color: the picker (in Subject Settings and on the New Subject page)
## and how cards show them. A look is {"icon_path", "icon_mediaset_id", "color"}, as on Subject.

const ICONS_DIR = "res://graphics/icons/"
const DEFAULT_ICON = "res://graphics/icons/books-medical.svg"
const TINT = preload("res://materials/tint_blue.tres")
const WHITEN = preload("res://materials/whiten_shader_material.tres")
## Base colors offered; the card gradients run from one to a neighbouring hue.
const COLORS = [Color("0a84ff"), Color("5e5ce6"), Color("bf5af2"), Color("ff375f"), Color("ff453a"),
	Color("ff9f0a"), Color("ffd60a"), Color("30d158"), Color("00c7be"), Color("64d2ff"), Color("8e8e93")]

static func of(subject: Subject) -> Dictionary:
	return {"icon_path": subject.icon_path, "icon_mediaset_id": subject.icon_mediaset_id, "color": subject.color}

static func apply(look: Dictionary, subject: Subject) -> void:
	subject.icon_path = look.get("icon_path", "")
	subject.icon_mediaset_id = look.get("icon_mediaset_id", 0)
	subject.color = look.get("color", Color(0, 0, 0, 0))

## The two ends of a card gradient for a base color.
static func gradient_of(base: Color) -> Array:
	return [base, Color.from_hsv(fposmod(base.h + 0.07, 1.0), base.s, clampf(base.v * 0.88, 0.0, 1.0))]

## Shows a subject's icon in `rect`: built-in icons are drawn white (on color), its own images as
## they are, filling the space.
static func show_icon(rect: TextureRect, subject: Subject) -> void:
	if subject == null: return
	var texture = subject.get_icon()
	if texture == null: return
	rect.texture = texture
	if subject.icon_mediaset_id > 0 && subject.icon_path.is_empty():
		rect.material = null
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	else:
		rect.material = WHITEN

static func icon_paths() -> Array:
	var names = Array(ResourceLoader.list_directory(ICONS_DIR)).filter(func (n: String): return n.ends_with(".svg"))
	names.sort()
	return names.map(func (n): return ICONS_DIR + n)

## Fills `body` with the icon grid and color swatches; picks are written into `look` as they
## happen.
static func build(body: Container, look: Dictionary) -> void:
	body.add_child(UI.label("Icon", 18))
	var icons = HFlowContainer.new()
	icons.add_theme_constant_override("h_separation", UI.GAP_S)
	icons.add_theme_constant_override("v_separation", UI.GAP_S)
	body.add_child(icons)
	var icon_group = ButtonGroup.new()
	var side = 34 * UI.TYPE_SCALE
	for path in icon_paths():
		var option = choice_button(icon_group, Vector2(side, side) * 1.35)
		option.button_pressed = look.get("icon_path", "") == path || (look.get("icon_path", "").is_empty() && look.get("icon_mediaset_id", 0) == 0 && path == DEFAULT_ICON)
		option.tooltip_text = path.get_file().get_basename().replace("-", " ").capitalize()
		var picture = TextureRect.new()
		picture.texture = load(path)
		picture.material = TINT
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(side * 0.3))
		option.add_child(picture)
		option.toggled.connect(func (on: bool):
			if on:
				look["icon_path"] = "" if path == DEFAULT_ICON else path
				look["icon_mediaset_id"] = 0)
		icons.add_child(option)
	var own = UI.button("Own image…", Callable(), UI.Kind.SECONDARY)
	own.pressed.connect(func ():
		MediaPicker.open(body, look.get("icon_mediaset_id", 0), ["image"], func (media_id: int):
			look["icon_mediaset_id"] = media_id
			look["icon_path"] = ""
			var pressed = icon_group.get_pressed_button()
			if pressed != null: pressed.set_pressed_no_signal(false)
			own.text = "Own image ✓", "Subject Icon"))
	if look.get("icon_mediaset_id", 0) > 0: own.text = "Own image ✓"
	body.add_child(own)

	body.add_child(UI.label("Color", 18))
	var colors = HFlowContainer.new()
	colors.add_theme_constant_override("h_separation", UI.GAP_S)
	colors.add_theme_constant_override("v_separation", UI.GAP_S)
	body.add_child(colors)
	var color_group = ButtonGroup.new()
	var current: Color = look.get("color", Color(0, 0, 0, 0))
	var auto = choice_button(color_group, Vector2(side * 2.2, side))
	auto.text = "Auto"
	auto.button_pressed = current.a <= 0.0
	auto.toggled.connect(func (on: bool): if on: look["color"] = Color(0, 0, 0, 0))
	colors.add_child(auto)
	for base in COLORS:
		var swatch = choice_button(color_group, Vector2(side, side), base)
		swatch.button_pressed = current.a > 0.0 && current.is_equal_approx(base)
		swatch.toggled.connect(func (on: bool): if on: look["color"] = base)
		colors.add_child(swatch)
	var custom = ColorPickerButton.new()
	custom.custom_minimum_size = Vector2(side * 2.2, side)
	custom.text = "Custom"
	custom.edit_alpha = false
	custom.color = current if current.a > 0.0 else Color("0a84ff")
	custom.color_changed.connect(func (picked: Color):
		look["color"] = picked
		var pressed = color_group.get_pressed_button()
		if pressed != null: pressed.set_pressed_no_signal(false))
	colors.add_child(custom)

## A round-cornered toggle; filled with `fill` (a color swatch) or plain (holds an icon).
static func choice_button(group: ButtonGroup, size: Vector2, fill:= Color(0, 0, 0, 0)) -> Button:
	var button = Button.new()
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = size
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box = StyleBoxFlat.new()
		box.bg_color = fill if fill.a > 0.0 else Color(0.46, 0.46, 0.5, 0.12)
		box.set_corner_radius_all(int(size.y / 2.0) if fill.a > 0.0 else 14)
		box.corner_detail = 10
		var chosen = state.contains("pressed")
		box.set_border_width_all(3 if chosen else 0)
		box.border_color = UI.PRIMARY if fill.a <= 0.0 else Color.WHITE
		if chosen && fill.a > 0.0:
			box.shadow_color = Color(fill, 0.6)
			box.shadow_size = 8
		if state == "focus": box.draw_center = false
		button.add_theme_stylebox_override(state, box)
	return button
