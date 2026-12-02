extends Control

var subject = Subject.new()
var currently_selected_subject_id: int

func _ready() -> void:
	Main.wipe_out()
	add_media_library_button()
	# Coming back from the New Subject page: subjects made there join the list.
	$Slides.animation_finished.connect(func (_anim): add_missing_subjects())

func add_missing_subjects() -> void:
	var container = $Interface/GradientMask/SubjectsScroll/SubjectsContainer
	var shown = container.get_children().map(func (card): return card.get("subject_id"))
	var missing = Main.data.get_subjects_by_last_edit().filter(func (subject): return !(subject.id in shown))
	missing.reverse()
	for subject in missing:
		container.add_to_container(subject)
		# Newest first, like the rest of the list.
		container.move_child(container.get_child(container.get_child_count() - 1), 0)

## Opens the media library (every image, sound and video).
func add_media_library_button() -> void:
	var search: Control = $Interface/Search
	search.offset_right -= 180
	var button = UI.button("🖼 Media Library", Callable(), UI.Kind.SECONDARY)
	# Sits right after the search bar, sharing its anchors (so it follows any layout).
	button.anchor_left = search.anchor_right
	button.anchor_right = search.anchor_right
	button.anchor_top = search.anchor_top
	button.anchor_bottom = search.anchor_bottom
	button.offset_left = search.offset_right + 12
	button.offset_right = search.offset_right + 180
	button.offset_top = search.offset_top
	button.offset_bottom = search.offset_bottom
	button.pressed.connect(func (): MediasetsBrowser.open_library(self))
	$Interface.add_child(button)

func _on_create_button_pressed() -> void:
	subject.title = $DataSubject/Elements/TitleLine.text
	subject.description = $DataSubject/Elements/DescriptionText.text
	subject.create()
	$DataSubject/Elements/DescriptionText.text = ""
	$DataSubject/Elements/TitleLine.text = ""
	$Interface/GradientMask/SubjectsScroll/SubjectsContainer.add_to_container(subject)


func _on_search_bar_text_changed(new_text: String) -> void:
	for subj in $Interface/GradientMask/SubjectsScroll/SubjectsContainer.get_children():
		if new_text.strip_edges() == '':
			subj.show()
		else:
			var title: String = subj.get_node("M/Elements/Quick/MTitle/M/Name/Title").text
			if !title.containsn(new_text):
				subj.hide()
			else:
				subj.show()


func _on_subjects_container_subject_was_focused(subject_id: int) -> void:
	currently_selected_subject_id = subject_id
	print(currently_selected_subject_id)

func might_bgm() -> void:
	$MightTransitions.play("might")

func calm_bgm() -> void:
	$MightTransitions.play("calm")

func _on_create_subject_pressed() -> void:
	$Slides.play("slide_out")
