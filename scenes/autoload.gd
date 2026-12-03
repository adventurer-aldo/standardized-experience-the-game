extends Control

var thread = Thread.new()
var data: Data

signal wipe_finished
signal update_finished
signal signal_sync

## Phone canvas: 720 px wide, portrait (the PC canvas is 1280x720 landscape).
const MOBILE_SIZE = Vector2i(720, 1280)
## Desktop Next (prototype, "-- --desktop-next"): the phone's design language on a landscape
## canvas, with a sidebar shell. Its scenes live in scenes/desktop_next and use the same scripts.
const NEXT_SIZE = Vector2i(1920, 1080)
const NEXT_SHELL = "res://scenes/desktop_next/shell.tscn"
var shell: CanvasLayer

func _ready() -> void:
	# The system Back (Android) goes back a step instead of closing the app (see go_back()).
	get_tree().quit_on_go_back = false
	if is_mobile(): setup_mobile()
	if FileAccess.file_exists("user://data.tres"):
		data = ResourceLoader.load("user://data.tres")
	else:
		data = Data.new()
		data.save()
	Soundtrack.choose(data.soundtrack_path)
	if is_mobile(): refresh_appearance()
	if !DirAccess.dir_exists_absolute("user://journeys"):
		DirAccess.make_dir_absolute("user://journeys")
	if !DirAccess.dir_exists_absolute("user://mediasets"):
		DirAccess.make_dir_absolute("user://mediasets")
	if !DirAccess.dir_exists_absolute("user://subjects"):
		DirAccess.make_dir_absolute("user://subjects")
	if !DirAccess.dir_exists_absolute("user://leveling_queues"):
		DirAccess.make_dir_absolute("user://leveling_queues")
	if !DirAccess.dir_exists_absolute("user://quizzes"):
		DirAccess.make_dir_absolute("user://quizzes")
	SecureStore.secure_existing()
	begin_update()
	start_heartbeat()
	for subject in data.get_subjects():
		subject.maximum_experience = subject.size() * 15
		subject.update_experience()

# ==============================================================================
# SUBJECT EXPERIENCE — question level changes add up here and are saved once per frame,
# so grading a whole quiz saves each subject once instead of once per question.
# ==============================================================================
var _pending_experience: Dictionary = {} # subject id -> Vector2i(xp delta, maximum delta)
var _experience_flush_queued:= false

func queue_experience(subject_id: int, xp_delta: int, max_delta:= 0) -> void:
	_pending_experience[subject_id] = _pending_experience.get(subject_id, Vector2i.ZERO) + Vector2i(xp_delta, max_delta)
	if !_experience_flush_queued:
		_experience_flush_queued = true
		flush_experience.call_deferred()

func flush_experience() -> void:
	_experience_flush_queued = false
	for subject_id in _pending_experience:
		var change: Vector2i = _pending_experience[subject_id]
		var subject = data.get_subject(subject_id)
		if subject != null && change != Vector2i.ZERO:
			subject.apply_experience(change.x, change.y)
	_pending_experience.clear()

# ==============================================================================
# SCENES — every screen has a PC (landscape) and a phone (portrait) layout using the same script.
# ==============================================================================
const SCENES = {
	"intro": ["res://scenes/intro.tscn", "res://scenes/mobile/intro_mobile.tscn"],
	"main": ["res://scenes/main.tscn", "res://scenes/mobile/main_mobile.tscn"],
	"library": ["res://scenes/data/data_subject.tscn", "res://scenes/mobile/subjects_mobile.tscn"],
	"freestyle": ["res://scenes/freestyle.tscn", "res://scenes/mobile/freestyle_mobile.tscn"],
	"quiz": ["res://scenes/quiz/quiz.tscn", "res://scenes/mobile/quiz_mobile.tscn"],
	"journey": ["res://scenes/journey/journey.tscn", "res://scenes/mobile/journey_mobile.tscn"],
	"sync": ["res://scenes/sync/sync_hub.tscn", "res://scenes/mobile/sync_hub_mobile.tscn"],
	# Friends and messages (builds its own layout for PC and phone).
	"social": ["res://scenes/social/social.tscn", "res://scenes/social/social.tscn"],
	# First start only (builds its own layout for PC and phone).
	"welcome": ["res://scenes/welcome/welcome_flow.tscn", "res://scenes/welcome/welcome_flow.tscn"],
	# Pieces screens build with (not screens themselves).
	"open_attempt": ["res://scenes/quiz/open_attempt.tscn", "res://scenes/mobile/quiz/open_attempt_mobile.tscn"],
}
## Desktop Next layouts by the same keys; a key missing here uses the phone layout.
const NEXT_SCENES = {
	"intro": "res://scenes/desktop_next/intro_next.tscn",
	"main": "res://scenes/desktop_next/main_next.tscn",
	"library": "res://scenes/desktop_next/library_next.tscn",
	"freestyle": "res://scenes/desktop_next/freestyle_next.tscn",
	"quiz": "res://scenes/desktop_next/quiz_next.tscn",
	"journey": "res://scenes/desktop_next/journey_next.tscn",
	"sync": "res://scenes/desktop_next/sync_next.tscn",
}

