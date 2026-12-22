extends Node2D
## Stage 2 playable scene: a street burger cart over a short working day.
## Customers queue at the counter, each with their own order. The cook grills
## patties, stacks each burger by hand on the board and serves it.
## Logic lives in plain scripts (order, stack, customer_queue, day, save);
## this file only lays out, draws and routes taps. Numbers live in res://data.

const Balance := preload("res://scripts/balance.gd")
const Patty := preload("res://scripts/patty.gd")
const Order := preload("res://scripts/order.gd")
const Stack := preload("res://scripts/stack.gd")
const CustomerQueue := preload("res://scripts/customer_queue.gd")
const Day := preload("res://scripts/day.gd")
const Save := preload("res://scripts/save.gd")
const Shop := preload("res://scripts/shop.gd")
const Fx := preload("res://scripts/fx.gd")

const QUEUE_X := [0.20, 0.50, 0.80]   # customer spots along the counter, front first

const TEX_STREET := preload("res://art/street.svg")
const TEX_AWNING := preload("res://art/awning.svg")
const TEX_COUNTER := preload("res://art/counter.svg")
const TEX_BOARD := preload("res://art/board.svg")
const TEX_GRILL := preload("res://art/grill.svg")
const TEX_PATTY_RAW := preload("res://art/patty_raw.svg")
const TEX_PATTY_COOKED := preload("res://art/patty_cooked.svg")
const TEX_PATTY_BURNT := preload("res://art/patty_burnt.svg")
const TEX_BODY := preload("res://art/customer_body.svg")
const TEX_HEADS := [preload("res://art/head_a.svg"), preload("res://art/head_b.svg"),
		preload("res://art/head_c.svg"), preload("res://art/head_d.svg")]
const TEX_TRAY := preload("res://art/tray_bin.svg")
const TEX_STAR := preload("res://art/star.svg")
const TEX_STAR_EMPTY := preload("res://art/star_empty.svg")
const TEX_CROWN := preload("res://art/crown.svg")
const TEX_BELL := preload("res://art/bell.svg")
const TEX_BIN := preload("res://art/bin.svg")

const COL_RED := Color(0.84, 0.15, 0.24)
const COL_DARK_RED := Color(0.62, 0.08, 0.14)
const COL_MUSTARD := Color(1.0, 0.79, 0.08)
const COL_PICKLE := Color(0.50, 0.76, 0.26)
const COL_TEAL := Color(0.10, 0.60, 0.62)
const COL_INK := Color(0.16, 0.11, 0.09)
const COL_RAW := Color(0.90, 0.50, 0.55)
const COL_COOKED := Color(0.48, 0.27, 0.14)
const COL_BURNT := Color(0.10, 0.07, 0.05)
const SHIRTS := [Color(0.10, 0.60, 0.62), Color(1.0, 0.79, 0.08), Color(0.50, 0.76, 0.26),
		Color(0.45, 0.40, 0.85), Color(0.95, 0.50, 0.30)]


const WORRIED := 0.5            # patience share where a sweat drop shows
const ANGRY := 0.25             # and where the customer shakes and fumes
const BUBBLE_GAP := 0.08       # space between layers in an order, as a share of its width
const MIN_FONT := 22            # smaller text is hard to read on a small phone

enum State { INTRO, PLAY, SUMMARY }

var state := State.INTRO
var paused := false             # the app went to the background or Back was pressed
var input_lock := 0.0           # seconds left in which taps are ignored after a screen change
var grill_slots := int(Balance.num("grill.slots"))
var layer_drop := Balance.num("timing.layer_drop")        # seconds for a layer to drop in
var serve_time := Balance.num("timing.serve_time")        # seconds for the hand-over slide
var max_step := Balance.num("timing.max_frame_step")      # longest game step per frame
var rng := RandomNumberGenerator.new()
var save_data: Dictionary
var day                         # Day
var queue                       # CustomerQueue
var stack                       # Stack
var tray_ids: Array = []        # ingredient ids on the tray, left to right
var tex_layer := {}             # ingredient id -> Texture2D
var unlocked_layers := {}       # ingredient id -> true when today's menu uses it
var new_recipes: Array = []     # menu entries unlocked today, for the intro card
var summary := {}

# Grill.
var slots: Array = []
var flip_anim: Array = []
var spark_timer: Array = []
var steam: Array = []
var smoke: Array = []
var sparks: Array = []

# Board animation: time since each layer landed (index matches stack.layers).
var layer_age: Array = []
var shake_t := 0.0
# A burger on its way to a customer: {layers, patty_results, t, to}.
var flying := {}

# Customer visuals, by customer id: {x, y_off, leaving, leave_t, happy, line, line_t}.
var looks := {}
var leavers: Array = []         # [{c, look}] walking off screen

var floaters: Array = []
var clock := 0.0
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	rng.randomize()
	var ing := Balance.ingredients()
	for id in ing:
		tex_layer[id] = load("res://art/" + String(ing[id].art))
		if ing[id].get("tray", false):
			tray_ids.append(id)
	stack = Stack.new()
	slots.resize(grill_slots)
	for i in grill_slots:
		flip_anim.append(0.0)
		spark_timer.append(randf_range(0.3, 0.9))
		var st := Fx.make_steam()
		var sm := Fx.make_smoke()
		var sp := Fx.make_sparks()
		add_child(st)
		add_child(sm)
		add_child(sp)
		steam.append(st)
		smoke.append(sm)
		sparks.append(sp)
	save_data = Save.load_game()
	_start_day(int(save_data.day))


# ---------- day flow ----------

func _set_state(s_new: int) -> void:
	state = s_new
	input_lock = Balance.num("timing.input_lock")


