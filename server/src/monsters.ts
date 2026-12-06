// Server monster AI and spawning.
var STATE_IDLE = 0;
var STATE_CHASE = 1;
var STATE_ATTACK = 2;
var STATE_HURT = 3;
var STATE_RETURN = 4;

function distanceBetween(ax: number, ay: number, bx: number, by: number): number {
    return Math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));
}

function publicMonster(monster: Monster): object {
    return {
        id: monster.id, type: monster.type, x: monster.x, y: monster.y, hp: monster.hp,
        maxHp: GAME_MONSTERS[monster.type].max_hp, state: monster.state, right: monster.right,
    };
}

function isTargetable(world: World, actors: Actors, sessionId: string, now: number): boolean {
    var actor = actors[sessionId];
    if (!actor) {
        return false;
    }
    var character = world.characters[actor.userId];
    return !isDead(character) && now >= character.protectedUntil;
}

function nearestTarget(world: World, actors: Actors, monster: Monster, now: number): string {
    var best = "";
    var bestDistance = GAME_MONSTERS[monster.type].detect_range;
    for (var sessionId in actors) {
        var distance = distanceBetween(monster.x, monster.y, actors[sessionId].x, actors[sessionId].y);
        if (distance <= bestDistance && isTargetable(world, actors, sessionId, now)) {
            best = sessionId;
            bestDistance = distance;
        }
    }
    return best;
}

function moveMonster(monster: Monster, goal: Vec, speed: number, now: number, seconds: number): void {
    if (isLineClear(monster, goal)) {
        monster.waypointX = goal.x;
        monster.waypointY = goal.y;
        monster.repathAt = 0;
    } else if (now >= monster.repathAt ||
            distanceBetween(monster.x, monster.y, monster.waypointX, monster.waypointY) < 1) {
        var point = nextWaypoint(monster, goal);
        monster.waypointX = point.x;
        monster.waypointY = point.y;
        monster.repathAt = now + MONSTER_REPATH_MS;
    }
    var dx = monster.waypointX - monster.x;
    var dy = monster.waypointY - monster.y;
    var length = Math.sqrt(dx * dx + dy * dy);
    if (length < 0.01) {
        return;
    }
    var next = stepPosition(monster, { x: dx / length, y: dy / length }, seconds, Math.min(speed, length / seconds));
    if (Math.abs(dx) > 1) {
        monster.right = dx > 0;
    }
    monster.x = next.x;
    monster.y = next.y;
}

function damagePlayer(world: World, actors: Actors, monster: Monster, sessionId: string, now: number): void {
    var character = world.characters[actors[sessionId].userId];
    var lost = Math.min(character.hp, calculateDamage(GAME_MONSTERS[monster.type].attack, defensePower(character)));
    character.hp -= lost;
    character.dirty = true;
    if (character.hp === 0) {
        character.respawnAt = now + PLAYER_RESPAWN_MS;
    }
    emit(world, OP_MONSTER_ATTACK, { id: monster.id, sid: sessionId, amount: lost, hp: character.hp });
}

