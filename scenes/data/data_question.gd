extends Control

signal question_alt_changed

@export var question_packed_scene: PackedScene
@export var saved_question_packed_scene: PackedScene
var subject_id: int
var title = "Default Subject"
var question = Question.new()
var subject: Subject
@export var silence = false
# Off when opened just to edit one question (e.g. from a quiz): skips listing the whole subject.
@export var load_saved_questions = true

# Saved questions list: every file gets a placeholder row right away (a few per frame, so the
# count is right at once and nothing stalls), then the files load in the background through
# ResourceLoader's own worker threads, a handful at a time, and fill their rows as they arrive.
const ROW_BUDGET_USEC = 4000
const MAX_LOADS_IN_FLIGHT = 8
var rows_to_create: Array = [] # file paths still without a row, newest first
var load_queue: Array = []     # file paths with a placeholder row, not requested yet
var loading: Array = []        # file paths requested, waiting on ResourceLoader
var expected_total:= 0

## Gap + Open: ties the blanks in the question text to the answer rows.
var gap_link: GapLink

const TYPES = "Items/ScrollData/Data/Types/M/VBoxContainer/Types/"
const PARAMETERS = "Items/ScrollData/Data/Types/M/VBoxContainer/Parameters/"
## Question flag -> its toggle button.
const TYPE_BUTTONS = {"is_open": "Open", "is_choice": "Choice", "is_connect": "Match",
	"is_table": "Table", "is_label": "Label", "is_schema": "Label2"}
const PARAMETER_BUTTONS = {"is_order": "Ordered", "is_strict": "Strict", "is_gap": "Gap",
	"is_shuffle": "Shuffle", "is_multichoice": "Multichoice", "is_unit": "Unit"}
const UNIT_ICON = preload("res://graphics/icons/unit.svg")

func _ready() -> void:
	add_unit_button() # Before anything refreshes the parameter toggles.
	question.subject_id = subject_id
	subject = Main.data.get_subject(subject_id)
	$SubjectBar/Title.text = title
	_on_add_question_alt_pressed()
	gap_link = GapLink.new()
	add_child(gap_link)
	gap_link.bind($Items/ScrollData/Data/Question/Texts.get_child(0).get_node("Text"), $Items/ScrollData/Data/Opens)
	$Items/ScrollData/Data/Types/M/VBoxContainer/Types/Open.button_pressed = true
	_on_open_pressed()
	get_node(PARAMETERS + "Multichoice/HBoxContainer/Label").text = "Multichoice"
	get_node(PARAMETERS + "Multichoice/HBoxContainer/ImgTexture").texture = get_node(TYPES + "Choice/HBoxContainer/ImgTexture").texture
	refresh_sections()
	change_level(question.level)
	$Items/ScrollData/Data/ParentsContainer/ParentsFlow.parents_changed.connect(refresh_parent_marks)
	$Items/ScrollData/Data/ParentsContainer/ParentsFlow.parent_selected.connect(reveal_question)
	add_media_button()
	if load_saved_questions:
		set_container()
	else:
		set_process(false)
	
	if silence:
		$BGM.stop()
		$MightBGM.stop()
		if has_node("Momentum"): $Momentum.affects_music = false
	else:
		Soundtrack.play(&"data_question", $BGM, $MightBGM)
		# No might track: keep the main track at full volume instead of fading into silence.
		if $MightBGM.stream == null && has_node("Momentum"): $Momentum.affects_music = false

# Feeds the hidden momentum meter (see momentum.gd). No-op if the Momentum node is removed.
func gain_momentum(kind: StringName) -> void:
	var momentum = get_node_or_null("Momentum")
	if momentum != null: momentum.add(kind)

func _on_reset_pressed() -> void:
	$Items/ScrollData/Data/Question/Texts.get_children().map(func (child): child.reset())
	$Items/ScrollData/Data/Question/Texts.get_child(0).get_focus()
	$Items/ScrollData/Data/Opens.reset(true)
	reset_type_inputs()
	
	$Items/ScrollData/Data/ParentsContainer/ParentsFlow.reset()
	$Items/ScrollData/Data/TagsContainer/TagsFlow.reset()
	question.id = 0
	refresh_submit_label()
	question.mediaset_id = 0 # Reset clears everything, kept media included.
	refresh_media_preview()
	question.created_at = 0
	question.level_history = {}
	question.alt_stats = {}

