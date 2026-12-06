// Stats, inventory and equipment. Mirrors the GDScript rules in client/scripts/stats and items.
var INVENTORY_SIZE = 20;
var EQUIP_SLOTS = ["weapon", "helmet", "chest"];
var MAX_LEVEL = 50;

function createCharacter(): Character {
    var inventory: (Stack | null)[] = [];
    for (var i = 0; i < INVENTORY_SIZE; i++) {
        inventory.push(null);
    }
    var character: Character = {
        level: 1, xp: 0, hp: 100, maxHp: 100, baseAttack: 10, baseDefense: 2,
        inventory: inventory, equipment: {}, respawnAt: 0, protectedUntil: 0, nextAttackAt: 0, dirty: true,
    };
    for (var j = 0; j < STARTING_ITEMS.length; j++) {
        addItem(character, STARTING_ITEMS[j][0], STARTING_ITEMS[j][1]);
    }
    return character;
}

function isDead(character: Character): boolean {
    return character.hp <= 0;
}

function equipmentTotal(character: Character, stat: "attack" | "defense"): number {
    var total = 0;
    for (var slot in character.equipment) {
        total += GAME_ITEMS[character.equipment[slot]][stat];
    }
    return total;
}

function attackPower(character: Character): number {
    return character.baseAttack + equipmentTotal(character, "attack");
}

function defensePower(character: Character): number {
    return character.baseDefense + equipmentTotal(character, "defense");
}

function calculateDamage(attack: number, defense: number): number {
    return attack <= 0 ? 0 : Math.max(1, attack - Math.max(0, defense));
}

function xpToNextLevel(level: number): number {
    return 50 + (level - 1) * 40;
}

function gainXp(character: Character, amount: number): void {
    if (isDead(character) || amount <= 0 || character.level >= MAX_LEVEL) {
        return;
    }
    character.xp += amount;
    while (character.level < MAX_LEVEL && character.xp >= xpToNextLevel(character.level)) {
        character.xp -= xpToNextLevel(character.level);
        character.level++;
        character.maxHp += 20;
        character.baseAttack += 2;
        character.baseDefense += 1;
        character.hp = character.maxHp;
    }
    if (character.level >= MAX_LEVEL) {
        character.xp = 0;
    }
    character.dirty = true;
}

// Fills existing stacks first and returns what did not fit.
function addItem(character: Character, id: string, count: number): number {
    if (!GAME_ITEMS.hasOwnProperty(id) || count <= 0) {
        return Math.max(0, count);
    }
    var limit = GAME_ITEMS[id].stack;
    var left = count;
    for (var i = 0; i < INVENTORY_SIZE && left > 0; i++) {
        var stack = character.inventory[i];
        if (stack && stack.id === id) {
            var moved = Math.min(left, limit - stack.count);
            stack.count += moved;
            left -= moved;
        }
    }
    for (var j = 0; j < INVENTORY_SIZE && left > 0; j++) {
        if (!character.inventory[j]) {
            var placed = Math.min(left, limit);
            character.inventory[j] = { id: id, count: placed };
            left -= placed;
        }
    }
    if (left !== count) {
        character.dirty = true;
    }
    return left;
}

// The stack at `index`, but only if it holds the item the client meant.
function stackAt(character: Character, index: any, item: any): Stack | null {
    if (typeof index !== "number" || Math.floor(index) !== index || index < 0 || index >= INVENTORY_SIZE) {
        return null;
    }
    var stack = character.inventory[index];
    return stack && stack.id === item ? stack : null;
}

function removeOne(character: Character, index: number): void {
    var stack = character.inventory[index]!;
    stack.count--;
    if (stack.count === 0) {
        character.inventory[index] = null;
    }
    character.dirty = true;
}

function equipItem(character: Character, index: any, item: any): boolean {
    var stack = stackAt(character, index, item);
    if (isDead(character) || !stack) {
        return false;
    }
    var id = stack.id;
    var slot = GAME_ITEMS[id].category;
    if (EQUIP_SLOTS.indexOf(slot) < 0) {
        return false;
    }
    var previous = character.equipment[slot];
    removeOne(character, index);
    if (previous && addItem(character, previous, 1) > 0) {
        addItem(character, id, 1);
        return false;
    }
    character.equipment[slot] = id;
    return true;
}

function unequipItem(character: Character, slot: any): boolean {
    if (isDead(character) || EQUIP_SLOTS.indexOf(slot) < 0 || !character.equipment[slot]) {
        return false;
    }
    if (addItem(character, character.equipment[slot], 1) > 0) {
        return false;
    }
    delete character.equipment[slot];
    return true;
}

function useItem(character: Character, index: any, item: any): boolean {
    var stack = stackAt(character, index, item);
    if (isDead(character) || !stack) {
        return false;
    }
    var heal = GAME_ITEMS[stack.id].heal;
    if (heal <= 0 || character.hp >= character.maxHp) {
        return false;
    }
    character.hp = Math.min(character.maxHp, character.hp + heal);
    removeOne(character, index);
    return true;
}

function takeStack(character: Character, index: any, item: any): Stack | null {
    var stack = stackAt(character, index, item);
    if (isDead(character) || !stack) {
        return null;
    }
    character.inventory[index] = null;
    character.dirty = true;
    return stack;
}
