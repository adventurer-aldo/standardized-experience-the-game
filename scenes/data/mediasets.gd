extends Control
class_name MediasetsBrowser

## Every mediaset, as cards with a thumbnail. Each file gets a card at once; their details and
## thumbnails (the small MediasetInfo files, never the full media) load a few per frame.
## It opens over the current screen (like the question editor), not as a scene of its own.
##   Library: MediasetsBrowser.open_library(parent) — click a card to see it, who uses it, delete.
##   Picker: MediasetsBrowser.open_picker(parent, kinds) — click a card to choose it (`picked(id)`).

signal picked(mediaset_id: int)

const CARD_SIZE = Vector2(190, 236)
const LOAD_BUDGET_USEC = 6000
const SORTS = ["Newest upload", "Oldest upload", "Subject", "Question"]
const KIND_ICONS = {"sound": "♪ Sound", "video": "▶ Video", "empty": "Empty"}

var picker_mode:= false
## Picker: only these kinds are offered (empty = all).
var kinds: Array = []
var grid: HFlowContainer
var sort_picker: OptionButton
var search: LineEdit
var count_label: Label
var cards: Dictionary = {}   # id -> card
var infos: Dictionary = {}   # id -> MediasetInfo
var to_load: Array[int] = []
var subject_titles: Dictionary = {}

static func open_picker(parent: Node, only_kinds: Array = []) -> MediasetsBrowser:
	var browser = MediasetsBrowser.new()
	browser.picker_mode = true
	browser.kinds = only_kinds
	_add_overlay(parent, browser)
	return browser

static func open_library(parent: Node) -> MediasetsBrowser:
	var browser = MediasetsBrowser.new()
	_add_overlay(parent, browser)
	return browser

static func _add_overlay(parent: Node, browser: MediasetsBrowser) -> void:
	var layer = CanvasLayer.new()
	layer.layer = 51 + Modal.overlay_depth(parent)
	parent.add_child(layer)
	layer.add_child(browser)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build()
	search.grab_focus()
	for media_id in Mediaset.list_ids():
		var card = make_card(media_id)
		cards[media_id] = card
		grid.add_child(card)
		to_load.push_back(media_id)
	update_count()

func _process(_delta: float) -> void:
	if to_load.is_empty(): return
	var start = Time.get_ticks_usec()
	while !to_load.is_empty() && Time.get_ticks_usec() - start < LOAD_BUDGET_USEC:
		var media_id: int = to_load.pop_front()
		var info = Mediaset.load_info(media_id)
		if info == null:
			cards[media_id].queue_free()
			cards.erase(media_id)
			continue
		if !kinds.is_empty() && !(info.kind in kinds):
			cards[media_id].queue_free()
			cards.erase(media_id)
			continue
		infos[media_id] = info
		fill_card(cards[media_id], info)
	if to_load.is_empty():
		apply_sort()
		apply_search()
	update_count()

# ==============================================================================
# LAYOUT
# ==============================================================================
## Phones: the iOS look (a Photos-like grid on the grouped background) instead of the dark PC one.
func phone_look() -> bool:
	return UI.IOS && !Main.is_desktop_next()

func build() -> void:
	if phone_look():
		build_phone()
		return
	var bg = ColorRect.new()
	bg.color = Color(0.08, 0.1, 0.16, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin = UI.page(Vector4(24, 18, 24, 24))
	add_child(margin)
	var column = UI.vbox()
	margin.add_child(column)

	var bar = UI.hbox()
	column.add_child(bar)
	bar.add_child(UI.button("✕ Close", close, UI.Kind.SECONDARY))
	bar.add_child(UI.label("Pick Media" if picker_mode else "Media Library", 26, Color.WHITE))
	search = UI.line_edit("Search by subject, question or #id")
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func (_t): apply_search())
	bar.add_child(search)
	sort_picker = OptionButton.new()
	sort_picker.custom_minimum_size.y = 36
	for sort in SORTS: sort_picker.add_item("Sort: " + sort)
	sort_picker.item_selected.connect(func (_i): apply_sort())
	bar.add_child(sort_picker)
	count_label = UI.label("", 14, Color(1, 1, 1, 0.7))
	bar.add_child(count_label)

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	grid = HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)

