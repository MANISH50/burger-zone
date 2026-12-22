# Stage 2 spec: grill and stack

The player builds every burger by hand to match each customer's order, under time
pressure, over a short day. All numbers live in `data/*.json` and are read through
`scripts/balance.gd` (`Balance.balance()`, `Balance.ingredients()`, `Balance.menu()`,
`Balance.num("queue.patience_min")`).

## Play loop
1. A day lasts `day.length_seconds`. Customers join a queue of up to `queue.max_waiting`.
2. The board always starts with a bottom bun. A cooked patty, tapped on the grill, goes
   onto the board. Toppings come from a tray of taps. The top bun closes the burger.
3. Ring the bell to serve the front customer. Score = recipe match x patty doneness. A fast serve
   with no mistakes earns a tip; a run of perfect serves builds a combo bonus.
4. A customer whose patience runs out leaves, and the combo breaks.
5. When time is up, no new customers come. When the queue is empty, the day ends with
   a summary and 0 to 3 stars against the day's goal. Progress is saved.

## Engagement hooks (stage 2)
- Combo streak of perfect serves, with a growing bonus (`combo.*`).
- Tips for speed (`queue.tip_max_fraction` x patience left).
- VIP customers from day `queue.vip_from_day`: pay more, wait less, wear a crown.
- A daily goal with 3 stars, and a "New on the menu" card when a recipe unlocks.

## Shared conventions
- All logic scripts are `extends RefCounted`, use `preload` (no `class_name`), and take a
  `RandomNumberGenerator` wherever there is randomness, so tests can seed it.
- Layer ids: `bun_bottom, patty, cheese, tomato, lettuce, onion, sauce, bun_top`.
- Patty results are `Patty.Result` ints: `PERFECT=0, GOOD=1, RAW=2, BURNT=3`.
- Tests: each module is `tests/test_<name>.gd`, `extends RefCounted`, with
  `func run(t) -> bool` that calls `t.check(cond: bool, name: String)` and returns `true` at
  the end, so a crash partway counts as a failure.
  Run one module: `TEST_ONLY=test_<name> godot --headless --path . -s res://tests/run_tests.gd`.

## APIs

### scripts/patty.gd (changed)
Same API as stage 1, but `COOK_RATE, COOKED, PERFECT_LIMIT, BURNT` become `static var`
read from `balance.json` `patty.*`, and `payout()` is replaced by
`static func pay_factor(r: int) -> float` from `doneness_pay`. Keep `result_name()`.

### scripts/order.gd
```
var recipe_id: String
var name: String
var layers: Array          # ids, bottom to top
var base_price: int
static func from_recipe(recipe: Dictionary) -> Order          # one menu.json entry
static func unlocked(day: int) -> Array                       # menu entries with unlock_day <= day
static func newly_unlocked(day: int) -> Array                 # entries with unlock_day == day
static func random_for_day(day: int, rng: RandomNumberGenerator) -> Order
func patty_count() -> int
func score(built: Array, patty_results: Array) -> Dictionary
```
`score()` returns `{ "mistakes": int, "price": int, "perfect": bool, "doneness": float, "bad_patty": bool }`.
- `mistakes` = edit distance between `built` and `layers`; two swapped neighbours count as one.
- `doneness` = mean `Patty.pay_factor` over at least the patties the recipe needs, so a
  missing patty counts as 0.
- `bad_patty` = any patty is raw or burnt.
- `price` = `round(base_price * doneness * max(0, 1 - penalty_per_mistake * mistakes))`.
- `perfect` = no mistakes and every patty result is PERFECT.

### scripts/stack.gd
```
var layers: Array          # starts as ["bun_bottom"]
var patty_results: Array   # one Patty.Result per patty, in stacking order
func add(id: String, patty_result: int = -1) -> bool   # false if closed or full (scoring.max_layers)
func pop() -> String       # removes the top layer (not the bottom bun); "" if nothing to remove
func undo() -> String      # takes the top topping off; never a patty
func clear() -> void       # back to ["bun_bottom"]
func is_closed() -> bool   # top layer is bun_top
func is_empty() -> bool    # only the bottom bun
func patties() -> int
```

