extends Node

## Content arrives one item after another: each child of `target` fades in and springs up from a
## smaller size, a beat after the previous one. Children added later (lists filled in code)
## animate too, as they come.

@export var target_path: NodePath = ^".."
@export var step:= 0.045
@export var first_delay:= 0.08
@export var from_scale:= 0.9
## Later items wait no longer than this, so long lists don't drag.
@export var max_delay:= 0.55

var target: Node
var queued:= 0
var last_arrival:= 0

func _ready() -> void:
	target = get_node_or_null(target_path)
	if target == null: return
	for child in target.get_children():
		arrive(child)
	target.child_entered_tree.connect(arrive)

func arrive(child: Node) -> void:
	if !(child is Control) || child == self: return
	var control: Control = child
	control.modulate.a = 0.0
	# Items added in one burst share one cascade; a later burst starts its own.
	if Time.get_ticks_msec() - last_arrival > 300: queued = 0
	last_arrival = Time.get_ticks_msec()
	var delay = minf(first_delay + queued * step, max_delay)
	queued += 1
	await get_tree().process_frame
	if !is_instance_valid(control): return
	Motion.pop_in(control, delay, from_scale)
