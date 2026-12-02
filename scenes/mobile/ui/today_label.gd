extends Label

## "MONDAY, 1 DECEMBER" above a large title, like the Today views on iOS.

const DAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August",
	"September", "October", "November", "December"]

func _ready() -> void:
	var date = Time.get_datetime_dict_from_system()
	text = ("%s, %d %s" % [DAYS[date["weekday"]], date["day"], MONTHS[date["month"] - 1]]).to_upper()
