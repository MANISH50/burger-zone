extends RefCounted
## Tests for patty data, orders and the burger stack.

const Balance := preload("res://scripts/balance.gd")
const Patty := preload("res://scripts/patty.gd")
const Order := preload("res://scripts/order.gd")
const Stack := preload("res://scripts/stack.gd")

const P := Patty.Result.PERFECT


func run(t) -> bool:
	_patty(t)
	_menu(t)
	_score(t)
	_stack(t)
	return true


func _ids(entries: Array) -> Array:
	return entries.map(func(r): return r["id"])


func _patty(t) -> void:
	t.check(is_equal_approx(Patty.COOK_RATE, Balance.num("patty.cook_rate")), "patty cook rate comes from data")
	t.check(is_equal_approx(Patty.COOKED, Balance.num("patty.cooked")), "patty cooked comes from data")
	t.check(is_equal_approx(Patty.PERFECT_LIMIT, Balance.num("patty.perfect_limit")), "patty perfect limit comes from data")
	t.check(is_equal_approx(Patty.BURNT, Balance.num("patty.burnt")), "patty burnt comes from data")
	t.check(Patty.COOKED < Patty.PERFECT_LIMIT and Patty.PERFECT_LIMIT < Patty.BURNT, "patty thresholds are in order")
	t.check(Patty.pay_factor(Patty.Result.PERFECT) > Patty.pay_factor(Patty.Result.GOOD), "perfect pays more than good")
	t.check(Patty.pay_factor(Patty.Result.GOOD) > Patty.pay_factor(Patty.Result.RAW), "good pays more than raw")
	t.check(Patty.pay_factor(Patty.Result.RAW) >= Patty.pay_factor(Patty.Result.BURNT), "raw pays at least burnt")
	t.check(is_equal_approx(Patty.pay_factor(P), Balance.num("doneness_pay.PERFECT")), "pay factor comes from data")


func _menu(t) -> void:
	var day1 := _ids(Order.unlocked(1))
	t.check(day1.has("classic") and day1.has("cheese") and not day1.has("garden"), "day 1 unlocks classic and cheese only")
	t.check(Order.unlocked(5).size() == Balance.menu().size(), "day 5 unlocks the whole menu")
	t.check(_ids(Order.newly_unlocked(2)) == ["garden"], "garden is new on day 2")
	t.check(Order.newly_unlocked(99).is_empty(), "nothing is new on day 99")

	var o = Order.from_recipe(Balance.menu()[1])
	t.check(o.recipe_id == "cheese" and o.name == "Cheese Burst" and o.base_price == 40, "from_recipe copies the entry")
	t.check(o.layers == ["bun_bottom", "patty", "cheese", "bun_top"], "from_recipe copies the layers")
	o.layers.append("onion")
	t.check(Balance.menu()[1]["layers"].size() == 4, "order layers do not alias menu data")
	t.check(Order.from_recipe(Balance.menu()[5]).patty_count() == 2, "double trouble has two patties")

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ok := true
	for i in 200:
		if not day1.has(Order.random_for_day(1, rng).recipe_id):
			ok = false
	t.check(ok, "random_for_day only gives unlocked recipes")
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 42
	b.seed = 42
	var same := true
	for i in 50:
		if Order.random_for_day(5, a).recipe_id != Order.random_for_day(5, b).recipe_id:
			same = false
	t.check(same, "random_for_day is deterministic with a seed")


func _score(t) -> void:
	var o = Order.from_recipe(Balance.menu()[1])   # bun_bottom, patty, cheese, bun_top; 40
	var pen := Balance.num("scoring.penalty_per_mistake")
	var s: Dictionary = o.score(o.layers.duplicate(), [P])
	t.check(s["mistakes"] == 0 and s["price"] == 40 and s["perfect"], "exact perfect burger pays full price")
	t.check(is_equal_approx(s["doneness"], 1.0), "perfect doneness is 1.0")

	s = o.score(["bun_bottom", "patty", "tomato", "bun_top"], [P])
	t.check(s["mistakes"] == 1 and not s["perfect"], "one wrong topping is one mistake")
	t.check(s["price"] == roundi(40 * (1.0 - pen)), "one mistake costs one penalty")

	s = o.score(["bun_bottom", "patty", "bun_top"], [P])
	t.check(s["mistakes"] == 1, "a missing layer is one mistake")
	s = o.score(["bun_bottom", "patty", "cheese", "onion", "bun_top"], [P])
	t.check(s["mistakes"] == 1, "an extra layer is one mistake")

	s = o.score(o.layers.duplicate(), [Patty.Result.RAW])
	t.check(s["mistakes"] == 0 and not s["perfect"], "a raw patty is not perfect")
	t.check(s["price"] == roundi(40 * Patty.pay_factor(Patty.Result.RAW)), "a raw patty pays the raw share")
	s = o.score(o.layers.duplicate(), [Patty.Result.BURNT])
	t.check(s["price"] == roundi(40 * Patty.pay_factor(Patty.Result.BURNT)), "a burnt patty pays the burnt share")
	s = o.score(o.layers.duplicate(), [Patty.Result.GOOD])
	t.check(not s["perfect"] and s["price"] < 40, "a good patty is not perfect and pays less")

	var d = Order.from_recipe(Balance.menu()[5])
	s = d.score(d.layers.duplicate(), [P, Patty.Result.GOOD])
	t.check(is_equal_approx(s["doneness"], (1.0 + Patty.pay_factor(Patty.Result.GOOD)) / 2.0), "doneness is the mean over patties")
	s = o.score(["bun_bottom", "cheese", "bun_top"], [])
	t.check(s["doneness"] == 0.0 and s["price"] == 0 and not s["perfect"], "no patties gives zero doneness")

	s = o.score(["bun_bottom", "onion", "sauce", "tomato", "lettuce", "onion", "sauce", "tomato"], [P])
	t.check(s["mistakes"] >= 4 and s["price"] == 0, "many mistakes price is zero")
	t.check(s["price"] >= 0, "price is never negative")


func _stack(t) -> void:
	var st = Stack.new()
	t.check(st.layers == ["bun_bottom"] and st.is_empty(), "a new stack has only the bottom bun")
	t.check(st.pop() == "" and st.layers == ["bun_bottom"], "pop never removes the bottom bun")
	t.check(st.add("patty", P), "a patty can be added")
	t.check(st.add("cheese"), "cheese can be added")
	t.check(st.patties() == 1 and st.patty_results == [P], "patty results are tracked")
	t.check(not st.is_closed() and not st.is_empty(), "an open stack is not closed")
	t.check(st.pop() == "cheese", "pop returns the top layer")
	t.check(st.pop() == "patty" and st.patty_results.is_empty(), "popping a patty drops its result")
	st.add("patty", Patty.Result.RAW)
	st.add("patty", P)
	t.check(st.patty_results == [Patty.Result.RAW, P], "patty results keep stacking order")
	t.check(st.add("bun_top") and st.is_closed(), "the top bun closes the burger")
	t.check(not st.add("cheese"), "nothing can be added after closing")
	t.check(st.pop() == "bun_top" and not st.is_closed(), "popping the top bun reopens it")
	st.clear()
	t.check(st.layers == ["bun_bottom"] and st.patty_results.is_empty(), "clear goes back to the bottom bun")

	var max_layers := int(Balance.num("scoring.max_layers"))
	var full = Stack.new()
	while full.layers.size() < max_layers:
		full.add("lettuce")
	t.check(full.layers.size() == max_layers and not full.add("cheese"), "a full stack refuses more layers")
	t.check(not full.add("bun_top"), "a full stack refuses even the top bun")
