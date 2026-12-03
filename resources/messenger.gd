class_name Messenger
extends RefCounted

## Friends and end-to-end encrypted messages from the app (the website does the same; see
## E2E for the format). This device's key pair lives in user://e2e/ and never leaves it; only
## the public half goes to the server. Conversation history is kept here too, since the server
## forgets each message once this device has it.

const DIR = "user://e2e/"
const KEEP = 800 # messages per conversation

static var device: Dictionary = {} # {id, secret, public} once ready

static func _device_path() -> String:
	return DIR + "device_%d.json" % Main.data.cloud_user_id

static func _history_path(other: int) -> String:
	return DIR + "chat_%d_%d.json" % [Main.data.cloud_user_id, other]

static func random_id(prefix:= "") -> String:
	return prefix + Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(12)).replace("+", "-").replace("/", "_").replace("=", "")

## Loads (or makes) this device's key and registers it. False when there's no account.
static func ensure_device() -> bool:
	if Main.data.cloud_user_id <= 0:
		var acc = await Cloud.account()
		if !acc.ok: return false
	DirAccess.make_dir_recursive_absolute(DIR)
	var path = _device_path()
	if !device.is_empty() && device.get("user", 0) == Main.data.cloud_user_id: return true
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if !(saved is Dictionary):
		var pair = E2E.key_pair()
		saved = {"id": random_id("app-"), "secret": Marshalls.raw_to_base64(pair.secret), "public": Marshalls.raw_to_base64(pair.public)}
		var f = FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(saved))
		f.close()
	var res = await Cloud.request("/api/people/devices/" + saved.id, HTTPClient.METHOD_PUT,
		{"public_key": saved.public, "label": "Standardized Experience on %s" % OS.get_name()})
	if !res.ok: return false
	device = {"id": saved.id, "secret": Marshalls.base64_to_raw(saved.secret), "public": Marshalls.base64_to_raw(saved.public), "user": Main.data.cloud_user_id}
	return true

# ==============================================================================
# FRIENDS
# ==============================================================================
## {ok, friends, incoming, outgoing} (each a list of people with presence).
static func friends() -> Dictionary:
	var res = await Cloud.request("/api/people/friends")
	if !res.ok: return {"ok": false, "error": res.error}
	return {"ok": true, "friends": res.json.friends, "incoming": res.json.incoming, "outgoing": res.json.outgoing}

static func request_friend(username: String) -> Dictionary:
	return await Cloud.request("/api/people/friends/request", HTTPClient.METHOD_POST, {"username": username.strip_edges().trim_prefix("@")})

static func accept(id: int) -> Dictionary:
	return await Cloud.request("/api/people/friends/%d/accept" % id, HTTPClient.METHOD_POST, {})

static func remove(id: int) -> Dictionary:
	return await Cloud.request("/api/people/friends/%d" % id, HTTPClient.METHOD_DELETE, null)

# ==============================================================================
# HISTORY
# ==============================================================================
static func history(other: int) -> Array:
	var path = _history_path(other)
	if !FileAccess.file_exists(path): return []
	var list = JSON.parse_string(FileAccess.get_file_as_string(path))
	return list if list is Array else []

static func remember(other: int, messages: Array) -> Array:
	var known = {}
	for m in history(other) + messages: known[m.id] = m
	var sorted = known.values()
	sorted.sort_custom(func (a, b): return float(a.sent_at) < float(b.sent_at))
	sorted = sorted.slice(maxi(0, sorted.size() - KEEP))
	DirAccess.make_dir_recursive_absolute(DIR)
	var f = FileAccess.open(_history_path(other), FileAccess.WRITE)
	f.store_string(JSON.stringify(sorted))
	f.close()
	return sorted

static func last_message(other: int):
	var list = history(other)
	return list[-1] if !list.is_empty() else null

# ==============================================================================
# SEND / RECEIVE
# ==============================================================================
## {ok, message} or {ok: false, error}
static func send(other: int, text: String) -> Dictionary:
	if !await ensure_device(): return {"ok": false, "error": "no account"}
	var keys = await Cloud.request("/api/people/friends/%d/keys" % other)
	if !keys.ok: return {"ok": false, "error": keys.error}
	var targets = keys.json.filter(func (k): return k.id != device.id)
	if !targets.any(func (k): return int(k.user_id) == other):
		return {"ok": false, "error": "they haven't opened messages on any device yet"}
	var message_id = random_id()
	var sent_at = Time.get_unix_time_from_system()
	var me = Main.data.cloud_user_id
	var payload = {"v": 1, "text": text, "sent_at": sent_at, "from": me, "to": other, "attachments": []}
	var copies = []
	for k in targets:
		var sealed = E2E.seal(device.secret, Marshalls.base64_to_raw(k.public_key), message_id, device.id, k.id, payload)
		copies.push_back({"recipient": int(k.user_id), "device": k.id, "ciphertext": sealed.ciphertext, "mac": sealed.mac})
	var res = await Cloud.request("/api/people/messages", HTTPClient.METHOD_POST,
		{"message_id": message_id, "to": other, "sender_device": device.id, "copies": copies, "attachments": []})
	if !res.ok: return {"ok": false, "error": res.error}
	var message = {"id": message_id, "from": me, "to": other, "text": text, "sent_at": sent_at}
	remember(other, [message])
	return {"ok": true, "message": message}

## Fetches, opens, stores and acknowledges what waits for this device. Returns {conversation id: count}.
static func receive() -> Dictionary:
	if !await ensure_device(): return {}
	var res = await Cloud.request("/api/people/messages/inbox?device=" + device.id.uri_encode())
	if !res.ok || !(res.json is Array) || res.json.is_empty(): return {}
	var by_conversation = {}
	var ids = []
	for r in res.json:
		var message: Dictionary
		var opened = null
		if r.get("sender_key"):
			opened = E2E.open(device.secret, Marshalls.base64_to_raw(r.sender_key), r.message_id, r.sender_device, device.id, r.ciphertext, r.mac)
		if opened is Dictionary && int(opened.get("from", 0)) == int(r.sender_id):
			message = {"id": r.message_id, "from": int(opened.from), "to": int(opened.to), "text": str(opened.get("text", "")),
				"sent_at": float(opened.get("sent_at", r.created_at)), "attachments": opened.get("attachments", [])}
		else:
			message = {"id": r.message_id, "from": int(r.sender_id), "to": Main.data.cloud_user_id, "text": "", "sent_at": float(r.created_at),
				"failed": "couldn't be opened on this device"}
		var conversation = int(r.conversation_id)
		if !by_conversation.has(conversation): by_conversation[conversation] = []
		by_conversation[conversation].push_back(message)
		ids.push_back(int(r.id))
	for conversation in by_conversation: remember(conversation, by_conversation[conversation])
	await Cloud.request("/api/people/messages/ack", HTTPClient.METHOD_POST, {"device": device.id, "ids": ids})
	var counts = {}
	for conversation in by_conversation:
		counts[conversation] = by_conversation[conversation].filter(func (m): return m.from != Main.data.cloud_user_id).size()
	return counts
