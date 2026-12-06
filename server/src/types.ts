// Between match calls Nakama keeps the state as Go values: an object assigned into it
// is copied. Never keep and mutate the original reference; read it back from the state.
interface ItemDef {
    category: string;
    stack: number;
    name: string;
    attack: number;
    defense: number;
    heal: number;
}

interface LootEntry {
    item: string;
    chance: number;
    min?: number;
    max?: number;
}

interface MonsterDef {
    name: string;
    max_hp: number;
    attack: number;
    defense: number;
    speed: number;
    detect_range: number;
    aggro_range: number;
    attack_range: number;
    attack_cooldown: number; // seconds
    xp_reward: number;
    loot: LootEntry[];
}

interface SpawnDef {
    name: string;
    monster: string;
    rect: number[]; // column, row, width, height in tiles
    max_alive: number;
    respawn_delay: number; // seconds
}

interface Stack {
    id: string;
    count: number;
}

// Kept per user for the life of the match, so reconnecting changes nothing.
interface Character {
    level: number;
    xp: number;
    hp: number;
    maxHp: number;
    baseAttack: number;
    baseDefense: number;
    inventory: (Stack | null)[];
    equipment: { [slot: string]: string };
    respawnAt: number; // 0 while alive
    protectedUntil: number;
    nextAttackAt: number;
    dirty: boolean; // must be sent to its owner
}

// A connected player's body.
interface Actor {
    userId: string;
    x: number;
    y: number;
    facing: number;
}

type Actors = { [sessionId: string]: Actor };

interface Monster {
    id: string;
    type: string;
    area: number;
    x: number;
    y: number;
    homeX: number;
    homeY: number;
    hp: number;
    state: number;
    right: boolean;
    target: string; // session id or ""
    engaged: boolean;
    nextAttackAt: number;
    hurtUntil: number;
    waypointX: number;
    waypointY: number;
    repathAt: number;
    damagers: { [userId: string]: { amount: number; at: number } };
    sent: string; // last broadcast state, to send changes only
}

interface Drop {
    id: string;
    item: string;
    count: number;
    x: number;
    y: number;
    expiresAt: number;
}

interface SpawnArea {
    alive: number;
    nextAt: number;
}

interface WorldEvent {
    op: number;
    body: { [key: string]: any };
    to: string | null; // session id, or null for everyone
}

interface World {
    monsters: { [id: string]: Monster };
    drops: { [id: string]: Drop };
    characters: { [userId: string]: Character };
    areas: SpawnArea[];
    nextId: number;
    events: WorldEvent[];
}

type Random = () => number;
