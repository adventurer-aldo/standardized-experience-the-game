extends Control

## Sync hub: pick what goes up to the cloud and what comes down, subject by subject.
## Subjects and questions keep their own saving logic (Subject/Question.absorb_dictionary,
## get_dictionary); this screen only chooses and reports. The same script runs the PC and
## the phone layout: everything is built in code inside $Content.

const LOCAL_DEV = Cloud.LOCAL_SERVER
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
var cloud_server_time:= 0.0
var cloud_fetched:= false

func _ready() -> void:
	Cloud.server_override = ""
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
	var home = UI.button("Home" if UI.IOS else "← Home", go_back, UI.Kind.SECONDARY)
	if UI.IOS:
		# The same back pill as the other screens.
		home.theme_type_variation = &"BackPill"
		home.icon = load("res://graphics/mobile/chevron_left.svg")
	bar.add_child(home)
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
		Cloud.server_override = "" if i == 0 else LOCAL_DEV
		cloud_fetched = false
		fill_cloud())
	bar.add_child(server_picker)

	var columns = BoxContainer.new()
	# Phones stack the two sides; Desktop Next keeps them side by side.
	columns.vertical = Main.is_mobile() && !Main.is_desktop_next()
	columns.add_theme_constant_override("separation", UI.GAP)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)
	var local_actions = [
		["Upload selected", upload_selected, UI.Kind.PRIMARY, "upload"],
		["Export selected", export_selected, UI.Kind.SECONDARY, "export"],
		["Import from file…", pick_import_file, UI.Kind.SECONDARY, "import"],
		["Select all", func (): select_all(local_list), UI.Kind.LINK, "select_all"]]
	if !OS.has_feature("mobile"):
		local_actions.push_back(["Open exports folder", open_exports_folder, UI.Kind.LINK, "folder"])
	local_list = add_column(columns, "On this device", local_actions)
	cloud_list = add_column(columns, "In the cloud", [
		["Download selected", download_selected, UI.Kind.PRIMARY, "download"],
		["Get changes since last sync", pull_changes, UI.Kind.SECONDARY, "sync"],
		["Refresh", func ():
			cloud_fetched = false
			fill_cloud(), UI.Kind.LINK, "refresh"]])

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

## Home (its button, or the system Back). Not while something is being sent or received.
func go_back() -> void:
	if busy: return
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("main")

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
		if action.size() > 3: add_icon(b, action[3], action[2])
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

## Icons are white strokes (graphics/mobile/icon_<name>.svg), tinted like the button's text.
func add_icon(b: Button, icon_name: String, kind: UI.Kind) -> void:
	b.icon = load("res://graphics/mobile/icon_%s.svg" % icon_name)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 34 if UI.IOS else 18)
	if UI.IOS: return # The phone theme tints icons per button kind.
	var tint = UI.PRIMARY if kind == UI.Kind.LINK else Color.WHITE
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(state, tint)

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
		add_item(cloud_list, id, str(dict.get("data", {}).get("title", "?")), detail)

func select_all(list: VBoxContainer) -> void:
	var checks = list.get_children().filter(func (c): return c is CheckBox)
	var all_on = checks.all(func (c): return c.button_pressed)
	for c in checks: c.button_pressed = !all_on

func selected_ids(list: VBoxContainer) -> Array:
	return list.get_children().filter(func (c): return c is CheckBox && c.button_pressed).map(func (c): return c.get_meta("id"))

# ==============================================================================
# TRANSFERS — see Cloud for the format and auth. Times are the server's, in seconds.
# ==============================================================================
func fetch_cloud() -> void:
	say("Asking %s for its subjects…" % ("the cloud" if Cloud.server_override.is_empty() else "the local server"))
	var res = await Cloud.request("/api/sync?since=0", HTTPClient.METHOD_GET, null, PackedStringArray(), 90.0)
	cloud_fetched = res.ok && res.json is Dictionary
	if cloud_fetched:
		cloud_subjects = res.json.subjects.filter(func (d): return !d.get("deleted", false))
		cloud_questions = res.json.questions.filter(func (d): return !d.get("deleted", false))
		cloud_server_time = float(res.json.server_time)
		say("The server has %d subjects and %d questions." % [cloud_subjects.size(), cloud_questions.size()], UI.SUCCESS)
	else:
		say("Couldn't get the server's data (%s)." % res.get("error", "unknown"), UI.DANGER)

