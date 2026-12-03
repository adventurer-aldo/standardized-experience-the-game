extends Control

## Friends and messages, in the look of Apple's Messages: a conversation list with a large
## title, inset grouped sections, presence dots, and a chat with blue/grey bubbles and a pill
## composer. Phones push the chat over the list; the PC shows them side by side.
## Messages are end-to-end encrypted (Messenger, E2E): the server only holds them in transit.

const POLL_SECONDS = 4.0

var s:= 1.0
var dark:= false
var colors: Dictionary
var bold: FontVariation
var phone:= true

var list_view: Control
var list_box: VBoxContainer
var chat_view: Control
var chat_scroll: ScrollContainer
var chat_box: VBoxContainer
var chat_header: HBoxContainer
var composer: LineEdit
var send_button: Button
var add_field: LineEdit
var status_label: Label

var me:= 0
var friends: Array = []
var incoming: Array = []
var unread: Dictionary = {}
var open_with: Dictionary = {} # the friend whose chat is open
var busy_sending:= false

## Picks its own dark colors, so the app-wide dark pass must leave it alone.
func _enter_tree() -> void:
	add_to_group(Appearance.KEEP_LIGHT)

func _ready() -> void:
	phone = Main.is_mobile() && !Main.is_desktop_next()
	s = 1.6 if phone else 1.0
	dark = Main.dark
	colors = {
		"bg": Color.BLACK if dark else Color("f2f2f7"),
		"card": Color("1c1c1e") if dark else Color.WHITE,
		"ink": Color.WHITE if dark else Color.BLACK,
		"muted": Color("8e8e93"),
		"line": Color("38383a") if dark else Color("c6c6c8"),
		"blue": Color("0a84ff") if dark else Color("007aff"),
		"bubble": Color("262628") if dark else Color("e9e9eb"),
		"field": Color("1c1c1e") if dark else Color("e3e3e8"),
	}
	bold = FontVariation.new()
	bold.base_font = get_theme_default_font()
	bold.variation_embolden = 0.85
	build()
	Main.wipe_out()
	status("Setting up encryption…")
	if !await Messenger.ensure_device():
		status("Sign in from Sync to use friends and messages.")
		return
	me = Main.data.cloud_user_id
	status("")
	await refresh()
	load_achievements()
	var timer = Timer.new()
	timer.wait_time = POLL_SECONDS
	timer.timeout.connect(poll)
	add_child(timer)
	timer.start()
	poll()

# ==============================================================================
# BUILDING BLOCKS
# ==============================================================================
func label(text: String, size: float, color: Color, is_bold:= false) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(size * s))
	l.add_theme_color_override("font_color", color)
	if is_bold: l.add_theme_font_override("font", bold)
	return l

func flat(color: Color, radius: float, pad:= Vector4.ZERO) -> StyleBoxFlat:
	var st = StyleBoxFlat.new()
	st.bg_color = color
	st.set_corner_radius_all(int(radius * s))
	st.corner_detail = 12
	st.content_margin_left = pad.x * s
	st.content_margin_top = pad.y * s
	st.content_margin_right = pad.z * s
	st.content_margin_bottom = pad.w * s
	return st

func text_button(text: String, color: Color, callback: Callable, size:= 17.0) -> Button:
	var b = Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(size * s))
	for st in ["font_color", "font_hover_color", "font_focus_color"]: b.add_theme_color_override(st, color)
	b.add_theme_color_override("font_pressed_color", Color(color, 0.5))
	var empty = StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(st, empty)
	b.pressed.connect(callback)
	return b

func pill_button(text: String, filled: bool, callback: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(15 * s))
	b.add_theme_font_override("font", bold)
	var bg = colors.blue if filled else colors.field
	var fg = Color.WHITE if filled else colors.blue
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, flat(bg if st != "pressed" else bg.darkened(0.15), 16, Vector4(14, 6, 14, 6)))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(st, fg)
	b.pressed.connect(callback)
	return b

