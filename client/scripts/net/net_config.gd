extends RefCounted
## Server address from data/server.json. The server key identifies the game
## client to Nakama and is not a secret credential.

const JsonFile := preload("res://scripts/core/json_file.gd")
const PATH := "res://data/server.json"

var host := "127.0.0.1"
var port := 7350
var scheme := "http"
var server_key := "defaultkey"


func load_file() -> void:
	var data := JsonFile.read_object(PATH)
	host = str(data.get("host", host))
	port = int(data.get("port", port))
	scheme = str(data.get("scheme", scheme))
	server_key = str(data.get("server_key", server_key))


## `-- --profile=2` keeps a second client's saved session separate on one PC.
static func session_path() -> String:
	var suffix := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--profile="):
			suffix = "_" + argument.get_slice("=", 1).validate_filename()
	return "user://session%s.dat" % suffix
