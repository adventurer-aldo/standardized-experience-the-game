extends Panel

@export var data_subject_scene: PackedScene
@export var freestyle_scene: PackedScene
@export var journey_scene: PackedScene

func _ready() -> void:
	Soundtrack.play(&"main_menu", $BGM)
	$Overlay/ScrollLoopAnim.play("scroll")
	Main.wipe_out()
	add_pop_quiz()

## Shows up on its own, under the illustration, when there's something to ask.
func add_pop_quiz() -> void:
	# The phone has its own, larger, question sheet.
	var pop = PopQuiz.make(load(Main.scene_path("open_attempt")))
	if pop == null: return
	# PopQuizSlot marks where it goes in each layout (PC or phone).
	pop.set_anchors_preset(Control.PRESET_FULL_RECT)
	$PopQuizSlot.add_child(pop)

func _on_sync_button_focus_entered() -> void:
	$CursorSFX.play()
	$Outline/Mask/Texture.texture = load("res://graphics/backgrounds/library.png")
	$ChangeIlust.play("slide_in")

func _on_sync_pressed() -> void:
	$SelectSFX.play()
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("sync")

func _on_scroll_loop_anim_animation_finished(_anim_name: StringName) -> void:
	$Overlay/ScrollLoopAnim.play("scroll")

func _on_journey_button_focus_entered() -> void:
	$CursorSFX.play()
	$Outline/Mask/Texture.texture = load("res://graphics/backgrounds/journey.png")
	$ChangeIlust.play("slide_in")

func _on_subjects_button_focus_entered() -> void:
	$CursorSFX.play()
	$Outline/Mask/Texture.texture = load("res://graphics/backgrounds/library.png")
	$ChangeIlust.play("slide_in")

func _on_freestyle_button_focus_entered() -> void:
	$CursorSFX.play()
	$Outline/Mask/Texture.texture = load("res://graphics/backgrounds/freestyle.png")
	$ChangeIlust.play("slide_in")

func _on_rest_button_focus_entered() -> void:
	$CursorSFX.play()
	$Outline/Mask/Texture.texture = load("res://graphics/backgrounds/rest.png")
	$ChangeIlust.play("slide_in")

func _on_user_button_focus_entered() -> void:
	$CursorSFX.play()
	$Outline/Mask/Texture.texture = load("res://graphics/backgrounds/rest.png")
	$ChangeIlust.play("slide_in")

func _on_user_pressed() -> void:
	$SelectSFX.play()
	UserSettings.open(self)

func _on_subjects_pressed() -> void:
	$SelectSFX.play()
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("library")
	
	# add_child(data_subject_scene.instantiate())

func _on_exit_pressed() -> void:
	$SelectSFX.play()
	Main.wipe_in(Color.BLACK)
	# $ScreenDim.announce_text("You're about to leave, but we'll see you soon!")
	$Voice.random_play("exit")
	await $Voice.finished
	get_tree().quit()

func _on_freestyle_button_pressed() -> void:
	$SelectSFX.play()
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("freestyle")


func _on_journey_button_pressed() -> void:
	$SelectSFX.play()
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("journey")
