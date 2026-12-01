class_name Hershey
extends RefCounted

## Single-stroke cursive letters (the Hershey fonts, see res://fonts/hershey/LICENSE.txt), laid
## out as polylines a pen can follow. Shared by the handwriting field and the correction pen.
##   var strokes = Hershey.text_strokes("Olá", Vector2(10, 40), 1.5)
## Units: x-height top at 0, baseline at 9, capitals at -12, descenders down to 21.

const FONT_PATH = "res://fonts/hershey/cursive.json"
const BASELINE = 9.0
## A written row, in units, and where its baseline sits from the row's top.
const ROW_UNITS = 34.0
const BASELINE_FROM_TOP = 23.0
## Each Hershey segment becomes this many Catmull-Rom pieces (the raw points look faceted).
const SMOOTHING = 4

## Accent marks in units; (0, 0) is just above the letter (or at the baseline for "cedilla").
const MARKS = {
	"acute": [[[-1.0, 0.0], [2.0, -3.0]]],
	"grave": [[[1.0, 0.0], [-2.0, -3.0]]],
	"circumflex": [[[-2.5, 0.0], [0.0, -2.5], [2.5, 0.0]]],
	"caron": [[[-2.5, -2.5], [0.0, 0.0], [2.5, -2.5]]],
	"tilde": [[[-3.5, -0.5], [-2.0, -2.0], [-0.5, -1.5], [0.5, -0.5], [2.0, -0.5], [3.5, -2.0]]],
	"diaeresis": [[[-2.0, -1.0]], [[2.0, -1.0]]],
	"ring": [[[0.0, -3.0], [1.4, -2.2], [1.4, -0.8], [0.0, 0.0], [-1.4, -0.8], [-1.4, -2.2], [0.0, -3.0]]],
	"cedilla": [[[0.0, 0.0], [0.4, 1.6], [1.8, 2.4], [1.4, 4.2], [-1.6, 4.6]]],
}
## Letter -> [base letter, mark].
const DECOMPOSE = {
	"á": ["a", "acute"], "é": ["e", "acute"], "í": ["i", "acute"], "ó": ["o", "acute"], "ú": ["u", "acute"], "ý": ["y", "acute"],
	"à": ["a", "grave"], "è": ["e", "grave"], "ì": ["i", "grave"], "ò": ["o", "grave"], "ù": ["u", "grave"],
	"â": ["a", "circumflex"], "ê": ["e", "circumflex"], "î": ["i", "circumflex"], "ô": ["o", "circumflex"], "û": ["u", "circumflex"],
	"ä": ["a", "diaeresis"], "ë": ["e", "diaeresis"], "ï": ["i", "diaeresis"], "ö": ["o", "diaeresis"], "ü": ["u", "diaeresis"], "ÿ": ["y", "diaeresis"],
	"ã": ["a", "tilde"], "õ": ["o", "tilde"], "ñ": ["n", "tilde"],
	"å": ["a", "ring"], "ç": ["c", "cedilla"],
	"š": ["s", "caron"], "č": ["c", "caron"], "ž": ["z", "caron"],
	"Á": ["A", "acute"], "É": ["E", "acute"], "Í": ["I", "acute"], "Ó": ["O", "acute"], "Ú": ["U", "acute"], "Ý": ["Y", "acute"],
	"À": ["A", "grave"], "È": ["E", "grave"], "Ì": ["I", "grave"], "Ò": ["O", "grave"], "Ù": ["U", "grave"],
	"Â": ["A", "circumflex"], "Ê": ["E", "circumflex"], "Î": ["I", "circumflex"], "Ô": ["O", "circumflex"], "Û": ["U", "circumflex"],
	"Ä": ["A", "diaeresis"], "Ë": ["E", "diaeresis"], "Ï": ["I", "diaeresis"], "Ö": ["O", "diaeresis"], "Ü": ["U", "diaeresis"],
	"Ã": ["A", "tilde"], "Õ": ["O", "tilde"], "Ñ": ["N", "tilde"],
	"Å": ["A", "ring"], "Ç": ["C", "cedilla"],
	"Š": ["S", "caron"], "Č": ["C", "caron"], "Ž": ["Z", "caron"],
	"¿": ["?", "flip"], "¡": ["!", "flip"],
}
## Written as these plain letters instead.
const SUBSTITUTE = {
	"ß": "ss", "æ": "ae", "Æ": "AE", "œ": "oe", "Œ": "OE", "ø": "o", "Ø": "O",
	"ª": "a", "º": "o", "°": "o", "’": "'", "‘": "'", "“": "\"", "”": "\"", "«": "<", "»": ">",
	"–": "-", "—": "-", "…": "...", "\t": " ", "×": "x", "÷": "/",
}

