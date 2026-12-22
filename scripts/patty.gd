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

## Doneness this close below a limit already counts as reaching it, so
## frame-time rounding (4 s of 1/60 s ticks = 0.99999994) cannot cost a frame.
const EPS := 0.0005

var bottom := 0.0              # doneness of the side on the grill
var top := 0.0                 # doneness of the side facing up
var flipped := false


func tick(delta: float) -> void:
	bottom = clampf(bottom + COOK_RATE * maxf(delta, 0.0), 0.0, BURNT + 0.5)


func flip() -> void:
	var t := top
	top = bottom
	bottom = t
	flipped = true


func is_burnt() -> bool:
	return bottom >= BURNT - EPS or top >= BURNT - EPS


static func _cooked(d: float) -> bool:
	return d >= COOKED - EPS


## True when the side on the grill is cooked and the raw side is still up:
## the only moment a flip is allowed.
func wants_flip() -> bool:
	return _cooked(bottom) and not _cooked(top) and not is_burnt()


## True when both sides are cooked and the patty can come off.
func ready_to_serve() -> bool:
	return _cooked(bottom) and _cooked(top) and not is_burnt()


func result() -> int:
	if is_burnt():
		return Result.BURNT
	if not _cooked(bottom) or not _cooked(top):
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