func field(placeholder: String) -> LineEdit:
	var e = LineEdit.new()
	e.placeholder_text = placeholder
	e.add_theme_font_size_override("font_size", int(17 * s))
	e.add_theme_color_override("font_color", colors.ink)
	e.add_theme_color_override("font_placeholder_color", colors.muted)
	e.add_theme_color_override("caret_color", colors.blue)
	for st in ["normal", "focus", "read_only"]: e.add_theme_stylebox_override(st, flat(colors.field, 18, Vector4(14, 8, 14, 8)))
	return e

## A circular avatar (character, initials) with an optional presence dot.
func avatar(person: Dictionary, size: float, presence:= "") -> Control:
	var holder = Control.new()
	holder.custom_minimum_size = Vector2.ONE * size * s
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var circle = Panel.new()
	circle.set_anchors_preset(Control.PRESET_FULL_RECT)
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	circle.add_theme_stylebox_override("panel", flat(Color("8e8e93"), size))
	circle.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	holder.add_child(circle)
	var av = str(person.get("avatar", ""))
	if av.begins_with("default:"):
		var pic = TextureRect.new()
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.texture = load(Profile.avatar_path(int(av.trim_prefix("default:"))))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		circle.add_child(pic)
	else:
		var initials = label(str(person.get("display_name", "?")).left(1).to_upper(), size * 0.42, Color.WHITE, true)
		initials.set_anchors_preset(Control.PRESET_FULL_RECT)
		initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		circle.add_child(initials)
	if !presence.is_empty() && presence != "offline":
		var dot = Panel.new()
		var tint = {"online": Color("34c759"), "idle": Color("ffcc00"), "dnd": Color("ff3b30")}.get(presence, Color("8e8e93"))
		var st = flat(tint, 20)
		st.border_color = colors.card
		st.set_border_width_all(int(3 * s))
		dot.add_theme_stylebox_override("panel", st)
		var d = size * 0.32 * s
		dot.size = Vector2(d, d)
		dot.position = Vector2(size * s - d + 1, size * s - d + 1)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(dot)
	return holder

func presence_text(person: Dictionary) -> String:
	var p: Dictionary = person.get("presence", {})
	var st = str(p.get("status", "offline"))
	if st == "offline": return "Offline"
	if str(p.get("activity", "")) != "": return str(p.activity)
	return {"online": "Online", "idle": "Idle", "dnd": "Do Not Disturb"}.get(st, st)

func status(text: String) -> void:
	if status_label: status_label.text = text
	if status_label: status_label.visible = !text.is_empty()

# ==============================================================================
# LAYOUT
# ==============================================================================
func build() -> void:
	var bg = ColorRect.new()
	bg.color = colors.bg
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var split = HBoxContainer.new()
	split.set_anchors_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 0)
	add_child(split)

	list_view = build_list()
	split.add_child(list_view)
	chat_view = build_chat()
	if phone:
		list_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# The chat slides over the list on phones.
		chat_view.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(chat_view)
		chat_view.hide()
	else:
		list_view.custom_minimum_size.x = 400
		var line = ColorRect.new()
		line.color = colors.line
		line.custom_minimum_size.x = 1
		split.add_child(line)
		chat_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.add_child(chat_view)

func build_list() -> Control:
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, int(16 * s))
	margin.add_theme_constant_override("margin_top", int((40 if phone else 18) * s))
	margin.add_theme_constant_override("margin_bottom", int(24 * s))
	scroll.add_child(margin)
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", int(8 * s))
	margin.add_child(column)

	var nav = HBoxContainer.new()
	nav.add_child(text_button("‹ Home", colors.blue, go_home))
	column.add_child(nav)
	column.add_child(label("Messages", 34, colors.ink, true))
	column.add_child(label("End-to-end encrypted · only you and your friends can read them", 13, colors.muted))

	var add_row = HBoxContainer.new()
	add_row.add_theme_constant_override("separation", int(8 * s))
	add_field = field("Add a friend by @username")
	add_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_field.text_submitted.connect(func (_t): add_friend())
	add_row.add_child(add_field)
	add_row.add_child(pill_button("Add", true, add_friend))
	column.add_child(add_row)
	status_label = label("", 14, colors.muted)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)

	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", int(6 * s))
	column.add_child(list_box)
	return scroll

