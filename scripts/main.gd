extends Node2D
## Stage 1 playable scene: a street burger cart seen from the cook's side.
## A customer orders at the counter, patties cook on the grill, and each
## served patty is built into a full burger on the board and handed over.
## Art lives in res://art (all original SVG, CC0, see CREDITS.md).

const Patty := preload("res://scripts/patty.gd")
const Fx := preload("res://scripts/fx.gd")

const GRILL_SLOTS := 2          # the cart grill; later stages raise this to 4

const TEX_STREET := preload("res://art/street.svg")
const TEX_AWNING := preload("res://art/awning.svg")
const TEX_COUNTER := preload("res://art/counter.svg")
const TEX_BOARD := preload("res://art/board.svg")
const TEX_GRILL := preload("res://art/grill.svg")
const TEX_PATTY_RAW := preload("res://art/patty_raw.svg")
const TEX_PATTY_COOKED := preload("res://art/patty_cooked.svg")
const TEX_PATTY_BURNT := preload("res://art/patty_burnt.svg")
const TEX_BUN_TOP := preload("res://art/bun_top.svg")
const TEX_BUN_BOTTOM := preload("res://art/bun_bottom.svg")
const TEX_PATTY_SIDE := preload("res://art/patty_side.svg")
const TEX_CHEESE := preload("res://art/cheese.svg")
const TEX_LETTUCE := preload("res://art/lettuce.svg")
const TEX_TOMATO := preload("res://art/tomato.svg")
const TEX_BURGER_ICON := preload("res://art/burger_icon.svg")
const TEX_BODY := preload("res://art/customer_body.svg")
const TEX_HEADS := [preload("res://art/head_a.svg"), preload("res://art/head_b.svg")]

const COL_RED := Color(0.84, 0.15, 0.24)
const COL_DARK_RED := Color(0.62, 0.08, 0.14)
const COL_MUSTARD := Color(1.0, 0.79, 0.08)
const COL_PICKLE := Color(0.50, 0.76, 0.26)
const COL_INK := Color(0.16, 0.11, 0.09)
const COL_RAW := Color(0.90, 0.50, 0.55)
const COL_COOKED := Color(0.48, 0.27, 0.14)
const COL_BURNT := Color(0.10, 0.07, 0.05)
const SHIRTS := [Color(0.10, 0.60, 0.62), Color(1.0, 0.79, 0.08), Color(0.50, 0.76, 0.26),
		Color(0.45, 0.40, 0.85), Color(0.95, 0.50, 0.30)]

# Burger layers from the bottom: texture, sink below the current top, step up.
# Sizes are in the art's own units (layers are 512 wide).
const LAYERS := [
	["bun_bottom", 0.0, 80.0],
	["patty", 12.0, 78.0],
	["cheese", 58.0, 20.0],
	["tomato", 26.0, 30.0],
	["lettuce", 30.0, 28.0],
	["bun_top", 34.0, 0.0],
]
const LAYER_DELAY := 0.13       # seconds between layers dropping onto the board
const HANDOVER_TIME := 0.45     # seconds for the burger to slide to the customer

var slots: Array = []
var flip_anim: Array = []
var spark_timer: Array = []
var steam: Array = []
var smoke: Array = []
var sparks: Array = []

var rupees := 0
var served := 0
var binned := 0
var clock := 0.0
var font: Font

# Burger being built on the board.
var building := false
var build_t := 0.0
var build_result := 0

# Customer at the counter.
var cust_head := 0
var cust_shirt := Color.WHITE
var cust_enter := 0.0           # 0 = off screen left, 1 = at the counter
var cust_leaving := false
var cust_leave_t := 0.0
var cust_line := ""
var cust_line_t := 0.0

# Floating "+Rs" text.
var floaters: Array = []


func _ready() -> void:
	font = ThemeDB.fallback_font
	randomize()
	slots.resize(GRILL_SLOTS)
	flip_anim.resize(GRILL_SLOTS)
	spark_timer.resize(GRILL_SLOTS)
	for i in GRILL_SLOTS:
		flip_anim[i] = 0.0
		spark_timer[i] = randf_range(0.3, 0.9)
		var st := Fx.make_steam()
		var sm := Fx.make_smoke()
		var sp := Fx.make_sparks()
		add_child(st)
		add_child(sm)
		add_child(sp)
		steam.append(st)
		smoke.append(sm)
		sparks.append(sp)
	_new_customer()