## Large title and Done, a search field, the sort as a menu, then a three-column grid.
func build_phone() -> void:
	# Its CanvasLayer cuts it off from the screen's theme, so it carries the phone theme itself
	# (dark mode swaps it as it does for screens: see Appearance).
	theme = load(Main.MOBILE_THEME)
	var bg = ColorRect.new()
	bg.color = Main.MOBILE_BACKGROUND
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin = UI.page(Vector4(32, 84, 32, 0))
	add_child(margin)
	var column = UI.vbox(UI.GAP_S)
	margin.add_child(column)

	var bar = UI.hbox()
	column.add_child(bar)
	bar.add_child(UI.spacer())
	var done = UI.button("Done", close, UI.Kind.LINK)
	bar.add_child(done)
	var title = Label.new()
	title.theme_type_variation = &"LargeTitle"
	title.text = "Pick Media" if picker_mode else "Media"
	column.add_child(title)
	count_label = Label.new()
	count_label.theme_type_variation = &"Subhead"
	column.add_child(count_label)

	var search_box = Panel.new()
	search_box.theme_type_variation = &"SearchBox"
	search_box.custom_minimum_size.y = 72
	column.add_child(search_box)
	var search_row = UI.hbox(12)
	search_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	search_row.offset_left = 22
	search_row.offset_right = -14
	search_box.add_child(search_row)
	var search_icon = TextureRect.new()
	search_icon.texture = load("res://graphics/mobile/search.svg") if ResourceLoader.exists("res://graphics/mobile/search.svg") else null
	search_icon.custom_minimum_size = Vector2(30, 30)
	search_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	search_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	search_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search_row.add_child(search_icon)
	search = LineEdit.new()
	search.theme_type_variation = &"SearchField"
	search.placeholder_text = "Subject, question or #id"
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func (_t): apply_search())
	search_row.add_child(search)

	var sort_row = UI.hbox(UI.GAP_S)
	column.add_child(sort_row)
	var sort_title = Label.new()
	sort_title.theme_type_variation = &"SectionHeader"
	sort_title.text = "SORTED BY"
	sort_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sort_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sort_row.add_child(sort_title)
	sort_picker = OptionButton.new()
	for sort in SORTS: sort_picker.add_item(sort)
	sort_picker.item_selected.connect(func (_i): apply_sort())
	sort_row.add_child(sort_picker)

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var holder = UI.vbox(0)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(holder)
	grid = HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", PHONE_GAP)
	grid.add_theme_constant_override("v_separation", PHONE_GAP + 6)
	holder.add_child(grid)
	var bottom = Control.new()
	bottom.custom_minimum_size.y = 60
	holder.add_child(bottom)

const PHONE_COLUMNS = 3
const PHONE_GAP = 12

## Phones: a rounded square thumbnail with two small lines under it, three to a row.
func make_phone_card(media_id: int) -> Button:
	var width = floorf((get_viewport_rect().size.x - 80.0 - PHONE_GAP * (PHONE_COLUMNS - 1)) / PHONE_COLUMNS)
	var card = Button.new()
	card.flat = true
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = Vector2(width, width + 58)
	var clear = StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		card.add_theme_stylebox_override(state, clear)
	card.set_meta("id", media_id)
	card.pressed.connect(on_card_pressed.bind(media_id))
	card.add_child(load(UI.PRESS_FEEDBACK).new())
	var frame = PanelContainer.new()
	frame.position = Vector2.ZERO
	frame.size = Vector2(width, width)
	frame.custom_minimum_size = Vector2(width, width)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var tile = StyleBoxFlat.new()
	# Opaque: clipping masks the picture by this shape's alpha.
	tile.bg_color = Color("e5e5ea")
	tile.set_corner_radius_all(18)
	tile.corner_detail = 8
	frame.add_theme_stylebox_override("panel", tile)
	card.add_child(frame)
	var picture = TextureRect.new()
	picture.name = "Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(picture)
	var icon = Label.new()
	icon.name = "Icon"
	icon.text = "…"
	icon.theme_type_variation = &"Headline"
	icon.add_theme_color_override("font_color", Color(0.24, 0.24, 0.26, 0.55))
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(icon)
	var details = Label.new()
	details.name = "Details"
	details.theme_type_variation = &"Footnote"
	details.add_theme_font_size_override("font_size", 21)
	details.text = "#%d" % media_id
	details.position = Vector2(4, width + 4)
	details.size = Vector2(width - 8, 52)
	details.clip_text = true
	details.max_lines_visible = 2
	details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(details)
	return card

