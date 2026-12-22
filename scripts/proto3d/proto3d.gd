extends Node3D
## 3D prototype: the grill and one burger, with a fixed camera. It uses the
## real cooking and stacking rules (patty.gd, stack.gd); everything seen here
## is built in code (meshes.gd), with a flat 2D layer on top for text.

const Balance := preload("res://scripts/balance.gd")
const Patty := preload("res://scripts/patty.gd")
const Stack := preload("res://scripts/stack.gd")
const Meshes := preload("res://scripts/proto3d/meshes.gd")
const PATTY_SHADER := preload("res://scripts/proto3d/patty.gdshader")

const FOOD := 0.8                          # world radius of a burger
const PLATE := Vector3(0, 0.0, -1.55)
const GRILL := Vector3(0, 0.0, 2.35)
const SLOT_X := 0.98
const TRAY_Z := 0.25
const TRAY := ["cheese", "tomato", "lettuce", "onion", "sauce", "bun_top"]
## How much each layer raises the next one, for a burger of radius 1.
const THICK := {"bun_bottom": 0.27, "patty": 0.25, "cheese": 0.05, "tomato": 0.09,
		"lettuce": 0.10, "onion": 0.08, "sauce": 0.05, "bun_top": 0.66}

var slots: Array = [null, null]            # {rules: Patty, node, mat, turned, busy, steam, sparks}
var stack = Stack.new()
var burger: Node3D                         # holds the layer nodes; spins when finished
var height := 0.0                          # top of the burger, in burger units
var busy := 0                              # pieces still in the air
var serving := false
var cam: Camera3D
var hud: Control
var fire: OmniLight3D
var ember_mat: StandardMaterial3D
var mats := {}
var meshes := {}
var light_meshes := {}                     # simpler copies for the trays
var batch := {}                            # material -> SurfaceTool, for scenery that never moves
var flats := {}
var clock := 0.0
var font: Font
var max_step := Balance.num("timing.max_frame_step")


func _ready() -> void:
	font = ThemeDB.fallback_font
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_build_materials()
	_build_world()
	_new_burger()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	layer.add_child(hud)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()


# ---------- building the scene ----------

func _build_materials() -> void:
	# Name -> [roughness, specular, metallic]. Colours come from the meshes.
	var looks := {"bread": [0.62, 0.4, 0.0], "cheese": [0.35, 0.5, 0.0], "veg": [0.32, 0.55, 0.0],
			"leaf": [0.5, 0.4, 0.0], "sauce": [0.12, 0.7, 0.0], "china": [0.15, 0.6, 0.0]}
	for id in looks:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = looks[id][0]
		m.metallic_specular = looks[id][1]
		mats[id] = m
	meshes = _food_meshes()
	Meshes.detail = 0.4
	light_meshes = _food_meshes()
	Meshes.detail = 1.0


func _food_meshes() -> Dictionary:
	return {"bun_bottom": Meshes.bun_bottom(), "patty": Meshes.patty(), "cheese": Meshes.cheese(),
			"tomato": Meshes.tomato_slice(), "lettuce": Meshes.lettuce(), "sauce": Meshes.sauce(),
			"bun_top": Meshes.bun_top(), "onion_big": Meshes.onion_ring(0.4), "onion_small": Meshes.onion_ring(0.24)}