func upload_selected() -> void:
	var ids = selected_ids(local_list)
	if ids.is_empty(): return say("Select at least one subject on this device.", UI.DANGER)
	if !begin(): return
	var listed = await Cloud.request("/api/mediasets")
	var cloud_media = {}
	if listed.ok:
		for m in listed.json: cloud_media[int(m.local_id)] = m
	for i in ids.size():
		var subject = Main.data.get_subject(ids[i])
		progress.value = float(i) / ids.size() * 100.0
		say("Uploading %s…" % subject.title)
		var sent = await Cloud.request("/api/subjects", HTTPClient.METHOD_POST, [subject.get_dictionary()])
		if !sent.ok:
			say("  %s: subject failed (%s)." % [subject.title, sent.error], UI.DANGER)
			continue
		var questions = subject.get_questions().filter(func (q): return q != null)
		var changed = 0
		var failed = false
		for start in range(0, questions.size(), 150):
			var chunk = questions.slice(start, start + 150).map(func (q: Question): return q.get_dictionary())
			var sent_q = await Cloud.request("/api/questions", HTTPClient.METHOD_POST, chunk, PackedStringArray(), 60.0)
			if !sent_q.ok:
				say("  %s: questions failed (%s)." % [subject.title, sent_q.error], UI.DANGER)
				failed = true
				break
			changed += int(sent_q.json.get("changed", 0))
		if failed: continue
		var media = await upload_media(media_ids_of(subject, questions), cloud_media)
		say("  %s: %d questions (%d changed), %d media sent." % [subject.title, questions.size(), changed, media], UI.SUCCESS)
	finish("Upload done.")
	cloud_fetched = false
	fill_cloud()

## Every mediaset a subject and its questions use.
func media_ids_of(subject: Subject, questions: Array) -> Array:
	var ids = {}
	for media_id in [subject.icon_mediaset_id, subject.mediaset_id]:
		if int(media_id) > 0: ids[int(media_id)] = true
	for question in questions:
		for media_id in question.get_media_uses().keys(): ids[int(media_id)] = true
	return ids.keys()

## Sends media files the cloud doesn't have yet (or that changed since). Returns how many went up.
func upload_media(ids: Array, cloud_media: Dictionary) -> int:
	var sent = 0
	for media_id in ids:
		var path = Mediaset.path_for(media_id)
		if !FileAccess.file_exists(path): continue
		var bytes = FileAccess.get_file_as_bytes(path)
		var known = cloud_media.get(media_id)
		if known != null && !known.get("deleted", false) && int(known.get("size", -1)) == bytes.size() \
				&& FileAccess.get_modified_time(path) <= float(known.get("updated_at", 0)): continue
		var info = Mediaset.load_info(media_id)
		var details = {}
		if info != null:
			details = {"kind": info.kind, "caption": info.caption, "subject_id": info.subject_id,
				"question_id": info.question_id, "created_at": info.created_at}
		var res = await Cloud.request("/api/mediasets/%d" % media_id, HTTPClient.METHOD_PUT, bytes,
			PackedStringArray(["X-Mediaset: " + Cloud.stringify(details)]), 120.0)
		if res.ok: sent += 1
		else: say("    media #%d failed (%s)." % [media_id, res.error], UI.DANGER)
	return sent

## Fetches media used here that this device doesn't have. Returns how many came down.
func download_missing_media(ids: Array) -> int:
	var got = 0
	DirAccess.make_dir_recursive_absolute(Mediaset.DIR)
	for media_id in ids:
		if media_id <= 0 || FileAccess.file_exists(Mediaset.path_for(media_id)): continue
		var res = await Cloud.request("/api/mediasets/%d" % media_id, HTTPClient.METHOD_GET, null, PackedStringArray(), 120.0)
		if !res.ok:
			if res.get("code", 0) != 404: say("    media #%d: %s" % [media_id, res.error], UI.DANGER)
			continue
		var file = FileAccess.open(Mediaset.path_for(media_id), FileAccess.WRITE)
		if file == null: continue
		file.store_buffer(res.bytes)
		file.close()
		Mediaset.load_info(media_id) # Makes its thumbnail.
		Main.data.last_mediaset_id = maxi(Main.data.last_mediaset_id, media_id)
		got += 1
	return got

