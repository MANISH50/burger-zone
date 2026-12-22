extends RefCounted
## Food and tableware for the 3D prototype, built in code: every shape is a
## profile spun around the Y axis, with an optional bend. Original work, CC0.
## Colours are stored per vertex, so no textures are needed.
## A burger is 1.0 in radius; each piece sits on y = 0.

const SEGMENTS := 40

## 1.0 for the burger being built; lower gives lighter shapes for the trays.
static var detail := 1.0


## Spins `profile` (x = radius, y = height, listed bottom to top) around Y.
## shape.call(pos, angle) -> Vector3 may bend it; paint.call(pos, t) -> Color
## colours it, where t runs from 0 to 1 along the profile.
static func lathe(profile: Array, paint: Callable, shape := Callable(), segments := SEGMENTS) -> ArrayMesh:
	segments = maxi(int(segments * detail), 10)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := profile.size()
	for v in rows:
		for u in segments:
			var a := TAU * u / segments
			var p := Vector3(profile[v].x * cos(a), profile[v].y, profile[v].x * sin(a))
			if shape.is_valid():
				p = shape.call(p, a)
			st.set_color(paint.call(p, float(v) / (rows - 1)))
			st.add_vertex(p)
	for v in rows - 1:
		for u in segments:
			var u2 := (u + 1) % segments
			for i in [v * segments + u, v * segments + u2, (v + 1) * segments + u,
					v * segments + u2, (v + 1) * segments + u2, (v + 1) * segments + u]:
				st.add_index(i)
	st.generate_normals()
	return st.commit()


## A flat puck with rounded edges.
static func _puck(r: float, h: float, bevel: float, inner := 5) -> Array:
	var out: Array = []
	for i in inner:
		out.append(Vector2((r - bevel) * i / inner, 0.0))
	for i in 7:
		var a := -PI / 2 + PI * i / 6.0
		out.append(Vector2(r - bevel + cos(a) * bevel, h * 0.5 + sin(a) * h * 0.5))
	for i in range(inner - 1, -1, -1):
		out.append(Vector2((r - bevel) * i / inner, h))
	return out


