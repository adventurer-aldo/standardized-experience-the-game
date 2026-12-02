extends CanvasLayer

## Desktop Next's window chrome: a frosted sidebar on the left with the app's places. The
## selection springs to the place on show, a soft highlight follows the pointer, and the whole
## bar slides away on focus screens (the intro, a quiz). Ctrl+1…5 jump between places.
## Screens with the sidebar leave WIDTH free on their left.

const WIDTH = 300.0
## Places in the sidebar, in order: button name -> Main scene key.
const PLACES = {"Home": "main", "Library": "library", "Freestyle": "freestyle", "Journey": "journey", "Sync": "sync"}

var key:= ""
var last_scene: Node
var shown:= false
var busy:= false
var slide: Tween
var pill_tween: Tween
var hover_tween: Tween

func _ready() -> void:
	$Sidebar.position.x = -WIDTH - 40.0
	$Sidebar/Pill.hide()
	$Sidebar/Hover.modulate.a = 0.0
	for button: Button in $Sidebar/Nav.get_children():
		button.pressed.connect(open.bind(PLACES[button.name]))
		button.mouse_entered.connect(hover.bind(button))
		button.mouse_exited.connect(hover.bind(null))
		button.button_down.connect(func (): Motion.press(button, true, 0.97))
		button.button_up.connect(func (): Motion.press(button, false))

var selected:= ""
var was_dark:= false

func _process(_delta: float) -> void:
	if Main.dark != was_dark:
		was_dark = Main.dark
		select(selected, false)
	var scene = get_tree().current_scene
	if scene == last_scene: return
	last_scene = scene
	key = key_of(scene.scene_file_path if scene != null else "")
	set_shown(PLACES.values().has(key))
	select(key, shown && $Sidebar/Pill.visible)

func _unhandled_key_input(event: InputEvent) -> void:
	if !shown || !(event is InputEventKey) || !event.pressed || event.echo: return
	if !event.ctrl_pressed && !event.meta_pressed: return
	var index = event.keycode - KEY_1
	if index >= 0 && index < PLACES.size():
		get_viewport().set_input_as_handled()
		open(PLACES.values()[index])

## The Main.SCENES key a scene file belongs to (any of its layouts).
func key_of(path: String) -> String:
	for k in Main.NEXT_SCENES:
		if Main.NEXT_SCENES[k] == path: return k
	for k in Main.SCENES:
		if Main.SCENES[k].has(path): return k
	return ""

func open(to: String) -> void:
	if busy || to == key: return
	busy = true
	Motion.haptic(5)
	select(to, true)
	Main.wipe_in()
	await Main.wipe_finished
	Main.go(to)
	busy = false

# ------------------------------------------------------------------------------
# Motion
# ------------------------------------------------------------------------------
func set_shown(on: bool) -> void:
	if on == shown: return
	shown = on
	if slide != null: slide.kill()
	slide = create_tween().set_parallel()
	if on:
		slide.tween_property($Sidebar, "position:x", 0.0, 0.7).set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)
		# The places arrive one after another.
		var delay = 0.12
		for item: Control in [$Sidebar/Brand] + $Sidebar/Nav.get_children() + [$Sidebar/Footer]:
			item.modulate.a = 0.0
			slide.tween_property(item, "modulate:a", 1.0, 0.3).set_delay(delay).set_trans(Motion.QUICK).set_ease(Tween.EASE_OUT)
			delay += 0.045
	else:
		slide.tween_property($Sidebar, "position:x", -WIDTH - 40.0, 0.4).set_trans(Motion.QUICK).set_ease(Tween.EASE_IN)

func button_of(place: String) -> Button:
	for name in PLACES:
		if PLACES[name] == place: return $Sidebar/Nav.get_node(name)
	return null

## Springs the selection to `place`'s button and lights its label.
func select(place: String, animated: bool) -> void:
	var button = button_of(place)
	selected = place
	for other: Button in $Sidebar/Nav.get_children():
		var on = other == button
		# Selected: white on the blue pill. Others: label ink, accent-blue symbols (macOS).
		var ink = Color.WHITE if on else (Color(0.96, 0.96, 0.98) if Main.dark else Color(0.11, 0.11, 0.13))
		var symbol = Color.WHITE if on else UI.PRIMARY
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			other.add_theme_color_override(state, ink)
		for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			other.add_theme_color_override(state, symbol)
	var pill: Panel = $Sidebar/Pill
	if button == null:
		pill.hide()
		return
	var target = Rect2(button.global_position - $Sidebar.global_position, button.size)
	if pill_tween != null: pill_tween.kill()
	if !animated || !pill.visible:
		pill.show()
		pill.position = target.position
		pill.size = target.size
		Motion.pop_in(pill, 0.2, 0.92)
		return
	pill_tween = create_tween().set_parallel().set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)
	pill_tween.tween_property(pill, "position", target.position, 0.55)
	pill_tween.tween_property(pill, "size", target.size, 0.55)

## The pointer's soft highlight glides between places and fades when it leaves.
func hover(button: Button) -> void:
	var glow: Panel = $Sidebar/Hover
	if hover_tween != null: hover_tween.kill()
	hover_tween = create_tween().set_parallel().set_trans(Motion.QUICK).set_ease(Tween.EASE_OUT)
	if button == null:
		hover_tween.tween_property(glow, "modulate:a", 0.0, 0.25)
		return
	var target = button.global_position - $Sidebar.global_position
	if glow.modulate.a < 0.05:
		glow.position = target
		glow.size = button.size
	hover_tween.tween_property(glow, "modulate:a", 1.0, 0.15)
	hover_tween.tween_property(glow, "position", target, 0.3)
	hover_tween.tween_property(glow, "size", button.size, 0.3)
