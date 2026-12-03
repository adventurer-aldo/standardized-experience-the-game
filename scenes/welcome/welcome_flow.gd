extends Control

## First start: a short Apple-style setup — hello, what to call you, a profile picture, done.
## Nothing here makes a cloud account (that's for Sync, whenever the player wants one).
## The default soundtrack starts downloading after the first page (see SoundtrackDownload),
## with a heads-up about its size first; it keeps going after this screen closes.
## Built in code; the same script serves the PC (landscape) and the phone (portrait) layout.

const PICTURE_PATH = "user://profile_picture.png"
## The website's default avatars (public/avatars), 1-5 male, 6-10 female.
const AVATARS = 10

static func avatar_path(n: int) -> String:
	return "res://graphics/avatars/%d.svg" % n
const PICTURE_SIZE = 512

const BG = Color("f5f5f7")
const INK = Color("1d1d1f")
const SUBTLE = Color("6e6e73")
const BLUE = Color("0071e3")
const LINK = Color("0066cc")
const FIELD_LINE = Color("d2d2d7")
const CARD = Color.WHITE

const MASK_SHADER = """
shader_type canvas_item;
// 0.5 = circle; smaller = rounded square (iOS app icon is about 0.225).
uniform float radius = 0.5;
void fragment() {
	vec2 p = abs(UV - 0.5);
	vec2 q = p - (0.5 - radius);
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	float aa = fwidth(d);
	COLOR = texture(TEXTURE, UV);
	COLOR.a *= 1.0 - smoothstep(-aa, aa, d);
}
"""

var s:= 1.0 # layout scale: 1 on PC, larger on the phone canvas
var page:= 0
var pages: Array[Control] = []
var stage: Control
var dots: HBoxContainer
var back_button: Button
var download_pill: PanelContainer
var download_label: Label
var download_bar: ProgressBar
var title_font: FontVariation

var first_name: LineEdit
var last_name: LineEdit
var name_continue: Button
var avatar_image: TextureRect
var avatar_initials: Label
var photo_continue: Button
var photo_skip: Button
var done_title: Label
var done_note: Label
var picture: Texture2D
var busy:= false

func _ready() -> void:
	s = 1.5 if Main.is_mobile() && !Main.is_desktop_next() else 1.0
	var base_font = get_theme_default_font()
	title_font = FontVariation.new()
	title_font.base_font = base_font
	title_font.variation_embolden = 0.9
	title_font.spacing_glyph = -1
	build()
	show_page(0, false)
	Main.wipe_out()

# ==============================================================================
# LAYOUT
# ==============================================================================
func build() -> void:
	var bg = ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	stage = Control.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(stage)
	for builder in [build_hello, build_name, build_photo, build_done]:
		var p: Control = builder.call()
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.visible = false
		stage.add_child(p)
		pages.push_back(p)

	back_button = Button.new()
	back_button.text = "‹ Back"
	back_button.flat = true
	style_link(back_button, 17)
	back_button.position = Vector2(24, 20) * s
	back_button.pressed.connect(go_back)
	add_child(back_button)

	dots = HBoxContainer.new()
	dots.alignment = BoxContainer.ALIGNMENT_CENTER
	dots.add_theme_constant_override("separation", int(8 * s))
	dots.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	dots.offset_top = -40 * s
	dots.offset_bottom = -24 * s
	dots.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(dots)
	for i in pages.size():
		var dot = Panel.new()
		dot.custom_minimum_size = Vector2(8, 8) * s
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style = StyleBoxFlat.new()
		style.set_corner_radius_all(int(8 * s))
		style.bg_color = FIELD_LINE
		dot.add_theme_stylebox_override("panel", style)
		dots.add_child(dot)

	build_download_pill()

## A centered column, as wide as reads well, for one page.
func column(spacing:= 14.0) -> Array:
	var page_root = Control.new()
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	page_root.add_child(center)
	var box = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.custom_minimum_size.x = minf(560.0 * s, get_viewport_rect().size.x - 64.0 * s)
	box.add_theme_constant_override("separation", int(spacing * s))
	center.add_child(box)
	return [page_root, box]

