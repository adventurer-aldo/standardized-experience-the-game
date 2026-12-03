class_name Profile
extends RefCounted

## Who's playing, for anything that shows them: their photo, else their chosen character
## (the website's default avatars), else nothing (callers show initials).

const AVATAR_COUNT = 10

static func avatar_path(n: int) -> String:
	return "res://graphics/avatars/%d.svg" % n

## The picture to show, or null for initials.
static func avatar_texture() -> Texture2D:
	if Main == null || Main.data == null: return null
	var path: String = Main.data.profile_picture_path
	if !path.is_empty() && FileAccess.file_exists(path):
		var image = Image.load_from_file(path)
		if image != null && !image.is_empty(): return ImageTexture.create_from_image(image)
	var avatar: String = Main.data.profile_avatar
	if avatar.begins_with("default:"):
		var n = int(avatar.trim_prefix("default:"))
		if n >= 1 && n <= AVATAR_COUNT: return load(avatar_path(n))
	return null

static func initials() -> String:
	if Main == null || Main.data == null: return "?"
	var out = ""
	for part in [Main.data.first_name, Main.data.last_name]:
		var p = str(part).strip_edges()
		if !p.is_empty(): out += p.left(1).to_upper()
	return out if !out.is_empty() else "?"
