extends RefCounted
## The line of customers at the counter. Pure logic, no drawing.
##
## Knows nothing about an order's insides: orders come from the injected
## order_maker (order_maker.call() -> Order). The only thing read from an order
## is order.layers.size(), for patience. Numbers come from balance.json queue.*.

const Balance := preload("res://scripts/balance.gd")

const HEADS := 4               # head art variants, 0..3
const SHIRTS := 5              # shirt colours, 0..4

var customers: Array = []      # waiting, front first
var open := true               # false: no new arrivals

var _rng: RandomNumberGenerator
var _day: int
var _order_maker: Callable
var _next_id := 1
var _to_next: float            # seconds until the next arrival
var _q: Dictionary             # balance.json "queue", read once


func _init(rng: RandomNumberGenerator, day: int, order_maker: Callable) -> void:
	_rng = rng
	_day = day
	_order_maker = order_maker
	_q = Balance.balance().get("queue", {})
	_to_next = _n("first_customer_delay")


func _n(key: String) -> float:
	return Balance.num("queue." + key) if not _q.has(key) else float(_q[key])


## Drains patience and spawns arrivals. Returns events, oldest first:
## {"type": "arrived"|"left", "customer": c}.
## Only the front customer loses patience at full speed; the ones behind
## lose it at queue.waiting_drain, so a slow cook is not punished twice.
func tick(delta: float) -> Array:
	delta = maxf(delta, 0.0)
	var events: Array = []
	var staying: Array = []
	var drain := _n("waiting_drain")
	for i in customers.size():
		var c: Dictionary = customers[i]
		c.patience = maxf(c.patience - delta * (1.0 if i == 0 else drain), 0.0)
		if c.patience <= 0.0:
			events.append({"type": "left", "customer": c})
		else:
			staying.append(c)
	customers = staying

	# The arrival clock only runs while there is room at the counter.
	if open and customers.size() < int(_n("max_waiting")):
		_to_next -= delta
		while _to_next <= 0.0 and customers.size() < int(_n("max_waiting")):
			var nc := _spawn()
			customers.append(nc)
			events.append({"type": "arrived", "customer": nc})
			_to_next += _rng.randf_range(_n("spawn_interval_min"), _n("spawn_interval_max"))
		_to_next = maxf(_to_next, 0.0)
	return events


## The customer being served next, or {} when the line is empty.
func front() -> Dictionary:
	return customers[0] if not customers.is_empty() else {}


## Removes the front customer and works out what they pay for an
## Order.score() result. Returns {} when nobody is waiting.
func serve_front(score: Dictionary) -> Dictionary:
	if customers.is_empty():
		return {}
	var c: Dictionary = customers.pop_front()
	var mistakes := int(score.get("mistakes", 0))
	var price := int(score.get("price", 0))
	var bad := bool(score.get("bad_patty", false))
	if c.vip:
		price = roundi(price * _n("vip_pay_multiplier"))
	var tip := 0
	if mistakes == 0 and not bad and c.max_patience > 0.0:
		tip = roundi(price * _n("tip_max_fraction") * c.patience / c.max_patience)
	return {
		"customer": c,
		"price": price,
		"tip": tip,
		"perfect": bool(score.get("perfect", false)),
		"mistakes": mistakes,
		"bad_patty": bad,
	}


func is_empty() -> bool:
	return customers.is_empty()


func _spawn() -> Dictionary:
	var order = _order_maker.call()
	var vip := _day >= int(_n("vip_from_day")) and _rng.randf() < _n("vip_chance")
	var patience: float = _rng.randf_range(_n("patience_min"), _n("patience_max")) \
			+ _n("patience_per_layer") * order.layers.size()
	if vip:
		patience *= _n("vip_patience_multiplier")
	var c := {
		"id": _next_id,
		"order": order,
		"patience": patience,
		"max_patience": patience,
		"vip": vip,
		"head": _rng.randi_range(0, HEADS - 1),
		"shirt": _rng.randi_range(0, SHIRTS - 1),
	}
	_next_id += 1
	return c
