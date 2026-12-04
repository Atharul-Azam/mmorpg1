extends RefCounted
## Geometry of a melee swing: a box in front of the attacker.

const REACH := 20.0
const HALF_WIDTH := 10.0
const BEHIND := 4.0


static func contains(origin: Vector2, facing: Vector2, target: Vector2, radius: float) -> bool:
	var offset := target - origin
	var forward := offset.dot(facing)
	var sideways := absf(offset.cross(facing))
	return forward >= -BEHIND and forward <= REACH + radius and sideways <= HALF_WIDTH + radius
