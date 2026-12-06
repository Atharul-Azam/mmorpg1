// Pure rules from the compiled module. Run `npm run build` first.
const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const server = {};
vm.createContext(server);
vm.runInContext(fs.readFileSync(path.join(__dirname, "../build/index.js"), "utf8"), server);

const walk = (from, dir, seconds) => {
    let p = from;
    for (let i = 0; i < seconds * 15; i++) p = server.stepPosition(p, dir, 1 / 15);
    return p;
};
const spawn = () => server.findSpawn([]);

test("movement never exceeds the speed limit", () => {
    const start = spawn();
    for (const dir of [{ x: 1, y: 0 }, { x: 1, y: 1 }, { x: 50, y: -50 }]) {
        const next = server.stepPosition(start, dir, 1 / 15);
        assert.ok(Math.hypot(next.x - start.x, next.y - start.y) <= 80 / 15 + 1e-9);
    }
});

test("water and the map edge stop movement", () => {
    const shore = walk({ x: 11 * 16 + 8, y: 20 * 16 + 11 }, { x: 0, y: 1 }, 3);
    assert.strictEqual(shore.y, 22 * 16);
    const edge = walk({ x: 6 * 16 + 8, y: 16 * 16 + 11 }, { x: -1, y: 0 }, 10);
    assert.ok(Math.abs(edge.x - (2 * 16 + 5)) < 0.01 || Math.abs(edge.x - (1 * 16 + 5)) < 0.01, String(edge.x));
    assert.ok(server.boxIsFree(edge.x, edge.y));
});

test("random walking never ends inside a solid tile", () => {
    let p = spawn();
    let seed = 1;
    const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 20000; i++) {
        const dir = { x: Math.round(random() * 2 - 1), y: Math.round(random() * 2 - 1) };
        for (let step = 0; step < 4; step++) {
            p = server.stepPosition(p, dir, 1 / 15);
            assert.ok(server.boxIsFree(p.x, p.y), `inside a wall at ${p.x},${p.y}`);
        }
    }
});

test("players spawn apart and on open ground", () => {
    const taken = [];
    for (let i = 0; i < 10; i++) {
        const p = server.findSpawn(taken);
        assert.ok(server.boxIsFree(p.x, p.y));
        assert.ok(taken.every((o) => Math.hypot(o.x - p.x, o.y - p.y) >= 16));
        taken.push(p);
    }
});

test("invalid movement and payloads are rejected", () => {
    for (const bad of [{ seq: 1, x: 2, y: 0 }, { seq: 1, x: NaN, y: 0 }, { seq: -1, x: 0, y: 0 },
        { seq: 1.5, x: 0, y: 0 }, { seq: 1, x: "1", y: 0 }, {}]) {
        assert.strictEqual(server.parseInput(bad), null, JSON.stringify(bad));
    }
    for (const bad of ["", "nonsense", "[]", "null", "5", '{"v":1}', '{"v":"2"}', '{"x":1}']) {
        assert.strictEqual(server.parsePayload(bad), null, bad);
    }
    assert.ok(server.parsePayload('{"v":2}'));
});

test("chat is cleaned, length limited and rate limited", () => {
    assert.strictEqual(server.cleanChat("  hi\u0000there‮ "), "hi there");
    assert.strictEqual(server.cleanChat("   "), null);
    assert.strictEqual(server.cleanChat("a".repeat(201)), null);
    assert.strictEqual(server.cleanChat(7), null);
    const history = [];
    const results = [0, 1, 2, 3, 4, 5].map((t) => server.allowEvent(history, t, 5, 10000));
    assert.deepStrictEqual(results, [true, true, true, true, true, false]);
    assert.ok(server.allowEvent(history, 10001, 5, 10000));
});