## char -> {"l", "r", "s": Array[PackedVector2Array]} in units, smoothed.
static var glyphs:= {}

static func ensure_loaded() -> void:
	if !glyphs.is_empty(): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(FONT_PATH))
	if !(data is Dictionary): return
	for ch in data:
		var strokes: Array = []
		for raw in data[ch]["s"]:
			var points:= PackedVector2Array()
			for p in raw: points.append(Vector2(p[0], p[1]))
			strokes.append(smooth(points))
		# Hershey dots i and j first; people dot them after the body.
		if ch == "i" || ch == "j":
			strokes.push_back(strokes.pop_front())
		glyphs[ch] = {"l": float(data[ch]["l"]), "r": float(data[ch]["r"]), "s": strokes}

static func smooth(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3: return points
	var out:= PackedVector2Array([points[0]])
	var last:= points.size() - 1
	for i in last:
		var p0:= points[maxi(i - 1, 0)]
		var p1:= points[i]
		var p2:= points[i + 1]
		var p3:= points[mini(i + 2, last)]
		for k in range(1, SMOOTHING + 1):
			var t:= float(k) / SMOOTHING
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t
					+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	return out

## The plain glyphs a character is written with (most are one; "ß" is two).
static func bases(ch: String) -> String:
	if SUBSTITUTE.has(ch): return SUBSTITUTE[ch]
	if DECOMPOSE.has(ch): return DECOMPOSE[ch][0]
	return ch

static func glyph(base: String) -> Dictionary:
	ensure_loaded()
	return glyphs.get(base, glyphs.get("?", {"l": -4.0, "r": 4.0, "s": []}))

## Width of a character at `px` pixels per unit.
static func advance(ch: String, px: float) -> float:
	if ch == "\n": return 0.0
	var width:= 0.0
	for base in bases(ch):
		var g:= glyph(base)
		width += (g["r"] - g["l"]) * px
	return width

static func text_width(text: String, px: float) -> float:
	var width:= 0.0
	for ch in text: width += advance(ch, px)
	return width

## The strokes of one character with its left edge at `left` on `baseline`, in pixels.
## `wobble_seed` picks its small tilt/size/height wobble (0 jitter = none), so the same seed always
## draws the same letter.
static func char_strokes(ch: String, left: float, baseline: float, px: float, wobble_seed:= 0, jitter:= 1.0) -> Array:
	var out: Array = []
	if ch == "\n" || ch == " ": return out
	var mark: String = DECOMPOSE[ch][1] if DECOMPOSE.has(ch) else ""
	var rng:= RandomNumberGenerator.new()
	rng.seed = wobble_seed
	var tilt:= rng.randf_range(-0.03, 0.03) * jitter
	var grow:= 1.0 + rng.randf_range(-0.04, 0.04) * jitter
	var lift:= rng.randf_range(-0.6, 0.6) * jitter * px
	var x:= left
	for base in bases(ch):
		var g:= glyph(base)
		var origin:= Vector2(x - g["l"] * px * grow, baseline - BASELINE * px * grow + lift)
		var to_px:= Transform2D(tilt, Vector2.ONE * px * grow, 0.0, origin)
		if mark == "flip":
			# ¿ ¡: the glyph turned around its middle, hanging below the line.
			to_px = to_px * Transform2D(PI, Vector2((g["l"] + g["r"]), 3.0))
		var strokes: Array = g["s"]
		if mark != "" && mark != "flip" && base == "i":
			strokes = strokes.slice(0, strokes.size() - 1) # Accented i loses its dot.
		for s in strokes: out.append(to_px * s)
		if MARKS.has(mark):
			var center:= Vector2((g["l"] + g["r"]) / 2.0 + 1.5, (0.0 if base == base.to_lower() else -12.0) - 3.0)
			if mark == "cedilla": center = Vector2((g["l"] + g["r"]) / 2.0 - 0.5, BASELINE)
			for m in MARKS[mark]:
				var points:= PackedVector2Array()
				for p in m: points.append(Vector2(p[0], p[1]) + center)
				out.append(to_px * points)
		x += (g["r"] - g["l"]) * px
	return out

## Splits text into lines no wider than `width` (by words; a word too long on its own is cut).
static func wrap(text: String, px: float, width: float) -> Array:
	var lines: Array = []
	var line = ""
	for word in text.split(" ", false):
		var candidate = word if line.is_empty() else line + " " + word
		if line.is_empty() || text_width(candidate, px) <= width:
			line = candidate
		else:
			lines.append(line)
			line = word
		while text_width(line, px) > width && line.length() > 1:
			var cut = line.length() - 1
			while cut > 1 && text_width(line.substr(0, cut), px) > width: cut -= 1
			lines.append(line.substr(0, cut))
			line = line.substr(cut)
	if !line.is_empty(): lines.append(line)
	return lines

## Strokes of a whole line of text starting at `at` (left end of the baseline).
static func text_strokes(text: String, at: Vector2, px: float, wobble_seed:= 0, jitter:= 1.0) -> Array:
	var out: Array = []
	var x:= at.x
	for i in text.length():
		out.append_array(char_strokes(text[i], x, at.y, px, hash(wobble_seed + i * 7919), jitter))
		x += advance(text[i], px)
	return out

# ==============================================================================
# DRAWING HELPERS
# ==============================================================================
## Running length at each point of a polyline (first is 0).
static func lengths(points: PackedVector2Array) -> PackedFloat32Array:
	var cum:= PackedFloat32Array([0.0])
	for k in range(1, points.size()):
		cum.append(cum[k - 1] + points[k - 1].distance_to(points[k]))
	return cum

static func point_along(points: PackedVector2Array, cum: PackedFloat32Array, along: float) -> Vector2:
	if points.size() == 1: return points[0]
	var k:= clampi(cum.bsearch(along) - 1, 0, cum.size() - 2)
	var span:= cum[k + 1] - cum[k]
	return points[k].lerp(points[k + 1], (along - cum[k]) / span if span > 0.0 else 1.0)

## Draws the first `along` pixels of a polyline (a dot if it's a single point).
static func draw_partial(ci: CanvasItem, points: PackedVector2Array, cum: PackedFloat32Array, along: float,
		color: Color, width: float) -> void:
	if along <= 0.0 || points.is_empty(): return
	var total:= cum[cum.size() - 1]
	if points.size() == 1 || total <= 1.0:
		ci.draw_circle(points[0], width * 0.6, color)
		return
	if along >= total:
		ci.draw_polyline(points, color, width, true)
		return
	var k:= clampi(cum.bsearch(along) - 1, 0, cum.size() - 2)
	var part:= points.slice(0, k + 1)
	part.append(point_along(points, cum, along))
	if part.size() >= 2: ci.draw_polyline(part, color, width, true)

## A fountain pen leaning up-right with its nib at `tip`.
static func draw_pen(ci: CanvasItem, tip: Vector2, body:= Color(0.12, 0.12, 0.16), trim:= Color(0.78, 0.62, 0.25), size:= 1.0) -> void:
	var along:= Vector2(1.0, -1.6).normalized() * size
	var across:= along.orthogonal()
	ci.draw_colored_polygon(PackedVector2Array([
		tip, tip + along * 20 + across * 5, tip + along * 20 - across * 5]), trim)
	ci.draw_line(tip + along * 3, tip + along * 14, Color(0.2, 0.15, 0.05, trim.a), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([
		tip + along * 20 + across * 6, tip + along * 95 + across * 7,
		tip + along * 95 - across * 7, tip + along * 20 - across * 6]), body)
	ci.draw_line(tip + along * 30 + across * 7.5, tip + along * 65 + across * 7.5, trim, 2.0 * size)
	ci.draw_circle(tip + along * 95, 7.0 * size, body)