## Phone layouts on mobile devices (or when run with "-- --mobile" to try them on PC).
## (Desktop Next counts too: its scenes grew out of the phone ones and take the same paths.)
func is_mobile() -> bool:
	return OS.has_feature("mobile") || "--mobile" in OS.get_cmdline_user_args() || is_desktop_next()

## The Desktop Next prototype: landscape, sidebar, pointer and keyboard first.
func is_desktop_next() -> bool:
	return "--desktop-next" in OS.get_cmdline_user_args()

func scene_path(key: String) -> String:
	if is_desktop_next() && NEXT_SCENES.has(key) && ResourceLoader.exists(NEXT_SCENES[key]):
		return NEXT_SCENES[key]
	var paths: Array = SCENES[key]
	var path: String = paths[1] if is_mobile() else paths[0]
	return path if ResourceLoader.exists(path) else paths[0]

## Changes to a screen by name (see SCENES).
func go(key: String) -> void:
	if key == "quiz": quiz_keys.clear()
	get_tree().change_scene_to_file(scene_path(key))
	heartbeat.call_deferred()

# ==============================================================================
# LEARNING REPORTS — each finished quiz and where the learner stands in its subject go to the
# cloud (achievements, friends' rankings, fair play). Offline, they wait in a queue.
# ==============================================================================
const LEARNING_QUEUE = "user://learning_queue.json"
## Key-press times (ms) during the current quiz: only their rhythm is reported, never the keys.
var quiz_keys: PackedInt64Array = []

func _input(event: InputEvent) -> void:
	if event is InputEventKey && event.pressed && !event.echo && event.unicode != 0 && current_key() == "quiz":
		quiz_keys.push_back(Time.get_ticks_msec())

## {keystrokes, key_mean_ms, key_sd_ms}: the gaps between presses while typing (pauses of a
## second and a half or more are thinking, not typing, and are left out).
func typing_stats() -> Dictionary:
	var gaps: Array = []
	for i in range(1, quiz_keys.size()):
		var gap = quiz_keys[i] - quiz_keys[i - 1]
		if gap < 1500: gaps.push_back(float(gap))
	var mean = 0.0
	for g in gaps: mean += g
	mean = mean / gaps.size() if !gaps.is_empty() else 0.0
	var variance = 0.0
	for g in gaps: variance += (g - mean) * (g - mean)
	var sd = sqrt(variance / gaps.size()) if !gaps.is_empty() else 0.0
	return {"keystrokes": quiz_keys.size(), "key_mean_ms": snappedf(mean, 0.1), "key_sd_ms": snappedf(sd, 0.1)}

## How the cloud names a subject: shared copies by their owner's ids, own ones by theirs (owner 0 = me).
func learning_ref(subject: Subject) -> Dictionary:
	if subject.is_shared_copy(): return {"owner_id": subject.cloud_owner_id, "subject_id": subject.cloud_subject_id}
	return {"owner_id": 0, "subject_id": subject.id}

## Where the learner stands in a subject: how many questions reached each band.
func subject_progress(subject: Subject) -> Dictionary:
	var out = learning_ref(subject)
	var counts = {4: 0, 7: 0, 9: 0, 11: 0}
	var questions = subject.get_questions().filter(func (q): return q != null)
	for q in questions:
		for band in counts:
			if q.experience_level >= band: counts[band] += 1
	out.merge({"title": subject.title, "questions": questions.size(), "level": subject.level, "experience": subject.experience,
		"at_4": counts[4], "at_7": counts[7], "at_9": counts[9], "at_11": counts[11]})
	return out

