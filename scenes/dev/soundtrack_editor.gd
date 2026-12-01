extends Control

## Dev-only tool: run this scene directly (F6) to build a Soundtrack and save it into the
## project (res://, music referenced by path) or the user's soundtrack folder (user://soundtracks,
## music baked in). Always a .res. Any saved soundtrack can be opened again for editing.
## Nothing in the game links here. The UI is generated from Soundtrack.categories(), so a new
## category shows up without touching this file.

## Folders scanned for music files.
const MUSIC_DIRS = ["res://audio/tracks"]
const FIELD_LABELS = {"stream": "Track", "might": "Might", "rush": "Rush",
	"ambush_prelude": "Ambush prelude", "ambush": "Ambush loop"}
## Fields where "nothing picked" means "use the soundtrack's default" rather than silence.
const DEFAULTABLE = ["rush", "ambush_prelude", "ambush"]

## Where a soundtrack can be saved: label, folder, extension.
const TARGETS = [
	{label = "Project (res://)", dir = "res://", ext = "res"},
	{label = "User soundtracks (user://soundtracks)", dir = "user://soundtracks/", ext = "res"},
]

var soundtrack: Soundtrack
var music_files: PackedStringArray = []
var target_picker: OptionButton
var file_edit: LineEdit
var open_picker: OptionButton
var file_warning: Label
var pause_button: Button
var overwrite_dialog: ConfirmationDialog
var name_edit: LineEdit
var status: Label
var list: VBoxContainer
var preview: AudioStreamPlayer

func _ready() -> void:
	Main.wipe_out()
	music_files = scan_music()
	preview = AudioStreamPlayer.new()
	add_child(preview)
	build_shell()
	file_edit.text = "default_soundtrack"
	list_saved()
	check_file_name()
	load_soundtrack()

func scan_music() -> PackedStringArray:
	var found: PackedStringArray = []
	for dir in MUSIC_DIRS:
		for file in DirAccess.get_files_at(dir):
			file = file.trim_suffix(".import").trim_suffix(".remap")
			if file.get_extension() in ["ogg", "mp3", "wav"] && !found.has(dir + "/" + file):
				found.push_back(dir + "/" + file)
	found.sort()
	return found

# ==============================================================================
# LAYOUT
# ==============================================================================
func build_shell() -> void:
	var bg = ColorRect.new()
	bg.color = Color("1e2430")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var bar = HBoxContainer.new()
	root.add_child(bar)
	bar.add_child(make_label("Name"))
	name_edit = LineEdit.new()
	name_edit.custom_minimum_size.x = 220
	name_edit.text_changed.connect(func (t): soundtrack.name = t)
	bar.add_child(name_edit)
	target_picker = OptionButton.new()
	for target in TARGETS: target_picker.add_item(target.label)
	target_picker.item_selected.connect(func (_i):
		check_file_name()
		list_saved())
	bar.add_child(target_picker)
	open_picker = OptionButton.new()
	open_picker.tooltip_text = "Open a soundtrack saved there"
	open_picker.item_selected.connect(func (i):
		if i == 0: return
		file_edit.text = open_picker.get_item_text(i)
		check_file_name()
		load_soundtrack())
	bar.add_child(open_picker)
	bar.add_child(make_label("File name"))
	file_edit = LineEdit.new()
	file_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	file_edit.placeholder_text = "default_soundtrack"
	file_edit.text_changed.connect(func (_t): check_file_name())
	bar.add_child(file_edit)
	bar.add_child(make_button("Load", load_soundtrack))
	bar.add_child(make_button("Save", save_soundtrack))
	pause_button = make_button("❚❚ Pause", toggle_pause)
	bar.add_child(pause_button)
	bar.add_child(make_button("■ Stop", stop_preview))

	file_warning = make_label("")
	file_warning.modulate = Color("ffcc66")
	root.add_child(file_warning)
	status = make_label("")
	status.modulate = Color("9fd3ff")
	root.add_child(status)

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

