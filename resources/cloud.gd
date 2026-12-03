class_name Cloud
extends RefCounted

## Talking to Standardized Experience Cloud (standardized-experience-cloud repo).
##
## Auth: every request carries `Authorization: Basic base64(user:password)` from Data
## (cloud_username / cloud_password; admin / password while accounts are being tried out).
##
## Time: the server works in UNIX SECONDS, like Time.get_unix_time_from_system(). Syncing never
## uses this device's clock: each reply has a `server_time`, kept in Data.last_sync_time and
## sent back as ?since= next time. (The old cloud stored JavaScript's Date.now(), milliseconds,
## and compared it with Godot's seconds — so "changes since last sync" never found anything.)
##
## Payloads: subjects and questions travel as {local_id, subject_id?, data} where `data` is
## every saved property (see encode()), so what comes back down is a carbon copy.
##
##   var res = await Cloud.request("/api/sync?since=0")   # {ok, code, json, error}
##   Cloud.send("/api/questions", HTTPClient.METHOD_POST, [question.get_dictionary()])

const DEFAULT_SERVER = "https://standardized-experience-cloud.adventureraldo.workers.dev"
const LOCAL_SERVER = "http://localhost:5173"
## Fields of a Question that only mean something during a quiz.
const QUIZ_ONLY = ["attempt", "attempt_correct", "attempt_index", "formulated_variables", "attempt_type", "is_ambush"]
## Dictionaries whose keys are numbers in Godot (JSON turns every key into text).
const INT_KEYED = ["level_history"]

## Set by the Sync screen's server picker; "" = Data.cloud_server, else DEFAULT_SERVER.
static var server_override:= ""

static func base() -> String:
	if !server_override.is_empty(): return server_override
	if Main != null && Main.data != null && !Main.data.cloud_server.is_empty(): return Main.data.cloud_server
	return DEFAULT_SERVER

## A signed-in session (Sync → Sign in) sends its token; otherwise the username/password in Data
## go as Basic auth (admin / password while accounts are being tried out).
static func auth_header() -> String:
	if Main != null && Main.data != null && !Main.data.cloud_token.is_empty():
		return "Authorization: Bearer " + Main.data.cloud_token
	var user = "admin"
	var password = "password"
	if Main != null && Main.data != null:
		user = Main.data.cloud_username
		password = Main.data.cloud_password
	return "Authorization: Basic " + Marshalls.utf8_to_base64("%s:%s" % [user, password])

## Signs in and keeps the session token (not the password). {ok, error, user}
static func sign_in(login: String, password: String) -> Dictionary:
	var res = await request("/api/auth/login", HTTPClient.METHOD_POST, {"login": login, "password": password, "client": "game"})
	if !res.ok: return {"ok": false, "error": res.error if res.get("code", 0) != 401 else "wrong username or password"}
	Main.data.cloud_token = str(res.json.token)
	Main.data.cloud_username = str(res.json.user.username)
	Main.data.cloud_password = ""
	Main.data.cloud_user_id = int(res.json.user.id)
	Main.data.save()
	return {"ok": true, "user": res.json.user}

## Ends the session. Requests then go out as the testing account (admin / password) again.
static func sign_out() -> void:
	if !Main.data.cloud_token.is_empty():
		await request("/api/auth/logout", HTTPClient.METHOD_POST, {})
	Main.data.cloud_token = ""
	Main.data.cloud_username = "admin"
	Main.data.cloud_password = "password"
	Main.data.cloud_user_id = 0
	Main.data.last_sync_time = 0.0
	Messenger.device = {}
	Main.data.save()

## The account behind the current credentials: {ok, user, permissions, usage, …} (GET /api/account).
static func account() -> Dictionary:
	var asked_as = auth_header() + "@" + base()
	var res = await request("/api/account", HTTPClient.METHOD_GET, null, PackedStringArray(), 15.0)
	if res.ok && res.json is Dictionary:
		# Signed in as someone else (or switched server) meanwhile: this answer is about the old one.
		if asked_as == auth_header() + "@" + base(): Main.data.cloud_user_id = int(res.json.user.id)
		return {"ok": true, "info": res.json}
	return {"ok": false, "error": res.get("error", "no answer"), "code": res.get("code", 0)}

static func headers(json:= true) -> PackedStringArray:
	var list = PackedStringArray([auth_header(), "X-Client: game"])
	if json: list.push_back("Content-Type: application/json")
	return list

