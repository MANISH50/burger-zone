extends RefCounted
## Checks the balance data files are valid and consistent.

const Balance := preload("res://scripts/balance.gd")


func run(t) -> void:
	var b := Balance.balance()
	t.check(b.has("patty") and b.has("queue") and b.has("day"), "balance.json has its sections")
	t.check(Balance.num("patty.cooked") < Balance.num("patty.perfect_limit"), "cooked comes before the perfect limit")
	t.check(Balance.num("patty.perfect_limit") < Balance.num("patty.burnt"), "perfect limit comes before burnt")
	var ing := Balance.ingredients()
	for id in ing:
		t.check(ResourceLoader.exists("res://art/" + ing[id].art), "ingredient art exists: " + id)
	var menu := Balance.menu()
	t.check(menu.size() >= 4, "menu has at least 4 burgers")
	var day1 := 0
	for r in menu:
		if int(r.unlock_day) == 1:
			day1 += 1
		var ok: bool = r.layers.size() >= 3 and r.layers[0] == "bun_bottom" and r.layers[-1] == "bun_top"
		for l in r.layers:
			ok = ok and ing.has(l)
		t.check(ok, "recipe uses known layers between two buns: " + r.id)
	t.check(day1 >= 1, "at least one burger is open on day 1")
