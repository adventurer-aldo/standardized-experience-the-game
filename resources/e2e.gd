class_name E2E
extends RefCounted

## End-to-end encryption for messages, matching the website (src/react-app/e2e.ts) byte for byte:
##
##   shared  = X25519(my device secret, their device public)          32 bytes
##   encKey  = HMAC-SHA256(shared, "se1 enc " + message_id)
##   macKey  = HMAC-SHA256(shared, "se1 mac " + message_id)
##   body    = iv(16 random) || AES-256-CBC(encKey, iv, PKCS#7(utf8(JSON)))
##   mac     = HMAC-SHA256(macKey, body || utf8(sender_device + ">" + recipient_device))
##
## Godot has AES-CBC and HMAC built in but no X25519, so it's here: a port of TweetNaCl's
## crypto_scalarmult (public domain), field elements as 16 limbs of 16 bits in 64-bit ints.
## About half a second per key exchange in GDScript, so shared secrets are cached per pair.

static var _shared_cache: Dictionary = {}

# ==============================================================================
# X25519
# ==============================================================================
static func _gf() -> PackedInt64Array:
	var g = PackedInt64Array()
	g.resize(16)
	return g

static func _car(o: PackedInt64Array) -> void:
	for i in 16:
		o[i] += 1 << 16
		var c = o[i] >> 16
		if i < 15: o[i + 1] += c - 1
		else: o[0] += c - 1 + 37 * (c - 1)
		o[i] -= c << 16

static func _sel(p: PackedInt64Array, q: PackedInt64Array, b: int) -> void:
	var c = ~(b - 1)
	for i in 16:
		var t = c & (p[i] ^ q[i])
		p[i] ^= t
		q[i] ^= t

static func _pack(n: PackedInt64Array) -> PackedByteArray:
	var t = n.duplicate()
	var m = _gf()
	_car(t)
	_car(t)
	_car(t)
	for j in 2:
		m[0] = t[0] - 0xffed
		for i in range(1, 15):
			m[i] = t[i] - 0xffff - ((m[i - 1] >> 16) & 1)
			m[i - 1] &= 0xffff
		m[15] = t[15] - 0x7fff - ((m[14] >> 16) & 1)
		var b = (m[15] >> 16) & 1
		m[14] &= 0xffff
		_sel(t, m, 1 - b)
	var o = PackedByteArray()
	o.resize(32)
	for i in 16:
		o[2 * i] = t[i] & 0xff
		o[2 * i + 1] = (t[i] >> 8) & 0xff
	return o

static func _unpack(n: PackedByteArray) -> PackedInt64Array:
	var o = _gf()
	for i in 16: o[i] = n[2 * i] + (n[2 * i + 1] << 8)
	o[15] &= 0x7fff
	return o

static func _add(a: PackedInt64Array, b: PackedInt64Array) -> PackedInt64Array:
	var o = _gf()
	for i in 16: o[i] = a[i] + b[i]
	return o

static func _sub(a: PackedInt64Array, b: PackedInt64Array) -> PackedInt64Array:
	var o = _gf()
	for i in 16: o[i] = a[i] - b[i]
	return o

static func _mul(a: PackedInt64Array, b: PackedInt64Array) -> PackedInt64Array:
	var t = PackedInt64Array()
	t.resize(31)
	for i in 16:
		var ai = a[i]
		for j in 16: t[i + j] += ai * b[j]
	for i in 15: t[i] += 38 * t[i + 16]
	var o = t.slice(0, 16)
	_car(o)
	_car(o)
	return o

static func _inv(i: PackedInt64Array) -> PackedInt64Array:
	var c = i.duplicate()
	for a in range(253, -1, -1):
		c = _mul(c, c)
		if a != 2 && a != 4: c = _mul(c, i)
	return c

## X25519(scalar, point): both 32 bytes. `point` = [9, 0, …] for a public key.
static func scalarmult(n: PackedByteArray, p: PackedByteArray) -> PackedByteArray:
	var z = n.duplicate()
	z[31] = (n[31] & 127) | 64
	z[0] &= 248
	var x = _unpack(p)
	var a = _gf()
	var b = x.duplicate()
	var c = _gf()
	var d = _gf()
	a[0] = 1
	d[0] = 1
	var k121665 = _gf()
	k121665[0] = 0xDB41
	k121665[1] = 1
	for i in range(254, -1, -1):
		var r = (z[i >> 3] >> (i & 7)) & 1
		_sel(a, b, r)
		_sel(c, d, r)
		var e = _add(a, c)
		a = _sub(a, c)
		c = _add(b, d)
		b = _sub(b, d)
		d = _mul(e, e)
		var f = _mul(a, a)
		a = _mul(c, a)
		c = _mul(b, e)
		e = _add(a, c)
		a = _sub(a, c)
		b = _mul(a, a)
		c = _sub(d, f)
		a = _mul(c, k121665)
		a = _add(a, d)
		c = _mul(c, a)
		a = _mul(d, f)
		d = _mul(b, x)
		b = _mul(e, e)
		_sel(a, b, r)
		_sel(c, d, r)
	return _pack(_mul(a, _inv(c)))