func title(text: String) -> Label:
	var l = text_label(text, 38, INK)
	l.add_theme_font_override("font", title_font)
	return l

func text_label(text: String, size: float, color: Color) -> Label:
	var l = Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", int(size * s))
	l.add_theme_color_override("font_color", color)
	return l

func gap(height: float) -> Control:
	var c = Control.new()
	c.custom_minimum_size.y = height * s
	return c

func primary_button(text: String, callback: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52 * s)
	b.focus_mode = Control.FOCUS_ALL
	var states = {"normal": BLUE, "hover": BLUE.lightened(0.06), "pressed": BLUE.darkened(0.08),
		"disabled": Color(BLUE, 0.3), "focus": BLUE}
	for state in states:
		var style = StyleBoxFlat.new()
		style.bg_color = states[state]
		style.set_corner_radius_all(int(14 * s))
		style.corner_detail = 12
		if state == "focus":
			style.draw_center = false
			style.border_color = Color(BLUE, 0.45)
			style.set_border_width_all(int(3 * s))
			style.set_expand_margin_all(3 * s)
		b.add_theme_stylebox_override(state, style)
	b.add_theme_font_override("font", title_font)
	b.add_theme_font_size_override("font_size", int(18 * s))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, Color.WHITE if c != "font_disabled_color" else Color(1, 1, 1, 0.8))
	b.pressed.connect(callback)
	b.button_down.connect(func (): create_tween().tween_property(b, "scale", Vector2.ONE * 0.97, 0.08))
	b.button_up.connect(func (): create_tween().tween_property(b, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	b.resized.connect(func (): b.pivot_offset = b.size / 2.0)
	return b

func link_button(text: String, callback: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.flat = true
	style_link(b, 17)
	b.pressed.connect(callback)
	return b

func style_link(b: Button, size: float) -> void:
	b.add_theme_font_size_override("font_size", int(size * s))
	for c in ["font_color", "font_focus_color"]: b.add_theme_color_override(c, LINK)
	b.add_theme_color_override("font_hover_color", LINK.lightened(0.15))
	b.add_theme_color_override("font_pressed_color", LINK.darkened(0.2))
	var empty = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(state, empty)

func masked(texture: Texture2D, size: float, radius: float) -> TextureRect:
	var rect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.custom_minimum_size = Vector2.ONE * size * s
	var shader = Shader.new()
	shader.code = MASK_SHADER
	var mat = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("radius", radius)
	rect.material = mat
	return rect

func centered(control: Control) -> Control:
	var c = CenterContainer.new()
	c.add_child(control)
	return c

# ------------------------------------------------------------------ 1. hello
func build_hello() -> Control:
	var parts = column(12)
	var box: VBoxContainer = parts[1]
	var icon = masked(load("res://icon.jpg"), 112, 0.225)
	icon.name = "AppIcon"
	box.add_child(centered(icon))
	box.add_child(gap(10))
	box.add_child(title("Welcome to\nStandardized Experience"))
	box.add_child(text_label("Level up your learning.", 19, SUBTLE))
	box.add_child(gap(26))
	if SoundtrackDownload.is_needed():
		box.add_child(info_card("icon_download", "About 15 MB of music comes next",
			"The soundtrack downloads once, while you set up. On mobile data it counts toward your plan, so Wi-Fi is best."))
		box.add_child(gap(10))
	box.add_child(primary_button("Continue", func (): next()))
	return parts[0]

## A white rounded card with a tinted icon and two lines of text (an iOS "feature row").
func info_card(icon_name: String, heading: String, body: String) -> Control:
	var card = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = CARD
	style.set_corner_radius_all(int(16 * s))
	style.corner_detail = 12
	style.set_content_margin_all(16 * s)
	style.shadow_color = Color(0, 0, 0, 0.04)
	style.shadow_size = int(10 * s)
	style.shadow_offset = Vector2(0, 3 * s)
	card.add_theme_stylebox_override("panel", style)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", int(14 * s))
	card.add_child(row)
	var badge = PanelContainer.new()
	var badge_style = StyleBoxFlat.new()
	badge_style.bg_color = BLUE
	badge_style.set_corner_radius_all(int(10 * s))
	badge_style.set_content_margin_all(8 * s)
	badge.add_theme_stylebox_override("panel", badge_style)
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var icon = TextureRect.new()
	icon.texture = load("res://graphics/mobile/%s.svg" % icon_name)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * 22 * s
	badge.add_child(icon)
	row.add_child(badge)
	var texts = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", int(2 * s))
	var h = text_label(heading, 16, INK)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	h.add_theme_font_override("font", title_font)
	texts.add_child(h)
	var b = text_label(body, 14, SUBTLE)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	texts.add_child(b)
	row.add_child(texts)
	return card

# ------------------------------------------------------------------ 2. name
func build_name() -> Control:
	var parts = column(12)
	var box: VBoxContainer = parts[1]
	box.add_child(title("What should we\ncall you?"))
	box.add_child(text_label("Your name goes on your quizzes and journeys. You can change it later in Settings.", 17, SUBTLE))
	box.add_child(gap(18))
	var group = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = CARD
	style.set_corner_radius_all(int(14 * s))
	style.corner_detail = 12
	group.add_theme_stylebox_override("panel", style)
	var rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	group.add_child(rows)
	first_name = grouped_field("First name", Main.data.first_name)
	last_name = grouped_field("Last name", Main.data.last_name)
	rows.add_child(first_name)
	var line = ColorRect.new()
	line.color = FIELD_LINE
	line.custom_minimum_size.y = maxf(1.0, s)
	var inset = MarginContainer.new()
	inset.add_theme_constant_override("margin_left", int(18 * s))
	inset.add_child(line)
	rows.add_child(inset)
	rows.add_child(last_name)
	box.add_child(group)
	box.add_child(gap(18))
	name_continue = primary_button("Continue", save_name)
	box.add_child(name_continue)
	first_name.text_changed.connect(func (_t): refresh_name())
	first_name.text_submitted.connect(func (_t): last_name.grab_focus())
	last_name.text_submitted.connect(func (_t): if !name_continue.disabled: save_name())
	refresh_name()
	return parts[0]

func grouped_field(placeholder: String, value: String) -> LineEdit:
	var edit = LineEdit.new()
	edit.placeholder_text = placeholder
	edit.text = value
	edit.custom_minimum_size.y = 52 * s
	edit.add_theme_font_size_override("font_size", int(18 * s))
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_placeholder_color", Color("c7c7cc"))
	edit.add_theme_color_override("caret_color", BLUE)
	edit.add_theme_color_override("selection_color", Color(BLUE, 0.25))
	var style = StyleBoxEmpty.new()
	style.content_margin_left = 18 * s
	style.content_margin_right = 18 * s
	for state in ["normal", "focus", "read_only"]: edit.add_theme_stylebox_override(state, style)
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	return edit

func refresh_name() -> void:
	name_continue.disabled = first_name.text.strip_edges().is_empty()

func save_name() -> void:
	if first_name.text.strip_edges().is_empty(): return
	Main.data.first_name = first_name.text.strip_edges()
	Main.data.last_name = last_name.text.strip_edges()
	Main.data.save()
	refresh_avatar()
	next()

# ------------------------------------------------------------------ 3. photo
func build_photo() -> Control:
	var parts = column(12)
	var box: VBoxContainer = parts[1]
	box.add_child(title("Add a profile picture"))
	box.add_child(text_label("It stays on this device. Pick a photo or a character, or skip it for now.", 17, SUBTLE))
	box.add_child(gap(20))

	var holder = Control.new()
	holder.custom_minimum_size = Vector2.ONE * 168 * s
	var circle = Panel.new()
	circle.set_anchors_preset(Control.PRESET_FULL_RECT)
	var circle_style = StyleBoxFlat.new()
	circle_style.bg_color = Color("a1a1a6")
	circle_style.set_corner_radius_all(int(84 * s))
	circle_style.corner_detail = 24
	circle.add_theme_stylebox_override("panel", circle_style)
	holder.add_child(circle)
	avatar_initials = Label.new()
	avatar_initials.set_anchors_preset(Control.PRESET_FULL_RECT)
	avatar_initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar_initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar_initials.add_theme_font_override("font", title_font)
	avatar_initials.add_theme_font_size_override("font_size", int(64 * s))
	avatar_initials.add_theme_color_override("font_color", Color.WHITE)
	holder.add_child(avatar_initials)
	avatar_image = masked(null, 168, 0.5)
	avatar_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(avatar_image)
	box.add_child(centered(holder))
	box.add_child(centered(link_button("Choose Photo…", pick_picture)))
	box.add_child(text_label("or pick a character", 14, SUBTLE))
	var choices = HFlowContainer.new()
	choices.alignment = FlowContainer.ALIGNMENT_CENTER
	choices.add_theme_constant_override("h_separation", int(8 * s))
	choices.add_theme_constant_override("v_separation", int(8 * s))
	for i in range(1, AVATARS + 1):
		var choice = TextureButton.new()
		choice.texture_normal = load(avatar_path(i))
		choice.ignore_texture_size = true
		choice.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		choice.custom_minimum_size = Vector2.ONE * 46 * s
		choice.tooltip_text = "Character %d" % i
		choice.pressed.connect(use_avatar.bind(i))
		choice.mouse_entered.connect(func ():
			choice.pivot_offset = choice.size / 2.0
			create_tween().tween_property(choice, "scale", Vector2.ONE * 1.1, 0.15))
		choice.mouse_exited.connect(func (): create_tween().tween_property(choice, "scale", Vector2.ONE, 0.15))
		choices.add_child(choice)
	box.add_child(choices)
	box.add_child(gap(14))
	photo_continue = primary_button("Continue", func (): next())
	box.add_child(photo_continue)
	photo_skip = link_button("Not Now", func ():
		clear_picture()
		next())
	box.add_child(centered(photo_skip))
	if !Main.data.profile_picture_path.is_empty() && FileAccess.file_exists(Main.data.profile_picture_path):
		var image = Image.load_from_file(Main.data.profile_picture_path)
		if image != null && !image.is_empty(): picture = ImageTexture.create_from_image(image)
	elif Main.data.profile_avatar.begins_with("default:"):
		var n = int(Main.data.profile_avatar.trim_prefix("default:"))
		if n >= 1 && n <= AVATARS: picture = load(avatar_path(n))
	refresh_avatar()
	return parts[0]

func refresh_avatar() -> void:
	if avatar_initials == null: return
	var initials = ""
	for part in [Main.data.first_name, Main.data.last_name]:
		if !str(part).strip_edges().is_empty(): initials += str(part).strip_edges().left(1).to_upper()
	avatar_initials.text = initials
	avatar_image.texture = picture
	photo_continue.visible = picture != null
	photo_skip.text = "Not Now" if picture == null else "Remove Photo"

## The OS's own picker when there is one (Windows, macOS, Linux portals, Android).
func pick_picture() -> void:
	var dialog = FileDialog.new()
	dialog.title = "Choose a profile picture"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Pictures"])
	dialog.use_native_dialog = DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)
	dialog.file_selected.connect(func (path: String):
		dialog.queue_free()
		use_picture(path))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.7)

## Crops the middle square, shrinks it to PICTURE_SIZE and keeps it as a PNG.
func use_picture(path: String) -> void:
	var image = Image.load_from_file(path)
	if image == null || image.is_empty():
		Main.toast("That picture couldn't be opened")
		return
	var side = mini(image.get_width(), image.get_height())
	image = image.get_region(Rect2i((image.get_width() - side) / 2, (image.get_height() - side) / 2, side, side))
	if side > PICTURE_SIZE: image.resize(PICTURE_SIZE, PICTURE_SIZE, Image.INTERPOLATE_LANCZOS)
	if image.save_png(PICTURE_PATH) != OK:
		Main.toast("The picture couldn't be saved")
		return
	picture = ImageTexture.create_from_image(image)
	Main.data.profile_picture_path = PICTURE_PATH
	Main.data.profile_avatar = ""
	Main.data.save()
	refresh_avatar()
	avatar_image.pivot_offset = avatar_image.size / 2.0
	avatar_image.scale = Vector2.ONE * 0.85
	create_tween().tween_property(avatar_image, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## A default character instead of a photo.
func use_avatar(n: int) -> void:
	DirAccess.remove_absolute(PICTURE_PATH)
	Main.data.profile_picture_path = ""
	Main.data.profile_avatar = "default:%d" % n
	Main.data.save()
	picture = load(avatar_path(n))
	refresh_avatar()
	avatar_image.pivot_offset = avatar_image.size / 2.0
	avatar_image.scale = Vector2.ONE * 0.85
	create_tween().tween_property(avatar_image, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func clear_picture() -> void:
	if picture == null: return
	picture = null
	DirAccess.remove_absolute(PICTURE_PATH)
	Main.data.profile_picture_path = ""
	Main.data.profile_avatar = ""
	Main.data.save()
	refresh_avatar()

# ------------------------------------------------------------------ 4. done
func build_done() -> Control:
	var parts = column(12)
	var box: VBoxContainer = parts[1]
	var check = masked(load("res://icon.jpg"), 88, 0.225)
	box.add_child(centered(check))
	box.add_child(gap(8))
	done_title = title("You're all set")
	box.add_child(done_title)
	box.add_child(text_label("Want your library on other devices too? Make an account any time from Sync.", 17, SUBTLE))
	done_note = text_label("", 15, SUBTLE)
	box.add_child(done_note)
	box.add_child(gap(22))
	box.add_child(primary_button("Get Started", finish))
	return parts[0]

func refresh_done() -> void:
	done_title.text = "You're all set, %s." % Main.data.first_name if !Main.data.first_name.is_empty() else "You're all set."
	var download = Main.get_node_or_null("SoundtrackDownload") as SoundtrackDownload
	if download != null && download.running:
		done_note.text = "The soundtrack keeps downloading in the background."
	elif download != null && download.has_result && !download.result_ok:
		done_note.text = "The soundtrack couldn't be downloaded right now. It'll try again next time."
	else:
		done_note.text = ""
	done_note.visible = !done_note.text.is_empty()

func finish() -> void:
	if busy: return
	busy = true
	Main.data.has_welcomed = true
	Main.data.save()
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("main")

# ==============================================================================
# DOWNLOAD PILL — top right, once the soundtrack is on its way
# ==============================================================================
func build_download_pill() -> void:
	download_pill = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.92)
	style.set_corner_radius_all(int(40 * s))
	style.content_margin_left = 14 * s
	style.content_margin_right = 14 * s
	style.content_margin_top = 8 * s
	style.content_margin_bottom = 8 * s
	style.shadow_color = Color(0, 0, 0, 0.06)
	style.shadow_size = int(8 * s)
	download_pill.add_theme_stylebox_override("panel", style)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10 * s))
	download_pill.add_child(row)
	download_label = Label.new()
	download_label.add_theme_font_size_override("font_size", int(13 * s))
	download_label.add_theme_color_override("font_color", SUBTLE)
	row.add_child(download_label)
	download_bar = ProgressBar.new()
	download_bar.show_percentage = false
	download_bar.custom_minimum_size = Vector2(70, 6) * s
	download_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color("e5e5ea")
	bg.set_corner_radius_all(int(4 * s))
	var fill = StyleBoxFlat.new()
	fill.bg_color = BLUE
	fill.set_corner_radius_all(int(4 * s))
	download_bar.add_theme_stylebox_override("background", bg)
	download_bar.add_theme_stylebox_override("fill", fill)
	download_bar.max_value = 1.0
	download_bar.step = 0.0
	row.add_child(download_bar)
	download_pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	download_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	download_pill.position.y = 20 * s
	download_pill.visible = false
	add_child(download_pill)