static func text_length(value) -> int:
	if value is String: return value.length()
	if value is Array || value is PackedStringArray:
		var n = 0
		for v in value: n += text_length(v)
		return n
	if value is Dictionary:
		var n = 0
		for v in value.values(): n += text_length(v)
		return n
	return 0

func report_quiz(quiz: Quiz, grade: float, questions: int, right: int) -> void:
	var subject = quiz.get_subject()
	if subject == null || questions <= 0: return
	var answer_chars = 0
	for q in quiz.get_questions():
		if q != null: answer_chars += text_length(q.attempt)
	var data = typing_stats()
	data.merge({"questions": questions, "correct": right, "grade": snappedf(grade, 0.01), "level": quiz.level,
		"duration_ms": int(maxf(quiz.end_time - quiz.start_time, 0.0) * 1000.0), "answer_chars": answer_chars,
		"handwriting": self.data.handwriting()})
	var ref = learning_ref(subject)
	var event = {"kind": "quiz_finished", "owner_id": ref.owner_id, "subject_id": ref.subject_id, "data": data,
		"client_at": Time.get_unix_time_from_system(), "day": Time.get_date_string_from_system()}
	send_learning([event], [subject_progress(subject)])

## Sends events (plus any that waited offline) and progress. Shows what got unlocked.
func send_learning(events: Array, progress: Array) -> void:
	var waiting: Array = []
	if FileAccess.file_exists(LEARNING_QUEUE):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(LEARNING_QUEUE))
		if parsed is Array: waiting = parsed
	waiting.append_array(events)
	var res = await Cloud.request("/api/learning/report", HTTPClient.METHOD_POST, {"events": waiting.slice(0, 50), "progress": progress}, PackedStringArray(), 20.0)
	if res.ok:
		waiting = waiting.slice(50)
		for a in res.json.get("unlocked", []):
			toast("Achievement unlocked: %s%s · %d pts" % [a.title, (" (%s)" % a.subject_title) if a.get("subject_title") else "", int(a.points)])
			await get_tree().create_timer(BACK_AGAIN_SECONDS + 0.3).timeout
	# Whatever didn't go out waits for next time (the server only refuses what it can't use).
	var f = FileAccess.open(LEARNING_QUEUE, FileAccess.WRITE)
	f.store_string(JSON.stringify(waiting.slice(-500)))
	f.close()

## Once per launch: every subject's standing (and anything queued while offline).
func report_all_progress() -> void:
	var progress = []
	for subject in data.get_subjects():
		if subject != null && subject.size() > 0: progress.push_back(subject_progress(subject))
	await send_learning([], progress)

# ==============================================================================
# PRESENCE — tells friends this learner is around, and what they're doing (the server shows the
# activity only to friends, and only if the learner's privacy settings allow it).
# ==============================================================================
const HEARTBEAT_SECONDS = 60.0
## The online account's settings (dnd_during_quiz…), fetched once.
var cloud_settings: Dictionary = {}
var _heartbeat_timer: Timer
var unread_messages:= 0
var friend_requests:= 0
signal social_counts_changed

func start_heartbeat() -> void:
	if Engine.is_editor_hint() || _heartbeat_timer != null: return
	_heartbeat_timer = Timer.new()
	_heartbeat_timer.wait_time = HEARTBEAT_SECONDS
	_heartbeat_timer.timeout.connect(heartbeat)
	add_child(_heartbeat_timer)
	_heartbeat_timer.start()
	var acc = await Cloud.account()
	if acc.ok: cloud_settings = acc.info.get("settings", {})
	heartbeat()
	if acc.ok:
		QuizFormat.sync_from_cloud()
		await get_tree().create_timer(8.0).timeout
		report_all_progress()

## "Quiz: Biology", "Writing questions"… for friends; and Do Not Disturb during quizzes when asked.
func current_activity() -> Dictionary:
	var scene = get_tree().current_scene
	var key = current_key()
	match key:
		"quiz":
			var title = ""
			if scene != null && "quiz" in scene && scene.quiz != null && scene.quiz.get_subject() != null:
				title = scene.quiz.get_subject().title
			var dnd = bool(cloud_settings.get("dnd_during_quiz", true))
			return {"status": "dnd" if dnd else "online", "activity": ("Quiz: " + title) if title else "Taking a quiz"}
		"journey": return {"status": "online", "activity": "On a journey"}
		"library": return {"status": "online", "activity": "Writing questions"}
		"freestyle": return {"status": "online", "activity": "Picking what to study"}
	return {"status": "online", "activity": ""}

