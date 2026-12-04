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
  scenes/  assets/  tests/
tools/             art generator and static validator
server/            not created yet (Nakama milestone)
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

## Planned multiplayer (not implemented)

- Nakama and PostgreSQL run with Docker Compose.
- An authoritative match per zone receives input intents, simulates movement against the
  same map JSON, and broadcasts state. The client predicts and reconciles.
- Nakama server code cannot be written in GDScript; its runtimes are Go, TypeScript/JavaScript
  and Lua. TypeScript is the proposed choice, so movement rules will exist in both languages
  and need shared test cases to stay in step.