func start_download() -> void:
	if !SoundtrackDownload.is_needed(): return
	var download = SoundtrackDownload.get_instance()
	if !download.progressed.is_connected(on_download_progress):
		download.progressed.connect(on_download_progress)
		download.finished.connect(on_download_finished)
	download_label.text = "Soundtrack…"
	download_bar.value = 0
	download_pill.visible = true
	download.start()

func on_download_progress(done: int, total: int) -> void:
	if !is_instance_valid(download_label): return
	if total > 0:
		download_bar.value = float(done) / total
		download_label.text = "Soundtrack  %d%%" % int(100.0 * done / total)
	else:
		download_label.text = "Soundtrack  %.1f MB" % (done / 1048576.0)
	place_pill()

func on_download_finished(ok: bool, _message: String) -> void:
	if !is_instance_valid(download_label): return
	download_label.text = "Soundtrack ready" if ok else "Soundtrack: try later"
	download_bar.visible = ok
	download_bar.value = 1.0
	place_pill()
	if page == pages.size() - 1: refresh_done()
	if ok:
		# Music fades in as a welcome.
		var music = AudioStreamPlayer.new()
		add_child(music)
		Soundtrack.play(&"intro", music)
		music.volume_db = -30
		create_tween().tween_property(music, "volume_db", 0.0, 2.5)
	await get_tree().create_timer(2.5).timeout
	if is_instance_valid(download_pill):
		create_tween().tween_property(download_pill, "modulate:a", 0.0, 0.4)

