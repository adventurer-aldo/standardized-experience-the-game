extends ColorRect

## The clock shown in the rush/panic. Its text flashes red while set_warning(true).
var warning:= false

func set_time_string(to: String) -> void:
	$HBoxC/TimeLabel.text = to

func set_warning(on: bool) -> void:
	if on == warning: return
	warning = on
	$WarnAnim.play("warn_text" if on else "RESET")

func _on_ticking_anim_animation_finished(_anim_name: StringName) -> void:
	$TickingAnim.play("ticktock")

func stop() -> void:
	$TickingAnim.stop()
	set_warning(false)

func display() -> void:
	$DisplayAnim.play("display")
	$TickingAnim.play("ticktock")

func reset() -> void:
	$DisplayAnim.play("RESET")

func start_warning_text() -> void:
	set_warning(true)

func _on_warn_anim_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"warn_text" && warning: $WarnAnim.play("warn_text")
