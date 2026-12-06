// Shared monsters, combat, loot, XP and respawn between real clients against a running
// Nakama server. Start the server fresh for this file: it expects an untouched world.
const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { OP, run, sleep, Client } = require("./client");

// The server's own path finding, used only to steer the test clients.
const rules = {};
vm.createContext(rules);
vm.runInContext(fs.readFileSync(path.join(__dirname, "../build/index.js"), "utf8"), rules);

const everyone = [];
const make = async (name) => {
    const client = await Client.create(`${name}_${run}`);
    everyone.push(client);
    await client.enter();
    for (let i = 0; i < 100 && !(client.character && client.me()); i++) await sleep(20);
    return client;
};
test.after(() => everyone.forEach((c) => c.close()));

const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const slimes = (client) => [...client.monsters.values()].filter((m) => m.type === "slime");
const nearest = (client, list) => list.slice().sort((a, b) => distance(client.me(), a) - distance(client.me(), b))[0];

// Walks until `done()`; `goal()` is re-read every step, so it can follow a monster.
async function walkTo(client, goal, done, timeout = 25000) {
    const end = Date.now() + timeout;
    while (!done()) {
        assert.ok(Date.now() < end, `${client.name} could not get there ${JSON.stringify(client.me())}`);
        assert.ok(!client.me().dead, `${client.name} died on the way`);
        const me = client.me();
        const target = goal();
        const next = rules.isLineClear(me, target) ? target : rules.nextWaypoint(me, target);
        const dx = next.x - me.x;
        const dy = next.y - me.y;
        const length = Math.hypot(dx, dy) || 1;
        const scale = Math.min(1, length / 10);
        client.input((dx / length) * scale, (dy / length) * scale);
        await sleep(66);
    }
    client.input(0, 0);
    await sleep(120);
}

const approach = (client, id) => walkTo(client, () => client.monsters.get(id) || client.me(),
    () => !client.monsters.has(id) || (distance(client.me(), client.monsters.get(id)) < 20 &&
        rules.isLineClear(client.me(), client.monsters.get(id))));

function facingTo(from, to) {
    const dx = to.x - from.x;
    const dy = to.y - from.y;
    return Math.abs(dx) >= Math.abs(dy) ? (dx > 0 ? 2 : 1) : (dy > 0 ? 0 : 3);
}

// Attacks until the server reports damage by this client on that monster.
async function hit(client, id) {
    const count = () => client.all(OP.DAMAGED, (b) => b.id === id && b.by === client.sid).length;
    const before = count();
    for (let attempt = 0; attempt < 15 && client.monsters.has(id); attempt++) {
        await approach(client, id);
        const monster = client.monsters.get(id);
        if (!monster) break;
        client.act(OP.ATTACK, { facing: facingTo(client.me(), monster) });
        await sleep(500);
        if (count() > before) return client.all(OP.DAMAGED, (b) => b.id === id && b.by === client.sid).pop();
    }
    throw new Error(`${client.name} never hit ${id}`);
}

async function kill(client, id) {
    while (client.monsters.has(id)) await hit(client, id);
    await sleep(200);
}

const wait = async (check, timeout, what) => {
    const end = Date.now() + timeout;
    while (!check()) {
        assert.ok(Date.now() < end, "timed out: " + what);
        await sleep(50);
    }
};

// A swing can hit several slimes, so rewards are checked per death this client helped with.
const earned = (client) => client.all(OP.DIED).filter((d) =>
    client.all(OP.DAMAGED, (b) => b.id === d.id && b.by === client.sid).reduce((n, b) => n + b.amount, 0) >= 3).length;

// An unhurt slime, waiting for a respawn if every one has been damaged.
async function freshSlime(client) {
    const unhurt = () => slimes(client).filter((m) => m.hp === m.maxHp);
    await wait(() => unhurt().length > 0, 20000, "no unhurt slime");
    return nearest(client, unhurt()).id;
}

const RETREAT = rules.feetPosition(20, 18);
const retreat = (client) => walkTo(client, () => RETREAT, () => distance(client.me(), RETREAT) < 24);
const count = (client, item) => client.character.inventory.reduce((n, s) => n + (s && s.id === item ? s.count : 0), 0);

let alice;
let bob;
let firstKill;

test("two clients get the same monsters from one match", async () => {
    alice = await make("c_alice");
    bob = await make("c_bob");
    assert.strictEqual(alice.matchId, bob.matchId);
    const view = (c) => [...c.monsters.values()].map((m) => [m.id, m.type, m.x, m.y, m.hp, m.maxHp])
        .sort((a, b) => a[0].localeCompare(b[0]));
    assert.deepStrictEqual(view(alice), view(bob));
    assert.strictEqual(alice.monsters.size, 9);
    assert.strictEqual(alice.character.hp, 100);
});