func _start_day(n: int) -> void:
	_set_state(State.INTRO)
	day = Day.new(n)
	queue = CustomerQueue.new(rng, n, func(): return Order.random_for_day(n, rng))
	stack.clear()
	layer_age = [9.0]
	flying = {}
	looks.clear()
	leavers.clear()
	for i in grill_slots:
		slots[i] = null
	new_recipes = Order.newly_unlocked(n)
	unlocked_layers.clear()
	for r in Order.unlocked(n):
		for l in r.layers:
			unlocked_layers[l] = true
	unlocked_layers["bun_top"] = true


func _end_day() -> void:
	var leftovers := 0
	for i in grill_slots:
		if slots[i] != null:
			leftovers += 1
			slots[i] = null
	if not stack.is_empty():
		leftovers += 1
	stack.clear()
	layer_age = [9.0]
	summary = Shop.close_day(day, save_data, leftovers)
	_set_state(State.SUMMARY)


func _process(real_delta: float) -> void:
	input_lock = maxf(input_lock - real_delta, 0.0)
	# One long frame (a resume, a hitch) must not burn patties or lose customers.
	var delta := 0.0 if paused else minf(real_delta, max_step)
	clock += delta
	shake_t = maxf(shake_t - delta, 0.0)
	_update_grill(delta if state == State.PLAY else 0.0)
	if state == State.PLAY:
		day.tick(delta)
		if not day.is_open():
			queue.open = false
		for e in queue.tick(delta):
			_on_queue_event(e)
		if not day.is_open() and queue.is_empty() and flying.is_empty() and leavers.is_empty():
			_end_day()
	for i in layer_age.size():
		layer_age[i] += delta
	_update_flying(delta)
	_update_customers(delta)
	for f in floaters:
		f.t += delta
	floaters = floaters.filter(func(f): return f.t < f.life)
	queue_redraw()


func _on_queue_event(e: Dictionary) -> void:
	var c: Dictionary = e.customer
	if e.type == "arrived":
		looks[c.id] = {"x": _size().x + 160.0, "leaving": false, "leave_t": 0.0,
				"happy": false, "line": "", "line_t": 0.0}
	elif e.type == "left":
		day.record_lost()
		var look: Dictionary = looks.get(c.id, {"x": 0.0})
		look.leaving = true
		look.happy = false
		_say(look, "Too slow! I'm off.")
		leavers.append({"c": c, "look": look})
		looks.erase(c.id)
		_float(Vector2(look.x, _counter_top() + 90), "Customer lost", Color(1.0, 0.45, 0.4))


# ---------- pause and Back ----------

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_pause()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# Back pauses a running day; on a pause, intro or summary screen it quits.
			if state == State.PLAY and not paused:
				_pause()
			else:
				get_tree().quit()


func _pause() -> void:
	if state == State.PLAY and not paused:
		paused = true
		input_lock = Balance.num("timing.input_lock")


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos: Vector2 = make_input_local(mb).position
	get_viewport().set_input_as_handled()
	if input_lock > 0.0:
		return
	if paused:
		paused = false
		input_lock = 0.2
		return
	match state:
		State.INTRO:
			_set_state(State.PLAY)
		State.SUMMARY:
			if _button_rect().has_point(pos):
				_start_day(day.day_number + 1)
		State.PLAY:
			_tap_play(pos)


func _tap_play(pos: Vector2) -> void:
	var r := _patty_radius()
	var centers := _slot_centers()
	for i in grill_slots:
		if pos.distance_to(centers[i]) <= r * 1.35:
			_tap_slot(i)
			return
	for i in tray_ids.size():
		if _tray_rect(i).has_point(pos):
			_tap_tray(tray_ids[i])
			return
	if pos.distance_to(_bell_pos()) <= 70.0:
		_serve()
		return
	if pos.distance_to(_bin_pos()) <= 70.0:
		_bin_burger()
		return
	if _board_rect().has_point(pos):
		_undo_layer()


func _tap_slot(i: int) -> void:
	var c: Vector2 = _slot_centers()[i]
	var p = slots[i]
	if p == null:
		slots[i] = Patty.new()
		add_child(Fx.burst_sizzle(c, _patty_radius()))
		return
	if p.is_burnt():
		slots[i] = null
		day.record_waste()
		add_child(Fx.burst_smoke(c, _patty_radius()))
		_float(c + Vector2(0, -_patty_radius()), "Binned", Color(1.0, 0.45, 0.4))
		return
	if p.wants_flip():
		p.flip()
		flip_anim[i] = 0.25
		add_child(Fx.burst_sizzle(c, _patty_radius()))
		return
	if not p.ready_to_serve():
		shake_t = 0.25
		_float(c + Vector2(0, -_patty_radius()), "Not yet!" if not p.flipped else "Still raw!", Color.WHITE)
		return
	if not _add_layer("patty", p.result()):
		return
	slots[i] = null
	add_child(Fx.burst_sizzle(c, _patty_radius()))


func _tap_tray(id: String) -> void:
	if not unlocked_layers.has(id):
		_float(_tray_rect(tray_ids.find(id)).get_center() + Vector2(0, -40), "Opens on day %d" % _unlock_day(id), Color.WHITE)
		return
	_add_layer(id)


func _add_layer(id: String, patty_result := -1) -> bool:
	if not flying.is_empty() or not stack.add(id, patty_result):
		shake_t = 0.25
		return false
	layer_age.append(0.0)
	return true


