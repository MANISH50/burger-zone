extends RefCounted
## The burger being built on the board, bottom to top. Pure logic.

const Balance := preload("res://scripts/balance.gd")

var layers: Array = ["bun_bottom"]
var patty_results: Array = []   # one Patty.Result per patty, in stacking order


## Adds a layer on top. Patties carry their doneness result.
## False when the burger is closed or already has scoring.max_layers layers.
func add(id: String, patty_result: int = -1) -> bool:
	if is_closed() or layers.size() >= int(Balance.num("scoring.max_layers")):
		return false
	layers.append(id)
	if id == "patty":
		patty_results.append(patty_result)
	return true


## Removes the top layer (never the bottom bun). Returns its id, or "" if nothing to remove.
func pop() -> String:
	if layers.size() <= 1:
		return ""
	var id: String = layers.pop_back()
	if id == "patty" and not patty_results.is_empty():
		patty_results.pop_back()
	return id


## Takes the top topping back off. A patty stays put, so a stray tap cannot
## throw away cooked food. Returns its id, or "" when nothing came off.
func undo() -> String:
	return "" if is_empty() or layers.back() == "patty" else pop()


func clear() -> void:
	layers = ["bun_bottom"]
	patty_results = []


func is_closed() -> bool:
	return layers.size() > 1 and layers.back() == "bun_top"


func is_empty() -> bool:
	return layers.size() <= 1


func patties() -> int:
	return layers.count("patty")
