class_name LabelCanvas
extends Control

## An image with labelled areas and numbered markers on top. Used by the Label editor
## (drawing areas) and the Label quiz (placing pointers, then showing the areas).
## Everything is stored normalized to the image (0..1), so it survives any display size.

## Freehand stroke finished in drawing mode, normalized.
signal stroke_finished(points: PackedVector2Array)
## Clicked the image outside any marker (not in drawing mode), normalized.
signal canvas_pressed(point: Vector2)
signal marker_pressed(id: int)

## Flash an area in a new random color each time; off uses `flash_color` every time.
@export var flash_random_color:= true
@export var flash_color:= Color(1.0, 0.75, 0.0, 0.6)
@export var max_height:= 620.0

const MARKER_RADIUS:= 14.0
const FLASH_TIME:= 1.6

var texture: Texture2D:
	set(value):
		texture = value
		_fit_height()
		queue_redraw()
## [{"polygons": Array of PackedVector2Array (normalized), "color": Color, "visible": bool}]
var areas: Array = []
## [{"id": int, "pos": Vector2, "anchor": Vector2, "text": String, "color": Color, "blink": bool}]
## `anchor` is the exact spot, `pos` where the marker is drawn (moved off others so they never overlap).
var markers: Array = []
var drawing_enabled:= false

var _stroke: PackedVector2Array = []
var _stroking:= false
var _flashes: Dictionary = {} # area index -> {"color": Color, "time": float}
var _clock:= 0.0

## The height it was given (by its scene); with no image yet it takes half of that.
var _base_height:= -1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_fit_height)
	set_process(false)
	_fit_height()

func _fit_height() -> void:
	if _base_height < 0.0 && custom_minimum_size.y > 0.0: _base_height = custom_minimum_size.y
	if texture == null:
		# Nothing to show yet: no need for the whole room.
		if _base_height > 0.0: custom_minimum_size.y = _base_height / 2.0
		return
	if size.x <= 0: return
	var wanted = minf(size.x * texture.get_height() / maxf(texture.get_width(), 1.0), max_height)
	if absf(custom_minimum_size.y - wanted) > 1.0:
		custom_minimum_size.y = wanted

# ------------------------------------------------------------------------------
# Coordinates
# ------------------------------------------------------------------------------
func image_rect() -> Rect2:
	if texture == null: return Rect2(Vector2.ZERO, size)
	var tex_size = texture.get_size()
	var scale_factor = minf(size.x / tex_size.x, size.y / tex_size.y)
	var drawn = tex_size * scale_factor
	return Rect2((size - drawn) / 2.0, drawn)

func to_norm(point: Vector2) -> Vector2:
	var rect = image_rect()
	return (point - rect.position) / rect.size

func from_norm(point: Vector2) -> Vector2:
	var rect = image_rect()
	return rect.position + point * rect.size

func poly_from_norm(poly: PackedVector2Array) -> PackedVector2Array:
	var rect = image_rect()
	var res = PackedVector2Array()
	for point in poly: res.push_back(rect.position + point * rect.size)
	return res

func poly_to_norm(poly: PackedVector2Array) -> PackedVector2Array:
	var rect = image_rect()
	var res = PackedVector2Array()
	for point in poly: res.push_back((point - rect.position) / rect.size)
	return res

# ------------------------------------------------------------------------------
# Areas
# ------------------------------------------------------------------------------
func area_has_point(index: int, norm_point: Vector2) -> bool:
	for poly in areas[index]["polygons"]:
		if Geometry2D.is_point_in_polygon(norm_point, poly): return true
	return false

## Adds a freehand stroke (normalized) to an area, merging it with what it overlaps.
func add_stroke(index: int, norm_points: PackedVector2Array) -> void:
	var pixel_points = poly_from_norm(norm_points)
	var pieces: Array
	if pixel_points.size() < 3 || _poly_area(pixel_points) < 30.0:
		pieces = [_circle(pixel_points[0] if !pixel_points.is_empty() else size / 2.0, 12.0)]
	else:
		pieces = _outer_polygons(Geometry2D.offset_polygon(pixel_points, 0.5))
	var polygons: Array = areas[index]["polygons"].map(poly_from_norm)
	for piece in pieces:
		var merged: PackedVector2Array = piece
		var kept = []
		for existing in polygons:
			if !Geometry2D.intersect_polygons(merged, existing).is_empty():
				var union = _outer_polygons(Geometry2D.merge_polygons(merged, existing))
				if !union.is_empty(): merged = union[0]
			else:
				kept.push_back(existing)
		kept.push_back(merged)
		polygons = kept
	areas[index]["polygons"] = polygons.map(poly_to_norm)
	queue_redraw()

