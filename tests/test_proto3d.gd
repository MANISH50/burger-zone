extends RefCounted
## Checks the code-built 3D food: solid shapes, right size, cheap to draw.

const Meshes := preload("res://scripts/proto3d/meshes.gd")


func run(t) -> bool:
	var all := {"bun_bottom": Meshes.bun_bottom(), "bun_top": Meshes.bun_top(), "patty": Meshes.patty(),
			"cheese": Meshes.cheese(), "tomato": Meshes.tomato_slice(), "lettuce": Meshes.lettuce(),
			"onion": Meshes.onion_ring(0.4), "sauce": Meshes.sauce(), "plate": Meshes.plate()}
	var total := 0
	for id in all:
		var m: ArrayMesh = all[id]
		var arrays := m.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tris: int = arrays[Mesh.ARRAY_INDEX].size() / 3
		total += tris
		var ok := true
		for v in verts:
			ok = ok and v.is_finite() and v.length() < 2.0
		t.check(ok, "3D %s has sane points" % id)
		# The highest point must face up, or the shape is inside out.
		var top := 0
		for i in verts.size():
			if verts[i].y > verts[top].y:
				top = i
		t.check(normals[top].y > 0.2, "3D %s faces outwards" % id)
	t.check(total < 25000, "all food together stays under 25,000 triangles (%d)" % total)
	t.check(Meshes.seed_spots().size() == 46, "the top bun has its sesame seeds")
	return true
