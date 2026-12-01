extends GridContainer

@export var subject_packed_scene: PackedScene

signal subject_was_focused(subject_id: int)

func _ready() -> void:
	for subj in Main.data.get_subjects_by_last_edit():
		add_to_container(subj)

func add_to_container(subj: Subject) -> void:
	var new_subject_scene = subject_packed_scene.instantiate()
	new_subject_scene.subject_id = subj.id
	add_child(new_subject_scene)
	
	new_subject_scene.subject_was_focused.connect(subject_focused)

func subject_focused(id: int) -> void:
	subject_was_focused.emit(id)
