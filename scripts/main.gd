extends Node2D
## Stage 1 placeholder: a cart grill with two patties.
## Everything is drawn with simple shapes so final art can replace it later.

const Patty := preload("res://scripts/patty.gd")

const GRILL_SLOTS := 2          # the cart grill; later stages raise this to 4

const COL_BG := Color(0.98, 0.93, 0.82)
const COL_RED := Color(0.84, 0.15, 0.24)
const COL_MUSTARD := Color(1.0, 0.79, 0.08)
const COL_PICKLE := Color(0.50, 0.72, 0.0)
const COL_TEAL := Color(0.10, 0.60, 0.62)
const COL_INK := Color(0.16, 0.11, 0.09)
const COL_GRILL := Color(0.20, 0.20, 0.22)
const COL_GRILL_LINE := Color(0.32, 0.32, 0.35)
const COL_RAW := Color(0.93, 0.55, 0.60)
const COL_COOKED := Color(0.55, 0.30, 0.15)
const COL_BURNT := Color(0.12, 0.08, 0.06)
const COL_BUN := Color(0.96, 0.64, 0.35)

var slots: Array = []
var rupees := 0
var served := 0
var binned := 0
var feedback := ""
var feedback_color := COL_INK
var feedback_time := 0.0
var clock := 0.0
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	slots.resize(GRILL_SLOTS)


func _process(delta: float) -> void:
	clock += delta
	for p in slots:
		if p != null:
			p.tick(delta)
	feedback_time = maxf(feedback_time - delta, 0.0)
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
	var p = slots[i]
	if p == null:
		slots[i] = Patty.new()
		return
	if p.is_burnt():
		slots[i] = null
		binned += 1
		_show_feedback("Burnt, into the bin", COL_RED)
		return
	if not p.flipped:
		p.flip()
		return
	var res: int = p.result()
	slots[i] = null
	served += 1
	rupees += Patty.payout(res)
	var col := COL_PICKLE if res == Patty.Result.PERFECT else COL_INK
	_show_feedback("%s  +Rs %d" % [Patty.result_name(res), Patty.payout(res)], col)


func _show_feedback(text: String, col: Color) -> void:
	feedback = text
	feedback_color = col
	feedback_time = 1.6


# ---------- layout ----------

func _size() -> Vector2:
	return get_viewport_rect().size


func _grill_rect() -> Rect2:
	var s := _size()
	var top := s.y * 0.56
	return Rect2(Vector2(30, top), Vector2(s.x - 60, s.y - top - 40))


func _patty_radius() -> float:
	var g := _grill_rect()
	return minf(g.size.x / (GRILL_SLOTS * 2.6), g.size.y * 0.28)


func _slot_centers() -> Array:
	var g := _grill_rect()
	var out := []
	for i in GRILL_SLOTS:
		var x := g.position.x + g.size.x * (i + 0.5) / GRILL_SLOTS
		out.append(Vector2(x, g.position.y + g.size.y * 0.55))
	return out


# ---------- drawing ----------

func _draw() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), COL_BG)
	_draw_header(s)
	_draw_tickets(s)
	_draw_plate(s)
	_draw_grill()


func _text(y: float, text: String, size: int, col: Color) -> void:
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, _size().x, size, col)


func _draw_header(s: Vector2) -> void:
	draw_rect(Rect2(0, 0, s.x, 110), COL_RED)
	draw_string(font, Vector2(30, 72), "BURGER ZONE", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color.WHITE)
	draw_string(font, Vector2(0, 72), "Rs %d" % rupees, HORIZONTAL_ALIGNMENT_RIGHT, s.x - 30, 40, COL_MUSTARD)


