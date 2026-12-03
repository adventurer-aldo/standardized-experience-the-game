class_name SoundtrackDownload
extends Node

## Fetches the default soundtrack from the cloud into user://default_soundtrack.res, which is
## where Soundtrack looks when the game doesn't ship one (res://default_soundtrack.res).
## It's a child of Main, so it carries on while screens change.
##
##   if SoundtrackDownload.is_needed(): SoundtrackDownload.get_instance().start()
##   SoundtrackDownload.get_instance().progressed.connect(func (done, total): ...)

signal progressed(done: int, total: int)
signal finished(ok: bool, message: String)

const PATH = "user://default_soundtrack.res"
const PART = "user://default_soundtrack.res.part"

var total:= 0
var done:= 0
var running:= false
var has_result:= false
var result_ok:= false
var result_message:= ""
var _http: HTTPRequest

static func is_needed() -> bool:
	return !FileAccess.file_exists(PATH) && !ResourceLoader.exists("res://default_soundtrack.res")

static func get_instance() -> SoundtrackDownload:
	var node = Main.get_node_or_null("SoundtrackDownload") as SoundtrackDownload
	if node == null:
		node = SoundtrackDownload.new()
		node.name = "SoundtrackDownload"
		Main.add_child(node)
	return node

## What the server has: {available, size, sha256, name} or {available: false, error}.
static func fetch_info() -> Dictionary:
	var res = await Cloud.request("/api/soundtrack", HTTPClient.METHOD_GET, null, PackedStringArray(), 15.0)
	if !res.ok || !(res.json is Dictionary): return {"available": false, "error": res.get("error", "no answer")}
	return res.json

func _ready() -> void:
	set_process(false)

func start() -> void:
	if running || !is_needed(): return
	running = true
	has_result = false
	done = 0
	var info = await fetch_info()
	if !info.get("available", false):
		return _finish(false, str(info.get("error", "The server has no soundtrack yet.")))
	total = int(info.get("size", 0))
	_http = HTTPRequest.new()
	_http.download_file = PART
	_http.use_threads = true
	_http.timeout = 0.0
	add_child(_http)
	var err = _http.request(Cloud.base() + "/api/soundtrack/download", Cloud.headers(false))
	if err != OK:
		_http.queue_free()
		return _finish(false, "Couldn't start the download (%d)." % err)
	set_process(true)
	var res = await _http.request_completed
	set_process(false)
	_http.queue_free()
	_http = null
	if res[0] != HTTPRequest.RESULT_SUCCESS || res[1] != 200:
		DirAccess.remove_absolute(PART)
		return _finish(false, "The download stopped (%s)." % ("no connection" if res[0] != HTTPRequest.RESULT_SUCCESS else "server said %d" % res[1]))
	var expected_hash = str(info.get("sha256", ""))
	if !expected_hash.is_empty() && FileAccess.get_sha256(PART) != expected_hash:
		DirAccess.remove_absolute(PART)
		return _finish(false, "The soundtrack arrived damaged. It'll try again next time.")
	DirAccess.remove_absolute(PATH)
	DirAccess.rename_absolute(PART, PATH)
	Soundtrack.reload_default()
	done = total
	progressed.emit(done, total)
	_finish(true, "")

func _process(_delta: float) -> void:
	if _http == null: return
	done = _http.get_downloaded_bytes()
	if total <= 0: total = maxi(_http.get_body_size(), 0)
	progressed.emit(done, total)

func _finish(ok: bool, message: String) -> void:
	running = false
	has_result = true
	result_ok = ok
	result_message = message
	if !ok: print("Soundtrack download: ", message)
	finished.emit(ok, message)

## 0..1, or -1 when the size isn't known.
func ratio() -> float:
	return clampf(float(done) / total, 0.0, 1.0) if total > 0 else -1.0
