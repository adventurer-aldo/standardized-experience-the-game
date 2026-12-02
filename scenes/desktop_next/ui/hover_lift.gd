extends Node

## Desktop Next: the pointer resting on the parent lifts it a touch and lets it settle back when
## it leaves, with the same spring as a press. Checked by position each frame, so children that
## take the mouse (a tap catcher, buttons) don't make it flicker.

@export var lift:= 1.035
## The node whose rectangle counts as "over" (the parent when empty).
@export var area_path: NodePath

var target: Control
var area: Control
var over:= false
var tween: Tween

func _ready() -> void:
	target = get_parent() as Control
	area = get_node_or_null(area_path) as Control if !area_path.is_empty() else target
	if target == null || area == null: set_process(false)

func _process(_delta: float) -> void:
	if !target.is_visible_in_tree(): return
	var now = area.get_global_rect().has_point(area.get_global_mouse_position())
	if now == over: return
	over = now
	# A press springs back to this size (see Motion.press).
	target.set_meta("rest_scale", lift if over else 1.0)
	Motion.center_pivot(target)
	if tween != null: tween.kill()
	tween = target.create_tween()
	tween.tween_property(target, "scale", Vector2.ONE * (lift if over else 1.0), 0.45).set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)