func _serve() -> void:
	var front: Dictionary = queue.front()
	if not flying.is_empty():
		return
	if front.is_empty():
		_float(_bell_pos() + Vector2(0, -70), "Nobody's waiting", Color.WHITE)
		return
	var look: Dictionary = looks.get(front.id, {})
	if look.is_empty() or absf(look.x - _queue_x(0)) > Balance.num("timing.arrive_distance"):
		_float(_bell_pos() + Vector2(0, -70), "Still walking up", Color.WHITE)
		return
	if stack.is_empty():
		shake_t = 0.25
		_say(look, "Make my burger first!")
		return
	var res := Shop.serve(queue, day, stack)
	layer_age = [9.0]
	looks.erase(front.id)
	look.leaving = true
	look.leave_t = 0.0
	look.happy = res.mood == "perfect" or res.mood == "happy"
	flying = {"layers": res.layers, "patty_results": res.patty_results,
			"t": 0.0, "to": Vector2(look.x, _counter_top() - 10)}
	leavers.append({"c": front, "look": look})
	# Feedback.
	if look.happy:
		add_child(Fx.burst_sparkle(_customer_head(look.x), res.perfect))
	floaters.clear()
	# Money rises from the board, so it never covers the next order.
	var at := Vector2(_board_center().x, _counter_top() + 110)
	_float(at, "+Rs %d" % res.price, COL_MUSTARD)
	if res.reason != "":
		_float(at + Vector2(0, 44), res.reason, Color(1.0, 0.6, 0.5), 0.15, 28)
	if res.tip > 0:
		_float(at + Vector2(0, 44), "Tip +%d" % res.tip, COL_PICKLE, 0.15)
	if res.bonus > 0:
		_float(at + Vector2(0, 88), "Combo x%d  +%d" % [day.combo, res.bonus], Color(1.0, 0.55, 0.2), 0.3)
	match res.mood:
		"perfect":
			_say(look, "Perfect! Wah!" if not front.vip else "Shaandaar! Worth it.")
		"happy":
			_say(look, "Tasty, thanks!")
		"burnt":
			_say(look, "Jal gaya! It's burnt.")
		"raw":
			_say(look, "Kaccha hai! Too raw.")
		"close":
			_say(look, "Close, but not my order.")
		_:
			_say(look, "Not what I asked for!")


## Tapping the burger takes the last topping off again.
func _undo_layer() -> void:
	if not flying.is_empty() or stack.is_empty():
		return
	var id: String = stack.undo()
	if id == "":
		shake_t = 0.25
		_float(_board_center() + Vector2(0, -90), "Use the bin for patties", Color.WHITE, 0.0, 28)
		return
	layer_age.pop_back()
	_float(_board_center() + Vector2(0, -90), "%s off" % Balance.ingredients()[id].name, Color.WHITE, 0.0, 28)


func _bin_burger() -> void:
	if not flying.is_empty():
		return
	if stack.is_empty():
		_float(_bin_pos() + Vector2(0, -70), "Nothing to bin", Color.WHITE, 0.0, 28)
		return
	_float(_bin_pos() + Vector2(0, -70), "Burger binned", Color(1.0, 0.45, 0.4), 0.0, 28)
	stack.clear()
	layer_age = [9.0]
	day.record_waste()
	add_child(Fx.burst_smoke(_bin_pos(), 50.0))


# ---------- updates ----------

func _update_grill(delta: float) -> void:
	var r := _patty_radius()
	var centers := _slot_centers()
	for i in grill_slots:
		var p = slots[i]
		var c: Vector2 = centers[i]
		steam[i].position = c
		smoke[i].position = c
		sparks[i].position = c
		steam[i].emission_sphere_radius = r * 0.6
		smoke[i].emission_sphere_radius = r * 0.5
		flip_anim[i] = maxf(flip_anim[i] - delta, 0.0)
		if p == null:
			steam[i].emitting = false
			smoke[i].emitting = false
			continue
		p.tick(delta)
		steam[i].emitting = not p.is_burnt()
		var scorching: bool = p.bottom >= Patty.PERFECT_LIMIT + 0.2 or p.is_burnt()
		smoke[i].emitting = scorching
		smoke[i].color = Color(0.15, 0.12, 0.1, 0.75) if p.is_burnt() else Color(0.45, 0.45, 0.45, 0.55)
		spark_timer[i] -= delta
		if spark_timer[i] <= 0.0 and not p.is_burnt() and delta > 0.0:
			sparks[i].restart()
			spark_timer[i] = randf_range(0.35, 1.1)


func _update_flying(delta: float) -> void:
	if flying.is_empty():
		return
	flying.t += delta
	if flying.t >= serve_time:
		flying = {}


func _update_customers(delta: float) -> void:
	for i in queue.customers.size():
		var c: Dictionary = queue.customers[i]
		if not looks.has(c.id):
			continue
		var look: Dictionary = looks[c.id]
		look.x = lerpf(look.x, _queue_x(i), minf(delta * 4.0, 1.0))
		look.line_t = maxf(look.line_t - delta, 0.0)
	for l in leavers:
		var look: Dictionary = l.look
		look.leave_t += delta
		look.line_t = maxf(look.line_t - delta, 0.0)
		if look.leave_t > 0.6:
			look.x -= delta * _size().x * 1.3
	leavers = leavers.filter(func(l): return l.look.x > -200.0)


func _say(look: Dictionary, line: String) -> void:
	if look.is_empty():
		return
	# One line at a time, so speech never piles up.
	for l in leavers:
		l.look.line_t = 0.0
	for id in looks:
		looks[id].line_t = 0.0
	look.line = line
	look.line_t = 1.6


## A short note that rises and fades, centred on `pos` and kept on screen.
func _float(pos: Vector2, text: String, col: Color, delay := 0.0, size := 36) -> void:
	var half := _text_w(text, size) * 0.5 + 8.0
	pos.x = clampf(pos.x, half, maxf(_size().x - half, half))
	floaters.append({"t": -delay, "pos": pos, "text": text, "col": col, "size": size,
			"life": 1.3 if size >= 36 else 2.2})   # longer notes need more reading time


## The day an ingredient first appears on the menu.
func _unlock_day(id: String) -> int:
	var first := 999
	for r in Balance.menu():
		if r.layers.has(id):
			first = mini(first, int(r.unlock_day))
	return first


# ---------- layout ----------

func _size() -> Vector2:
	return get_viewport_rect().size


