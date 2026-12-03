class_name SyncCompare
extends RefCounted

## How a question on this device relates to its copy in the cloud (same id, same subject).
##
## status:
##   "new"       only here (or only in the cloud, when looking from the cloud side)
##   "same"      identical
##   "progress"  same question, only study progress differs (levels, hits…)
##   "changed"   same question, edited on one side (similar enough to be the same one)
##   "conflict"  the two copies barely look alike: probably two different questions that got
##               the same id (two devices, or the app and the website). Shown with a "!".
## score: 0..1, how alike the content is. reasons: what differs, for the "!" tooltip.

## Fields that are study progress, not the question itself.
const PROGRESS = ["experience_level", "experience", "is_level_up_queued", "appearances", "hits", "misses",
	"hit_streak", "miss_streak", "last_time_leveled", "level_history", "alt_stats"]
## Never compared (bookkeeping).
const IGNORED = ["last_time_edited", "id", "subject_id"]
## Below this the copies are treated as different questions.
const CONFLICT_BELOW = 0.6

static func compare(local: Dictionary, cloud: Dictionary) -> Dictionary:
	if local.is_empty() || cloud.is_empty(): return {"status": "new", "score": 0.0, "reasons": []}
	local = Cloud.whole_numbers(local)
	cloud = Cloud.whole_numbers(cloud)
	var content_same = true
	var progress_same = true
	for key in _keys(local, cloud):
		if key in IGNORED: continue
		var same = JSON.stringify(local.get(key)) == JSON.stringify(cloud.get(key))
		if same: continue
		if key in PROGRESS: progress_same = false
		else: content_same = false
	if content_same:
		return {"status": "same" if progress_same else "progress", "score": 1.0, "reasons": [] if progress_same else ["study progress"]}

	var reasons: Array = []
	var text_score = similarity(first_text(local), first_text(cloud))
	if text_score < 0.999: reasons.push_back("question text %d%% alike" % roundi(text_score * 100))
	var answer_score = jaccard(answer_words(local), answer_words(cloud))
	if answer_score < 0.999: reasons.push_back("answers %d%% alike" % roundi(answer_score * 100))
	var type_score = 1.0 if _types(local) == _types(cloud) else 0.0
	if type_score < 1.0: reasons.push_back("types %s vs %s" % [", ".join(_types(local)), ", ".join(_types(cloud))])
	var level_score = 1.0 if int(local.get("level", 1)) == int(cloud.get("level", 1)) else 0.5
	if level_score < 1.0: reasons.push_back("level %d vs %d" % [int(local.get("level", 1)), int(cloud.get("level", 1))])
	# The same question keeps its creation time on every copy; two questions that share an id don't.
	var created_score = 1.0 if absf(float(local.get("created_at", 0)) - float(cloud.get("created_at", 0))) < 2.0 else 0.0
	if created_score < 1.0: reasons.push_back("created at different times")
	var score = text_score * 0.4 + answer_score * 0.25 + type_score * 0.1 + level_score * 0.05 + created_score * 0.2
	return {"status": "conflict" if score < CONFLICT_BELOW else "changed", "score": score, "reasons": reasons}

static func _keys(a: Dictionary, b: Dictionary) -> Array:
	var out = {}
	for k in a: out[k] = true
	for k in b: out[k] = true
	return out.keys()

static func _types(d: Dictionary) -> Array:
	return ["open", "choice", "table", "label", "connect", "schema"].filter(func (t): return bool(d.get("is_" + t, false)))

static func first_text(d: Dictionary) -> String:
	var q = d.get("question", [])
	return normalize(str(q[0]) if q is Array && !q.is_empty() else str(q))

static func normalize(text: String) -> String:
	return " ".join(text.to_lower().replace("{_}", " ").split(" ", false)).strip_edges()

static func answer_words(d: Dictionary) -> Array:
	var words = []
	for list in [d.get("answer", []), d.get("choices", [])]:
		if !(list is Array): continue
		for entry in list:
			if entry is Dictionary:
				for text in entry.get("texts", []): words.append_array(normalize(str(text)).split(" ", false))
	return words

## 0..1 by edit distance (Levenshtein), for short texts; word overlap for long ones.
static func similarity(a: String, b: String) -> float:
	if a == b: return 1.0
	if a.is_empty() || b.is_empty(): return 0.0
	if a.length() > 300 || b.length() > 300: return jaccard(a.split(" ", false), b.split(" ", false))
	var prev: Array = range(b.length() + 1)
	for i in range(1, a.length() + 1):
		var cur: Array = [i]
		for j in range(1, b.length() + 1):
			var cost = 0 if a[i - 1] == b[j - 1] else 1
			cur.push_back(mini(mini(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost))
		prev = cur
	return 1.0 - float(prev[b.length()]) / maxi(a.length(), b.length())

static func jaccard(a: Array, b: Array) -> float:
	if a.is_empty() && b.is_empty(): return 1.0
	var sa = {}
	var sb = {}
	for x in a: sa[x] = true
	for x in b: sb[x] = true
	var common = 0
	for x in sa:
		if sb.has(x): common += 1
	return float(common) / (sa.size() + sb.size() - common)
