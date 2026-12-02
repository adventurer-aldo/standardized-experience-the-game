extends PanelContainer
class_name PopQuiz

## A surprise question on the main menu, from the subject of the last quiz.
## Ignores parents and doesn't count for leveling. Enter answers (picking the one choice
## of a single-answer question answers right away).

## The question types a pop quiz may ask. Questions with none of these are never picked.
const TYPES = ["open", "choice"]

var attempt: Control
var hint: Label
var answered:= false

## Null when there's nothing to ask.
static func make(open_attempt_scene: PackedScene) -> PopQuiz:
	var question = pick_question()
	if question == null: return null
	var pop = PopQuiz.new()
	pop.build(open_attempt_scene, question)
	return pop

static func pick_question() -> Question:
	if Main.data.last_quiz_id <= 0: return null
	var last_quiz = Main.data.get_last_quiz()
	if last_quiz == null || last_quiz.get_subject() == null: return null
	var questions = last_quiz.get_subject().get_questions().filter(func (q: Question):
		return q != null && q.get_quiz_types().any(func (t): return t in TYPES))
	return questions.pick_random() if !questions.is_empty() else null

func build(open_attempt_scene: PackedScene, question: Question) -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS
	if UI.IOS:
		theme_type_variation = &"Glass" # Frosted card from the phone theme.
		material = load("res://materials/frosted.tres")
	else:
		var style = StyleBoxFlat.new()
		style.bg_color = Color(1, 1, 1, 0.85)
		style.set_corner_radius_all(18)
		style.set_content_margin_all(12)
		style.border_color = Color("0b57c3")
		style.set_border_width_all(2)
		add_theme_stylebox_override("panel", style)

	var column = VBoxContainer.new()
	add_child(column)
	var head = HBoxContainer.new()
	column.add_child(head)
	var title = Label.new()
	title.text = "Pop Quiz"
	title.add_theme_color_override("font_color", UI.PRIMARY)
	title.add_theme_font_size_override("font_size", int(20 * UI.TYPE_SCALE))
	head.add_child(title)
	var subject = Label.new()
	subject.text = "· " + question.get_subject().title
	subject.add_theme_color_override("font_color", Color(0.2, 0.25, 0.35, 0.7))
	subject.add_theme_font_size_override("font_size", int(16 * UI.TYPE_SCALE))
	subject.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	subject.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(subject)
	hint = Label.new()
	hint.text = "Return to answer" if UI.IOS else "Enter to answer"
	hint.add_theme_color_override("font_color", Color(0.2, 0.25, 0.35, 0.5))
	hint.add_theme_font_size_override("font_size", int(14 * UI.TYPE_SCALE))
	head.add_child(hint)

	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	question.formulate(TYPES)
	question.attempt_index = 0
	question.is_ambush = false
	attempt = open_attempt_scene.instantiate()
	attempt.counts = false
	attempt.compact = true
	attempt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attempt.prepare(question)
	attempt.get_node("Attempt/Text").add_theme_font_size_override("font_size", 24)
	attempt.submitted.connect(answer)
	if attempt.widget != null:
		attempt.widget.add_to_might.connect(func (_v): on_choice_changed())
	scroll.add_child(attempt)

## Moving the mouse over the pop quiz puts the keyboard in it (the menu does the same), so
## typing an answer isn't taken over by a menu entry.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion && event.relative != Vector2.ZERO:
		focus_answer()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER: focus_answer()

func focus_answer() -> void:
	if answered: return
	var focused = get_viewport().gui_get_focus_owner()
	if focused != null && is_ancestor_of(focused): return
	if attempt.widget == null: attempt.get_node("Attempt/Text").grab_focus()
	else: grab_focus()

func on_choice_changed() -> void:
	var widget = attempt.widget
	if widget.has_method("is_answered") && widget.is_answered() \
			&& !attempt.question.allows_many_choices() && !attempt.question.is_choice_marked():
		answer()

func _unhandled_input(event: InputEvent) -> void:
	if answered || !is_visible_in_tree(): return
	if event.is_action_pressed("ui_accept") && attempt.widget != null:
		get_viewport().set_input_as_handled()
		answer()

func answer() -> void:
	if answered: return
	answered = true
	attempt.solve()
	attempt.play_corrections()
	hint.text = ""