test("equipment is decided by the server", async () => {
    const index = alice.character.inventory.findIndex((s) => s && s.id === "wooden_sword");
    alice.act(OP.ITEM, { action: "equip", index, item: "wooden_sword" });
    await wait(() => alice.character.equipment.weapon === "wooden_sword", 2000, "equip");
    alice.act(OP.ITEM, { action: "equip", index, item: "leather_armor" });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "action_refused");
    assert.strictEqual(bob.character.equipment.weapon, undefined);
});

test("forged and malformed requests change nothing", async () => {
    const hp = [...bob.monsters.values()].map((m) => m.hp);
    alice.messages = [];
    alice.act(OP.ATTACK, { facing: 9 });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "bad_action");
    alice.send(OP.ATTACK, { facing: 0 }); // no action number
    assert.strictEqual((await alice.next(OP.ERROR)).code, "bad_action");
    alice.send(OP.DAMAGED, { id: slimes(alice)[0].id, hp: 0, amount: 999 });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "unknown_op");
    alice.send(OP.XP, { amount: 9999 });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "unknown_op");
    alice.sendRaw(OP.ATTACK, JSON.stringify({ v: 1, n: 500, facing: 0 }));
    assert.strictEqual((await alice.next(OP.ERROR)).code, "bad_message");
    // A swing at thin air that names a target and damage.
    alice.act(OP.ATTACK, { facing: 0, id: slimes(alice)[0].id, damage: 999 });
    await sleep(400);
    assert.deepStrictEqual([...bob.monsters.values()].map((m) => m.hp), hp);
    assert.strictEqual(alice.character.xp, 0);
});

test("attack spam and repeated requests are limited", async () => {
    await sleep(600);
    const before = bob.all(OP.SWING, (b) => b.sid === alice.sid).length;
    for (let i = 0; i < 15; i++) alice.act(OP.ATTACK, { facing: 0 });
    await sleep(300);
    assert.strictEqual(bob.all(OP.SWING, (b) => b.sid === alice.sid).length - before, 1);
    await sleep(600);
    const n = ++alice.action;
    for (let i = 0; i < 3; i++) {
        alice.send(OP.ATTACK, { n, facing: 0 });
        await sleep(550);
    }
    assert.strictEqual(bob.all(OP.SWING, (b) => b.sid === alice.sid).length - before, 2);
});

test("both players damage one monster, see one HP, one death, one reward each", async () => {
    const id = nearest(alice, slimes(alice)).id;
    firstKill = id;
    await Promise.all([approach(alice, id), approach(bob, id)]);
    const first = await hit(alice, id);
    assert.strictEqual(first.amount, 14, "the server applied the equipped sword");
    await wait(() => bob.monsters.get(id) && bob.monsters.get(id).hp === first.hp, 1000, "bob sees alice's damage");
    const second = await hit(bob, id);
    assert.strictEqual(second.amount, 10);
    assert.strictEqual(second.hp, 30 - 14 - 10);
    await wait(() => alice.monsters.get(id) && alice.monsters.get(id).hp === 6, 1000, "alice sees bob's damage");
    await kill(alice, id);
    for (const client of [alice, bob]) {
        assert.strictEqual(client.all(OP.DIED, (b) => b.id === id).length, 1);
        assert.ok(!client.monsters.has(id));
        const rewards = client.all(OP.XP);
        assert.strictEqual(rewards.length, earned(client), `${client.name}: ${JSON.stringify(rewards)}`);
        assert.ok(rewards.length >= 1 && rewards.every((r) => r.amount === 15));
        assert.strictEqual(client.character.xp, 15 * rewards.length);
    }
});

test("monsters attack players and everyone sees the same HP", async () => {
    if (alice.all(OP.MONSTER_ATTACK).length === 0) {
        await approach(alice, nearest(alice, slimes(alice)).id);
        await wait(() => alice.all(OP.MONSTER_ATTACK).length > 0, 8000, "no monster attack");
    }
    await sleep(200);
    const attack = alice.all(OP.MONSTER_ATTACK).pop();
    assert.deepStrictEqual(bob.all(OP.MONSTER_ATTACK).pop(), attack);
    assert.ok(attack.amount > 0);
    const victim = attack.sid === alice.sid ? alice : bob;
    assert.strictEqual(victim.character.hp, attack.hp);
    assert.ok(victim.character.hp < victim.character.maxHp);
});

test("dead monsters come back with new ids for everyone", async () => {
    await Promise.all([retreat(alice), retreat(bob)]);
    await wait(() => alice.all(OP.SPAWNED).length > 0, 15000, "no respawn");
    await sleep(300);
    const spawned = alice.all(OP.SPAWNED)[0];
    assert.ok(spawned.respawn);
    assert.notStrictEqual(spawned.monster.id, firstKill);
    assert.deepStrictEqual(bob.all(OP.SPAWNED)[0], spawned);
    assert.ok(slimes(alice).length <= 4, "over the area limit");
});

