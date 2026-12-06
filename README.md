# Mosswater (working title)

An original 2D top-down pixel-art MMORPG built with Godot 4, Nakama and PostgreSQL.

**Status:** milestone 4 (shared monsters and server-authoritative combat, loot, XP and respawn, on top of accounts, shared world, movement sync, names and chat).
The server is tested against Nakama 3.30.0. **The milestone 4 client code has not been run in Godot yet**; see the test summary below.
Online, the server owns monsters, damage, HP, death, loot, XP, inventory and equipment. Offline play is unchanged and fully local.
Nothing is saved between sessions yet (milestone 5): a character lives as long as its match.

## Start the server (Windows with Docker Desktop)

In PowerShell, from the project folder:

```powershell
copy .env.example .env      # then edit .env and change every "change-me" value
docker compose up -d --build
docker compose ps           # wait until both services are "healthy"
```

| Task | Command |
| --- | --- |
| Logs | `docker compose logs -f nakama` |
| Stop, keeping accounts | `docker compose down` |
| Stop and delete all data | `docker compose down -v` |
| Apply server code changes | `docker compose up -d --build` |

The first build downloads images and packages. The game uses port 7350; the Nakama console is at
<http://127.0.0.1:7351>. `POSTGRES_PASSWORD` only takes effect when the database volume is first created.
If you change `NAKAMA_SERVER_KEY`, change `client/data/server.json` to match.

## Run the game

1. Install Godot **4.3 or newer** (standard build, not .NET).
2. In the Project Manager choose **Import** and select `client/project.godot`.
3. Press **F5**, then register, sign in, or choose **Play offline** (no server needed).

## Test multiplayer with two players

1. Start the server.
2. In Godot: **Debug > Customize Run Instances**, enable multiple instances and set 2.
   Give the second instance the launch argument `-- --profile=2` so saved sign-ins stay separate.
3. Press **F5**. Register a different email and username in each window.
4. Check:
   - each window shows the other player with their name, and movement is smooth
   - water, trees and fences stop you and you are not pulled backwards while walking
   - **Enter** opens chat; messages appear in both windows
   - closing one window removes that player from the other
   - `docker compose stop nakama` shows "Connection lost"; after `docker compose start nakama`,
     **Reconnect** works
   - both windows show the same monsters; attack one slime from both: the health bar drops in both,
     it dies once, and each of you gets "+15 XP" once
   - monsters chase and hit you; your HP bar matches what the other window sees as damage
   - loot appears in both windows; press **E** next to it in both at once: only one of you gets it
   - die to a wolf: you fall, then wake at the crossroads after about 3 s; monsters return after their respawn delay
   - start a third window late: it shows current monsters, their HP and loot on the ground
   - close a window mid-fight: nothing breaks for the other player
   - **Log out** returns to the sign-in screen; with "Stay signed in", restarting skips it

## Controls

| Key | Action |
| --- | --- |
| WASD / arrows | Move |
| Space | Attack in the direction you face |
| E | Pick up the nearest item |
| I (Esc closes) | Inventory and equipment |
| Enter (Esc cancels) | Chat, online only |
| Mouse | Select an item, then Equip / Unequip / Use / Drop |

## Playing

- You start with a Wooden Sword (not yet equipped) and two Health Potions.
- Slimes are south-east of the start; goblins and wolves are across the bridge.
- On death you wake at the start after 3 seconds, keeping items and XP.
- The game does not pause while the inventory is open. You can walk but not attack.
- Characters, items and XP are not saved between sessions (accounts are).

Tune items, monsters and spawns in `client/data/*.json`.

## Automated tests

Client (from the project folder):

```sh
godot --headless --path client --import                              # first time
godot --headless --path client --script res://tests/run_tests.gd     # movement and collision
godot --headless --path client --script res://tests/test_rules.gd    # gameplay rules
godot --headless --path client --script res://tests/test_gameplay.gd # combat, loot, respawn
godot --headless --path client --script res://tests/test_protocol.gd # network messages
python3 tools/validate_project.py                                    # needs Pillow
```

Server (Node 22; in `server/`):

```sh
npm install
npm run build
npm test                   # pure rules and combat logic, no server needed
npm run test:integration   # needs a freshly started server; creates throwaway accounts
```

If you changed `NAKAMA_SERVER_KEY` or `MAX_PLAYERS`, set the same environment variables for the
integration test.

## Milestone 4 rules in short

- **XP:** every living, connected player who dealt at least 10% of the monster's max HP in the last 30 s gets the full reward. No parties.
- **Loot:** shared ground loot. Any player within 24 px may take it; the first valid request wins. Drops last 2 minutes.
- **Death:** monsters give up beyond 1.5x their aggro range from home and walk back. Players respawn after 3 s with 1.5 s of protection.
- Tunables are in `server/src/config.ts`. No database changes: state is in memory until milestone 5.

## Edit content

- Map: `client/maps/grassland.json`, one character per 16×16 tile.
- Tile meanings: `client/maps/tile_legend.json`.
- After changing the map, legend, items, monsters or spawns, run `python3 tools/export_server_data.py` and rebuild the server.
- Art: edit `tools/generate_art.py`, then run it (needs Pillow). It overwrites `client/assets/`.

All artwork is original and generated by that script.

The Nakama Godot SDK (v3.4.0, Apache-2.0) is included in `client/addons/`.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
