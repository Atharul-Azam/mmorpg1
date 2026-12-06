// Shared ground loot: anyone may collect a drop, and the first valid request wins.
function emit(world: World, op: number, body: { [key: string]: any }, to?: string): void {
    world.events.push({ op: op, body: body, to: to || null });
}

function newId(world: World, prefix: string): string {
    world.nextId++;
    return prefix + world.nextId;
}

function publicDrop(drop: Drop): object {
    return { id: drop.id, item: drop.item, count: drop.count, x: drop.x, y: drop.y };
}

function rollLoot(table: LootEntry[], random: Random): Stack[] {
    var result: Stack[] = [];
    for (var i = 0; i < table.length; i++) {
        var entry = table[i];
        if (entry.chance <= 0 || random() >= entry.chance) {
            continue;
        }
        var low = entry.min || 1;
        var high = Math.max(low, entry.max || low);
        result.push({ id: entry.item, count: low + Math.floor(random() * (high - low + 1)) });
    }
    return result;
}

function removeDrop(world: World, drop: Drop, by: string, amount: number): void {
    delete world.drops[drop.id];
    emit(world, OP_LOOT_REMOVED, { id: drop.id, by: by, item: drop.item, amount: amount, remaining: 0 });
}

function addDrop(world: World, item: string, count: number, x: number, y: number, now: number): Drop {
    var ids = Object.keys(world.drops);
    if (ids.length >= MAX_DROPS) {
        removeDrop(world, world.drops[ids[0]], "", 0); // oldest first
    }
    var drop: Drop = { id: newId(world, "d"), item: item, count: count, x: x, y: y, expiresAt: now + DROP_LIFETIME_MS };
    world.drops[drop.id] = drop;
    emit(world, OP_LOOT_SPAWNED, { drop: publicDrop(drop) });
    return drop;
}

// Spreads several drops around a point, never into solid tiles.
function scatterLoot(world: World, loot: Stack[], x: number, y: number, now: number): void {
    for (var i = 0; i < loot.length; i++) {
        var angle = (2 * Math.PI * i) / loot.length;
        var radius = loot.length > 1 ? 8 : 0;
        var dx = x + Math.cos(angle) * radius;
        var dy = y + Math.sin(angle) * radius;
        var free = boxIsFree(dx, dy);
        addDrop(world, loot[i].id, loot[i].count, free ? dx : x, free ? dy : y, now);
    }
}

// Returns "" on success, otherwise why nothing was collected.
function collectDrop(world: World, sessionId: string, actor: Actor, dropId: any): string {
    var character = world.characters[actor.userId];
    if (isDead(character)) {
        return "dead";
    }
    if (typeof dropId !== "string" || !world.drops.hasOwnProperty(dropId)) {
        return "gone";
    }
    var drop = world.drops[dropId];
    var dx = drop.x - actor.x;
    var dy = drop.y - actor.y;
    if (dx * dx + dy * dy > PICKUP_RADIUS * PICKUP_RADIUS) {
        return "too_far";
    }
    var left = addItem(character, drop.item, drop.count);
    var taken = drop.count - left;
    if (taken === 0) {
        return "inventory_full";
    }
    drop.count = left;
    if (left === 0) {
        removeDrop(world, drop, sessionId, taken);
    } else {
        emit(world, OP_LOOT_REMOVED, { id: drop.id, by: sessionId, item: drop.item, amount: taken, remaining: left });
    }
    return "";
}

function expireDrops(world: World, now: number): void {
    for (var id in world.drops) {
        if (now >= world.drops[id].expiresAt) {
            removeDrop(world, world.drops[id], "", 0);
        }
    }
}