func set_container() -> void:
	var dir_path = question.get_subject().get_dir_path()
	var files = Array(DirAccess.get_files_at(dir_path)).filter(func (file: String): return file.ends_with(".tres"))
	files.reverse() # Newest first, so rows can be appended in display order.
	rows_to_create = files.map(func (file): return dir_path + "/" + file)
	expected_total = files.size()
	update_amount()
	set_process(true)

func _process(_delta: float) -> void:
	var container_node = $QuestionsScroll/QuestionsContainer
	var start = Time.get_ticks_usec()
	var search_text: String = $Search/Elements/SearchBar.text.strip_edges()

	# 1. Placeholder rows. A row may already exist if that question was saved meanwhile.
	while !rows_to_create.is_empty() && Time.get_ticks_usec() - start < ROW_BUDGET_USEC:
		var path: String = rows_to_create.pop_front()
		var file_id = int(path.get_file().get_basename())
		if container_node.has_node(str(file_id)): continue
		var row = make_row(file_id)
		row.set_placeholder()
		row.visible = search_text.is_empty()
		container_node.add_child(row)
		load_queue.push_back(path)

	# 2. Keep a few loads going.
	while loading.size() < MAX_LOADS_IN_FLIGHT && !load_queue.is_empty():
		var path: String = load_queue.pop_front()
		if ResourceLoader.load_threaded_request(path) == OK: loading.push_back(path)

	# 3. Fill the rows whose file finished loading.
	for path in loading.duplicate():
		var status = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		loading.erase(path)
		var row = container_node.get_node_or_null(str(int(path.get_file().get_basename())))
		var saved_question: Question = ResourceLoader.load_threaded_get(path) as Question \
			if status == ResourceLoader.THREAD_LOAD_LOADED else null
		if row == null: continue # Deleted while loading.
		if saved_question == null:
			row.queue_free() # Unreadable file: drop its placeholder.
			continue
		fill_row(row, saved_question)
		if !search_text.is_empty(): row.visible = row.get_text().containsn(search_text)

	update_amount()
	if rows_to_create.is_empty() && load_queue.is_empty() && loading.is_empty():
		set_process(false)

func _exit_tree() -> void:
	# Collect what is still loading so ResourceLoader can let go of it.
	for path in loading: ResourceLoader.load_threaded_get(path)
	loading.clear()

func update_amount() -> void:
	var count = $QuestionsScroll/QuestionsContainer.get_child_count()
	if !rows_to_create.is_empty(): count = maxi(count, expected_total)
	$SubjectBar/AmountBar/Amount.text = str(count).lpad(2, '0')

func make_row(row_id: int) -> Node:
	var row = saved_question_packed_scene.instantiate()
	row.parent_pressed.connect(on_parent_pressed)
	row.edit_pressed.connect(on_edit_pressed)
	row.delete_pressed.connect(on_grid_delete_pressed)
	row.reset_pressed.connect(on_reset_pressed)
	row.name = str(row_id)
	row.id = row_id
	return row

func fill_row(row: Node, saved_question: Question) -> void:
	row.set_text(saved_question.display_text(0))
	row.set_level(saved_question.experience_level)
	row.set_difficulty(saved_question.level)
	row.set_is_parent($Items/ScrollData/Data/ParentsContainer/ParentsFlow.fetch().has(saved_question.id))

func make_question_row(saved_question: Question) -> Node:
	var row = make_row(saved_question.id)
	fill_row(row, saved_question)
	return row

## Marks the listed questions that are parents of the one being created/edited.
func refresh_parent_marks() -> void:
	if !load_saved_questions: return
	var parents = $Items/ScrollData/Data/ParentsContainer/ParentsFlow.fetch()
	for row in $QuestionsScroll/QuestionsContainer.get_children():
		row.set_is_parent(parents.has(row.id))

# For a single question that was just saved or reset: update its row, or add it on top.
func add_question_to_container(saved_question: Question) -> void:
	if !load_saved_questions: return
	var container_node = $QuestionsScroll/QuestionsContainer
	var row = container_node.get_node_or_null(str(saved_question.id))
	if row == null:
		row = make_question_row(saved_question)
		container_node.add_child(row)
	else:
		fill_row(row, saved_question)
	container_node.move_child(row, 0)
	update_amount()