func rebuild() -> void:
	for child in list.get_children():
		child.queue_free()
	name_edit.text = soundtrack.name
	var group = ""
	for category in Soundtrack.categories():
		if category.group != group:
			group = category.group
			var header = make_label(group)
			header.add_theme_font_size_override("font_size", 26)
			header.modulate = Color("ffb600")
			list.add_child(header)
		list.add_child(build_category(category))

func build_category(category: Dictionary) -> Control:
	var panel = PanelContainer.new()
	var box = VBoxContainer.new()
	panel.add_child(box)
	var head = HBoxContainer.new()
	box.add_child(head)
	var title = make_label(category.label)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var key: StringName = category.key
	if !soundtrack.slots.has(key):
		soundtrack.slots[key] = []
	var tracks: Array = soundtrack.slots[key]
	if category.multiple || tracks.is_empty():
		head.add_child(make_button("+ Add track", func ():
			tracks.push_back(SoundtrackTrack.new())
			rebuild()
		))
	for track in tracks:
		box.add_child(build_track(category, tracks, track))
	if tracks.is_empty():
		var hint = make_label("Silent.")
		hint.modulate.a = 0.5
		box.add_child(hint)
	return panel

func build_track(category: Dictionary, tracks: Array, track: SoundtrackTrack) -> Control:
	var row = HFlowContainer.new()
	var pickers = {}
	for field in Soundtrack.KIND_FIELDS[category.kind]:
		var cell = HBoxContainer.new()
		cell.add_child(make_label(FIELD_LABELS[field]))
		var picker = OptionButton.new()
		picker.custom_minimum_size.x = 260
		picker.clip_text = true
		var empty_text = "(default)" if field in DEFAULTABLE else "(none)"
		picker.add_item(empty_text)
		for file in music_files:
			picker.add_item(file.get_file().get_basename())
		select_current(picker, track.get(field))
		picker.item_selected.connect(func (i):
			set_field(track, field, i)
			autofill(category, track, field)
			for other in pickers:
				select_current(pickers[other], track.get(other))
		)
		pickers[field] = picker
		cell.add_child(picker)
		cell.add_child(make_button("▶", func ():
			var stream = track.get(field)
			if stream != null:
				preview.stream = stream
				preview.stream_paused = false
				pause_button.text = "❚❚ Pause"
				preview.play()
		))
		row.add_child(cell)
	row.add_child(make_button("✕", func ():
		tracks.erase(track)
		rebuild()
	))
	return row

func select_current(picker: OptionButton, stream: AudioStream) -> void:
	var index = 0
	if stream != null:
		# Music baked into a user soundtrack remembers where it came from in its name.
		var path = stream.resource_path if !stream.resource_path.is_empty() else stream.resource_name
		index = music_files.find(path) + 1
	picker.select(index)

func set_field(track: SoundtrackTrack, field: String, index: int) -> void:
	track.set(field, null if index == 0 else load(music_files[index - 1]))

## Fills companion files that follow the naming convention, when the field is free:
## music.ogg -> music_might.ogg / music_rush.ogg, ambush.ogg -> ambush_intro.ogg.
func autofill(category: Dictionary, track: SoundtrackTrack, changed: String) -> void:
	var fields: Array = Soundtrack.KIND_FIELDS[category.kind]
	var companions = {}
	if changed == "stream": companions = {"might": "_might", "rush": "_rush"}
	elif changed == "ambush": companions = {"ambush_prelude": "_intro"}
	var source: AudioStream = track.get(changed)
	if source == null: return
	var base = source.resource_path.get_basename()
	var ext = source.resource_path.get_extension()
	for field in companions:
		var path = base + companions[field] + "." + ext
		if field in fields && track.get(field) == null && ResourceLoader.exists(path):
			track.set(field, load(path))

