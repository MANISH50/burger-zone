extends SceneTree
## Renders a few moments of play to PNG files, so the look can be checked
## without a phone. Run under a display, for example in CI with xvfb:
##   godot --path . --rendering-driver opengl3 --resolution 720x1280 \
##         --fixed-fps 60 -s res://tests/screenshot.gd

var main: Node
var frame := 0
var out_dir := ""


func _initialize() -> void:
	out_dir = ProjectSettings.globalize_path("res://build/screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func _process(_delta: float) -> bool:
	frame += 1
	match frame:
		90:
			_shot("1_customer_orders")
			main._tap_slot(0)
			main._tap_slot(1)
		100:
			# Patty 1 is ready to flip; patty 2 is flipped and nearly done.
			main.slots[0].bottom = 1.15
			main.slots[1].bottom = 1.1
			main._tap_slot(1)
			main.slots[1].bottom = 1.05
		130:
			_shot("2_grill_flip_and_serve")
			main._tap_slot(1)
		150:
			_shot("3_burger_building")
		200:
			_shot("4_handed_over")
			main.slots[0].bottom = 2.2
		230:
			_shot("5_burnt_smoke")
			return true
	return false
