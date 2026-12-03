extends Control

## Sync: what goes up to the cloud and what comes down — whole subjects or single questions.
##
## Left, "On this device": your subjects; open one to pick single questions. Right, "In the
## cloud": your online library, and subjects other learners share with you (download only).
## Each question says how it compares with its other copy (see SyncCompare): new, changed,
## progress only, synced — or "! check" when the two barely look alike.
##
## Before sending, the server's limits for this account are checked (GET /api/account): media
## that won't fit (too big, videos not allowed, storage full) can be left out — it stays on this
## device and works as before. Everything else goes one item at a time, with a progress bar.
##
## Subjects and questions keep their own saving logic (absorb_dictionary / get_dictionary).
## The same script runs the PC and the phone layout; everything is built in code inside $Content.

const LOCAL_DEV = Cloud.LOCAL_SERVER

var server_picker: OptionButton
var account_box: HBoxContainer
var local_tree: Tree
var cloud_tree: Tree
var log_box: VBoxContainer
var progress: ProgressBar
var busy:= false
var buttons: Array[Button] = []

## Cloud state, once fetched.
var account: Dictionary = {} # GET /api/account (user, permissions, usage, …); {} = not reachable
var cloud_fetched:= false
var cloud_subjects: Array = [] # own, not deleted
var cloud_questions: Dictionary = {} # subject id -> {question id -> wire dict}
var cloud_media: Dictionary = {} # mediaset id -> {size, updated_at, deleted}
var shared_subjects: Array = [] # GET /api/shared

func _ready() -> void:
	Cloud.server_override = ""
	Main.wipe_out()
	build()
	var music = AudioStreamPlayer.new()
	music.name = "BGM"
	add_child(music)
	Soundtrack.play(&"sync", music)
	refresh_all()

## Bumped by every refresh: an older one still waiting on the network (another server picked,
## Refresh pressed twice) throws its answer away instead of overwriting the newer one.
var refresh_count:= 0

func refresh_all() -> void:
	refresh_count += 1
	var mine = refresh_count
	cloud_fetched = false
	fill_local()
	await fetch_cloud(mine)
	if mine != refresh_count: return
	fill_account()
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
	server_picker.fit_to_longest_item = !Main.is_mobile()
	server_picker.item_selected.connect(func (i):
		Cloud.server_override = "" if i == 0 else LOCAL_DEV
		refresh_all())
	bar.add_child(server_picker)

	var account_card = UI.card()
	root.add_child(account_card)
	account_box = UI.hbox(UI.GAP)
	account_card.add_child(account_box)
	account_box.add_child(UI.label("Checking your account…", 15, UI.MUTED))

	var columns = BoxContainer.new()
	columns.vertical = Main.is_mobile() && !Main.is_desktop_next()
	columns.add_theme_constant_override("separation", UI.GAP)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)
	var local_actions = [
		["Send selected", send_selected, UI.Kind.PRIMARY, "upload"],
		["Export selected", export_selected, UI.Kind.SECONDARY, "export"],
		["Import from file…", pick_import_file, UI.Kind.SECONDARY, "import"],
		["Make local", make_local_selected, UI.Kind.SECONDARY, "download"],
		["Select all", func (): select_all(local_tree), UI.Kind.LINK, "select_all"]]
	if !OS.has_feature("mobile"):
		local_actions.push_back(["Open exports folder", open_exports_folder, UI.Kind.LINK, "folder"])
	local_tree = add_column(columns, "On this device", local_actions)
	cloud_tree = add_column(columns, "In the cloud", [
		["Download selected", download_selected, UI.Kind.PRIMARY, "download"],
		["Get changes since last sync", pull_changes, UI.Kind.SECONDARY, "sync"],
		["Refresh", refresh_all, UI.Kind.LINK, "refresh"]])

	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 8
	progress.show_percentage = false
	root.add_child(progress)
	var log_card = UI.card()
	log_card.custom_minimum_size.y = 110 if !Main.is_mobile() else 150
	root.add_child(log_card)
	var log_scroll = ScrollContainer.new()
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_card.add_child(log_scroll)
	log_box = UI.vbox(2)
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_scroll.add_child(log_box)
	say("Tick subjects, or open one to pick single questions. \"! check\" means the two copies don't look like the same question.")

## Home (its button, or the system Back). Not while something is being sent or received.
func go_back() -> void:
	if busy: return
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("main")

func add_column(parent: Control, title: String, actions: Array) -> Tree:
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
	var tree = Tree.new()
	tree.columns = 2
	tree.hide_root = true
	tree.select_mode = Tree.SELECT_ROW
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.custom_minimum_size.y = 160 if !Main.is_mobile() else 360
	tree.set_column_expand(1, false)
	tree.set_column_custom_minimum_width(1, int(130 * UI.TYPE_SCALE))
	tree.add_theme_font_size_override("font_size", int(15 * UI.TYPE_SCALE))
	tree.add_theme_color_override("font_color", UI.INK)
	tree.add_theme_color_override("font_selected_color", UI.INK)
	tree.add_theme_constant_override("v_separation", int(6 * UI.TYPE_SCALE))
	tree.add_theme_constant_override("item_margin", int(18 * UI.TYPE_SCALE))
	var clear = StyleBoxEmpty.new()
	tree.add_theme_stylebox_override("panel", clear)
	tree.add_theme_stylebox_override("focus", clear)
	var selected = StyleBoxFlat.new()
	selected.bg_color = Color(UI.PRIMARY, 0.1)
	selected.set_corner_radius_all(8)
	tree.add_theme_stylebox_override("selected", selected)
	tree.add_theme_stylebox_override("selected_focus", selected)
	# The app's own tick boxes (the default ones vanish in the phone's dark look).
	var box = int(22 * UI.TYPE_SCALE)
	tree.add_theme_icon_override("checked", sized_icon("res://graphics/mobile/check_on.svg", box))
	tree.add_theme_icon_override("unchecked", sized_icon("res://graphics/mobile/check_off.svg", box))
	tree.add_theme_icon_override("indeterminate", sized_icon("res://graphics/mobile/check_disabled.svg", box))
	tree.add_theme_color_override("children_hl_line_color", UI.LINE)
	tree.add_theme_color_override("parent_hl_line_color", UI.LINE)
	tree.item_edited.connect(func (): on_checked(tree))
	column.add_child(tree)
	return tree