static func _noise(freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = freq
	return n


static func bun_bottom() -> ArrayMesh:
	var crumb := Color("f6dfae")
	var crust := Color("d98b3a")
	return lathe(_puck(1.0, 0.3, 0.14), func(p, t):
		return crumb if t > 0.72 else crust.lerp(Color("b86a24"), clampf(1.0 - p.y / 0.2, 0.0, 1.0) * 0.6))


static func bun_top() -> ArrayMesh:
	var profile: Array = []
	for i in 5:
		profile.append(Vector2(0.92 * i / 5.0, 0.0))
	for i in 17:
		var a := -0.25 + (PI / 2 + 0.25) * i / 16.0
		profile.append(Vector2(cos(a) * 1.03, 0.14 + sin(a) * 0.52))
	profile[-1] = Vector2(0.0, 0.66)
	return lathe(profile, func(p, t):
		if t < 0.2:
			return Color("f6dfae")
		return Color("e8a24c").lerp(Color("b5601f"), smoothstep(0.1, 0.62, p.y)))


## Where the sesame seeds sit on the top bun.
static func seed_spots(count := 46) -> Array:
	var out: Array = []
	for i in count:
		# A sunflower spiral spreads them evenly over the dome.
		var r := 0.74 * sqrt((i + 0.5) / count)
		var a := i * 2.39996
		var y := 0.14 + 0.52 * sqrt(1.0 - pow(r / 1.03, 2.0))
		var n := Vector3(cos(a) * r / 1.06, (y - 0.14) / 0.27, sin(a) * r / 1.06).normalized()
		var side := n.cross(Vector3(sin(a * 3.0), 0.1, cos(a * 3.0))).normalized()
		var basis := Basis(side * 0.075, n * 0.025, side.cross(n) * 0.042)
		out.append(Transform3D(basis, Vector3(cos(a) * r, y, sin(a) * r)))
	return out


## Bumpy minced meat; patty.gdshader does the colour.
static func patty() -> ArrayMesh:
	var n := _noise(2.6)
	var bump := func(p: Vector3, _a: float) -> Vector3:
		var k: float = n.get_noise_3dv(p * 1.4)
		return Vector3(p.x * (1.0 + k * 0.07), p.y + k * 0.05 * (1.0 if p.y > 0.13 else -1.0), p.z * (1.0 + k * 0.07))
	return lathe(_puck(1.02, 0.28, 0.12, 9), func(_p, _t): return Color.WHITE, bump, 48)


## A square slice whose corners droop over the edge of the patty.
static func cheese() -> ArrayMesh:
	var melt := func(p: Vector3, a: float) -> Vector3:
		var sq := 0.88 / maxf(absf(cos(a)), absf(sin(a)))
		p.x *= sq
		p.z *= sq
		var over := maxf(Vector2(p.x, p.z).length() - 0.9, 0.0)
		p.y -= over * 1.0 + over * over * 0.6
		return p
	var profile: Array = []
	for i in 9:
		profile.append(Vector2(i / 8.0, 0.0))
	for i in range(8, -1, -1):
		profile.append(Vector2(i / 8.0, 0.05))
	return lathe(profile, func(_p, t): return Color("ffc21f") if t > 0.5 else Color("e8a010"), melt, 48)


static func tomato_slice() -> ArrayMesh:
	return lathe(_puck(0.46, 0.09, 0.04, 6), func(p, _t):
		var r := Vector2(p.x, p.z).length() / 0.46
		var a := atan2(p.z, p.x)
		var seedy := r > 0.3 and r < 0.75 and sin(a * 5.0) > 0.1
		if r > 0.88:
			return Color("c81e1e")
		return Color("f59a5a") if seedy else Color("e8402f"))


static func lettuce() -> ArrayMesh:
	var ruffle := func(p: Vector3, a: float) -> Vector3:
		var r := Vector2(p.x, p.z).length()
		var edge := smoothstep(0.55, 1.15, r)
		var k := 1.0 + 0.06 * sin(a * 5.0) * edge
		return Vector3(p.x * k, p.y + 0.05 + edge * (0.085 * sin(a * 11.0) + 0.04 * sin(a * 17.0 + 1.0) - 0.05), p.z * k)
	var profile: Array = []
	for i in 9:
		profile.append(Vector2(1.17 * i / 8.0, 0.0))
	for i in range(8, -1, -1):
		profile.append(Vector2(1.17 * i / 8.0, 0.025))
	return lathe(profile, func(p, _t):
		return Color("cfe88a").lerp(Color("4fa02c"), smoothstep(0.45, 1.1, Vector2(p.x, p.z).length())), ruffle, 88)


static func onion_ring(r: float) -> ArrayMesh:
	var profile: Array = []
	for i in 9:
		var a := -PI + TAU * i / 8.0
		profile.append(Vector2(r + cos(-a) * 0.055, 0.045 + sin(a) * 0.045))
	return lathe(profile, func(p, _t):
		return Color("8e2f7c") if Vector2(p.x, p.z).length() > r + 0.02 else Color("f3e3f0"), Callable(), 32)


static func sauce() -> ArrayMesh:
	var splat := func(p: Vector3, a: float) -> Vector3:
		var k := 0.84 + 0.10 * sin(a * 5.0) + 0.07 * sin(a * 8.0 + 2.0)
		var q := Vector3(p.x * k, p.y, p.z * k)
		q.y -= maxf(Vector2(q.x, q.z).length() - 0.86, 0.0) * 1.2
		return q
	return lathe(_puck(1.05, 0.06, 0.05, 6), func(_p, _t): return Color("c4161c"), splat, 64)


static func plate() -> ArrayMesh:
	return lathe([Vector2(0, 0), Vector2(0.9, 0), Vector2(1.0, 0.03), Vector2(1.5, 0.16), Vector2(1.55, 0.2),
			Vector2(1.5, 0.21), Vector2(1.1, 0.1), Vector2(1.0, 0.07), Vector2(0.5, 0.06), Vector2(0, 0.06)],
			func(p, _t): return Color("1a9a9c") if Vector2(p.x, p.z).length() > 1.46 else Color("fbfaf5"), Callable(), 56)