func _awning_h() -> float:
	# Capped, so on a wide tablet it does not push the orders down.
	return minf(_size().x * TEX_AWNING.get_height() / TEX_AWNING.get_width(), _size().y * 0.12)


func _counter_top() -> float:
	return _size().y * 0.40


func _tray_top() -> float:
	return _size().y * 0.60


func _grill_rect() -> Rect2:
	var s := _size()
	var top := s.y * 0.70
	return Rect2(Vector2(18, top), Vector2(s.x - 36, s.y - top - 22))


func _patty_radius() -> float:
	var g := _grill_rect()
	return minf(g.size.x / (grill_slots * 2.5), g.size.y * 0.30)


func _slot_centers() -> Array:
	var g := _grill_rect()
	var out := []
	for i in grill_slots:
		var x := g.position.x + g.size.x * (i + 0.5) / grill_slots
		out.append(Vector2(x, g.position.y + g.size.y * 0.52))
	return out


func _tray_rect(i: int) -> Rect2:
	var s := _size()
	var cell := s.x / tray_ids.size()
	var h := s.y * 0.10 - 8
	return Rect2(Vector2(cell * i + 4, _tray_top() + 4), Vector2(cell - 8, h))


func _board_center() -> Vector2:
	var s := _size()
	return Vector2(s.x * 0.5, _counter_top() + (_tray_top() - _counter_top()) * 0.66)


func _bell_pos() -> Vector2:
	return Vector2(_size().x * 0.89, _board_center().y - 6)


func _bin_pos() -> Vector2:
	return Vector2(_size().x * 0.11, _board_center().y - 6)


func _queue_x(i: int) -> float:
	return _size().x * float(QUEUE_X[mini(i, QUEUE_X.size() - 1)])


## Taps here take the last topping off.
func _board_rect() -> Rect2:
	var w := _size().x * 0.44
	var top := _counter_top() + 70.0
	return Rect2(_size().x * 0.5 - w * 0.5, top, w, _tray_top() - 34.0 - top)


func _bubble_top() -> float:
	return maxf(_awning_h() * 0.84, 126.0)


func _bubble_rect(x: float, is_front: bool) -> Rect2:
	var w := 208.0 if is_front else 196.0
	var top := _bubble_top()
	return Rect2(clampf(x - w * 0.5, 4, _size().x - w - 4), top, w, _head_top() - 10.0 - top)


## Where the burger may be drawn inside a bubble: under the name, above the price.
func _bubble_burger_rect(r: Rect2) -> Rect2:
	return Rect2(r.position.x + 14, r.position.y + 34, r.size.x - 28, r.size.y - 34 - 36)


## A customer's speech sits on their chest: under the face and clear of every order.
func _line_rect(x: float, line: String) -> Rect2:
	var w := _text_w(line, 24) + 36.0
	return Rect2(clampf(x - w * 0.5, 8, maxf(_size().x - w - 8, 8)), _counter_top() - 62, w, 46)


func _cust_h() -> float:
	return _size().y * 0.15


func _head_h() -> float:
	return _cust_h() * 0.62 * TEX_HEADS[0].get_height() / TEX_HEADS[0].get_width()


## Top of a customer's head. The neck ends just inside the collar, which is
## 38% down the shirt art.
func _head_top() -> float:
	var body_h := _cust_h() * 0.95 * TEX_BODY.get_height() / TEX_BODY.get_width()
	return _counter_top() + 6.0 - body_h * 0.615 + 14.0 - _head_h() * 0.955


func _customer_head(x: float) -> Vector2:
	return Vector2(x, _head_top() + _head_h() * 0.5)


func _summary_card() -> Rect2:
	var s := _size()
	return Rect2(s.x * 0.5 - 300, s.y * 0.5 - 400, 600, 800)


func _button_rect() -> Rect2:
	var c := _summary_card()
	return Rect2(c.get_center().x - 170, c.end.y - 140, 340, 112)


# ---------- drawing ----------

func _draw() -> void:
	var s := _size()
	_draw_street(s)
	for l in leavers:
		_draw_customer(l.c, l.look, false)
	for i in range(queue.customers.size() - 1, -1, -1):
		var c: Dictionary = queue.customers[i]
		if looks.has(c.id):
			_draw_customer(c, looks[c.id], i == 0)
	for l in leavers:
		_draw_line(l.look)
	for c in queue.customers:
		if looks.has(c.id):
			_draw_line(looks[c.id])
	_draw_counter(s)
	_draw_board()
	_draw_tray(s)
	_draw_cart(s)
	_draw_grill()
	_draw_awning_and_hud(s)
	_draw_floaters()
	match state:
		State.INTRO:
			_draw_intro(s)
		State.SUMMARY:
			_draw_summary(s)
	if paused:
		var r := _draw_card(s, 300)
		_text(Vector2(r.position.x, r.position.y + 110), "Paused", 64, COL_RED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 8, Color.WHITE)
		_text(Vector2(r.position.x, r.position.y + 200), "Tap to carry on cooking", 30, COL_INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)


func _tex_w(tex: Texture2D, rect_w: float, top_left: Vector2, col := Color.WHITE) -> void:
	# Draws a texture at a given width, keeping its aspect ratio.
	var h := rect_w * tex.get_height() / tex.get_width()
	draw_texture_rect(tex, Rect2(top_left, Vector2(rect_w, h)), false, col)


func _tex_c(tex: Texture2D, center: Vector2, w: float, col := Color.WHITE) -> void:
	var h := w * tex.get_height() / tex.get_width()
	draw_texture_rect(tex, Rect2(center - Vector2(w, h) * 0.5, Vector2(w, h)), false, col)