static func sized_icon(path: String, side: int) -> Texture2D:
	var image = (load(path) as Texture2D).get_image()
	image.resize(side, side, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)

## Icons are white strokes (graphics/mobile/icon_<name>.svg), tinted like the button's text.
func add_icon(b: Button, icon_name: String, kind: UI.Kind) -> void:
	b.icon = load("res://graphics/mobile/icon_%s.svg" % icon_name)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 34 if UI.IOS else 18)
	if UI.IOS: return
	var tint = UI.PRIMARY if kind == UI.Kind.LINK else Color.WHITE
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(state, tint)

# ==============================================================================
# ACCOUNT — who the app syncs as, what the server allows it
# ==============================================================================
func fill_account() -> void:
	for child in account_box.get_children(): child.queue_free()
	var avatar = Control.new()
	avatar.custom_minimum_size = Vector2.ONE * 44 * UI.TYPE_SCALE
	var circle = Panel.new()
	circle.set_anchors_preset(Control.PRESET_FULL_RECT)
	var style = StyleBoxFlat.new()
	style.bg_color = UI.PRIMARY
	style.set_corner_radius_all(200)
	circle.add_theme_stylebox_override("panel", style)
	circle.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	avatar.add_child(circle)
	var texture = Profile.avatar_texture()
	if texture != null:
		var pic = TextureRect.new()
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.texture = texture
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		circle.add_child(pic)
	else:
		var initials = UI.label(Profile.initials(), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		initials.set_anchors_preset(Control.PRESET_FULL_RECT)
		circle.add_child(initials)
	account_box.add_child(avatar)

	var texts = UI.vbox(2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_box.add_child(texts)
	var signed_in = !Main.data.cloud_token.is_empty()
	if account.is_empty():
		texts.add_child(UI.label("Can't reach your account", 17, UI.DANGER))
		texts.add_child(UI.label("Check the connection, or sign in again.", 14, UI.MUTED))
	else:
		var user: Dictionary = account.user
		var perms: Dictionary = account.permissions
		var group = perms.get("group")
		var who = "%s  @%s" % [user.display_name, user.username]
		if !signed_in: who += "  (testing account)"
		texts.add_child(UI.label(who, 17, UI.INK))
		var detail: String
		if bool(perms.get("staff", false)): detail = "%s · no limits" % ("Creator" if user.role == "creator" else "Admin")
		elif !int(perms.can_sync): detail = "%s · syncing needs a subscription" % (group.name if group else "No group")
		else:
			detail = "%s · %s of %s used · %d of %d files" % [group.name if group else "", bytes_text(account.usage.bytes),
				bytes_text(perms.storage_bytes), int(account.usage.files), int(perms.max_files)]
		texts.add_child(UI.label(detail, 14, UI.MUTED if can_sync() else UI.DANGER))
	if !account.is_empty():
		var social = UI.button("Friends & messages", func ():
			Main.wipe_in()
			await Main.wipe_finished
			Main.go("social"), UI.Kind.PRIMARY)
		if Main.unread_messages + Main.friend_requests > 0:
			social.text += "  (%d)" % (Main.unread_messages + Main.friend_requests)
		account_box.add_child(social)
	if signed_in:
		account_box.add_child(UI.button("Sign out", sign_out_pressed, UI.Kind.SECONDARY))
	else:
		account_box.add_child(UI.button("Sign in…", sign_in_dialog, UI.Kind.PRIMARY))
		account_box.add_child(UI.button("Create an account", func (): OS.shell_open(Cloud.base() + "/register"), UI.Kind.LINK))

func can_sync() -> bool:
	return !account.is_empty() && int(account.permissions.get("can_sync", 0)) == 1

func sign_in_dialog() -> void:
	var modal = Modal.open(self, "Sign in")
	var note = UI.label("Your Standardized Experience account. No account yet? Make one on the website.", 15, UI.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal.body.add_child(note)
	var login = UI.line_edit("Username or email")
	var password = UI.line_edit("Password")
	password.secret = true
	modal.body.add_child(login)
	modal.body.add_child(password)
	var error = UI.label("", 14, UI.DANGER)
	modal.body.add_child(error)
	var go = func ():
		error.text = "Signing in…"
		var res = await Cloud.sign_in(login.text.strip_edges(), password.text)
		if !res.ok:
			error.text = "Couldn't sign in: %s." % res.error
			return
		modal.close()
		say("Signed in as @%s." % res.user.username, UI.SUCCESS)
		refresh_all()
	password.text_submitted.connect(func (_t): go.call())
	modal.footer.add_child(UI.button("Sign in", go))
	modal.footer.add_child(UI.button("Cancel", modal.close, UI.Kind.SECONDARY))
	login.call_deferred("grab_focus")

func sign_out_pressed() -> void:
	await Cloud.sign_out()
	say("Signed out. The app uses the testing account again.")
	refresh_all()

# ==============================================================================
# LISTS
# ==============================================================================
const STATUS_TEXT = {"new": "new", "changed": "changed", "progress": "progress only", "same": "synced", "conflict": "! check",
	"missing": "not here", "shared": "download only"}

func status_color(status: String) -> Color:
	match status:
		"conflict": return UI.DANGER
		"same": return UI.SUCCESS
		"progress", "shared": return UI.MUTED
	return UI.PRIMARY

func add_row(tree: Tree, parent: TreeItem, title: String, status: String, meta: Dictionary, tooltip:= "", checkable:= true) -> TreeItem:
	var item = tree.create_item(parent)
	if checkable:
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_editable(0, true)
	item.set_text(0, title)
	item.set_metadata(0, meta)
	item.set_text(1, STATUS_TEXT.get(status, status))
	item.set_custom_color(1, status_color(status))
	item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
	if !tooltip.is_empty():
		item.set_tooltip_text(0, tooltip)
		item.set_tooltip_text(1, tooltip)
	return item

## Subject row text from its questions' statuses: "4 new · 1 ! check".
func summarize(statuses: Array) -> String:
	var counts = {}
	for s in statuses: counts[s] = counts.get(s, 0) + 1
	var parts = []
	for s in ["conflict", "new", "missing", "changed", "progress"]:
		if counts.has(s): parts.push_back("%d %s" % [counts[s], STATUS_TEXT[s]])
	return " · ".join(parts) if !parts.is_empty() else "synced"

func fill_local() -> void:
	local_tree.clear()
	var root = local_tree.create_item()
	var shared_copies: Array = []
	for subject in Main.data.get_subjects_by_last_edit():
		if subject.is_shared_copy():
			shared_copies.push_back(subject)
			continue
		var cloud_qs: Dictionary = cloud_questions.get(subject.id, {})
		var statuses = []
		var rows = []
		var questions = subject.get_questions().filter(func (q): return q != null)
		questions.sort_custom(func (a, b): return a.id > b.id)
		for question in questions:
			var cmp = {"status": "new", "reasons": []}
			if cloud_fetched && cloud_qs.has(question.id):
				cmp = SyncCompare.compare(question.get_dictionary().data, cloud_qs[question.id].data)
			statuses.push_back(cmp.status)
			rows.push_back([question, cmp])
		var in_cloud = cloud_subjects.any(func (d): return int(d.local_id) == subject.id)
		var subject_status = ""
		if cloud_fetched: subject_status = summarize(statuses) if in_cloud else "new"
		var item = add_row(local_tree, root, "%s  (%d)" % [subject.title, questions.size()], subject_status,
			{"kind": "subject", "id": subject.id})
		if subject_status.contains("!"): item.set_custom_color(1, UI.DANGER)
		item.collapsed = true
		for row in rows:
			var q: Question = row[0]
			var cmp: Dictionary = row[1]
			add_row(local_tree, item, "#%d  %s" % [q.id, q.display_text(0).left(80)], cmp.status if cloud_fetched else "",
				{"kind": "question", "sid": subject.id, "qid": q.id}, "\n".join(cmp.reasons))
	if !shared_copies.is_empty():
		var header = add_row(local_tree, root, "Shared with you (copies)", "", {"kind": "header"}, "", false)
		header.set_custom_color(0, UI.PRIMARY)
		for subject in shared_copies:
			var info = shared_subjects.filter(func (x): return int(x.owner_id) == subject.cloud_owner_id && int(x.local_id) == subject.cloud_subject_id)
			var allowed = int(info[0].get("allow_local", 1)) == 1 if !info.is_empty() else subject.cloud_allow_local
			var row = add_row(local_tree, header, "%s  (%d)" % [subject.title, subject.size()], "can make local" if allowed else "locked by owner",
				{"kind": "shared_copy", "id": subject.id},
				"Someone else's subject, kept encrypted on this device. " + ("Tick it and press Make local to keep it as your own." if allowed else "Its owner keeps it from being made local."),
				allowed)
			if !allowed: row.set_custom_color(1, UI.DANGER)

func fill_cloud() -> void:
	cloud_tree.clear()
	var root = cloud_tree.create_item()
	if !cloud_fetched:
		add_row(cloud_tree, root, "Couldn't reach the server. Try Refresh.", "", {"kind": "header"}, "", false).set_custom_color(0, UI.DANGER)
		return
	if !can_sync():
		var note = add_row(cloud_tree, root, "Your online library needs a subscription to sync.", "", {"kind": "header"}, "", false)
		note.set_custom_color(0, UI.MUTED)
	for dict in cloud_subjects:
		var sid = int(dict.local_id)
		var local = local_subject(sid)
		var statuses = []
		var qs: Dictionary = cloud_questions.get(sid, {})
		var item = add_row(cloud_tree, root, "%s  (%d)" % [str(dict.data.get("title", "?")), qs.size()], "",
			{"kind": "subject", "id": sid})
		item.collapsed = true
		var ids = qs.keys()
		ids.sort()
		ids.reverse()
		for qid in ids:
			var wire: Dictionary = qs[qid]
			var cmp = {"status": "missing", "reasons": []}
			if local != null && local.has_question(qid):
				cmp = SyncCompare.compare(local.get_question(qid).get_dictionary().data, wire.data)
			statuses.push_back(cmp.status)
			var text = SyncCompare.first_text(Cloud.whole_numbers(wire.data))
			var who = ("\nlast changed by %s" % wire.updated_by) if wire.get("updated_by") else ""
			add_row(cloud_tree, item, "#%d  %s" % [qid, text.left(80)], cmp.status, {"kind": "question", "sid": sid, "qid": qid},
				"\n".join(cmp.reasons) + who)
		item.set_text(1, summarize(statuses) if local != null else "not here")
		item.set_custom_color(1, UI.DANGER if item.get_text(1).contains("!") else UI.PRIMARY)
	if !shared_subjects.is_empty():
		var header = add_row(cloud_tree, root, "Shared with you", "", {"kind": "header"}, "", false)
		header.set_custom_color(0, UI.PRIMARY)
		for s in shared_subjects:
			var copy = shared_copy_of(int(s.owner_id), int(s.local_id))
			add_row(cloud_tree, header, "%s  (%d) · %s" % [s.title, int(s.question_count), s.owner_name],
				"on this device" if copy != null else "not here",
				{"kind": "shared", "owner": int(s.owner_id), "id": int(s.local_id), "title": str(s.title)},
				"%s's subject; you're a %s. Your edits to it are made on the website." % [s.owner_name, s.role])

func local_subject(id: int) -> Subject:
	if !FileAccess.file_exists("user://subjects/%s.tres" % str(id).lpad(10, "0")): return null
	var subject = Main.data.get_subject(id)
	return null if subject == null || subject.is_shared_copy() else subject

func shared_copy_of(owner: int, sid: int) -> Subject:
	for subject in Main.data.get_subjects():
		if subject != null && subject.cloud_owner_id == owner && subject.cloud_subject_id == sid: return subject
	return null

## A subject's tick ticks all its questions; questions tick their subject when all are ticked.
func on_checked(tree: Tree) -> void:
	var item = tree.get_edited()
	if item == null: return
	var on = item.is_checked(0)
	for child in item.get_children():
		if child.get_cell_mode(0) == TreeItem.CELL_MODE_CHECK: child.set_checked(0, on)
	var parent = item.get_parent()
	if parent != null && parent != tree.get_root() && parent.get_cell_mode(0) == TreeItem.CELL_MODE_CHECK:
		var kids = parent.get_children()
		var all_on = kids.all(func (k): return k.is_checked(0))
		var any_on = kids.any(func (k): return k.is_checked(0))
		parent.set_checked(0, all_on)
		parent.set_indeterminate(0, any_on && !all_on)

func select_all(tree: Tree) -> void:
	var tops = tree.get_root().get_children().filter(func (i): return i.get_cell_mode(0) == TreeItem.CELL_MODE_CHECK)
	var all_on = tops.all(func (i): return i.is_checked(0))
	for item in tops:
		item.set_checked(0, !all_on)
		for child in item.get_children(): child.set_checked(0, !all_on)

## {subject id: [question ids]} of what's ticked (a ticked subject with no children = all of it).
func selection(tree: Tree) -> Dictionary:
	var out = {}
	for item in all_items(tree.get_root()):
		var meta = item.get_metadata(0)
		if !(meta is Dictionary) || item.get_cell_mode(0) != TreeItem.CELL_MODE_CHECK: continue
		if meta.kind == "question" && item.is_checked(0):
			if !out.has(meta.sid): out[meta.sid] = []
			out[meta.sid].push_back(meta.qid)
		elif meta.kind == "subject" && (item.is_checked(0) || item.is_indeterminate(0)) && !out.has(meta.id):
			out[meta.id] = []
	return out

func selected_shared() -> Array:
	return all_items(cloud_tree.get_root()).filter(func (i):
		var m = i.get_metadata(0)
		return m is Dictionary && m.kind == "shared" && i.is_checked(0)).map(func (i): return i.get_metadata(0))

func all_items(item: TreeItem) -> Array:
	var out = []
	if item == null: return out
	for child in item.get_children():
		out.push_back(child)
		out.append_array(all_items(child))
	return out

func selected_subject_ids() -> Array:
	return selection(local_tree).keys()

# ==============================================================================
# FETCH
# ==============================================================================
func fetch_cloud(ticket:= -1) -> void:
	var stale = func (): return ticket >= 0 && ticket != refresh_count
	say("Asking %s…" % ("the cloud" if Cloud.server_override.is_empty() else "the local server"))
	var acc = await Cloud.account()
	if stale.call(): return
	account = acc.info if acc.ok else {}
	if !acc.ok:
		say("Couldn't get your account (%s)." % acc.error, UI.DANGER)
		cloud_fetched = false
		return
	cloud_subjects = []
	cloud_questions = {}
	cloud_media = {}
	if can_sync():
		var res = await Cloud.request("/api/sync?since=0", HTTPClient.METHOD_GET, null, PackedStringArray(), 90.0)
		if stale.call(): return
		if !res.ok:
			say("Couldn't get your library (%s)." % res.error, UI.DANGER)
			cloud_fetched = false
			return
		cloud_subjects = res.json.subjects.filter(func (d): return !d.get("deleted", false))
		for q in res.json.questions:
			if q.get("deleted", false): continue
			var sid = int(q.subject_id)
			if !cloud_questions.has(sid): cloud_questions[sid] = {}
			cloud_questions[sid][int(q.local_id)] = q
		for m in res.json.mediasets:
			cloud_media[int(m.local_id)] = m
	var shared = await Cloud.request("/api/shared")
	if stale.call(): return
	shared_subjects = shared.json if shared.ok && shared.json is Array else []
	cloud_fetched = true
	var count = 0
	for sid in cloud_questions: count += cloud_questions[sid].size()
	say("The cloud has %d subjects and %d questions of yours, and %d shared with you." % [cloud_subjects.size(), count, shared_subjects.size()], UI.SUCCESS)

# ==============================================================================
# SEND — selected subjects/questions, then their media, within the account's limits
# ==============================================================================
func send_selected() -> void:
	var picked = selection(local_tree)
	if picked.is_empty(): return say("Tick at least one subject or question on this device.", UI.DANGER)
	if !can_sync(): return say("Sending needs an account that can sync (a subscription).", UI.DANGER)
	# What exactly goes, and which of it doesn't look like the cloud's copy.
	var plan = []
	var conflicts = []
	for sid in picked:
		var subject = Main.data.get_subject(sid)
		var questions: Array = subject.get_questions().filter(func (q): return q != null)
		if !picked[sid].is_empty(): questions = questions.filter(func (q): return q.id in picked[sid])
		plan.push_back({"subject": subject, "questions": questions})
		for q in questions:
			var other = cloud_questions.get(sid, {}).get(q.id)
			if other != null && SyncCompare.compare(q.get_dictionary().data, other.data).status == "conflict":
				conflicts.push_back("%s #%d" % [subject.title, q.id])
	if !conflicts.is_empty() && !await confirm("These don't look like the cloud's copies",
			"Sending replaces the cloud's version of %d question(s): %s.\nIf they're different questions that got the same number, the cloud's would be lost." % [conflicts.size(), ", ".join(conflicts.slice(0, 6))],
			"Send anyway"):
		return

	# Media: what the cloud doesn't have (or has older), and whether it fits.
	var media = media_to_send(plan)
	var chosen = await choose_media(media)
	if chosen == null: return

	if !begin(): return
	var steps = plan.size() + chosen.size()
	var step = 0
	for entry in plan:
		var subject: Subject = entry.subject
		var questions: Array = entry.questions
		say("Sending %s (%d questions)…" % [subject.title, questions.size()])
		var sent = await Cloud.request("/api/subjects", HTTPClient.METHOD_POST, [subject.get_dictionary()])
		if !sent.ok:
			say("  %s: failed (%s)." % [subject.title, sent.error], UI.DANGER)
			continue
		var changed = 0
		for start in range(0, questions.size(), 150):
			var chunk = questions.slice(start, start + 150).map(func (q: Question): return q.get_dictionary())
			var sent_q = await Cloud.request("/api/questions", HTTPClient.METHOD_POST, chunk, PackedStringArray(), 60.0)
			if !sent_q.ok:
				say("  %s: questions failed (%s)." % [subject.title, sent_q.error], UI.DANGER)
				break
			changed += int(sent_q.json.get("changed", 0))
		step += 1
		progress.value = float(step) / steps * 100.0
		say("  %s: %d questions, %d changed in the cloud." % [subject.title, questions.size(), changed], UI.SUCCESS)
	var sent_media = 0
	for m in chosen:
		var info = Mediaset.load_info(m.id)
		var details = {"kind": m.kind, "caption": info.caption if info else "", "subject_id": info.subject_id if info else 0,
			"question_id": info.question_id if info else 0, "created_at": info.created_at if info else 0.0}
		var res = await Cloud.request("/api/mediasets/%d" % m.id, HTTPClient.METHOD_PUT, FileAccess.get_file_as_bytes(Mediaset.path_for(m.id)),
			PackedStringArray(["X-Mediaset: " + Cloud.stringify(details)]), 180.0)
		step += 1
		progress.value = float(step) / steps * 100.0
		if res.ok: sent_media += 1
		else: say("  media #%d: %s" % [m.id, res.error], UI.DANGER)
	if !chosen.is_empty(): say("  %d of %d media sent." % [sent_media, chosen.size()], UI.SUCCESS if sent_media == chosen.size() else UI.DANGER)
	finish("Sent.")
	await refresh_all()

## [{id, bytes, kind, caption}] — media used by the plan that the cloud lacks or has an older copy of.
func media_to_send(plan: Array) -> Array:
	var ids = {}
	for entry in plan:
		for media_id in [entry.subject.icon_mediaset_id, entry.subject.mediaset_id]:
			if int(media_id) > 0: ids[int(media_id)] = true
		for q in entry.questions:
			for media_id in q.get_media_uses().keys(): ids[int(media_id)] = true
	var out = []
	for media_id in ids.keys():
		var path = Mediaset.path_for(media_id)
		if !FileAccess.file_exists(path): continue
		var bytes = FileAccess.get_file_as_bytes(path).size()
		var known = cloud_media.get(media_id)
		if known != null && !known.get("deleted", false) && int(known.get("size", -1)) == bytes \
				&& FileAccess.get_modified_time(path) <= float(known.get("updated_at", 0)): continue
		var info = Mediaset.load_info(media_id)
		out.push_back({"id": media_id, "bytes": bytes, "kind": info.kind if info else "empty", "caption": info.caption if info else ""})
	return out

## Media that fits goes; if something doesn't (too big, video not allowed, over the storage or
## file limit), the learner picks what to send. Returns the chosen list, or null if cancelled.
func choose_media(media: Array):
	if media.is_empty(): return []
	var perms: Dictionary = account.permissions
	if bool(perms.get("staff", false)): return media
	var free_bytes = float(perms.storage_bytes) - float(account.usage.bytes)
	var free_files = int(perms.max_files) - int(account.usage.files)
	for m in media:
		m.reason = ""
		if m.kind == "video" && !int(perms.can_upload_video): m.reason = "videos aren't on your plan"
		elif m.bytes > float(perms.max_file_bytes): m.reason = "bigger than %s" % bytes_text(perms.max_file_bytes)
	var possible = media.filter(func (m): return m.reason.is_empty())
	var total = possible.reduce(func (acc, m): return acc + m.bytes, 0)
	if possible.size() == media.size() && total <= free_bytes && possible.size() <= free_files: return media

	# Something doesn't fit: the smallest go first by default; the learner can change the pick.
	media.sort_custom(func (a, b): return a.bytes < b.bytes)
	var modal = Modal.open(self, "Not all media fits")
	var intro = UI.label("Your account has %s and %d files free. Media you leave out stays on this device and keeps working here." % [bytes_text(free_bytes), free_files], 15, UI.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal.body.add_child(intro)
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size.y = 260 * UI.TYPE_SCALE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	modal.body.add_child(scroll)
	var list = UI.vbox(2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var total_label = UI.label("", 15, UI.INK)
	var checks = []
	var used = 0.0
	var count = 0
	for m in media:
		var check = CheckBox.new()
		var title = m.caption.left(40) if !m.caption.is_empty() else "%s #%d" % [m.kind, m.id]
		check.text = "%s · %s%s" % [title, bytes_text(m.bytes), ("  — " + m.reason) if !m.reason.is_empty() else ""]
		check.add_theme_color_override("font_color", UI.INK if m.reason.is_empty() else UI.MUTED)
		check.disabled = !m.reason.is_empty()
		if m.reason.is_empty() && used + m.bytes <= free_bytes && count < free_files:
			check.button_pressed = true
			used += m.bytes
			count += 1
		check.set_meta("media", m)
		checks.push_back(check)
		list.add_child(check)
	modal.body.add_child(total_label)
	var send_button = UI.button("Send these", Callable())
	var update = func ():
		var bytes = 0.0
		var n = 0
		for c in checks:
			if c.button_pressed:
				bytes += c.get_meta("media").bytes
				n += 1
		var fits = bytes <= free_bytes && n <= free_files
		total_label.text = "%s of %s · %d of %d files%s" % [bytes_text(bytes), bytes_text(free_bytes), n, free_files, "" if fits else "  — too much"]
		total_label.add_theme_color_override("font_color", UI.INK if fits else UI.DANGER)
		send_button.disabled = !fits
	for c in checks: c.toggled.connect(func (_on): update.call())
	update.call()
	var state = {"done": false, "result": null}
	send_button.pressed.connect(func ():
		state.result = checks.filter(func (c): return c.button_pressed).map(func (c): return c.get_meta("media"))
		state.done = true
		modal.close())
	modal.footer.add_child(send_button)
	modal.footer.add_child(UI.button("Cancel", func ():
		state.done = true
		modal.close(), UI.Kind.SECONDARY))
	modal.tree_exited.connect(func (): state.done = true)
	while !state.done: await get_tree().process_frame
	return state.result

## A yes/no question in a modal. True when confirmed.
func confirm(title: String, text: String, yes: String) -> bool:
	var modal = Modal.open(self, title)
	var l = UI.label(text, 15, UI.INK)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal.body.add_child(l)
	var state = {"done": false, "yes": false}
	modal.footer.add_child(UI.button(yes, func ():
		state.yes = true
		state.done = true
		modal.close(), UI.Kind.DANGER))
	modal.footer.add_child(UI.button("Cancel", func ():
		state.done = true
		modal.close(), UI.Kind.SECONDARY))
	modal.tree_exited.connect(func (): state.done = true)
	while !state.done: await get_tree().process_frame
	return state.yes

static func bytes_text(n) -> String:
	n = float(n)
	if n >= 1.0e15: return "unlimited"
	if n < 1024: return "%d B" % n
	if n < 1048576: return "%.1f KB" % (n / 1024.0)
	if n < 1073741824: return "%.1f MB" % (n / 1048576.0)
	return "%.2f GB" % (n / 1073741824.0)

# ==============================================================================
# DOWNLOAD
# ==============================================================================
func download_selected() -> void:
	var picked = selection(cloud_tree)
	var shared = selected_shared()
	if picked.is_empty() && shared.is_empty(): return say("Tick at least one subject or question in the cloud.", UI.DANGER)
	var conflicts = []
	for sid in picked:
		var local = local_subject(sid)
		if local == null: continue
		for qid in (picked[sid] if !picked[sid].is_empty() else cloud_questions.get(sid, {}).keys()):
			if local.has_question(qid) && SyncCompare.compare(local.get_question(qid).get_dictionary().data, cloud_questions[sid][qid].data).status == "conflict":
				conflicts.push_back("%s #%d" % [local.title, qid])
	if !conflicts.is_empty() && !await confirm("These don't look like your copies",
			"Downloading replaces this device's version of %d question(s): %s." % [conflicts.size(), ", ".join(conflicts.slice(0, 6))], "Replace mine"):
		return
	if !begin(): return
	var total = picked.size() + shared.size()
	var done = 0
	for sid in picked:
		var dict = cloud_subjects.filter(func (d): return int(d.local_id) == sid)
		if dict.is_empty(): continue
		var subject = apply_subject(dict[0])
		var ids: Array = picked[sid] if !picked[sid].is_empty() else cloud_questions.get(sid, {}).keys()
		var media = {}
		for qid in ids:
			var question = apply_question(cloud_questions[sid][qid])
			for media_id in question.get_media_uses().keys(): media[int(media_id)] = true
		for media_id in [subject.icon_mediaset_id, subject.mediaset_id]:
			if int(media_id) > 0: media[int(media_id)] = true
		var got = await download_missing_media(media.keys())
		subject.update_experience()
		done += 1
		progress.value = float(done) / total * 100.0
		say("  %s: %d questions and %d media downloaded." % [subject.title, ids.size(), got], UI.SUCCESS)
	for s in shared:
		await download_shared(int(s.owner), int(s.id))
		done += 1
		progress.value = float(done) / total * 100.0
	Main.data.save()
	finish("Download done.")
	await refresh_all()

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
		if write_media(media_id, res.bytes): got += 1
		Main.data.last_mediaset_id = maxi(Main.data.last_mediaset_id, media_id)
	return got

func write_media(media_id: int, bytes: PackedByteArray) -> bool:
	var file = FileAccess.open(Mediaset.path_for(media_id), FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(bytes)
	file.close()
	var media = ResourceLoader.load(Mediaset.path_for(media_id), "", ResourceLoader.CACHE_MODE_IGNORE) as Mediaset
	if media != null && media.id != media_id:
		media.id = media_id
		media.save()
	Mediaset.load_info(media_id) # Makes its thumbnail.
	return true

## Saves a subject from the cloud over the local one. Returns it.
func apply_subject(dict: Dictionary) -> Subject:
	var path = "user://subjects/%s.tres" % str(int(dict.get("local_id", 0))).lpad(10, "0")
	var subject: Subject = Main.data.get_subject(int(dict.local_id)) if FileAccess.file_exists(path) else Subject.new()
	subject.absorb_dictionary(dict)
	subject.save(false)
	Main.data.last_subject_id = maxi(Main.data.last_subject_id, subject.id)
	return subject

## Saves a question from the cloud. `keep_progress`: this device's study progress stays (shared
## subjects: their owner's levels aren't yours).
func apply_question(dict: Dictionary, keep_progress:= false) -> Question:
	var question = Question.new()
	question.absorb_dictionary(dict)
	var base = question.get_base_path()
	if SecureStore.exists_any(base):
		# Same object the rest of the game has cached: update it instead of a stranger.
		var existing: Question = SecureStore.load_any(base)
		var mine = Cloud.encode(existing, Cloud.QUIZ_ONLY) if keep_progress else {}
		existing.absorb_dictionary(dict)
		if keep_progress:
			for key in SyncCompare.PROGRESS:
				if mine.has(key): Cloud.decode(existing, {key: mine[key]})
		question = existing
	elif keep_progress:
		# A first copy of someone else's question starts from the beginning, not at their level.
		var blank = Cloud.encode(Question.new())
		for key in SyncCompare.PROGRESS:
			if blank.has(key): Cloud.decode(question, {key: blank[key]})
	# A level-up flagged in the cloud without its queue here would never finish.
	if question.is_level_up_queued && !Main.data.get_leveling_queues().any(func (q): return q != null && q.subject_id == question.subject_id && q.question_id == question.id):
		question.is_level_up_queued = false
	question.save(false)
	return question

## Someone else's subject: a local copy under an id of this device's own, with their media
## under new ids too, and this learner's progress kept on each update.
func download_shared(owner: int, sid: int) -> void:
	var oq = "?owner=%d" % owner
	var res = await Cloud.request("/api/subjects/%d/export%s" % [sid, oq], HTTPClient.METHOD_GET, null, PackedStringArray(), 90.0)
	if !res.ok:
		say("  shared subject #%d: %s" % [sid, res.error], UI.DANGER)
		return
	var archive: Dictionary = res.json
	var subject = shared_copy_of(owner, sid)
	var fresh = subject == null
	if fresh:
		subject = Subject.new()
		subject.id = Main.data.next_subject_id(true)
	var local_id = subject.id
	var map: Dictionary = subject.cloud_media_map.duplicate()
	subject.absorb_dictionary(archive.subject)
	subject.id = local_id
	subject.cloud_owner_id = owner
	subject.cloud_subject_id = sid
	subject.cloud_allow_local = bool(archive.get("allow_local", true))
	var listed = shared_subjects.filter(func (x): return int(x.owner_id) == owner && int(x.local_id) == sid)
	if !listed.is_empty():
		subject.cloud_owner_name = str(listed[0].owner_name)
		subject.cloud_role = str(listed[0].role)
	subject.save(false)

	# Their media ids -> ours (new ids the first time; the same ones after).
	var remap = func (media_id) -> int:
		media_id = int(media_id)
		if media_id <= 0: return 0
		if !map.has(media_id): map[media_id] = Main.data.next_mediaset_id(true)
		return int(map[media_id])
	var seen = {}
	for wire in archive.questions:
		var data: Dictionary = wire.data.duplicate(true)
		data.subject_id = local_id
		for key in ["mediaset_id", "label_mediaset_id"]: data[key] = remap.call(data.get(key, 0))
		for list_key in ["answer", "choices"]:
			for entry in data.get(list_key, []):
				if entry is Dictionary && entry.has("mediaset_id"): entry.mediaset_id = remap.call(entry.mediaset_id)
		apply_question({"subject_id": local_id, "local_id": int(wire.local_id), "data": data}, true)
		seen[int(wire.local_id)] = true
	subject.icon_mediaset_id = remap.call(subject.icon_mediaset_id)
	subject.mediaset_id = remap.call(subject.mediaset_id)
	# Media not here yet comes down through the subject (members can't reach the owner's library).
	var got = 0
	for their_id in map.keys():
		var ours = int(map[their_id])
		if SecureStore.has_media(ours): continue
		var m = await Cloud.request("/api/subjects/%d/media/%d%s" % [sid, int(their_id), oq], HTTPClient.METHOD_GET, null, PackedStringArray(), 120.0)
		# Someone else's media is stored encrypted, like their questions.
		if m.ok && SecureStore.save_media_bytes(ours, m.bytes): got += 1
	# Questions removed from the shared subject go from the copy too.
	var removed = 0
	for question in subject.get_questions():
		if question != null && !seen.has(question.id):
			subject.erase_question(question.id, false)
			removed += 1
	subject.last_question_id = maxi(subject.last_question_id, seen.keys().reduce(func (a, b): return maxi(a, b), 0))
	subject.cloud_media_map = map
	subject.save(false)
	subject.update_experience()
	var material = await LearningMaterial.download(subject)
	say("  %s: %s, %d questions, %d media%s%s." % [subject.title, "downloaded" if fresh else "updated", seen.size(), got,
		(", %d removed" % removed) if removed else "", (", %d decks to read" % material.decks) if material.ok && material.decks > 0 else ""], UI.SUCCESS)

## Someone else's subject becomes this learner's own: plain files, editable, sendable to their
## own library. Only if the owner allows it (asked fresh from the server, so a lock set since the
## download still holds).
func make_local_selected() -> void:
	var picked = all_items(local_tree.get_root()).filter(func (i):
		var m = i.get_metadata(0)
		return m is Dictionary && m.kind == "shared_copy" && i.get_cell_mode(0) == TreeItem.CELL_MODE_CHECK && i.is_checked(0))
	if picked.is_empty():
		say("Tick a subject under \"Shared with you (copies)\" first.", UI.DANGER)
		return
	if !begin(): return
	for item in picked:
		var subject: Subject = Main.data.get_subject(int(item.get_metadata(0).id))
		var res = await SecureStore.make_local(subject)
		if res.ok: say("  %s is yours now (%d questions). It no longer updates from its owner." % [subject.title, res.questions], UI.SUCCESS)
		else: say("  %s: %s." % [subject.title, res.error], UI.DANGER)
	finish("")
	await refresh_all()

## Everything changed in your library since the last pull (deletions too), and fresh copies of
## the shared subjects you have here.
func pull_changes() -> void:
	if !begin(): return
	var touched = {}
	var media = {}
	var changed = 0
	var deleted = 0
	if can_sync():
		var res = await Cloud.request("/api/sync?since=%s" % Main.data.last_sync_time, HTTPClient.METHOD_GET, null, PackedStringArray(), 90.0)
		if !res.ok:
			say("Couldn't get the changes (%s)." % res.error, UI.DANGER)
			finish("")
			return
		for dict in res.json.subjects:
			if dict.get("deleted", false):
				var gone = local_subject(int(dict.local_id))
				if gone != null:
					for file in DirAccess.get_files_at(gone.get_dir_path()): DirAccess.remove_absolute(gone.get_dir_path() + "/" + file)
					LearningMaterial.remove(gone.id)
					gone.erase()
					say("  Subject “%s” was deleted in the cloud, so it's gone here too." % gone.title)
					deleted += 1
				continue
			touched[apply_subject(dict).id] = true
			changed += 1
		for dict in res.json.questions:
			var sid = int(dict.get("subject_id", 0))
			var subject = local_subject(sid)
			if subject == null: continue
			if dict.get("deleted", false):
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
			var s = local_subject(sid)
			if s != null: s.update_experience()
		Main.data.last_sync_time = float(res.json.server_time)
		Main.data.save()
		say("Your library: %d changed, %d deleted, %d media fetched." % [changed, deleted, got], UI.SUCCESS)
		# Learning material of your own subjects, and your quiz formats.
		var decks = 0
		for subject in Main.data.get_subjects():
			if subject == null || subject.is_shared_copy(): continue
			var m = await LearningMaterial.download(subject)
			if m.ok: decks += int(m.decks)
		var formats = await QuizFormat.sync_from_cloud()
		say("Learning material: %d decks. Quiz formats: %s." % [decks, str(formats.count) if formats.ok else "couldn't get them"], UI.SUCCESS)
	# Someone else's subjects: refreshed by themselves unless the learner turned "Update
	# automatically" off on the website. Followed subjects come down the first time too. The
	# learner's own levels and progress always stay (download_shared keeps them).
	var held = 0
	for s in shared_subjects:
		var copy = shared_copy_of(int(s.owner_id), int(s.local_id))
		if !bool(s.get("auto_update", true)):
			if copy != null: held += 1
			continue
		if copy != null || str(s.get("role", "")) == "viewer":
			await download_shared(int(s.owner_id), int(s.local_id))
	if held: say("  %d shared subject%s not updated (automatic updates are off on the website; tick them under the cloud to download)." % [held, "" if held == 1 else "s"])
	finish("Up to date.")
	await refresh_all()

# ==============================================================================
# FILES — subjects as .sesubject files (see SubjectArchive), no cloud involved.
# ==============================================================================
func export_selected() -> void:
	var ids = selected_subject_ids()
	if ids.is_empty(): return say("Tick at least one subject on this device.", UI.DANGER)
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
	scroll_log.call_deferred()

func scroll_log() -> void:
	var scroll = log_box.get_parent() as ScrollContainer
	if scroll != null: scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
