extends Node

## Restyles a button the screen's script adds in code (the Library's "Media Library"), so it
## matches the phone look: a tinted capsule with an icon and a short title.

@export var parent_path: NodePath
@export var text:= "Media"
@export var icon: Texture2D
@export var variation: StringName = &"TintedButton"
## A LargeTitle bar the button should scroll away with.
@export var rider_of: NodePath
## Keep it right after this sibling in drawing order (under a nav bar, say).
@export var place_after: NodePath

func _ready() -> void:
	if owner != null: owner.ready.connect(adopt, CONNECT_ONE_SHOT)

func adopt() -> void:
	var parent = get_node_or_null(parent_path)
	if parent == null: return
	for child in parent.get_children():
		if child is Button && child.owner == null:
			child.tooltip_text = child.text
			child.text = text
			child.icon = icon
			child.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			child.theme_type_variation = variation
			for state in ["normal", "hover", "pressed", "focus", "disabled"]:
				child.remove_theme_stylebox_override(state)
			for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
				child.remove_theme_color_override(color)
			if !child.get_children().any(func (c): return c.get_script() == preload("res://scenes/mobile/ui/press_feedback.gd")):
				child.add_child(preload("res://scenes/mobile/ui/press_feedback.gd").new())
			var after = get_node_or_null(place_after)
			if after != null && after.get_parent() == parent: parent.move_child(child, after.get_index() + 1)
			var bar = get_node_or_null(rider_of)
			if bar != null && bar.has_method("add_rider"): bar.add_rider.call_deferred(child)