func _draw_tickets(s: Vector2) -> void:
	var y := 130.0
	var h := s.y * 0.14
	var w := (s.x - 80) / 3.0
	var names := ["Classic", "Cheese", "Aloo tikki"]
	for i in 3:
		var x := 20 + i * (w + 20)
		draw_rect(Rect2(x, y, w, h), Color.WHITE)
		draw_rect(Rect2(x, y, w, 10), COL_TEAL)
		draw_string(font, Vector2(x, y + h * 0.55), names[i], HORIZONTAL_ALIGNMENT_CENTER, w, 26, COL_INK)
	_text(y + h + 36, "Orders come in stage 2", 22, Color(COL_INK, 0.5))


func _draw_plate(s: Vector2) -> void:
	var cy := s.y * 0.42
	var cx := s.x * 0.5
	draw_circle(Vector2(cx, cy + 30), s.x * 0.26, Color.WHITE)
	draw_circle(Vector2(cx, cy + 30), s.x * 0.22, Color(0.93, 0.93, 0.93))
	_text(cy - 10, "Served %d   Binned %d" % [served, binned], 28, COL_INK)
	if feedback_time > 0.0:
		var a := clampf(feedback_time / 0.6, 0.0, 1.0)
		_text(cy + 50, feedback, 40, Color(feedback_color, a))
	var hint := "Tap the grill to add a patty"
	for p in slots:
		if p != null:
			hint = "Flip when the edge turns brown, then serve"
			break
	_text(s.y * 0.54, hint, 24, Color(COL_INK, 0.7))


func _draw_grill() -> void:
	var g := _grill_rect()
	draw_rect(g, COL_GRILL)
	var lines := 9
	for i in range(1, lines):
		var y := g.position.y + g.size.y * i / lines
		draw_line(Vector2(g.position.x + 10, y), Vector2(g.end.x - 10, y), COL_GRILL_LINE, 4)
	var r := _patty_radius()
	var centers := _slot_centers()
	for i in GRILL_SLOTS:
		var c: Vector2 = centers[i]
		var p = slots[i]
		if p == null:
			draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.25), 4)
			draw_string(font, Vector2(c.x - r, c.y + 10), "+ patty", HORIZONTAL_ALIGNMENT_CENTER, r * 2, 28, Color(1, 1, 1, 0.5))
			continue
		_draw_patty(p, c, r)


func _draw_patty(p, c: Vector2, r: float) -> void:
	var jitter := Vector2(sin(clock * 37.0 + c.x), cos(clock * 41.0 + c.x)) * 1.5
	var pc := c + jitter
	# The ring shows the side on the grill, the middle shows the side facing up.
	draw_circle(pc, r, _doneness_color(p.bottom))
	draw_circle(pc, r * 0.72, _doneness_color(p.top))
	# Doneness bar for the side on the grill: green zone is perfect.
	var bar := Rect2(c.x - r, c.y - r - 44, r * 2, 16)
	draw_rect(bar, Color(0, 0, 0, 0.5))
	var px := bar.size.x / (Patty.BURNT)
	draw_rect(Rect2(bar.position.x + Patty.COOKED * px, bar.position.y,
			(Patty.PERFECT_LIMIT - Patty.COOKED) * px, bar.size.y), Color(COL_PICKLE, 0.8))
	var fill := clampf(p.bottom / Patty.BURNT, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), Color(COL_MUSTARD, 0.9))
	var label := ""
	var col := Color.WHITE
	if p.is_burnt():
		label = "BURNT"
		col = COL_RED
	elif p.wants_flip():
		label = "FLIP!"
		col = COL_MUSTARD
	elif p.ready_to_serve():
		label = "SERVE"
		col = COL_PICKLE
	if label != "":
		var pulse := 0.75 + 0.25 * sin(clock * 10.0)
		draw_string(font, Vector2(c.x - r, c.y + r + 52), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2, 36, Color(col, pulse))


func _doneness_color(d: float) -> Color:
	if d < Patty.COOKED:
		return COL_RAW.lerp(COL_COOKED, d / Patty.COOKED)
	return COL_COOKED.lerp(COL_BURNT, clampf(d - Patty.COOKED, 0.0, 1.0))
