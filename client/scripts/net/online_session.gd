extends Node
## Connects the network to the running game while playing online. Monsters,
## combat, loot and progression come from the server; this only shows them.

signal logout_requested

const NetworkManager := preload("res://scripts/net/network_manager.gd")
const ChatManager := preload("res://scripts/net/chat_manager.gd")
const PlayerSync := preload("res://scripts/net/player_sync.gd")
const RemotePlayer := preload("res://scripts/net/remote_player.gd")
const NameTag := preload("res://scripts/net/name_tag.gd")
const OnlineUi := preload("res://scripts/ui/online_ui.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const RemoteMonster := preload("res://scripts/net/remote_monster.gd")
const MonsterDatabase := preload("res://scripts/monsters/monster_database.gd")
const SlashEffect := preload("res://scripts/effects/slash_effect.gd")

const BODY_CENTRE := Vector2(0, -6)
## Errors about a game action, shown with the other game messages.
const ACTION_ERRORS: Array[String] = ["bad_action", "inventory_full", "too_far", "action_refused"]

var _game: Node2D
var _network: NetworkManager
var _chat: ChatManager
var _sync: PlayerSync
var _ui: OnlineUi
var _remotes: Dictionary = {}
var _names: Dictionary = {}
var _own_sid := ""
var _own_tag: NameTag
var _monsters: Dictionary = {}
var _drops: Dictionary = {}
var _definitions: Dictionary = {}
## Numbers every action request, so the server can ignore repeats. Never reset.
var _action := 0


## Call after both this node and the game are in the tree.
func setup(game: Node2D, network: NetworkManager) -> void:
	_game = game
	_network = network
	var match_manager := network.match_manager
	_chat = ChatManager.new(match_manager)
	_sync = PlayerSync.new()
	add_child(_sync)
	_sync.setup(game.player, match_manager)
	_own_tag = NameTag.new()
	game.player.add_child(_own_tag)
	_own_tag.setup(network.auth.session.username, Color("e2ac3e"))

	_ui = OnlineUi.new()
	add_child(_ui)
	_ui.setup()
	_ui.chat_submitted.connect(_chat.submit)
	_ui.reconnect_pressed.connect(network.connect_to_world)
	_ui.logout_pressed.connect(func() -> void: logout_requested.emit())
	_chat.line_added.connect(_ui.add_line)
	game.inventory_ui.toggled.connect(_ui.set_chat_hidden)

	_definitions = MonsterDatabase.load_all()
	game.character.requested.connect(func(action: Dictionary) -> void:
		_send_action(Protocol.OP_ITEM_ACTION, action))
	game.player.swung.connect(func(facing: int) -> void:
		_send_action(Protocol.OP_ATTACK, {"facing": facing}))
	game.pickup_requested.connect(func(id: String) -> void:
		_send_action(Protocol.OP_PICKUP, {"id": id}))

	match_manager.welcomed.connect(_on_welcomed)
	match_manager.snapshot_received.connect(_on_snapshot)
	match_manager.player_joined.connect(_on_player_joined)
	match_manager.player_left.connect(_on_player_left)
	match_manager.server_error.connect(_on_server_error)
	match_manager.world_event.connect(_on_world_event)
	network.state_changed.connect(_on_state_changed)
	network.connect_to_world()


func _on_state_changed(state: NetworkManager.State, message: String) -> void:
	_ui.show_status(state, message)
	if state != NetworkManager.State.CONNECTED:
		_sync.active = false
	if state == NetworkManager.State.DISCONNECTED:
		_clear_remotes()
		_clear_world()
		_chat.add_notice(message)


func _on_welcomed(own_sid: String, players: Array, monsters: Array, drops: Array) -> void:
	_own_sid = own_sid
	_clear_remotes()
	_clear_world()
	for monster: Dictionary in monsters:
		_add_monster(monster)
	for drop: Dictionary in drops:
		_add_drop(drop)
	for player: Dictionary in players:
		if player["sid"] == own_sid:
			_sync.start(Vector2(player["x"], player["y"]))
		else:
			_add_remote(player)
	_chat.add_notice("Joined the meadow (%d online)." % players.size())


func _on_snapshot(rows: Array) -> void:
	for row: Array in rows:
		var at := Vector2(row[1], row[2])
		if row[0] == _own_sid:
			_sync.correct(at)
		elif _remotes.has(row[0]):
			_remotes[row[0]].push_state(at, int(row[3]), int(row[4]) == 1, int(row[5]) == 1)


func _on_player_joined(player: Dictionary) -> void:
	if player["sid"] == _own_sid:
		return
	_add_remote(player)
	_chat.add_notice("%s arrived." % player["name"])


func _on_player_left(sid: String) -> void:
	if not _remotes.has(sid):
		return
	_remotes[sid].queue_free()
	_remotes.erase(sid)
	_chat.add_notice("%s left." % _names.get(sid, "Someone"))
	_names.erase(sid)


func _on_server_error(code: String, message: String) -> void:
	if code in ACTION_ERRORS:
		_game.hud.notify(message)
		return
	_chat.add_notice(message)
	if code == "replaced" or code == "server_shutdown":
		_network.disconnect_from_world.call_deferred(message)


func _add_remote(player: Dictionary) -> void:
	var sid: String = player["sid"]
	if _remotes.has(sid):
		return
	var remote := RemotePlayer.new()
	remote.setup(player["name"], Vector2(player["x"], player["y"]), int(player["facing"]))
	_game.world.entities.add_child(remote)
	_remotes[sid] = remote
	_names[sid] = player["name"]


func _clear_remotes() -> void:
	for sid: String in _remotes:
		_remotes[sid].queue_free()
	_remotes.clear()
	_names.clear()


func _send_action(op: int, body: Dictionary) -> void:
	_action += 1
	var message := body.duplicate()
	message["n"] = _action
	_network.match_manager.send(op, message)


func _on_world_event(op: int, body: Dictionary) -> void:
	match op:
		Protocol.OP_MONSTER_SPAWNED:
			_add_monster(body["monster"])
		Protocol.OP_MONSTER_STATE:
			for row: Array in body["monsters"]:
				if _monsters.has(row[0]):
					_monsters[row[0]].push_state(Vector2(row[1], row[2]), int(row[4]) == 1)
		Protocol.OP_MONSTER_DAMAGED:
			if _monsters.has(body["id"]):
				var monster: RemoteMonster = _monsters[body["id"]]
				monster.show_damage(int(body["hp"]))
				var color := Color("fff3c4") if body["by"] == _own_sid else Color("c9c4d6")
				_game.float_text(monster.position, str(int(body["amount"])), color)
		Protocol.OP_MONSTER_DIED:
			if _monsters.has(body["id"]):
				_monsters[body["id"]].die()
				_monsters.erase(body["id"])
		Protocol.OP_MONSTER_ATTACK:
			_show_monster_attack(body)
		Protocol.OP_CHARACTER:
			_game.character.apply(body)
		Protocol.OP_PLAYER_ATTACK:
			_show_swing(body["sid"], int(body["facing"]))
		Protocol.OP_LOOT_SPAWNED:
			_add_drop(body["drop"])
		Protocol.OP_LOOT_REMOVED:
			_on_loot_removed(body)
		Protocol.OP_XP:
			var kind: Dictionary = _definitions.get(body["monster"], {})
			_game.hud.notify("%s defeated  +%d XP" % [kind.get("name", "Monster"), int(body["amount"])])
		Protocol.OP_PLAYER_RESPAWN:
			var at := Vector2(body["x"], body["y"])
			if body["sid"] == _own_sid:
				_game.player.respawn_at(at)
			elif _remotes.has(body["sid"]):
				_remotes[body["sid"]].teleport(at)


func _add_monster(data: Dictionary) -> void:
	var id: String = data["id"]
	if _monsters.has(id) or not _definitions.has(data["type"]):
		return
	var monster := RemoteMonster.new()
	monster.setup(_definitions[data["type"]], data)
	_game.world.entities.add_child(monster)
	_monsters[id] = monster


func _show_monster_attack(body: Dictionary) -> void:
	var victim: Node2D = _game.player if body["sid"] == _own_sid else _remotes.get(body["sid"])
	if victim == null:
		return
	if _monsters.has(body["id"]):
		_monsters[body["id"]].attack_towards(victim.position)
	if body["sid"] == _own_sid:
		_game.player.show_hit(int(body["amount"]), int(body["hp"]))
	else:
		victim.flash()
		_game.float_text(victim.position, str(int(body["amount"])), Color("ff8a8a"))


## Our own swing was already drawn when we pressed attack.
func _show_swing(sid: String, facing: int) -> void:
	if sid == _own_sid or not _remotes.has(sid):
		return
	var remote: RemotePlayer = _remotes[sid]
	remote.face(facing)
	var slash := SlashEffect.new()
	slash.setup(remote.facing_vector())
	slash.position = remote.position + BODY_CENTRE
	_game.world.effects.add_child(slash)


func _add_drop(data: Dictionary) -> void:
	var id: String = data["id"]
	if _drops.has(id):
		return
	var drop = _game.drops.spawn(data["item"], int(data["count"]), Vector2(data["x"], data["y"]))
	if drop != null:
		drop.server_id = id
		_drops[id] = drop


func _on_loot_removed(body: Dictionary) -> void:
	var amount := int(body["amount"])
	if body["by"] == _own_sid and amount > 0 and _game.items.has_item(body["item"]):
		_game.hud.notify("+%d %s" % [amount, _game.items.get_item(body["item"])["name"]])
	var id: String = body["id"]
	if not _drops.has(id):
		return
	if int(body["remaining"]) > 0:
		_drops[id].count = int(body["remaining"])
	else:
		_remove_drop(id)


func _remove_drop(id: String) -> void:
	_drops[id].collected = true
	_drops[id].queue_free()
	_drops.erase(id)


func _clear_world() -> void:
	for id: String in _monsters:
		_monsters[id].queue_free()
	_monsters.clear()
	for id: String in _drops.keys():
		_remove_drop(id)

