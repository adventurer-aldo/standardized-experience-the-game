class_name Appearance
extends RefCounted

## Light and dark looks for the phone layout. The dark look isn't a second hand-made theme: it is
## derived from the light one (themes/mobile.tres) with the iOS dark palette, and every screen is
## adapted as it appears — backgrounds go black, cards dark gray, text white; tints and colorful
## cards stay. Nodes in the "keep_light" group (the exam paper) and everything under them stay light.
## Main checks the setting now and then and when it's changed (Main.refresh_appearance()).

enum Mode { DEVICE, LIGHT, DARK, CLOCK }
const MODE_NAMES = ["Match the device", "Light", "Dark", "By the clock"]
const LIGHT_THEME = "res://themes/mobile.tres"
const FROSTED = "res://materials/frosted.tres"
const FROSTED_DARK = "res://materials/frosted_dark.tres"
const KEEP_LIGHT = &"keep_light"
## Saved light values of whatever was adapted, so switching back restores them exactly.
const SAVED = &"appearance_light"

static var _dark_theme: Theme

static func device_supported() -> bool:
	return DisplayServer.is_dark_mode_supported()

## Whether the dark look applies now, by the user's setting.
static func wants_dark() -> bool:
	var data = Main.data if Engine.get_main_loop() != null else null
	var mode = data.appearance if data != null else Mode.DEVICE
	match mode:
		Mode.LIGHT: return false
		Mode.DARK: return true
		Mode.CLOCK:
			var hour = Time.get_datetime_dict_from_system()["hour"]
			var from = 12 + data.dark_hour
			return hour >= from || hour < data.dark_hour
	return device_supported() && DisplayServer.is_dark_mode()

# ------------------------------------------------------------------------------
# Color mapping (iOS dark palette)
# ------------------------------------------------------------------------------
static func gray(c: Color) -> bool:
	return c.s < 0.12

## Surfaces: white cards become elevated gray, grouped backgrounds black, fills a bit stronger.
static func dark_fill(c: Color) -> Color:
	if !gray(c): return c
	# Surfaces meant to be dark (the timer island, number badges) stay dark.
	if c.v < 0.2 && c.a > 0.5: return c
	if c.v >= 0.99: return Color(0.11, 0.11, 0.118, c.a)
	if c.v >= 0.93: return Color(0, 0, 0, c.a)
	if c.v > 0.4: return Color(c.r, c.g, c.b, minf(c.a * 2.0, 1.0))
	return Color(1.0 - c.r, 1.0 - c.g, 1.0 - c.b, c.a)

## Text and icons: dark ink becomes light; white (on color) stays white.
static func dark_ink(c: Color) -> Color:
	if c.v >= 0.6: return c
	if !gray(c):
		# Dark tinted ink (slate, navy) turns into a light tint of the same hue.
		return Color.from_hsv(c.h, c.s * 0.35, 0.92, c.a) if c.v < 0.45 else c
	return Color(1.0 - c.r * 0.35, 1.0 - c.g * 0.35, 1.0 - c.b * 0.3, c.a)

## Outlines: hairlines turn light, bright glass rims turn faint.
static func dark_line(c: Color) -> Color:
	if !gray(c): return c
	if c.v >= 0.9: return Color(1, 1, 1, c.a * 0.14)
	return Color(1.0 - c.r, 1.0 - c.g, 1.0 - c.b, c.a)

## Shadows and outlines keep their color.
static func is_shade(item: String) -> bool:
	return item.contains("shadow") || item.contains("outline")

static func dark_style(style: StyleBox) -> StyleBox:
	if !(style is StyleBoxFlat): return style
	var flat: StyleBoxFlat = style.duplicate()
	flat.bg_color = dark_fill(flat.bg_color)
	flat.border_color = dark_line(flat.border_color)
	return flat

