extends Label

## The thought of the day: the same one all day (in the User's timezone), a new one tomorrow.
## Days walk through every quote in a shuffled order before any repeats.

@export var quotes: PackedStringArray

func _ready() -> void:
	if quotes.size() > 0:
		text = "\"" + quotes[today_index(quotes.size())] + "\""

static func today_index(count: int) -> int:
	var offset = Main.data.get_timezone_offset_seconds() if Main != null && Main.data != null else 0
	var day = int(floor((Time.get_unix_time_from_system() + offset) / 86400.0))
	# One shuffled round per `count` days, the same on every run.
	var order = range(count)
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(floori(day / float(count)))
	for i in range(count - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var swap = order[i]
		order[i] = order[j]
		order[j] = swap
	return order[posmod(day, count)]