func _on_add_question_alt_pressed() -> void:
	# Gap + Open writes the blanks into the question's one text: no alternative texts.
	if gap_open() && $Items/ScrollData/Data/Question/Texts.get_child_count() >= 1:
		flash(get_node(PARAMETERS + "Gap"))
		return
	var q_scene = question_packed_scene.instantiate()
	$Items/ScrollData/Data/Question/Texts.add_child(q_scene)
	question_alt_changed.emit($Items/ScrollData/Data/Question/Texts.get_child_count() + 1)
	question_alt_changed.connect(q_scene.refresh)
	q_scene.delete_pressed.connect(_on_question_delete_pressed)
	
func _on_question_delete_pressed() -> void:
	print("Alt changed")
	question_alt_changed.emit($Items/ScrollData/Data/Question/Texts.get_child_count() - 1)

## Open and Choice can be combined; every other type stands alone.
const COMBINABLE_TYPES = ["is_open", "is_choice"]

func types_compatible(a: String, b: String) -> bool:
	return a == b || (a in COMBINABLE_TYPES && b in COMBINABLE_TYPES)

func set_type(flag: String, on: bool) -> void:
	question.set(flag, on)
	get_node(TYPES + TYPE_BUTTONS[flag]).set_pressed_no_signal(on)

# A question always keeps at least one type: turning off the last one is undone.
# Turning a type on turns off every type it can't be combined with.
func toggle_type(flag: String) -> void:
	if question.get_types().size() == 1 && question.get(flag):
		set_type(flag, true)
		return
	var on = !question.get(flag)
	# Gap + Open can't also be Choice.
	if on && flag == "is_choice" && gap_open():
		set_type(flag, false)
		flash(get_node(PARAMETERS + "Gap"))
		return
	if on:
		for other in TYPE_BUTTONS:
			if !types_compatible(flag, other): set_type(other, false)
	set_type(flag, on)
	refresh_sections()
	refresh_gap_link()

func refresh_sections() -> void:
	$Items/ScrollData/Data/Opens.visible = question.is_open || question.is_choice
	$Items/ScrollData/Data/Choices.visible = question.is_choice
	$Items/ScrollData/Data/Match.visible = question.is_connect
	$Items/ScrollData/Data/Table.visible = question.is_table
	$Items/ScrollData/Data/Label.visible = question.is_label
	$Items/ScrollData/Data/Schema.visible = question.is_schema
	# Parameters only show for the types they affect. Hidden ones keep their value.
	get_node(PARAMETERS + "Ordered").visible = question.is_open
	get_node(PARAMETERS + "Gap").visible = question.is_open || question.is_table
	get_node(PARAMETERS + "Shuffle").visible = question.is_table || question.is_connect
	# Unit only matters where answers are made of parts: V/F alternatives, open table cells.
	get_node(PARAMETERS + "Unit").visible = question.is_choice || question.is_table
	# Any number of alternatives can always be circled (see Question.allows_many_choices), so
	# there's nothing to turn on: the question's text says how many, if it wants.
	get_node(PARAMETERS + "Multichoice").visible = false
	get_node(PARAMETERS + "Strict").tooltip_text = "Case-sensitive answers." + \
		("\nChoice: every option must be marked true or false." if question.is_choice else "")
	refresh_multichoice()

## Multichoice can be turned on by hand, and is forced on while Choice has more than one answer.
func is_multichoice_forced() -> bool:
	return $Items/ScrollData/Data/Opens.row_count() > 1

func refresh_multichoice() -> void:
	get_node(PARAMETERS + "Multichoice").set_pressed_no_signal(question.is_multichoice || is_multichoice_forced())

func _on_multichoice_pressed() -> void:
	question.is_multichoice = !question.is_multichoice
	refresh_multichoice()

func _on_open_pressed() -> void:
	toggle_type("is_open")

func _on_choice_pressed() -> void:
	toggle_type("is_choice")

func _on_match_pressed() -> void:
	toggle_type("is_connect")

func _on_table_pressed() -> void:
	toggle_type("is_table")

func _on_label_pressed() -> void:
	toggle_type("is_label")

func _on_schema_pressed() -> void:
	toggle_type("is_schema")

