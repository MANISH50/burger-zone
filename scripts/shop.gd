extends RefCounted
## The shop's rules for serving a burger and closing a day. Pure logic, so it
## is tested headless; main.gd only draws, animates and routes taps.

const Balance := preload("res://scripts/balance.gd")
const Patty := preload("res://scripts/patty.gd")
const Save := preload("res://scripts/save.gd")


## Scores the burger on the board for the front customer, takes payment and
## books it in the day. Clears the board. Returns {} when nobody is waiting or
## the board is empty; otherwise CustomerQueue.serve_front()'s result plus
## "bonus" (combo rupees), "mood" (see mood()), "reason" (see reason()) and "layers"/"patty_results"
## (a copy of the burger, for the hand-over animation).
static func serve(queue, day, stack) -> Dictionary:
	var front: Dictionary = queue.front()
	if front.is_empty() or stack.is_empty():
		return {}
	var built: Array = stack.layers.duplicate()
	var patties: Array = stack.patty_results.duplicate()
	var res: Dictionary = queue.serve_front(front.order.score(built, patties))
	res.bonus = day.record_serve(res)
	res.mood = mood(res, patties)
	res.reason = reason(res, patties, front.order.patty_count())
	res.layers = built
	res.patty_results = patties
	stack.clear()
	return res


## How the customer feels about a serve: "perfect", "happy", "burnt", "raw",
## "close" (one mistake) or "wrong".
static func mood(res: Dictionary, patty_results: Array) -> String:
	var mistakes := int(res.get("mistakes", 0))
	if mistakes == 0:
		if bool(res.get("perfect", false)):
			return "perfect"
		if patty_results.has(Patty.Result.BURNT):
			return "burnt"
		if patty_results.has(Patty.Result.RAW) or patty_results.is_empty():
			return "raw"
		return "happy"
	return "close" if mistakes == 1 else "wrong"


## Why the customer paid less than the full price, in a few words
## ("1 mistake -40%, burnt patty"), or "" when they paid all of it.
static func reason(res: Dictionary, patty_results: Array, patties_ordered: int) -> String:
	var parts: Array = []
	var mistakes := int(res.get("mistakes", 0))
	if mistakes > 0:
		var cut := roundi(minf(Balance.num("scoring.penalty_per_mistake") * mistakes, 1.0) * 100.0)
		parts.append("%d mistake%s -%d%%" % [mistakes, "" if mistakes == 1 else "s", cut])
	if patty_results.size() < patties_ordered:
		parts.append("missing patty")
	elif patty_results.has(Patty.Result.BURNT):
		parts.append("burnt patty")
	elif patty_results.has(Patty.Result.RAW):
		parts.append("raw patty")
	elif patty_results.has(Patty.Result.GOOD):
		parts.append("overcooked patty")
	return ", ".join(parts)


## Ends the day: books leftovers (patties on the grill, a burger on the board)
## as waste, adds the takings to the save, records the best stars and moves
## the save to the next day. Returns day.summary() plus "saved" (bool).
static func close_day(day, save_data: Dictionary, leftovers: int, save_path := "") -> Dictionary:
	for i in leftovers:
		day.record_waste()
	var summary: Dictionary = day.summary()
	save_data.rupees = mini(int(save_data.rupees) + day.earnings, Save.MAX_RUPEES)
	var key := str(day.day_number)
	var best: Dictionary = save_data.best_stars
	best[key] = maxi(int(best.get(key, 0)), int(summary.stars))
	save_data.day = day.day_number + 1
	summary.saved = Save.save_game(save_data, save_path)
	return summary
