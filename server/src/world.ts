// The world's contents and its per-tick update. No Nakama types, so it is unit testable.
function createWorld(random: Random): World {
    var world: World = { monsters: {}, drops: {}, characters: {}, areas: [], nextId: 0, events: [] };
    for (var i = 0; i < GAME_SPAWNS.length; i++) {
        world.areas.push({ alive: 0, nextAt: 0 });
        for (var n = 0; n < GAME_SPAWNS[i].max_alive; n++) {
            spawnInArea(world, {}, i, random);
        }
    }
    return world;
}

function respawnPlayers(world: World, actors: Actors, now: number): void {
    for (var sessionId in actors) {
        var actor = actors[sessionId];
        var character = world.characters[actor.userId];
        if (!isDead(character) || now < character.respawnAt) {
            continue;
        }
        var others: Vec[] = [];
        for (var other in actors) {
            if (other !== sessionId) {
                others.push(actors[other]);
            }
        }
        var spawn = findSpawn(others);
        actor.x = spawn.x;
        actor.y = spawn.y;
        character.hp = character.maxHp;
        character.respawnAt = 0;
        character.protectedUntil = now + SPAWN_PROTECTION_MS;
        character.dirty = true;
        emit(world, OP_PLAYER_RESPAWN, { sid: sessionId, x: spawn.x, y: spawn.y });
    }
}

function updateWorld(world: World, actors: Actors, tick: number, random: Random): void {
    var now = tick * TICK_MS;
    respawnPlayers(world, actors, now);
    for (var id in world.monsters) {
        updateMonster(world, actors, world.monsters[id], tick, now);
    }
    updateSpawns(world, actors, now, random);
    expireDrops(world, now);
}

function publicCharacter(character: Character): { [key: string]: any } {
    return {
        level: character.level, xp: character.xp, hp: character.hp, maxHp: character.maxHp,
        baseAttack: character.baseAttack, baseDefense: character.baseDefense,
        inventory: character.inventory, equipment: character.equipment,
    };
}

function worldContents(world: World): { monsters: object[]; drops: object[] } {
    var monsters: object[] = [];
    for (var id in world.monsters) {
        monsters.push(publicMonster(world.monsters[id]));
    }
    var drops: object[] = [];
    for (var dropId in world.drops) {
        drops.push(publicDrop(world.drops[dropId]));
    }
    return { monsters: monsters, drops: drops };
}
