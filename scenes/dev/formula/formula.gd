extends RefCounted
## Prototype: the maths behind "Formula" questions. Not wired into the game yet.
##
## A Formula question has VARIABLES, each a number picked at random from a range when the
## question is put in a quiz, and ANSWER alternatives written as templates: text with
## "{= formula}" wherever a number goes, e.g. "{= d / t} m/s" and "{= d / t} meters per second".
## The question's text shows the picked values with "{d}" (or a computed one with "{= 2 * d}").
##
## Data, as it would be stored on a Question (shapes chosen to fit its existing fields):
##   variables:  [{"name": "d", "min": 10, "max": 200, "step": 5}, {"where": "d > t"}]
##   answer:     [{"texts": ["{= d / t} m/s", "{= d / t} meters per second"]}]
##   formulated_variables (the quiz's copy): [{"values": {"d": 120, "t": 4}}]
##
## The same parser reads the author's formulas and what the student keys in on the calculator,
## so a student may answer "120 ÷ 4" or "30": the value is what's graded, the keys are kept as
## the working. Numbers are right within half a unit of the last decimal shown (or a % margin);
## the words around them are compared like any answer, synonyms included ("m/s" ~ "meters per
## second" with groups [m, meters], [/, per], [s, second]).

const FUNCTIONS = ["asin", "acos", "atan", "sin", "cos", "tan", "ln", "log", "abs", "sqrt", "cbrt"]
## Glyphs the calculator shows, and what they mean.
const GLYPHS = {"×": "*", "·": "*", "÷": "/", "−": "-", "–": "-", ",": ".", "π": " pi ",
	"√": " sqrt ", "∛": " cbrt ", "²": "^2", "³": "^3"}
const MAX_FACTORIAL = 170
const ROLL_TRIES = 300

# ==============================================================================
# EVALUATING
# ==============================================================================
## {"ok": bool, "value": float, "error": String, "incomplete": bool}. Unclosed brackets are
## closed at the end, as on a pocket calculator. `vars` maps names to numbers.
static func evaluate(text: String, vars:= {}, degrees:= true) -> Dictionary:
	var parser = Parser.new()
	parser.tokens = tokenize(normalize(text))
	parser.vars = vars
	parser.degrees = degrees
	return parser.run(text)

## The variable names a formula uses (constants and functions aside).
static func names_in(text: String) -> Array:
	var out = []
	for token in tokenize(normalize(text)):
		if token["kind"] == "id" && !(token["text"] in FUNCTIONS) && !(token["text"] in ["pi", "e"]) \
				&& !out.has(token["text"]):
			out.append(token["text"])
	return out

static func normalize(text: String) -> String:
	for glyph in GLYPHS: text = text.replace(glyph, GLYPHS[glyph])
	return text

## Tokens: {"kind": "num"|"id"|"op", "text": String, "value": float}.
static func tokenize(text: String) -> Array:
	var tokens = []
	var i = 0
	while i < text.length():
		var c = text[i]
		if c == " " || c == "\t" || c == "\n":
			i += 1
		elif c.is_valid_int() || (c == "." && i + 1 < text.length() && text[i + 1].is_valid_int()):
			var start = i
			while i < text.length() && (text[i].is_valid_int() || text[i] == "."): i += 1
			# 1e3, 2.5e-4 (but "2e" alone is 2 times e).
			if i < text.length() && text[i] in ["e", "E"]:
				var j = i + 1
				if j < text.length() && text[j] in ["+", "-"]: j += 1
				if j < text.length() && text[j].is_valid_int():
					i = j
					while i < text.length() && text[i].is_valid_int(): i += 1
			var number = text.substr(start, i - start)
			if number.count(".") > 1: return [{"kind": "bad", "text": number}]
			tokens.append({"kind": "num", "text": number, "value": number.to_float()})
		elif c == "_" || c.to_lower() != c.to_upper():
			var start = i
			while i < text.length() && (text[i] == "_" || text[i].is_valid_int() || text[i].to_lower() != text[i].to_upper()):
				i += 1
			var word = text.substr(start, i - start)
			# "sin30" or "2pi": peel a known function or constant off the front of a run of letters.
			tokens.append_array(split_word(word))
		elif c in "+-*/^()!%<>=;|":
			var op = c
			if i + 1 < text.length() && (c + text[i + 1]) in ["<=", ">=", "==", "!="]: op = c + text[i + 1]
			tokens.append({"kind": "op", "text": op})
			i += op.length()
		else:
			return [{"kind": "bad", "text": c}]
	return tokens