func heartbeat() -> void:
	if data == null || Engine.is_editor_hint(): return
	var now = current_activity()
	if !DisplayServer.window_is_focused() && now.status == "online": now.status = "idle"
	now.client = "game"
	var res = await Cloud.request("/api/people/presence", HTTPClient.METHOD_POST, now, PackedStringArray(), 15.0)
	if res.ok && res.json is Dictionary:
		var changed = unread_messages != int(res.json.unread_messages) || friend_requests != int(res.json.friend_requests)
		unread_messages = int(res.json.unread_messages)
		friend_requests = int(res.json.friend_requests)
		if changed: social_counts_changed.emit()

## The SCENES key of the screen on show ("" when it isn't one of them).
func current_key() -> String:
	var scene = get_tree().current_scene
	if scene == null: return ""
	for key in SCENES:
		if scene.scene_file_path in SCENES[key] || scene.scene_file_path == NEXT_SCENES.get(key, ""): return key
	return ""

# ==============================================================================
# BACK — the system Back button (Android) steps back instead of quitting: an open sheet or
# dialog closes, a field being typed in lets go, a screen goes back Home. On Home it takes a
# second press to leave. A quiz being taken ignores it (hand it in first).
# ==============================================================================
const BACK_AGAIN_SECONDS = 2.0
var back_armed_until:= 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST: go_back()

func go_back() -> void:
	# Sheets, modals and pickers live on CanvasLayers from 50 up and close on ui_cancel.
	var overlays = get_tree().root.find_children("*", "CanvasLayer", true, false).filter(func (layer: CanvasLayer):
		return layer.layer >= 50 && layer.visible && layer.get_child_count() > 0)
	if !overlays.is_empty():
		var cancel = InputEventAction.new()
		cancel.action = &"ui_cancel"
		cancel.pressed = true
		Input.parse_input_event(cancel)
		return
	var focus = get_viewport().gui_get_focus_owner()
	if focus is LineEdit || focus is TextEdit:
		focus.release_focus()
		return
	var scene = get_tree().current_scene
	if scene != null && scene.has_method("go_back"):
		scene.go_back()
		return
	match current_key():
		"main", "intro", "":
			var now = Time.get_ticks_msec() / 1000.0
			if now < back_armed_until:
				get_tree().quit()
				return
			back_armed_until = now + BACK_AGAIN_SECONDS
			toast("Press Back again to leave")
		"quiz":
			toast("Hand the quiz in first")
		_:
			wipe_in()
			await wipe_finished
			go("main")

## A short message floating near the bottom of the screen.
func toast(text: String) -> void:
	var layer = CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	var label = UI.label(text, 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.85)
	style.set_corner_radius_all(40)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	label.add_theme_stylebox_override("normal", style)
	layer.add_child(label)
	label.reset_size()
	var view = get_viewport().get_visible_rect().size
	label.position = Vector2((view.x - label.size.x) / 2.0, view.y - label.size.y - 140.0)
	label.modulate.a = 0.0
	var tween = create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.15)
	tween.tween_interval(BACK_AGAIN_SECONDS - 0.4)
	tween.tween_property(label, "modulate:a", 0.0, 0.25)
	tween.tween_callback(layer.queue_free)

# ==============================================================================
# PHONE — iOS look for the whole window and UIKit-like screen transitions.
# ==============================================================================
const MOBILE_THEME = "res://themes/mobile.tres"
const MOBILE_BACKGROUND = Color("f2f2f7")
## Covers the screen between scenes on phones (instead of the PC's diagonal wipe).
var cover: ColorRect
var cover_tween: Tween

