extends RefCounted
## Saves and loads progress as JSON (user://save.json by default).
## A missing or broken file gives defaults(); missing keys are filled from
## defaults() and unknown keys are kept, so old saves keep working.

const DEFAULT_PATH := "user://save.json"
const INT_KEYS := ["version", "day", "rupees"]


static func defaults() -> Dictionary:
	return {"version": 1, "day": 1, "rupees": 0, "best_stars": {}}


static func load_game(path := DEFAULT_PATH) -> Dictionary:
	var data := defaults()
	if not FileAccess.file_exists(path):
		return data
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return data
	var json := JSON.new()      # JSON.new().parse() fails quietly, unlike parse_string()
	if json.parse(f.get_as_text()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return data
	var parsed: Dictionary = json.data
	for key in parsed:
		data[key] = parsed[key]
	# JSON numbers come back as floats; give the known counters back as ints.
	for key in INT_KEYS:
		if typeof(data[key]) == TYPE_FLOAT:
			data[key] = int(data[key])
	if typeof(data.best_stars) != TYPE_DICTIONARY:
		data.best_stars = {}
	for k in data.best_stars:
		if typeof(data.best_stars[k]) == TYPE_FLOAT:
			data.best_stars[k] = int(data.best_stars[k])
	return data


## Writes to a temp file first, then renames it over the save, so a crash
## mid-write never leaves a half-written save. Returns true on success.
static func save_game(data: Dictionary, path := DEFAULT_PATH) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err == OK:
		return true
	# Fall back to a direct write if the rename is refused.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	f = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true
