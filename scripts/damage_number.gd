extends Label
## Damage number of a click hit (main.gd) or "BLOCK" (base_enemy.gd). Created in
## code: preload this script, call new(), set position to the hit point
## (parent-local) and add it. Look and animation come from Juice.pop_number.

var amount: float = 0.0
## Shown instead of the amount (e.g. "BLOCK")
var text_override: String = ""
var color: Color = Juice.COLOR_YELLOW
## Scale the number pops in from (shrinks to 1)
var pop_start: float = Juice.number_pop_normal
var font_size: int = Juice.NUMBER_FONT_SIZE


func _ready() -> void:
	# whole numbers without ".0" (click damage is a float because of multipliers)
	if not text_override.is_empty():
		text = text_override
	else:
		text = str(int(amount)) if is_equal_approx(amount, roundf(amount)) else "%.1f" % amount
	z_index = 10
	Juice.pop_number(self, color, pop_start, font_size)
