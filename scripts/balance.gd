extends RefCounted
## Loads the balance data in res://data (JSON) once and caches it.
## Game code reads every tunable number through here, never from constants.

const DATA_DIR := "res://data/"

static var _cache := {}


static func _load(name: String) -> Variant:
	if not _cache.has(name):
		var f := FileAccess.open(DATA_DIR + name + ".json", FileAccess.READ)
		if f == null:
			push_error("Balance: cannot open %s.json" % name)
			return {}
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed == null:
			push_error("Balance: %s.json is not valid JSON" % name)
			return {}
		_cache[name] = parsed
	return _cache[name]


static func balance() -> Dictionary:
	return _load("balance")


static func ingredients() -> Dictionary:
	return _load("ingredients")


static func menu() -> Array:
	return _load("menu")


## Reads a number from balance.json by dotted path, e.g. "queue.patience_min".
static func num(path: String) -> float:
	var v: Variant = balance()
	for key in path.split("."):
		if typeof(v) != TYPE_DICTIONARY or not v.has(key):
			push_error("Balance: missing " + path)
			return 0.0
		v = v[key]
	return float(v)


## True when balance.json has a value at this dotted path.
static func has(path: String) -> bool:
	var v: Variant = balance()
	for key in path.split("."):
		if typeof(v) != TYPE_DICTIONARY or not v.has(key):
			return false
		v = v[key]
	return true
