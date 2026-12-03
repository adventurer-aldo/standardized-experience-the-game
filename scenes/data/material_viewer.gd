extends Control

## A subject's learning material (decks made on the website; see LearningMaterial): the list of
## decks, then one page at a time with a counter (13/19). Arrows, swipes or the buttons turn pages.
## Works offline from the last download; "Update" gets the latest. Built in code for PC and phone:
##   var viewer = load("res://scenes/data/material_viewer.gd").new()
##   viewer.subject_id = id
##   get_tree().current_scene.add_child(viewer)

var subject_id: int
var subject: Subject
var deck: Dictionary = {}
var at:= 0
var furthest:= 0
var touch_x:= -1.0

var heading: Label
var subtitle: Label
var update_button: Button
var scroll: ScrollContainer
var content: VBoxContainer
var footer: HBoxContainer
var prev_button: Button
var next_button: Button
var counter: Label
var progress: ProgressBar

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	subject = Main.data.get_subject(subject_id)
	build()
	show_list()
	# Nothing here yet: try to get it straight away.
	if LearningMaterial.decks(subject_id).is_empty(): update()

func build() -> void:
	var bg = ColorRect.new()
	bg.color = Color("f2f2f7") if UI.IOS else Color(0.95, 0.96, 0.99)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var page = UI.page(Vector4(UI.GAP_L, UI.GAP_L * (2.4 if UI.IOS else 1.0), UI.GAP_L, UI.GAP_L))
	add_child(page)
	var root = UI.vbox(UI.GAP)
	page.add_child(root)

	var bar = UI.hbox(UI.GAP_S)
	root.add_child(bar)
	var back = UI.button("Back" if UI.IOS else "← Back", go_back, UI.Kind.SECONDARY)
	if UI.IOS:
		back.theme_type_variation = &"BackPill"
		back.icon = load("res://graphics/mobile/chevron_left.svg")
	bar.add_child(back)
	var titles = UI.vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading = UI.label("", 24, UI.INK)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(heading)
	subtitle = UI.label("", 14, UI.MUTED)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(subtitle)
	bar.add_child(titles)
	update_button = UI.button("Update", update, UI.Kind.SECONDARY)
	update_button.tooltip_text = "Get the latest material from the cloud"
	bar.add_child(update_button)

	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.gui_input.connect(swipe)
	root.add_child(scroll)
	var center = MarginContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	content = UI.vbox(UI.GAP)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(content)
	# Pages read best at a comfortable width on big screens.
	center.resized.connect(func ():
		var side = maxi(0, int((center.size.x - 860 * UI.TYPE_SCALE) / 2.0))
		center.add_theme_constant_override("margin_left", side)
		center.add_theme_constant_override("margin_right", side))

	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size.y = 4
	root.add_child(progress)
	footer = UI.hbox(UI.GAP)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	prev_button = UI.button("‹", func (): turn(-1), UI.Kind.SECONDARY)
	next_button = UI.button("›", func (): turn(1), UI.Kind.PRIMARY)
	for b in [prev_button, next_button]:
		b.custom_minimum_size.x = 64 * UI.TYPE_SCALE
		b.add_theme_font_size_override("font_size", int(22 * UI.TYPE_SCALE))
	counter = UI.label("", 17, UI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	counter.custom_minimum_size.x = 80 * UI.TYPE_SCALE
	footer.add_child(prev_button)
	footer.add_child(counter)
	footer.add_child(next_button)
	root.add_child(footer)

func clear() -> void:
	for c in content.get_children(): c.queue_free()
	scroll.scroll_vertical = 0

# ==============================================================================
# DECKS
# ==============================================================================
func show_list() -> void:
	deck = {}
	clear()
	footer.hide()
	progress.hide()
	update_button.show()
	heading.text = subject.title if subject != null else "Material"
	var decks = LearningMaterial.decks(subject_id)
	subtitle.text = "Learning material · %d deck%s" % [decks.size(), "" if decks.size() == 1 else "s"]
	if decks.is_empty():
		var empty = UI.label("No learning material here yet. It's made on the website (the subject's Material tab) and arrives with Update or Sync.", 16, UI.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(empty)
		return
	for d in decks: content.add_child(deck_card(d))

func deck_card(d: Dictionary) -> Control:
	var panel = UI.card()
	var row = UI.hbox(UI.GAP)
	panel.add_child(row)
	var info = UI.vbox(UI.GAP_S / 2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var t = UI.label(str(d.get("title", "")), 19, UI.INK)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(t)
	var pages: Array = d.get("pages", [])
	var seen = LearningMaterial.seen_of(subject_id, int(d.id))
	var state = ""
	if bool(seen.get("finished", false)): state = " · ✓ read"
	elif !seen.is_empty(): state = " · read to page %d" % (int(seen.last_page) + 1)
	info.add_child(UI.label("%d page%s%s" % [pages.size(), "" if pages.size() == 1 else "s", state], 14, UI.SUCCESS if state.contains("✓") else UI.MUTED))
	var tags: Array = d.get("tags", [])
	if !tags.is_empty():
		var flow = HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		for tag in tags: flow.add_child(chip(str(tag), UI.SECONDARY))
		info.add_child(flow)
	var open = UI.button("Read", func (): open_deck(d), UI.Kind.PRIMARY)
	open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	open.disabled = pages.is_empty()
	row.add_child(open)
	return panel

func chip(text: String, color: Color) -> Label:
	var l = UI.label(text, 12, color)
	var st = StyleBoxFlat.new()
	st.bg_color = Color(color, 0.12)
	st.set_corner_radius_all(40)
	st.content_margin_left = 8 * UI.TYPE_SCALE
	st.content_margin_right = 8 * UI.TYPE_SCALE
	l.add_theme_stylebox_override("normal", st)
	return l

func update() -> void:
	if subject == null: return
	update_button.disabled = true
	update_button.text = "Updating…"
	var res = await LearningMaterial.download(subject)
	if !is_inside_tree(): return
	update_button.disabled = false
	update_button.text = "Update"
	if deck.is_empty(): show_list()
	if !res.ok: Main.toast("Couldn't update the material (%s)" % res.error)

# ==============================================================================
# PAGES
# ==============================================================================
func open_deck(d: Dictionary) -> void:
	deck = d
	var pages: Array = d.get("pages", [])
	var seen = LearningMaterial.seen_of(subject_id, int(d.id))
	at = 0 if seen.is_empty() || bool(seen.get("finished", false)) else clampi(int(seen.last_page), 0, pages.size() - 1)
	furthest = at
	heading.text = str(d.get("title", ""))
	subtitle.text = subject.title if subject != null else ""
	update_button.hide()
	footer.show()
	progress.show()
	show_page()

func close_deck() -> void:
	LearningMaterial.mark_seen(subject, deck, furthest)
	show_list()

func turn(by: int) -> void:
	if deck.is_empty(): return
	var total = deck.get("pages", []).size()
	var to = clampi(at + by, 0, total - 1)
	if to == at: return
	at = to
	if at > furthest:
		furthest = at
		# The last page counts as finishing the deck: told right away.
		if furthest == total - 1: LearningMaterial.mark_seen(subject, deck, furthest)
	show_page()

func show_page() -> void:
	clear()
	var pages: Array = deck.get("pages", [])
	var total = pages.size()
	counter.text = "%d/%d" % [at + 1, total]
	prev_button.disabled = at == 0
	next_button.disabled = at >= total - 1
	progress.max_value = total
	progress.value = at + 1
	var blocks: Array = pages[at].get("blocks", []) if total > 0 else []
	if blocks.is_empty(): content.add_child(UI.label("An empty page.", 16, UI.MUTED))
	for b in blocks:
		var node = block_node(b, blocks.size() == 1)
		if node != null: content.add_child(node)

func para(text: String, size: int, color:= UI.INK) -> Label:
	var l = UI.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func block_node(b: Dictionary, alone: bool) -> Control:
	var text = str(b.get("text", ""))
	match str(b.get("type", "")):
		"heading":
			return para(text, [32, 25, 20][clampi(int(b.get("level", 1)), 1, 3) - 1])
		"paragraph":
			return para(text, 18)
		"list":
			var box = UI.vbox(UI.GAP_S / 2)
			var n = 0
			for item in b.get("items", []):
				if str(item).strip_edges().is_empty(): continue
				n += 1
				box.add_child(para(("%d.  " % n if b.get("ordered", false) else "•  ") + str(item), 18))
			return box
		"image":
			return image_node(b, alone && bool(b.get("full", false)))
		"callout":
			var tone = {"info": UI.PRIMARY, "tip": UI.SUCCESS, "warning": Color("c98a00")}.get(str(b.get("tone", "info")), UI.PRIMARY)
			var panel = PanelContainer.new()
			var st = StyleBoxFlat.new()
			st.bg_color = Color(tone, 0.1)
			st.border_color = Color(tone, 0.45)
			st.set_border_width_all(1)
			st.set_corner_radius_all(int(UI.RADIUS))
			st.set_content_margin_all(14 * UI.TYPE_SCALE)
			panel.add_theme_stylebox_override("panel", st)
			panel.add_child(para(text, 17))
			return panel
		"quote":
			var row = UI.hbox(UI.GAP)
			var line = ColorRect.new()
			line.color = Color("7b5cff")
			line.custom_minimum_size.x = 3 * UI.TYPE_SCALE
			row.add_child(line)
			var box = UI.vbox(4)
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(para(text, 18, Color(UI.INK, 0.8)))
			if str(b.get("cite", "")) != "": box.add_child(para("— " + str(b.cite), 14, UI.MUTED))
			row.add_child(box)
			return row
		"divider":
			return HSeparator.new()
	return null

func image_node(b: Dictionary, full: bool) -> Control:
	var box = UI.vbox(UI.GAP_S / 2)
	var tex = LearningMaterial.image(subject_id, int(b.get("file_id", 0)))
	if tex == null:
		box.add_child(UI.label("(An image that isn't downloaded yet: Update.)", 14, UI.MUTED))
		return box
	var rect = TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var aspect = float(tex.get_height()) / maxf(1.0, tex.get_width())
	# As tall as its width allows, but never taller than the screen has room for.
	rect.resized.connect(func ():
		var room = scroll.size.y * (0.95 if full else 0.7)
		var want = minf(rect.size.x * aspect, room)
		if absf(rect.custom_minimum_size.y - want) > 1.0: rect.custom_minimum_size.y = want)
	rect.custom_minimum_size.y = 200
	box.add_child(rect)
	if str(b.get("caption", "")) != "":
		var cap = para(str(b.caption), 14, UI.MUTED)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(cap)
	return box

# ==============================================================================
# INPUT
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if deck.is_empty(): return
	if event.is_action_pressed("ui_right") || event.is_action_pressed("ui_page_down"):
		turn(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left") || event.is_action_pressed("ui_page_up"):
		turn(-1)
		get_viewport().set_input_as_handled()

func swipe(event: InputEvent) -> void:
	if deck.is_empty() || !(event is InputEventScreenTouch): return
	if event.pressed: touch_x = event.position.x
	elif touch_x >= 0:
		var dx = event.position.x - touch_x
		touch_x = -1
		if absf(dx) > 60 * UI.TYPE_SCALE: turn(1 if dx < 0 else -1)

## Back (its button, or the system Back): from a deck to the list, from the list away.
func go_back() -> void:
	if !deck.is_empty(): close_deck()
	else: queue_free()
