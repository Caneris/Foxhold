extends EnemyProjectile
class_name ArcProjectile
## Thrown projectile of ranged enemies: flies in a slight arc (launch velocity
## aimed so that the arc passes through the target point). Either turns with
## its flight direction or spins around itself (spin_speed, e.g. an axe).
## Hits and Thorn Heart rule as EnemyProjectile.

## Downward pull in px/s^2 (small: a flat arc)
@export var fall_gravity: float = 120.0
## Degrees per second around itself (0 = point along the flight direction)
@export var spin_speed: float = 0.0


func launch(target_point: Vector2) -> void:
	var to_target := target_point - global_position
	var flight_time := maxf(absf(to_target.x) / speed, 0.05)
	# vy so that y(t) = vy * t + g/2 * t^2 reaches the target height at flight_time
	var vy := (to_target.y - 0.5 * fall_gravity * flight_time * flight_time) / flight_time
	velocity = Vector2(to_target.x / flight_time, vy)
	if is_zero_approx(spin_speed):
		rotation = velocity.angle()
	else:
		# the sprite looks to the right: thrown to the left it is mirrored
		if velocity.x < 0.0:
			scale.x = -absf(scale.x)


func _physics_process(delta: float) -> void:
	velocity.y += fall_gravity * delta
	position += velocity * delta
	if is_zero_approx(spin_speed):
		rotation = velocity.angle()
	else:
		# spins forward in the throw direction
		rotation += deg_to_rad(spin_speed) * delta * signf(scale.x)
