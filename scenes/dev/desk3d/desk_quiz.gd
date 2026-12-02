extends Node3D
## Prototype (run with F6): the quiz as A4 sheets stacked on a 3D desk. Not wired into the game.
##
## Each sheet is a 2D page (quiz_page.gd) rendered into a SubViewport and shown on a 3D sheet.
## The mouse points at the top sheet: its position on the paper is pushed into that page, so
## the answers work exactly like 2D controls (hover, click, drag-select); keys go to the page too.
## While you write, a 3D pen writes with the handwriting; left alone, it's put down on the desk.
##
## Flip: the buttons, PageDown / PageUp, the mouse's forward / back buttons, or Tab past the
## last answer of a page. Flipped sheets lie face down on a pile to the left, like a booklet.
## Mouse wheel zooms in on where the mouse points.

const QuizPage = preload("res://scenes/dev/desk3d/quiz_page.gd")
const Pen3D = preload("res://scenes/dev/desk3d/pen_3d.gd")
const PAGE_SHADER = preload("res://scenes/dev/desk3d/page.gdshader")
const WOOD_SHADER = preload("res://scenes/dev/desk3d/wood.gdshader")

## A4, in metres.
const SHEET = Vector2(0.21, 0.297)
## Height of a sheet over the one under it.
const SHEET_GAP = 0.0007
## Page texture pixels per page pixel.
const RENDER_SCALE = 1.5
const FLIP_TIME = 0.8
## The pen goes back to the desk after this many seconds without writing.
const PUT_DOWN_AFTER = 1.4
const CAMERA_DISTANCE = Vector2(0.47, 0.19)
const CAMERA_DIRECTION = Vector3(0.0, 0.9, 0.42)

const PAGES = [
	{"title": "Science — End of Term Test", "questions": [
		{"n": 1, "kind": "open", "text": "What process do plants use to turn sunlight into chemical energy?"},
		{"n": 2, "kind": "choice", "text": "Which organelle is known as the powerhouse of the cell?",
			"options": ["Nucleus", "Mitochondrion", "Ribosome", "Golgi apparatus"]},
		{"n": 3, "kind": "gap", "text": "At sea level, water boils at {_} °C and freezes at {_} °C.",
			"answers": [["100"], ["0"]]},
	]},
	{"questions": [
		{"n": 4, "kind": "open", "lines": 3, "text": "Explain, in your own words, why most leaves are green."},
		{"n": 5, "kind": "choice", "many": true, "text": "Which of these animals are mammals?",
			"options": ["Whale", "Shark", "Bat", "Penguin"]},
		{"n": 6, "kind": "open", "text": "Name the star closest to the Earth."},
	]},
	{"questions": [
		{"n": 7, "kind": "gap", "text": "The chemical symbol for gold is {_}, and for iron it is {_}.",
			"answers": [["Au"], ["Fe"]]},
		{"n": 8, "kind": "open", "lines": 4, "text": "Describe the water cycle, from the sea back to the sea."},
		{"n": 9, "kind": "choice", "text": "Sound travels fastest through…",
			"options": ["air", "water", "steel", "a vacuum"]},
	]},
	{"last": true, "questions": [
		{"n": 10, "kind": "open", "lines": 2, "text": "What is the difference between weather and climate?"},
		{"n": 11, "kind": "choice", "text": "The Great Wall of China can be seen from the Moon with the naked eye.",
			"options": ["True", "False"]},
		{"n": 12, "kind": "open", "text": "Which is the largest ocean on Earth?"},
	]},
]

## One per sheet, top first: {"viewport", "content", "mesh", "material", "t", "forward",
## "tween", "right": Transform3D, "left": Transform3D, "y_right", "y_left"}.
var pages: Array = []
## The sheet on top of the right pile (the one you answer on).
var current:= 0
var camera: Camera3D
var pen: Node3D
var page_label: Label
var previous_button: Button
var next_button: Button
var zoom:= 0.0
var zoom_target:= 0.0
var zoom_point:= Vector3.ZERO
var look:= Vector3.ZERO
## The left button went down on the page: the drag keeps going to it off the edge too.
var dragging:= false
var overlay_buttons: Array = []
var was_low_processor:= false

