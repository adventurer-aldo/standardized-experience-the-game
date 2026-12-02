extends Control

## Sync hub: pick what goes up to the cloud and what comes down, subject by subject.
## Subjects and questions keep their own saving logic (Subject/Question.absorb_dictionary,
## get_dictionary); this screen only chooses and reports. The same script runs the PC and
## the phone layout: everything is built in code inside $Content.

const CLOUD = "https://standardized-experience-cloud.adventureraldo.workers.dev"
const LOCAL_DEV = "http://localhost:5173"

var base:= CLOUD
var server_picker: OptionButton
var local_list: VBoxContainer
var cloud_list: VBoxContainer
var log_box: VBoxContainer
var progress: ProgressBar
var busy:= false
var buttons: Array[Button] = []
## Cloud data, once fetched.
var cloud_subjects: Array = []
var cloud_questions: Array = []
var cloud_fetched:= false

func _ready() -> void:
	Main.wipe_out()
	build()
	var music = AudioStreamPlayer.new()
	music.name = "BGM"
	add_child(music)
	Soundtrack.play(&"sync", music)
	fill_local()
	fill_cloud()

# ==============================================================================
# LAYOUT
# ==============================================================================
func build() -> void:
	var root = UI.vbox()
	$Content.add_child(root)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)

	var bar = UI.hbox()
	root.add_child(bar)
	bar.add_child(UI.button("← Back", func ():
		if busy: return
		Main.wipe_in()
		await Main.wipe_finished
		Main.go("main"), UI.Kind.SECONDARY))
	bar.add_child(UI.label("Sync", 28, UI.INK))
	bar.add_child(UI.spacer())
	bar.add_child(UI.label("Server", 15, UI.MUTED))
	server_picker = OptionButton.new()
	server_picker.add_item("Cloud")
	server_picker.add_item("Local dev (localhost:5173)")
	server_picker.custom_minimum_size.y = 36
	# Phones: size it to the chosen server, not the longest name, so the bar fits.
	server_picker.fit_to_longest_item = !Main.is_mobile()
	server_picker.item_selected.connect(func (i):
		base = CLOUD if i == 0 else LOCAL_DEV
		cloud_fetched = false
		fill_cloud())
	bar.add_child(server_picker)

	var columns = BoxContainer.new()
	# Phones stack the two sides; Desktop Next keeps them side by side.
	columns.vertical = Main.is_mobile() && !Main.is_desktop_next()
	columns.add_theme_constant_override("separation", UI.GAP)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)
	local_list = add_column(columns, "On this device", [
		["Upload selected", upload_selected, UI.Kind.PRIMARY],
		["Select all", func (): select_all(local_list), UI.Kind.LINK]])
	cloud_list = add_column(columns, "In the cloud", [
		["Download selected", download_selected, UI.Kind.PRIMARY],
		["Get changes since last sync", pull_changes, UI.Kind.SECONDARY],
		["Refresh", func ():
			cloud_fetched = false
			fill_cloud(), UI.Kind.LINK]])

	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 8
	progress.show_percentage = false
	root.add_child(progress)
	var log_card = UI.card()
	log_card.custom_minimum_size.y = 120 if !Main.is_mobile() else 160
	root.add_child(log_card)
	var log_scroll = ScrollContainer.new()
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_card.add_child(log_scroll)
	log_box = UI.vbox(2)
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_scroll.add_child(log_box)
	say("Pick subjects, then upload or download. Downloading replaces the local copy.")