func section_header(text: String) -> Label:
	var l = label(text.to_upper(), 13, colors.muted)
	return l

## An inset grouped card (iOS Settings style): rows separated by hairlines.
func grouped(rows: Array) -> PanelContainer:
	var card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", flat(colors.card, 12))
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	card.add_child(box)
	for i in rows.size():
		if i > 0:
			var sep = MarginContainer.new()
			sep.add_theme_constant_override("margin_left", int(78 * s))
			var line = ColorRect.new()
			line.color = colors.line
			line.custom_minimum_size.y = maxf(1.0, s * 0.7)
			sep.add_child(line)
			box.add_child(sep)
		box.add_child(rows[i])
	return card

func person_row(person: Dictionary, subtitle: String, right: Array, on_tap:= Callable()) -> Control:
	var row = Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size.y = 70 * s
	row.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	row.add_theme_stylebox_override("hover", flat(Color(colors.ink, 0.04), 12))
	row.add_theme_stylebox_override("pressed", flat(Color(colors.ink, 0.1), 12))
	row.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if on_tap.is_valid(): row.pressed.connect(on_tap)
	var inner = HBoxContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("separation", int(12 * s))
	inner.offset_left = 12 * s
	inner.offset_right = -12 * s
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(inner)
	var av = avatar(person, 50, str(person.get("presence", {}).get("status", "")))
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inner.add_child(av)
	var texts = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(texts)
	var name_label = label(str(person.display_name), 17, colors.ink, true)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(name_label)
	var sub = label(subtitle, 15, colors.muted)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.clip_text = true
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(sub)
	for r in right:
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_child(r)
	return row

# ==============================================================================
# LIST
# ==============================================================================
func refresh() -> void:
	var res = await Messenger.friends()
	if !res.ok:
		status("Couldn't load your friends (%s)." % res.error)
		return
	friends = res.friends
	incoming = res.incoming
	fill_list()

var achievements: Dictionary = {}

func load_achievements() -> void:
	var res = await Cloud.request("/api/learning/achievements")
	if res.ok && res.json is Dictionary:
		achievements = res.json
		fill_list()

func fill_list() -> void:
	for c in list_box.get_children(): c.queue_free()
	if !achievements.is_empty():
		var got = achievements.achievements.filter(func (a): return a.unlocked_at != null).size()
		var row = person_row({"display_name": "Achievements", "avatar": ""}, "%d points · %d of %d unlocked" % [int(achievements.points), got, achievements.achievements.size()],
			[label("›", 22, colors.muted)], show_achievements)
		list_box.add_child(grouped([row]))
	if !incoming.is_empty():
		list_box.add_child(section_header("Friend requests"))
		var rows = []
		for p in incoming:
			var person = p
			rows.push_back(person_row(person, "@" + str(person.username), [
				pill_button("Decline", false, func (): answer(person, false)),
				pill_button("Accept", true, func (): answer(person, true))]))
		list_box.add_child(grouped(rows))
	list_box.add_child(section_header("Conversations"))
	if friends.is_empty():
		var empty = label("No friends yet. Add one by their username above.", 15, colors.muted)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list_box.add_child(empty)
		return
	var ordered = friends.duplicate()
	ordered.sort_custom(func (a, b):
		var la = Messenger.last_message(int(a.id))
		var lb = Messenger.last_message(int(b.id))
		var ta = float(la.sent_at) if la else 0.0
		var tb = float(lb.sent_at) if lb else 0.0
		return ta > tb if ta != tb else str(a.display_name) < str(b.display_name))
	var rows = []
	for p in ordered:
		var person = p
		var last = Messenger.last_message(int(person.id))
		var preview = presence_text(person)
		if last:
			preview = ("You: " if int(last.from) == me else "") + ("Couldn't be opened" if last.has("failed") else str(last.text))
		var right = []
		if last: right.push_back(label(short_time(float(last.sent_at)), 14, colors.muted))
		var count = int(unread.get(int(person.id), 0))
		if count > 0:
			var badge = label(str(count), 13, Color.WHITE, true)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.custom_minimum_size = Vector2(24, 24) * s
			badge.add_theme_stylebox_override("normal", flat(colors.blue, 12, Vector4(6, 0, 6, 0)))
			right.push_back(badge)
		rows.push_back(person_row(person, preview, right, func (): open_chat(person)))
	list_box.add_child(grouped(rows))

