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

## Multiplayer (protocol version 1)

One authoritative match per world, 15 ticks per second, `MAX_PLAYERS` each (default 10).
The RPC `find_match` returns a match with room.

| Op | Direction | Body (all also carry `v`) |
| --- | --- | --- |
| 1 input | to server | `seq, x, y` (each -1..1) |
| 2 chat | to server | `text` |
| 3 hello | to server | asks for a welcome |
| 4 respawn | to server | asks to return to spawn |
| 101 welcome | to client | `sid, max, players` |
| 102 snapshot | to client | `tick, players: [[sid,x,y,facing,moving]]` |
| 103 / 104 | to client | player joined `player` / left `sid` |
| 105 chat | to client | `sid, name, text, ts` |
| 106 error | to client | `code, message` |

- The client moves immediately and sends its intent. It snaps to the server if it drifts more than
  24 px, and eases onto the server position when standing still.
- Remote players are drawn about 120 ms behind.
- Identity and names come from the session, never from message bodies. Names are the unique
  username, fixed at registration.
- Chat: 200 characters, 5 messages per 10 s. Messages: 40 per second per player.
- Server movement rules mirror the client's; `map_data.generated.ts` is built from the client map.
- Local death asks the server for a respawn. The server cannot verify health yet (milestone 4), so
  a modified client can use this to jump back to spawn, at most once per 2.5 s.
