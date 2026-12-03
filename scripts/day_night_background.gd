extends Node2D
## Day/night for the parallax background: day while the player builds, night
## while a wave runs. Every Parallax2D layer gets a day copy of its sprite
## (texture "<name>_day.png" next to the night one) on top, and the switch
## fades that copy in or out, so both versions scroll and repeat together.

## Length of the fade between day and night in seconds
@export var transition_time: float = 2.5
@export var enemy_spawner_path: NodePath

var _day_sprites: Array[Sprite2D] = []
var _tween: Tween


func _ready() -> void:
	for layer in get_children():
		var night := layer.get_node_or_null("Sprite") as Sprite2D
		if night == null or night.texture == null:
			continue
		var day_path := night.texture.resource_path.replace(".png", "_day.png")
		if not ResourceLoader.exists(day_path):
			push_warning("No day version of the background layer: " + day_path)
			continue
		var day := night.duplicate() as Sprite2D
		day.name = "DaySprite"
		day.texture = load(day_path)
		layer.add_child(day)
		_day_sprites.append(day)

	# the game starts in a build phase: day right away, no fade
	_set_day_amount(1.0)
	var spawner := get_node_or_null(enemy_spawner_path)
	if spawner:
		spawner.wave_starting.connect(fade_to_night)
		spawner.build_phase_started.connect(func(_n, _plan): fade_to_day())


func fade_to_day() -> void:
	_fade_to(1.0)


func fade_to_night() -> void:
	_fade_to(0.0)


func _fade_to(target: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_day_amount, _get_day_amount(), target, transition_time)


func _get_day_amount() -> float:
	return _day_sprites[0].modulate.a if not _day_sprites.is_empty() else 0.0


func _set_day_amount(amount: float) -> void:
	for sprite in _day_sprites:
		sprite.modulate.a = amount
