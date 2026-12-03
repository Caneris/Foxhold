class_name KeyHint
extends TextureRect
## Pixel key cap next to the bottom panel that shows which key moves the
## camera (A / D). While the key's action is held, the cap is shown pressed.

## Input action this key stands for (e.g. camera_left)
@export var action: StringName
@export var normal_texture: Texture2D
@export var pressed_texture: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture = normal_texture


func _process(_delta: float) -> void:
	var pressed := action != &"" and Input.is_action_pressed(action)
	texture = pressed_texture if pressed else normal_texture
