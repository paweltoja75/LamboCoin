extends RefCounted
# Drzewa i budynki przy autostradzie (styl zależny od miasta). Wydzielone z Main.gd.
const Logic = preload("res://lane_logic.gd")
const Models = preload("res://models.gd")
const Props = preload("res://props.gd")
const BuildingModels = preload("res://building_models.gd")


# Daleko za mgłą drobiazgi nie są rysowane (odległość od kamery).
static func set_visibility_range(node: Node, dist: float):
	for c in node.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).visibility_range_end = dist


static func make_tree(rng: RandomNumberGenerator, town: Dictionary, side: int, z: float, shoulder: float) -> Node3D:
	var paved = Logic.LANE_WIDTH * Logic.LANE_COUNT + 1.2 + shoulder * 2.0
	var tree = Node3D.new()
	tree.position = Vector3(side * rng.randf_range(paved * 0.5 + 2.5, paved * 0.5 + 6.0), 0, z + rng.randf_range(-2, 2))
	var sc = rng.randf_range(0.8, 1.3)
	tree.scale = Vector3(sc, sc, sc)
	var kind = town["trees"]
	if kind == "mixed":
		kind = "pine" if rng.randf() < 0.5 else "round"
	var trunk = Models.material(Color(0.3, 0.2, 12.0 / 100.0), 0.0, 0.9)
	match kind:
		"palm":
			tree.add_child(Models.instance(Models.cylinder(0.14, 5.0, 6), Models.material(Color(0.5, 0.38, 0.22), 0.0, 0.9), Vector3(0, 2.5, 0)))
			var leaf = Models.material(Color(0.2, 0.5, 0.15), 0.0, 0.8)
			for k in range(6):
				var frond = Models.instance(Models.box(Vector3(0.35, 0.06, 2.4)), leaf, Vector3(0, 5.0, 0))
				frond.rotation = Vector3(-0.5, k * TAU / 6.0, 0)
				frond.position += Vector3(sin(k * TAU / 6.0), -0.3, cos(k * TAU / 6.0)) * 0.9
				tree.add_child(frond)
		"pine":
			var crown = CylinderMesh.new()
			crown.top_radius = 0.0
			crown.bottom_radius = 1.4
			crown.height = 4.2
			crown.radial_segments = 8
			tree.add_child(Models.instance(Models.cylinder(0.16, 1.6, 6), trunk, Vector3(0, 0.8, 0)))
			tree.add_child(Models.instance(crown, Models.material(Color(0.14, 0.32, 0.14), 0.0, 0.9), Vector3(0, 3.4, 0)))
		_:
			var ball = SphereMesh.new()
			ball.radius = 1.6
			ball.height = 3.0
			ball.radial_segments = 8
			ball.rings = 4
			var c = Color(1.0, 0.65, 0.8) if kind == "sakura" else Color(0.24, 0.42, 0.16)
			tree.add_child(Models.instance(Models.cylinder(0.16, 1.6, 6), trunk, Vector3(0, 0.8, 0)))
			tree.add_child(Models.instance(ball, Models.material(c, 0.0, 0.9), Vector3(0, 2.9, 0)))
	set_visibility_range(tree, 120.0)
	return tree


static func make_building(rng: RandomNumberGenerator, town: Dictionary, side: int, z: float) -> Node3D:
	var t = town
	var signs = t["signs"]
	var text = signs[rng.randi_range(0, signs.size() - 1)] if rng.randf() < 0.3 else ""
	var neons = t["neons"]
	var neon = neons[rng.randi_range(0, neons.size() - 1)]
	var types = t["types"]
	var key = types[rng.randi_range(0, types.size() - 1)]
	var b: Node3D
	if BuildingModels.exists(key):
		# Budynek z Blendera (prawdziwe okna, gzymsy, balkony, dachy)
		b = BuildingModels.make(key, t["walls"][rng.randi_range(0, t["walls"].size() - 1)], neon)
		b.rotation.y = PI * 0.5 if rng.randf() < 0.5 else 0.0
		if text != "":
			b.add_child(Props.roof_sign(text, neon, Props.mesh_top(b) , -b.rotation.y - side * 0.4))
	else:
		b = Models.building(rng, t["walls"], neon, text, t["height"].x, t["height"].y)
	b.position = Vector3(side * rng.randf_range(17.0, 21.0), 0, z + rng.randf_range(-1.5, 1.5))
	return b
