extends RefCounted
## Tests the customer queue, the working day and the save file.

const Balance := preload("res://scripts/balance.gd")
const CustomerQueue := preload("res://scripts/customer_queue.gd")
const Day := preload("res://scripts/day.gd")
const Save := preload("res://scripts/save.gd")

const TEST_SAVE := "user://test_save.json"
const BROKEN_SAVE := "user://test_save_broken.json"


## Stands in for an Order: the queue only reads layers.
class FakeOrder:
	extends RefCounted
	var layers: Array = ["bun_bottom", "patty", "bun_top"]


func _maker() -> Callable:
	return func(): return FakeOrder.new()


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


## Ticks the queue for `seconds` in small steps and returns all events.
func _run(q, seconds: float, step := 0.1) -> Array:
	var events: Array = []
	var n := int(round(seconds / step))
	for i in n:
		events.append_array(q.tick(step))
	return events


func _count(events: Array, type: String) -> int:
	var n := 0
	for e in events:
		if e.type == type:
			n += 1
	return n


func run(t) -> bool:
	_queue_tests(t)
	_day_tests(t)
	_save_tests(t)
	return true


func _queue_tests(t) -> void:
	var first := Balance.num("queue.first_customer_delay")
	var max_waiting := int(Balance.num("queue.max_waiting"))
	var vip_day := int(Balance.num("queue.vip_from_day"))

	# First arrival timing.
	var q = CustomerQueue.new(_rng(1), 1, _maker())
	var ev := _run(q, first - 0.2)
	t.check(_count(ev, "arrived") == 0 and q.is_empty(), "no customer before first_customer_delay")
	ev = _run(q, 0.3)
	t.check(_count(ev, "arrived") == 1 and q.customers.size() == 1, "first customer arrives at first_customer_delay")
	var c: Dictionary = q.front()
	t.check(c.id == 1, "first customer id is 1")
	t.check(c.order is FakeOrder, "order comes from the order maker")
	var base := Balance.num("queue.patience_per_layer") * 3
	t.check(c.max_patience >= Balance.num("queue.patience_min") + base - 0.001
			and c.max_patience <= Balance.num("queue.patience_max") + base + 0.001,
			"patience is in range plus per-layer time")
	t.check(c.head >= 0 and c.head <= 3 and c.shirt >= 0 and c.shirt <= 4, "head and shirt in range")
	t.check(not c.vip, "no VIP on day 1")

	# Second arrival comes within the spawn interval.
	ev = _run(q, Balance.num("queue.spawn_interval_max") + 0.2)
	t.check(_count(ev, "arrived") == 1, "next arrival within spawn_interval_max")
	t.check(q.customers[1].id == 2, "ids increase")

	# The max_waiting cap (patience is long enough not to matter here).
	var big = CustomerQueue.new(_rng(2), 1, _maker())
	var arrived := 0
	var peak := 0
	for i in 200:
		arrived += _count(big.tick(0.1), "arrived")
		peak = maxi(peak, big.customers.size())
	t.check(peak == max_waiting, "the queue never holds more than max_waiting")
	t.check(arrived == max_waiting, "no arrivals while the queue is full")

	# Closed: no arrivals.
	var closed = CustomerQueue.new(_rng(3), 1, _maker())
	closed.open = false
	ev = _run(closed, 60.0)
	t.check(_count(ev, "arrived") == 0 and closed.is_empty(), "no arrivals when closed")

	# Patience drains and the customer leaves.
	var p = CustomerQueue.new(_rng(4), 1, _maker())
	_run(p, first + 0.1)
	p.open = false
	var before: float = p.front().patience
	p.tick(1.0)
	t.check(is_equal_approx(p.front().patience, before - 1.0), "patience drains with time")
	ev = _run(p, before + 1.0)
	t.check(_count(ev, "left") == 1 and p.is_empty(), "a customer out of patience leaves with a left event")

	# VIPs only from vip_from_day.
	var vips_early := 0
	var vips_late := 0
	var spawns := 400
	var early = CustomerQueue.new(_rng(5), vip_day - 1, _maker())
	var late = CustomerQueue.new(_rng(5), vip_day, _maker())
	for i in spawns:
		vips_early += 1 if early._spawn().vip else 0
		vips_late += 1 if late._spawn().vip else 0
	t.check(vips_early == 0, "no VIPs before vip_from_day")
	var expect := Balance.num("queue.vip_chance") * spawns
	t.check(vips_late > expect * 0.5 and vips_late < expect * 1.5, "VIPs appear at about vip_chance from vip_from_day")

	# Serving, VIP pay and tips. Customers are built by hand for exact numbers.
	var s = CustomerQueue.new(_rng(6), vip_day, _maker())
	var score := {"mistakes": 0, "price": 100, "perfect": true, "doneness": 1.0}
	s.customers = [
		{"id": 1, "order": FakeOrder.new(), "patience": 20.0, "max_patience": 20.0, "vip": false, "head": 0, "shirt": 0},
		{"id": 2, "order": FakeOrder.new(), "patience": 10.0, "max_patience": 20.0, "vip": false, "head": 0, "shirt": 0},
		{"id": 3, "order": FakeOrder.new(), "patience": 20.0, "max_patience": 20.0, "vip": true, "head": 0, "shirt": 0},
		{"id": 4, "order": FakeOrder.new(), "patience": 20.0, "max_patience": 20.0, "vip": false, "head": 0, "shirt": 0},
	]
	var tip_frac := Balance.num("queue.tip_max_fraction")
	var r1: Dictionary = s.serve_front(score)
	t.check(r1.customer.id == 1 and s.front().id == 2, "serve_front removes the front customer")
	t.check(r1.price == 100 and r1.tip == roundi(100 * tip_frac), "full patience gives the full tip")
	var r2: Dictionary = s.serve_front(score)
	t.check(r2.tip == roundi(100 * tip_frac * 0.5) and r2.tip < r1.tip, "the tip scales with patience left")
	var r3: Dictionary = s.serve_front(score)
	var vip_price := roundi(100 * Balance.num("queue.vip_pay_multiplier"))
	t.check(r3.price == vip_price, "a VIP pays vip_pay_multiplier times the price")
	t.check(r3.tip == roundi(vip_price * tip_frac), "a VIP tip is on the VIP price")
	var r4: Dictionary = s.serve_front({"mistakes": 1, "price": 75, "perfect": false, "doneness": 1.0})
	t.check(r4.tip == 0 and r4.mistakes == 1 and not r4.perfect, "no tip with a mistake")
	t.check(s.is_empty() and s.front().is_empty() and s.serve_front(score).is_empty(), "an empty queue serves nothing")


