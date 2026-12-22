extends SceneTree
## Balance simulator: bots of different skill play days 1 to 10 with the real rules.
##   godot --headless --path . -s res://tools/balance_sim.gd
## Try numbers without editing data: add  -- '{"combo.max_bonus":16}' expert average
const Patty := preload("res://scripts/patty.gd")
const Order := preload("res://scripts/order.gd")
const Stack := preload("res://scripts/stack.gd")
const CQ := preload("res://scripts/customer_queue.gd")
const Day := preload("res://scripts/day.gd")
const SERVE_TIME := 0.45
const TRAY := ["cheese","tomato","lettuce","onion","sauce","bun_top"]

var BOTS := {
	"expert":   {"tap":1.0, "notice":[0.0,0.6], "early":0.0, "wrong":0.0, "skip":0.0, "look":3, "rebin":true},
	"average":  {"tap":2.0, "notice":[0.3,3.5], "early":0.03, "wrong":0.07, "skip":0.02, "look":1, "rebin":true},
	"avg_lenient": {"tap":1.5, "notice":[0.2,2.5], "early":0.02, "wrong":0.05, "skip":0.01, "look":1, "rebin":true},
	"beg_lenient": {"tap":2.0, "notice":[0.5,4.5], "early":0.05, "wrong":0.10, "skip":0.03, "look":0, "rebin":false},
	"avg_bpb": {"tap":2.0, "notice":[0.3,3.5], "early":0.03, "wrong":0.0, "skip":0.0, "look":1, "rebin":true, "mode":"bpb"},
	"beginner": {"tap":3.0, "notice":[1.0,6.5], "early":0.10, "wrong":0.15, "skip":0.06, "look":0, "rebin":false},
	# exploit / alternative strategies (expert hands)
	"x_bunpattybun": {"tap":1.0, "notice":[0.0,0.6], "early":0.0, "wrong":0.0, "skip":0.0, "look":3, "rebin":true, "mode":"bpb"},
	"x_rawrush": {"tap":1.0, "notice":[0.0,0.6], "early":1.0, "wrong":0.0, "skip":0.0, "look":3, "rebin":true},
	"x_noflip_needed": {"tap":0.5, "notice":[0.0,0.3], "early":0.0, "wrong":0.0, "skip":0.0, "look":3, "rebin":true},
}

func _init():
	var seeds := 40
	var args := OS.get_cmdline_user_args()
	var Bal = load("res://scripts/balance.gd")
	var b: Dictionary = Bal.balance()
	if args.size() > 0:
		var tw = JSON.parse_string(args[0])
		for path in tw:
			var parts: PackedStringArray = path.split(".")
			b[parts[0]][parts[1]] = tw[path]
		Patty.COOK_RATE = Bal.num("patty.cook_rate"); Patty.COOKED = Bal.num("patty.cooked")
		Patty.PERFECT_LIMIT = Bal.num("patty.perfect_limit"); Patty.BURNT = Bal.num("patty.burnt")
		print("TWEAK ", tw)
	var only: Array = args.slice(1)
	for bname in BOTS:
		if only.size() > 0 and not bname in only: continue
		print("=== ", bname, " ===")
		print("day goal | earn(avg,min,max) | stars 0/1/2/3 | served lost | vipS vipL | tips combo$ | bestCombo | perfect wasted | vipEarn%")
		for d in range(1, 11):
			var acc := {}
			var st := [0,0,0,0]
			var earns := []
			for s in seeds:
				var r := run_day(d, BOTS[bname], 1000*d + s)
				for k in r: acc[k] = acc.get(k,0.0) + float(r[k])
				st[int(r.stars)] += 1
				earns.append(r.earnings)
			for k in acc: acc[k] /= seeds
			print("%2d %4d | %5.0f %4d %4d | %2d/%2d/%2d/%2d | %4.1f %4.1f | %3.1f %3.1f | %4.0f %4.0f | %4.1f | %4.1f %4.1f | %3.0f%%" % [d, int(acc.goal), acc.earnings, earns.min(), earns.max(), st[0],st[1],st[2],st[3], acc.served, acc.lost, acc.vip_served, acc.vip_lost, acc.tips, acc.combo_bonus, acc.best_combo, acc.perfect, acc.wasted, 100.0*acc.vip_earn/maxf(acc.earnings,1)])
	quit()

func thr(bot, rng) -> float:
	if rng.randf() < bot.early: return 1.0  # the game refuses early flips and lifts
	return 1.0 + Patty.COOK_RATE * rng.randf_range(bot.notice[0], bot.notice[1])

