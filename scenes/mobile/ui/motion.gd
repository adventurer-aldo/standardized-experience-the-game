class_name Motion
extends RefCounted

## Phone motion vocabulary, after UIKit's spring animations: things settle with a soft spring,
## presses sink a little and bounce back, content arrives with a short fade-and-rise.
## Every phone helper in scenes/mobile/ui goes through here so timings stay consistent.

## A gentle spring (UIKit's default "damping 0.8"): quick start, tiny overshoot.
const SPRING = Tween.TRANS_SPRING
## Ease used for anything that only needs to get out of the way.
const QUICK = Tween.TRANS_QUINT
const SETTLE_TIME = 0.55
const PRESS_SCALE = 0.955

## Keeps scaling around the middle of `control`, whatever its size becomes.
static func center_pivot(control: Control) -> void:
	control.pivot_offset = control.size / 2.0

## Pops `control` in: fades from clear while springing up from `from_scale`.
static func pop_in(control: Control, delay:= 0.0, from_scale:= 0.9) -> Tween:
	center_pivot(control)
	control.modulate.a = 0.0
	control.scale = Vector2.ONE * from_scale
	var tween = control.create_tween().set_parallel()
	tween.tween_property(control, "modulate:a", 1.0, 0.28).set_delay(delay).set_trans(QUICK).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, SETTLE_TIME).set_delay(delay).set_trans(SPRING).set_ease(Tween.EASE_OUT)
	return tween

## A quick bump, for numbers or badges that just changed.
static func bump(control: Control, amount:= 1.12) -> Tween:
	center_pivot(control)
	var tween = control.create_tween()
	tween.tween_property(control, "scale", Vector2.ONE * amount, 0.09).set_trans(QUICK).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, 0.5).set_trans(SPRING).set_ease(Tween.EASE_OUT)
	return tween

## Finger down: sink. Finger up: spring back.
## (A control that rests bigger, like a selected tile, keeps "rest_scale" in its metadata.)
static func press(control: Control, down: bool, pressed_scale:= PRESS_SCALE) -> Tween:
	center_pivot(control)
	var rest: float = control.get_meta("rest_scale", 1.0)
	var tween = control.create_tween()
	if down:
		tween.tween_property(control, "scale", Vector2.ONE * rest * pressed_scale, 0.12).set_trans(QUICK).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_property(control, "scale", Vector2.ONE * rest, SETTLE_TIME).set_trans(SPRING).set_ease(Tween.EASE_OUT)
	return tween

## A light tap of the Taptic Engine (no-op where the device can't vibrate).
static func haptic(strength_ms:= 8) -> void:
	if OS.has_feature("mobile"): Input.vibrate_handheld(strength_ms, 0.4)
