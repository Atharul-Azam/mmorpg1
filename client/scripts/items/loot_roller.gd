extends RefCounted
## Rolls a monster's loot table. Each entry is rolled independently.


static func roll(table: Array, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var drops: Array[Dictionary] = []
	for entry: Dictionary in table:
		var chance := float(entry.get("chance", 0.0))
		if chance <= 0.0 or rng.randf() > chance:
			continue
		var low := int(entry.get("min", 1))
		var count := rng.randi_range(low, maxi(low, int(entry.get("max", low))))
		if count > 0:
			drops.append({"id": str(entry["item"]), "count": count})
	return drops
