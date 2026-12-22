extends RefCounted
## Saves and loads progress as JSON (user://save.json by default).
##
## Safety rules, because a lost save is the worst bug a player can meet:
## - Every field is checked and cleaned on load, so a damaged or hand-edited
##   file can never crash the game; anything unusable falls back to defaults().
## - A save is written to a temp file, checked, and only then renamed over the
##   real one. Before that, the last good save is kept as <path>.bak, and
##   load_game() falls back to it when the main file is missing or unreadable.
## - save_game() returns false (and leaves the old save alone) on any failure,
##   for example when the phone's storage is full.
## Unknown keys are kept, so older and newer saves keep working.

const VERSION := 1
const MAX_RUPEES := 1_000_000_000_000

## Tests and the screenshot script point this somewhere else so they never
## touch a real save.
static var default_path := "user://save.json"


static func defaults() -> Dictionary:
	return {"version": VERSION, "day": 1, "rupees": 0, "best_stars": {}}


static func load_game(path := "") -> Dictionary:
	if path == "":
		path = default_path
	var raw = _read(path)
	if raw == null:
		raw = _read(path + ".bak")
	return sanitise(raw if raw != null else {})


## Cleans a parsed save into the shape the game expects.
static func sanitise(raw: Dictionary) -> Dictionary:
	var data := defaults()
	for key in raw:
		data[key] = raw[key]
	data.version = _to_int(raw.get("version"), VERSION, 1, 1_000_000)
	data.day = _to_int(raw.get("day"), 1, 1, 1_000_000)
	data.rupees = _to_int(raw.get("rupees"), 0, 0, MAX_RUPEES)
	var stars := {}
	var bs = raw.get("best_stars")
	if typeof(bs) == TYPE_DICTIONARY:
		for k in bs:
			stars[str(k)] = _to_int(bs[k], 0, 0, 3)
	data.best_stars = stars
	return data


## Writes the save safely. Returns true only when it is on disk in full.
static func save_game(data: Dictionary, path := "") -> bool:
	if path == "":
		path = default_path
	var text := JSON.stringify(data, "\t")
	var tmp := path + ".tmp"
	if not _write_checked(tmp, text):
		_remove(tmp)
		return false
	# Keep the current save as a backup, but only if it is a good one.
	if FileAccess.file_exists(path) and _read(path) != null:
		_remove(path + ".bak")
		DirAccess.rename_absolute(_abs(path), _abs(path + ".bak"))
	if DirAccess.rename_absolute(_abs(tmp), _abs(path)) == OK:
		return true
	# Some file systems refuse the rename: write in place, still checked.
	_remove(tmp)
	return _write_checked(path, text)


static func _write_checked(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(text)
	ok = ok and f.get_error() == OK
	f.close()
	if not ok:
		return false
	# Read it back: a full disk can leave a short or empty file without an error.
	return FileAccess.get_file_as_string(path) == text


## The parsed dictionary at path, or null when missing, empty or broken.
static func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var json := JSON.new()      # JSON.new().parse() fails quietly, unlike parse_string()
	if json.parse(f.get_as_text()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return null
	return json.data


static func _to_int(v: Variant, fallback: int, lo: int, hi: int) -> int:
	var n := fallback
	match typeof(v):
		TYPE_INT:
			n = v
		TYPE_FLOAT:
			if is_finite(v):
				n = int(clampf(v, lo, hi))
		TYPE_STRING:
			if String(v).is_valid_int():
				n = String(v).to_int()
	return clampi(n, lo, hi)


static func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)


static func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(_abs(path))