## Loads types and parameters from a saved question onto the toggles.
func apply_flags(from: Question) -> void:
	for flag in TYPE_BUTTONS:
		question.set(flag, from.get(flag))
		get_node(TYPES + TYPE_BUTTONS[flag]).set_pressed_no_signal(from.get(flag))
	# Older questions may mix incompatible types: keep the first one and what combines with it.
	var kept = ""
	for flag in TYPE_BUTTONS:
		if !question.get(flag): continue
		if kept == "": kept = flag
		elif !types_compatible(kept, flag): set_type(flag, false)
	if kept == "":
		set_type("is_open", true)
	for flag in PARAMETER_BUTTONS:
		question.set(flag, from.get(flag))
		get_node(PARAMETERS + PARAMETER_BUTTONS[flag]).set_pressed_no_signal(from.get(flag))
	refresh_sections() # Also re-applies the forced Multichoice state.

func reset_type_inputs() -> void:
	$Items/ScrollData/Data/Choices.reset(true)
	$Items/ScrollData/Data/Match.reset()
	$Items/ScrollData/Data/Table.reset()
	$Items/ScrollData/Data/Label.reset()
	$Items/ScrollData/Data/Schema.set_data([])
	question.label_mediaset_id = 0

func _on_ordered_pressed() -> void:
	question.is_order = !question.is_order

func _on_strict_pressed() -> void:
	question.is_strict = !question.is_strict

func _on_gap_pressed() -> void:
	var on = !question.is_gap
	if on && question.is_open:
		# Gap + Open: blanks in one question text. Not with Choice, nor alternative texts.
		var clashes: Array = []
		if question.is_choice: clashes.push_back(get_node(TYPES + "Choice"))
		var texts = $Items/ScrollData/Data/Question/Texts
		if texts.get_child_count() > 1: clashes.push_back(texts)
		if !clashes.is_empty():
			get_node(PARAMETERS + "Gap").set_pressed_no_signal(false)
			for node in clashes: flash(node)
			return
	question.is_gap = on
	refresh_gap_link()

func gap_open() -> bool:
	return question.is_gap && question.is_open

func refresh_gap_link() -> void:
	if gap_link == null: return
	if gap_open(): gap_link.activate()
	else: gap_link.deactivate()

## Blinks a control red twice: "this is why that didn't happen".
func flash(node: CanvasItem) -> void:
	var tween = create_tween()
	for i in 2:
		tween.tween_property(node, "modulate", Color(1, 0.25, 0.25), 0.12)
		tween.tween_property(node, "modulate", Color.WHITE, 0.18)

func _on_shuffle_pressed() -> void:
	question.is_shuffle = !question.is_shuffle

## The Unit toggle, made from Shuffle's (so it looks right in every editor scene: desktop,
## phone, Desktop Next), with its own icon and no signals copied.
func add_unit_button() -> void:
	if has_node(PARAMETERS + "Unit"): return
	var shuffle: Control = get_node(PARAMETERS + "Shuffle")
	var unit: Button = shuffle.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS | Node.DUPLICATE_USE_INSTANTIATION)
	unit.name = "Unit"
	unit.button_pressed = question.is_unit
	unit.tooltip_text = "Choice (V/F) and Table: every V/F or cell is still corrected on its own, but the " + \
		"question counts as one whole — get them all right, or it's wrong.\nOff: each one earns its own share."
	unit.get_node("HBoxContainer/Label").text = "Unit"
	unit.get_node("HBoxContainer/ImgTexture").texture = UNIT_ICON
	unit.pressed.connect(_on_unit_pressed)
	shuffle.add_sibling(unit)

func _on_unit_pressed() -> void:
	question.is_unit = !question.is_unit

func fetch_question_texts() -> PackedStringArray:
	var strings = $Items/ScrollData/Data/Question/Texts.get_children().map(func (question_row):
		return question_row.fetch()
	)
	return PackedStringArray(strings)

func _on_increase_level_pressed() -> void:
	change_level([1, 2, 3, 4, 1][question.level])

func change_level(to: int) -> void:
	question.level = to
	var tar = $Items/ScrollData/Data/Question/GloballyRelevant/IncreaseLevel/Elements/Text
	var texts = ['Beginner Level', 'Advanced Level', 'Dissertation', 'Master Level']
	tar.text = texts[to - 1]
	LevelStyle.apply($Items, to)

func _on_add_tag_button_pressed() -> void:
	var text: String = $Items/ScrollData/Data/Tag/Text.text.strip_edges()
	$Items/ScrollData/Data/TagsContainer/TagsFlow.add_tag(text)
	$Items/ScrollData/Data/Tag/Text.text = ""

