extends SceneTree
## Plays the 3D prototype with simulated taps. With a display it also saves screenshots:
##   godot --headless --path . --fixed-fps 60 -s res://tests/play_proto3d.gd
##   godot --path . --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 60 -s res://tests/play_proto3d.gd -- shots

var main
var failures := 0
var shots := "shots" in OS.get_cmdline_user_args()


func _initialize() -> void:
	main = load("res://scenes/proto3d.tscn").instantiate()
	root.add_child(main)
	_play()


func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ", name)
	failures += 0 if ok else 1


func _wait(seconds: float) -> void:
	for i in ceili(seconds * 60.0):
		await process_frame


func _shot(name: String) -> void:
	if not shots:
		return
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://build/screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_png(dir.path_join("3d_" + name + ".png"))
	print("saved 3d_%s, %d draw calls, %d triangles" % [name,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


## Cooks the side on the grill without waiting for real time.
func _cook(i: int, until: float) -> void:
	var rules = main.slots[i].rules
	while rules.bottom < until:
		rules.tick(1.0 / 60.0)
	await _wait(0.05)


func _tap(world: Vector3) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = main.cam.unproject_position(world)
		root.push_input(e, true)
	await process_frame


func _play() -> void:
	await _wait(0.3)
	await _shot("1_start")
	await _tap(main._slot_pos(0))
	await _tap(main._slot_pos(0))
	await _wait(0.6)
	check(main.slots[0] != null and not main.slots[0].turned, "a tap puts a patty on the grill")
	await _tap(main._slot_pos(1))
	await _wait(0.6)
	await _cook(0, 1.05)
	check(main.slots[0].rules.wants_flip(), "a cooked side asks for a flip")
	await _shot("2_flip_time")
	await _tap(main._slot_pos(0))
	await _wait(0.2)
	await _shot("3_flipping")
	await _wait(0.6)
	check(main.slots[0].turned and not main.slots[0].busy, "a cooked side flips and lands")
	await _cook(0, 1.05)
	await _tap(main._slot_pos(0))
	check(main.slots[0] == null and main.stack.patties() == 1, "a ready patty goes on the bun")
	for i in main.TRAY.size():
		await _tap(main._tray_pos(i))
		check(main.stack.layers.back() == main.TRAY[i], "tapping the tray adds " + main.TRAY[i])
		await _wait(0.25)
		if i == 2:
			await _shot("4_stacking")
	await _wait(0.7)
	check(main.busy == 0 and main.burger.get_child_count() == main.stack.layers.size(), "every layer lands on the burger")
	var tops: Array = []
	for n in main.burger.get_children():
		tops.append(n.position.y)
	var sorted_tops := tops.duplicate()
	sorted_tops.sort()
	check(tops[0] == sorted_tops[0] and tops.back() == sorted_tops.back(), "the bun closes the burger")
	await _shot("5_burger")
	await _tap(main.PLATE)
	await _wait(1.2)
	check(main.stack.is_empty() and not main.serving, "serving clears the plate for the next burger")
	await _cook(1, 2.6)
	await _shot("6_burnt")
	await _tap(main._slot_pos(1))
	check(main.slots[1] == null, "a burnt patty can be binned")
	await _wait(0.3)
	print("3D play test passed" if failures == 0 else "3D play test failed")
	quit(failures)