func _flat(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var key := [col, rough, metal]
	if flats.has(key):
		return flats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	flats[key] = m
	return m


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var b := BoxMesh.new()
	b.size = size
	_still(b, mat, Transform3D(Basis.IDENTITY, pos))


## Adds a shape that never moves. All shapes of one material become one draw call.
func _still(mesh: Mesh, mat: Material, at: Transform3D) -> void:
	if not batch.has(mat):
		batch[mat] = SurfaceTool.new()
		batch[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
	batch[mat].append_from(mesh, 0, at)


func _finish_still() -> void:
	for mat in batch:
		_mesh(batch[mat].commit(), mat, Vector3.ZERO, self)
	batch.clear()


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_world() -> void:
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH   # taller phones see more, never less
	cam.fov = 28.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 8.3, 7.7), Vector3(0, 0.0, -0.55))

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8fd3ea")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dfe6f5")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# One sun with shadows, plus a small orange light from the coals.
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.light_energy = 0.42      # this renderer adds the sun in screen colours, so it looks strong
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 18.0
	add_child(sun)
	fire = OmniLight3D.new()
	fire.light_color = Color("ff7a2a")
	fire.omni_range = 2.6
	fire.position = GRILL + Vector3(0, 0.35, 0)
	add_child(fire)

	# Counter: wooden planks, with a red cart front under the grill.
	var woods := [_flat(Color("c98a4b"), 0.55), _flat(Color("bd7d40"), 0.55), _flat(Color("d3965a"), 0.55)]
	for i in 6:
		_box(Vector3(9, 0.3, 0.68), Vector3(0, -0.15, -3.0 + i * 0.7), woods[i % 3])
	_box(Vector3(9, 0.34, 0.12), Vector3(0, -0.15, -3.42), _flat(Color("e7ebee"), 0.25, 0.15))
	_box(Vector3(9, 0.3, 6), Vector3(0, -0.32, 3.7), _flat(Color("b01826"), 0.5))
	for i in 9:                                # the painted cart front below the grill
		_box(Vector3(0.5, 0.3, 3), Vector3((i - 4) * 1.0, -0.31, 5.6), _flat(Color("ffc914"), 0.5))
	_build_street()
	_build_awning()
	_mesh(Meshes.plate(), mats.china, PLATE, self).scale = Vector3.ONE * FOOD
	_build_trays()
	_build_grill()
	_finish_still()


func _build_awning() -> void:
	for i in 14:
		var col := Color("d7263d") if i % 2 == 0 else Color("fff6e6")
		var strip := BoxMesh.new()
		strip.size = Vector3(0.6, 0.05, 1.5)
		_still(strip, _flat(col, 0.7), Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3((i - 6.5) * 0.6, 2.4, -5.3)))
		var flap := CylinderMesh.new()
		flap.top_radius = 0.3
		flap.bottom_radius = 0.3
		flap.height = 0.05
		flap.radial_segments = 16
		flap.rings = 0
		_still(flap, _flat(col, 0.7), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3((i - 6.5) * 0.6, 2.02, -4.62)))


func _build_street() -> void:
	_box(Vector3(30, 0.2, 14), Vector3(0, -3.0, -10), _flat(Color("9aa1a6"), 0.9))
	_box(Vector3(30, 0.3, 2.2), Vector3(0, -2.9, -9.9), _flat(Color("d9cfc0"), 0.9))    # pavement
	for i in 7:
		_box(Vector3(1.1, 0.02, 0.18), Vector3((i - 3) * 2.0, -2.88, -6.6), _flat(Color("f7f3e8"), 0.9))
	var cols := ["e8a87c", "f2c879", "7fb8bf", "e27d60", "c9ada7"]
	for i in 5:
		var h := 4.0 + float((i * 7) % 4) * 0.8
		var x := (i - 2) * 2.7
		_box(Vector3(2.6, h, 2), Vector3(x, -3.0 + h * 0.5, -12), _flat(Color(cols[i]), 0.9))
		for w in 4:
			_box(Vector3(0.55, 0.7, 0.1), Vector3(x - 0.6 + (w % 2) * 1.2, -3.0 + h - 0.9 - floorf(w / 2.0) * 1.3, -10.98),
					_flat(Color("fdf3d8"), 0.3))


