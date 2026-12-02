extends Control

## UINavigationBar with a large title. Put it on top of a screen whose scroll list runs under it
## (the list's top padding leaves room for the header). As the list scrolls, the large title and
## anything else in `rides` move with it and fade, while the bar's glass background, hairline
## and small centered title fade in. Pulling the list down stretches the large title a little.

@export var scroll_path: NodePath
@export var large_title_path: NodePath
## More header nodes that scroll away with the content (a search field, a subtitle).
@export var rides: Array[NodePath] = []
@export var compact_title_path: NodePath
@export var bar_background_path: NodePath
## How far the list scrolls before the small title shows.
@export var collapse_at:= 70.0

var scroll: ScrollContainer
var large: Control
var riders: Array[Control] = []
var homes: Array[float] = []
var compact: CanvasItem
var background: CanvasItem
var last:= INF
var measured:= false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll = get_node_or_null(scroll_path)
	large = get_node_or_null(large_title_path)
	compact = get_node_or_null(compact_title_path)
	background = get_node_or_null(bar_background_path)
	if large != null: riders.push_back(large)
	for path in rides:
		var node = get_node_or_null(path)
		if node is Control: riders.push_back(node)
	await get_tree().process_frame
	homes.clear()
	for rider in riders: homes.push_back(rider.position.y)
	measured = true
	apply(0.0)

func _process(_delta: float) -> void:
	if scroll == null || homes.size() != riders.size(): return
	var offset = scrolled()
	if is_equal_approx(offset, last): return
	apply(offset)

## Also scroll `control` away with the content (for things a screen adds in code).
func add_rider(control: Control) -> void:
	if control == null || control in riders: return
	riders.push_back(control)
	# Before the first measure, its home is taken with everyone else's.
	if measured: homes.push_back(control.position.y + (last if last != INF else 0.0))

## How far the content has moved up (negative while pulled down past the top).
func scrolled() -> float:
	var content: Control = null
	for child in scroll.get_children():
		if child is Control && !(child is ScrollBar):
			content = child
			break
	if content == null: return 0.0
	var style = scroll.get_theme_stylebox("panel")
	var top = style.get_margin(SIDE_TOP) if style != null else 0.0
	return scroll.global_position.y + top - content.global_position.y

func apply(offset: float) -> void:
	last = offset
	for i in riders.size():
		riders[i].position.y = homes[i] - offset
	if large != null:
		large.modulate.a = 1.0 - clampf((offset - collapse_at * 0.35) / (collapse_at * 0.6), 0.0, 1.0)
		large.pivot_offset = Vector2(0, large.size.y / 2.0)
		large.scale = Vector2.ONE * (1.0 + clampf(-offset / 900.0, 0.0, 0.12))
	var shown = clampf((offset - collapse_at) / 26.0, 0.0, 1.0)
	if compact != null: compact.modulate.a = shown
	if background != null: background.modulate.a = shown
