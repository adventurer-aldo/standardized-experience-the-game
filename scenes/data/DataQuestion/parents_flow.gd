extends HFlowContainer

signal parents_changed
## A parent chip's id was clicked.
signal parent_selected(id: int)

@export var parent_packed_scene: PackedScene

func _ready() -> void:
	# Fires once a chip is really added or freed, so fetch() is accurate by then.
	child_order_changed.connect(func (): if is_inside_tree(): parents_changed.emit())

func add_parent(id: int) -> void:
	if has_node(str(id)):
		var chip = get_node(str(id))
		remove_child(chip)
		chip.queue_free()
	else:
		var parent_scene = parent_packed_scene.instantiate()
		parent_scene.id = id
		parent_scene.id_pressed.connect(func (parent_id): parent_selected.emit(parent_id))
		add_child(parent_scene)
		parent_scene.name = str(id)

func fetch() -> Array:
	return get_children().filter(func (parent): return !parent.is_queued_for_deletion()) \
		.map(func (parent): return parent.fetch())

func replicate(array: Array) -> void:
	for parent in get_children():
		if !array.has(parent.fetch()):
			remove_child(parent)
			parent.queue_free()
	for parent_id in array:
		if !has_node(str(parent_id)):
			add_parent(parent_id)

func reset() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