func _build_trays() -> void:
	var steel := _flat(Color("b9c3c9"), 0.3, 0.15)
	var dark := _flat(Color("8b969c"), 0.4, 0.15)
	for i in TRAY.size():
		var c := _tray_pos(i)
		_box(Vector3(0.68, 0.04, 0.8), c + Vector3(0, 0.02, 0), dark)
		for s in [-1, 1]:
			_box(Vector3(0.04, 0.26, 0.84), c + Vector3(s * 0.33, 0.13, 0), steel)
			_box(Vector3(0.70, 0.26, 0.04), c + Vector3(0, 0.13, s * 0.4), steel)
		for j in 3:
			var piece := _make_piece(TRAY[i], light_meshes)
			var at := Transform3D(Basis.from_euler(Vector3(0.15, j * 0.9, 0.0)).scaled(Vector3.ONE * 0.265),
					c + Vector3(0, 0.07 + j * 0.05, (j - 1) * 0.07 - 0.02))
			for part in piece.get_children():
				if part is MeshInstance3D:
					_still(part.mesh, part.material_override, at * part.transform)
				elif j == 2:                    # only the front bun shows its seeds
					piece.remove_child(part)
					part.transform = at
					add_child(part)
			piece.free()


func _build_grill() -> void:
	var steel := _flat(Color("b4bec5"), 0.28, 0.15)
	var iron := _flat(Color("4a4e52"), 0.45, 0.6)
	var g := GRILL
	_box(Vector3(4.1, 0.05, 2.4), g + Vector3(0, -0.12, 0), _flat(Color("1c1614"), 0.9))
	for s in [-1, 1]:
		_box(Vector3(0.16, 0.4, 2.7), g + Vector3(s * 2.07, 0.03, 0), steel)
		_box(Vector3(4.3, 0.4, 0.16), g + Vector3(0, 0.03, s * 1.27), steel)
	# Glowing coals.
	ember_mat = _flat(Color("3a0d05"), 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color("ff4a12")
	var coal := SphereMesh.new()
	coal.radius = 0.14
	coal.height = 0.2
	coal.radial_segments = 7
	coal.rings = 3
	_multi(coal, ember_mat, 70, func(i):
		var nudge := Vector3(sin(i * 12.9) * 0.08, 0.0, sin(i * 7.3) * 0.12)
		return Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * (0.9 + 0.35 * sin(i * 5.1))),
				g + Vector3(-1.85 + (i % 14) * 0.285, -0.07, -1.05 + floorf(i / 14.0) * 0.52) + nudge))
	var bar := CylinderMesh.new()
	bar.top_radius = 0.035
	bar.bottom_radius = 0.035
	bar.height = 2.45
	bar.radial_segments = 8
	bar.rings = 0
	_multi(bar, iron, 15, func(i):
		return Transform3D(Basis(Vector3.RIGHT, PI / 2), g + Vector3(-1.89 + i * 0.27, 0.1, 0)))


func _multi(mesh: Mesh, mat: Material, count: int, place: Callable, parent: Node3D = self) -> void:
	# Many copies in one draw call.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, place.call(i))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	parent.add_child(node)


## One burger piece of radius 1, sitting on y = 0.
func _make_piece(id: String, from := meshes) -> Node3D:
	var root := Node3D.new()
	match id:
		"tomato":
			for i in 3:
				var a := TAU * i / 3.0
				var s := _mesh(from.tomato, mats.veg, Vector3(cos(a) * 0.48, 0.0, sin(a) * 0.48), root)
				s.rotation = Vector3(0.04, a, 0.03)
		"onion":
			for i in 5:
				var a := TAU * i / 5.0
				_mesh(from.onion_big if i % 2 == 0 else from.onion_small, mats.veg,
						Vector3(cos(a) * 0.5, 0.012 * i, sin(a) * 0.5), root)
		"bun_top":
			_mesh(from.bun_top, mats.bread, Vector3.ZERO, root)
			var seed_mesh := SphereMesh.new()
			seed_mesh.radius = 1.0
			seed_mesh.height = 2.0
			seed_mesh.radial_segments = 6
			seed_mesh.rings = 3
			var spots := Meshes.seed_spots()
			_multi(seed_mesh, _flat(Color("fff1cf"), 0.5), spots.size(), func(i): return spots[i], root)
		_:
			var look := {"bun_bottom": "bread", "cheese": "cheese", "lettuce": "leaf", "sauce": "sauce"}
			_mesh(from[id], mats[look[id]], Vector3.ZERO, root)
	return root


