extends RefCounted
## One working day: the clock, the takings, the combo streak and the stars.
## Pure logic; numbers come from balance.json day.* and combo.*.

const Balance := preload("res://scripts/balance.gd")

var day_number: int
var time_left: float
var earnings := 0              # prices + tips + combo bonuses
var tips := 0
var served := 0
var perfect := 0
var lost := 0
var wasted := 0
var combo := 0
var best_combo := 0


func _init(number: int) -> void:
	day_number = number
	time_left = Balance.num("day.length_seconds")


## Rupees needed for one star today.
func goal() -> int:
	return int(Balance.num("day.goal_base") + Balance.num("day.goal_per_day") * (day_number - 1))


func tick(delta: float) -> void:
	time_left = maxf(time_left - delta, 0.0)


## True while new customers may still come.
func is_open() -> bool:
	return time_left > 0.0


## Books a CustomerQueue.serve_front() result. Returns the combo bonus paid.
## A perfect serve grows the combo; any other serve breaks it.
func record_serve(serve: Dictionary) -> int:
	var price := int(serve.get("price", 0))
	var tip := int(serve.get("tip", 0))
	served += 1
	tips += tip
	var bonus := 0
	if bool(serve.get("perfect", false)):
		perfect += 1
		combo += 1
		best_combo = maxi(best_combo, combo)
		bonus = mini(int(Balance.num("combo.bonus_per_step")) * (combo - 1), int(Balance.num("combo.max_bonus")))
	else:
		# The combo counts perfect burgers in a row: anything less breaks it.
		combo = 0
	earnings += price + tip + bonus
	return bonus


## A customer ran out of patience; the combo breaks.
func record_lost() -> void:
	lost += 1
	combo = 0


## A binned patty or burger.
func record_waste() -> void:
	wasted += 1


## 0..3 stars: one for each star_fractions entry that earnings / goal reaches.
func stars() -> int:
	var g := goal()
	if g <= 0:
		return 3
	var ratio := float(earnings) / g
	var n := 0
	for f in Balance.balance().get("day", {}).get("star_fractions", []):
		if ratio >= float(f):
			n += 1
	return mini(n, 3)


func summary() -> Dictionary:
	return {
		"day_number": day_number,
		"earnings": earnings,
		"tips": tips,
		"served": served,
		"perfect": perfect,
		"lost": lost,
		"wasted": wasted,
		"best_combo": best_combo,
		"stars": stars(),
		"goal": goal(),
	}