func _process(delta: float) -> void:
	clock += delta
	var r := _patty_radius()
	var centers := _slot_centers()
	for i in GRILL_SLOTS:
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
		if spark_timer[i] <= 0.0 and not p.is_burnt():
			sparks[i].restart()
			spark_timer[i] = randf_range(0.35, 1.1)
	_update_build(delta)
	_update_customer(delta)
	for f in floaters:
		f.t += delta
	floaters = floaters.filter(func(f): return f.t < 1.2)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos: Vector2 = make_input_local(mb).position
	var r := _patty_radius()
	var centers := _slot_centers()
	for i in GRILL_SLOTS:
		if pos.distance_to(centers[i]) <= r * 1.35:
			_tap_slot(i)
			get_viewport().set_input_as_handled()
			return


func _tap_slot(i: int) -> void:
	var c: Vector2 = _slot_centers()[i]
	var p = slots[i]
	if p == null:
		slots[i] = Patty.new()
		add_child(Fx.burst_sizzle(c, _patty_radius()))
		return
	if p.is_burnt():
		slots[i] = null
		binned += 1
		add_child(Fx.burst_smoke(c, _patty_radius()))
		_say("Burnt, into the bin!")
		return
	if not p.flipped:
		p.flip()
		flip_anim[i] = 0.25
		add_child(Fx.burst_sizzle(c, _patty_radius()))
		return
	if building:
		_finish_build()
	var res: int = p.result()
	slots[i] = null
	add_child(Fx.burst_sizzle(c, _patty_radius()))
	building = true
	build_t = 0.0
	build_result = res


# ---------- burger building and the customer ----------

func _build_total_time() -> float:
	return LAYER_DELAY * LAYERS.size() + 0.25 + HANDOVER_TIME


func _update_build(delta: float) -> void:
	if not building:
		return
	build_t += delta
	if build_t >= _build_total_time():
		_finish_build()


func _finish_build() -> void:
	building = false
	served += 1
	var pay := Patty.payout(build_result)
	rupees += pay
	var target := _customer_mouth()
	add_child(Fx.burst_sparkle(target, build_result == Patty.Result.PERFECT))
	floaters.append({"t": 0.0, "pos": target + Vector2(60, -40), "text": "+Rs %d" % pay})
	match build_result:
		Patty.Result.PERFECT:
			_say("Perfect! Wah!")
		Patty.Result.GOOD:
			_say("Tasty, thanks!")
		Patty.Result.RAW:
			_say("Hmm, a bit raw...")
		_:
			_say("Thanks")
	cust_leaving = true
	cust_leave_t = 0.0


func _new_customer() -> void:
	cust_head = randi() % TEX_HEADS.size()
	cust_shirt = SHIRTS[randi() % SHIRTS.size()]
	cust_enter = 0.0
	cust_leaving = false
	cust_line = ""


func _say(line: String) -> void:
	cust_line = line
	cust_line_t = 1.4


func _update_customer(delta: float) -> void:
	cust_line_t = maxf(cust_line_t - delta, 0.0)
	if cust_leaving:
		cust_leave_t += delta
		if cust_leave_t > 1.3:
			_new_customer()
	else:
		cust_enter = minf(cust_enter + delta * 1.6, 1.0)


# ---------- layout ----------

func _size() -> Vector2:
	return get_viewport_rect().size


func _counter_top() -> float:
	return _size().y * 0.40


func _grill_rect() -> Rect2:
	var s := _size()
	var top := s.y * 0.60
	return Rect2(Vector2(18, top), Vector2(s.x - 36, s.y - top - 26))


func _patty_radius() -> float:
	var g := _grill_rect()
	return minf(g.size.x / (GRILL_SLOTS * 2.5), g.size.y * 0.30)


