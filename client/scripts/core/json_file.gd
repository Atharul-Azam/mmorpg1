extends RefCounted
## Reads a JSON object from disk and logs why when it cannot.


static func read_object(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Missing file: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("Invalid JSON object: %s" % path)
		return {}
	return parsed
