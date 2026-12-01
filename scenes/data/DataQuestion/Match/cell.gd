extends HBoxContainer

@export var alt_scene: PackedScene
@export var alt_is_on_left = false

func _ready() -> void:
	if alt_is_on_left:
		move_child($AddAlt, 0)

func _on_add_alt_pressed() -> void:
	add_alt("")

func add_alt(text: String) -> void:
	var alt = alt_scene.instantiate()
	alt.alt_is_on_left = alt_is_on_left
	$Column/Alts.add_child(alt)
	alt.get_node("TextAlt").text = text

func fetch() -> PackedStringArray:
	var arr = [$Column/TextMain.text]
	arr += $Column/Alts.get_children().filter(func (alt): return !alt.is_queued_for_deletion()) \
		.map(func (alt): return alt.fetch())
	return PackedStringArray(arr)

func set_texts(texts: Array) -> void:
	$Column/TextMain.text = str(texts[0]) if !texts.is_empty() else ""
	for alt in $Column/Alts.get_children(): alt.queue_free()
	for i in range(1, texts.size()): add_alt(str(texts[i]))