## A run of letters as written: a variable if it's not a function name with something after it.
static func split_word(word: String) -> Array:
	for name in FUNCTIONS:
		if word.begins_with(name) && word.length() > name.length():
			return [{"kind": "id", "text": name}] + split_word(word.substr(name.length()))
	return [{"kind": "id", "text": word}]

class Parser:
	var tokens: Array = []
	var pos:= 0
	var vars:= {}
	var degrees:= true
	var error:= ""
	var incomplete:= false

	func run(text: String) -> Dictionary:
		if tokens.is_empty(): return {"ok": false, "value": NAN, "error": "Empty", "incomplete": true}
		if tokens[0]["kind"] == "bad":
			return {"ok": false, "value": NAN, "error": "Can't read \"%s\"" % tokens[0]["text"], "incomplete": false}
		var value = comparison()
		if error.is_empty() && pos < tokens.size():
			fail("Unexpected \"%s\"" % tokens[pos]["text"])
		if error.is_empty() && (is_nan(value) || is_inf(value)): fail("Not a number (division by zero?)")
		return {"ok": error.is_empty(), "value": value, "error": error, "incomplete": incomplete}

	func fail(message: String) -> float:
		if error.is_empty(): error = message
		return NAN

	func peek(text: String) -> bool:
		return pos < tokens.size() && tokens[pos]["kind"] == "op" && tokens[pos]["text"] == text

	func take(text: String) -> bool:
		if peek(text):
			pos += 1
			return true
		return false

	## Lowest level: "a < b" gives 1 or 0 (for conditions), and ";" joins several ("and").
	func comparison() -> float:
		var value = compare_one()
		while error.is_empty() && take(";"):
			var other = compare_one()
			value = 1.0 if value != 0.0 && other != 0.0 else 0.0
		return value

	func compare_one() -> float:
		var left = expression()
		for op in ["<=", ">=", "==", "!=", "<", ">", "="]:
			if take(op):
				var right = expression()
				match op:
					"<": return float(left < right)
					">": return float(left > right)
					"<=": return float(left <= right + 1e-9)
					">=": return float(left >= right - 1e-9)
					"!=": return float(!is_equal_approx(left, right))
					_: return float(is_equal_approx(left, right))
		return left

	func expression() -> float:
		var value = term()
		while error.is_empty():
			if take("+"): value += term()
			elif take("-"): value -= term()
			else: break
		return value

	func term() -> float:
		var value = unary()
		while error.is_empty():
			if take("*"): value *= unary()
			elif take("/"):
				var d = unary()
				value = value / d if d != 0.0 else fail("Division by zero")
			elif starts_primary(): value *= unary() # 2π, 3(4+1), 2√9
			else: break
		return value

	func starts_primary() -> bool:
		if pos >= tokens.size(): return false
		var token = tokens[pos]
		# Not "|": after a number it closes an |absolute value|.
		return token["kind"] in ["num", "id"] || (token["kind"] == "op" && token["text"] == "(")

	func unary() -> float:
		if take("-"): return -unary()
		if take("+"): return unary()
		return power()

	func power() -> float:
		var base = postfix()
		if take("^"):
			if pos >= tokens.size(): incomplete = true
			var exponent = unary()
			var result = pow(base, exponent)
			return result if !is_nan(result) else fail("Can't raise %s to %s" % [base, exponent])
		return base

	func postfix() -> float:
		var value = primary()
		while error.is_empty():
			if take("%"): value /= 100.0
			elif take("!"):
				if value < 0 || value != floorf(value) || value > MAX_FACTORIAL:
					return fail("! needs a whole number from 0 to %d" % MAX_FACTORIAL)
				var f = 1.0
				for k in range(2, int(value) + 1): f *= k
				value = f
			else: break
		return value

	func primary() -> float:
		if pos >= tokens.size():
			incomplete = true
			return fail("Something is missing at the end")
		var token = tokens[pos]
		pos += 1
		match token["kind"]:
			"num": return token["value"]
			"id":
				var name: String = token["text"]
				if name in FUNCTIONS: return apply(name, operand())
				if name == "pi": return PI
				if name == "e" && !vars.has("e"): return exp(1.0)
				if vars.has(name): return float(vars[name])
				return fail("Unknown name \"%s\"" % name)
			"op":
				if token["text"] == "(":
					var inner = comparison()
					if !take(")") && pos >= tokens.size(): incomplete = true # Closed for you.
					return inner
				if token["text"] == "|":
					var inner = expression()
					if !take("|") && pos >= tokens.size(): incomplete = true
					return absf(inner)
		pos -= 1
		return fail("Unexpected \"%s\"" % token["text"])

	## What a function applies to: a bracket, or the next number (√9, sin 30).
	func operand() -> float:
		if peek("("): return postfix()
		return unary()

	func apply(name: String, x: float) -> float:
		var to_rad = deg_to_rad(1.0) if degrees else 1.0
		match name:
			"sin": return sin(x * to_rad)
			"cos": return cos(x * to_rad)
			"tan":
				if is_zero_approx(cos(x * to_rad)): return fail("tan of %s isn't defined" % x)
				return tan(x * to_rad)
			"asin", "acos":
				if absf(x) > 1.0: return fail("%s needs a value from -1 to 1" % name)
				return (asin(x) if name == "asin" else acos(x)) / to_rad
			"atan": return atan(x) / to_rad
			"ln":
				return log(x) if x > 0 else fail("ln needs a positive number")
			"log":
				return log(x) / log(10.0) if x > 0 else fail("log needs a positive number")
			"sqrt":
				return sqrt(x) if x >= 0 else fail("√ of a negative number")
			"cbrt": return signf(x) * pow(absf(x), 1.0 / 3.0)
			"abs": return absf(x)
		return fail("Unknown function " + name)