func _ready() -> void:
	# The desk animates every frame; the game's power-saving redraws would stall it.
	was_low_processor = OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	build_room()
	for i in PAGES.size(): pages.append(make_page(i))
	for page in pages: apply_flip(page)
	pen = Pen3D.new()
	add_child(pen)
	build_overlay()
	look = camera_target()
	update_camera(1.0)

func _exit_tree() -> void:
	OS.low_processor_usage_mode = was_low_processor

# ==============================================================================
# SCENE
# ==============================================================================
func build_room() -> void:
	var environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.05, 0.045, 0.04)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.58, 0.52)
	environment.ambient_light_energy = 0.32
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world = WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 2.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	sun.look_at_from_position(Vector3(-0.4, 1.0, -0.5), Vector3.ZERO)

	var lamp = OmniLight3D.new()
	lamp.position = Vector3(-0.45, 0.55, -0.35)
	lamp.light_color = Color(1.0, 0.82, 0.6)
	lamp.light_energy = 0.35
	lamp.omni_range = 1.8
	add_child(lamp)

	var desk = MeshInstance3D.new()
	var top = BoxMesh.new()
	top.size = Vector3(1.8, 0.04, 1.1)
	desk.mesh = top
	desk.position = Vector3(0, -0.02, 0.05)
	var wood = ShaderMaterial.new()
	wood.shader = WOOD_SHADER
	desk.material_override = wood
	add_child(desk)

	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 0.02
	camera.far = 10.0
	add_child(camera)

func make_page(i: int) -> Dictionary:
	var viewport = SubViewport.new()
	viewport.size = Vector2i(QuizPage.SIZE * RENDER_SCALE)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_2d = Viewport.MSAA_2X
	add_child(viewport)
	# The page is laid out at A4 size and drawn (and clicked) RENDER_SCALE times bigger.
	viewport.canvas_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * RENDER_SCALE)
	var content = QuizPage.new()
	viewport.add_child(content)
	content.build(PAGES[i], i + 1, PAGES.size())
	content.ran_off_end.connect(func ():
		if current == i && flip_next(): focus_first.call_deferred(current))
	content.ran_off_start.connect(func ():
		if current == i && flip_previous(): focus_last.call_deferred(current))

	var plane = PlaneMesh.new()
	plane.size = SHEET
	plane.subdivide_width = 48
	plane.center_offset = Vector3(SHEET.x / 2.0, 0, 0)
	var material = ShaderMaterial.new()
	material.shader = PAGE_SHADER
	material.set_shader_parameter("page_tex", viewport.get_texture())
	material.set_shader_parameter("width", SHEET.x)
	var mesh = MeshInstance3D.new()
	mesh.mesh = plane
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

	# Not quite square on each pile, so the sheets show as a pile.
	var rng = RandomNumberGenerator.new()
	rng.seed = i * 7 + 3
	var jitter = func () -> Transform3D:
		return Transform3D(Basis(Vector3.UP, rng.randf_range(-0.012, 0.012)),
			Vector3(rng.randf_range(-0.0025, 0.0025), 0, rng.randf_range(-0.003, 0.003)))
	return {"viewport": viewport, "content": content, "mesh": mesh, "material": material,
		"t": 0.0, "forward": true, "tween": null, "right": jitter.call(), "left": jitter.call(),
		"y_right": (PAGES.size() - i) * SHEET_GAP, "y_left": (i + 1) * SHEET_GAP}

