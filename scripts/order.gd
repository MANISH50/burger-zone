extends RefCounted
## One customer's order: a recipe from data/menu.json, and how well a built burger matches it.

const Balance := preload("res://scripts/balance.gd")
const Patty := preload("res://scripts/patty.gd")
const SELF_PATH := "res://scripts/order.gd"

var recipe_id: String = ""
var name: String = ""
var layers: Array = []         # layer ids, bottom to top
var base_price: int = 0


## A new order for one menu.json entry.
static func from_recipe(recipe: Dictionary) -> RefCounted:
	var o = load(SELF_PATH).new()
	o.recipe_id = String(recipe.get("id", ""))
	o.name = String(recipe.get("name", ""))
	o.layers = Array(recipe.get("layers", [])).duplicate()
	o.base_price = int(recipe.get("base_price", 0))
	return o


## Menu entries with unlock_day <= day.
static func unlocked(day: int) -> Array:
	return Balance.menu().filter(func(r): return int(r.get("unlock_day", 1)) <= day)


## Menu entries that unlock exactly on this day.
static func newly_unlocked(day: int) -> Array:
	return Balance.menu().filter(func(r): return int(r.get("unlock_day", 1)) == day)


## A random unlocked recipe for this day (the first menu entry if none is unlocked yet).
static func random_for_day(day: int, rng: RandomNumberGenerator) -> RefCounted:
	var pool := unlocked(day)
	if pool.is_empty():
		pool = [Balance.menu()[0]]
	return from_recipe(pool[rng.randi_range(0, pool.size() - 1)])


func patty_count() -> int:
	return layers.count("patty")


## Scores a built burger: {"mistakes", "price", "perfect", "doneness"}.
func score(built: Array, patty_results: Array) -> Dictionary:
	var mistakes := _edit_distance(built, layers)
	var doneness := 0.0
	var all_perfect := true
	for r in patty_results:
		doneness += Patty.pay_factor(r)
		if r != Patty.Result.PERFECT:
			all_perfect = false
	if patty_results.size() > 0:
		doneness /= patty_results.size()
	var penalty := Balance.num("scoring.penalty_per_mistake")
	var price := roundi(base_price * doneness * maxf(0.0, 1.0 - penalty * mistakes))
	return {
		"mistakes": mistakes,
		"price": maxi(price, 0),
		"perfect": mistakes == 0 and all_perfect,
		"doneness": doneness,
	}


## Levenshtein distance between two arrays of layer ids.
static func _edit_distance(a: Array, b: Array) -> int:
	var prev: Array = range(b.size() + 1)
	for i in range(1, a.size() + 1):
		var cur: Array = [i]
		for j in range(1, b.size() + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			cur.append(mini(mini(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost))
		prev = cur
	return prev[b.size()]
