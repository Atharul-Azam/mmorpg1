extends RefCounted
## Pure movement rules, kept apart from input and visuals so the server can
## mirror them when it becomes authoritative.

const SPEED := 80.0  # pixels per second


static func velocity_for(direction: Vector2) -> Vector2:
	return direction.limit_length(1.0) * SPEED
