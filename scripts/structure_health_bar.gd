class_name StructureHealthBar
extends ProgressBar
## HP bar of the player's own structures (heart, walls): theme type variation
## "StructureHealthBar" in world_theme.tres (dark pixel frame, green fill, so
## it reads differently from the thin red enemy bars). flash() is the damage
## feedback: a short flash and a 1 px shake in whole pixel steps.

const FLASH_COLOR := Color(2.5, 2.5, 2.5, 1)
const FLASH_TIME := 0.2
const SHAKE_STEP_TIME := 0.04

var _flash_tween: Tween
var _shake_tween: Tween
## x the shake returns to (the bar's x when it was not shaking)
var _rest_x: float


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## True while the bar shakes (its owner must not move it then)
func is_shaking() -> bool:
	return _shake_tween != null and _shake_tween.is_running()


func flash() -> void:
	if not is_shaking():
		_rest_x = position.x
	if _flash_tween:
		_flash_tween.kill()
	if _shake_tween:
		_shake_tween.kill()
	modulate = FLASH_COLOR
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", Color.WHITE, FLASH_TIME)
	_shake_tween = create_tween()
	for dx in [1.0, -1.0, 1.0, 0.0]:
		_shake_tween.tween_callback(func(): position.x = _rest_x + dx).set_delay(SHAKE_STEP_TIME)
