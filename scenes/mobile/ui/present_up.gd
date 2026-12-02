extends Node

## Its parent arrives like a full-screen iOS modal: it rises from below and settles.

func _ready() -> void:
	var target = get_parent() as Control
	if target == null: return
	await get_tree().process_frame
	var height = target.get_viewport_rect().size.y
	target.position.y = height
	var tween = target.create_tween()
	tween.tween_property(target, "position:y", 0.0, 0.6).set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)
	Motion.haptic(6)