func make_card(media_id: int) -> Button:
	if phone_look(): return make_phone_card(media_id)
	var card = Button.new()
	card.custom_minimum_size = CARD_SIZE
	var normal = UI.card_style(Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.12))
	var hover = UI.card_style(Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.3))
	var focus = UI.card_style(Color(0, 0, 0, 0), UI.PRIMARY.lightened(0.3))
	focus.draw_center = false
	focus.set_border_width_all(2)
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)
	card.add_theme_stylebox_override("focus", focus)
	card.set_meta("id", media_id)
	card.pressed.connect(on_card_pressed.bind(media_id))
	var box = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 8
	box.offset_top = 8
	box.offset_right = -8
	box.offset_bottom = -8
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var picture = TextureRect.new()
	picture.name = "Picture"
	picture.custom_minimum_size = Vector2(0, 140)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(picture)
	var icon = Label.new()
	icon.name = "Icon"
	icon.text = "…"
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	var details = Label.new()
	details.name = "Details"
	details.text = "#%d" % media_id
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.max_lines_visible = 3
	details.add_theme_font_size_override("font_size", 13)
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(details)
	return card

func fill_card(card: Button, info: MediasetInfo) -> void:
	var picture: TextureRect = card.find_child("Picture", true, false)
	var icon: Label = card.find_child("Icon", true, false)
	var details: Label = card.find_child("Details", true, false)
	picture.texture = info.thumbnail
	icon.text = KIND_ICONS.get(info.kind, "") if info.thumbnail == null else ""
	icon.visible = !icon.text.is_empty()
	var lines = ["#%d · %s" % [info.id, format_date(info.created_at)]]
	var subject_title = get_subject_title(info.subject_id)
	if !subject_title.is_empty(): lines.push_back(subject_title)
	if !info.caption.is_empty(): lines.push_back(info.caption)
	card.tooltip_text = "\n".join(lines)
	if phone_look():
		# Two short lines: the subject (or the caption), then the id and date.
		var first = subject_title if !subject_title.is_empty() else info.caption
		details.text = (first + "\n" if !first.is_empty() else "") + lines[0]
		return
	details.text = "\n".join(lines)

# ==============================================================================
# SORT AND SEARCH
# ==============================================================================
func apply_sort() -> void:
	var ids: Array = cards.keys()
	match sort_picker.selected:
		0: ids.sort_custom(func (a, b): return created(a) > created(b) if created(a) != created(b) else a > b)
		1: ids.sort_custom(func (a, b): return created(a) < created(b) if created(a) != created(b) else a < b)
		2: ids.sort_custom(func (a, b): return sort_text(a, "subject") < sort_text(b, "subject"))
		3: ids.sort_custom(func (a, b): return sort_text(a, "question") < sort_text(b, "question"))
	for i in ids.size():
		grid.move_child(cards[ids[i]], i)

func created(media_id: int) -> float:
	return infos[media_id].created_at if infos.has(media_id) else 0.0

## Unknown values sort last ("~").
func sort_text(media_id: int, by: String) -> String:
	if !infos.has(media_id): return "~"
	var info: MediasetInfo = infos[media_id]
	if by == "subject":
		var subject_title = get_subject_title(info.subject_id)
		return (subject_title.to_lower() if !subject_title.is_empty() else "~") + "|" + str(info.subject_id).lpad(10, "0")
	return (info.caption.to_lower() if !info.caption.is_empty() else "~") + "|" + str(info.question_id).lpad(10, "0")

func apply_search() -> void:
	var query = search.text.strip_edges()
	for media_id in cards:
		var card: Button = cards[media_id]
		if query.is_empty():
			card.show()
			continue
		var info: MediasetInfo = infos.get(media_id)
		var haystack = "#%d %d" % [media_id, media_id]
		if info != null:
			haystack += " %s %s q%d" % [get_subject_title(info.subject_id), info.caption, info.question_id]
		card.visible = haystack.containsn(query)
	update_count()

