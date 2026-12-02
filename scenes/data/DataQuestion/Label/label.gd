extends VBoxContainer

## Label editor: paste an image, add a label, then draw its area by dragging on the image.
## Strokes on the same label merge when they overlap. Click a label's number to draw more on it.

@export var open_row: PackedScene

var current:= -1
var history: Array = [] # [{"area": index, "before": polygons}]
var used_colors: Array = []

func _ready() -> void:
	$Canvas.stroke_finished.connect(_on_stroke_finished)

func rows() -> Array:
	return $LabelRows.get_children().filter(func (row): return !row.is_queued_for_deletion())

# GENERATE RANDOM COLOR
func generate_unique_color() -> Color:
	var new_color: Color
	for i in range(50):
		new_color = Color.from_hsv(randf(), randf_range(0.5, 1.0), randf_range(0.6, 1.0), 0.4)
		var too_similar = used_colors.any(func (c: Color):
			return absf(new_color.r - c.r) < 0.2 && absf(new_color.g - c.g) < 0.2 && absf(new_color.b - c.b) < 0.2)
		if !too_similar: break
	used_colors.append(new_color)
	return new_color

func add_row(texts: Array, repeatable: bool, polygons: Array) -> Node:
	var row = open_row.instantiate()
	$LabelRows.add_child(row)
	row.replicate(texts if !texts.is_empty() else [""])
	row.set_repeatable(repeatable)
	row.delete_pressed.connect(_on_row_delete_pressed)
	row.select_pressed.connect(select)
	$Canvas.areas.push_back({"polygons": polygons, "color": generate_unique_color()})
	refresh_rows()
	return row

func _on_add_label_pressed() -> void:
	var row = add_row([""], false, [])
	select(row.get_index())
	row.get_focus()

func select(index: int) -> void:
	current = index
	$Canvas.drawing_enabled = index >= 0
	refresh_rows()

func refresh_rows() -> void:
	var list = rows()
	for i in list.size():
		list[i].set_number(i + 1, $Canvas.areas[i]["color"], i == current)
	$Canvas.queue_redraw()

func _on_row_delete_pressed(index: int) -> void:
	$Canvas.areas.remove_at(index)
	history.clear()
	if current == index: current = -1
	elif current > index: current -= 1
	$Canvas.drawing_enabled = current >= 0
	refresh_rows()

func _on_stroke_finished(points: PackedVector2Array) -> void:
	if current < 0 || current >= $Canvas.areas.size(): return
	history.push_back({"area": current, "before": $Canvas.areas[current]["polygons"].duplicate()})
	$Canvas.add_stroke(current, points)

func _on_undo_pressed() -> void:
	if history.is_empty(): return
	var last = history.pop_back()
	if last["area"] < $Canvas.areas.size():
		$Canvas.areas[last["area"]]["polygons"] = last["before"]
		$Canvas.queue_redraw()

func _on_end_pressed() -> void:
	select(-1)

func _on_get_image_pressed() -> void:
	if DisplayServer.clipboard_has_image():
		$Canvas.texture = ImageTexture.create_from_image(DisplayServer.clipboard_get_image())

## The image from the media library (phones rarely have one in the clipboard).
func _on_choose_image_pressed() -> void:
	MediaPicker.open(self, 0, ["image"], func (media_id: int):
		var texture = Question.load_first_image(media_id)
		if texture != null: $Canvas.texture = texture, "Label Image")

func get_texture() -> Texture2D:
	return $Canvas.texture

func fetch() -> Array:
	var list = rows()
	var res = []
	for i in list.size():
		res.push_back({
			"texts": list[i].fetch(),
			"repeatable": list[i].is_repeatable(),
			"polygons": LabelCanvas.serialize_polygons($Canvas.areas[i]["polygons"]),
		})
	return res

func reset() -> void:
	for row in $LabelRows.get_children():
		$LabelRows.remove_child(row)
		row.queue_free()
	$Canvas.areas.clear()
	$Canvas.texture = null
	history.clear()
	used_colors.clear()
	select(-1)

func replicate(data: Array, texture: Texture2D) -> void:
	reset()
	$Canvas.texture = texture
	for entry in data:
		if !(entry is Dictionary): continue
		add_row(Array(entry.get("texts", [""])), entry.get("repeatable", false),
			LabelCanvas.deserialize_polygons(entry.get("polygons", [])))