test("loot is shared, validated by distance, and collected only once", async () => {
    // Slimes drop coins 80% of the time; keep killing until something is on the ground.
    for (let i = 0; i < 4 && alice.drops.size === 0; i++) {
        await kill(alice, nearest(alice, slimes(alice)).id);
    }
    assert.ok(alice.drops.size > 0, "four slimes dropped nothing");
    const drop = [...alice.drops.values()][0];
    assert.deepStrictEqual(bob.drops.get(drop.id), drop);

    bob.messages = [];
    bob.act(OP.PICKUP, { id: drop.id });
    assert.strictEqual((await bob.next(OP.ERROR)).code, "too_far");

    const close = (c) => walkTo(c, () => drop, () => distance(c.me(), drop) < 18);
    await close(alice);
    await close(bob);
    const had = { a: count(alice, drop.item), b: count(bob, drop.item) };
    alice.act(OP.PICKUP, { id: drop.id });
    bob.act(OP.PICKUP, { id: drop.id });
    await sleep(600);
    for (const client of [alice, bob]) {
        assert.strictEqual(client.all(OP.LOOT_REMOVED, (b) => b.id === drop.id).length, 1);
        assert.ok(!client.drops.has(drop.id));
    }
    const gained = count(alice, drop.item) - had.a + count(bob, drop.item) - had.b;
    assert.strictEqual(gained, drop.count, "duplicated or lost");
});

test("a late joiner receives current monsters, HP and drops", async () => {
    await retreat(bob);
    const id = await freshSlime(alice);
    await hit(alice, id);
    alice.act(OP.ITEM, { action: "drop", index: alice.character.inventory.findIndex((s) => s && s.id === "health_potion"),
        item: "health_potion" });
    await wait(() => [...bob.drops.values()].some((d) => d.item === "health_potion"), 2000, "dropped item");
    const late = await make("c_late");
    assert.strictEqual(late.matchId, alice.matchId);
    assert.deepStrictEqual([...late.monsters.keys()].sort(), [...alice.monsters.keys()].sort());
    assert.strictEqual(late.monsters.get(id).hp, alice.monsters.get(id).hp);
    assert.ok(late.monsters.get(id).hp < 30);
    assert.deepStrictEqual([...late.drops.keys()].sort(), [...alice.drops.keys()].sort());
    late.close();
});

test("disconnecting during combat is safe and does not duplicate rewards", async () => {
    // Fresh players, so damage taken in earlier tests cannot end this one early.
    everyone.forEach((c) => c.close());
    const fighter = await make("c_fighter");
    const quitter = await make("c_quitter");
    const id = await freshSlime(fighter);
    await Promise.all([approach(fighter, id), approach(quitter, id)]);
    await hit(quitter, id);
    const progress = { level: quitter.character.level, xp: quitter.character.xp };
    quitter.close();
    await sleep(300);
    const before = fighter.all(OP.XP).length;
    await kill(fighter, id);
    assert.strictEqual(fighter.all(OP.XP).length, earned(fighter));
    assert.ok(fighter.all(OP.XP).length > before);
    assert.strictEqual(fighter.all(OP.DIED, (b) => b.id === id).length, 1);
    await retreat(fighter);
    await quitter.connect();
    await quitter.enter();
    await wait(() => quitter.character, 2000, "character");
    // Same match, so the character is kept; no reward for a kill made while away.
    assert.deepStrictEqual({ level: quitter.character.level, xp: quitter.character.xp }, progress);
});

test("a player killed by monsters cannot act, then respawns with full HP", async () => {
    everyone.forEach((c) => c.close());
    const watcher = await make("c_watcher");
    const victim = await make("c_victim");
    const wolf = nearest(victim, [...victim.monsters.values()].filter((m) => m.type === "wolf"));
    await walkTo(victim, () => victim.monsters.get(wolf.id),
        () => distance(victim.me(), victim.monsters.get(wolf.id)) < 24);
    await wait(() => victim.character.hp === 0, 40000, "victim survived");
    await wait(() => watcher.positions.get(victim.sid).dead === 1, 2000, "watcher does not see the death");
    const swings = watcher.all(OP.SWING, (b) => b.sid === victim.sid).length;
    const spot = { ...victim.me() };
    victim.act(OP.ATTACK, { facing: 0 });
    victim.input(1, 0);
    await sleep(500);
    assert.strictEqual(watcher.all(OP.SWING, (b) => b.sid === victim.sid).length, swings);
    assert.strictEqual(victim.me().x, spot.x);
    await wait(() => victim.all(OP.RESPAWNED, (b) => b.sid === victim.sid).length === 1, 6000, "no respawn");
    await wait(() => victim.character.hp === victim.character.maxHp, 2000, "HP not restored");
    assert.strictEqual(watcher.all(OP.RESPAWNED, (b) => b.sid === victim.sid).length, 1);
    await wait(() => watcher.positions.get(victim.sid).dead === 0, 2000, "still dead for watcher");
    assert.ok(distance(victim.me(), RETREAT) < 120, "did not return to spawn");
});