func _slot_centers() -> Array:
	var g := _grill_rect()
	var out := []
	for i in GRILL_SLOTS:
		var x := g.position.x + g.size.x * (i + 0.5) / GRILL_SLOTS
		out.append(Vector2(x, g.position.y + g.size.y * 0.56))
	return out


func _board_center() -> Vector2:
	var s := _size()
	return Vector2(s.x * 0.5, _counter_top() + (s.y * 0.60 - _counter_top()) * 0.62)


func _customer_pos() -> Vector2:
	# Bottom centre of the customer, standing behind the counter.
	var s := _size()
	var x := lerpf(-s.x * 0.25, s.x * 0.28, _ease_out(cust_enter))
	if cust_leaving and cust_leave_t > 0.6:
		x += (cust_leave_t - 0.6) * s.x * 1.4
	return Vector2(x, _counter_top() + 6)


func _customer_mouth() -> Vector2:
	var p := _customer_pos()
	return p + Vector2(0, -_size().y * 0.12)


# ---------- drawing ----------

func _draw() -> void:
	var s := _size()
	_draw_street(s)
	_draw_customer(s)
	_draw_counter(s)
	_draw_cart(s)
	_draw_grill()
	_draw_burger_on_board()
	_draw_awning_and_hud(s)
	_draw_floaters()


func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)


func _tex_w(tex: Texture2D, rect_w: float, top_left: Vector2, col := Color.WHITE) -> void:
	# Draws a texture at a given width, keeping its aspect ratio.
	var h := rect_w * tex.get_height() / tex.get_width()
	draw_texture_rect(tex, Rect2(top_left, Vector2(rect_w, h)), false, col)


func _text(pos: Vector2, text: String, size: int, col: Color, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT, outline := 0, outline_col := COL_INK) -> void:
	if outline > 0:
		draw_string_outline(font, pos, text, align, width, size, outline, outline_col)
	draw_string(font, pos, text, align, width, size, col)


func _panel(rect: Rect2, bg: Color, border: Color, radius := 18, border_w := 4) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	draw_style_box(sb, rect)


func _draw_street(s: Vector2) -> void:
	var h := s.x * TEX_STREET.get_height() / TEX_STREET.get_width()
	var top := _counter_top() + 20 - h
	draw_rect(Rect2(0, 0, s.x, maxf(top, 0) + 2), Color(0.50, 0.82, 0.90))
	_tex_w(TEX_STREET, s.x, Vector2(0, top))