# ==============================================================================
# FILES
# ==============================================================================
## Fills the "Open…" list with the soundtracks saved in the picked place.
func list_saved() -> void:
	open_picker.clear()
	open_picker.add_item("Open…")
	var dir = get_target().dir
	for file in DirAccess.get_files_at(dir):
		file = file.trim_suffix(".remap")
		if file.get_extension() != "res": continue
		var resource = ResourceLoader.load(dir + file, "", ResourceLoader.CACHE_MODE_IGNORE) if !dir.begins_with("res://") || file.contains("soundtrack") else null
		if resource is Soundtrack: open_picker.add_item(file.get_basename())
	open_picker.select(0)

func get_target() -> Dictionary:
	return TARGETS[target_picker.selected]

## Full path for the typed file name in the picked place ("" if no name).
func get_path_for_name() -> String:
	var file_name = file_edit.text.strip_edges().get_basename().validate_filename()
	if file_name.is_empty(): return ""
	return "%s%s.%s" % [get_target().dir, file_name, get_target().ext]

func check_file_name() -> void:
	var path = get_path_for_name()
	if path.is_empty():
		file_warning.text = "Type a file name."
	elif ResourceLoader.exists(path) || FileAccess.file_exists(path):
		file_warning.text = "%s already exists: Load opens it, Save asks before overwriting." % path
	else:
		file_warning.text = "Will save as %s." % path
	if path.get_file().get_basename() != "default_soundtrack" && get_target().dir == "res://":
		file_warning.text += " (The game plays res://default_soundtrack.res.)"

func load_soundtrack() -> void:
	var path = get_path_for_name()
	soundtrack = null
	if !path.is_empty() && ResourceLoader.exists(path):
		soundtrack = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Soundtrack
	if soundtrack == null:
		soundtrack = Soundtrack.new()
		say("New soundtrack (nothing at %s yet)." % path)
	else:
		say("Loaded %s." % path)
	rebuild()

func save_soundtrack() -> void:
	var path = get_path_for_name()
	if path.is_empty():
		say("Type a file name first.")
		return
	if ResourceLoader.exists(path) || FileAccess.file_exists(path):
		ask_overwrite(path)
	else:
		write(path)

func ask_overwrite(path: String) -> void:
	if overwrite_dialog == null:
		overwrite_dialog = ConfirmationDialog.new()
		add_child(overwrite_dialog)
		overwrite_dialog.confirmed.connect(func (): write(overwrite_dialog.get_meta("path")))
	overwrite_dialog.set_meta("path", path)
	overwrite_dialog.dialog_text = "%s already exists. Overwrite it?" % path
	overwrite_dialog.popup_centered()

func write(path: String) -> void:
	prune()
	var err: Error
	if path.begins_with("user://"):
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		err = soundtrack.save_bundled(path)
	else:
		err = soundtrack.save_to(path)
	say("Saved %s." % path if err == OK else "Couldn't save %s (error %d)." % [path, err])
	list_saved()
	check_file_name()
	rebuild()

func toggle_pause() -> void:
	if preview.stream == null: return
	preview.stream_paused = !preview.stream_paused
	pause_button.text = "▶ Resume" if preview.stream_paused else "❚❚ Pause"

func stop_preview() -> void:
	preview.stop()
	preview.stream_paused = false
	pause_button.text = "❚❚ Pause"

## Drops empty tracks and slots so saved files stay tidy.
func prune() -> void:
	for key in soundtrack.slots.keys():
		var kept = soundtrack.slots[key].filter(func (t): return t != null && !t.is_empty())
		if kept.is_empty(): soundtrack.slots.erase(key)
		else: soundtrack.slots[key] = kept

# ==============================================================================
# HELPERS
# ==============================================================================
func say(text: String) -> void:
	status.text = text
	print("[SoundtrackEditor] ", text)

func make_label(text: String) -> Label:
	var label = Label.new()
	label.text = text
	return label

func make_button(text: String, callback: Callable) -> Button:
	var button = Button.new()
	button.text = text
	button.pressed.connect(callback)
	return button