func _text_w(text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _text(pos: Vector2, text: String, size: int, col: Color, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT, outline := 0, outline_col := COL_INK) -> void:
	if outline > 0:
		draw_string_outline(font, pos, text, align, width, size, outline, outline_col)
	draw_string(font, pos, text, align, width, size, col)


var _panel_cache := {}


func _panel(rect: Rect2, bg: Color, border: Color, radius := 18, border_w := 4) -> void:
	# One StyleBoxFlat per look, reused every frame instead of a new one per call.
	var key := [bg, border, radius, border_w]
	var sb: StyleBoxFlat = _panel_cache.get(key)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(border_w)
		sb.set_corner_radius_all(radius)
		_panel_cache[key] = sb
	draw_style_box(sb, rect)


func _draw_street(s: Vector2) -> void:
	var h := s.x * TEX_STREET.get_height() / TEX_STREET.get_width()
	var top := _counter_top() + 20 - h
	draw_rect(Rect2(0, 0, s.x, maxf(top, 0) + 2), Color(0.50, 0.82, 0.90))
	_tex_w(TEX_STREET, s.x, Vector2(0, top))


## Height of a drawn burger per pixel of width; the bubble uses it to fit any recipe.
func _layers_height(layers: Array, gap: float) -> float:
	var ing := Balance.ingredients()
	var y := 0.0
	var top := 0.0
	for id in layers:
		var tex: Texture2D = tex_layer.get(id)
		if tex == null:
			continue
		top = maxf(top, y + (tex.get_height() - float(ing[id].sink)) / 512.0)
		y += float(ing[id].step) / 512.0 + gap
	return top


## Draws layers bottom-up with `base` at the bottom centre. `ages` (optional)
## gives seconds since each layer landed, for the drop-in animation; `gap` is
## extra space between layers as a share of `w`.
func _draw_layers(base: Vector2, w: float, layers: Array, ages: Array = [],
		patty_results: Array = [], gap := 0.0) -> void:
	var ing := Balance.ingredients()
	var k := w / 512.0
	var y := base.y
	var patty_i := 0
	for li in layers.size():
		var id: String = layers[li]
		var tex: Texture2D = tex_layer.get(id)
		if tex == null:
			continue
		var h := w * tex.get_height() / tex.get_width()
		var bottom: float = y + float(ing[id].sink) * k
		var off := 0.0
		if li < ages.size():
			off = (1.0 - _ease_out(ages[li] / layer_drop)) * -120.0
		var tint := Color.WHITE
		if id == "patty":
			if patty_i < patty_results.size():
				match int(patty_results[patty_i]):
					Patty.Result.RAW:
						tint = Color(1.0, 0.72, 0.72)
					Patty.Result.BURNT:
						tint = Color(0.35, 0.3, 0.3)
			patty_i += 1
		draw_texture_rect(tex, Rect2(base.x - w * 0.5, bottom - h + off, w, h), false, tint)
		y -= float(ing[id].step) * k + gap * w


func _draw_customer(c: Dictionary, look: Dictionary, is_front: bool) -> void:
	var h := _cust_h()
	var base := Vector2(look.x, _counter_top() + 6)
	var frac: float = c.patience / maxf(c.max_patience, 0.01)
	var bob := sin(clock * 3.0 + float(c.id)) * 3.0
	var shake := 0.0
	if not look.leaving and frac < ANGRY:
		shake = sin(clock * 30.0) * 3.0
	var body_w := h * 0.95
	var head_w := h * 0.62
	var body_h := body_w * TEX_BODY.get_height() / TEX_BODY.get_width()
	var body_top := base.y - body_h
	_tex_w(TEX_BODY, body_w, Vector2(base.x - body_w * 0.5, body_top + bob), SHIRTS[int(c.shirt) % SHIRTS.size()])
	var head: Texture2D = TEX_HEADS[int(c.head) % TEX_HEADS.size()]
	var head_h := head_w * head.get_height() / head.get_width()
	var hop := 0.0
	if look.leaving and look.happy and look.leave_t < 0.6:
		hop = -absf(sin(look.leave_t * 10.0)) * 14.0
	var head_top := _head_top() + bob + hop
	_tex_w(head, head_w, Vector2(base.x - head_w * 0.5 + shake, head_top))
	if look.leaving:
		if c.vip:
			_tex_c(TEX_CROWN, Vector2(base.x, head_top + 4), head_w * 0.55)
		return
	_draw_impatience(Vector2(base.x + shake, head_top + head_h * 0.5), head_w * 0.5, frac)
	_draw_order_bubble(c, base.x, frac, is_front)


## Shows how long a customer will still wait: a sweat drop, then steam puffs.
func _draw_impatience(head: Vector2, half_w: float, frac: float) -> void:
	if frac >= WORRIED:
		return
	if frac >= ANGRY:
		var p := head + Vector2(half_w * 1.0, -18.0 + fmod(clock * 14.0, 16.0))
		var blue := Color(0.25, 0.62, 0.95)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -20), p + Vector2(9, 0), p + Vector2(-9, 0)]), blue)
		draw_circle(p + Vector2(0, 3), 10.0, blue)
		draw_circle(p + Vector2(-3, 3), 3.0, Color(1, 1, 1, 0.8))
		return
	for side in [-1.0, 1.0]:
		for i in 2:
			var t := fmod(clock * 1.6 + i * 0.5, 1.0)
			var p := head + Vector2(side * (half_w + 4.0 + t * 20.0), -10.0 - t * 14.0)
			draw_circle(p, 7.0 + t * 6.0, Color(COL_RED, (1.0 - t) * 0.9))
			draw_circle(p, 4.0 + t * 6.0, Color(1, 1, 1, 1.0 - t))