func on_parent_pressed(id: int) -> void:
	$Items/ScrollData/Data/ParentsContainer/ParentsFlow.add_parent(id)

func on_grid_delete_pressed(id: int) -> void:
	gain_momentum(&"delete_question")
	var subj = question.get_subject()
	var erased = subj.get_question(id)
	if erased != null:
		Main.queue_experience(subj.id, -erased.experience_level, -15)
		Mediaset.update_users(erased, erased.get_media_uses(), true)
	subj.erase_question(id)
	subj.touch()
	subj.save()

func on_reset_pressed(id: int) -> void:
	var to_reset = question.get_subject().get_question(id)
	to_reset.set_experience_level(1)
	to_reset.save(false)
	add_question_to_container(to_reset)
	
func on_edit_pressed(id: int) -> void:
	var to_edit = question.get_subject().get_question(id)
	# Unlinked while the fields are filled; linked again below if it's a Gap + Open question.
	gap_link.active = false
	gap_link.gaps = []
	# Match the number of question alts. Extra rows are taken out of the tree right away:
	# a queue_free'd row would still sit there this frame and get the next question's text.
	var texts_node = $Items/ScrollData/Data/Question/Texts
	var wanted = maxi(to_edit.question.size(), 1)
	while texts_node.get_child_count() > wanted:
		var extra = texts_node.get_child(-1)
		texts_node.remove_child(extra)
		extra.queue_free()
	while texts_node.get_child_count() < wanted:
		_on_add_question_alt_pressed()
	question_alt_changed.emit(wanted)
	for i in range(wanted):
		texts_node.get_child(i).set_text(to_edit.question[i] if i < to_edit.question.size() else "")

	$Items/ScrollData/Data/Opens.replicate(to_edit.answer)
	$Items/ScrollData/Data/Choices.replicate(to_edit.choices)
	$Items/ScrollData/Data/Match.replicate(to_edit.match_a, to_edit.match_b)
	$Items/ScrollData/Data/Table.replicate(to_edit.columns)
	$Items/ScrollData/Data/Label.replicate(to_edit.labels, to_edit.get_label_texture())
	$Items/ScrollData/Data/Schema.set_data(to_edit.schema)
	question.mediaset_id = to_edit.mediaset_id
	refresh_media_preview()
	question.label_mediaset_id = to_edit.label_mediaset_id
	apply_flags(to_edit)
	if to_edit.is_gap_open():
		gap_link.load_template(to_edit.question[0])
	else:
		gap_link.deactivate()
	
	$Items/ScrollData/Data/ParentsContainer/ParentsFlow.replicate(to_edit.parents)
	$Items/ScrollData/Data/TagsContainer/TagsFlow.replicate(to_edit.tags)
	question.id = id
	refresh_submit_label()
	question.experience_level = to_edit.experience_level
	question.hits = to_edit.hits
	question.misses = to_edit.misses
	question.hit_streak = to_edit.hit_streak
	question.miss_streak	 = to_edit.miss_streak	
	# Level history carries over an edit; which alternatives were learned doesn't (they may have changed).
	question.level_history = to_edit.level_history.duplicate(true)
	question.alt_stats = {}
	question.created_at = to_edit.created_at
	question.last_time_leveled = to_edit.last_time_leveled
	change_level(to_edit.level)

func fetch_data() -> void:
	question.question = $Items/ScrollData/Data/Question/Texts.get_children().map(func (question_row): return question_row.fetch())
	question.last_time_edited = Time.get_unix_time_from_system()
	if question.created_at == 0 || !subject.has_question(question.id):
		question.created_at = question.last_time_edited
	question.answer = $Items/ScrollData/Data/Opens.fetch()
	if gap_link.active:
		question.question = PackedStringArray([gap_link.template()])
		question.answer = gap_link.answers()
	question.choices = $Items/ScrollData/Data/Choices.fetch()
	question.columns = $Items/ScrollData/Data/Table.fetch()
	var matches = $Items/ScrollData/Data/Match.fetch()
	question.match_a = matches["a"]
	question.match_b = matches["b"]
	question.labels = $Items/ScrollData/Data/Label.fetch()
	question.label_mediaset_id = Mediaset.store_single(question.label_mediaset_id, $Items/ScrollData/Data/Label.get_texture())
	question.schema = $Items/ScrollData/Data/Schema.get_data()
	
	question.tags = $Items/ScrollData/Data/TagsContainer/TagsFlow.fetch()
	question.parents = $Items/ScrollData/Data/ParentsContainer/ParentsFlow.fetch()

