extends Panel

## A rounded card filled with a diagonal two-color gradient and a soft colored shadow, like the
## tiles of the Shortcuts app. Set the colors, or let it pick a pair from the subject id of the
## nearest ancestor that has one (so every subject keeps its own colors).

const PAIRS = [
	[Color("0a84ff"), Color("5e5ce6")], [Color("ff375f"), Color("ff9f0a")],
	[Color("30d158"), Color("00c7be")], [Color("bf5af2"), Color("5e5ce6")],
	[Color("ff9f0a"), Color("ffd60a")], [Color("64d2ff"), Color("0a84ff")],
	[Color("ff453a"), Color("ff375f")], [Color("5e5ce6"), Color("bf5af2")],
	[Color("00c7be"), Color("30d158")], [Color("ff6482"), Color("bf5af2")],
]

@export var color_a:= Color("0a84ff")
@export var color_b:= Color("5e5ce6")
@export var from_subject:= false
@export var radius:= 34
@export var shadow:= true
## A Label to fill with the subject's title (with from_subject).
@export var title_label_path: NodePath
## A TextureRect to show the subject's own icon in (with from_subject).
@export var icon_rect_path: NodePath

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	build()

## Picks the subject's colors and icon again (after its look was edited).
func recolor() -> void:
	var old = get_node_or_null("Fill")
	if old != null:
		remove_child(old)
		old.queue_free()
	build()

func build() -> void:
	if from_subject: pick_subject_colors()
	var style = StyleBoxFlat.new()
	style.bg_color = color_a
	style.set_corner_radius_all(radius)
	style.corner_detail = 12
	if shadow:
		style.shadow_color = Color(color_b.darkened(0.2), 0.35)
		style.shadow_size = 22
		style.shadow_offset = Vector2(0, 10)
	add_theme_stylebox_override("panel", style)
	# The gradient lives in its own rounded mask, so the soft shadow outside stays clean.
	var mask = Panel.new()
	mask.name = "Fill"
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	var mask_style = StyleBoxFlat.new()
	mask_style.set_corner_radius_all(radius)
	mask_style.corner_detail = 12
	mask.add_theme_stylebox_override("panel", mask_style)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(mask)
	move_child(mask, 0)
	var gradient = Gradient.new()
	gradient.set_color(0, color_a)
	gradient.set_color(1, color_b)
	var texture = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(1, 1)
	texture.width = 64
	texture.height = 64
	mask.add_child(full_rect_texture(texture))
	# A faint sheen across the top, as if lit from above.
	var sheen_gradient = Gradient.new()
	sheen_gradient.set_color(0, Color(1, 1, 1, 0.22))
	sheen_gradient.set_color(1, Color(1, 1, 1, 0))
	var sheen_texture = GradientTexture2D.new()
	sheen_texture.gradient = sheen_gradient
	sheen_texture.fill_from = Vector2(0.5, 0)
	sheen_texture.fill_to = Vector2(0.5, 0.6)
	sheen_texture.width = 8
	sheen_texture.height = 64
	mask.add_child(full_rect_texture(sheen_texture))

func full_rect_texture(texture: Texture2D) -> TextureRect:
	var rect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect

func pick_subject_colors() -> void:
	var node = get_parent()
	while node != null && !("subject_id" in node):
		node = node.get_parent()
	if node == null: return
	var id = int(node.subject_id)
	var subject = Main.data.get_subject(id) if Main.data != null else null
	var pair = PAIRS[posmod(id * 7 + 3, PAIRS.size())]
	if subject != null && subject.has_color(): pair = SubjectLook.gradient_of(subject.color)
	color_a = pair[0]
	color_b = pair[1]
	var title_label = get_node_or_null(title_label_path) as Label
	if title_label != null && subject != null: title_label.text = subject.title
	var icon_rect = get_node_or_null(icon_rect_path) as TextureRect
	if icon_rect != null: SubjectLook.show_icon(icon_rect, subject)
