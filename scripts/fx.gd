extends RefCounted
## Particle effects for the grill and the counter, built in code so they need
## no extra art: steam, smoke, grease sparks, puffs and the serve sparkle.

const TEX_SPARKLE := preload("res://art/sparkle.svg")

static var _soft: Texture2D


static func soft() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 64
		t.height = 64
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		_soft = t
	return _soft


static func _fade(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	return g


static func _grow(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = maxf(a, b)
	c.add_point(Vector2(0, a))
	c.add_point(Vector2(1, b))
	return c


static func _additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


## Soft white steam that rises off a cooking patty.
static func make_steam() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 10                  # kept low: big soft quads are costly on budget GPUs
	p.lifetime = 1.6
	p.texture = soft()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 40.0
	p.direction = Vector2(0, -1)
	p.spread = 18.0
	p.gravity = Vector2(0, -40)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 70.0
	p.scale_amount_min = 0.9
	p.scale_amount_max = 1.3
	p.scale_amount_curve = _grow(0.5, 1.4)
	p.color = Color(1, 1, 1, 0.45)
	p.color_ramp = _fade(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	p.emitting = false
	return p


## Grey smoke when a patty is close to burning, dark when it has burnt.
static func make_smoke() -> CPUParticles2D:
	var p := make_steam()
	p.amount = 8
	p.lifetime = 2.0
	p.gravity = Vector2(0, -60)
	p.scale_amount_min = 1.1
	p.scale_amount_max = 1.8
	p.scale_amount_curve = _grow(0.6, 1.6)
	p.color = Color(0.45, 0.45, 0.45, 0.62)
	return p


## A short spit of hot grease sparks; restart() fires one burst.
static func make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 10
	p.lifetime = 0.6
	p.texture = soft()
	p.material = _additive()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 30.0
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.gravity = Vector2(0, 700)
	p.initial_velocity_min = 160.0
	p.initial_velocity_max = 320.0
	p.scale_amount_min = 0.10
	p.scale_amount_max = 0.22
	p.color_ramp = _fade(Color(1.0, 0.85, 0.3, 1), Color(1.0, 0.3, 0.05, 0))
	p.emitting = false
	return p


static func _one_shot(pos: Vector2, p: CPUParticles2D) -> CPUParticles2D:
	p.position = pos
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## A puff of steam and sparks when a patty hits the grill, flips or comes off.
static func burst_sizzle(pos: Vector2, r: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 16
	p.lifetime = 0.9
	p.texture = soft()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r * 0.7
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2(0, -90)
	p.initial_velocity_min = 50.0
	p.initial_velocity_max = 140.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.5
	p.scale_amount_curve = _grow(0.5, 1.6)
	p.color = Color(1, 1, 1, 0.6)
	p.color_ramp = _fade(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	return _one_shot(pos, p)


## A dark cloud of smoke when a burnt patty goes in the bin.
static func burst_smoke(pos: Vector2, r: float) -> CPUParticles2D:
	var p := burst_sizzle(pos, r)
	p.amount = 22
	p.lifetime = 1.6
	p.scale_amount_min = 1.6
	p.scale_amount_max = 2.8
	p.color = Color(0.12, 0.10, 0.09, 0.8)
	return p


## Golden sparkles when a burger is handed over. Bigger for a perfect one.
static func burst_sparkle(pos: Vector2, perfect: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 26 if perfect else 12
	p.lifetime = 0.9
	p.texture = TEX_SPARKLE
	p.material = _additive()
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2(0, 260)
	p.initial_velocity_min = 140.0
	p.initial_velocity_max = 340.0 if perfect else 220.0
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.8
	p.color_ramp = _fade(Color(1.0, 0.85, 0.2, 1), Color(1, 1, 1, 0))
	return _one_shot(pos, p)