func short_time(t: float) -> String:
	var d = Time.get_datetime_dict_from_unix_time(int(t + Main.data.get_timezone_offset_seconds()))
	var today = Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system() + Main.data.get_timezone_offset_seconds()))
	if d.year == today.year && d.month == today.month && d.day == today.day: return "%02d:%02d" % [d.hour, d.minute]
	return "%02d/%02d" % [d.day, d.month]

func add_friend() -> void:
	var name = add_field.text.strip_edges()
	if name.is_empty(): return
	var res = await Messenger.request_friend(name)
	if res.ok:
		add_field.text = ""
		status("You're friends now!" if res.json.status == "friends" else "Request sent to @%s." % name.trim_prefix("@"))
		refresh()
	else:
		status("Couldn't add them: %s." % res.error.split(": ")[-1])

func answer(person: Dictionary, yes: bool) -> void:
	var res: Dictionary
	if yes: res = await Messenger.accept(int(person.id))
	else: res = await Messenger.remove(int(person.id))
	status(("You and %s are friends now." % person.display_name) if yes && res.ok else "")
	refresh()

func poll() -> void:
	var counts = await Messenger.receive()
	if counts.is_empty(): return
	for id in counts:
		if !open_with.is_empty() && int(open_with.id) == id: continue
		unread[id] = int(unread.get(id, 0)) + int(counts[id])
	fill_list()
	if !open_with.is_empty() && counts.has(int(open_with.id)): fill_chat()
	Main.heartbeat()

## The learner's achievements, in the chat pane (or pushed over the list on phones).
func show_achievements() -> void:
	open_with = {}
	composer.get_parent().get_parent().hide() # no composer here
	for c in chat_header.get_children(): c.queue_free()
	if phone: chat_header.add_child(text_button("‹ Messages", colors.blue, close_chat))
	chat_header.add_child(label("Achievements", 20, colors.ink, true))
	for c in chat_box.get_children(): c.queue_free()
	var list = achievements.achievements.duplicate()
	list.sort_custom(func (a, b): return (a.unlocked_at != null) && (b.unlocked_at == null))
	for a in list:
		var unlocked = a.unlocked_at != null
		var card = PanelContainer.new()
		card.add_theme_stylebox_override("panel", flat(colors.card if !phone else colors.bg.lerp(colors.card, 0.6), 14, Vector4(14, 12, 14, 12)))
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", int(14 * s))
		card.add_child(row)
		var tile = label(str(a.icon), 30, Color.WHITE)
		tile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.custom_minimum_size = Vector2.ONE * 58 * s
		tile.add_theme_stylebox_override("normal", flat(Color("f2b630") if unlocked else colors.field, 14))
		tile.modulate.a = 1.0 if unlocked else 0.45
		row.add_child(tile)
		var texts = VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.add_theme_constant_override("separation", 0)
		texts.add_child(label(str(a.title), 17, colors.ink if unlocked else colors.muted, true))
		var d = label(str(a.description), 14, colors.muted)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(d)
		var subjects = a.get("subjects", [])
		var extra = "%d%% unlock rate" % roundi(float(a.unlock_rate) * 100)
		if subjects is Array && !subjects.is_empty(): extra += " · " + ", ".join(subjects.map(func (x): return str(x.title)))
		texts.add_child(label(extra, 12, colors.muted))
		row.add_child(texts)
		row.add_child(label("%d pts" % int(a.points), 15, Color("f2b630") if unlocked else colors.muted, true))
		chat_box.add_child(card)
	if phone:
		chat_view.show()
		chat_view.position.x = size.x
		create_tween().tween_property(chat_view, "position:x", 0.0, 0.42).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