static func base_point() -> PackedByteArray:
	var p = PackedByteArray()
	p.resize(32)
	p[0] = 9
	return p

## {secret, public}, 32 bytes each.
static func key_pair() -> Dictionary:
	var secret = Crypto.new().generate_random_bytes(32)
	return {"secret": secret, "public": scalarmult(secret, base_point())}

static func shared_secret(secret: PackedByteArray, their_public: PackedByteArray) -> PackedByteArray:
	var key = Marshalls.raw_to_base64(secret) + "|" + Marshalls.raw_to_base64(their_public)
	if !_shared_cache.has(key): _shared_cache[key] = scalarmult(secret, their_public)
	return _shared_cache[key]

# ==============================================================================
# SEALING
# ==============================================================================
static func hmac(key: PackedByteArray, data: PackedByteArray) -> PackedByteArray:
	var ctx = HMACContext.new()
	ctx.start(HashingContext.HASH_SHA256, key)
	ctx.update(data)
	return ctx.finish()

static func _equal(a: PackedByteArray, b: PackedByteArray) -> bool:
	if a.size() != b.size(): return false
	var d = 0
	for i in a.size(): d |= a[i] ^ b[i]
	return d == 0

## AES-256-CBC with PKCS#7 padding + HMAC-SHA256 over iv||ct||context. {body, mac}
static func seal_bytes(enc_key: PackedByteArray, mac_key: PackedByteArray, plain: PackedByteArray, context: PackedByteArray) -> Dictionary:
	var iv = Crypto.new().generate_random_bytes(16)
	var pad = 16 - plain.size() % 16
	var padded = plain.duplicate()
	for i in pad: padded.push_back(pad)
	var aes = AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, enc_key, iv)
	var body = iv + aes.update(padded)
	aes.finish()
	return {"body": body, "mac": hmac(mac_key, body + context)}

## The plaintext, or an empty array when the MAC doesn't check out.
static func open_bytes(enc_key: PackedByteArray, mac_key: PackedByteArray, body: PackedByteArray, mac: PackedByteArray, context: PackedByteArray) -> PackedByteArray:
	if body.size() < 32 || (body.size() - 16) % 16 != 0: return PackedByteArray()
	if !_equal(hmac(mac_key, body + context), mac): return PackedByteArray()
	var aes = AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, enc_key, body.slice(0, 16))
	var padded = aes.update(body.slice(16))
	aes.finish()
	var pad = padded[padded.size() - 1]
	if pad < 1 || pad > 16: return PackedByteArray()
	return padded.slice(0, padded.size() - pad)

static func _keys(shared: PackedByteArray, message_id: String) -> Dictionary:
	return {"enc": hmac(shared, ("se1 enc " + message_id).to_utf8_buffer()), "mac": hmac(shared, ("se1 mac " + message_id).to_utf8_buffer())}

## {ciphertext, mac} (base64) of `payload` (anything JSON) for one device.
static func seal(secret: PackedByteArray, their_public: PackedByteArray, message_id: String, sender_device: String, recipient_device: String, payload) -> Dictionary:
	var k = _keys(shared_secret(secret, their_public), message_id)
	var sealed = seal_bytes(k.enc, k.mac, JSON.stringify(payload).to_utf8_buffer(), (sender_device + ">" + recipient_device).to_utf8_buffer())
	return {"ciphertext": Marshalls.raw_to_base64(sealed.body), "mac": Marshalls.raw_to_base64(sealed.mac)}

## The payload, or null if it can't be opened (wrong device, tampered).
static func open(secret: PackedByteArray, their_public: PackedByteArray, message_id: String, sender_device: String, recipient_device: String, ciphertext: String, mac: String):
	var k = _keys(shared_secret(secret, their_public), message_id)
	var plain = open_bytes(k.enc, k.mac, Marshalls.base64_to_raw(ciphertext), Marshalls.base64_to_raw(mac), (sender_device + ">" + recipient_device).to_utf8_buffer())
	if plain.is_empty(): return null
	return JSON.parse_string(plain.get_string_from_utf8())