function updateMonster(world: World, actors: Actors, monster: Monster, tick: number, now: number): void {
    var def = GAME_MONSTERS[monster.type];
    var seconds = TICK_MS / 1000;
    if (monster.state === STATE_HURT) {
        if (now < monster.hurtUntil) {
            return;
        }
        monster.state = STATE_CHASE;
    }
    var fromHome = distanceBetween(monster.x, monster.y, monster.homeX, monster.homeY);
    var leash = def.aggro_range * LEASH_FACTOR;

    if (monster.state === STATE_IDLE || monster.state === STATE_RETURN) {
        // A returning monster only re-engages once it is well back inside its area.
        if (tick % AI_THINK_TICKS === 0 && (monster.state === STATE_IDLE || fromHome < leash / 2)) {
            var found = nearestTarget(world, actors, monster, now);
            if (found !== "") {
                monster.target = found;
                monster.state = STATE_CHASE;
            }
        }
        if (monster.state === STATE_RETURN) {
            if (fromHome < 4) {
                monster.state = STATE_IDLE;
            } else {
                moveMonster(monster, { x: monster.homeX, y: monster.homeY }, def.speed, now, seconds);
            }
        }
        if (monster.state !== STATE_CHASE) {
            return;
        }
    }

    var target = actors[monster.target];
    if (!isTargetable(world, actors, monster.target, now) || fromHome > leash ||
            distanceBetween(monster.x, monster.y, target.x, target.y) > def.aggro_range) {
        monster.target = "";
        monster.engaged = false;
        monster.state = STATE_RETURN;
        return;
    }
    // No hits through fences: striking needs a clear line as well as range.
    var distance = distanceBetween(monster.x, monster.y, target.x, target.y);
    if (distance > def.attack_range || !isLineClear(monster, target)) {
        monster.engaged = false;
        monster.state = STATE_CHASE;
        moveMonster(monster, target, def.speed, now, seconds);
        return;
    }
    monster.state = STATE_ATTACK;
    monster.right = target.x > monster.x;
    if (!monster.engaged) {
        monster.engaged = true;
        monster.nextAttackAt = Math.max(monster.nextAttackAt, now + MONSTER_WIND_UP_MS);
    }
    if (now >= monster.nextAttackAt) {
        monster.nextAttackAt = now + def.attack_cooldown * 1000;
        damagePlayer(world, actors, monster, monster.target, now);
    }
}

function spawnMonster(world: World, type: string, area: number, x: number, y: number): Monster {
    var monster: Monster = {
        id: newId(world, "m"), type: type, area: area, x: x, y: y, homeX: x, homeY: y,
        hp: GAME_MONSTERS[type].max_hp, state: STATE_IDLE, right: false, target: "", engaged: false,
        nextAttackAt: 0, hurtUntil: 0, waypointX: x, waypointY: y, repathAt: 0, damagers: {}, sent: "",
    };
    world.monsters[monster.id] = monster;
    return monster;
}

// Spawns one monster in the area if a walkable cell away from every player exists.
function spawnInArea(world: World, actors: Actors, index: number, random: Random): Monster | null {
    var def = GAME_SPAWNS[index];
    var candidates: Vec[] = [];
    for (var row = def.rect[1]; row < def.rect[1] + def.rect[3]; row++) {
        for (var column = def.rect[0]; column < def.rect[0] + def.rect[2]; column++) {
            var point = feetPosition(column, row);
            if (isSolidTile(column, row)) {
                continue;
            }
            var clear = true;
            for (var sessionId in actors) {
                if (distanceBetween(point.x, point.y, actors[sessionId].x, actors[sessionId].y)
                        < SPAWN_MIN_PLAYER_DISTANCE) {
                    clear = false;
                    break;
                }
            }
            if (clear) {
                candidates.push(point);
            }
        }
    }
    if (candidates.length === 0) {
        return null;
    }
    var chosen = candidates[Math.floor(random() * candidates.length)];
    world.areas[index].alive++;
    return spawnMonster(world, def.monster, index, chosen.x, chosen.y);
}

function updateSpawns(world: World, actors: Actors, now: number, random: Random): void {
    for (var i = 0; i < GAME_SPAWNS.length; i++) {
        var area = world.areas[i];
        if (area.alive >= GAME_SPAWNS[i].max_alive || now < area.nextAt) {
            continue;
        }
        var monster = spawnInArea(world, actors, i, random);
        area.nextAt = now + (monster ? GAME_SPAWNS[i].respawn_delay * 1000 : SPAWN_RETRY_MS);
        if (monster) {
            emit(world, OP_MONSTER_SPAWNED, { monster: publicMonster(monster), respawn: true });
        }
    }
}

// Rows [id, x, y, state, right] for monsters that changed since the last call.
function changedMonsters(world: World): any[] {
    var rows: any[] = [];
    for (var id in world.monsters) {
        var m = world.monsters[id];
        var row = [m.id, Math.round(m.x * 10) / 10, Math.round(m.y * 10) / 10, m.state, m.right ? 1 : 0];
        var key = row.join(",");
        if (key !== m.sent) {
            m.sent = key;
            rows.push(row);
        }
    }
    return rows;
}
