extends VBoxContainer
## Prototype: the calculator under a Formula question. A plain keypad (digits, + − × ÷,
## brackets, ×10ⁿ) and, behind "ƒ More", the rest: powers, roots, π, e, trig, logs, |x|, n!.
## Keys go to the calc field last touched (`target`); the keypad never takes focus.

const Formula = preload("res://scenes/dev/formula/formula.gd")

## [label, what it inserts]. "<back>", "<clear>", "<left>", "<right>" are commands.
const BASE = [
	["7", "7"], ["8", "8"], ["9", "9"], ["÷", "÷"], ["⌫", "<back>"],
	["4", "4"], ["5", "5"], ["6", "6"], ["×", "×"], ["(", "("],
	["1", "1"], ["2", "2"], ["3", "3"], ["−", "−"], [")", ")"],
	["0", "0"], [".", "."], ["×10ⁿ", "×10^"], ["+", "+"], ["C", "<clear>"],
]
const MORE = [
	["x²", "²"], ["xʸ", "^"], ["√", "√("], ["∛", "∛("], ["π", "π"],
	["sin", "sin("], ["cos", "cos("], ["tan", "tan("], ["x⁻¹", "^(−1)"], ["e", "e"],
	["sin⁻¹", "asin("], ["cos⁻¹", "acos("], ["tan⁻¹", "atan("], ["ln", "ln("], ["log", "log("],
	["|x|", "abs("], ["n!", "!"], ["%", "%"], ["◀", "<left>"], ["▶", "<right>"],
]

## The calc field keys go to.
var target: LineEdit
var more: GridContainer
var more_button: Button
var angle_label: Label

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	more_button = key_button("ƒ  More", "", KEY_STYLE.TOGGLE)
	more_button.toggle_mode = true
	more_button.custom_minimum_size.x = 110
	more_button.toggled.connect(show_more)
	bar.add_child(more_button)
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	angle_label = Label.new()
	angle_label.add_theme_font_size_override("font_size", 13)
	angle_label.add_theme_color_override("font_color", Color(0.3, 0.33, 0.4))
	bar.add_child(angle_label)
	add_child(bar)
	more = grid(MORE)
	more.visible = false
	add_child(more)
	add_child(grid(BASE))
	set_degrees(true)

func set_degrees(on: bool) -> void:
	angle_label.text = "Angles in degrees" if on else "Angles in radians"

enum KEY_STYLE { DIGIT, OP, DANGER, FUNCTION, TOGGLE }

func grid(keys: Array) -> GridContainer:
	var g = GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	for key in keys:
		var look = KEY_STYLE.DIGIT
		if key[1] in ["<back>", "<clear>"]: look = KEY_STYLE.DANGER
		elif keys == MORE: look = KEY_STYLE.FUNCTION
		elif !key[0].is_valid_int() && key[0] != ".": look = KEY_STYLE.OP
		g.add_child(key_button(key[0], key[1], look))
	return g

func key_button(label: String, insert: String, look: KEY_STYLE) -> Button:
	var b = Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(64, 42)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var colors = {
		KEY_STYLE.DIGIT: [Color("f4f5f8"), Color("1d2a44")],
		KEY_STYLE.OP: [Color("dfe8f7"), Color("0b57c3")],
		KEY_STYLE.DANGER: [Color("fbe3e1"), Color("c62828")],
		KEY_STYLE.FUNCTION: [Color("ece6f6"), Color("4b2a8a")],
		KEY_STYLE.TOGGLE: [Color("e9ecf2"), Color("1d2a44")],
	}[look]
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style = StyleBoxFlat.new()
		style.bg_color = colors[0]
		if state == "hover": style.bg_color = colors[0].darkened(0.06)
		if state in ["pressed", "hover_pressed"]: style.bg_color = colors[0].darkened(0.16)
		style.set_corner_radius_all(10)
		style.border_color = Color(0, 0, 0, 0.07)
		style.border_width_bottom = 2
		style.set_content_margin_all(4)
		b.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, colors[1])
	b.add_theme_font_size_override("font_size", 20 if look != KEY_STYLE.TOGGLE else 15)
	if !insert.is_empty(): b.pressed.connect(press.bind(insert))
	return b

func press(insert: String) -> void:
	if target == null || !is_instance_valid(target) || !target.editable: return
	match insert:
		"<back>": target.backspace()
		"<clear>": target.clear_all()
		"<left>": target.caret_column = maxi(target.caret_column - 1, 0)
		"<right>": target.caret_column = mini(target.caret_column + 1, target.text.length())
		_: target.put(insert)

func show_more(on: bool) -> void:
	more.visible = true
	more.modulate.a = 0.0 if on else 1.0
	var tween = create_tween()
	tween.tween_property(more, "modulate:a", 1.0 if on else 0.0, 0.15)
	if !on: tween.tween_callback(func (): more.visible = false)
	more_button.text = "ƒ  Less" if on else "ƒ  More"