## Sends `body` (JSON, or raw bytes) and waits for the reply: {ok, code, json, error, bytes}.
static func request(path: String, method:= HTTPClient.METHOD_GET, body = null, extra_headers:= PackedStringArray(), timeout:= 30.0) -> Dictionary:
	if Main == null: return {"ok": false, "error": "not running"}
	var http = HTTPRequest.new()
	http.timeout = timeout
	Main.add_child(http)
	var err: int
	if body is PackedByteArray:
		var h = headers(false)
		h.push_back("Content-Type: application/octet-stream")
		h.append_array(extra_headers)
		err = http.request_raw(base() + path, h, method, body)
	else:
		var h = headers(body != null)
		h.append_array(extra_headers)
		err = http.request(base() + path, h, method, stringify(body) if body != null else "")
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "request error %d" % err}
	var res = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS: return {"ok": false, "error": "no connection"}
	var bytes: PackedByteArray = res[3]
	var is_json = Array(res[2]).any(func (h: String): return h.to_lower().begins_with("content-type:") && h.to_lower().contains("json"))
	var json = null
	if is_json && !bytes.is_empty():
		var parser = JSON.new()
		if parser.parse(bytes.get_string_from_utf8()) == OK: json = parser.data
	if res[1] == 401: return {"ok": false, "code": 401, "error": "wrong cloud username or password"}
	if res[1] >= 400:
		var message = json.get("error", "") if json is Dictionary else ""
		return {"ok": false, "code": res[1], "error": "server said %d%s" % [res[1], (": " + message) if message else ""]}
	return {"ok": true, "code": res[1], "json": json, "bytes": bytes}

## Fire and forget (saving a question in the editor, a quiz's results…). Failures are only printed.
static func send(path: String, method: int, body) -> void:
	if Engine.is_editor_hint() || Main == null: return
	var res = await request(path, method, body)
	if !res.ok: print("Cloud %s %s failed: %s" % [method, path, res.error])

static func stringify(value) -> String:
	return JSON.stringify(value, "", false, true)

# ==============================================================================
# ENCODE / DECODE — every saved script property, made JSON-safe and back
# ==============================================================================
static func encode(object: Object, skip: Array = []) -> Dictionary:
	var out = {}
	for property in object.get_property_list():
		var usage: int = property.usage
		if !(usage & PROPERTY_USAGE_SCRIPT_VARIABLE) || !(usage & PROPERTY_USAGE_STORAGE): continue
		if property.name in skip: continue
		var value = to_json_safe(object.get(property.name))
		if value != null || property.type == TYPE_NIL: out[property.name] = value
	return out

static func to_json_safe(value):
	match typeof(value):
		TYPE_OBJECT: return null
		TYPE_COLOR: return value.to_html(true)
		TYPE_STRING_NAME, TYPE_NODE_PATH: return str(value)
		TYPE_VECTOR2, TYPE_VECTOR2I: return [value.x, value.y]
		TYPE_DICTIONARY:
			var d = {}
			for key in value: d[str(key)] = to_json_safe(value[key])
			return d
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			return Array(value).map(to_json_safe)
	return value

## Writes `dict`'s values onto `object`, converting each to the property's own type
## (JSON gives every number back as a float and every key as text).
static func decode(object: Object, dict: Dictionary) -> void:
	for property in object.get_property_list():
		var usage: int = property.usage
		if !(usage & PROPERTY_USAGE_SCRIPT_VARIABLE) || !(usage & PROPERTY_USAGE_STORAGE): continue
		if !dict.has(property.name): continue
		var value = dict[property.name]
		if value == null: continue
		match property.type:
			TYPE_INT: object.set(property.name, int(value))
			TYPE_FLOAT: object.set(property.name, float(value))
			TYPE_BOOL: object.set(property.name, bool(value))
			TYPE_STRING: object.set(property.name, str(value))
			TYPE_COLOR:
				if value is String && Color.html_is_valid(value): object.set(property.name, Color.html(value))
			TYPE_PACKED_STRING_ARRAY:
				if value is Array: object.set(property.name, PackedStringArray(value.map(func (v): return str(v))))
			TYPE_ARRAY:
				# Typed arrays (of textures, streams…) aren't sent; plain ones are.
				if value is Array && property.hint != PROPERTY_HINT_ARRAY_TYPE: object.set(property.name, whole_numbers(value))
			TYPE_DICTIONARY:
				if value is Dictionary && property.hint != PROPERTY_HINT_DICTIONARY_TYPE:
					var d = whole_numbers(value)
					if property.name in INT_KEYED:
						var keyed = {}
						for key in d: keyed[int(key) if str(key).is_valid_int() else key] = d[key]
						d = keyed
					object.set(property.name, d)

## JSON numbers come back as floats; whole ones become ints again (ids, counts, indexes).
static func whole_numbers(value):
	if value is float && is_finite(value) && value == floorf(value) && absf(value) < 9.0e15: return int(value)
	if value is Array: return value.map(whole_numbers)
	if value is Dictionary:
		var d = {}
		for key in value: d[key] = whole_numbers(value[key])
		return d
	return value