func build_overlay() -> void:
	var layer = CanvasLayer.new()
	add_child(layer)
	var root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_top = -64
	bar.offset_bottom = -18
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	var previous = UI.button("◀  Previous page", func (): flip_previous(), UI.Kind.SECONDARY)
	var next = UI.button("Next page  ▶", func (): flip_next())
	previous_button = previous
	next_button = next
	overlay_buttons = [previous, next]
	for button in overlay_buttons: button.focus_mode = Control.FOCUS_NONE
	page_label = UI.label("", 18, Color(1, 1, 1, 0.9))
	page_label.custom_minimum_size.x = 120
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.add_child(previous)
	bar.add_child(page_label)
	bar.add_child(next)
	var hint = UI.label("3D desk quiz prototype · point and click to answer · PgDn / PgUp or mouse side buttons flip · wheel zooms", 14, Color(1, 1, 1, 0.55))
	hint.position = Vector2(16, 12)
	root.add_child(hint)
	update_page_label()

func update_page_label() -> void:
	page_label.text = "Page %d / %d" % [current + 1, pages.size()]
	previous_button.disabled = current == 0
	next_button.disabled = current == pages.size() - 1

# ==============================================================================
# FLIPPING
# ==============================================================================
func flip_next() -> bool:
	if current >= pages.size() - 1: return false
	leave_page(current)
	flip(pages[current], 1.0)
	current += 1
	update_page_label()
	return true

func flip_previous() -> bool:
	if current <= 0: return false
	leave_page(current)
	current -= 1
	flip(pages[current], 0.0)
	update_page_label()
	return true

func leave_page(i: int) -> void:
	pages[i]["viewport"].gui_release_focus()
	pages[i]["content"].point(Vector2(-1, -1))
	dragging = false

