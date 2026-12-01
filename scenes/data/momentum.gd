extends Node
class_name Momentum

## Hidden "might" meter for the question editor.
## Every action adds momentum; it drains constantly. Crossing `enter_threshold`
## switches to the groovy track, falling under `exit_threshold` switches back.
##
## To remove the feature: delete this node from the scene. Callers go through
## `add()` via get_node_or_null, so nothing else breaks.
## To change what builds momentum: edit `gains` (in the inspector or here).

signal might_started
signal might_ended

## How much each kind of action adds. Keys are what callers pass to add().
@export var gains: Dictionary[StringName, float] = {
	&"new_question": 60.0,
	&"edit_question": 25.0,
	&"delete_question": -25.0, # Negative gains take momentum away.
}
## Momentum lost per second.
@export var decay_per_second := 1.0
@export var max_momentum := 300.0
## Reaching this turns might on.
@export var enter_threshold := 150.0
## Dropping below this turns might off. Lower than enter_threshold so it doesn't flicker.
@export var exit_threshold := 60.0
## Plays "might" / "calm" crossfades. Leave empty to only emit signals.
@export var transitions: AnimationPlayer
## Turn off to keep counting but never touch the music.
@export var affects_music := true

var momentum := 0.0
var might_mode := false

func add(kind: StringName) -> void:
	if !gains.has(kind):
		push_warning("Momentum: unknown action '%s'" % kind)
		return
	momentum = clampf(momentum + gains[kind], 0.0, max_momentum)
	if !might_mode && momentum >= enter_threshold:
		_set_might(true)
	elif might_mode && momentum < exit_threshold:
		_set_might(false)

func _process(delta: float) -> void:
	if momentum <= 0.0: return
	momentum = maxf(momentum - decay_per_second * delta, 0.0)
	if might_mode && momentum < exit_threshold:
		_set_might(false)

func _set_might(on: bool) -> void:
	might_mode = on
	if affects_music && transitions != null:
		transitions.play("might" if on else "calm")
	if on: might_started.emit()
	else: might_ended.emit()