func update_count() -> void:
	var shown = cards.values().filter(func (c): return c.visible).size()
	count_label.text = "%d / %d" % [shown, cards.size()] + (" (loading…)" if !to_load.is_empty() else "")

# ==============================================================================
# OPENING
# ==============================================================================
func on_card_pressed(media_id: int) -> void:
	if picker_mode:
		picked.emit(media_id)
		close()
		return
	var media = Question.load_mediaset(media_id)
	if media == null: return
	var modal = Modal.open(self, "Media #%d" % media_id)
	MediaView.fill(modal.body, media, get_viewport_rect().size * 0.6)
	modal.body.add_child(UI.label("Used by", 18, UI.INK))
	var users_box = UI.vbox(UI.GAP_S)
	modal.body.add_child(users_box)
	fill_users(users_box, media)
	modal.footer.add_theme_constant_override("separation", UI.GAP_S)
	modal.footer.add_child(UI.button("Check usage", func ():
		var dropped = media.verify_users()
		fill_users(users_box, media)
		users_box.add_child(UI.label("Checked: %d stale reference(s) removed." % dropped, 14, UI.MUTED)), UI.Kind.SECONDARY))
	modal.footer.add_child(UI.button("Delete", func ():
		var count = media.users.size()
		var confirm = Modal.open(modal, "Delete media #%d?" % media_id)
		var warning = UI.label("It's deleted for good.%s" % [
			(" %d question(s) use it and will lose it." % count) if count > 0 else ""], 16, UI.INK)
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		confirm.body.add_child(warning)
		confirm.footer.add_child(UI.button("Cancel", confirm.close, UI.Kind.SECONDARY))
		confirm.footer.add_child(UI.button("Delete", func ():
			media.erase()
			cards[media_id].queue_free()
			cards.erase(media_id)
			infos.erase(media_id)
			update_count()
			confirm.close()
			modal.close(), UI.Kind.DANGER)), UI.Kind.DANGER))

## One line per question using the media: subject, question text, and as what.
func fill_users(box: VBoxContainer, media: Mediaset) -> void:
	for child in box.get_children(): child.queue_free()
	if media.users.is_empty():
		box.add_child(UI.label("No question is known to use it. (Media saved before this list existed shows up after its question is saved again.)", 14, UI.MUTED))
		box.get_child(-1).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	for user in media.users:
		var subject_title = get_subject_title(user.subject_id)
		var path = "user://subjects/%s/%s.tres" % [str(user.subject_id).lpad(10, "0"), str(user.question_id).lpad(10, "0")]
		var question = ResourceLoader.load(path) as Question if FileAccess.file_exists(path) else null
		var text = question.display_text(0) if question != null && question.question.size() > 0 else "(question #%d not found)" % user.question_id
		var line = UI.label("%s — %s  (%s)" % [subject_title if !subject_title.is_empty() else "?", text, user.role], 15, UI.INK)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(line)

func close() -> void:
	var layer = get_parent()
	if layer is CanvasLayer: layer.queue_free()
	else: queue_free()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") && is_topmost():
		get_viewport().set_input_as_handled()
		close()

func is_topmost() -> bool:
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if layer != get_parent() && layer.layer > get_parent().layer && layer.get_child_count() > 0:
			return false
	return true

# ==============================================================================
# HELPERS
# ==============================================================================
func get_subject_title(subject_id: int) -> String:
	if subject_id <= 0: return ""
	if !subject_titles.has(subject_id):
		var path = "user://subjects/" + str(subject_id).lpad(10, '0') + ".tres"
		var subject = Main.data.get_subject(subject_id) if FileAccess.file_exists(path) else null
		subject_titles[subject_id] = subject.title if subject != null else ""
	return subject_titles[subject_id]

static func format_date(unix: float) -> String:
	if unix <= 0: return "older"
	var d = Time.get_datetime_dict_from_unix_time(int(unix + Main.data.get_timezone_offset_seconds()))
	return "%02d/%02d/%d" % [d.day, d.month, d.year]

func make_button(text: String, callback: Callable) -> Button:
	var button = Button.new()
	button.text = text
	button.pressed.connect(callback)
	return button
