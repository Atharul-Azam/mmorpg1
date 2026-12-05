extends RefCounted
## Registration, login, logout and the session. Passwords are sent to Nakama and
## never stored here; tokens are never printed.

enum SessionCheck { OK, EXPIRED, UNREACHABLE }

const NetConfig := preload("res://scripts/net/net_config.gd")
const MIN_PASSWORD := 8

var session: NakamaSession
var _client: NakamaClient
var _remember := false


func _init(client: NakamaClient) -> void:
	_client = client


func is_signed_in() -> bool:
	return session != null


## Each of register and login returns "" on success or a message for the player.
func register(email: String, password: String, username: String, remember: bool) -> String:
	var problem := _check_fields(email, password)
	if problem != "":
		return problem
	if not _is_valid_username(username):
		return "Username: 3-16 characters, a-z, 0-9 or _"
	var result: NakamaSession = await _client.authenticate_email_async(email, password, username, true)
	if result.is_exception():
		return _describe(result.get_exception(), "That email is already registered.")
	if not result.created:
		await _client.session_logout_async(result)
		return "That email is already registered."
	_accept(result, remember)
	return ""


func login(email: String, password: String, remember: bool) -> String:
	var problem := _check_fields(email, password)
	if problem != "":
		return problem
	var result: NakamaSession = await _client.authenticate_email_async(email, password, null, false)
	if result.is_exception():
		return _describe(result.get_exception(), "Incorrect email or password.")
	_accept(result, remember)
	return ""


func has_saved_session() -> bool:
	return FileAccess.file_exists(NetConfig.session_path())


## Restores a remembered session by refreshing it.
func restore() -> SessionCheck:
	var file := FileAccess.open_encrypted_with_pass(NetConfig.session_path(), FileAccess.READ, _file_key())
	if file == null:
		forget()
		return SessionCheck.EXPIRED
	var saved: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not saved is Dictionary:
		forget()
		return SessionCheck.EXPIRED
	session = NakamaSession.new(str(saved.get("token", "")), false, str(saved.get("refresh_token", "")))
	_remember = true
	return await _refresh()


## Makes sure the access token is usable, refreshing it when close to expiry.
func ensure_session() -> SessionCheck:
	if session == null:
		return SessionCheck.EXPIRED
	if session.is_valid() and not session.would_expire_in(60):
		return SessionCheck.OK
	return await _refresh()


func logout() -> void:
	var old := session
	forget()
	if old != null:
		await _client.session_logout_async(old)


## Drops the session locally, including any saved copy.
func forget() -> void:
	session = null
	_remember = false
	if has_saved_session():
		DirAccess.remove_absolute(NetConfig.session_path())


func _refresh() -> SessionCheck:
	var current := session
	if current == null or current.refresh_token == "" or current.is_refresh_expired():
		forget()
		return SessionCheck.EXPIRED
	var result: NakamaSession = await _client.session_refresh_async(current)
	if result.is_exception():
		var status := result.get_exception().status_code
		if status == 401 or status == 404 or status == 403:
			forget()
			return SessionCheck.EXPIRED
		return SessionCheck.UNREACHABLE
	_accept(result, _remember)
	return SessionCheck.OK


func _accept(new_session: NakamaSession, remember: bool) -> void:
	session = new_session
	_remember = remember
	if not remember:
		if has_saved_session():
			DirAccess.remove_absolute(NetConfig.session_path())
		return
	var file := FileAccess.open_encrypted_with_pass(NetConfig.session_path(), FileAccess.WRITE, _file_key())
	if file == null:
		push_warning("Could not save the session")
		return
	file.store_string(JSON.stringify({"token": session.token, "refresh_token": session.refresh_token}))
	file.close()


## Keeps tokens from being readable at a glance; not protection against local malware.
func _file_key() -> String:
	return "mosswater:" + OS.get_unique_id()


func _check_fields(email: String, password: String) -> String:
	if not ("@" in email and "." in email):
		return "Enter a valid email address."
	if password.length() < MIN_PASSWORD:
		return "Password needs at least %d characters." % MIN_PASSWORD
	return ""


func _is_valid_username(username: String) -> bool:
	var pattern := RegEx.create_from_string("^[a-z0-9_]{3,16}$")
	return pattern.search(username) != null


func _describe(error: NakamaException, credentials_message: String) -> String:
	match error.status_code:
		401, 404:
			return credentials_message
		409:
			return "That username is taken."
		400, 403:
			return error.message
	if error.status_code < 100:
		return "Cannot reach the server. Is it running?"
	return "Server error (%d). Try again." % error.status_code