## Saves a subject from the cloud over the local one. Returns it.
func apply_subject(dict: Dictionary) -> Subject:
	var path = "user://subjects/%s.tres" % str(int(dict.get("local_id", 0))).lpad(10, "0")
	var subject: Subject = Main.data.get_subject(int(dict.local_id)) if FileAccess.file_exists(path) else Subject.new()
	subject.absorb_dictionary(dict)
	subject.save(false)
	Main.data.last_subject_id = maxi(Main.data.last_subject_id, subject.id)
	return subject

func apply_question(dict: Dictionary) -> Question:
	var question = Question.new()
	question.absorb_dictionary(dict)
	var path = question.get_file_path()
	if FileAccess.file_exists(path):
		# Same file the rest of the game has cached: update it instead of a stranger.
		question = ResourceLoader.load(path)
		question.absorb_dictionary(dict)
	# A level-up flagged in the cloud without its queue here would never finish.
	if question.is_level_up_queued && !Main.data.get_leveling_queues().any(func (q): return q != null && q.subject_id == question.subject_id && q.question_id == question.id):
		question.is_level_up_queued = false
	question.save(false)
	return question

func download_selected() -> void:
	var ids = selected_ids(cloud_list)
	if ids.is_empty(): return say("Select at least one subject in the cloud.", UI.DANGER)
	if !begin(): return
	for i in ids.size():
		progress.value = float(i) / ids.size() * 100.0
		var dict = cloud_subjects.filter(func (d): return int(d.get("local_id", 0)) == ids[i])
		if dict.is_empty(): continue
		var subject = apply_subject(dict[0])
		var count = 0
		var media = {}
		for q in cloud_questions:
			if int(q.get("subject_id", -1)) != subject.id: continue
			var question = apply_question(q)
			for media_id in question.get_media_uses().keys(): media[int(media_id)] = true
			count += 1
		for media_id in [subject.icon_mediaset_id, subject.mediaset_id]:
			if int(media_id) > 0: media[int(media_id)] = true
		var got = await download_missing_media(media.keys())
		subject.update_experience()
		say("  %s: subject, %d questions and %d media downloaded." % [subject.title, count, got], UI.SUCCESS)
	Main.data.save()
	finish("Download done.")
	fill_local()
	fill_cloud()

## Everything changed in the cloud since the last pull, deletions included.
func pull_changes() -> void:
	if !begin(): return
	var res = await Cloud.request("/api/sync?since=%s" % Main.data.last_sync_time, HTTPClient.METHOD_GET, null, PackedStringArray(), 90.0)
	if !res.ok:
		say("Couldn't get the changes (%s)." % res.error, UI.DANGER)
		return finish("")
	var touched = {}
	var media = {}
	var changed = 0
	var deleted = 0
	for dict in res.json.subjects:
		if dict.get("deleted", false):
			var local_id = int(dict.local_id)
			if FileAccess.file_exists("user://subjects/%s.tres" % str(local_id).lpad(10, "0")):
				var subject = Main.data.get_subject(local_id)
				for file in DirAccess.get_files_at(subject.get_dir_path()): DirAccess.remove_absolute(subject.get_dir_path() + "/" + file)
				subject.erase()
				say("  Subject “%s” was deleted in the cloud, so it's gone here too." % subject.title)
				deleted += 1
			continue
		touched[apply_subject(dict).id] = true
		changed += 1
	for dict in res.json.questions:
		var sid = int(dict.get("subject_id", 0))
		if !FileAccess.file_exists("user://subjects/%s.tres" % str(sid).lpad(10, "0")): continue
		if dict.get("deleted", false):
			var subject = Main.data.get_subject(sid)
			if subject.has_question(int(dict.local_id)):
				subject.erase_question(int(dict.local_id), false)
				deleted += 1
				touched[sid] = true
			continue
		var question = apply_question(dict)
		for media_id in question.get_media_uses().keys(): media[int(media_id)] = true
		touched[sid] = true
		changed += 1
	var got = await download_missing_media(media.keys())
	for sid in touched:
		if FileAccess.file_exists("user://subjects/%s.tres" % str(sid).lpad(10, "0")): Main.data.get_subject(sid).update_experience()
	Main.data.last_sync_time = float(res.json.server_time)
	Main.data.save()
	say("%d changed, %d deleted, %d media fetched." % [changed, deleted, got], UI.SUCCESS)
	finish("Up to date.")
	fill_local()

