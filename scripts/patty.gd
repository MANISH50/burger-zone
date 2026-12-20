extends RefCounted
## One patty on the grill. Pure logic, no drawing, so it can be tested headless.
##
## Doneness runs from 0.0 (raw) through 1.0 (cooked) to 2.0 (burnt), once for
## each side. Only the side touching the grill cooks.

enum Result { PERFECT, GOOD, RAW, BURNT }

const Balance := preload("res://scripts/balance.gd")

## Tunables from data/balance.json "patty"; static so they are set before any patty exists.
static var COOK_RATE: float = Balance.num("patty.cook_rate")          # doneness per second
static var COOKED: float = Balance.num("patty.cooked")                # a side is cooked from here
static var PERFECT_LIMIT: float = Balance.num("patty.perfect_limit")  # and still perfect below here
static var BURNT: float = Balance.num("patty.burnt")                  # and burnt from here

var bottom := 0.0              # doneness of the side on the grill
var top := 0.0                 # doneness of the side facing up
var flipped := false


func tick(delta: float) -> void:
	bottom = minf(bottom + COOK_RATE * delta, BURNT + 0.5)


func flip() -> void:
	var t := top
	top = bottom
	bottom = t
	flipped = true


func is_burnt() -> bool:
	return bottom >= BURNT or top >= BURNT


## True when the bottom side is cooked and should be flipped now.
func wants_flip() -> bool:
	return not flipped and bottom >= COOKED and bottom < BURNT


## True when both sides are cooked and the patty can come off.
func ready_to_serve() -> bool:
	return flipped and bottom >= COOKED and not is_burnt()


func result() -> int:
	if is_burnt():
		return Result.BURNT
	if bottom < COOKED or top < COOKED:
		return Result.RAW
	if bottom < PERFECT_LIMIT and top < PERFECT_LIMIT:
		return Result.PERFECT
	return Result.GOOD


static func result_name(r: int) -> String:
	match r:
		Result.PERFECT:
			return "PERFECT!"
		Result.GOOD:
			return "Good"
		Result.RAW:
			return "Too raw"
		_:
			return "Burnt"


## Share of a burger's price this doneness earns, from balance.json "doneness_pay".
static func pay_factor(r: int) -> float:
	var key := "BURNT"
	match r:
		Result.PERFECT:
			key = "PERFECT"
		Result.GOOD:
			key = "GOOD"
		Result.RAW:
			key = "RAW"
	return Balance.num("doneness_pay." + key)


## Stage 1 shim for main.gd: rupees for one patty on a 40 rupee burger.
static func payout(r: int) -> int:
	return roundi(40.0 * pay_factor(r))
