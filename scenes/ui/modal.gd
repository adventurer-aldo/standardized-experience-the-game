extends Control
class_name Modal

## A centered dialog over a dimmed screen (Bootstrap-modal style). Clicking the dim, ✕ or Esc closes it.
## On phones it's an iOS sheet instead: it rises from the bottom edge with a grabber, and can be
## dragged down (or tapped outside) to dismiss.
## It lives in its own CanvasLayer under `parent`, so it's always on top and takes input first,
## and it goes away with `parent`.
##   var modal = Modal.open(self, "Image")
##   modal.body.add_child(some_control)

signal closed

var body: VBoxContainer
var footer: HBoxContainer
var title_label: Label
var panel: PanelContainer
## Presented as an iOS sheet (phones).
var sheet:= false
var dim: ColorRect
var closing:= false
var drag_from:= -1.0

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
	sheet = UI.IOS
	if sheet:
		_build_sheet(title, max_size)
		return
	dim = ColorRect.new()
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
	if sheet:
		_present_sheet()
		return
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
	if closing: return
	closing = true
	if sheet:
		var tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN)
		tween.tween_property(panel, "position:y", get_viewport_rect().size.y + 40.0, 0.28)
		tween.tween_property(dim, "modulate:a", 0.0, 0.28)
		await tween.finished
	closed.emit()
	var layer = get_parent()
	if layer is CanvasLayer: layer.queue_free()
	else: queue_free()

# ==============================================================================
# iOS SHEET — phones
# ==============================================================================
const SHEET_BG = Color("f2f2f7")

func _build_sheet(title: String, max_size: Vector2) -> void:
	# Its CanvasLayer cuts it off from the screen's theme, so it carries the phone theme itself.
	theme = load("res://themes/mobile.tres")
	dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.4)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.modulate.a = 0.0
	dim.gui_input.connect(func (event):
		if event is InputEventMouseButton && event.pressed && event.button_index == MOUSE_BUTTON_LEFT: close())
	add_child(dim)

	panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = SHEET_BG
	style.corner_radius_top_left = 44
	style.corner_radius_top_right = 44
	style.corner_detail = 14
	style.content_margin_left = 32
	style.content_margin_right = 32
	style.content_margin_top = 14
	style.content_margin_bottom = 44
	style.shadow_color = Color(0, 0, 0, 0.18)
	style.shadow_size = 40
	panel.add_theme_stylebox_override("panel", style)
	panel.set_meta("max_size", max_size)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	add_child(panel)

	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	var grabber = TextureRect.new()
	grabber.texture = load("res://graphics/mobile/grabber_bar.svg")
	grabber.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grabber.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(grabber)
	var head = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	head.gui_input.connect(_drag_sheet)
	column.add_child(head)
	var balance = Control.new()
	balance.custom_minimum_size = Vector2(64, 0)
	head.add_child(balance)
	title_label = Label.new()
	title_label.text = title
	title_label.theme_type_variation = &"Headline"
	title_label.add_theme_font_size_override("font_size", 34)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	var close_button = Button.new()
	close_button.theme_type_variation = &"CircleButton"
	close_button.icon = load("res://graphics/mobile/xmark.svg")
	close_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_button.custom_minimum_size = Vector2(64, 64)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(close)
	head.add_child(close_button)

	var scroll = ScrollContainer.new()
	# Never wider than the phone: anything too wide is clipped rather than widening the sheet.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	scroll.add_child(body)
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	# Footer buttons share the width, like an iOS action row.
	footer.child_entered_tree.connect(func (child):
		if child is Control: child.size_flags_horizontal = Control.SIZE_EXPAND_FILL)
	column.add_child(footer)

## Sizes the sheet to its content (up to its share of the screen) and slides it up.
func _present_sheet() -> void:
	var view = get_viewport_rect().size
	var limit_y = view.y * minf((panel.get_meta("max_size") as Vector2).y + 0.05, 0.94)
	var scroll: ScrollContainer = body.get_parent()
	panel.position.y = view.y + 40.0
	# The caller fills the body right after open(); wait for it before fitting.
	await get_tree().process_frame
	_wrap_long_texts(body)
	var chrome = panel.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	scroll.custom_minimum_size.y = minf(body.get_combined_minimum_size().y, limit_y - chrome)
	await get_tree().process_frame
	var height = panel.get_combined_minimum_size().y
	panel.offset_top = -height
	panel.offset_bottom = 0
	var rest_y = view.y - height
	panel.position.y = view.y + 40.0
	var tween = create_tween().set_parallel()
	tween.tween_property(dim, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "position:y", rest_y, 0.55).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
	panel.set_meta("rest_y", rest_y)

## A sheet is as wide as the phone: long check box / button texts wrap instead of widening it.
func _wrap_long_texts(node: Node) -> void:
	for child in node.get_children():
		if child is OptionButton:
			# Sized to the screen, not to its longest choice; long choices end in "…".
			child.fit_to_longest_item = false
			child.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			child.clip_text = true
			child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif child is Button && child.text.length() > 28:
			child.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wrap_long_texts(child)

## Pulling the sheet down by its header follows the finger; far enough (or a flick) dismisses.
func _drag_sheet(event: InputEvent) -> void:
	if closing || !panel.has_meta("rest_y"): return
	var rest_y: float = panel.get_meta("rest_y")
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			drag_from = event.global_position.y
		elif drag_from >= 0.0:
			var pulled = panel.position.y - rest_y
			drag_from = -1.0
			if pulled > 160.0: close()
			else: create_tween().tween_property(panel, "position:y", rest_y, 0.45).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
	elif event is InputEventMouseMotion && drag_from >= 0.0:
		var pulled = event.global_position.y - drag_from
		# Pulling up resists, like a rubber band.
		panel.position.y = rest_y + (pulled if pulled > 0.0 else pulled * 0.15)
		dim.modulate.a = clampf(1.0 - pulled / 600.0, 0.3, 1.0)