func play_submit_edit_voice() -> void:
	if question.get_subject().has_question(question.id):
		$Voice.random_play("questions_edit", 1.0)
	else:
		if DirAccess.dir_exists_absolute("res://audio/voice/questions_" + str(question.get_subject().size())):
			$Voice.random_play("questions_" + str(question.get_subject().size()), 1.0)
		else:
			$Voice.random_play("questions_new", 1.0)

func _on_submit_pressed() -> void:
	gain_momentum(&"edit_question" if subject.has_question(question.id) else &"new_question")
	play_submit_edit_voice()
	fetch_data()
	var media_before = subject.get_question(question.id).get_media_uses() if subject.has_question(question.id) else {}
	# Save or Edit Question. Also edit the Subject's last time saved variable.
	if subject.has_question(question.id):
		question.save()
	else:
		question.create()
		Main.queue_experience(subject.id, question.experience_level, 15)

	# The media remembers the first question it was attached to (for the media library).
	var media = Question.load_mediaset(question.mediaset_id)
	if media != null: media.set_owner_question(question)
	Mediaset.update_users(question, media_before)
	subject.touch()
	subject.save()
	add_question_to_container(question)
	$SFX.play_file("submit")
	gap_link.forget()
	$Items/ScrollData/Data/Question/Texts.get_children().map(func (child): child.reset())
	$Items/ScrollData/Data/Question/Texts.get_child(0).get_focus()
	$Items/ScrollData/Data/Question/Image.texture = null
	$Items/ScrollData/Data/Opens.reset()
	reset_type_inputs()
	question.id = 0
	refresh_submit_label()
	# "Use from last question": the next question keeps this one's media.
	if !Main.data.reuse_question_media: question.mediaset_id = 0
	refresh_media_preview()
	question.hits = 0
	question.misses = 0
	question.hit_streak = 0
	question.miss_streak = 0
	question.experience_level = 1
	question.level_history = {}
	question.alt_stats = {}
	question.created_at = 0

## The submit button says what it will do: "Edit!" on a question being edited, else "Create!".
func refresh_submit_label() -> void:
	var label = get_node_or_null("Items/ScrollData/Data/Submit/HBoxContainer/Label")
	if label == null: return
	var editing = question.id != 0 && subject != null && subject.has_question(question.id)
	label.text = "Edit!" if editing else "Create!"

func _on_close_pressed() -> void:
	queue_free()

# ==============================================================================
# QUESTION MEDIA — shown above the question in quizzes. One mediaset per question; it can be
# reused from the media library so the same file isn't stored twice.
# ==============================================================================
const PREVIEW_HEIGHT = 200.0
var media_button: Button
var media_note: Label
## "Use from last question": a pill that, when on, keeps the media for the next question.
var reuse_button: Button