# ==============================================================================
# CHAT
# ==============================================================================
func build_chat() -> Control:
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", flat(colors.card if phone else colors.bg, 0))
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)

	var bar = PanelContainer.new()
	bar.add_theme_stylebox_override("panel", flat(Color(colors.card, 0.94), 0, Vector4(10, (34 if phone else 10), 10, 10)))
	column.add_child(bar)
	chat_header = HBoxContainer.new()
	chat_header.add_theme_constant_override("separation", int(10 * s))
	bar.add_child(chat_header)
	var line = ColorRect.new()
	line.color = colors.line
	line.custom_minimum_size.y = maxf(1.0, s * 0.7)
	column.add_child(line)

	chat_scroll = ScrollContainer.new()
	chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(chat_scroll)
	var pad = MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]: pad.add_theme_constant_override("margin_" + side, int(14 * s))
	chat_scroll.add_child(pad)
	chat_box = VBoxContainer.new()
	chat_box.add_theme_constant_override("separation", int(2 * s))
	pad.add_child(chat_box)

	var bottom = PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", flat(Color(colors.card, 0.94), 0, Vector4(12, 8, 12, (22 if phone else 10))))
	column.add_child(bottom)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * s))
	bottom.add_child(row)
	composer = field("Message")
	composer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	composer.add_theme_stylebox_override("normal", outlined_field())
	composer.add_theme_stylebox_override("focus", outlined_field())
	composer.text_submitted.connect(func (_t): send())
	composer.text_changed.connect(func (_t): refresh_send())
	row.add_child(composer)
	send_button = Button.new()
	send_button.text = "↑"
	send_button.focus_mode = Control.FOCUS_NONE
	send_button.custom_minimum_size = Vector2.ONE * 36 * s
	send_button.add_theme_font_size_override("font_size", int(20 * s))
	send_button.add_theme_font_override("font", bold)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]: send_button.add_theme_color_override(st, Color.WHITE)
	send_button.pressed.connect(send)
	row.add_child(send_button)
	refresh_send()
	return panel

func outlined_field() -> StyleBoxFlat:
	var st = flat(colors.card, 18, Vector4(14, 7, 14, 7))
	st.border_color = colors.line
	st.set_border_width_all(int(maxf(1.0, s)))
	return st

func refresh_send() -> void:
	var ready = !composer.text.strip_edges().is_empty() && !busy_sending
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		send_button.add_theme_stylebox_override(st, flat(colors.blue if ready else Color(colors.muted, 0.5), 18))
	send_button.disabled = !ready

func open_chat(person: Dictionary) -> void:
	open_with = person
	composer.get_parent().get_parent().show()
	unread.erase(int(person.id))
	for c in chat_header.get_children(): c.queue_free()
	if phone: chat_header.add_child(text_button("‹ Messages", colors.blue, close_chat))
	chat_header.add_child(avatar(person, 40, str(person.get("presence", {}).get("status", ""))))
	var texts = VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.add_child(label(str(person.display_name), 17, colors.ink, true))
	texts.add_child(label(presence_text(person), 13, colors.muted))
	chat_header.add_child(texts)
	fill_chat()
	fill_list()
	if phone:
		chat_view.show()
		chat_view.position.x = size.x
		create_tween().tween_property(chat_view, "position:x", 0.0, 0.42).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	composer.call_deferred("grab_focus")

func close_chat() -> void:
	open_with = {}
	if !phone: return
	var tween = create_tween()
	tween.tween_property(chat_view, "position:x", size.x, 0.32).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN)
	tween.tween_callback(chat_view.hide)