static func dark_theme() -> Theme:
	if _dark_theme != null: return _dark_theme
	var light: Theme = load(LIGHT_THEME)
	_dark_theme = light.duplicate(true)
	for type in _dark_theme.get_color_type_list():
		for item in _dark_theme.get_color_list(type):
			if is_shade(item): continue
			_dark_theme.set_color(item, type, dark_ink(_dark_theme.get_color(item, type)))
	var seen = {}
	for type in _dark_theme.get_stylebox_type_list():
		for item in _dark_theme.get_stylebox_list(type):
			var style = _dark_theme.get_stylebox(item, type)
			if !seen.has(style): seen[style] = dark_style(style)
			_dark_theme.set_stylebox(item, type, seen[style])
	# The segmented control's thumb: white on the light gray track, but the generic mapping would
	# make it the same near-black as the dark track, and the sliding highlight would vanish.
	# iOS lifts it to a lighter gray instead.
	if _dark_theme.has_stylebox("panel", "Pill"):
		var thumb = _dark_theme.get_stylebox("panel", "Pill")
		if thumb is StyleBoxFlat:
			thumb = thumb.duplicate()
			thumb.bg_color = Color(0.39, 0.39, 0.41)
			thumb.shadow_color = Color(0, 0, 0, 0.35)
			_dark_theme.set_stylebox("panel", "Pill", thumb)
	return _dark_theme

# ------------------------------------------------------------------------------
# Adapting nodes
# ------------------------------------------------------------------------------
static func kept_light(node: Node) -> bool:
	while node != null:
		if node.is_in_group(KEEP_LIGHT): return true
		node = node.get_parent()
	return false

## Adapts one node (not its children) to the look.
static func adapt(node: Node, dark: bool) -> void:
	if node.has_method("apply_appearance"): node.apply_appearance(dark)
	if !(node is CanvasItem) || kept_light(node): return
	var item: CanvasItem = node
	if item.material != null:
		if dark && item.material.resource_path == FROSTED: item.material = load(FROSTED_DARK)
		elif !dark && item.material.resource_path == FROSTED_DARK: item.material = load(FROSTED)
	if dark: darken(item)
	else: restore(item)

static func darken(item: CanvasItem) -> void:
	if item.has_meta(SAVED): return
	var saved = {}
	if item is Control:
		var control: Control = item
		if control.theme != null && control.theme.resource_path == LIGHT_THEME:
			saved["theme"] = control.theme
			control.theme = dark_theme()
		for prop in control.get_property_list():
			var name: String = prop["name"]
			if name.begins_with("theme_override_colors/"):
				var key = name.get_slice("/", 1)
				if control.has_theme_color_override(key) && !is_shade(key):
					var c = control.get_theme_color(key)
					saved[name] = c
					control.add_theme_color_override(key, dark_ink(c))
			elif name.begins_with("theme_override_styles/"):
				var key = name.get_slice("/", 1)
				if control.has_theme_stylebox_override(key):
					var style = control.get_theme_stylebox(key)
					saved[name] = style
					control.add_theme_stylebox_override(key, dark_style(style))
		if control is Label && control.label_settings != null:
			saved["label_settings"] = control.label_settings
			var settings: LabelSettings = control.label_settings.duplicate()
			settings.font_color = dark_ink(settings.font_color)
			control.label_settings = settings
	if item is ColorRect:
		saved["color"] = item.color
		item.color = dark_fill(item.color)
	if !saved.is_empty(): item.set_meta(SAVED, saved)

static func restore(item: CanvasItem) -> void:
	if !item.has_meta(SAVED): return
	var saved: Dictionary = item.get_meta(SAVED)
	for key in saved:
		if key.begins_with("theme_override_colors/"): item.add_theme_color_override(key.get_slice("/", 1), saved[key])
		elif key.begins_with("theme_override_styles/"): item.add_theme_stylebox_override(key.get_slice("/", 1), saved[key])
		else: item.set(key, saved[key])
	item.remove_meta(SAVED)

## Adapts a whole branch.
static func adapt_tree(root: Node, dark: bool) -> void:
	adapt(root, dark)
	for child in root.get_children(true): adapt_tree(child, dark)
