extends Node
## Switches between the sign-in menu and the game, offline or online.

const InputActions := preload("res://scripts/core/input_actions.gd")
const NetworkManager := preload("res://scripts/net/network_manager.gd")
const AuthManager := preload("res://scripts/net/auth_manager.gd")
const OnlineSession := preload("res://scripts/net/online_session.gd")
const LoginMenu := preload("res://scripts/ui/login_menu.gd")
const GAME_SCENE := preload("res://scenes/main.tscn")

var _network: NetworkManager
var _menu: LoginMenu
var _game: Node2D
var _online: OnlineSession


func _ready() -> void:
	InputActions.register()
	_network = NetworkManager.new()
	add_child(_network)
	_network.session_expired.connect(_on_session_expired, CONNECT_DEFERRED)
	_show_menu("")
	if _network.auth.has_saved_session():
		_restore_session()


func _show_menu(message: String) -> void:
	_menu = LoginMenu.new()
	add_child(_menu)
	_menu.login_requested.connect(_on_login)
	_menu.register_requested.connect(_on_register)
	_menu.offline_requested.connect(_start_game.bind(false), CONNECT_DEFERRED)
	_menu.show_message(message)


func _restore_session() -> void:
	var menu := _menu
	menu.set_busy(true, "Restoring your session...")
	var result: AuthManager.SessionCheck = await _network.auth.restore()
	# The player may have moved on while we waited.
	if menu != _menu:
		return
	menu.set_busy(false)
	if result == AuthManager.SessionCheck.OK:
		_start_game(true)
	elif result == AuthManager.SessionCheck.UNREACHABLE:
		menu.show_message("Cannot reach the server. Sign in again later, or play offline.")
	else:
		menu.show_message("Your session expired. Please sign in.")


func _on_login(email: String, password: String, remember: bool) -> void:
	var menu := _menu
	menu.set_busy(true, "Signing in...")
	var problem: String = await _network.auth.login(email, password, remember)
	_finish_sign_in(menu, problem)


func _on_register(email: String, password: String, username: String, remember: bool) -> void:
	var menu := _menu
	menu.set_busy(true, "Creating your account...")
	var problem: String = await _network.auth.register(email, password, username, remember)
	_finish_sign_in(menu, problem)


func _finish_sign_in(menu: LoginMenu, problem: String) -> void:
	if menu != _menu:
		return
	menu.set_busy(false)
	if problem == "":
		_start_game(true)
	else:
		menu.show_message(problem)


func _start_game(online: bool) -> void:
	if _game != null:
		return
	_menu.queue_free()
	_menu = null
	_game = GAME_SCENE.instantiate()
	_game.online = online
	add_child(_game)
	if online:
		_online = OnlineSession.new()
		add_child(_online)
		_online.logout_requested.connect(_on_logout, CONNECT_DEFERRED)
		_online.setup(_game, _network)


func _end_game() -> void:
	if _online != null:
		_online.queue_free()
		_online = null
	if _game != null:
		_game.queue_free()
		_game = null


func _on_logout() -> void:
	if _game == null:
		return
	_end_game()
	_show_menu("Signing out...")
	var menu := _menu
	menu.set_busy(true, "Signing out...")
	await _network.logout()
	if menu == _menu:
		menu.set_busy(false)
		menu.show_message("Signed out.")


func _on_session_expired() -> void:
	_end_game()
	if _menu == null:
		_show_menu("Your session expired. Please sign in.")
