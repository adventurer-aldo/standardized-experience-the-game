class_name MediaView
extends RefCounted

## Shows a mediaset's contents (full resolution) inside a container: images fitted (never
## enlarged), sounds and videos with a play button.

static func fill(into: Container, media: Mediaset, max_size: Vector2) -> void:
	for texture in media.images:
		if texture == null: continue
		var image = TextureRect.new()
		image.texture = texture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var scale = minf(1.0, minf(max_size.x / texture.get_width(), max_size.y / texture.get_height()))
		image.custom_minimum_size = Vector2(texture.get_width(), texture.get_height()) * scale
		into.add_child(image)
	for stream in media.sounds:
		if stream != null: into.add_child(sound_button(stream))
	for video in media.videos:
		if video != null: into.add_child(video_player(video, max_size))
	if media.get_kind() == "empty":
		var label = Label.new()
		label.text = "Nothing in this media."
		into.add_child(label)

static func sound_button(stream: AudioStream) -> Button:
	var player = AudioStreamPlayer.new()
	player.stream = stream
	var button = Button.new()
	button.text = "▶ Play sound"
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_child(player)
	button.pressed.connect(func ():
		if player.playing:
			player.stop()
			button.text = "▶ Play sound"
		else:
			player.play()
			button.text = "■ Stop sound")
	player.finished.connect(func (): button.text = "▶ Play sound")
	return button

static func video_player(video: VideoStream, max_size: Vector2) -> Control:
	var box = VBoxContainer.new()
	var player = VideoStreamPlayer.new()
	player.stream = video
	player.expand = true
	player.custom_minimum_size = Vector2(minf(640, max_size.x), minf(360, max_size.y))
	box.add_child(player)
	var button = Button.new()
	button.text = "▶ Play video"
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(func ():
		if player.is_playing():
			player.stop()
			button.text = "▶ Play video"
		else:
			player.play()
			button.text = "■ Stop video")
	player.finished.connect(func (): button.text = "▶ Play video")
	box.add_child(button)
	return box