func _draw_customer(s: Vector2) -> void:
	var base := _customer_pos()
	var h := s.y * 0.20
	var bob := sin(clock * 3.0) * 3.0
	var alpha := 1.0
	var body_w := h * 0.95
	var head_w := h * 0.62
	var body_h := body_w * TEX_BODY.get_height() / TEX_BODY.get_width()
	var body_top := base.y - body_h
	_tex_w(TEX_BODY, body_w, Vector2(base.x - body_w * 0.5, body_top + bob), Color(cust_shirt, alpha))
	var head: Texture2D = TEX_HEADS[cust_head]
	var head_h := head_w * head.get_height() / head.get_width()
	var happy_hop := 0.0
	if cust_leaving and cust_leave_t < 0.6:
		happy_hop = -absf(sin(cust_leave_t * 10.0)) * 14.0
	_tex_w(head, head_w, Vector2(base.x - head_w * 0.5, body_top - head_h * 0.78 + bob + happy_hop), Color(1, 1, 1, alpha))
	if cust_enter >= 1.0 and not cust_leaving and cust_line_t <= 0.0:
		_draw_order_bubble(Vector2(base.x + body_w * 0.45, body_top - head_h * 0.75))
	if cust_line_t > 0.0 and cust_line != "":
		var a := clampf(cust_line_t / 0.4, 0.0, 1.0)
		var w := 260.0
		var r := Rect2(base.x + body_w * 0.45, body_top - head_h * 0.75, w, 56)
		r.position.x = minf(r.position.x, s.x - w - 12)
		_panel(r, Color(1, 1, 1, 0.95 * a), Color(COL_INK, a), 22, 3)
		_text(r.position + Vector2(0, 38), cust_line, 26, Color(COL_INK, a), w, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_order_bubble(at: Vector2) -> void:
	var s := _size()
	var w := minf(270.0, s.x - at.x - 12)
	var r := Rect2(at, Vector2(w, 118))
	_panel(r, Color.WHITE, COL_INK, 22, 3)
	draw_colored_polygon(PackedVector2Array([at + Vector2(10, 90), at + Vector2(-22, 112), at + Vector2(34, 100)]), Color.WHITE)
	var icon := 84.0
	draw_texture_rect(TEX_BURGER_ICON, Rect2(at + Vector2(12, 17), Vector2(icon, icon)), false)
	_text(at + Vector2(icon + 18, 50), "1 Burger", 28, COL_INK)
	_text(at + Vector2(icon + 18, 86), "please!", 24, Color(COL_INK, 0.7))


func _draw_counter(s: Vector2) -> void:
	var top := _counter_top()
	var h := s.y * 0.60 - top + 10
	draw_texture_rect(TEX_COUNTER, Rect2(0, top, s.x, h), false)
	var bc := _board_center()
	var bw := s.x * 0.62
	var bh := bw * TEX_BOARD.get_height() / TEX_BOARD.get_width()
	draw_texture_rect(TEX_BOARD, Rect2(bc - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh)), false)
	var hint := "Tap the grill to cook a patty"
	for p in slots:
		if p != null:
			hint = "Flip when the edge browns, then serve"
			break
	_text(Vector2(0, s.y * 0.60 - 14), hint, 24, Color(COL_INK, 0.75), s.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_cart(s: Vector2) -> void:
	var top := s.y * 0.60 - 8
	draw_rect(Rect2(0, top, s.x, s.y - top), COL_DARK_RED)
	draw_rect(Rect2(0, top, s.x, 10), Color(0.85, 0.88, 0.9))
	for i in range(0, int(s.x), 60):
		draw_rect(Rect2(i, s.y - 18, 30, 18), COL_RED)


func _draw_grill() -> void:
	var g := _grill_rect()
	draw_texture_rect(TEX_GRILL, g, false)
	var glow := 0.10 + 0.05 * sin(clock * 2.0)
	draw_rect(g.grow(-30), Color(1.0, 0.45, 0.1, glow))
	var r := _patty_radius()
	var centers := _slot_centers()
	for i in GRILL_SLOTS:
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
	# Shadow, then the edge (the side on the grill), then the side facing up.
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
	var bar := Rect2(c.x - r, c.y - r - 40, r * 2, 18)
	_panel(bar.grow(3), Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.6), 10, 2)
	var px := bar.size.x / Patty.BURNT
	draw_rect(Rect2(bar.position.x + Patty.COOKED * px, bar.position.y,
			(Patty.PERFECT_LIMIT - Patty.COOKED) * px, bar.size.y), Color(COL_PICKLE, 0.85))
	var fill := clampf(p.bottom / Patty.BURNT, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), Color(COL_MUSTARD, 0.9))
	var label := ""
	var col := Color.WHITE
	if p.is_burnt():
		label = "BURNT! Tap to bin"
		col = Color(1.0, 0.4, 0.35)
	elif p.wants_flip():
		label = "FLIP!"
		col = COL_MUSTARD
	elif p.ready_to_serve():
		label = "SERVE!"
		col = COL_PICKLE
	if label != "":
		var pulse := 0.8 + 0.2 * sin(clock * 10.0)
		var size := int(38 * (1.0 + 0.06 * sin(clock * 10.0)))
		_text(Vector2(c.x - r * 1.4, c.y + r + 50), label, size, Color(col, pulse), r * 2.8,
				HORIZONTAL_ALIGNMENT_CENTER, 8, Color(0, 0, 0, 0.8 * pulse))


