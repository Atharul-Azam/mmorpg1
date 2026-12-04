extends RefCounted
## The one damage formula, shared by players and monsters.


## A real attack always does at least 1 damage.
static func calculate(attack: int, defense: int) -> int:
	if attack <= 0:
		return 0
	return maxi(1, attack - maxi(0, defense))
