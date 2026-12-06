// Authoritative movement. Mirrors client/scripts/player/movement_rules.gd and the
// 10x6 feet box of the player scene. A position is the character's feet.
var PLAYER_SPEED = 80; // pixels per second
var BOX_HALF_WIDTH = 5;
var BOX_HEIGHT = 6;
var EDGE = 0.001;

interface Vec {
    x: number;
    y: number;
}

function isSolidTile(column: number, row: number): boolean {
    if (row < 0 || row >= MAP_ROWS.length || column < 0 || column >= MAP_ROWS[row].length) {
        return true;
    }
    return MAP_ROWS[row].charAt(column) === "#";
}

function boxIsFree(x: number, y: number): boolean {
    var left = Math.floor((x - BOX_HALF_WIDTH + EDGE) / MAP_TILE);
    var right = Math.floor((x + BOX_HALF_WIDTH - EDGE) / MAP_TILE);
    var top = Math.floor((y - BOX_HEIGHT + EDGE) / MAP_TILE);
    var bottom = Math.floor((y - EDGE) / MAP_TILE);
    for (var row = top; row <= bottom; row++) {
        for (var column = left; column <= right; column++) {
            if (isSolidTile(column, row)) {
                return false;
            }
        }
    }
    return true;
}

// Limits a direction to length 1, so no input can exceed PLAYER_SPEED.
function clampDirection(x: number, y: number): Vec {
    var length = Math.sqrt(x * x + y * y);
    return length > 1 ? { x: x / length, y: y / length } : { x: x, y: y };
}

// Moves one step, one axis at a time, stopping flush against solid tiles.
// A step must be shorter than a tile.
function stepPosition(position: Vec, direction: Vec, seconds: number, speed?: number): Vec {
    var dir = clampDirection(direction.x, direction.y);
    var x = position.x;
    var y = position.y;
    var pace = speed === undefined ? PLAYER_SPEED : speed;
    var dx = dir.x * pace * seconds;
    var dy = dir.y * pace * seconds;

    if (dx !== 0) {
        if (boxIsFree(x + dx, y)) {
            x += dx;
        } else if (dx > 0) {
            x = Math.max(x, Math.floor((x + dx + BOX_HALF_WIDTH) / MAP_TILE) * MAP_TILE - BOX_HALF_WIDTH);
        } else {
            x = Math.min(x, (Math.floor((x + dx - BOX_HALF_WIDTH) / MAP_TILE) + 1) * MAP_TILE + BOX_HALF_WIDTH);
        }
    }
    if (dy !== 0) {
        if (boxIsFree(x, y + dy)) {
            y += dy;
        } else if (dy > 0) {
            y = Math.max(y, Math.floor((y + dy) / MAP_TILE) * MAP_TILE);
        } else {
            y = Math.min(y, (Math.floor((y + dy - BOX_HEIGHT) / MAP_TILE) + 1) * MAP_TILE + BOX_HEIGHT);
        }
    }
    return { x: x, y: y };
}

// Sheet rows: 0 down, 1 left, 2 right, 3 up. Keeps the old facing when idle.
function facingFor(direction: Vec, previous: number): number {
    if (direction.x === 0 && direction.y === 0) {
        return previous;
    }
    if (Math.abs(direction.x) >= Math.abs(direction.y)) {
        return direction.x > 0 ? 2 : 1;
    }
    return direction.y > 0 ? 0 : 3;
}

// The first walkable spot near the map spawn that is clear of everyone else.
function findSpawn(others: Vec[]): Vec {
    var baseX = MAP_SPAWN[0] * MAP_TILE + MAP_TILE / 2;
    var baseY = MAP_SPAWN[1] * MAP_TILE + 11;
    var gap = 20;
    for (var ring = 0; ring <= 4; ring++) {
        for (var row = -ring; row <= ring; row++) {
            for (var column = -ring; column <= ring; column++) {
                if (Math.max(Math.abs(row), Math.abs(column)) !== ring) {
                    continue;
                }
                var x = baseX + column * gap;
                var y = baseY + row * gap;
                if (!boxIsFree(x, y)) {
                    continue;
                }
                var clear = true;
                for (var i = 0; i < others.length; i++) {
                    var ox = others[i].x - x;
                    var oy = others[i].y - y;
                    if (ox * ox + oy * oy < 16 * 16) {
                        clear = false;
                        break;
                    }
                }
                if (clear) {
                    return { x: x, y: y };
                }
            }
        }
    }
    return { x: baseX, y: baseY };
}
