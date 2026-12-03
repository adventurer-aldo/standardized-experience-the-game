extends LineEdit
## Prototype: a "formula gap", where a number of a Formula answer is keyed in.
## Only maths goes in: digits and operators from the keyboard, functions and constants from
## the keypad (CalcKeypad). A letter typed here is refused (the field shakes), so "3m/s" can't
## end up in a number; the words go in the text fields beside it.
## Shows what it works out to below (see `result`), and keeps what was keyed as the working.

const Formula = preload("res://scenes/dev/formula/formula.gd")

## Every edit, with what it now works out to (see Formula.evaluate).
signal worked_out(result: Dictionary)
## A key was refused (a letter, or pasted text that isn't maths).
signal refused(text: String)

## Typed keys -> what goes in the field (pretty glyphs; Formula reads both).
## "x" is the one letter let in: it's how many people type "times".
const TYPED = {"*": "×", "x": "×", "X": "×", "/": "÷", "-": "−", ",": "."}
const ALLOWED = "0123456789.+−×÷^()!%|²³π√∛e "
## Inserted as a whole by the keypad and deleted as a whole by Backspace. Longest first.
const TOKENS = ["^(−1)", "×10^", "asin(", "acos(", "atan(", "sin(", "cos(", "tan(", "abs(",
	"log(", "ln(", "√(", "∛("]

var degrees:= true
var result:= {"ok": false, "value": NAN, "error": "Empty", "incomplete": true}
var accepted:= ""

func _ready() -> void:
	context_menu_enabled = false
	virtual_keyboard_enabled = false # The keypad is the keyboard on phones.
	text_changed.connect(_on_text_changed)

func _gui_input(event: InputEvent) -> void:
	if !(event is InputEventKey) || !event.pressed: return
	if editable && event.keycode == KEY_BACKSPACE && !event.ctrl_pressed && !has_selection():
		backspace()
		accept_event()
		return
	if event.ctrl_pressed || event.meta_pressed || event.alt_pressed || event.unicode == 0: return
	var c = char(event.unicode)
	accept_event()
	if !editable: return
	if TYPED.has(c): c = TYPED[c]
	if c in ALLOWED && c != "e" && c != "π": put(c)
	else:
		refuse(c)

## Inserts at the caret (keypad keys come here).
func put(piece: String) -> void:
	if !editable: return
	if has_selection(): delete_text(get_selection_from_column(), get_selection_to_column())
	insert_text_at_caret(piece)
	_on_text_changed(text)

## Deletes the key before the caret: "sin(" goes in one go, like it came in.
func backspace() -> void:
	if !editable: return
	var caret = caret_column
	var before = text.substr(0, caret)
	var length = 1
	for token in TOKENS:
		if before.ends_with(token):
			length = token.length()
			break
	if caret == 0: return
	text = text.substr(0, caret - length) + text.substr(caret)
	caret_column = caret - length
	_on_text_changed(text)

func clear_all() -> void:
	text = ""
	_on_text_changed(text)

static func is_maths(candidate: String) -> bool:
	for token in TOKENS: candidate = candidate.replace(token, "")
	for c in candidate:
		if !(c in ALLOWED) && !TYPED.has(c): return false
	return true

## Pasted or otherwise changed text: kept only if it's maths.
func _on_text_changed(new_text: String) -> void:
	if !is_maths(new_text):
		var caret = caret_column
		text = accepted
		caret_column = mini(caret, text.length())
		refuse(new_text)
		return
	for typed in TYPED:
		if new_text.contains(typed):
			var caret = caret_column
			text = new_text.replace(typed, TYPED[typed])
			caret_column = caret
	accepted = text
	result = Formula.evaluate(text, {}, degrees) if !text.strip_edges().is_empty() \
		else {"ok": false, "value": NAN, "error": "Empty", "incomplete": true}
	worked_out.emit(result)

func refuse(what: String) -> void:
	refused.emit(what)
	var start = position.x
	var tween = create_tween()
	for offset in [6.0, -5.0, 3.0, 0.0]:
		tween.tween_property(self, "position:x", start + offset, 0.04)
	var flash = create_tween()
	flash.tween_property(self, "modulate", Color(1, 0.55, 0.55), 0.05)
	flash.tween_property(self, "modulate", Color.WHITE, 0.25)

## The number this gap holds, NAN when blank or unreadable.
func value() -> float:
	return result["value"] if result["ok"] else NAN

func is_blank() -> bool:
	return text.strip_edges().is_empty()
