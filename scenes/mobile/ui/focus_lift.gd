extends Node

## Shows which tile is the selected one: while its parent has focus it lifts a little and wears a
## bright ring with a soft glow; the others settle back.

@export var ring_color:= Color(1, 1, 1, 0.95)
@export var glow_color:= Color(0, 0.47843137, 1, 0.5)
@export var radius:= 34
@export var lift:= 1.04

var target: Control
var ring: Panel
var tween: Tween

func _ready() -> void:
	target = get_parent() as Control
	if target == null: return
	ring = Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.draw_center = false
	style.set_border_width_all(5)
	style.border_color = ring_color
	style.set_corner_radius_all(radius)
	style.corner_detail = 12
	style.set_expand_margin_all(4)
	style.shadow_color = glow_color
	style.shadow_size = 22
	ring.add_theme_stylebox_override("panel", style)
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.modulate.a = 0.0
	target.add_child.call_deferred(ring)
	target.focus_entered.connect(show_focus.bind(true))
	target.focus_exited.connect(show_focus.bind(false))

func show_focus(on: bool) -> void:
	if tween != null: tween.kill()
	target.set_meta("rest_scale", lift if on else 1.0)
	Motion.center_pivot(target)
	tween = target.create_tween().set_parallel()
	tween.tween_property(ring, "modulate:a", 1.0 if on else 0.0, 0.2)
	tween.tween_property(target, "scale", Vector2.ONE * (lift if on else 1.0), 0.5).set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)