func run_day(dn: int, bot: Dictionary, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var brng := RandomNumberGenerator.new(); brng.seed = seed * 7 + 3
	var day = Day.new(dn)
	var q = CQ.new(rng, dn, func(): return Order.random_for_day(dn, rng))
	var stack = Stack.new()
	var slots := [null, null]
	var th := [0.0, 0.0]
	var busy := 0.0
	var flying := 0.0
	var ptr := 1
	var built_for := -1
	var dt := 0.05
	var t := 0.0
	var vs := 0; var vl := 0; var combo_b := 0; var vip_earn := 0
	var mode: String = bot.get("mode", "")
	while true:
		t += dt
		day.tick(dt)
		if not day.is_open(): q.open = false
		for e in q.tick(dt):
			if e.type == "left":
				day.record_lost()
				if e.customer.vip: vl += 1
		for i in 2:
			if slots[i] != null: slots[i].tick(dt)
		flying = maxf(flying - dt, 0.0)
		if not day.is_open() and q.is_empty() and flying <= 0.0: break
		if t > 400: break
		var front: Dictionary = q.front()
		var order = null
		var target: Array = []
		if not front.is_empty():
			order = front.order
			target = order.layers if mode != "bpb" else ["bun_bottom","patty","bun_top"]
			if built_for != front.id:
				# new front: keep the stack if it is a prefix of the new order
				var ok: bool = stack.layers.size() <= target.size()
				if ok:
					for k in range(stack.layers.size()):
						if stack.layers[k] != target[k]: ok = false
				if not ok and not stack.is_empty():
					if bot.rebin:
						stack.clear(); day.record_waste()
				ptr = stack.layers.size()
				built_for = front.id
		if busy > 0.0:
			busy -= dt
			continue
		var tap: float = bot.tap * brng.randf_range(0.75, 1.3)
		var acted := true
		var nxt: String = target[ptr] if (order != null and ptr < target.size()) else ""
		# 1 bin burnt
		var done := false
		for i in 2:
			if not done and slots[i] != null and slots[i].is_burnt():
				slots[i] = null; day.record_waste(); done = true
		# 2 flip
		if not done:
			for i in 2:
				if not done and slots[i] != null and not slots[i].flipped and slots[i].bottom >= th[i]:
					slots[i].flip(); th[i] = thr(bot, brng); done = true
		# 3 take patty
		if not done and nxt == "patty" and flying <= 0.0:
			for i in 2:
				if not done and slots[i] != null and slots[i].flipped and slots[i].bottom >= th[i]:
					stack.add("patty", slots[i].result()); slots[i] = null; ptr += 1; done = true
		# 4 serve
		if not done and order != null and ptr >= target.size() and flying <= 0.0 and not stack.is_empty():
			var score: Dictionary = order.score(stack.layers, stack.patty_results)
			var res: Dictionary = q.serve_front(score)
			var b: int = day.record_serve(res)
			combo_b += b
			if res.customer.vip:
				vs += 1; vip_earn += res.price + res.tip + b
			stack.clear(); ptr = 1; flying = SERVE_TIME; built_for = -1; done = true
		# 5 tray
		if not done and nxt != "" and nxt != "patty" and flying <= 0.0:
			var roll: float = brng.randf()
			if roll < bot.skip and nxt != "bun_top":
				ptr += 1
			elif roll < bot.skip + bot.wrong:
				var pool: Array = []
				for r in Order.unlocked(dn):
					for l in r.layers:
						if l in TRAY and l != nxt and not l in pool: pool.append(l)
				if pool.is_empty(): pool = ["bun_top"]
				stack.add(pool[brng.randi_range(0, pool.size()-1)]); ptr += 1
			else:
				stack.add(nxt); ptr += 1
			done = true
		# 6 place patty
		if not done and order != null:
			var need := 0
			if mode == "bpb": need = 1 - stack.patties()
			else:
				for k in range(ptr, target.size()):
					if target[k] == "patty": need += 1
			for j in range(1, mini(1 + int(bot.look), q.customers.size())):
				need += 1 if mode == "bpb" else q.customers[j].order.patty_count()
			var on := 0
			for i in 2:
				if slots[i] != null: on += 1
			if on < need:
				for i in 2:
					if not done and slots[i] == null:
						slots[i] = Patty.new(); th[i] = thr(bot, brng); done = true
		if done: busy = tap
	var sm: Dictionary = day.summary()
	sm["vip_served"] = vs; sm["vip_lost"] = vl; sm["combo_bonus"] = combo_b; sm["vip_earn"] = vip_earn
	return sm
