extends HBoxContainer

signal delete_pressed(index)

@export var alt_scene: PackedScene
@export var is_decoy:= false

## Optional picture for this answer/choice, shown when the question is quizzed as Choice.
var image_texture: Texture2D
var mediaset_id:= 0
var thumbnail: TextureRect

func _ready() -> void:
	var image_button: Button = $Answer/Set/AddImage
	image_button.show()
	# Icons rather than words, so the answer's own text gets the room.
	image_button.text = ""
	image_button.icon = preload("res://graphics/mobile/icon_image.svg")
	image_button.add_theme_constant_override("icon_max_width", 28 if UI.IOS else 20)
	image_button.focus_mode = Control.FOCUS_NONE
	image_button.tooltip_text = "Picture for this answer (shown when quizzed as Choice)"
	image_button.pressed.connect(_on_add_image_pressed)
	thumbnail = TextureRect.new()
	thumbnail.custom_minimum_size = Vector2(50, 50)
	thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumbnail.visible = image_texture != null
	thumbnail.texture = image_texture
	$Answer/Set.add_child(thumbnail)
	$Answer/Set.move_child(thumbnail, image_button.get_index() + 1)
	if UI.IOS:
		# Starts away; Opens.refresh_rows() brings it in once there's a second answer.
		var delete: Button = $Answer/Set/DeleteAnswer
		delete.modulate.a = 0.0
		delete.scale = Vector2.ONE * 0.4
		delete.disabled = true

func to_decoy() -> void:
	is_decoy = true
	$Answer/Set/Text.placeholder_text = "A wrong answer to that question."

func _on_add_image_pressed() -> void:
	MediaPicker.open(self, mediaset_id, ["image"], func (media_id: int):
		mediaset_id = media_id
		set_image(Question.load_first_image(media_id)), "Choice Picture" if is_decoy else "Answer Picture")

func set_image(texture: Texture2D) -> void:
	image_texture = texture
	if thumbnail != null:
		thumbnail.texture = texture
		thumbnail.visible = texture != null

## The stored entry. The picture is a mediaset picked in the media modal (it can be shared).
func fetch_entry(veracity: bool) -> Dictionary:
	return {"texts": fetch(), "veracity": veracity, "media": [], "mediaset_id": mediaset_id}

func replicate_entry(entry: Dictionary) -> void:
	replicate(Array(entry.get("texts", [""])))
	mediaset_id = int(entry.get("mediaset_id", 0))
	set_image(Question.load_first_image(mediaset_id))

func _on_add_alt_pressed() -> void:
	var new_alt = alt_scene.instantiate()
	if is_decoy: new_alt.to_decoy()
	$Answer/Alts.add_child(new_alt)
	new_alt.call_deferred("get_focus")

func _on_delete_answer_pressed() -> void:
	delete_pressed.emit(get_index())
	if get_parent().get_child_count() > 1:
		queue_free()
	elif get_parent().get_child_count() == 1:
		clean()

func should_delete_hide() -> void:
	if get_parent() == null: return
	var rows = get_parent().get_children().filter(func (row): return !row.is_queued_for_deletion())
	var deletable = rows.size() > 1
	var delete: Button = $Answer/Set/DeleteAnswer
	if !UI.IOS:
		delete.visible = deletable
		return
	# Phones keep the minus's column, so the answer and its alternatives don't shift sideways:
	# it shrinks and fades away instead.
	if delete.disabled == !deletable: return
	delete.disabled = !deletable
	delete.mouse_filter = Control.MOUSE_FILTER_STOP if deletable else Control.MOUSE_FILTER_IGNORE
	Motion.center_pivot(delete)
	var tween = delete.create_tween().set_parallel()
	tween.tween_property(delete, "modulate:a", 1.0 if deletable else 0.0, 0.2)
	tween.tween_property(delete, "scale", Vector2.ONE * (1.0 if deletable else 0.4), 0.45).set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)

func clean():
	$Answer/Set/Text.text = ""
	mediaset_id = 0
	set_image(null)

func fetch() -> Array:
	var main = $Answer/Set/Text.text
	return [main] + $Answer/Alts.get_children().map(func (alt): return alt.fetch())

func replicate(array: Array) -> void:
	$Answer/Set/Text.text = str(array[0]) if !array.is_empty() else ""
	var alts = array.duplicate()
	alts.remove_at(0)
	var difference = alts.size() - $Answer/Alts.get_child_count()
	if difference > 0:
		for i in range(difference):
			_on_add_alt_pressed()
	elif difference < 0:
		for i in range(difference * -1):
			$Answer/Alts.get_child((i * -1) -1).queue_free()
	for i in range(alts.size()):
		$Answer/Alts.get_child(i).set_text(alts[i])

func show_order() -> void:
	$Answer/Set/Text/Order.show()
	$Answer/Set/Text/Order/Text.text = str(get_index() + 1)

func hide_order() -> void:
	$Answer/Set/Text/Order.hide()

func get_focus() -> void:
	$Answer/Set/Text.call_deferred("grab_focus")

func reset(full:= false) -> void:
	$Answer/Set/Text.text = ""
	mediaset_id = 0
	set_image(null)
	if full:
		$Answer/Alts.get_children().map(func (child): child.queue_free())
	else:
		$Answer/Alts.get_children().map(func (child): child.reset())
