extends Node

## Bumps its parent Label each time its text changes (a score counting up, a counter).

var target: Label
var last:= ""

func _ready() -> void:
	target = get_parent() as Label
	if target != null: last = target.text

func _process(_delta: float) -> void:
	if target == null || target.text == last: return
	last = target.text
	if !last.is_empty(): Motion.bump(target, 1.18)
