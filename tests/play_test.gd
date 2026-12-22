extends SceneTree
## Plays the real main scene with simulated taps and checks the screen flow:
##   godot --headless --path . --fixed-fps 60 -s res://tests/play_test.gd

const Save := preload("res://scripts/save.gd")
const PATH := "user://play_test_save.json"

var main
var failures := 0


func _initialize() -> void:
	Save.default_path = PATH
	_clean()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_play()


func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ", name)
	if not ok:
		failures += 1


func _wait(seconds: float) -> void:
	for i in ceili(seconds * 60.0):
		await process_frame


func _tap(pos: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		root.push_input(e, true)
	await process_frame


func _tap_layer(id: String) -> void:
	await _tap(main._tray_rect(main.tray_ids.find(id)).get_center())


func _play() -> void:
	await _wait(1.0)
	check(not ProjectSettings.get_setting("application/config/quit_on_go_back"), "Android does not quit on Back by itself")
	await _tap(Vector2(360, 640))
	check(main.state == main.State.PLAY, "a tap on the intro opens the cart")
	await _wait(0.8)
	var grill: Vector2 = main._slot_centers()[0]
	await _tap(grill)
	await _tap(grill)
	check(main.slots[0] != null and not main.slots[0].flipped, "a double tap does not flip a raw patty")
	await _wait(3.0)
	check(main.queue.customers.size() == 1, "the first customer arrives")

	# Pause freezes everything; one tap resumes and does nothing else.
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var time_before: float = main.day.time_left
	var done_before: float = main.slots[0].bottom
	await _wait(2.0)
	check(main.paused and main.day.time_left == time_before and main.slots[0].bottom == done_before, "leaving the app freezes clock and grill")
	await _tap(grill)
	check(not main.paused, "a tap resumes")
	await _wait(0.4)
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(main.paused, "Back pauses a running day")
	await _wait(0.8)
	await _tap(grill)
	await _wait(0.4)

	while not main.slots[0].wants_flip():
		await process_frame
	await _tap(grill)
	check(main.slots[0].flipped, "a cooked side can be flipped")
	while not main.slots[0].ready_to_serve():
		await process_frame
	await _tap(grill)
	check(main.slots[0] == null and main.stack.patties() == 1, "a ready patty goes on the board")
	await _tap(Vector2(main._queue_x(0), main._counter_top() - 150))
	check(main.day.served == 0, "tapping the customer does not serve")
	for id in main.queue.front().order.layers.slice(2):
		await _tap_layer(id)
	await _tap(main._board_center())
	check(not main.stack.is_closed(), "tapping the burger takes the top bun off")
	await _tap_layer("bun_top")
	await _tap(main._bell_pos())
	check(main.day.served == 1 and main.day.perfect == 1, "the bell serves a perfect burger")
	var earned: int = main.day.earnings
	check(earned > 0, "the customer pays")

	# Close the day with one patty left on the grill.
	await _wait(3.0)
	main.queue.customers.clear()
	main.looks.clear()
	await _tap(grill)
	main.queue.open = false
	main.day.time_left = 0.01
	while main.state != main.State.SUMMARY:
		await process_frame
	await _tap(main._button_rect().get_center())
	check(main.state == main.State.SUMMARY, "a leftover tap cannot skip the summary")
	check(int(main.summary.wasted) == 1, "the patty left on the grill counts as waste")
	check(Save.load_game().rupees == earned and Save.load_game().day == 2, "the takings are saved once")
	await _wait(1.0)
	await _tap(main._button_rect().get_center())
	check(main.state == main.State.INTRO and main.day.day_number == 2, "Next day opens day 2")
	await _check_layout()
	_clean()
	print("Play test passed" if failures == 0 else "Play test failed")
	quit(failures)


## Orders and speech must fit on phones and tablets, for every recipe.
func _check_layout() -> void:
	for size in [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(960, 1280)]:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = size
		await process_frame
		check(main._size() == Vector2(size), "the screen is %s" % size)
		var fits := true
		var apart := true
		var clear := true
		var bubbles: Array = []
		for i in 3:
			bubbles.append(main._bubble_rect(main._queue_x(i), i == 0))
		for i in 3:
			var area: Rect2 = main._bubble_burger_rect(bubbles[i])
			for r in main.Balance.menu():
				var w: float = main._burger_fit(r.layers, area)
				fits = fits and w > 70.0 and w * main._layers_height(r.layers, main.BUBBLE_GAP) <= area.size.y + 0.5
				fits = fits and main._text_w(r.name, main.MIN_FONT) < bubbles[i].size.x - 12.0
			if i > 0:
				apart = apart and not bubbles[i - 1].intersects(bubbles[i])
			for line in ["Close, but not my order.", "Shaandaar! Worth it."]:
				var l: Rect2 = main._line_rect(main._queue_x(i), line)
				clear = clear and l.position.x >= 0.0 and l.end.x <= size.x
				for b in bubbles:
					clear = clear and not b.intersects(l)
		check(fits, "every recipe fits its order bubble at %s" % size)
		check(apart, "order bubbles do not overlap at %s" % size)
		check(clear, "speech stays on screen and off the orders at %s" % size)


func _clean() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(PATH + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH + suffix))