func flip(page: Dictionary, to: float) -> void:
	if page["tween"] != null: page["tween"].kill()
	page["forward"] = to > page["t"]
	page["mesh"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var tween = create_tween()
	tween.tween_method(func (t: float):
		page["t"] = t
		apply_flip(page), page["t"], to, FLIP_TIME * absf(to - page["t"]))
	tween.tween_callback(func (): page["mesh"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	page["tween"] = tween

## Bends and places a sheet for how far it has flipped. The free edge leads, the spine follows,
## so the sheet curls up off the pile as it turns.
func apply_flip(page: Dictionary) -> void:
	var t: float = page["t"]
	var leading = smoothstep(0.0, 0.72, t) if page["forward"] else smoothstep(0.28, 1.0, t)
	var trailing = smoothstep(0.28, 1.0, t) if page["forward"] else smoothstep(0.0, 0.72, t)
	var material: ShaderMaterial = page["material"]
	material.set_shader_parameter("tip_angle", PI * leading)
	material.set_shader_parameter("root_angle", PI * trailing)
	material.set_shader_parameter("y_right", page["y_right"])
	material.set_shader_parameter("y_left", page["y_left"])
	var blend = smoothstep(0.0, 1.0, t)
	material.set_shader_parameter("pile_blend", blend)
	page["mesh"].transform = page["right"].interpolate_with(page["left"], blend)

func focus_first(i: int) -> void:
	var fields: Array = pages[i]["content"].fields
	if !fields.is_empty(): pages[i]["content"].focus_field(fields[0])

func focus_last(i: int) -> void:
	var fields: Array = pages[i]["content"].fields
	if !fields.is_empty(): pages[i]["content"].focus_field(fields.back())

# ==============================================================================
# INPUT — the mouse points at the top sheet; keys go to it.
# ==============================================================================
## Before the GUI: the game's Main autoload covers the screen and would take the mouse. Only
## the overlay's own buttons keep their clicks.
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed && !event.echo && event.keycode == KEY_PAGEDOWN: flip_next()
		elif event.pressed && !event.echo && event.keycode == KEY_PAGEUP: flip_previous()
		else: pages[current]["viewport"].push_input(event, true)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouse:
		for button in overlay_buttons:
			if button.get_global_rect().has_point(event.position) && !dragging: return
		handle_mouse(event)
		get_viewport().set_input_as_handled()

func handle_mouse(event: InputEventMouse) -> void:
	if event is InputEventMouseButton && event.pressed:
		match event.button_index:
			MOUSE_BUTTON_XBUTTON2:
				flip_next()
				return
			MOUSE_BUTTON_XBUTTON1:
				flip_previous()
				return
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var up = event.button_index == MOUSE_BUTTON_WHEEL_UP
				zoom_target = clampf(zoom_target + (0.2 if up else -0.2), 0.0, 1.0)
				if up: zoom_point = desk_point(event.position)
				return
	if !(event is InputEventMouseButton || event is InputEventMouseMotion): return
	var at = page_point(event.position)
	var page = pages[current]
	if at == null:
		page["content"].point(Vector2(-1, -1))
		return
	var inside = Rect2(Vector2.ZERO, QuizPage.SIZE).has_point(at)
	page["content"].point(at)
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed && !inside:
			page["viewport"].gui_release_focus()
			return
		dragging = event.pressed
	if !inside && !dragging && event is InputEventMouseButton: return
	var forwarded: InputEventMouse = event.duplicate()
	# The viewport's pixels: its canvas transform scales them back to page pixels.
	forwarded.position = at * RENDER_SCALE
	forwarded.global_position = at * RENDER_SCALE
	page["viewport"].push_input(forwarded, true)

## Where on the top sheet (page pixels, possibly off the sheet) the mouse points; null while
## that sheet is lifted.
func page_point(screen: Vector2) -> Variant:
	var page = pages[current]
	if page["t"] > 0.001: return null
	var to_page: Transform3D = page["mesh"].global_transform.affine_inverse()
	var origin = to_page * camera.project_ray_origin(screen)
	var direction = to_page.basis * camera.project_ray_normal(screen)
	if absf(direction.y) < 0.00001: return null
	var k = (page["y_right"] - origin.y) / direction.y
	if k < 0.0: return null
	var hit = origin + direction * k
	return Vector2(hit.x / SHEET.x, hit.z / SHEET.y + 0.5) * QuizPage.SIZE

## A point of the top sheet (page pixels) in the world, `lift` metres off it.
func sheet_to_world(page: Dictionary, at: Vector2, lift:= 0.0) -> Vector3:
	var uv = at / QuizPage.SIZE
	return page["mesh"].global_transform * Vector3(uv.x * SHEET.x, page["y_right"] + lift, (uv.y - 0.5) * SHEET.y)

func desk_point(screen: Vector2) -> Vector3:
	var origin = camera.project_ray_origin(screen)
	var direction = camera.project_ray_normal(screen)
	if direction.y > -0.0001: return zoom_point
	return origin + direction * (-origin.y / direction.y)

# ==============================================================================
# EVERY FRAME — the camera and the pen.
# ==============================================================================
func _process(delta: float) -> void:
	update_camera(delta)
	update_pen(delta)

## Centred on the sheet while nothing is flipped, between the two piles after that.
func camera_target() -> Vector3:
	var base = Vector3(SHEET.x / 2.0 if current == 0 else 0.03, 0, 0.022)
	return base.lerp(zoom_point, zoom * 0.85)

func update_camera(delta: float) -> void:
	zoom = lerpf(zoom, zoom_target, 1.0 - exp(-8.0 * delta))
	look = look.lerp(camera_target(), 1.0 - exp(-6.0 * delta))
	var distance = lerpf(CAMERA_DISTANCE.x, CAMERA_DISTANCE.y, zoom)
	camera.look_at_from_position(look + CAMERA_DIRECTION.normalized() * distance, look)

## The pen is in the hand while an answer on the top sheet is being written, and goes back down
## on the desk a moment after the writing stops.
func update_pen(delta: float) -> void:
	var page = pages[current]
	var field: TextEdit = page["content"].writing_field()
	var hand = Handwriting.of(field) if field != null else null
	if hand == null || hand.idle > PUT_DOWN_AFTER || page["t"] > 0.001:
		pen.follow(delta, false, Vector3.ZERO, false)
		return
	var on_page = hand.get_global_transform() * hand.pen_pos
	pen.follow(delta, true, sheet_to_world(page, on_page, 0.0002), hand.pen_down)