func _draw_line(look: Dictionary) -> void:
	if look.line_t > 0.0 and look.line != "":
		var a := clampf(look.line_t / 0.4, 0.0, 1.0)
		var r := _line_rect(look.x, look.line)
		_panel(r, Color(1, 1, 1, 0.95 * a), Color(COL_INK, a), 22, 3)
		_text(r.position + Vector2(0, 32), look.line, 24, Color(COL_INK, a), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_order_bubble(c: Dictionary, x: float, frac: float, is_front: bool) -> void:
	var r := _bubble_rect(x, is_front)
	var border := COL_MUSTARD if is_front else COL_INK
	if frac < ANGRY and fmod(clock, 0.5) < 0.25:
		border = COL_RED
	_panel(r, Color.WHITE, border, 18, 5 if is_front else 3)
	var order = c.order
	_text(r.position + Vector2(0, 28), order.name, MIN_FONT, COL_INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	# Exploded view, so every topping can be read at a glance, scaled to fit.
	var area := _bubble_burger_rect(r)
	_draw_layers(Vector2(area.get_center().x, area.end.y), _burger_fit(order.layers, area), order.layers, [], [], BUBBLE_GAP)
	# What they will pay, then how long they will wait.
	var pay := int(order.base_price)
	if c.vip:
		pay = roundi(pay * Balance.num("queue.vip_pay_multiplier"))
	var price := "Rs %d" % pay
	_text(Vector2(r.position.x + 14, r.end.y - 11), price, MIN_FONT, COL_TEAL)
	var bar_x := r.position.x + 14 + _text_w(price, MIN_FONT) + 10
	var bar := Rect2(bar_x, r.end.y - 24, r.end.x - 14 - bar_x, 12)
	draw_rect(bar, Color(0, 0, 0, 0.15))
	var col := COL_PICKLE.lerp(COL_MUSTARD, clampf((0.75 - frac) / 0.4, 0.0, 1.0))
	if frac < ANGRY:
		col = COL_RED
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(frac, 0.0, 1.0), bar.size.y)), col)
	if c.vip:
		_tex_c(TEX_CROWN, Vector2(r.end.x - 26, r.position.y + 50), 52.0)


## Width at which a burger fills `area` without spilling out.
func _burger_fit(layers: Array, area: Rect2) -> float:
	return minf(area.size.x * 0.85, area.size.y / _layers_height(layers, BUBBLE_GAP))


func _draw_counter(s: Vector2) -> void:
	var top := _counter_top()
	draw_texture_rect(TEX_COUNTER, Rect2(0, top, s.x, _tray_top() - top + 10), false)
	var bc := _board_center()
	var bw := s.x * 0.58
	var bh := bw * TEX_BOARD.get_height() / TEX_BOARD.get_width()
	draw_texture_rect(TEX_BOARD, Rect2(bc - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh)), false)
	var ring := 1.0 + 0.06 * sin(clock * 6.0)
	var can_serve: bool = state == State.PLAY and stack.is_closed() and stack.patties() > 0 and not queue.is_empty()
	if can_serve:
		draw_circle(_bell_pos(), 58.0 * ring, Color(COL_MUSTARD, 0.35))
	_tex_c(TEX_BELL, _bell_pos(), 100.0)
	_tex_c(TEX_BIN, _bin_pos(), 92.0)


func _draw_board() -> void:
	var bc := _board_center()
	var w := _size().x * 0.34
	var shake := Vector2(sin(shake_t * 60.0) * 8.0 * (shake_t / 0.25), 0)
	_draw_layers(bc + Vector2(0, 14) + shake, w, stack.layers, layer_age, stack.patty_results)
	if not flying.is_empty():
		var e := _ease_out(flying.t / serve_time)
		var pos: Vector2 = (bc + Vector2(0, 14)).lerp(flying.to, e)
		_draw_layers(pos, w * lerpf(1.0, 0.5, e), flying.layers, [], flying.patty_results)
	if state == State.PLAY and flying.is_empty():
		_text(Vector2(0, _tray_top() - 10), _hint(), MIN_FONT, COL_INK, _size().x, HORIZONTAL_ALIGNMENT_CENTER)


## The one next step that helps most, from what is really on the board and grill.
func _hint() -> String:
	if stack.is_closed():
		if stack.patties() == 0:
			return "No patty inside! Tap the burger to open it"
		return "Ring the bell to serve!" if not queue.is_empty() else "Ready for the next customer"
	if stack.patties() > 0:
		return "Match the order. Tap the burger to undo"
	for p in slots:
		if p != null and p.ready_to_serve():
			return "Tap the cooked patty to add it"
	for p in slots:
		if p != null and p.wants_flip():
			return "Tap the patty to flip it"
	for p in slots:
		if p != null and not p.is_burnt():
			return "Wait for the green zone"
	return "Tap the grill to cook a patty"


