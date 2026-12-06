// Combat, monster AI, loot and rewards on the compiled module. Run `npm run build` first.
const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const s = {};
vm.createContext(s);
vm.runInContext(fs.readFileSync(path.join(__dirname, "../build/index.js"), "utf8"), s);

const never = () => 0.999999; // no loot
const always = () => 0; // every loot entry, smallest amounts
const plain = (value) => JSON.parse(JSON.stringify(value)); // leave the vm realm
const RIGHT = 2;
const HOME = s.feetPosition(20, 18); // open ground at the map spawn

// An empty world with the given players standing side by side.
function arena(...names) {
    const world = s.createWorld(never);
    world.monsters = {};
    world.areas.forEach((a) => { a.alive = 0; a.nextAt = 1e12; });
    const actors = {};
    names.forEach((name) => {
        world.characters[name] = s.createCharacter();
        actors[name] = { userId: name, x: HOME.x, y: HOME.y, facing: 0 };
    });
    return { world, actors };
}
const monsterAt = (world, type, dx, dy = 0) => {
    world.areas[0].alive++;
    return s.spawnMonster(world, type, 0, HOME.x + dx, HOME.y + dy);
};
const events = (world, op) => plain(world.events.filter((e) => e.op === op));
const run = (world, actors, fromTick, seconds) => {
    let tick = fromTick;
    for (; tick < fromTick + seconds * s.TICK_RATE; tick++) s.updateWorld(world, actors, tick, never);
    return tick;
};

test("the world starts with unique monsters on open ground", () => {
    const world = s.createWorld(Math.random);
    const monsters = Object.values(world.monsters);
    assert.strictEqual(monsters.length, 9);
    assert.strictEqual(new Set(monsters.map((m) => m.id)).size, 9);
    const types = {};
    monsters.forEach((m) => {
        assert.ok(s.boxIsFree(m.x, m.y));
        types[m.type] = (types[m.type] || 0) + 1;
    });
    assert.deepStrictEqual(types, { slime: 4, goblin: 3, wolf: 2 });
});

test("an attack hits only what is in front, once, with server damage and a cooldown", () => {
    const { world, actors } = arena("a");
    const front = monsterAt(world, "goblin", 18);
    const behind = monsterAt(world, "goblin", -18);
    const far = monsterAt(world, "goblin", 60);
    assert.ok(s.playerAttack(world, actors, "a", RIGHT, 1000, never));
    assert.strictEqual(front.hp, 55 - (10 - 2));
    assert.strictEqual(behind.hp, 55);
    assert.strictEqual(far.hp, 55);
    assert.strictEqual(events(world, s.OP_MONSTER_DAMAGED).length, 1);
    assert.ok(!s.playerAttack(world, actors, "a", RIGHT, 1100, never), "cooldown ignored");
    assert.strictEqual(front.hp, 47);
    assert.ok(s.playerAttack(world, actors, "a", RIGHT, 1460, never));
    assert.strictEqual(front.hp, 39);
});

test("the cooldown holds over time however often a client asks", () => {
    const { world, actors } = arena("a");
    let swings = 0;
    for (let now = 0; now < 4500; now += 10) if (s.playerAttack(world, actors, "a", RIGHT, now, never)) swings++;
    assert.ok(swings <= 11, `${swings} swings in 4.5 s`);
});

test("equipment changes damage dealt and taken", () => {
    const { world, actors } = arena("a");
    const character = world.characters.a;
    assert.ok(s.equipItem(character, 0, "wooden_sword"));
    const goblin = monsterAt(world, "goblin", 18);
    s.playerAttack(world, actors, "a", RIGHT, 1000, never);
    assert.strictEqual(goblin.hp, 55 - (14 - 2));
    assert.ok(!s.equipItem(character, 0, "wooden_sword"), "equipped an item twice");
    s.addItem(character, "basic_helmet", 1);
    assert.ok(s.equipItem(character, 0, "basic_helmet"));
    s.damagePlayer(world, actors, goblin, "a", 2000);
    assert.strictEqual(character.hp, 100 - (12 - 4));
});

test("walls block attacks in both directions", () => {
    const { world, actors } = arena("a");
    // Find an open tile with a solid tile and then open ground to its right.
    let spot = null;
    for (let row = 1; !spot && row < s.MAP_ROWS.length - 1; row++) {
        for (let col = 1; col < s.MAP_ROWS[row].length - 2; col++) {
            if (!s.isSolidTile(col, row) && s.isSolidTile(col + 1, row) && !s.isSolidTile(col + 2, row)) {
                spot = { col, row };
                break;
            }
        }
    }
    assert.ok(spot, "the map has no one-tile obstacle");
    actors.a.x = spot.col * 16 + 10.9;
    actors.a.y = spot.row * 16 + 11;
    const slime = s.spawnMonster(world, "slime", 0, (spot.col + 2) * 16 + 5.1, actors.a.y);
    s.playerAttack(world, actors, "a", RIGHT, 1000, never);
    assert.strictEqual(slime.hp, 30);
    assert.ok(!s.isLineClear(actors.a, slime));
});

