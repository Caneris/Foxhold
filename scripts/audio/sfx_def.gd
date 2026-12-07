class_name SfxDef
extends Resource
## Sound definition for the central Sfx autoload.
## Each sound ID has one .tres in Resources/sfx/ holding its AudioStream
## (usually an AudioStreamRandomizer) and mix/throttling parameters.

@export var id: StringName = &""
@export var stream: AudioStream
@export var bus: StringName = &"SFX"
@export_range(-40.0, 12.0, 0.5) var volume_db: float = 0.0
@export var max_voices: int = 4
@export var min_interval: float = 0.03