# ==============================================================================
# FILES — subjects as .sesubject files (see SubjectArchive), no cloud involved.
# ==============================================================================
func export_selected() -> void:
	var ids = selected_ids(local_list)
	if ids.is_empty(): return say("Select at least one subject on this device.", UI.DANGER)
	if !begin(): return
	for i in ids.size():
		progress.value = float(i) / ids.size() * 100.0
		var subject = Main.data.get_subject(ids[i])
		var path = SubjectArchive.export_subject(ids[i])
		if path.is_empty(): say("  %s: couldn't export." % subject.title, UI.DANGER)
		else: say("  %s: saved to %s" % [subject.title, ProjectSettings.globalize_path(path)], UI.SUCCESS)
		await get_tree().process_frame
	finish("Export done.")

func open_exports_folder() -> void:
	DirAccess.make_dir_recursive_absolute(SubjectArchive.DIR)
	OS.shell_open(ProjectSettings.globalize_path(SubjectArchive.DIR))

## The OS's own file picker when there is one (Windows, macOS, Linux portals, Android);
## otherwise Godot's, kept inside the app's folder, which it can always read.
func pick_import_file() -> void:
	if busy: return
	DirAccess.make_dir_recursive_absolute(SubjectArchive.DIR)
	var dialog = FileDialog.new()
	dialog.title = "Import a subject"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters = PackedStringArray([SubjectArchive.FILTER])
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		dialog.use_native_dialog = true
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.current_dir = ProjectSettings.globalize_path(SubjectArchive.DIR)
	else:
		dialog.access = FileDialog.ACCESS_USERDATA
		dialog.current_dir = SubjectArchive.DIR
	dialog.file_selected.connect(func (path: String):
		dialog.queue_free()
		confirm_import(path))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.7)

## Shows what's in the file and asks where it goes: a new subject, or over one already here.
func confirm_import(path: String) -> void:
	var info = SubjectArchive.read(path)
	if !info.ok: return say("Couldn't import %s: %s." % [path.get_file(), info.error], UI.DANGER)
	var modal = Modal.open(self, "Import subject")
	var when = Time.get_datetime_string_from_unix_time(int(info.exported_at + Main.data.get_timezone_offset_seconds()), true)
	var about = UI.label("%s  ·  %d questions, %d media\nExported %s from %s (subject #%d there)." % [
		info.title, info.questions, info.media, when, info.archive.get("device", "?"), info.subject_id], 16, UI.INK)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal.body.add_child(about)

	var target = OptionButton.new()
	target.custom_minimum_size.y = 36
	target.add_item("As a new subject")
	target.set_item_metadata(0, 0)
	var preselect = 0
	for subject in Main.data.get_subjects_by_last_edit():
		target.add_item("Replace “%s” (#%d, %d questions)" % [subject.title, subject.id, subject.size()])
		var index = target.item_count - 1
		target.set_item_metadata(index, subject.id)
		# Same id and title is almost surely its other-device twin; a same title will do too.
		if subject.title == info.title && (preselect == 0 || subject.id == info.subject_id): preselect = index
	target.select(preselect)
	modal.body.add_child(target)
	var warning = UI.label("Replacing swaps in the file's questions, progress and media for that subject's. Its id stays, so journeys and quizzes keep pointing at it.", 14, UI.DANGER)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.visible = preselect != 0
	target.item_selected.connect(func (i): warning.visible = i != 0)
	modal.body.add_child(warning)

	modal.footer.add_child(UI.button("Import", func ():
		var target_id = int(target.get_item_metadata(target.selected))
		modal.close()
		run_import(info, target_id)))
	modal.footer.add_child(UI.button("Cancel", modal.close, UI.Kind.SECONDARY))

func run_import(info: Dictionary, target_id: int) -> void:
	if !begin(): return
	say("Importing %s…" % info.title)
	await get_tree().process_frame
	var subject_id = SubjectArchive.import_archive(info.archive, target_id)
	say("  %s: %d questions %s (subject #%d)." % [info.title, info.questions,
		"replaced" if target_id > 0 else "imported as a new subject", subject_id], UI.SUCCESS)
	finish("Import done.")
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

func say(text: String, color:= UI.INK) -> void:
	var line = UI.label(text, 14, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_box.add_child(line)
	await get_tree().process_frame
	var scroll = log_box.get_parent() as ScrollContainer
	if scroll != null: scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
