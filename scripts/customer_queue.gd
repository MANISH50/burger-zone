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


func _init(rng: RandomNumberGenerator, day: int, order_maker: Callable) -> void:
	_rng = rng
	_day = day
	_order_maker = order_maker
	_to_next = Balance.num("queue.first_customer_delay")


## Drains patience and spawns arrivals. Returns events, oldest first:
## {"type": "arrived"|"left", "customer": c}.
func tick(delta: float) -> Array:
	var events: Array = []
	var staying: Array = []
	for c in customers:
		c.patience = maxf(c.patience - delta, 0.0)
		if c.patience <= 0.0:
			events.append({"type": "left", "customer": c})
		else:
			staying.append(c)
	customers = staying

	# The arrival clock only runs while there is room at the counter.
	if open and customers.size() < int(Balance.num("queue.max_waiting")):
		_to_next -= delta
		if _to_next <= 0.0:
			var nc := _spawn()
			customers.append(nc)
			events.append({"type": "arrived", "customer": nc})
			_to_next = _rng.randf_range(Balance.num("queue.spawn_interval_min"),
					Balance.num("queue.spawn_interval_max"))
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
	if c.vip:
		price = roundi(price * Balance.num("queue.vip_pay_multiplier"))
	var tip := 0
	if mistakes == 0 and c.max_patience > 0.0:
		tip = roundi(price * Balance.num("queue.tip_max_fraction") * c.patience / c.max_patience)
	return {
		"customer": c,
		"price": price,
		"tip": tip,
		"perfect": bool(score.get("perfect", false)),
		"mistakes": mistakes,
	}


func is_empty() -> bool:
	return customers.is_empty()


func _spawn() -> Dictionary:
	var order = _order_maker.call()
	var vip := _day >= int(Balance.num("queue.vip_from_day")) \
			and _rng.randf() < Balance.num("queue.vip_chance")
	var patience: float = _rng.randf_range(Balance.num("queue.patience_min"), Balance.num("queue.patience_max")) \
			+ Balance.num("queue.patience_per_layer") * order.layers.size()
	if vip:
		patience *= Balance.num("queue.vip_patience_multiplier")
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