## Biggest polygons first; holes (opposite winding to the biggest) dropped.
func _outer_polygons(polys: Array) -> Array:
	if polys.is_empty(): return []
	var sorted = polys.duplicate()
	sorted.sort_custom(func (a, b): return _poly_area(a) > _poly_area(b))
	var outer_winding = Geometry2D.is_polygon_clockwise(sorted[0])
	return sorted.filter(func (poly): return Geometry2D.is_polygon_clockwise(poly) == outer_winding && poly.size() >= 3)

func _poly_area(poly: PackedVector2Array) -> float:
	var total = 0.0
	for i in poly.size():
		total += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(total) / 2.0

func _circle(center: Vector2, radius: float) -> PackedVector2Array:
	var res = PackedVector2Array()
	for i in 20:
		res.push_back(center + Vector2.from_angle(TAU * i / 20.0) * radius)
	return res

func flash_area(index: int) -> void:
	var color = flash_color
	if flash_random_color:
		color = Color.from_hsv(randf(), 0.85, 1.0, 0.6)
	_flashes[index] = {"color": color, "time": FLASH_TIME}
	set_process(true)

## A random spot inside the area (pixels) that keeps clear of `taken` markers.
func random_point_in_area(index: int, taken: Array) -> Vector2:
	var polys: Array = areas[index]["polygons"].map(poly_from_norm)
	if polys.is_empty(): return size / 2.0
	var bounds = Rect2(polys[0][0], Vector2.ZERO)
	for poly in polys:
		for point in poly: bounds = bounds.expand(point)
	var fallback = Vector2.INF
	for attempt in 300:
		var candidate = bounds.position + Vector2(randf(), randf()) * bounds.size
		if !polys.any(func (poly): return Geometry2D.is_point_in_polygon(candidate, poly)): continue
		if fallback == Vector2.INF: fallback = candidate
		if is_spot_free(candidate, taken): return candidate
	if fallback == Vector2.INF: fallback = bounds.get_center()
	return find_free_spot(fallback, taken)

# ------------------------------------------------------------------------------
# Markers
# ------------------------------------------------------------------------------
func is_spot_free(point: Vector2, taken: Array) -> bool:
	return taken.all(func (other: Vector2): return other.distance_to(point) > MARKER_RADIUS * 2.0 + 2.0)

## Nearest spot to `desired` (pixels) where a marker overlaps none of `taken`.
func find_free_spot(desired: Vector2, taken: Array) -> Vector2:
	if is_spot_free(desired, taken): return desired
	var bounds = Rect2(Vector2.ONE * MARKER_RADIUS, size - Vector2.ONE * MARKER_RADIUS * 2.0)
	for ring in range(1, 30):
		var distance = ring * MARKER_RADIUS * 0.75
		var steps = 8 + ring * 2
		for step in steps:
			var candidate = desired + Vector2.from_angle(TAU * step / steps) * distance
			if bounds.has_point(candidate) && is_spot_free(candidate, taken): return candidate
	return desired

func marker_pixels(except_id:= -1) -> Array:
	return markers.filter(func (marker): return marker["id"] != except_id).map(func (marker): return from_norm(marker["pos"]))

## Adds a marker at `anchor` (normalized), drawn at the nearest free spot. Returns it.
func add_marker(id: int, anchor: Vector2, text: String, color:= Color(1, 0.71, 0)) -> Dictionary:
	var pixel_pos = find_free_spot(from_norm(anchor), marker_pixels())
	var marker = {"id": id, "anchor": anchor, "pos": to_norm(pixel_pos), "text": text, "color": color, "blink": false}
	markers.push_back(marker)
	queue_redraw()
	return marker

func marker_at(point: Vector2) -> int:
	for i in range(markers.size() - 1, -1, -1):
		if from_norm(markers[i]["pos"]).distance_to(point) <= MARKER_RADIUS + 3.0: return markers[i]["id"]
	return -1

