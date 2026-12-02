class_name RegalFrame
extends Control

## Ornaments a card by how far its question (or subject) has come. Laid over the card, it never
## takes input and keeps to the edges so the text stays readable.
##
## `experience` (0-10) adds one gold piece per level from 2 on, until level 10 wears a crown:
##   2 gold rim · 3 two corner scrolls · 4 all four · 5 a second, inner rim · 6 side fleurs
##   7 a scroll on top · 8 a ribbon below · 9 warm gold wash, larger scrolls · 10 crown and glow
## `tier` is the question level: 1 plain, 2-3 (Advanced, Dissertation) an orange rim and wash,
## 4 (Master) a red rim and wash with small red scrolls in the corners.

const GOLD = Color(0.84, 0.65, 0.22)
const GOLD_DEEP = Color(0.7, 0.51, 0.13)
const TIER_COLORS = {2: Color(1, 0.58, 0), 3: Color(1, 0.58, 0), 4: Color(0.85, 0.13, 0.12)}
const CORNER = preload("res://graphics/regal/corner.svg")
const CROWN = preload("res://graphics/regal/crown.svg")
const SIDE = preload("res://graphics/regal/side.svg")
const TOP = preload("res://graphics/regal/top.svg")
const RIBBON = preload("res://graphics/regal/ribbon.svg")

@export_range(0, 10) var experience:= 0:
	set(value):
		experience = clampi(value, 0, 10)
		rebuild()
@export_range(1, 4) var tier:= 1:
	set(value):
		tier = clampi(value, 1, 4)
		rebuild()
## The card's corner radius, so the rims follow its shape.
@export var radius:= 30
## Inside a container (a VBoxContainer row), cover the whole container grown by `grow`
## (left, top, right, bottom) instead of taking a slot in it.
@export var cover_parent:= false
@export var grow:= Vector4.ZERO
## Overall size of the ornaments (1 on phones' cards; smaller on dense PC rows).
@export var ornament_scale:= 1.0

var pieces: Array = [] # [{"node": Control, "place": Callable}]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cover_parent && get_parent() is Container:
		(get_parent() as Container).sort_children.connect(cover)
		cover.call_deferred()
	else:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(place_all)
	rebuild()

func cover() -> void:
	var box = get_parent() as Control
	position = Vector2(-grow.x, -grow.y)
	size = box.size + Vector2(grow.x + grow.z, grow.y + grow.w)

func rebuild() -> void:
	if !is_inside_tree(): return
	for piece in pieces: piece["node"].queue_free()
	pieces.clear()
	var tier_color: Color = TIER_COLORS.get(tier, Color.TRANSPARENT)
	if tier > 1:
		add_rim(Color(tier_color, 0.08), Color(tier_color, 0.7), 3, 0)
	if experience >= 9:
		add_rim(Color(GOLD, 0.1), Color.TRANSPARENT, 0, 0)
	if experience >= 2:
		var rim = add_rim(Color.TRANSPARENT, GOLD, 3 if experience >= 5 else 2, 5 if tier > 1 else 0)
		if experience >= 10:
			rim.shadow_color = Color(GOLD, 0.45)
			rim.shadow_size = 18
	if experience >= 5:
		add_rim(Color.TRANSPARENT, Color(GOLD, 0.6), 1, 11)
	var corner_scale = 1.3 if experience >= 9 else 1.0
	if experience >= 3:
		add_corner(0, GOLD, corner_scale)
		add_corner(3, GOLD, corner_scale)
	if experience >= 4:
		add_corner(1, GOLD, corner_scale)
		add_corner(2, GOLD, corner_scale)
	if tier == 4 && experience < 4:
		for corner in 4: add_corner(corner, tier_color, 0.6)
	if experience >= 6:
		add_piece(SIDE, GOLD, func (node: Control, s: float):
			node.size = Vector2(22, 66) * s
			node.position = Vector2(-node.size.x * 0.5, size.y / 2.0 - node.size.y / 2.0))
		add_piece(SIDE, GOLD, func (node: Control, s: float):
			node.size = Vector2(22, 66) * s
			node.position = Vector2(size.x - node.size.x * 0.5, size.y / 2.0 - node.size.y / 2.0))
	if experience >= 7:
		add_piece(TOP, GOLD, func (node: Control, s: float):
			node.size = Vector2(120, 30) * s
			node.position = Vector2(size.x / 2.0 - node.size.x / 2.0, -node.size.y * 0.55))
	if experience >= 8:
		add_piece(RIBBON, GOLD_DEEP, func (node: Control, s: float):
			node.size = Vector2(140, 34) * s
			node.position = Vector2(size.x / 2.0 - node.size.x / 2.0, size.y - node.size.y * 0.45))
	if experience >= 10:
		add_piece(CROWN, GOLD, func (node: Control, s: float):
			node.size = Vector2(76, 52) * s
			var top_offset = 30.0 * s * 0.55 if experience >= 7 else 0.0
			node.position = Vector2(size.x / 2.0 - node.size.x / 2.0, -node.size.y * 0.8 - top_offset))
	place_all()

func add_rim(fill: Color, border: Color, width: int, inset: int) -> StyleBoxFlat:
	var panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.bg_color = fill
	style.draw_center = fill.a > 0.0
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(maxi(radius - inset, 4))
	style.corner_detail = 10
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	pieces.push_back({"node": panel, "place": func (node: Control, _s: float):
		node.position = Vector2(inset, inset)
		node.size = size - Vector2(inset, inset) * 2.0})
	return style

## Corner 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right.
func add_corner(corner: int, color: Color, extra:= 1.0) -> void:
	var node = add_piece(CORNER, color, func (node: Control, s: float):
		var side = clampf(minf(size.x, size.y) * 0.3, 30.0, 84.0) * extra * s
		node.size = Vector2(side, side)
		var out = side * 0.12
		node.position = Vector2(-out if corner in [0, 2] else size.x - side + out,
			-out if corner in [0, 1] else size.y - side + out))
	node.flip_h = corner in [1, 3]
	node.flip_v = corner in [2, 3]

func add_piece(texture: Texture2D, color: Color, place: Callable) -> TextureRect:
	var node = TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.modulate = color
	add_child(node)
	pieces.push_back({"node": node, "place": place})
	return node

func place_all() -> void:
	for piece in pieces:
		if is_instance_valid(piece["node"]): piece["place"].call(piece["node"], ornament_scale)