func setup_mobile() -> void:
	get_window().content_scale_size = NEXT_SIZE if is_desktop_next() else MOBILE_SIZE
	if is_desktop_next():
		shell = load(NEXT_SHELL).instantiate()
		add_child(shell)
	# Every control, sheet and popup inherits the phone theme from the window.
	get_window().theme = load(MOBILE_THEME)
	RenderingServer.set_default_clear_color(MOBILE_BACKGROUND)
	$LoadingWipe.hide()
	cover = ColorRect.new()
	cover.color = MOBILE_BACKGROUND
	cover.z_index = 1
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.modulate.a = 0.0
	add_child(cover)
	# Light or dark (see Appearance): every node is adapted as it appears; checked again now and
	# then (the clock, the device setting) and when the setting changes.
	get_tree().node_added.connect(func (node): if dark: Appearance.adapt(node, true))
	refresh_appearance()
	var ticker = Timer.new()
	ticker.wait_time = 20.0
	ticker.autostart = true
	ticker.timeout.connect(refresh_appearance)
	add_child(ticker)
	# Started with "-- --mobile" on a PC, the project's main scene is the PC intro: swap it.
	if !OS.has_feature("mobile"): swap_to_mobile_intro.call_deferred()

# ------------------------------------------------------------------------------
# Keyboard avoidance — the on-screen keyboard never hides what you're typing in. A field in a
# scroll list gets room under the list and is scrolled into view; anything else (a field docked
# at the bottom) lifts the whole screen just enough.
# ------------------------------------------------------------------------------
var keyboard_height:= 0.0
var keyboard_scroll: ScrollContainer
var keyboard_padding:= 0.0
var keyboard_lift:= 0.0
var keyboard_lifted: Control

func _process(_delta: float) -> void:
	if is_mobile(): avoid_keyboard()

func avoid_keyboard() -> void:
	var screen_px = float(DisplayServer.window_get_size().y)
	var height = 0.0
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) && screen_px > 0.0:
		height = DisplayServer.virtual_keyboard_get_height() * get_viewport().get_visible_rect().size.y / screen_px
	var focus = get_viewport().gui_get_focus_owner()
	var typing = focus is LineEdit || focus is TextEdit
	if !typing: height = 0.0
	follow_growing_field(focus if typing else null)
	if is_equal_approx(height, keyboard_height) && (height == 0.0 || !focus_moved(focus)): return
	keyboard_height = height
	release_keyboard_room()
	if height <= 0.0: return
	var scroll = scroll_of(focus)
	if scroll != null:
		keyboard_scroll = scroll
		keyboard_padding = height
		var style: StyleBox = scroll.get_theme_stylebox("panel").duplicate()
		style.content_margin_bottom = maxf(style.content_margin_bottom, 0.0) + height
		scroll.add_theme_stylebox_override("panel", style)
		reveal.call_deferred(scroll, focus)
	else:
		var screen = current_screen()
		var bottom = focus.get_global_rect().end.y + 24.0
		var visible = get_viewport().get_visible_rect().size.y - height
		if screen != null && bottom > visible:
			keyboard_lifted = screen
			keyboard_lift = bottom - visible
			create_tween().tween_property(screen, "position:y", -keyboard_lift, 0.25).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	keyboard_focus = focus

var keyboard_focus: Control
var keyboard_focus_height:= 0.0

## A field that grows while typing (a new line) keeps its end in view: above the keyboard when
## there is one, and above whatever floats over the list's bottom padding (the quiz's Solve)
## either way. Moving to another field is left to the list's own follow-focus.
func follow_growing_field(focus: Control) -> void:
	if focus != keyboard_focus_grown_field:
		keyboard_focus_grown_field = focus
		keyboard_focus_height = focus.size.y if focus != null else 0.0
		return
	if focus == null || absf(focus.size.y - keyboard_focus_height) <= 1.0: return
	var grew = focus.size.y > keyboard_focus_height
	keyboard_focus_height = focus.size.y
	var scroll = scroll_of(focus)
	if grew && scroll != null: reveal(scroll, focus)

var keyboard_focus_grown_field: Control
func focus_moved(focus: Control) -> bool:
	return focus != keyboard_focus