### scripts/customer_queue.gd
Knows nothing about orders' insides: an order maker is passed in.
```
func _init(rng: RandomNumberGenerator, day: int, order_maker: Callable)  # order_maker.call() -> Order
var customers: Array       # waiting, front first; each a Dictionary (below)
var open := true           # false: no new arrivals
func tick(delta: float) -> Array    # events: {"type": "arrived"|"left", "customer": c}
func front() -> Dictionary          # {} when empty
func serve_front(score: Dictionary) -> Dictionary
func is_empty() -> bool
```
Customer: `{ "id": int, "order": Order, "patience": float, "max_patience": float,
"vip": bool, "head": int, "shirt": int }` (`head` 0..3, `shirt` 0..4, chosen with rng).
Max patience = rand(patience_min, patience_max) + patience_per_layer x layer count, times
`vip_patience_multiplier` for a VIP. The front customer loses patience at full speed, the ones behind at `queue.waiting_drain`.
`serve_front(score)` removes the front customer and returns
`{ "customer": c, "price": int, "tip": int, "perfect": bool, "mistakes": int, "bad_patty": bool }` where the
price is multiplied by `vip_pay_multiplier` for a VIP, and
`tip = round(price * tip_max_fraction * patience / max_patience)` only when mistakes == 0
and no patty is raw or burnt.

### scripts/day.gd
```
func _init(day_number: int)
var day_number: int
var time_left: float
var earnings := 0   # prices + tips + combo bonuses
var tips := 0
var served := 0
var perfect := 0
var lost := 0
var wasted := 0
var combo := 0
var best_combo := 0
func goal() -> int                          # goal_base + goal_per_day * (day_number - 1)
func tick(delta: float) -> void
func is_open() -> bool                       # time_left > 0
func record_serve(serve: Dictionary) -> int  # serve_front() result; returns combo bonus paid
func record_lost() -> void                   # breaks the combo
func record_waste() -> void                  # a binned patty or burger
func stars() -> int                          # 0..3 from earnings / goal vs star_fractions
func summary() -> Dictionary                 # all counters + "stars" + "goal"
```
Combo: a perfect serve does `combo += 1` and pays `min(bonus_per_step * (combo - 1), max_bonus)`;
any serve that is not perfect, or a lost customer, sets `combo = 0`.

### scripts/shop.gd
```
static func serve(queue, day, stack) -> Dictionary      # scores, takes payment, clears the board
static func mood(res, patty_results) -> String          # perfect, happy, burnt, raw, close, wrong
static func reason(res, patty_results, patties_ordered) -> String  # why the price was cut, or ""
static func close_day(day, save_data, leftovers, save_path := "") -> Dictionary
```

### scripts/save.gd
```
static var default_path := "user://save.json"      # used when path is ""
static func load_game(path := "") -> Dictionary
static func save_game(data: Dictionary, path := "") -> bool
static func defaults() -> Dictionary   # { "version": 1, "day": 1, "rupees": 0, "best_stars": {} }
```
Missing or broken files give `defaults()`; unknown keys are kept; missing keys are filled.
Writes are checked and keep a `.bak` copy, which is loaded if the main file is broken.

## New art (CC0, original SVG, recorded in CREDITS.md)
Layers 512 wide like `cheese.svg`: `onion.svg` (red onion rings), `sauce.svg` (a ketchup
and mustard drizzle). UI: `tray_bin.svg` (a steel ingredient bin, 160x120), `star.svg`
and `star_empty.svg` (128x128), `crown.svg` (VIP, 128x96), `head_c.svg`, `head_d.svg`
(match `head_a/b.svg`), `bell.svg` (serve bell, 128x128), `bin.svg` (dustbin, 128x128).