# ==============================================================================
# VARIABLES
# ==============================================================================
## Picks a value for every variable. Rolls again (up to ROLL_TRIES) while a condition fails
## or one of `must_work` (the answer's formulas) can't be worked out with those values.
## {"ok", "values": {name: float}, "error"}.
static func roll(variables: Array, must_work: Array = [], degrees:= true) -> Dictionary:
	var specs = variables.filter(func (v): return v is Dictionary && v.has("name"))
	var conditions = variables.filter(func (v): return v is Dictionary && !str(v.get("where", "")).strip_edges().is_empty()) \
		.map(func (v): return str(v["where"]))
	var last_error = ""
	for attempt in ROLL_TRIES:
		var values = {}
		for spec in specs: values[spec["name"]] = pick(spec)
		var fine = true
		for condition in conditions:
			var check = evaluate(condition, values, degrees)
			if !check["ok"]:
				return {"ok": false, "values": values, "error": "Condition: " + check["error"]}
			if check["value"] == 0.0:
				fine = false
				last_error = "The condition \"%s\" is never met" % condition
				break
		if fine:
			for formula in must_work:
				var check = evaluate(formula, values, degrees)
				if !check["ok"]:
					fine = false
					last_error = "{= %s}: %s" % [formula, check["error"]]
					break
		if fine: return {"ok": true, "values": values, "error": ""}
	return {"ok": false, "values": {}, "error": last_error}

## A random value of a variable's range, on its step (1 = whole numbers, 0.5, 0.01...).
static func pick(spec: Dictionary) -> float:
	var low = float(spec.get("min", 0))
	var high = float(spec.get("max", low))
	var step = absf(float(spec.get("step", 1)))
	if high < low:
		var swap = low
		low = high
		high = swap
	if step <= 0.0: return snappedf(randf_range(low, high), 0.0001)
	var count = int(floor((high - low) / step + 1e-9))
	return snappedf(low + step * randi_range(0, count), step_precision(step))

static func step_precision(step: float) -> float:
	var precision = 1.0
	while precision > 1e-9 && !is_equal_approx(snappedf(step, precision), step): precision /= 10.0
	return precision

