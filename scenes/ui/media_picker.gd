class_name MediaPicker
extends RefCounted

## The one media modal, for questions, answers and choices: shows what's attached and lets
## you upload a file, paste (an image, or a copied file path), reuse one from the library,
## or remove it. `on_change.call(mediaset_id)` gets the new id (0 when removed).
##   MediaPicker.open(self, current_id, ["image"], func (id): ...)

const KIND_NAMES = {"image": "an image", "sound": "a sound", "video": "a video"}
const KIND_FILTERS = {
	"image": "*.png, *.jpg, *.jpeg, *.webp, *.svg, *.bmp, *.tga ; Images",
	"sound": "*.ogg, *.wav, *.mp3 ; Sounds",
	"video": "*.ogv ; Videos (Ogg Theora)",
}

static func open(parent: Node, current_id: int, kinds: Array, on_change: Callable, title:= "Media") -> Modal:
	var modal = Modal.open(parent, title)
	var media = Question.load_mediaset(current_id)
	if media != null:
		MediaView.fill(modal.body, media, parent.get_viewport().get_visible_rect().size * 0.6)
	else:
		var names = kinds.map(func (k): return KIND_NAMES[k])
		var empty = UI.label("Nothing attached. Upload %s, paste one (or a copied file path), or reuse one from the library." % " or ".join(names), 16, UI.INK)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		modal.body.add_child(empty)
	var status = UI.label("", 14, UI.DANGER)
	modal.body.add_child(status)

	var change = func (media_id: int):
		on_change.call(media_id)
		modal.close()
		open(parent, media_id, kinds, on_change, title)
	var footer = modal.footer
	footer.add_theme_constant_override("separation", UI.GAP_S)
	footer.add_child(UI.button("Upload file…", func (): upload(modal, kinds, change, status)))
	footer.add_child(UI.button("Paste", func (): paste(kinds, change, status), UI.Kind.SECONDARY))
	footer.add_child(UI.button("From library…", func ():
		var browser = MediasetsBrowser.open_picker(modal, kinds)
		browser.picked.connect(func (id): change.call(id)), UI.Kind.SECONDARY))
	if media != null:
		footer.add_child(UI.button("Remove", func (): change.call(0), UI.Kind.DANGER))
	return modal

static func upload(modal: Modal, kinds: Array, change: Callable, status: Label) -> void:
	var dialog = FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray(kinds.map(func (k): return KIND_FILTERS[k]))
	dialog.file_selected.connect(func (path: String):
		dialog.queue_free()
		var media = Mediaset.from_file(path) if kind_of(path) in kinds else null
		if media == null: status.text = "Couldn't use %s." % path.get_file()
		else: change.call(media.id))
	dialog.canceled.connect(dialog.queue_free)
	modal.add_child(dialog)
	dialog.popup_centered_ratio(0.7)

static func paste(kinds: Array, change: Callable, status: Label) -> void:
	var media: Mediaset = null
	if "image" in kinds && DisplayServer.clipboard_has_image():
		media = Mediaset.from_image(DisplayServer.clipboard_get_image())
	else:
		var path = DisplayServer.clipboard_get().strip_edges().trim_prefix("file://").uri_decode()
		if FileAccess.file_exists(path) && kind_of(path) in kinds:
			media = Mediaset.from_file(path)
	if media == null: status.text = "Nothing usable in the clipboard."
	else: change.call(media.id)

static func kind_of(path: String) -> String:
	var ext = path.get_extension().to_lower()
	if ext in Mediaset.IMAGE_EXTENSIONS: return "image"
	if ext in Mediaset.SOUND_EXTENSIONS: return "sound"
	if ext in Mediaset.VIDEO_EXTENSIONS: return "video"
	return ""
