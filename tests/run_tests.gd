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
	var only := OS.get_environment("TEST_ONLY")
	if only == "":
		_core_tests()
	# Every tests/test_*.gd module has run(t) and calls t.check(cond, name).
	# Set TEST_ONLY=test_name to run just one module.
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	for f in files:
		if f.begins_with("test_") and f.ends_with(".gd"):
			if only != "" and f.get_basename() != only:
				continue
			print("-- ", f)
			var mod = load("res://tests/" + f)
			if mod == null or not mod.can_instantiate():
				check(false, "test module loads: " + f)
				continue
			mod.new().run(self)

	if failures == 0:
		print("All tests passed")
	quit(failures)


func _core_tests() -> void:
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

	# Every piece of art imports as a texture.
	var dir := DirAccess.open("res://art")
	var count := 0
	for f in dir.get_files():
		if f.ends_with(".svg"):
			var tex = load("res://art/" + f)
			check(tex is Texture2D, "art loads: " + f)
			count += 1
	check(count >= 15, "all art files are present")

	# The effects build without errors.
	var Fx = load("res://scripts/fx.gd")
	for fx in [Fx.make_steam(), Fx.make_smoke(), Fx.make_sparks(),
			Fx.burst_sizzle(Vector2.ZERO, 50.0), Fx.burst_smoke(Vector2.ZERO, 50.0),
			Fx.burst_sparkle(Vector2.ZERO, true)]:
		check(fx is CPUParticles2D, "effect builds: " + str(fx.amount) + " particles")
		fx.free()

	# The main scene loads and its script compiles.
	for path in ["res://scripts/main.gd", "res://scripts/fx.gd", "res://scripts/patty.gd"]:
		var scr = load(path)
		check(scr is GDScript and scr.can_instantiate(), "script compiles: " + path)
	var scene = load("res://scenes/main.tscn")
	check(scene is PackedScene and scene.can_instantiate(), "main scene loads")
