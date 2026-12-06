# Architecture

## Layout

```
client/            Godot 4 project
  data/            items, monsters, spawn areas (JSON)
  maps/            map and tile data (JSON)
  scripts/core/    startup (game.gd wires systems together), input, JSON loading
  scripts/world/   map, navigation, item drops
  scripts/player/  movement, input, melee swing, visuals
  scripts/stats/   player_stats, character (stats + inventory + equipment)
  scripts/combat/  damage formula, cooldown, attack area
  scripts/items/   definitions, inventory, equipment, loot rolls
  scripts/monsters/ brain (AI), stats, body, view, spawner, spawn rules
  scripts/ui/      HUD, inventory window
  scripts/effects/ floating text, slash
  scripts/net/     auth, connection, match, chat, local sync, remote players
  addons/          Nakama Godot SDK 3.4.0
  scenes/  assets/  tests/
tools/             art generator and static validator
server/src/        Nakama TypeScript module (match, matchmaking, auth hooks, rules)
docker-compose.yml PostgreSQL + Nakama 3.30.0
```

## Boundaries

- **Rules** (damage, stats, inventory, equipment, loot, monster brain, map data) use no
  input or visuals and are what a server would own.
- **Input** produces intents. **UI and effects** read state and request changes.
- Systems talk through signals; `game.gd` connects them.
- Monster AI does not know about spawning, and the spawner does not know how monsters behave.
- Collision layers: 1 world, 2 player, 3 monsters. Characters collide only with the world.

## Conventions

- Tile 16×16. Character frame 16×24, 4 walk frames × 4 directions.
- Character origin is at the feet; collision box is 10×6 just above it.
- A solid tile blocks its whole 16×16 cell.
- Base resolution 480×270, integer scaled.

## Multiplayer (protocol version 2)

One authoritative match per world, 15 ticks per second, `MAX_PLAYERS` each (default 10).
The RPC `find_match` returns a match with room. Join metadata must be `{"v":"2"}`; version 1 clients are refused.

Server modules (`server/src`): `match.ts` (Nakama glue, messages), `world.ts` (per-tick update),
`monsters.ts` (AI, spawning), `combat.ts` (attacks, death, XP), `loot.ts`, `character.ts`
(stats/inventory/equipment per user), `navigation.ts`, `config.ts`. Everything except `match.ts`
and `main.ts` is plain TypeScript, unit tested in Node.

Client to server (all carry `v`; world requests also carry `n`, one increasing number per session shared by ops 5-7, repeats ignored):

| Op | Body |
| --- | --- |
| 1 input | `seq, x, y` (each -1..1) |
| 2 chat | `text` |
| 3 hello | asks for a welcome |
| 5 attack | `n, facing` (0 down, 1 left, 2 right, 3 up). The client never names a target or damage |
| 6 pickup | `n, id` |
| 7 item | `n, action` (equip/use/drop/unequip) with `index, item` or `slot` |

Server to client:

| Op | Body |
| --- | --- |
| 101 welcome | `sid, max, players, monsters, drops` (full state for late joiners) |
| 102 snapshot | `tick, players: [[sid,x,y,facing,moving,dead]]` |
| 103 / 104 | player joined `player` / left `sid` |
| 105 chat, 106 error | as before; error codes include `bad_action, too_far, inventory_full, action_refused` |
| 107 monster spawned | `monster, respawn` |
| 108 monster state | `monsters: [[id,x,y,state,right]]`, changed monsters only, every 2 ticks |
| 109 monster damaged | `id, amount, hp, by` |
| 110 monster died | `id, by` (once; the monster is removed first) |
| 111 monster attack | `id, sid, amount, hp` |
| 112 character | own `level, xp, hp, maxHp, baseAttack, baseDefense, inventory, equipment` (owner only) |
| 113 player attack | `sid, facing` (for the swing effect) |
| 114 / 115 loot | spawned `drop` / removed `id, by, item, amount, remaining` |
| 116 xp | `amount, monster` (recipient only) |
| 117 player respawn | `sid, x, y` |

- The client moves immediately and sends its intent; the server position wins if they differ by more than 24 px.
- Remote players and monsters are drawn 120-180 ms behind with the shared `interpolator.gd`.
- Monsters never move on the client; they are not in the local `monsters` group, so local combat cannot hit them.
- Identity comes only from the session. Damage, targets, HP, XP, drops and positions are never read from the client.
- Attack validation: member of the match, alive, 450 ms cooldown (long-run rate enforced), target chosen by the server from a box in front of the player, clear line (no hits through walls); each monster is hit at most once per swing.
- Chat: 200 characters, 5 messages per 10 s. Messages: 40 per second per player.
- Nakama copies match state between calls: never keep and mutate a reference to an object after storing it in state (see `combat.ts`).
- Limits: characters are not persisted (milestone 5); a returning player in the same match keeps their character; XP is not paid for kills made while disconnected.
