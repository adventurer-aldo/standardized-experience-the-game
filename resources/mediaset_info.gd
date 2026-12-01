@tool
extends Resource
class_name MediasetInfo

## A small companion to a Mediaset: what it is, where it's used and a low-res thumbnail.
## Lists load these instead of the full media, which can be large.
## Saved at user://mediasets/info/<id>.res

@export var id: int
## "image", "sound", "video" or "empty".
@export var kind:= "empty"
@export var created_at:= 0.0
@export var subject_id:= 0
@export var question_id:= 0
## The question's text when the media was attached (for searching and sorting).
@export var caption:= ""
@export var thumbnail: ImageTexture
## Size of the full image, when it's one.
@export var full_size:= Vector2i.ZERO
