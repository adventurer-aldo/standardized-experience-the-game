extends Control

## Phone home, top right: the time and date in a frosted pill, with the player's picture as a big
## circle that breaks out of the pill's top and bottom (the avatar is the star; the pill sits
## behind it). Tapping opens Sync, where the online account lives. Built in code: place a
## Control node (about 380×110) and it does the rest.

const AVATAR = 104.0
const PILL = 60.0
var time_label: Label
var date_label: Label
var _last_minute:= -1

## Picks its own dark colors, so the app-wide dark pass must leave it alone.
func _enter_tree() -> void:
	add_to_group(Appearance.KEEP_LIGHT)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var dark: bool = Main.dark

	# The pill: right edge tucked under the avatar's middle.
	var pill = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.11, 0.13, 0.72) if dark else Color(1, 1, 1, 0.72)
	style.set_corner_radius_all(int(PILL))
	style.content_margin_left = 24
	style.content_margin_right = AVATAR / 2.0 + 16
	style.shadow_color = Color(0, 0, 0, 0.08)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 4)
	pill.add_theme_stylebox_override("panel", style)
	pill.anchor_left = 0.0
	pill.anchor_right = 1.0
	pill.anchor_top = 0.5
	pill.anchor_bottom = 0.5
	pill.offset_top = -PILL / 2.0
	pill.offset_bottom = PILL / 2.0
	pill.offset_right = -AVATAR / 2.0
	add_child(pill)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_END
	pill.add_child(row)
	time_label = make_label(30, Color.WHITE if dark else Color("1d1d1f"))
	row.add_child(time_label)
	var divider = make_label(26, Color(1, 1, 1, 0.3) if dark else Color(0, 0, 0, 0.25))
	divider.text = "|"
	row.add_child(divider)
	date_label = make_label(26, Color(1, 1, 1, 0.6) if dark else Color("6e6e73"))
	row.add_child(date_label)

	# The avatar: bigger than the pill, with a ring and a soft shadow so it lifts off it.
	var ring = Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_style = StyleBoxFlat.new()
	ring_style.bg_color = Color(1, 1, 1, 0.9) if !dark else Color(0.22, 0.22, 0.25, 0.95)
	ring_style.set_corner_radius_all(int(AVATAR))
	ring_style.corner_detail = 20
	ring_style.shadow_color = Color(0, 0, 0, 0.18)
	ring_style.shadow_size = 18
	ring_style.shadow_offset = Vector2(0, 6)
	ring.add_theme_stylebox_override("panel", ring_style)
	ring.anchor_left = 1.0
	ring.anchor_right = 1.0
	ring.anchor_top = 0.5
	ring.anchor_bottom = 0.5
	ring.offset_left = -AVATAR
	ring.offset_top = -AVATAR / 2.0
	ring.offset_bottom = AVATAR / 2.0
	add_child(ring)
	var inset = 5.0
	var circle = Panel.new()
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	circle.set_anchors_preset(Control.PRESET_FULL_RECT)
	circle.offset_left = inset
	circle.offset_top = inset
	circle.offset_right = -inset
	circle.offset_bottom = -inset
	var circle_style = StyleBoxFlat.new()
	circle_style.bg_color = UI.PRIMARY
	circle_style.set_corner_radius_all(int(AVATAR))
	circle_style.corner_detail = 20
	circle.add_theme_stylebox_override("panel", circle_style)
	circle.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	ring.add_child(circle)
	var texture = Profile.avatar_texture()
	if texture != null:
		var picture = TextureRect.new()
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.texture = texture
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		circle.add_child(picture)
	else:
		var initials = make_label(40, Color.WHITE)
		initials.text = Profile.initials()
		initials.set_anchors_preset(Control.PRESET_FULL_RECT)
		initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		circle.add_child(initials)
	# A presence-style dot when a cloud account is signed in.
	if !Main.data.cloud_token.is_empty():
		var dot = Panel.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot_style = StyleBoxFlat.new()
		dot_style.bg_color = UI.SUCCESS
		dot_style.set_corner_radius_all(20)
		dot_style.border_color = ring_style.bg_color
		dot_style.set_border_width_all(4)
		dot.add_theme_stylebox_override("panel", dot_style)
		dot.size = Vector2(26, 26)
		dot.position = Vector2(AVATAR - 28, AVATAR - 28)
		ring.add_child(dot)
	refresh()

func make_label(size: int, color: Color) -> Label:
	var l = Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _process(_delta: float) -> void:
	if Time.get_datetime_dict_from_system().minute != _last_minute: refresh()

func refresh() -> void:
	var now = Time.get_datetime_dict_from_system()
	_last_minute = now.minute
	time_label.text = "%02d:%02d" % [now.hour, now.minute]
	date_label.text = "%02d/%02d" % [now.day, now.month]

func _gui_input(event: InputEvent) -> void:
	var tapped = (event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT && !event.pressed) \
		|| (event is InputEventScreenTouch && !event.pressed)
	if !tapped: return
	accept_event()
	pivot_offset = size / 2.0
	var tween = create_tween()
	tween.tween_property(self, "scale", Vector2.ONE * 0.94, 0.08)
	tween.tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("sync")
