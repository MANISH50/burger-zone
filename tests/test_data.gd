extends RefCounted
## Checks the balance data files are valid and consistent.

const Balance := preload("res://scripts/balance.gd")


func run(t) -> bool:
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

	# Recipes must be buildable and well formed.
	var ids := {}
	var max_layers := int(Balance.num("scoring.max_layers"))
	for r in menu:
		t.check(not ids.has(r.id), "recipe id is unique: " + r.id)
		ids[r.id] = true
		t.check(r.layers.size() <= max_layers, "recipe fits on the board: " + r.id)
		t.check(int(r.base_price) > 0, "recipe has a price: " + r.id)
		t.check(r.layers.count("patty") <= int(Balance.num("grill.slots")), "recipe needs no more patties than grill slots: " + r.id)

	# Every balance key the code reads exists, so a typo in balance.json
	# (which would silently read as 0) fails here. Keys are found by scanning
	# the scripts for Balance.num("...") and queue _n("...") calls.
	var re := RegEx.create_from_string('Balance\\.num\\("([a-z_.]+)"\\)')
	var re_q := RegEx.create_from_string('_n\\("([a-z_]+)"\\)')
	var found := 0
	for f in DirAccess.get_files_at("res://scripts"):
		if not f.ends_with(".gd"):
			continue
		var src := FileAccess.get_file_as_string("res://scripts/" + f)
		for m in re.search_all(src):
			found += 1
			t.check(Balance.has(m.get_string(1)), "balance key exists: " + m.get_string(1))
		if f == "customer_queue.gd":
			for m in re_q.search_all(src):
				found += 1
				t.check(Balance.has("queue." + m.get_string(1)), "balance key exists: queue." + m.get_string(1))
	t.check(found >= 25, "the key scan found the code's balance reads (%d)" % found)
	return true
