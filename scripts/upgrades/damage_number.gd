class_name DamageNumber
extends Label
## Small, quickly fading number in the game world (damage of effect cards, fire,
## stolen gold). Look and animation come from Juice.pop_number, the colour is
## the caller's.

## Point above the target the number is centred on
const OFFSET := Vector2(0, -12)


static func spawn(parent: Node, at: Vector2, amount: float, color: Color) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var label := DamageNumber.new()
	label.text = str(snappedf(amount, 0.1)).trim_suffix(".0")
	label.z_index = 50
	parent.add_child(label)
	label.global_position = at + OFFSET
	Juice.pop_number(label, color, Juice.number_pop_effect)