## Scrolls `scroll` so `focus` sits between the top of the list and the top of the keyboard.
## (Godot's ensure_control_visible only knows the list's own edges, which the keyboard covers.)
func reveal(scroll: ScrollContainer, focus: Control) -> void:
	# Two frames: the room added under the list is laid out and the scroll limits know it.
	await get_tree().process_frame
	await get_tree().process_frame
	if !is_instance_valid(scroll) || !is_instance_valid(focus): return
	var area = scroll.get_global_rect()
	var top = area.position.y + 24.0
	# The list's own bottom padding (minus the room added for the keyboard) is where floating
	# buttons sit; the keyboard covers the rest of the screen's bottom.
	var padding = scroll.get_theme_stylebox("panel").content_margin_bottom
	if scroll == keyboard_scroll: padding -= keyboard_padding
	var bottom = minf(area.end.y - maxf(padding, 0.0) + 40.0, get_viewport().get_visible_rect().size.y - keyboard_height) - 32.0
	var rect = focus.get_global_rect()
	# A field taller than the room left: keep where the typing happens in view. Writing at the
	# end (the usual case) follows the field's end: the quiz draws answers in handwriting over the
	# field, so Godot's own caret position doesn't match the lines you see there.
	if rect.size.y > bottom - top && focus is TextEdit:
		var edit: TextEdit = focus
		var last_line = edit.get_line_count() - 1
		var at_end = edit.get_caret_line() == last_line && edit.get_caret_column() == edit.get_line(last_line).length()
		var band = edit.get_line_height() * 2.5
		var caret_y = rect.end.y if at_end else rect.position.y + edit.get_pos_at_line_column(edit.get_caret_line(), edit.get_caret_column()).y
		rect = Rect2(rect.position.x, caret_y - band, rect.size.x, band)
	var shift = 0.0
	if rect.end.y > bottom: shift = rect.end.y - bottom
	if rect.position.y - shift < top: shift = rect.position.y - top
	if absf(shift) < 2.0: return
	var target = scroll.scroll_vertical + shift
	if scroll.has_method("scroll_y_to"):
		scroll.scroll_y_to(-target, 0.3)
	else:
		create_tween().tween_property(scroll, "scroll_vertical", int(target), 0.3).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

func release_keyboard_room() -> void:
	if is_instance_valid(keyboard_scroll):
		var style: StyleBox = keyboard_scroll.get_theme_stylebox("panel").duplicate()
		style.content_margin_bottom = maxf(style.content_margin_bottom - keyboard_padding, 0.0)
		keyboard_scroll.add_theme_stylebox_override("panel", style)
	keyboard_scroll = null
	keyboard_padding = 0.0
	if is_instance_valid(keyboard_lifted):
		create_tween().tween_property(keyboard_lifted, "position:y", 0.0, 0.25).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	keyboard_lifted = null
	keyboard_lift = 0.0
	keyboard_focus = null

## The scroll list a control sits in, if any.
func scroll_of(control: Node) -> ScrollContainer:
	var node = control.get_parent()
	while node != null:
		if node is ScrollContainer: return node
		node = node.get_parent()
	return null

var dark:= false

func refresh_appearance() -> void:
	if !is_mobile() || data == null: return
	var want = Appearance.wants_dark()
	if want == dark && get_window().theme != null: return
	dark = want
	get_window().theme = Appearance.dark_theme() if dark else load(MOBILE_THEME)
	var background = Color.BLACK if dark else MOBILE_BACKGROUND
	RenderingServer.set_default_clear_color(background)
	if cover != null: cover.color = background
	Appearance.adapt_tree(get_tree().root, dark)

func swap_to_mobile_intro() -> void:
	var scene = get_tree().current_scene
	if scene != null && scene.scene_file_path == SCENES["intro"][0]:
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		go("intro")

## The screen on show: the last child of the root window (scenes come after the autoloads).
func current_screen() -> Control:
	var root = get_tree().root
	var last = root.get_child(root.get_child_count() - 1)
	return last as Control if last != self else null

## Leaving a screen: it recedes and dims, as when UIKit pushes the next one over it.
func cover_in(to_color: Color) -> void:
	var background = Color.BLACK if dark else MOBILE_BACKGROUND
	cover.color = background if to_color == Color('ffb600') else to_color
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	if cover_tween != null: cover_tween.kill()
	cover_tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	var screen = current_screen()
	if is_desktop_next():
		# Desktop Next: the page sinks back and fades under the sidebar, which stays.
		if screen != null:
			screen.pivot_offset = screen.size / 2.0
			cover_tween.tween_property(screen, "scale", Vector2.ONE * 0.97, 0.28)
			cover_tween.tween_property(screen, "modulate:a", 0.0, 0.24)
		cover_tween.tween_property(cover, "modulate:a", 1.0, 0.26)
		await cover_tween.finished
		wipe_finished.emit()
		return
	if screen != null:
		screen.pivot_offset = screen.size / 2.0
		cover_tween.tween_property(screen, "scale", Vector2.ONE * 0.94, 0.3)
		cover_tween.tween_property(screen, "position:x", -60.0, 0.3)
	cover_tween.tween_property(cover, "modulate:a", 1.0, 0.24)
	await cover_tween.finished
	wipe_finished.emit()