func get_marker(id: int) -> Dictionary:
	for marker in markers:
		if marker["id"] == id: return marker
	return {}

func set_blink(id: int, on: bool) -> void:
	for marker in markers:
		marker["blink"] = on && marker["id"] == id
	set_process(on || !_flashes.is_empty())
	queue_redraw()

# ------------------------------------------------------------------------------
# Input / drawing
# ------------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if !image_rect().has_point(event.position): return
			accept_event()
			var hit = marker_at(event.position)
			if hit != -1 && !drawing_enabled:
				marker_pressed.emit(hit)
			elif drawing_enabled:
				_stroking = true
				_stroke = PackedVector2Array([event.position])
			else:
				canvas_pressed.emit(to_norm(event.position))
		elif _stroking:
			accept_event()
			_stroking = false
			stroke_finished.emit(poly_to_norm(_stroke))
			_stroke = PackedVector2Array()
			queue_redraw()
	elif event is InputEventMouseMotion && _stroking:
		var rect = image_rect()
		_stroke.push_back(event.position.clamp(rect.position, rect.end))
		queue_redraw()

func _process(delta: float) -> void:
	_clock += delta
	for index in _flashes.keys():
		_flashes[index]["time"] -= delta
		if _flashes[index]["time"] <= 0.0: _flashes.erase(index)
	if _flashes.is_empty() && !markers.any(func (marker): return marker["blink"]):
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var rect = image_rect()
	if texture != null:
		draw_texture_rect(texture, rect, false)
	else:
		draw_rect(rect, Color(1, 1, 1, 0.35))
		draw_string(get_theme_default_font(), rect.get_center() - Vector2(90, 0), "Paste an image first", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0, 0, 0, 0.6))

	for i in areas.size():
		var area: Dictionary = areas[i]
		var color: Color = area.get("color", Color(0, 1, 0, 0.35))
		var visible_now = area.get("visible", true)
		if _flashes.has(i):
			var flash: Dictionary = _flashes[i]
			color = flash["color"]
			color.a *= 0.35 + 0.65 * absf(sin((FLASH_TIME - flash["time"]) * 7.0))
			visible_now = true
		if !visible_now: continue
		for poly in area["polygons"]:
			_draw_poly(poly_from_norm(poly), color)

	if _stroking && _stroke.size() > 1:
		draw_polyline(_stroke, Color(0, 0.7, 0), 2.0)

	var font = get_theme_default_font()
	for marker in markers:
		var center = from_norm(marker["pos"])
		var anchor = from_norm(marker["anchor"])
		if center.distance_to(anchor) > 2.0:
			draw_line(anchor, center, Color(0, 0, 0, 0.8), 1.5)
			draw_circle(anchor, 3.0, Color(0, 0, 0, 0.9))
		var color: Color = marker["color"]
		if marker["blink"] && fmod(_clock, 0.4) < 0.2: color = Color(1, 0.1, 0.1)
		draw_circle(center, MARKER_RADIUS, color)
		draw_circle(center, MARKER_RADIUS, Color.BLACK, false, 1.5)
		var text: String = marker["text"]
		var text_size = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		draw_string(font, center + Vector2(-text_size.x / 2.0, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)

func _draw_poly(poly: PackedVector2Array, color: Color) -> void:
	if poly.size() < 3: return
	if Geometry2D.triangulate_polygon(poly).is_empty():
		var closed = poly.duplicate()
		closed.push_back(poly[0])
		draw_polyline(closed, Color(color, 1.0), 2.0)
	else:
		draw_colored_polygon(poly, color)

# ------------------------------------------------------------------------------
# Saving
# ------------------------------------------------------------------------------
## Polygons as flat [x0, y0, x1, y1, ...] float arrays, so they survive JSON.
static func serialize_polygons(polygons: Array) -> Array:
	return polygons.map(func (poly):
		var flat = []
		for point in poly: flat.append_array([point.x, point.y])
		return flat
	)

static func deserialize_polygons(data) -> Array:
	var res = []
	if !(data is Array): return res
	for flat in data:
		var poly = PackedVector2Array()
		for i in range(0, Array(flat).size() - 1, 2):
			poly.push_back(Vector2(float(flat[i]), float(flat[i + 1])))
		if poly.size() >= 3: res.push_back(poly)
	return res