# ==============================================================================
# TEMPLATES
# ==============================================================================
## "{= d / t} m/s" -> {"texts": ["", " m/s"], "formulas": ["d / t"]}: always one text more
## than formulas, the texts sitting around them.
static func split_template(template: String) -> Dictionary:
	var texts = []
	var formulas = []
	var rest = template
	while true:
		var start = rest.find("{=")
		if start == -1: break
		var end = rest.find("}", start)
		if end == -1: break
		texts.append(rest.substr(0, start))
		formulas.append(rest.substr(start + 2, end - start - 2).strip_edges())
		rest = rest.substr(end + 1)
	texts.append(rest)
	return {"texts": texts, "formulas": formulas}

## The question's text with "{name}" and "{= formula}" filled in.
## `mark` wraps each filled-in number (e.g. "[b]%s[/b]" to show them in bold).
static func render(text: String, values: Dictionary, decimals:= 2, degrees:= true, mark:= "%s") -> String:
	var out = ""
	var rest = text
	while true:
		var start = rest.find("{")
		if start == -1: break
		var end = rest.find("}", start)
		if end == -1: break
		var inside = rest.substr(start + 1, end - start - 1).strip_edges()
		var shown = rest.substr(start, end - start + 1)
		if inside.begins_with("="):
			var result = evaluate(inside.substr(1), values, degrees)
			if result["ok"]: shown = mark % format_number(result["value"], decimals)
		elif values.has(inside):
			shown = mark % format_number(values[inside], 6)
		out += rest.substr(0, start) + shown
		rest = rest.substr(end + 1)
	return out + rest

## An answer alternative with its numbers worked out: {"ok", "texts", "numbers", "shown", "error"}.
static func solve_template(template: String, values: Dictionary, decimals:= 2, degrees:= true) -> Dictionary:
	var parts = split_template(template)
	var numbers = []
	var shown = parts["texts"][0]
	for k in parts["formulas"].size():
		var result = evaluate(parts["formulas"][k], values, degrees)
		if !result["ok"]:
			return {"ok": false, "texts": parts["texts"], "numbers": [], "shown": "",
				"error": "{= %s}: %s" % [parts["formulas"][k], result["error"]]}
		numbers.append(result["value"])
		shown += format_number(result["value"], decimals) + parts["texts"][k + 1]
	return {"ok": true, "texts": parts["texts"], "numbers": numbers, "shown": shown.strip_edges(), "error": ""}

## Up to `decimals` decimals, no trailing zeros; very big or small numbers as "1.5×10^-7".
static func format_number(value: float, decimals:= 2) -> String:
	if is_nan(value) || is_inf(value): return "?"
	var magnitude = absf(value)
	if magnitude != 0.0 && (magnitude >= 1e9 || magnitude < pow(10.0, -decimals) * 0.5):
		var exponent = int(floor(log(magnitude) / log(10.0)))
		var mantissa = value / pow(10.0, exponent)
		return trim_number(String.num(mantissa, maxi(decimals, 2))) + "×10^" + str(exponent)
	return trim_number(String.num(snappedf(value, pow(10.0, -decimals)), decimals))

static func trim_number(text: String) -> String:
	if text.contains("."):
		text = text.rstrip("0").rstrip(".")
	return "0" if text == "-0" else text

# ==============================================================================
# GRADING
# ==============================================================================
## Whether a keyed-in number counts as the expected one: within half a unit of the last
## decimal shown, or within `tolerance` percent of it.
static func number_fits(given: float, expected: float, decimals:= 2, tolerance:= 0.0) -> bool:
	if is_nan(given): return false
	var margin = maxf(0.5 * pow(10.0, -decimals), absf(expected) * tolerance / 100.0)
	return absf(given - expected) <= margin + 1e-9 * maxf(1.0, absf(expected))

## The words around numbers, ready to compare: spaced operators ("m/s" = "m / s"), one space.
static func normalize_words(text: String, strict:= false) -> String:
	text = text.replace("²", "^2").replace("³", "^3")
	for glyph in ["/", "*", "·", "×", "^", "(", ")"]: text = text.replace(glyph, " " + glyph + " ")
	var words = Array(text.split(" ", false))
	var out = " ".join(PackedStringArray(words))
	return out if strict else out.to_lower()