# ---------- places ----------

func _tray_pos(i: int) -> Vector3:
	return Vector3((i - 2.5) * 0.72, 0.0, TRAY_Z)


func _slot_pos(i: int) -> Vector3:
	return GRILL + Vector3(SLOT_X * (i * 2 - 1), 0.14, 0)


## What a tap at a screen position hits: ["slot", i], ["tray", i], ["burger", 0] or [].
func _hit(screen: Vector2) -> Array:
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	var p := from - dir * (from.y - 0.2) / dir.y     # where the finger meets the counter
	for i in 2:
		var c := _slot_pos(i)
		if Vector2(p.x - c.x, p.z - c.z).length() < FOOD * 1.25:
			return ["slot", i]
	if absf(p.z - TRAY_Z) < 0.55:
		return ["tray", clampi(roundi(p.x / 0.72 + 2.5), 0, TRAY.size() - 1)]
	if absf(p.x) < 1.4 and p.z < TRAY_Z - 0.55:
		return ["burger", 0]
	return []


# ---------- play ----------

func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var hit := _hit(mb.position)
	if hit.is_empty() or serving:
		return
	match hit[0]:
		"slot":
			_tap_slot(hit[1])
		"tray":
			_tap_tray(hit[1])
		"burger":
			if stack.is_closed() and busy == 0:
				_serve()


func _new_burger() -> void:
	stack.clear()
	burger = Node3D.new()
	burger.position = PLATE + Vector3(0, 0.07 * FOOD, 0)
	burger.scale = Vector3.ONE * FOOD
	add_child(burger)
	burger.add_child(_make_piece("bun_bottom"))
	height = THICK.bun_bottom
	serving = false


func _tap_slot(i: int) -> void:
	var s = slots[i]
	if s == null:
		_place_patty(i)
	elif s.busy:
		return
	elif s.rules.is_burnt():
		slots[i] = null
		_puff(s.node.position, Color(0.15, 0.13, 0.12, 0.8), 18)
		s.node.queue_free()
	elif s.rules.wants_flip():
		_flip(s)
	elif s.rules.ready_to_serve() and stack.add("patty", s.rules.result()):
		slots[i] = null
		s.steam.emitting = false
		s.sparks.emitting = false
		_fly(s.node, "patty")
	else:
		var tw := create_tween()             # not yet: a little shake
		for dx in [0.06, -0.06, 0.03, 0.0]:
			tw.tween_property(s.node, "position:x", _slot_pos(i).x + dx, 0.05)


