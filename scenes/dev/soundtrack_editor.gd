extends Control

## Dev-only tool: run this scene directly (F6) to build a Soundtrack and save it into the
## project (res://) or the user's soundtrack folder (user://soundtracks). Either way the music
## is baked into the file. Always a .res. Any saved soundtrack can be opened again for editing.
## Nothing in the game links here. The layout is in the scene; the list repeats its Templates for
## each of Soundtrack.categories(), so a new category shows up without touching this file.

## Folders scanned for music files.
const MUSIC_DIRS = ["res://audio/tracks"]
const FIELD_LABELS = {"stream": "Track", "might": "Might", "rush": "Rush",
	"ambush_prelude": "Ambush prelude", "ambush": "Ambush loop"}
## Fields where "nothing picked" means "use the soundtrack's default" rather than silence.
const DEFAULTABLE = ["rush", "ambush_prelude", "ambush"]

## Where a soundtrack can be saved, in the order of TargetPicker's items: folder, extension.
const TARGETS = [
	{dir = "res://", ext = "res"},
	{dir = "user://soundtracks/", ext = "res"},
	{dir = "user://", ext = "res"},
]
const BAR = "Margin/Root/Bar/"

var soundtrack: Soundtrack
var music_files: PackedStringArray = []

func _ready() -> void:
	Main.wipe_out()
	music_files = scan_music()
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
# LAYOUT — the bar and list live in the scene; categories, tracks and fields are copies of the
# hidden nodes under Templates, one per entry in Soundtrack.categories().
# ==============================================================================
func _on_name_changed(text: String) -> void:
	soundtrack.name = text

func _on_target_selected(_index: int) -> void:
	check_file_name()
	list_saved()

func _on_open_selected(index: int) -> void:
	if index == 0: return
	$Margin/Root/Bar/FileEdit.text = $Margin/Root/Bar/OpenPicker.get_item_text(index)
	check_file_name()
	load_soundtrack()

func _on_file_name_changed(_text: String) -> void:
	check_file_name()

func template(node_name: String) -> Control:
	var copy: Control = $Templates.get_node(node_name).duplicate()
	copy.show()
	return copy

func rebuild() -> void:
	for child in $Margin/Root/Scroll/List.get_children():
		child.queue_free()
	$Margin/Root/Bar/NameEdit.text = soundtrack.name
	var group = ""
	for category in Soundtrack.categories():
		if category.group != group:
			group = category.group
			var header: Label = template("GroupHeader")
			header.text = group
			$Margin/Root/Scroll/List.add_child(header)
		$Margin/Root/Scroll/List.add_child(build_category(category))

func build_category(category: Dictionary) -> Control:
	var panel = template("Category")
	var box: VBoxContainer = panel.get_node("Box")
	box.get_node("Head/Title").text = category.label
	var key: StringName = category.key
	if !soundtrack.slots.has(key):
		soundtrack.slots[key] = []
	var tracks: Array = soundtrack.slots[key]
	var add: Button = box.get_node("Head/Add")
	add.visible = category.multiple || tracks.is_empty()
	add.pressed.connect(func ():
		tracks.push_back(SoundtrackTrack.new())
		rebuild())
	box.get_node("Silent").visible = tracks.is_empty()
	for track in tracks:
		box.add_child(build_track(category, tracks, track))
	return panel

func build_track(category: Dictionary, tracks: Array, track: SoundtrackTrack) -> Control:
	var row = template("Track")
	var remove: Button = row.get_node("Remove")
	remove.pressed.connect(func ():
		tracks.erase(track)
		rebuild())
	var pickers = {}
	for field in Soundtrack.KIND_FIELDS[category.kind]:
		var cell = template("Field")
		cell.get_node("Label").text = FIELD_LABELS[field]
		var picker: OptionButton = cell.get_node("Picker")
		picker.add_item("(default)" if field in DEFAULTABLE else "(none)")
		for file in music_files:
			picker.add_item(file.get_file().get_basename())
		select_current(picker, track.get(field))
		picker.item_selected.connect(func (i):
			set_field(track, field, i)
			autofill(category, track, field)
			for other in pickers:
				select_current(pickers[other], track.get(other)))
		pickers[field] = picker
		cell.get_node("Play").pressed.connect(func (): preview(track.get(field)))
		row.add_child(cell)
	# The ✕ stays last.
	row.move_child(remove, -1)
	return row

func preview(stream: AudioStream) -> void:
	if stream == null: return
	$Preview.stream = stream
	$Preview.stream_paused = false
	$Margin/Root/Bar/Pause.text = "❚❚ Pause"
	$Preview.play()

func select_current(picker: OptionButton, stream: AudioStream) -> void:
	var index = 0
	if stream != null:
		# Music baked into a user soundtrack remembers where it came from in its name.
		index = music_files.find(Soundtrack.source_path(stream)) + 1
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
	var base = Soundtrack.source_path(source).get_basename()
	var ext = Soundtrack.source_path(source).get_extension()
	for field in companions:
		var path = base + companions[field] + "." + ext
		if field in fields && track.get(field) == null && ResourceLoader.exists(path):
			track.set(field, load(path))

# ==============================================================================
# FILES
# ==============================================================================
## Fills the "Open…" list with the soundtracks saved in the picked place.
func list_saved() -> void:
	var open_picker: OptionButton = $Margin/Root/Bar/OpenPicker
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
	return TARGETS[$Margin/Root/Bar/TargetPicker.selected]

## Full path for the typed file name in the picked place ("" if no name).
func get_path_for_name() -> String:
	var file_name = $Margin/Root/Bar/FileEdit.text.strip_edges().get_basename().validate_filename()
	if file_name.is_empty(): return ""
	return "%s%s.%s" % [get_target().dir, file_name, get_target().ext]

func check_file_name() -> void:
	var path = get_path_for_name()
	var file_warning: Label = $Margin/Root/FileWarning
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
	$OverwriteDialog.set_meta("path", path)
	$OverwriteDialog.dialog_text = "%s already exists. Overwrite it?" % path
	$OverwriteDialog.popup_centered()

func _on_overwrite_confirmed() -> void:
	write($OverwriteDialog.get_meta("path"))

func write(path: String) -> void:
	prune()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err = soundtrack.save_bundled(path)
	say("Saved %s." % path if err == OK else "Couldn't save %s (error %d)." % [path, err])
	list_saved()
	check_file_name()
	rebuild()

func toggle_pause() -> void:
	if $Preview.stream == null: return
	$Preview.stream_paused = !$Preview.stream_paused
	$Margin/Root/Bar/Pause.text = "▶ Resume" if $Preview.stream_paused else "❚❚ Pause"

func stop_preview() -> void:
	$Preview.stop()
	$Preview.stream_paused = false
	$Margin/Root/Bar/Pause.text = "❚❚ Pause"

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
	$Margin/Root/Status.text = text
	print("[SoundtrackEditor] ", text)
