extends SceneTree
## Renders a few moments of a stage 2 day to PNG files, so the look can be
## checked without a phone. Run under a display, for example in CI with xvfb:
##   godot --path . --rendering-driver opengl3 --resolution 720x1280 \
##         --fixed-fps 60 -s res://tests/screenshot.gd
## Uses its own save file, so it never touches a real one.

const Save := preload("res://scripts/save.gd")

var main: Node
var frame := 0
var out_dir := ""


func _initialize() -> void:
	out_dir = ProjectSettings.globalize_path("res://build/screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	Save.default_path = "user://screenshot_save.json"
	# Day 4, so VIPs, the menu card and most toppings show up.
	Save.save_game({"version": 1, "day": 4, "rupees": 820, "best_stars": {}})
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func _process(_delta: float) -> bool:
	frame += 1
	main.paused = false             # a headless window may report lost focus
	main.input_lock = 0.0
	match frame:
		40:
			_shot("1_day_intro")
			main.state = main.State.PLAY
			main.rng.seed = 7
		60:
			# Fill the queue quickly.
			for i in 3:
				for e in main.queue.tick(12.0):
					main._on_queue_event(e)
			main.queue.customers[0].vip = true
			# The tallest order, a worried face and an angry one.
			var menu: Array = main.Balance.menu()
			main.queue.customers[1].order = main.Order.from_recipe(menu[4])
			main.queue.customers[1].patience *= 0.4
			main.queue.customers[2].order = main.Order.from_recipe(menu[1])
			main.queue.customers[2].patience *= 0.2
			main._tap_slot(0)
			main._tap_slot(1)
		70:
			main.slots[0].bottom = 1.15
			main.slots[1].bottom = 1.1
			main._tap_slot(1)
			main.slots[1].bottom = 1.2
		110:
			_shot("2_queue_and_grill")
			# Build the front customer's order exactly.
			var order = main.queue.front().order
			for id in order.layers.slice(1):
				if id == "patty":
					main._add_layer("patty", 0)
				else:
					main._add_layer(id)
		150:
			_shot("3_burger_built")
			main.day.combo = 2
			main._serve()
		165:
			_shot("4_served")
		190:
			# A wrong burger: the price cut is explained.
			main._add_layer("patty", 1)
			main._add_layer("bun_top")
			main._serve()
		212:
			_shot("4b_wrong_order")
		240:
			main.day.time_left = 0.0
			main.queue.open = false
			main.queue.customers.clear()
			main.leavers.clear()
		260:
			_shot("5_day_summary")
			Save.save_game(Save.defaults())
			return true
	return false