func add_media_button() -> void:
	# Editing someone else's subject (as its maintainer): new media can't go into their library.
	if subject != null && subject.is_shared_copy():
		var note = Label.new()
		note.text = "Editing %s's subject: changes go to their copy. Media can't be changed here." % (subject.cloud_owner_name if !subject.cloud_owner_name.is_empty() else "another learner")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_color_override("font_color", UI.MUTED)
		$Items/ScrollData/Data/Question.add_child(note)
		$Items/ScrollData/Data/Question.move_child(note, 0)
		media_button = Button.new() # kept off-screen so the rest of the editor works unchanged
		media_note = Label.new()
		return
	media_button = Button.new()
	media_button.text = "🖼 Media"
	media_button.focus_mode = Control.FOCUS_NONE
	media_button.tooltip_text = "Image, sound or video shown above the question"
	media_button.pressed.connect(open_media_modal)
	var row = $Items/ScrollData/Data/Question/GloballyRelevant
	row.add_child(media_button)
	row.move_child(media_button, $Items/ScrollData/Data/Question/GloballyRelevant/IncreaseLevel.get_index())
	if subject != null:
		var settings_button = Button.new()
		settings_button.text = "⚙ Subject"
		settings_button.focus_mode = Control.FOCUS_NONE
		settings_button.tooltip_text = "This subject's settings: negative grading, synonyms"
		settings_button.pressed.connect(func (): SubjectSettings.open(self, subject))
		row.add_child(settings_button)
		row.move_child(settings_button, media_button.get_index() + 1)
	reuse_button = Button.new()
	reuse_button.toggle_mode = true
	reuse_button.focus_mode = Control.FOCUS_NONE
	reuse_button.button_pressed = Main.data.reuse_question_media
	reuse_button.tooltip_text = "Use from last question: new questions keep the media of the one you just saved"
	reuse_button.toggled.connect(func (on: bool):
		Main.data.reuse_question_media = on
		Main.data.save()
		refresh_reuse_badge()
		reuse_button.pivot_offset = reuse_button.size / 2.0
		reuse_button.scale = Vector2.ONE * 0.9
		create_tween().tween_property(reuse_button, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	row.add_child(reuse_button)
	row.move_child(reuse_button, media_button.get_index() + 1)
	refresh_reuse_badge()
	media_note = Label.new()
	media_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	media_note.hide()
	var question_box = $Items/ScrollData/Data/Question
	question_box.add_child(media_note)
	question_box.move_child(media_note, $Items/ScrollData/Data/Question/Image.get_index() + 1)

func refresh_media_preview() -> void:
	var media = Question.load_mediaset(question.mediaset_id)
	var image_node: TextureRect = $Items/ScrollData/Data/Question/Image
	image_node.texture = media.images[0] if media != null && !media.images.is_empty() else null
	# A preview: never taller than PREVIEW_HEIGHT, never bigger than the image itself.
	image_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var texture = image_node.texture
	image_node.custom_minimum_size.y = 0.0 if texture == null else minf(PREVIEW_HEIGHT, texture.get_height())
	if media_note == null: return
	var kind = media.get_kind() if media != null else "empty"
	media_note.visible = kind in ["sound", "video"]
	media_note.text = "%s attached (#%d)" % ["♪ Sound" if kind == "sound" else "▶ Video", question.mediaset_id]
	media_button.text = "🖼 Media ✓" if media != null else "🖼 Media"

## The badge: a filled pill with a sync arrow while on (like a Bootstrap badge), a faint arrow when off.
func refresh_reuse_badge() -> void:
	if reuse_button == null: return
	var on = reuse_button.button_pressed
	reuse_button.text = "⟳ Same media" if on else "⟳"
	var tint = UI.PRIMARY
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var style = StyleBoxFlat.new()
		style.set_corner_radius_all(40)
		style.content_margin_left = 12 if on else 8
		style.content_margin_right = 12 if on else 8
		style.content_margin_top = 3
		style.content_margin_bottom = 3
		style.bg_color = tint if on else Color(tint, 0.0 if state == "normal" else 0.12)
		if !on:
			style.border_color = Color(tint, 0.45)
			style.set_border_width_all(1)
		if state == "hover" && on: style.bg_color = tint.lightened(0.1)
		reuse_button.add_theme_stylebox_override(state, style)
	var text_color = Color.WHITE if on else tint
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		reuse_button.add_theme_color_override(c, text_color)

func open_media_modal() -> void:
	MediaPicker.open(self, question.mediaset_id, ["image", "sound", "video"], set_question_media, "Question Media")

func set_question_media(media_id: int) -> void:
	question.mediaset_id = media_id
	refresh_media_preview()



## A parent chip was clicked: its question is shown (even if the search hid it), scrolled to
## and flashed in the list.
func reveal_question(id: int) -> void:
	var row = $QuestionsScroll/QuestionsContainer.get_node_or_null(str(id))
	if row == null: return
	row.show()
	await get_tree().process_frame
	await get_tree().process_frame
	if !is_instance_valid(row): return
	var scroll: ScrollContainer = $QuestionsScroll
	var target = row.global_position.y - scroll.get_child(0).global_position.y - 40.0
	var tween = create_tween()
	tween.tween_property(scroll, "scroll_vertical", int(maxf(target, 0.0)), 0.4).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	await tween.finished
	var glow = create_tween()
	for i in 2:
		glow.tween_property(row, "modulate", Color(0.55, 0.78, 1.0), 0.18)
		glow.tween_property(row, "modulate", Color.WHITE, 0.3)

func _on_search_bar_text_changed(new_text: String) -> void:
	for question_query in $QuestionsScroll/QuestionsContainer.get_children():
		if new_text.strip_edges() == '':
			question_query.show()
		else:
			var target_title: String = question_query.get_text()
			if !target_title.containsn(new_text):
				question_query.hide()
			else:
				question_query.show()