func _draw_burger_on_board() -> void:
	var bc := _board_center()
	var w := _size().x * 0.40
	var k := w / 512.0
	var base := bc + Vector2(0, 10)
	var shown := 1
	var drop_offset := []
	var hand := 0.0
	if building:
		var settle := LAYER_DELAY * LAYERS.size() + 0.25
		shown = LAYERS.size()
		for li in LAYERS.size():
			var start := (li - 1) * LAYER_DELAY
			if li == 0:
				drop_offset.append(0.0)
				continue
			if build_t < start:
				shown = mini(shown, li)
			var d := clampf((build_t - start) / LAYER_DELAY, 0.0, 1.0)
			drop_offset.append((1.0 - _ease_out(d)) * -140.0)
		hand = clampf((build_t - settle) / HANDOVER_TIME, 0.0, 1.0)
	else:
		drop_offset.append(0.0)
	# Hand-over: slide and shrink toward the customer.
	var target := _customer_mouth() + Vector2(0, 40)
	var e := _ease_out(hand)
	var pos := base.lerp(target, e)
	var sc := lerpf(1.0, 0.55, e)
	_draw_burger(pos, w * sc, shown, drop_offset, k * sc)


func _draw_burger(base: Vector2, w: float, shown: int, drop_offset: Array, k: float) -> void:
	var y := base.y
	for li in shown:
		var layer: Array = LAYERS[li]
		var tex := _layer_tex(layer[0])
		var h := w * tex.get_height() / tex.get_width()
		var bottom: float = y + float(layer[1]) * k
		var off: float = drop_offset[li] if li < drop_offset.size() else 0.0
		var col := Color.WHITE
		if layer[0] == "patty" and build_result == Patty.Result.RAW:
			col = Color(1.0, 0.72, 0.72)
		draw_texture_rect(tex, Rect2(base.x - w * 0.5, bottom - h + off, w, h), false, col)
		y -= float(layer[2]) * k


func _layer_tex(name: String) -> Texture2D:
	match name:
		"bun_bottom":
			return TEX_BUN_BOTTOM
		"patty":
			return TEX_PATTY_SIDE
		"cheese":
			return TEX_CHEESE
		"lettuce":
			return TEX_LETTUCE
		"tomato":
			return TEX_TOMATO
		_:
			return TEX_BUN_TOP


func _draw_awning_and_hud(s: Vector2) -> void:
	var aw_h := s.x * TEX_AWNING.get_height() / TEX_AWNING.get_width()
	draw_texture_rect(TEX_AWNING, Rect2(0, 0, s.x, aw_h), false)
	if binned > 0:
		_text(Vector2(12, _counter_top() + 104), "Binned %d" % binned, 22, Color(COL_INK, 0.7))
	# Sign board on the awning.
	var board_sign := Rect2(s.x * 0.5 - 190, 26, 380, 70)
	_panel(board_sign, COL_RED, COL_MUSTARD, 20, 6)
	_text(Vector2(board_sign.position.x, board_sign.position.y + 50), "BURGER ZONE", 42, Color.WHITE, board_sign.size.x,
			HORIZONTAL_ALIGNMENT_CENTER, 8, COL_DARK_RED)
	# Rupees and counts sit on the corners of the counter.
	var y := _counter_top() + 26
	var badge := Rect2(s.x - 176, y, 164, 52)
	_panel(badge, Color(0, 0, 0, 0.6), COL_MUSTARD, 26, 3)
	draw_circle(badge.position + Vector2(28, 26), 17, COL_MUSTARD)
	draw_circle(badge.position + Vector2(28, 26), 11, Color(1.0, 0.88, 0.4))
	_text(badge.position + Vector2(52, 37), "Rs %d" % rupees, 28, Color.WHITE)
	var stats := Rect2(12, y, 150, 52)
	_panel(stats, Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.5), 26, 2)
	_text(stats.position + Vector2(0, 35), "Served %d" % served, 24, Color.WHITE,
			stats.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_floaters() -> void:
	for f in floaters:
		var a := 1.0 - clampf(f.t / 1.2, 0.0, 1.0)
		var p: Vector2 = f.pos + Vector2(0, -f.t * 80.0)
		_text(p, f.text, 40, Color(COL_MUSTARD, a), -1, HORIZONTAL_ALIGNMENT_LEFT, 8, Color(0, 0, 0, 0.8 * a))


func _doneness_color(d: float) -> Color:
	if d < Patty.COOKED:
		return COL_RAW.lerp(COL_COOKED, d / Patty.COOKED)
	return COL_COOKED.lerp(COL_BURNT, clampf(d - Patty.COOKED, 0.0, 1.0))
