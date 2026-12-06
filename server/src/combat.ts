// Player attacks, monster death and rewards. The server picks the targets itself.
var FACING_VECTORS = [{ x: 0, y: 1 }, { x: -1, y: 0 }, { x: 1, y: 0 }, { x: 0, y: -1 }];
var BODY_CENTRE_Y = -6;

// The same box in front of the attacker as client/scripts/combat/attack_area.gd.
function inAttackArea(origin: Vec, facing: number, target: Vec): boolean {
    var direction = FACING_VECTORS[facing];
    var dx = target.x - origin.x;
    var dy = target.y - origin.y;
    var forward = dx * direction.x + dy * direction.y;
    var sideways = Math.abs(dx * direction.y - dy * direction.x);
    return forward >= -ATTACK_BEHIND && forward <= ATTACK_REACH + MONSTER_HIT_RADIUS &&
        sideways <= ATTACK_HALF_WIDTH + MONSTER_HIT_RADIUS;
}

// Everyone alive and still connected who did enough recent damage gets the full reward.
function rewardKill(world: World, actors: Actors, monster: Monster, now: number): void {
    var def = GAME_MONSTERS[monster.type];
    for (var sessionId in actors) {
        var userId = actors[sessionId].userId;
        var entry = monster.damagers[userId];
        var character = world.characters[userId];
        if (!entry || isDead(character) || now - entry.at > XP_MEMORY_MS ||
                entry.amount < def.max_hp * XP_MIN_SHARE) {
            continue;
        }
        gainXp(character, def.xp_reward);
        emit(world, OP_XP, { amount: def.xp_reward, monster: monster.type }, sessionId);
    }
}

function killMonster(world: World, actors: Actors, monster: Monster, by: string, now: number, random: Random): void {
    // Removing it first means nothing can hit or reward it a second time.
    delete world.monsters[monster.id];
    var area = world.areas[monster.area];
    var def = GAME_SPAWNS[monster.area];
    if (def) {
        if (area.alive >= def.max_alive) {
            area.nextAt = now + def.respawn_delay * 1000;
        }
        area.alive--;
    }
    emit(world, OP_MONSTER_DIED, { id: monster.id, by: by });
    rewardKill(world, actors, monster, now);
    scatterLoot(world, rollLoot(GAME_MONSTERS[monster.type].loot, random), monster.x, monster.y, now);
}

// Returns false if the attack was not allowed (dead or cooling down).
function playerAttack(world: World, actors: Actors, sessionId: string, facing: number, now: number,
        random: Random): boolean {
    var actor = actors[sessionId];
    var character = world.characters[actor.userId];
    if (isDead(character) || now < character.nextAttackAt - ATTACK_JITTER_MS) {
        return false;
    }
    character.nextAttackAt = Math.max(now, character.nextAttackAt) + ATTACK_COOLDOWN_MS;
    actor.facing = facing;
    emit(world, OP_PLAYER_ATTACK, { sid: sessionId, facing: facing });

    var origin = { x: actor.x, y: actor.y + BODY_CENTRE_Y };
    // Object.keys is a copy, so deaths during the loop are safe; each is checked once.
    var ids = Object.keys(world.monsters);
    for (var i = 0; i < ids.length; i++) {
        var monster = world.monsters[ids[i]];
        if (!monster || !inAttackArea(origin, facing, { x: monster.x, y: monster.y + BODY_CENTRE_Y }) ||
                !isLineClear(actor, monster)) {
            continue;
        }
        var lost = Math.min(monster.hp,
            calculateDamage(attackPower(character), GAME_MONSTERS[monster.type].defense));
        monster.hp -= lost;
        // Written whole: Nakama stores a copy, so a kept reference would not update it.
        var earlier = monster.damagers[actor.userId];
        var total = lost + (earlier && now - earlier.at <= XP_MEMORY_MS ? earlier.amount : 0);
        monster.damagers[actor.userId] = { amount: total, at: now };
        emit(world, OP_MONSTER_DAMAGED, { id: monster.id, amount: lost, hp: monster.hp, by: sessionId });
        if (monster.hp === 0) {
            killMonster(world, actors, monster, sessionId, now, random);
        } else {
            if (monster.target === "") {
                monster.target = sessionId;
            }
            monster.state = STATE_HURT;
            monster.hurtUntil = now + MONSTER_HURT_MS;
        }
    }
    return true;
}