func _day_tests(t) -> void:
	var d1 = Day.new(1)
	var d2 = Day.new(2)
	t.check(d1.goal() == int(Balance.num("day.goal_base")), "day 1 goal is goal_base")
	t.check(d2.goal() - d1.goal() == int(Balance.num("day.goal_per_day")), "the goal grows by goal_per_day")
	t.check(is_equal_approx(d1.time_left, Balance.num("day.length_seconds")), "a day starts with length_seconds")

	var step := int(Balance.num("combo.bonus_per_step"))
	var cap := int(Balance.num("combo.max_bonus"))
	var perfect := {"price": 100, "tip": 10, "perfect": true, "mistakes": 0}
	var d = Day.new(1)
	t.check(d.record_serve(perfect) == 0 and d.combo == 1, "the first perfect serve starts the combo with no bonus")
	t.check(d.record_serve(perfect) == step and d.combo == 2, "the second perfect serve pays one step")
	t.check(d.earnings == 220 + step and d.tips == 20, "earnings add price, tip and combo bonus")
	var last := 0
	for i in 30:
		last = d.record_serve(perfect)
	t.check(last == cap, "the combo bonus caps at max_bonus")
	t.check(d.best_combo == 32 and d.perfect == 32 and d.served == 32, "counts perfect serves and best combo")
	d.record_serve({"price": 50, "tip": 0, "perfect": false, "mistakes": 2})
	t.check(d.combo == 0 and d.best_combo == 32, "a serve with mistakes resets the combo")
	d.record_serve(perfect)
	d.record_serve(perfect)
	d.record_lost()
	t.check(d.combo == 0 and d.lost == 1, "a lost customer resets the combo")
	d.record_waste()
	t.check(d.wasted == 1, "waste is counted")

	# Stars against the goal.
	var fr: Array = Balance.balance().day.star_fractions
	var g := d1.goal()
	var expect := [0, 1, 2, 3]
	var earn := [int(g * float(fr[0])) - 1, ceili(g * float(fr[0])), ceili(g * float(fr[1])), ceili(g * float(fr[2]))]
	for i in 4:
		var sd = Day.new(1)
		sd.earnings = earn[i]
		t.check(sd.stars() == expect[i], "stars: %d rupees of %d gives %d" % [earn[i], g, expect[i]])
	var sm: Dictionary = d.summary()
	t.check(sm.has("stars") and sm.has("goal") and sm.earnings == d.earnings and sm.best_combo == 32, "summary has counters, stars and goal")

	# The clock.
	var c = Day.new(1)
	c.tick(c.time_left - 0.5)
	t.check(c.is_open(), "the day is open before time runs out")
	c.tick(1.0)
	t.check(not c.is_open() and c.time_left == 0.0, "the day closes when time runs out")


func _save_tests(t) -> void:
	_remove(TEST_SAVE)
	_remove(BROKEN_SAVE)
	t.check(Save.load_game(TEST_SAVE) == Save.defaults(), "a missing save gives defaults")

	var data := Save.defaults()
	data.day = 4
	data.rupees = 1234
	data.best_stars = {"1": 3, "2": 1}
	data.future_thing = "kept"
	t.check(Save.save_game(data, TEST_SAVE), "save_game succeeds")
	var back := Save.load_game(TEST_SAVE)
	t.check(back.day == 4 and back.rupees == 1234 and typeof(back.day) == TYPE_INT, "save round-trips day and rupees")
	t.check(back.best_stars.get("1") == 3 and back.best_stars.get("2") == 1, "save round-trips best stars")
	t.check(back.get("future_thing") == "kept", "unknown keys are kept")
	t.check(not FileAccess.file_exists(TEST_SAVE + ".tmp"), "no temp file left behind")

	var f := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string('{"day": 7}')
	f.close()
	var partial := Save.load_game(TEST_SAVE)
	t.check(partial.day == 7 and partial.rupees == 0 and partial.version == 1 and partial.best_stars == {}, "missing keys are filled from defaults")

	f = FileAccess.open(BROKEN_SAVE, FileAccess.WRITE)
	f.store_string("{ not json ][")
	f.close()
	t.check(Save.load_game(BROKEN_SAVE) == Save.defaults(), "a broken save gives defaults")

	_remove(TEST_SAVE)
	_remove(BROKEN_SAVE)
	t.check(not FileAccess.file_exists(TEST_SAVE) and not FileAccess.file_exists(BROKEN_SAVE), "test save files are cleaned up")


func _remove(path: String) -> void:
	for p in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
