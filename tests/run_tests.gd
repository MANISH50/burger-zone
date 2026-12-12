extends SceneTree
## Headless logic tests. Run with:
##   godot --headless --path . -s res://tests/run_tests.gd

const Patty := preload("res://scripts/patty.gd")

var failures := 0


func check(cond: bool, name: String) -> void:
	if cond:
		print("PASS ", name)
	else:
		failures += 1
		printerr("FAIL ", name)


func cook(p, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		p.tick(0.1)
		t += 0.1


func _init() -> void:
	var p = Patty.new()
	check(p.result() == Patty.Result.RAW, "a new patty is raw")
	check(not p.wants_flip(), "a new patty does not want a flip")

	cook(p, 4.5)
	check(p.wants_flip(), "after 4.5 s the patty wants a flip")
	p.flip()
	cook(p, 4.5)
	check(p.ready_to_serve(), "after flipping and 4.5 s more it can be served")
	check(p.result() == Patty.Result.PERFECT, "flipping on time gives a perfect patty")

	var late = Patty.new()
	cook(late, 9.0)
	check(late.is_burnt(), "a patty left 9 s on one side burns")
	check(late.result() == Patty.Result.BURNT, "a burnt patty scores as burnt")

	var early = Patty.new()
	cook(early, 1.0)
	early.flip()
	cook(early, 4.5)
	check(early.result() == Patty.Result.RAW, "flipping too early leaves one side raw")

	check(Patty.payout(Patty.Result.PERFECT) > Patty.payout(Patty.Result.GOOD), "perfect pays more than good")
	check(Patty.payout(Patty.Result.BURNT) == 0, "burnt pays nothing")

	if failures == 0:
		print("All tests passed")
	quit(failures)