func _draw_tray(s: Vector2) -> void:
	draw_rect(Rect2(0, _tray_top(), s.x, s.y * 0.10 + 4), Color(0.80, 0.83, 0.86))
	draw_rect(Rect2(0, _tray_top(), s.x, 6), Color(0.93, 0.95, 0.97))
	for i in tray_ids.size():
		var id: String = tray_ids[i]
		var r := _tray_rect(i)
		var locked := not unlocked_layers.has(id)
		var col := Color(1, 1, 1, 0.35) if locked else Color.WHITE
		draw_texture_rect(TEX_TRAY, r, false, col)
		var tex: Texture2D = tex_layer[id]
		for j in 3:
			_tex_c(tex, r.get_center() + Vector2((j - 1) * 6.0, 6.0 - j * 9.0), r.size.x * 0.86, col)
		if locked:
			_text(Vector2(r.position.x, r.end.y - 10), "Day %d" % _unlock_day(id), MIN_FONT, COL_INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_cart(s: Vector2) -> void:
	var top := _grill_rect().position.y - 8
	draw_rect(Rect2(0, top, s.x, s.y - top), COL_DARK_RED)
	draw_rect(Rect2(0, top, s.x, 8), Color(0.85, 0.88, 0.9))
	for i in range(0, int(s.x), 60):
		draw_rect(Rect2(i, s.y - 16, 30, 16), COL_RED)


func _draw_grill() -> void:
	var g := _grill_rect()
	draw_texture_rect(TEX_GRILL, g, false)
	var glow := 0.10 + 0.05 * sin(clock * 2.0)
	draw_rect(g.grow(-30), Color(1.0, 0.45, 0.1, glow))
	var r := _patty_radius()
	var centers := _slot_centers()
	for i in grill_slots:
		var c: Vector2 = centers[i]
		var p = slots[i]
		if p == null:
			draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.35), 4)
			_text(Vector2(c.x - r, c.y + 10), "+ patty", 30, Color(1, 1, 1, 0.7), r * 2, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		_draw_patty(i, p, c, r)


func _draw_patty(i: int, p, c: Vector2, r: float) -> void:
	var jitter := Vector2(sin(clock * 37.0 + c.x), cos(clock * 41.0 + c.x)) * 1.2
	var squash := 1.0
	if flip_anim[i] > 0.0:
		squash = absf(cos((1.0 - flip_anim[i] / 0.25) * PI))
	var pc := c + jitter
	draw_set_transform(pc, 0.0, Vector2(1.0, maxf(squash, 0.08)))
	draw_circle(Vector2(6, 10), r * 1.02, Color(0, 0, 0, 0.35))
	draw_circle(Vector2.ZERO, r, _doneness_color(p.bottom))
	var inner := r * 0.88
	var rect := Rect2(Vector2(-inner, -inner), Vector2(inner * 2, inner * 2))
	var t: float = p.top
	if t < Patty.COOKED:
		draw_texture_rect(TEX_PATTY_RAW, rect, false)
		draw_texture_rect(TEX_PATTY_COOKED, rect, false, Color(1, 1, 1, t / Patty.COOKED * 0.9))
	else:
		draw_texture_rect(TEX_PATTY_COOKED, rect, false)
		draw_texture_rect(TEX_PATTY_BURNT, rect, false, Color(1, 1, 1, clampf(t - Patty.COOKED, 0.0, 1.0)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Doneness meter for the side on the grill: the green zone is perfect.
	var bar := Rect2(c.x - r, c.y - r - 34, r * 2, 18)
	_panel(bar.grow(3), Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.6), 10, 2)
	var px := bar.size.x / Patty.BURNT
	var green := Patty.COOKED * px
	var red := Patty.PERFECT_LIMIT * px
	draw_rect(Rect2(bar.position, Vector2(green, bar.size.y)), COL_MUSTARD)
	draw_rect(Rect2(bar.position + Vector2(green, 0), Vector2(red - green, bar.size.y)), COL_PICKLE)
	draw_rect(Rect2(bar.position + Vector2(red, 0), Vector2(bar.size.x - red, bar.size.y)), COL_RED)
	# The part still to come is dimmed, and a white marker shows where it is now.
	var fill := bar.size.x * clampf(p.bottom / Patty.BURNT, 0.0, 1.0)
	draw_rect(Rect2(bar.position + Vector2(fill, 0), Vector2(bar.size.x - fill, bar.size.y)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(bar.position + Vector2(fill - 3, -5), Vector2(6, bar.size.y + 10)), Color.WHITE)
	var late: bool = p.bottom >= Patty.PERFECT_LIMIT
	var label := ""
	var col := Color.WHITE
	if p.is_burnt():
		label = "BURNT! Tap to bin"
		col = Color(1.0, 0.4, 0.35)
	elif p.wants_flip():
		label = "FLIP NOW!" if late else "FLIP!"
		col = Color(1.0, 0.5, 0.3) if late else COL_MUSTARD
	elif p.ready_to_serve():
		label = "HURRY!" if late else "READY!"
		col = Color(1.0, 0.5, 0.3) if late else COL_PICKLE
	if label != "":
		var pulse := 0.8 + 0.2 * sin(clock * (18.0 if late else 10.0))
		_text(Vector2(c.x - r * 1.4, c.y + r + 34), label, 32, Color(col, pulse), r * 2.8,
				HORIZONTAL_ALIGNMENT_CENTER, 8, Color(0, 0, 0, 0.8 * pulse))


func _draw_awning_and_hud(s: Vector2) -> void:
	draw_texture_rect(TEX_AWNING, Rect2(0, 0, s.x, _awning_h()), false)
	var board_sign := Rect2(s.x * 0.5 - 150, 24, 300, 64)
	_panel(board_sign, COL_RED, COL_MUSTARD, 20, 6)
	_text(Vector2(board_sign.position.x, board_sign.position.y + 46), "BURGER ZONE", 36, Color.WHITE, board_sign.size.x,
			HORIZONTAL_ALIGNMENT_CENTER, 8, COL_DARK_RED)
	# Day on the left of the sign, clock on the right.
	var dr := Rect2(10, 30, 180, 52)
	_panel(dr, Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.6), 24, 2)
	_text(dr.position + Vector2(0, 36), "Day %d" % day.day_number, 26, Color.WHITE, dr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var tr := Rect2(s.x - 190, 30, 180, 52)
	var tl: float = maxf(day.time_left, 0.0)
	var low: bool = state == State.PLAY and tl < 20.0
	_panel(tr, Color(COL_RED, 0.85) if low else Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.6), 24, 2)
	var tl_text := "Closing" if state == State.PLAY and tl <= 0.0 else "%d:%02d" % [int(tl) / 60, int(tl) % 60]
	_text(tr.position + Vector2(0, 36), tl_text, 26, Color.WHITE, tr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	# Goal progress under the awning.
	var gb := Rect2(s.x * 0.5 - 150, 92, 300, 28)
	_panel(gb.grow(2), Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.5), 12, 2)
	var g: float = clampf(float(day.earnings) / maxf(day.goal(), 1.0), 0.0, 1.0)
	draw_rect(Rect2(gb.position, Vector2(gb.size.x * g, gb.size.y)), Color(COL_PICKLE, 0.9))
	_text(gb.position + Vector2(0, 22), "Rs %d / %d" % [day.earnings, day.goal()], MIN_FONT, Color.WHITE, gb.size.x,
			HORIZONTAL_ALIGNMENT_CENTER, 4, COL_INK)
	# Rupees and combo sit on the counter corners.
	var y := _counter_top() + 14
	var money := "Rs %d" % (int(save_data.rupees) + (0 if state == State.SUMMARY else day.earnings))
	var badge_w := _text_w(money, 26) + 72.0
	var badge := Rect2(s.x - 12 - badge_w, y, badge_w, 48)
	_panel(badge, Color(0, 0, 0, 0.6), COL_MUSTARD, 24, 3)
	draw_circle(badge.position + Vector2(26, 24), 15, COL_MUSTARD)
	draw_circle(badge.position + Vector2(26, 24), 9, Color(1.0, 0.88, 0.4))
	_text(badge.position + Vector2(48, 34), money, 26, Color.WHITE)
	if day.combo >= 2:
		var combo := "Combo x%d" % day.combo
		var cb := Rect2(12, y, _text_w(combo, 26) + 36.0, 48)
		_panel(cb, Color(1.0, 0.55, 0.2, 0.9), Color.WHITE, 24, 3)
		_text(cb.position + Vector2(0, 34), combo, 26, Color.WHITE, cb.size.x,
				HORIZONTAL_ALIGNMENT_CENTER, 4, COL_DARK_RED)


func _draw_floaters() -> void:
	for f in floaters:
		if f.t < 0.0:
			continue
		var a := 1.0 - clampf(f.t / f.life, 0.0, 1.0)
		var p: Vector2 = f.pos + Vector2(0, -f.t / f.life * 104.0)
		p.x -= _text_w(f.text, f.size) * 0.5
		_text(p, f.text, f.size, Color(f.col, a), -1, HORIZONTAL_ALIGNMENT_LEFT, 8, Color(0, 0, 0, 0.8 * a))


func _draw_card(s: Vector2, h: float) -> Rect2:
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
	var r := Rect2(s.x * 0.5 - 300, s.y * 0.5 - h * 0.5, 600, h)
	_panel(r, Color(1.0, 0.97, 0.9), COL_MUSTARD, 30, 8)
	return r


func _draw_intro(s: Vector2) -> void:
	var r := _draw_card(s, 560 if not new_recipes.is_empty() else 380)
	var x := r.position.x
	_text(Vector2(x, r.position.y + 80), "Day %d" % day.day_number, 64, COL_RED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 8, Color.WHITE)
	_text(Vector2(x, r.position.y + 140), "Goal: Rs %d" % day.goal(), 36, COL_INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var y := r.position.y + 190
	if not new_recipes.is_empty():
		_text(Vector2(x, y), "New on the menu!", 30, COL_TEAL, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var n := mini(new_recipes.size(), 3)
		for i in n:
			var cx := r.position.x + r.size.x * (i + 0.5) / n
			_draw_layers(Vector2(cx, y + 190), 150.0, new_recipes[i].layers)
			_text(Vector2(cx - 150, y + 230), String(new_recipes[i].name), 26, COL_INK, 300, HORIZONTAL_ALIGNMENT_CENTER)
		y += 250
	var pulse := 0.6 + 0.4 * sin(clock * 4.0)
	_text(Vector2(x, r.end.y - 40), "Tap to open the cart", 30, Color(COL_INK, pulse), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_summary(s: Vector2) -> void:
	var r := _draw_card(s, _summary_card().size.y)
	var x := r.position.x
	_text(Vector2(x, r.position.y + 72), "Day %d done!" % int(summary.day_number), 54, COL_RED, r.size.x,
			HORIZONTAL_ALIGNMENT_CENTER, 8, Color.WHITE)
	var stars := int(summary.stars)
	for i in 3:
		var tex := TEX_STAR if i < stars else TEX_STAR_EMPTY
		var pop := 1.0 + 0.08 * sin(clock * 5.0 + i) if i < stars else 1.0
		_tex_c(tex, Vector2(r.get_center().x + (i - 1) * 130, r.position.y + 170 - (16 if i == 1 else 0)), 110 * pop)
	var lines := [
		["Earned", "Rs %d" % int(summary.earnings)],
		["Goal", "Rs %d" % int(summary.goal)],
		["Tips", "Rs %d" % int(summary.tips)],
		["Served", "%d  (%d perfect)" % [int(summary.served), int(summary.perfect)]],
		["Best combo", "x%d" % int(summary.best_combo)],
		["Customers lost", str(int(summary.lost))],
		["Wasted", str(int(summary.wasted))],
	]
	var y := r.position.y + 270
	for l in lines:
		_text(Vector2(x + 60, y), l[0], 30, Color(COL_INK, 0.75))
		_text(Vector2(x, y), l[1], 30, COL_INK, r.size.x - 60, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 44
	_text(Vector2(x, y + 14), "Total: Rs %d" % int(save_data.rupees), 34, COL_TEAL, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if not summary.get("saved", true):
		_text(Vector2(x, y + 48), "Could not save! Is the phone's storage full?", 22, COL_RED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var b := _button_rect()
	_panel(b, COL_PICKLE, Color(0.25, 0.45, 0.1), 40, 6)
	_text(b.position + Vector2(0, 62), "Next day", 40, Color.WHITE, b.size.x, HORIZONTAL_ALIGNMENT_CENTER, 6, Color(0.25, 0.45, 0.1))


func _doneness_color(d: float) -> Color:
	if d < Patty.COOKED:
		return COL_RAW.lerp(COL_COOKED, d / Patty.COOKED)
	return COL_COOKED.lerp(COL_BURNT, clampf(d - Patty.COOKED, 0.0, 1.0))
