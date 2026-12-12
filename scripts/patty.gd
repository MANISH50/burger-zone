extends RefCounted
## One patty on the grill. Pure logic, no drawing, so it can be tested headless.
##
## Doneness runs from 0.0 (raw) through 1.0 (cooked) to 2.0 (burnt), once for
## each side. Only the side touching the grill cooks.

enum Result { PERFECT, GOOD, RAW, BURNT }

const COOK_RATE := 0.25        # doneness per second, so a side cooks in 4 s
const COOKED := 1.0            # a side is cooked from here
const PERFECT_LIMIT := 1.5     # and still perfect below here
const BURNT := 2.0             # and burnt from here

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


## Rupees earned for a patty with this result. Placeholder values for stage 1.
static func payout(r: int) -> int:
	match r:
		Result.PERFECT:
			return 40
		Result.GOOD:
			return 25
		Result.RAW:
			return 5
		_:
			return 0
