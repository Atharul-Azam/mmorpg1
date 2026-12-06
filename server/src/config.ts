// Tunable server settings. Times are in milliseconds unless named otherwise.
var TICK_RATE = 15;
var TICK_MS = 1000 / TICK_RATE;
var AI_THINK_TICKS = 3; // how often idle monsters look for a target
var MONSTER_SYNC_TICKS = 2; // how often changed monsters are broadcast
var IDLE_SNAPSHOT_TICKS = TICK_RATE; // player snapshot rate when nothing moves

var ATTACK_COOLDOWN_MS = 450;
var ATTACK_JITTER_MS = 100; // early arrival tolerated; the long-run rate is still limited
var ATTACK_REACH = 20;
var ATTACK_HALF_WIDTH = 10;
var ATTACK_BEHIND = 4;
var MONSTER_HIT_RADIUS = 7;

var MONSTER_WIND_UP_MS = 350;
var MONSTER_HURT_MS = 200;
var MONSTER_REPATH_MS = 300;
var LEASH_FACTOR = 1.5; // times aggro range, measured from the monster's home
var SPAWN_MIN_PLAYER_DISTANCE = 96;
var SPAWN_RETRY_MS = 1000;

var PLAYER_RESPAWN_MS = 3000;
var SPAWN_PROTECTION_MS = 1500;

var PICKUP_RADIUS = 24;
var DROP_LIFETIME_MS = 120000;
var MAX_DROPS = 200;

var XP_MIN_SHARE = 0.1; // of the monster's max HP, to count as having helped
var XP_MEMORY_MS = 30000; // damage older than this no longer counts
var STARTING_ITEMS: [string, number][] = [["wooden_sword", 1], ["health_potion", 2]];
