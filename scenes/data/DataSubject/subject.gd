extends Panel

signal subject_was_focused(subject_id: int)

@export var data_question_scene: PackedScene

var subject_id: int

## First click selects (focus), a click on the selected one opens its questions. Arrows move
## the selection, Enter opens. Hovering does nothing.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.pressed && event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if has_focus(): _on_subject_pressed()
		else: grab_focus()
	elif event.is_action_pressed("ui_accept") && has_focus():
		accept_event()
		_on_subject_pressed()

func _ready() -> void:
	refresh()

## Shows the subject's current numbers (also after its questions were edited).
func refresh() -> void:
	var subject = Main.data.get_subject(subject_id)
	if subject == null: return
	set_title(subject.title)
	set_description(subject.description)
	var amount_of_questions = subject.size()
	var maximum = maxi(amount_of_questions * 15, 1)
	set_level((subject.experience / maximum) * 15)
	set_questions_size(amount_of_questions)
	var int_level = int((subject.experience / maximum) * 15) + 1
	set_progress(amount_of_questions * int_level, subject.experience)
	set_bookmark(subject.is_journey_eligible)
	show_look(subject)
	show_material_button()

## "Read" appears when the subject has learning material (decks made on the website).
func show_material_button() -> void:
	var quick = get_node_or_null("M/Elements/Quick")
	if quick == null: return
	var has = LearningMaterial.has_material(subject_id)
	var button = quick.get_node_or_null("Material")
	if button == null && has:
		button = UI.button("Read", open_material, UI.Kind.SECONDARY)
		button.name = "Material"
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.tooltip_text = "This subject's learning material"
		quick.add_child(button)
	if button != null: button.visible = has

func open_material() -> void:
	var viewer = load("res://scenes/data/material_viewer.gd").new()
	viewer.subject_id = subject_id
	get_tree().current_scene.add_child(viewer)
	viewer.tree_exited.connect(func (): if is_inside_tree(): refresh())

## Its icon and colors (see SubjectLook); the phone card's icon tile repaints itself.
func show_look(subject: Subject) -> void:
	var tile = get_node_or_null("M/Elements/Quick/MTitle/M/Name/Icon")
	if tile != null && tile.has_method("recolor"):
		tile.recolor()
		return
	var image = get_node_or_null("M/Elements/Quick/MTitle/M/Name/Icon/Inner/Image")
	if image is TextureRect: SubjectLook.show_icon(image, subject)
	var inner = get_node_or_null("M/Elements/Quick/MTitle/M/Name/Icon/Inner")
	if inner is Panel && subject.has_color():
		var style = inner.get_theme_stylebox("panel").duplicate()
		if style is StyleBoxFlat: style.bg_color = subject.color
		inner.add_theme_stylebox_override("panel", style)

func set_bookmark(to: bool) -> void:
	$Bookmark/Filler.visible = to

func set_title(to: String) -> void:
	$M/Elements/Quick/MTitle/M/Name/Title.text = to

func set_description(to: String) -> void:
	$M/Elements/MTitle/VBox/Description.text = to

func set_level(to: int) -> void:
	$M/Elements/Quick/Level.text = "Lv. " + str(clamp(to, 0, 15))
	# Subjects run to level 15; their ornaments (RegalFrame) to 10.
	var regal = get_node_or_null("Regal")
	if regal != null: regal.experience = roundi(clampi(to, 0, 15) * 10.0 / 15.0)

func set_questions_size(to: int) -> void:
	var res:= str(to) + " Question"
	if to != 1: res+= "s"
	$M/Elements/MTitle/VBox/Details/Questions.text = res

func set_progress(maximum: int, value: int):
	if maximum < 1: 
		maximum += 1
	$M/Elements/MTitle/VBox/Details/Outline/Experience.max_value = maximum
	$M/Elements/MTitle/VBox/Details/Outline/Experience.value = value

func _on_subject_pressed() -> void:
	# Someone else's subject opens read-only: its questions can be read, not edited.
	var subject = Main.data.get_subject(subject_id)
	var shared = subject != null && subject.is_shared_copy()
	var question_scene = (load("res://scenes/data/subject_viewer.tscn") if shared else data_question_scene).instantiate()
	question_scene.subject_id = subject_id
	question_scene.title = $M/Elements/Quick/MTitle/M/Name/Title.text
	# Opened over the whole Library screen; the card catches up when it closes.
	get_tree().current_scene.add_child(question_scene)
	question_scene.tree_exited.connect(func (): if is_inside_tree(): refresh())

func _on_selected_focus_entered() -> void:
	$Selected.show()
	subject_was_focused.emit(subject_id)

func _on_selected_focus_exited() -> void:
	$Selected.hide()

func _on_selected_mouse_entered() -> void:
	pass

func _on_mouse_exited() -> void:
	pass

func _on_bookmark_bookmark_pressed(to: bool) -> void:
	var subject = Main.data.get_subject(subject_id)
	subject.is_journey_eligible = to
	subject.save()
