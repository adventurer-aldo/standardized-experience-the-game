extends Control

@export var subject_scene: PackedScene
var level:= 1
## What the bottom label shows when nothing is hovered.
var resting_text:= ""

func _ready() -> void:
	# Start on the last quiz's level, if it's one freestyle offers.
	var last_quiz = Main.data.get_last_quiz() if Main.data && Main.data.last_quiz_id > 0 else null
	if last_quiz != null && last_quiz.level in [0, 1, 2, 4]:
		level = last_quiz.level
	$Levels/PracticeButton.button_pressed = level == 0
	$Levels/FirstButton.button_pressed = level == 1
	$Levels/SecondButton.button_pressed = level == 2
	$Levels/ExamButton.button_pressed = level == 4
	resting_text = $ColorRect/Label.text
	Main.wipe_out()
	Soundtrack.play(&"freestyle", $AudioStreamPlayer)
	var subjects = Main.data.get_subjects_by_last_edit()
	subjects.map(func (subject):
		var subj = subject_scene.instantiate()
		subj.subject_id = subject.id
		subj.set_meta("title", subject.title)
		subj.focused.connect(change_subject_text)
		subj.hovered.connect(preview_subject_text)
		subj.unhovered.connect(func (): $ColorRect/Label.text = resting_text)
		subj.pressed.connect(subject_pressed)
		$Scroll/SubjectsContainer.add_child(subj)
	)

func change_subject_text(from_subject_id: int) -> void:
	resting_text = Main.data.get_subject(from_subject_id).title
	$ColorRect/Label.text = resting_text

## Hovering shows the subject's title without selecting it.
func preview_subject_text(from_subject_id: int) -> void:
	$ColorRect/Label.text = Main.data.get_subject(from_subject_id).title

func subject_pressed(subject_id: int) -> void:
	# Cover the screen first: making the quiz blocks for a moment.
	Main.wipe_in()
	await Main.wipe_finished
	if Quiz.make(subject_id, level) == null:
		resting_text = "Nothing to ask at this level yet."
		$ColorRect/Label.text = resting_text
		Main.wipe_out()
		return
	Main.go("quiz")

func _on_back_buton_pressed() -> void:
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("main")

func _on_search_bar_text_changed(new_text: String) -> void:
	var query = new_text.strip_edges()
	for subj in $Scroll/SubjectsContainer.get_children():
		subj.visible = query.is_empty() || str(subj.get_meta("title", "")).containsn(query)

func change_level(to: int) -> void:
	level = to
