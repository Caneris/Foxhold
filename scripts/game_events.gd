extends Node
## Global event bus (autoload "GameEvents"). Only signals: gameplay code emits
## them, effect upgrade cards (UpgradeEffect) react to them. Effects never know
## each other; combos arise when an effect causes a new event.
##
## Damage sources (StringName): &"click", &"knight", &"archer", &"bounce"
## (Ricochet), &"thorns" (Thorn Heart), &"fire" (Ember/Burn), &"lightning"
## (Spark/Shockfrost), &"shatter" (Shatter), &"other" (default, e.g. debug kills).

signal enemy_hit(enemy: Node, amount: float, source: StringName)
## Exactly once per enemy, with the source of the killing blow
signal enemy_killed(enemy: Node, source: StringName)
signal heart_damaged(amount: float, attacker: Node)      # attacker may be null
signal heart_healed(amount: float, source: StringName)
signal wall_damaged(wall: Node, amount: float, attacker: Node)
## Once per finished wave (at the start of the following build phase)
signal wave_completed(wave_number: int)
## Emitted whenever the set of living foxlings changes (spawned or house destroyed)
signal foxlings_changed
