class_name UpgradePool
extends Resource
## All upgrade cards that can be offered (one .tres per card in
## res://Resources/upgrades/). Listed explicitly instead of loading a folder
## with DirAccess, which is unreliable in exported builds.

@export var upgrades: Array[UpgradeData] = []
