class_name DataLoader
extends RefCounted
## Shared helper for reading balance/config files in res://data/.


## Returns the JSON object at `path`, or an empty Dictionary (with an error
## logged) if the file is missing or isn't a JSON object.
static func load_json(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("%s is not a JSON object" % path)
		return {}
	return parsed
