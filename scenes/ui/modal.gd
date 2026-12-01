extends Control
class_name Modal

## A centered dialog over a dimmed screen (Bootstrap-modal style). Clicking the dim, ✕ or Esc closes it.
## It lives in its own CanvasLayer under `parent`, so it's always on top and takes input first,
## and it goes away with `parent`.
##   var modal = Modal.open(self, "Image")
##   modal.body.add_child(some_control)

signal closed

var body: VBoxContainer
var footer: HBoxContainer
var title_label: Label
var panel: PanelContainer

static func open(parent: Node, title: String, max_size:= Vector2(0.85, 0.85)) -> Modal:
	var modal = Modal.new()
	modal._build(title, max_size)
	var layer = CanvasLayer.new()
	layer.layer = 50 + overlay_depth(parent)
	parent.add_child(layer)
	layer.add_child(modal)
	return modal

## Overlays opened from inside an overlay go one layer higher.
static func overlay_depth(node: Node) -> int:
	var depth = 0
	while node != null:
		if node is CanvasLayer: depth = maxi(depth, (node as CanvasLayer).layer - 49)
		node = node.get_parent()
	return depth

func _build(title: String, max_size: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func (event):
		if event is InputEventMouseButton && event.pressed && event.button_index == MOUSE_BUTTON_LEFT: close())
	add_child(dim)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.3)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_meta("max_size", max_size)
	center.add_child(panel)

	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var head = HBoxContainer.new()
	column.add_child(head)
	title_label = Label.new()
	title_label.text = title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_color_override("font_color", Color("1d2a44"))
	title_label.add_theme_font_size_override("font_size", 22)
	head.add_child(title_label)
	var close_button = Button.new()
	close_button.text = "✕"
	close_button.flat = true
	close_button.add_theme_color_override("font_color", Color("1d2a44"))
	close_button.pressed.connect(close)
	head.add_child(close_button)

	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	footer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(footer)

func _ready() -> void:
	var limit: Vector2 = get_viewport_rect().size * (panel.get_meta("max_size") as Vector2)
	panel.custom_minimum_size = Vector2(minf(560, limit.x), 0)
	# The scroll area takes what the content needs, up to the limit.
	var scroll: ScrollContainer = body.get_parent()
	scroll.custom_minimum_size = Vector2(limit.x - 28, 0)
	await get_tree().process_frame
	scroll.custom_minimum_size.y = minf(body.get_combined_minimum_size().y, limit.y - 120)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") && is_topmost():
		get_viewport().set_input_as_handled()
		close()

## Shows a texture as big as fits (never larger than it is).
static func show_texture(parent: Node, texture: Texture2D, title:= "Image") -> Modal:
	var modal = open(parent, title)
	var image = TextureRect.new()
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var limit = parent.get_viewport().get_visible_rect().size * 0.85 - Vector2(40, 130)
	var scale = minf(1.0, minf(limit.x / texture.get_width(), limit.y / texture.get_height()))
	image.custom_minimum_size = Vector2(texture.get_width(), texture.get_height()) * scale
	modal.body.add_child(image)
	return modal

## Only the newest overlay reacts to Esc.
func is_topmost() -> bool:
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if layer != get_parent() && layer.layer > get_parent().layer && layer.get_child_count() > 0 && layer.visible:
			return false
	return true

func close() -> void:
	closed.emit()
	var layer = get_parent()
	if layer is CanvasLayer: layer.queue_free()
	else: queue_free()