func fill_chat() -> void:
	for c in chat_box.get_children(): c.queue_free()
	if open_with.is_empty(): return
	var messages = Messenger.history(int(open_with.id))
	if messages.is_empty():
		var hint = label("Say hello. Only %s and you can read what you send here." % open_with.display_name, 14, colors.muted)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chat_box.add_child(hint)
	var last_mine = ""
	for m in messages:
		if int(m.from) == me: last_mine = m.id
	for i in messages.size():
		var m: Dictionary = messages[i]
		var prev = messages[i - 1] if i > 0 else null
		var next = messages[i + 1] if i + 1 < messages.size() else null
		var stamp = prev == null || float(m.sent_at) - float(prev.sent_at) > 15 * 60
		if stamp:
			var t = label(stamp_text(float(m.sent_at)), 12, colors.muted, true)
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			chat_box.add_child(t)
		var first = stamp || int(prev.from) != int(m.from)
		var last = next == null || int(next.from) != int(m.from) || float(next.sent_at) - float(m.sent_at) > 15 * 60
		chat_box.add_child(bubble(m, int(m.from) == me, first, last))
		if m.id == last_mine:
			var d = label("Delivered", 11, colors.muted, true)
			d.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			chat_box.add_child(d)
	await get_tree().process_frame
	await get_tree().process_frame
	chat_scroll.scroll_vertical = int(chat_scroll.get_v_scroll_bar().max_value)

func stamp_text(t: float) -> String:
	var d = Time.get_datetime_dict_from_unix_time(int(t + Main.data.get_timezone_offset_seconds()))
	return "%s %02d/%02d, %02d:%02d" % [["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.weekday], d.day, d.month, d.hour, d.minute]

## One bubble: blue on the right for mine, grey on the left for theirs; the tail corner only
## on the last bubble of a run.
func bubble(m: Dictionary, mine: bool, first: bool, last: bool) -> Control:
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END if mine else BoxContainer.ALIGNMENT_BEGIN
	if first: row.add_theme_constant_override("separation", 0)
	var panel = PanelContainer.new()
	var st = flat(colors.blue if mine else colors.bubble, 18, Vector4(13, 7, 13, 8))
	var tight = int(5 * s)
	if mine:
		if !last: st.corner_radius_bottom_right = tight
		if !first: st.corner_radius_top_right = tight
	else:
		if !last: st.corner_radius_bottom_left = tight
		if !first: st.corner_radius_top_left = tight
	panel.add_theme_stylebox_override("panel", st)
	var failed = m.has("failed")
	var text = "This message couldn't be opened on this device." if failed else str(m.text)
	var l = label(text, 17, Color.WHITE if mine else (colors.muted if failed else colors.ink))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Short messages hug their text; long ones wrap at about 70% of the chat's width.
	var font = l.get_theme_font("font")
	var width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * s)).x + 2
	var limit = maxf(220.0 * s, (chat_scroll.size.x if chat_scroll.size.x > 0 else 600.0 * s) * 0.7)
	l.custom_minimum_size.x = minf(width, limit)
	panel.add_child(l)
	row.add_child(panel)
	if first:
		var spacer = Control.new()
		spacer.custom_minimum_size.y = 6 * s
		var wrap = VBoxContainer.new()
		wrap.add_theme_constant_override("separation", 0)
		wrap.add_child(spacer)
		wrap.add_child(row)
		return wrap
	return row

func send() -> void:
	var text = composer.text.strip_edges()
	if text.is_empty() || busy_sending || open_with.is_empty(): return
	busy_sending = true
	composer.text = ""
	refresh_send()
	var res = await Messenger.send(int(open_with.id), text)
	busy_sending = false
	refresh_send()
	if !res.ok:
		composer.text = text
		status("Couldn't send: %s." % res.error.split(": ")[-1])
		return
	fill_chat()
	fill_list()

# ==============================================================================
# NAVIGATION
# ==============================================================================
## Back (its button, or the system Back): out of a chat first, then Home.
func go_back() -> void:
	if phone && !open_with.is_empty():
		close_chat()
		return
	go_home()

func go_home() -> void:
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("main")
