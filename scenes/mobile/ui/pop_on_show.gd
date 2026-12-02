extends Node

## Springs its parent in whenever it becomes visible (buttons that appear after grading, badges).

@export var from_scale:= 0.6

func _ready() -> void:
	var target = get_parent() as Control
	if target == null: return
	target.visibility_changed.connect(func ():
		if target.visible: Motion.pop_in(target, 0.0, from_scale))