func add_column(parent: Control, title: String, actions: Array) -> VBoxContainer:
	var card = UI.card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var column = UI.vbox(UI.GAP_S)
	card.add_child(column)
	column.add_child(UI.label(title, 20, UI.INK))
	var row = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", UI.GAP_S)
	column.add_child(row)
	for action in actions:
		var b = UI.button(action[0], action[1], action[2])
		buttons.push_back(b)
		row.add_child(b)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list = UI.vbox(2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list

func add_item(list: VBoxContainer, id: int, text: String, detail: String) -> void:
	var check = CheckBox.new()
	check.text = "%s  ·  %s" % [text, detail]
	check.set_meta("id", id)
	if Main.is_mobile(): check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_color_override("font_color", UI.INK)
	check.add_theme_color_override("font_hover_color", UI.PRIMARY)
	check.add_theme_color_override("font_pressed_color", UI.INK)
	check.add_theme_color_override("font_hover_pressed_color", UI.PRIMARY)
	check.add_theme_color_override("font_focus_color", UI.INK)
	list.add_child(check)

func fill_local() -> void:
	for child in local_list.get_children(): child.queue_free()
	for subject in Main.data.get_subjects_by_last_edit():
		add_item(local_list, subject.id, subject.title, "%d questions" % subject.size())

func fill_cloud() -> void:
	for child in cloud_list.get_children(): child.queue_free()
	if !cloud_fetched:
		cloud_list.add_child(UI.label("Loading the cloud's subjects…", 15, UI.MUTED))
		await fetch_cloud()
		for child in cloud_list.get_children(): child.queue_free()
	if !cloud_fetched:
		cloud_list.add_child(UI.label("Couldn't reach the server. Try Refresh.", 15, UI.DANGER))
		return
	for dict in cloud_subjects:
		var id = int(dict.get("local_id", 0))
		var count = cloud_questions.filter(func (q): return int(q.get("subject_id", -1)) == id).size()
		var local = Main.data.get_subject(id) if FileAccess.file_exists("user://subjects/%s.tres" % str(id).lpad(10, "0")) else null
		var detail = "%d questions" % count + (" (%d here)" % local.size() if local != null else " (not here)")
		add_item(cloud_list, id, str(dict.get("title", "?")), detail)

func select_all(list: VBoxContainer) -> void:
	var checks = list.get_children().filter(func (c): return c is CheckBox)
	var all_on = checks.all(func (c): return c.button_pressed)
	for c in checks: c.button_pressed = !all_on

func selected_ids(list: VBoxContainer) -> Array:
	return list.get_children().filter(func (c): return c is CheckBox && c.button_pressed).map(func (c): return c.get_meta("id"))

# ==============================================================================
# TRANSFERS
# ==============================================================================
func fetch_cloud() -> void:
	say("Asking %s for its subjects…" % ("the cloud" if base == CLOUD else "the local server"))
	var subjects = await request("/api/subjects/?last_sync_time=0")
	var questions = await request("/api/questions/?last_sync_time=0") if subjects.ok else {"ok": false}
	cloud_fetched = subjects.ok && questions.ok && subjects.json is Array && questions.json is Array
	if cloud_fetched:
		cloud_subjects = subjects.json
		cloud_questions = questions.json
		say("The server has %d subjects and %d questions." % [cloud_subjects.size(), cloud_questions.size()], UI.SUCCESS)
	else:
		say("Couldn't get the server's data (%s)." % [subjects.get("error", questions.get("error", "unknown"))], UI.DANGER)

func upload_selected() -> void:
	var ids = selected_ids(local_list)
	if ids.is_empty(): return say("Select at least one subject on this device.", UI.DANGER)
	if !begin(): return
	for i in ids.size():
		var subject = Main.data.get_subject(ids[i])
		progress.value = float(i) / ids.size() * 100.0
		say("Uploading %s…" % subject.title)
		var sent = await request("/api/subject/", HTTPClient.METHOD_POST, [subject.get_dictionary()])
		if !sent.ok:
			say("  %s: subject failed (%s)." % [subject.title, sent.error], UI.DANGER)
			continue
		var questions = subject.get_questions().map(func (q: Question): return q.get_dictionary())
		var sent_q = await request("/api/question/", HTTPClient.METHOD_POST, questions)
		if sent_q.ok: say("  %s: subject and %d questions uploaded." % [subject.title, questions.size()], UI.SUCCESS)
		else: say("  %s: questions failed (%s)." % [subject.title, sent_q.error], UI.DANGER)
	finish("Upload done.")
	cloud_fetched = false
	fill_cloud()

func download_selected() -> void:
	var ids = selected_ids(cloud_list)
	if ids.is_empty(): return say("Select at least one subject in the cloud.", UI.DANGER)
	if !begin(): return
	for i in ids.size():
		progress.value = float(i) / ids.size() * 100.0
		var dict = cloud_subjects.filter(func (d): return int(d.get("local_id", 0)) == ids[i])
		if dict.is_empty(): continue
		var subject = Subject.new()
		subject.absorb_dictionary(dict[0])
		subject.save(false)
		var count = 0
		for q in cloud_questions:
			if int(q.get("subject_id", -1)) != subject.id: continue
			var question = Question.new()
			question.absorb_dictionary(q)
			question.save(false)
			count += 1
		subject.update_experience()
		say("  %s: subject and %d questions downloaded." % [subject.title, count], UI.SUCCESS)
	finish("Download done.")
	fill_local()
	fill_cloud()

## Everything changed in the cloud since the last sync (and its deletions), like the old intro.
func pull_changes() -> void:
	if !begin(): return
	var since = "?last_sync_time=%s" % Main.data.last_sync_time
	var subjects = await request("/api/subjects/" + since)
	var questions = await request("/api/questions/" + since)
	var deletions = await request("/api/deletions/" + since)
	if !(subjects.ok && questions.ok && deletions.ok):
		say("Couldn't get the changes.", UI.DANGER)
		return finish("")
	for dict in subjects.json:
		var subject = Subject.new()
		subject.absorb_dictionary(dict)
		subject.save(false)
	for dict in questions.json:
		var question = Question.new()
		question.absorb_dictionary(dict)
		question.save(false)
	var deleted = 0
	for deletion in deletions.json:
		var subject = Main.data.get_subject(deletion["subject_id"]) if FileAccess.file_exists("user://subjects/%s.tres" % str(deletion["subject_id"]).lpad(10, "0")) else null
		if subject != null:
			subject.erase_question(deletion["question_id"], false)
			deleted += 1
	say("%d subjects, %d questions changed; %d questions deleted." % [subjects.json.size(), questions.json.size(), deleted], UI.SUCCESS)
	Main.sync()
	finish("Up to date.")
	fill_local()

func begin() -> bool:
	if busy: return false
	busy = true
	progress.value = 0
	for b in buttons: b.disabled = true
	return true

func finish(message: String) -> void:
	busy = false
	progress.value = 100
	for b in buttons: b.disabled = false
	if !message.is_empty(): say(message, UI.SUCCESS)

## {ok, json, error}
func request(path: String, method:= HTTPClient.METHOD_GET, body = null) -> Dictionary:
	var http = HTTPRequest.new()
	http.timeout = 30.0
	add_child(http)
	var headers = ["Content-type: application/json"] if body != null else []
	var err = http.request(base + path, headers, method, JSON.stringify(body) if body != null else "")
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "request error %d" % err}
	var res = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS: return {"ok": false, "error": "no connection"}
	if res[1] >= 400: return {"ok": false, "error": "server said %d" % res[1]}
	var text: String = res[3].get_string_from_utf8()
	return {"ok": true, "json": JSON.parse_string(text) if !text.is_empty() else null}

func say(text: String, color:= UI.INK) -> void:
	var line = UI.label(text, 14, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_box.add_child(line)
	await get_tree().process_frame
	var scroll = log_box.get_parent() as ScrollContainer
	if scroll != null: scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
