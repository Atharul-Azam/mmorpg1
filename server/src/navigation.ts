// Line checks and path finding for the 10x6 feet box.
function cellColumn(x: number): number {
    return Math.floor(x / MAP_TILE);
}

function feetPosition(column: number, row: number): Vec {
    return { x: column * MAP_TILE + 8, y: row * MAP_TILE + 11 };
}

function isLineClear(from: Vec, to: Vec): boolean {
    var dx = to.x - from.x;
    var dy = to.y - from.y;
    var steps = Math.max(1, Math.ceil(Math.sqrt(dx * dx + dy * dy) / 2));
    for (var i = 0; i <= steps; i++) {
        if (!boxIsFree(from.x + (dx * i) / steps, from.y + (dy * i) / steps)) {
            return false;
        }
    }
    return true;
}

// Breadth-first search; returns the next point on the way, or `from` if there is none.
// Diagonal steps never cut a solid corner.
function nextWaypoint(from: Vec, to: Vec): Vec {
    var width = MAP_ROWS[0].length;
    var startX = cellColumn(from.x);
    var startY = cellColumn(from.y - 3);
    var goalX = cellColumn(to.x);
    var goalY = cellColumn(to.y - 3);
    if (isSolidTile(startX, startY) || isSolidTile(goalX, goalY)) {
        return from;
    }
    var start = startY * width + startX;
    var goal = goalY * width + goalX;
    if (start === goal) {
        return to;
    }
    // Search backwards from the goal, so the parent of the start is the next step.
    var parent: number[] = [];
    parent[goal] = goal;
    var queue = [goal];
    var steps = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]];
    for (var head = 0; head < queue.length; head++) {
        var current = queue[head];
        var cx = current % width;
        var cy = Math.floor(current / width);
        for (var i = 0; i < steps.length; i++) {
            var nx = cx + steps[i][0];
            var ny = cy + steps[i][1];
            var next = ny * width + nx;
            if (isSolidTile(nx, ny) || parent[next] !== undefined) {
                continue;
            }
            if (isSolidTile(nx, cy) || isSolidTile(cx, ny)) {
                continue;
            }
            parent[next] = current;
            if (next === start) {
                var point = feetPosition(cx, cy);
                return isLineClear(from, point) ? point : feetPosition(startX, startY);
            }
            queue.push(next);
        }
    }
    return from;
}