static func words_fit(given: String, expected: String, strict:= false, synonyms = null) -> bool:
	var a = normalize_words(given, strict)
	var b = normalize_words(expected, strict)
	if a == b: return true
	if a.is_empty() || b.is_empty() || synonyms == null: return false
	return synonyms.phrase_match(a, b, strict)

## Grades an attempt against every alternative.
##   numbers: what each calculator gap worked out to (NAN if blank or broken).
##   texts:   what was written around them (one more than numbers, "" where there's no field).
## Returns {"right", "best" (alternative index), "numbers_ok": [bool], "texts_ok": [bool],
##   "expected": the best alternative solved (see solve_template)}.
static func grade(numbers: Array, texts: Array, alternatives: Array, values: Dictionary,
		settings: Dictionary, synonyms = null) -> Dictionary:
	var decimals = int(settings.get("decimals", 2))
	var tolerance = float(settings.get("tolerance", 0.0))
	var strict = bool(settings.get("strict", false))
	var degrees = bool(settings.get("degrees", true))
	var best = {"right": false, "best": -1, "numbers_ok": [], "texts_ok": [], "expected": {}, "score": -1}
	for index in alternatives.size():
		var solved = solve_template(str(alternatives[index]), values, decimals, degrees)
		if !solved["ok"] || solved["numbers"].size() != numbers.size(): continue
		var numbers_ok = []
		for k in numbers.size():
			numbers_ok.append(number_fits(float(numbers[k]), solved["numbers"][k], decimals, tolerance))
		var texts_ok = []
		for k in solved["texts"].size():
			var given = str(texts[k]) if k < texts.size() else ""
			texts_ok.append(words_fit(given, solved["texts"][k], strict, synonyms))
		var score = numbers_ok.count(true) * 10 + texts_ok.count(true)
		var right = !numbers_ok.has(false) && !texts_ok.has(false)
		if right || score > best["score"]:
			best = {"right": right, "best": index, "numbers_ok": numbers_ok, "texts_ok": texts_ok,
				"expected": solved, "score": score}
		if right: break
	best.erase("score")
	return best

## Problems with how a question is written, for the editor. Empty when it's fine.
static func problems(question: String, variables: Array, alternatives: Array, degrees:= true) -> Array:
	var out = []
	var names = []
	for spec in variables:
		if !(spec is Dictionary) || !spec.has("name"): continue
		var name = str(spec["name"])
		if !name.is_valid_ascii_identifier():
			out.append("\"%s\" isn't a usable name (letters, digits and _, not starting with a digit)" % name)
		elif name in FUNCTIONS || name in ["pi", "e"]:
			out.append("\"%s\" is taken by the calculator" % name)
		elif name in names:
			out.append("There are two variables called \"%s\"" % name)
		names.append(name)
		if float(spec.get("step", 1)) < 0: out.append("%s: the step can't be negative" % name)
	var filled = alternatives.filter(func (a): return !str(a).strip_edges().is_empty())
	if filled.is_empty(): out.append("The answer is empty")
	var gap_count = -1
	for alternative in filled:
		var parts = split_template(str(alternative))
		if parts["formulas"].is_empty(): out.append("\"%s\" has no {= formula}" % alternative)
		if gap_count != -1 && parts["formulas"].size() != gap_count:
			if !out.has("Every alternative needs the same number of {= formulas}"):
				out.append("Every alternative needs the same number of {= formulas}")
		gap_count = parts["formulas"].size()
		for formula in parts["formulas"]:
			for name in names_in(formula):
				if !(name in names): out.append("{= %s} uses \"%s\", which isn't a variable" % [formula, name])
	var rest = question
	while rest.contains("{"):
		var start = rest.find("{")
		var end = rest.find("}", start)
		if end == -1:
			out.append("A { in the question is never closed")
			break
		var inside = rest.substr(start + 1, end - start - 1).strip_edges()
		if inside.begins_with("="):
			for name in names_in(inside.substr(1)):
				if !(name in names): out.append("The question uses \"%s\", which isn't a variable" % name)
		elif !(inside in names):
			out.append("The question shows {%s}, which isn't a variable" % inside)
		rest = rest.substr(end + 1)
	return out