## Arriving on a screen: it slides in from the right edge and settles with a spring.
func cover_out() -> void:
	if cover_tween != null: cover_tween.kill()
	cover.modulate.a = 1.0
	var screen = current_screen()
	cover_tween = create_tween().set_parallel()
	if is_desktop_next() && screen != null:
		# Desktop Next: the new page rises a little into place.
		var home_y = screen.position.y
		screen.position.y = home_y + 48.0
		screen.modulate.a = 0.0
		cover_tween.tween_property(screen, "position:y", home_y, 0.7).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
		cover_tween.tween_property(screen, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	elif screen != null:
		screen.position.x = 90.0
		cover_tween.tween_property(screen, "position:x", 0.0, 0.6).set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
	cover_tween.tween_property(cover, "modulate:a", 0.0, 0.34).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	await cover_tween.finished
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wipe_finished.emit()

func begin_update() -> void:
	thread.start(update)

## Kept for older callers. The sync time now comes from the server's replies (see Cloud).
func sync() -> void:
	pass

func update() -> bool:
	var files = DirAccess.get_files_at("user://leveling_queues")
	var to_post:= []
	for file in files:
		var queue: LevelingQueue
		var file_path = "user://leveling_queues/" + file
		queue = ResourceLoader.load(file_path, "", ResourceLoader.CACHE_MODE_REPLACE)
		if queue.process_leveling(): 
			print(str(queue.id) + " has finished SR wait time.")
			to_post.push_back(queue.get_question().get_dictionary())
	if to_post.size() > 0:
		print("Size of questions to post: ", to_post, "\n", to_post)
		Main.post_questions(to_post)
	call_deferred("emit_signal", "update_finished")
	if files.size() > 0:
		return true
	else:
		return false

func wipe_in(to_color:= Color('ffb600')) -> void:
	if is_mobile():
		cover_in(to_color)
		return
	$WipeAnim.play("wipe_in")
	await $WipeAnim.animation_finished
	var new_tween = get_tree().create_tween()
	new_tween.tween_property($LoadingWipe, 'color', to_color, 1.0)
	await new_tween.finished
	wipe_finished.emit()

func wipe_out() -> void:
	if is_mobile():
		cover_out()
		return
	$WipeAnim.play("wipe_out")
	await $WipeAnim.animation_finished
	wipe_finished.emit()

func _on_update_finished() -> void:
	thread.wait_to_finish()
	print("Thread finished...?")
	thread = Thread.new()


func rank_grade(grade: float) -> String:
	if grade >= 19.9:
		return 's'
	elif grade >= 14.5:
		return 'a'
	elif grade >= 12.0:
		return 'b'
	elif grade >= 9.5:
		return 'c'
	elif grade >= 8.0:
		return 'd'
	elif grade >= 5.0:
		return 'e'
	elif grade >= 0.1:
		return 'f'
	else:
		return 'g'

## Safe from any thread (update() runs on one): the request is made on the main thread.
func post_questions(questions: Array) -> void:
	if questions.is_empty(): return
	_send_questions.call_deferred(questions)

func _send_questions(questions: Array) -> void:
	# Leveling can touch shared copies too; those stay on this device.
	var own = questions.filter(func (q):
		var path = "user://subjects/%s.tres" % str(int(q.get("subject_id", 0))).lpad(10, "0")
		return !FileAccess.file_exists(path) || !data.get_subject(int(q.subject_id)).is_shared_copy())
	if !own.is_empty(): Cloud.send("/api/questions", HTTPClient.METHOD_POST, own)

func _on_http_request_request_completed(_result: int, _response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	pass


func _on_question_http_request_completed(_result: int, _response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	print("After querying question server on autoload: ", body.get_string_from_utf8())
