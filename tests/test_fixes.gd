extends RefCounted
## Tests for the stage 2 QA fixes (docs/qa/stage2_fixes_draft.md) and the gaps
## the mutation test found. Each check names the finding it guards.

const Balance := preload("res://scripts/balance.gd")
const Patty := preload("res://scripts/patty.gd")
const Order := preload("res://scripts/order.gd")
const Stack := preload("res://scripts/stack.gd")
const CustomerQueue := preload("res://scripts/customer_queue.gd")
const Day := preload("res://scripts/day.gd")
const Save := preload("res://scripts/save.gd")
const Shop := preload("res://scripts/shop.gd")

const P := "user://test_fixes_save.json"


func _cook(p, seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		p.tick(1.0 / 60.0)


func _recipe(id: String):
	for r in Balance.menu():
		if r.id == id:
			return Order.from_recipe(r)
	return null


func run(t) -> bool:
	_patty(t)
	_scoring(t)
	_queue(t)
	_readability(t)
	_day(t)
	_shop(t)
	_save(t)
	return true


func _patty(t) -> void:
	# A5: no flip before the down side is cooked; ready only with both sides cooked.
	var p = Patty.new()
	_cook(p, 1.0)
	t.check(not p.wants_flip(), "A5 a half-cooked patty does not offer a flip")
	t.check(not p.ready_to_serve(), "A5 a half-cooked patty is not ready")
	var early = Patty.new()
	_cook(early, 1.0)
	early.flip()
	_cook(early, 5.0)
	t.check(not early.ready_to_serve(), "A5 an early-flipped patty with a raw side is not ready")
	t.check(early.wants_flip(), "A5 an early-flipped patty can be flipped again to cook the raw side")
	var exact = Patty.new()
	_cook(exact, Balance.num("patty.cooked") / Balance.num("patty.cook_rate"))
	t.check(exact.wants_flip(), "exactly the cook time counts as cooked (no rounding gap)")
	exact.flip()
	_cook(exact, Balance.num("patty.cooked") / Balance.num("patty.cook_rate"))
	t.check(exact.ready_to_serve() and exact.result() == Patty.Result.PERFECT, "on-time flips give a ready perfect patty")
	# GOOD is reachable by real cooking: second side left a bit long.
	var good = Patty.new()
	_cook(good, 4.0)
	good.flip()
	_cook(good, 6.5)
	t.check(good.result() == Patty.Result.GOOD, "a second side left a little long is GOOD")
	# Burnt top side counts too, and a burnt patty never offers a flip.
	var bt = Patty.new()
	bt.top = Balance.num("patty.burnt")
	bt.bottom = 1.2
	t.check(bt.is_burnt() and not bt.wants_flip() and not bt.ready_to_serve(), "a burnt top side burns the patty")
	var neg = Patty.new()
	neg.tick(-100.0)
	t.check(neg.bottom == 0.0, "a negative step never uncooks a patty")
	neg.tick(1000.0)
	t.check(neg.bottom <= Balance.num("patty.burnt") + 0.5, "doneness is capped")


func _scoring(t) -> void:
	var garden = _recipe("garden")
	var swapped: Dictionary = garden.score(["bun_bottom", "patty", "tomato", "lettuce", "bun_top"], [Patty.Result.PERFECT])
	var missing: Dictionary = garden.score(["bun_bottom", "patty", "tomato", "bun_top"], [Patty.Result.PERFECT])
	t.check(swapped.mistakes == 1, "two swapped toppings are one mistake")
	t.check(swapped.price >= missing.price, "a swap is not punished more than a missing topping")
	var dbl = _recipe("double")
	var one: Dictionary = dbl.score(["bun_bottom", "patty", "cheese", "cheese", "bun_top"], [Patty.Result.PERFECT])
	var both: Dictionary = dbl.score(["bun_bottom", "patty", "cheese", "patty", "cheese", "bun_top"],
			[Patty.Result.PERFECT, Patty.Result.RAW])
	t.check(both.price >= one.price, "leaving out a patty never pays more than including a weak one")
	var classic = _recipe("classic")
	var burnt: Dictionary = classic.score(["bun_bottom", "patty", "bun_top"], [Patty.Result.BURNT])
	t.check(burnt.bad_patty and not burnt.perfect, "A7 a burnt patty marks the burger as bad")
	t.check(not classic.score(["bun_bottom", "bun_top"], []).perfect, "a burger with no patty is never perfect")
	# Every unlocked recipe can be ordered (catches off-by-one picks).
	var seen := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 400:
		seen[Order.random_for_day(10, rng).recipe_id] = true
	t.check(seen.size() == Order.unlocked(10).size(), "every unlocked recipe gets ordered")


func _queue(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var q = CustomerQueue.new(rng, 1, func(): return _recipe("classic"))
	q.tick(30.0)
	t.check(q.customers.size() >= 2, "one long frame can bring more than one customer")
	var front_before: float = q.customers[0].patience
	var back_before: float = q.customers[1].patience
	q.tick(1.0)
	var drain := Balance.num("queue.waiting_drain")
	t.check(is_equal_approx(front_before - q.customers[0].patience, 1.0), "the front customer loses patience at full speed")
	t.check(is_equal_approx(back_before - q.customers[1].patience, drain), "customers behind lose patience at waiting_drain")
	var before: float = q.customers[0].patience
	q.tick(-5.0)
	t.check(q.customers[0].patience == before, "a negative step never refills patience")
	var bad: Dictionary = q.serve_front({"mistakes": 0, "price": 30, "perfect": false, "bad_patty": true})
	t.check(bad.tip == 0 and bad.bad_patty, "A7 no tip for a raw or burnt patty")
	var ok: Dictionary = q.serve_front({"mistakes": 0, "price": 30, "perfect": true})
	t.check(ok.perfect and ok.tip > 0, "a perfect serve passes perfect through and earns a tip")
	# VIP patience multiplier applies.
	var vq = CustomerQueue.new(rng, 99, func(): return _recipe("classic"))
	var mult := Balance.num("queue.vip_patience_multiplier")
	var hi := Balance.num("queue.patience_max") + Balance.num("queue.patience_per_layer") * 3
	var found_vip := false
	for i in 300:
		var c: Dictionary = vq._spawn()
		if c.vip:
			found_vip = true
			t.check(c.max_patience <= hi * mult + 0.001, "VIP patience is cut by vip_patience_multiplier")
			break
	t.check(found_vip, "VIPs appear on later days")


func _day(t) -> void:
	var d = Day.new(1)
	d.record_serve({"price": 30, "perfect": true})
	d.record_serve({"price": 30, "perfect": true})
	t.check(d.combo == 2, "perfect serves build the combo")
	d.record_serve({"price": 20, "perfect": false, "mistakes": 0})
	t.check(d.combo == 0, "a correct but not perfect serve breaks the combo")


func _shop(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var q = CustomerQueue.new(rng, 1, func(): return _recipe("classic"))
	var d = Day.new(1)
	var st = Stack.new()
	t.check(Shop.serve(q, d, st).is_empty(), "serving with nobody waiting does nothing")
	q.tick(2.0)
	t.check(Shop.serve(q, d, st).is_empty() and q.customers.size() == 1, "serving an empty board does nothing")
	st.add("patty", Patty.Result.PERFECT)
	st.add("bun_top")
	var res := Shop.serve(q, d, st)
	t.check(res.mood == "perfect" and res.price > 0 and d.served == 1, "a perfect classic is served and booked")
	t.check(st.is_empty(), "the board is cleared after serving")
	t.check(Shop.mood({"mistakes": 0}, [Patty.Result.BURNT]) == "burnt", "A7 a burnt burger gets a burnt reaction")
	t.check(Shop.mood({"mistakes": 0}, [Patty.Result.RAW]) == "raw", "A7 a raw burger gets a raw reaction")
	# A9 and A8: close_day counts leftovers once and adds the takings once.
	var save := {"version": 1, "day": 1, "rupees": 100, "best_stars": {}}
	var earned: int = d.earnings
	var sum := Shop.close_day(d, save, 2, P)
	t.check(sum.wasted == 2, "A9 leftovers at closing count as waste")
	t.check(save.rupees == 100 + earned and save.day == 2, "closing adds the takings once and moves to the next day")
	t.check(sum.saved and Save.load_game(P).rupees == 100 + earned, "the closed day is on disk")
	_cleanup()


func _save(t) -> void:
	_cleanup()
	# A2: damaged values never crash and are cleaned.
	for bad in ['{"day": null}', '{"day": [1]}', '{"rupees": {"a": 1}}', '{"day": -3, "rupees": -50}',
			'{"best_stars": {"1": {"x": 2}}}', '{"best_stars": [2]}', '{"day": "abc"}', '{"rupees": 1e30}']:
		var f := FileAccess.open(P, FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		var d := Save.load_game(P)
		var ok: bool = typeof(d.day) == TYPE_INT and d.day >= 1 and typeof(d.rupees) == TYPE_INT \
				and d.rupees >= 0 and typeof(d.best_stars) == TYPE_DICTIONARY
		for k in d.best_stars:
			ok = ok and typeof(d.best_stars[k]) == TYPE_INT
		t.check(ok, "A2 a damaged save loads clean: " + bad)
	t.check(Save.sanitise({"day": "5"}).day == 5, "a day saved as text still loads")
	t.check(typeof(Save.sanitise({"best_stars": {"2": 3.0}}).best_stars["2"]) == TYPE_INT, "best stars load as ints")
	# A1: the last good save is kept as a backup and used when the main file is lost.
	_cleanup()
	t.check(Save.save_game({"version": 1, "day": 4, "rupees": 900, "best_stars": {}}, P), "first save works")
	t.check(Save.save_game({"version": 1, "day": 5, "rupees": 1200, "best_stars": {}}, P), "second save works")
	t.check(Save.load_game(P + ".bak").day == 4, "A1 the previous good save is kept as .bak")
	var f2 := FileAccess.open(P, FileAccess.WRITE)
	f2.store_string("")             # what a full disk can leave behind
	f2.close()
	t.check(Save.load_game(P).day == 4, "A1 an empty main save falls back to the backup")
	t.check(Save.save_game({"version": 1, "day": 6, "rupees": 1300, "best_stars": {}}, P), "saving over a broken file works")
	t.check(Save.load_game(P + ".bak").day == 4, "A1 a broken main save never replaces a good backup")
	t.check(not Save.save_game({"day": 1}, "user://no_such_dir/x/save.json"), "A1 a failed write returns false")
	t.check(not FileAccess.file_exists(P + ".tmp"), "no temp file is left behind")
	_cleanup()


func _readability(t) -> void:
	# C6: undo takes toppings off, never a patty or the bottom bun.
	var st = Stack.new()
	t.check(st.undo() == "", "C6 undo on an empty board does nothing")
	st.add("patty", Patty.Result.PERFECT)
	t.check(st.undo() == "" and st.patties() == 1, "C6 undo never throws away a patty")
	st.add("cheese")
	st.add("bun_top")
	t.check(st.undo() == "bun_top" and st.undo() == "cheese" and st.layers == ["bun_bottom", "patty"], "C6 undo removes toppings one by one")
	# C4: every price cut is explained.
	var P0 = Patty.Result
	var cut := roundi(Balance.num("scoring.penalty_per_mistake") * 100.0)
	t.check(Shop.reason({"mistakes": 0}, [P0.PERFECT], 1) == "", "C4 a perfect burger needs no reason")
	t.check(Shop.reason({"mistakes": 1}, [P0.PERFECT], 1) == "1 mistake -%d%%" % cut, "C4 one mistake shows its cut")
	t.check(Shop.reason({"mistakes": 9}, [P0.PERFECT], 1) == "9 mistakes -100%", "C4 the cut stops at 100%")
	t.check(Shop.reason({"mistakes": 0}, [P0.BURNT], 1) == "burnt patty", "C4 burnt patty is named")
	t.check(Shop.reason({"mistakes": 0}, [P0.RAW], 1) == "raw patty", "C4 raw patty is named")
	t.check(Shop.reason({"mistakes": 0}, [P0.GOOD], 1) == "overcooked patty", "C4 overcooked patty is named")
	t.check(Shop.reason({"mistakes": 1}, [P0.PERFECT], 2).ends_with("missing patty"), "C4 missing patty is named")


func _cleanup() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(P + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(P + suffix))