func place_pill() -> void:
	download_pill.reset_size()
	download_pill.position.x = size.x - download_pill.size.x - 24 * s

# ==============================================================================
# PAGES
# ==============================================================================
func next() -> void:
	if page == 0: start_download()
	show_page(page + 1)

## Back (its button, or the system Back): the previous page; nothing on the first.
func go_back() -> void:
	if page > 0 && page < pages.size() - 1: show_page(page - 1)

func show_page(index: int, animate:= true) -> void:
	index = clampi(index, 0, pages.size() - 1)
	var forward = index >= page
	var old = pages[page]
	var new = pages[index]
	page = index
	if index == pages.size() - 1: refresh_done()
	back_button.visible = index > 0 && index < pages.size() - 1
	for i in dots.get_child_count():
		var style: StyleBoxFlat = dots.get_child(i).get_theme_stylebox("panel")
		style.bg_color = INK if i == index else FIELD_LINE
	var shift = 80.0 * s * (1 if forward else -1)
	if !animate || old == new:
		for p in pages: p.visible = p == new
		new.position.x = 0
		new.modulate.a = 1
	else:
		new.visible = true
		new.position.x = shift
		new.modulate.a = 0
		var tween = create_tween().set_parallel()
		tween.tween_property(old, "position:x", -shift, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(old, "modulate:a", 0.0, 0.25)
		tween.tween_property(new, "position:x", 0.0, 0.55).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT).set_delay(0.08)
		tween.tween_property(new, "modulate:a", 1.0, 0.35).set_delay(0.08)
		tween.chain().tween_callback(func (): old.visible = false)
	if index == 0: pop_icon()
	if index == 1: first_name.call_deferred("grab_focus")

func pop_icon() -> void:
	var icon = pages[0].find_child("AppIcon", true, false) as Control
	if icon == null: return
	await get_tree().process_frame
	icon.pivot_offset = icon.size / 2.0
	icon.scale = Vector2.ONE * 0.6
	icon.modulate.a = 0
	var tween = create_tween().set_parallel()
	tween.tween_property(icon, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT).set_delay(0.25)
	tween.tween_property(icon, "modulate:a", 1.0, 0.4).set_delay(0.25)