func _place_patty(i: int) -> void:
	var node := Node3D.new()
	node.scale = Vector3.ONE * FOOD
	node.position = _slot_pos(i) + Vector3(0, 1.4, 0)
	add_child(node)
	var mat := ShaderMaterial.new()
	mat.shader = PATTY_SHADER
	# The mesh hangs from its middle, so a flip turns it on the spot.
	_mesh(meshes.patty, mat, Vector3(0, -0.14, 0), node)
	var s := {"rules": Patty.new(), "node": node, "mat": mat, "turned": false, "busy": true,
			"steam": _particles(node, Color(1, 1, 1, 0.45), 10, 1.5, 0.45, false),
			"sparks": _particles(node, Color(1.0, 0.7, 0.25, 1.0), 8, 0.45, 0.05, true)}
	slots[i] = s
	var tw := create_tween()
	tw.tween_property(node, "position:y", _rest_y(), 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_squash(tw, node)
	tw.tween_callback(func():
		s.busy = false
		s.steam.emitting = true
		s.sparks.emitting = true)


func _rest_y() -> float:
	return GRILL.y + 0.135 + 0.14 * FOOD


func _flip(s: Dictionary) -> void:
	s.busy = true
	var tw := create_tween()
	tw.tween_property(s.node, "position:y", _rest_y() + 1.3, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(s.node, "rotation:x", -PI, 0.44)
	tw.parallel().tween_property(s.node, "position:y", _rest_y(), 0.2).set_delay(0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_squash(tw, s.node)
	tw.tween_callback(func(): s.busy = false)
	s.rules.flip()
	s.turned = true


func _squash(tw: Tween, node: Node3D) -> void:
	tw.tween_property(node, "scale", Vector3(1.08, 0.78, 1.08) * FOOD, 0.06)
	tw.tween_property(node, "scale", Vector3.ONE * FOOD, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _tap_tray(i: int) -> void:
	var id: String = TRAY[i]
	if not stack.add(id):
		return
	var piece := _make_piece(id)
	piece.position = _tray_pos(i) + Vector3(0, 0.3, 0)
	piece.scale = Vector3.ONE * 0.27
	add_child(piece)
	_fly(piece, id)


## Sends a piece through the air onto the top of the burger.
func _fly(piece: Node3D, id: String) -> void:
	busy += 1
	var lift := 0.14 if id == "patty" else 0.0      # a patty's origin is its middle
	var target := Vector3(0, height + lift, 0)
	height += THICK[id]
	piece.reparent(burger)
	var from := piece.position
	var tw := create_tween()
	tw.tween_method(func(t: float):
		piece.position = from.lerp(target, t) + Vector3(0, sin(t * PI) * 1.3, 0), 0.0, 1.0, 0.34)
	tw.parallel().tween_property(piece, "scale", Vector3.ONE, 0.3)
	tw.tween_property(piece, "scale", Vector3(1.07, 0.75, 1.07), 0.06)
	tw.tween_property(piece, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): busy -= 1)


func _serve() -> void:
	serving = true
	_puff(burger.position + Vector3(0, 0.8, 0), Color(1.0, 0.85, 0.3, 1.0), 26)
	var old := burger
	var tw := create_tween()
	tw.tween_property(old, "position", old.position + Vector3(0, 1.2, 0), 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(old, "position", old.position + Vector3(0, 0.6, -7), 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		old.queue_free()
		_new_burger())


func _process(real_delta: float) -> void:
	var delta := minf(real_delta, max_step)
	clock += delta
	for s in slots:
		if s == null:
			continue
		if not s.busy:
			s.rules.tick(delta)
		# A turned patty's own underside is what faces up.
		s.mat.set_shader_parameter("up_done", s.rules.bottom if s.turned else s.rules.top)
		s.mat.set_shader_parameter("down_done", s.rules.top if s.turned else s.rules.bottom)
		var late: bool = s.rules.bottom >= Patty.PERFECT_LIMIT
		s.steam.color = Color(0.2, 0.18, 0.17, 0.5) if late else Color(1, 1, 1, 0.45)
	var flicker := 0.85 + 0.1 * sin(clock * 7.0) + 0.05 * sin(clock * 17.0)
	fire.light_energy = 0.7 * flicker
	ember_mat.emission_energy_multiplier = 0.6 * flicker
	if stack.is_closed() and busy == 0:
		burger.rotation.y += delta * 0.9
	hud.queue_redraw()


# ---------- effects ----------

var _soft: GradientTexture2D


func _particle_mat() -> StandardMaterial3D:
	if _soft == null:
		_soft = GradientTexture2D.new()
		_soft.gradient = Gradient.new()
		_soft.gradient.set_color(0, Color.WHITE)
		_soft.gradient.set_color(1, Color(1, 1, 1, 0))
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _soft
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return m


func _particles(parent: Node3D, col: Color, amount: int, life: float, size: float, spray: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	q.material = _particle_mat()
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = amount
	p.lifetime = life
	p.preprocess = life                     # else unborn particles show as a dark dot at first
	p.color = col
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3.UP
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_height = 0.05
	p.emission_ring_radius = FOOD * (1.0 if spray else 0.7)
	p.emission_ring_inner_radius = FOOD * (0.9 if spray else 0.0)
	p.spread = 40.0 if spray else 12.0
	p.gravity = Vector3(0, -5, 0) if spray else Vector3(0, 0.3, 0)
	p.initial_velocity_min = 1.0 if spray else 0.4
	p.initial_velocity_max = 2.0 if spray else 0.8
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	parent.add_child(p)
	return p


func _puff(pos: Vector3, col: Color, amount: int) -> void:
	var p := _particles(self, col, amount, 0.7, 0.22, false)
	p.position = pos
	p.spread = 180.0
	p.one_shot = true
	p.preprocess = 0.0
	p.explosiveness = 1.0
	p.initial_velocity_max = 2.4
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


# ---------- flat text layer ----------

func _hint() -> String:
	if stack.is_closed():
		return "Tap the burger to serve it"
	if stack.patties() > 0:
		return "Add toppings, then the top bun"
	for s in slots:
		if s != null and s.rules.ready_to_serve():
			return "Tap the cooked patty to add it"
	for s in slots:
		if s != null and s.rules.wants_flip():
			return "Tap the patty to flip it"
	for s in slots:
		if s != null and not s.rules.is_burnt():
			return "Sizzling... wait for the green zone"
	return "Tap the grill to cook a patty"


func _label(center: Vector2, text: String, size: int, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := center - Vector2(w * 0.5, -size * 0.35)
	hud.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color(0.12, 0.08, 0.06, 0.9))
	hud.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw_hud() -> void:
	var w := hud.size.x
	_label(Vector2(w * 0.5, 60), "BURGER ZONE 3D TEST", 38, Color.WHITE)
	_label(Vector2(w * 0.5, 106), "%d FPS" % Engine.get_frames_per_second(), 26, Color("ffd54a"))
	_label(Vector2(w * 0.5, cam.unproject_position(Vector3(0, 0, TRAY_Z - 0.72)).y), _hint(), 28, Color.WHITE)
	for i in 2:
		var c := cam.unproject_position(_slot_pos(i))
		var s = slots[i]
		if s == null:
			_label(c, "+ patty", 32, Color(1, 1, 1, 0.85))
			continue
		var bar := Rect2(c.x - 110, cam.unproject_position(_slot_pos(i) + Vector3(0, 0, -FOOD - 0.28)).y - 9, 220, 18)
		hud.draw_rect(bar.grow(4), Color(0.1, 0.08, 0.07, 0.85))
		var px := bar.size.x / Patty.BURNT
		var from := 0.0
		for zone in [[Patty.COOKED, Color("ffc914")], [Patty.PERFECT_LIMIT, Color("80c242")], [Patty.BURNT, Color("d7263d")]]:
			hud.draw_rect(Rect2(bar.position + Vector2(from * px, 0), Vector2((zone[0] - from) * px, bar.size.y)), zone[1])
			from = zone[0]
		var at := clampf(s.rules.bottom, 0.0, Patty.BURNT) * px
		hud.draw_rect(Rect2(bar.position + Vector2(at, 0), Vector2(bar.size.x - at, bar.size.y)), Color(0, 0, 0, 0.5))
		hud.draw_rect(Rect2(bar.position + Vector2(at - 3, -6), Vector2(6, bar.size.y + 12)), Color.WHITE)
		var text := ""
		var col := Color("ffc914")
		if s.rules.is_burnt():
			text = "BURNT! Tap to bin"
			col = Color("ff7a6a")
		elif s.rules.wants_flip():
			text = "FLIP!"
		elif s.rules.ready_to_serve():
			text = "READY!"
			col = Color("a5e65a")
		if text != "" and not s.busy:
			_label(cam.unproject_position(_slot_pos(i) + Vector3(0, 0, FOOD + 0.2)), text, 32, col)