test("a monster dies once, cannot be hit again, and its loot appears once", () => {
    const { world, actors } = arena("a", "b");
    const slime = monsterAt(world, "slime", 16);
    slime.hp = 5;
    s.playerAttack(world, actors, "a", RIGHT, 1000, always);
    s.playerAttack(world, actors, "b", RIGHT, 1000, always);
    assert.strictEqual(events(world, s.OP_MONSTER_DIED).length, 1);
    assert.strictEqual(events(world, s.OP_MONSTER_DAMAGED).length, 1);
    assert.strictEqual(events(world, s.OP_XP).length, 1);
    assert.strictEqual(world.monsters[slime.id], undefined);
    assert.strictEqual(Object.keys(world.drops).length, 3);
    assert.strictEqual(world.areas[0].alive, 0);
});

test("every recent, living, connected contributor gets the full XP once", () => {
    const { world, actors } = arena("a", "b", "idle", "gone", "fallen");
    const wolf = monsterAt(world, "wolf", 18);
    wolf.damagers = {
        gone: { amount: 20, at: 900 }, fallen: { amount: 20, at: 900 },
        idle: { amount: 4, at: 900 }, // under 10% of 45
    };
    world.characters.fallen.hp = 0;
    delete actors.gone;
    s.playerAttack(world, actors, "a", RIGHT, 1000, never);
    s.playerAttack(world, actors, "b", RIGHT, 1000, never);
    wolf.hp = 1;
    s.playerAttack(world, actors, "a", RIGHT, 2000, never);
    const rewards = events(world, s.OP_XP);
    assert.deepStrictEqual(rewards.map((e) => e.to).sort(), ["a", "b"]);
    assert.ok(rewards.every((e) => e.body.amount === 40));
    assert.strictEqual(world.characters.a.xp, 40);
    assert.strictEqual(world.characters.b.xp, 40);
    assert.strictEqual(world.characters.gone.xp, 0);
    assert.strictEqual(world.characters.idle.xp, 0);
});

test("old damage does not earn XP, and enough XP levels up", () => {
    const { world, actors } = arena("a", "b");
    const wolf = monsterAt(world, "wolf", 18);
    s.playerAttack(world, actors, "b", RIGHT, 1000, never);
    wolf.hp = 5;
    s.playerAttack(world, actors, "a", RIGHT, 1000 + s.XP_MEMORY_MS + 1, never);
    assert.strictEqual(world.characters.b.xp, 0);
    s.gainXp(world.characters.a, 30);
    assert.strictEqual(world.characters.a.level, 2);
    assert.strictEqual(world.characters.a.xp, 20);
    assert.strictEqual(world.characters.a.maxHp, 120);
});

test("a drop can be collected once, by someone close enough and alive", () => {
    const { world, actors } = arena("a", "b");
    const drop = s.addDrop(world, "gold_coins", 7, HOME.x, HOME.y, 0);
    actors.b.x += 100;
    assert.strictEqual(s.collectDrop(world, "b", actors.b, drop.id), "too_far");
    actors.b.x = HOME.x;
    world.characters.b.hp = 0;
    assert.strictEqual(s.collectDrop(world, "b", actors.b, drop.id), "dead");
    world.characters.b.hp = 100;
    assert.strictEqual(s.collectDrop(world, "a", actors.a, drop.id), "");
    assert.strictEqual(s.collectDrop(world, "b", actors.b, drop.id), "gone");
    for (const bad of [null, 5, "__proto__", "constructor", "d999"]) {
        assert.strictEqual(s.collectDrop(world, "b", actors.b, bad), "gone", String(bad));
    }
    const gold = (name) => plain(world.characters[name].inventory).filter((i) => i && i.id === "gold_coins");
    assert.deepStrictEqual(gold("a"), [{ id: "gold_coins", count: 7 }]);
    assert.deepStrictEqual(gold("b"), []);
    assert.strictEqual(events(world, s.OP_LOOT_REMOVED).length, 1);
});

test("a full inventory leaves the rest on the ground", () => {
    const { world, actors } = arena("a");
    const character = world.characters.a;
    s.addItem(character, "rusty_sword", 17);
    s.addItem(character, "health_potion", 7); // the stack of 2 now holds 9
    assert.strictEqual(character.inventory.filter(Boolean).length, 19);
    s.addItem(character, "leather_armor", 1);
    const potions = s.addDrop(world, "health_potion", 4, HOME.x, HOME.y, 0);
    assert.strictEqual(s.collectDrop(world, "a", actors.a, potions.id), "");
    assert.strictEqual(world.drops[potions.id].count, 3);
    assert.strictEqual(s.collectDrop(world, "a", actors.a, potions.id), "inventory_full");
});

test("drops expire and their number is limited", () => {
    const { world, actors } = arena("a");
    for (let i = 0; i < s.MAX_DROPS + 5; i++) s.addDrop(world, "gold_coins", 1, HOME.x, HOME.y, 0);
    assert.strictEqual(Object.keys(world.drops).length, s.MAX_DROPS);
    s.updateWorld(world, actors, Math.ceil(s.DROP_LIFETIME_MS / s.TICK_MS) + 1, never);
    assert.strictEqual(Object.keys(world.drops).length, 0);
});

test("a monster chases, winds up, attacks, kills; the player respawns protected", () => {
    const { world, actors } = arena("a");
    const wolf = monsterAt(world, "wolf", 60);
    let tick = run(world, actors, 100, 0.4);
    assert.ok(wolf.x < HOME.x + 60, "did not chase");
    tick = run(world, actors, tick, 2);
    const first = events(world, s.OP_MONSTER_ATTACK)[0].body;
    assert.strictEqual(first.amount, 15 - 2);
    assert.strictEqual(first.hp, 87);
    world.characters.a.hp = 5;
    world.events = [];
    tick = run(world, actors, tick, 1.2);
    assert.strictEqual(world.characters.a.hp, 0);
    assert.strictEqual(events(world, s.OP_MONSTER_ATTACK).length, 1);
    assert.ok(!s.playerAttack(world, actors, "a", RIGHT, tick * s.TICK_MS, never), "the dead attacked");
    assert.ok(!s.useItem(world.characters.a, 1, "health_potion"), "the dead drank");
    actors.a.x = HOME.x + 3;
    tick = run(world, actors, tick, s.PLAYER_RESPAWN_MS / 1000);
    assert.strictEqual(world.characters.a.hp, 100);
    assert.strictEqual(events(world, s.OP_PLAYER_RESPAWN).length, 1);
    assert.ok(!s.isTargetable(world, actors, "a", tick * s.TICK_MS), "no spawn protection");
});

test("a monster gives up beyond its range and walks home", () => {
    const { world, actors } = arena("a");
    const slime = monsterAt(world, "slime", 40);
    let tick = run(world, actors, 100, 0.6);
    assert.strictEqual(slime.state, s.STATE_CHASE);
    actors.a.x -= 200;
    tick = run(world, actors, tick, 0.1);
    assert.strictEqual(slime.state, s.STATE_RETURN);
    run(world, actors, tick, 4);
    assert.strictEqual(slime.state, s.STATE_IDLE);
    assert.ok(Math.hypot(slime.x - slime.homeX, slime.y - slime.homeY) < 4);
});

test("monsters never walk into solid tiles", () => {
    const world = s.createWorld(Math.random);
    world.characters.a = s.createCharacter();
    const actors = { a: { userId: "a", x: HOME.x, y: HOME.y, facing: 0 } };
    let tick = 0;
    for (const monster of Object.values(world.monsters)) {
        actors.a.x = monster.x;
        actors.a.y = monster.y;
        for (let i = 0; i < 90; i++, tick++) {
            const next = { x: actors.a.x + 4, y: actors.a.y + (i % 30 < 15 ? 4 : -4) };
            if (s.boxIsFree(next.x, next.y)) Object.assign(actors.a, next);
            world.characters.a.hp = 100;
            s.updateWorld(world, actors, tick, Math.random);
            for (const m of Object.values(world.monsters)) assert.ok(s.boxIsFree(m.x, m.y), `${m.id} in a wall`);
        }
    }
});

test("killed monsters respawn after the delay, away from players, up to the limit", () => {
    const world = s.createWorld(never);
    world.characters.a = s.createCharacter();
    const spot = s.feetPosition(23, 22);
    const actors = { a: { userId: "a", x: spot.x, y: spot.y, facing: 0 } };
    const slimes = () => Object.values(world.monsters).filter((m) => m.type === "slime");
    const dead = slimes()[0];
    const before = new Set(Object.keys(world.monsters));
    s.killMonster(world, actors, dead, "a", 10000, never);
    s.updateSpawns(world, actors, 17999, Math.random);
    assert.strictEqual(slimes().length, 3);
    s.updateSpawns(world, actors, 18000, Math.random);
    assert.strictEqual(slimes().length, 4);
    const born = events(world, s.OP_MONSTER_SPAWNED);
    assert.strictEqual(born.length, 1);
    assert.ok(born[0].body.respawn);
    assert.ok(!before.has(born[0].body.monster.id), "reused an id");
    const monster = born[0].body.monster;
    assert.ok(Math.hypot(monster.x - spot.x, monster.y - spot.y) >= s.SPAWN_MIN_PLAYER_DISTANCE);
    s.updateSpawns(world, actors, 100000, Math.random);
    assert.strictEqual(slimes().length, 4, "over max_alive");
});

test("only changed monsters are reported", () => {
    const { world } = arena("a");
    const slime = monsterAt(world, "slime", 50);
    assert.strictEqual(s.changedMonsters(world).length, 1);
    assert.strictEqual(s.changedMonsters(world).length, 0);
    slime.x += 1;
    assert.strictEqual(s.changedMonsters(world).length, 1);
});
