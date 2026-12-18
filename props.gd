extends RefCounted
# Rekwizyty na drodze i przy niej, budowane w kodzie: bariery, pachołki, znaki,
# bramki, piesi, neony na dachach. Wydzielone z Main.gd (czyste funkcje bez stanu gry).
const Logic = preload("res://lane_logic.gd")
const Models = preload("res://models.gd")


# Najwyższy punkt wszystkich siatek węzła (w jego układzie, bez obrotu).
static func mesh_top(node: Node3D) -> float:
	var top = 0.0
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi = c as MeshInstance3D
		if mi.mesh:
			var t = mi.transform
			var p = mi.get_parent()
			while p != node and p is Node3D:
				t = (p as Node3D).transform * t
				p = p.get_parent()
			top = maxf(top, (t * mi.mesh.get_aabb()).end.y)
	return top if top > 0.0 else 20.0


static var _sign_back: StandardMaterial3D

# Neon na dachu: ciemna tablica na dwóch słupkach + świecący napis, zwrócony w stronę drogi.
static func roof_sign(text: String, neon: Color, top: float, yaw: float) -> Node3D:
	if _sign_back == null:
		_sign_back = StandardMaterial3D.new()
		_sign_back.albedo_color = Color(0.06, 0.06, 0.08)
		_sign_back.roughness = 0.6
	var root = Node3D.new()
	root.position.y = top
	root.rotation.y = yaw
	var w = text.length() * 1.25 + 2.0
	var back = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(w, 3.0, 0.3)
	back.mesh = box
	back.material_override = _sign_back
	back.position.y = 3.2
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(back)
	for x in [-w * 0.35, w * 0.35]:
		var post = MeshInstance3D.new()
		var pm = BoxMesh.new()
		pm.size = Vector3(0.25, 1.8, 0.25)
		post.mesh = pm
		post.material_override = _sign_back
		post.position = Vector3(x, 0.9, 0)
		root.add_child(post)
	var board = Label3D.new()
	board.text = text
	board.pixel_size = 0.018
	board.font_size = 110
	board.outline_size = 0
	board.modulate = neon * 1.6
	board.position = Vector3(0, 3.2, 0.17)
	root.add_child(board)
	return root


# Bariera drogowa w biało-czerwone pasy ("czerwona świeca")
static func make_barrier() -> Node3D:
	var node = Node3D.new()
	var s = Logic.BARRIER_SIZE
	var red = Models.material(Color(0.9, 0.1, 0.12), 0.0, 0.5, 0.6)
	var white = Models.material(Color(0.95, 0.95, 0.95), 0.0, 0.5, 0.3)
	var stripe_w = s.x / 5.0
	for i in range(5):
		var mat = red if i % 2 == 0 else white
		node.add_child(Models.instance(Models.box(Vector3(stripe_w, 0.35, s.z * 0.5)), mat, Vector3(-s.x * 0.5 + stripe_w * (i + 0.5), s.y - 0.2, 0)))
	var leg = Models.material(Color(0.2, 0.2, 0.22), 0.6, 0.4)
	for side in [-1, 1]:
		node.add_child(Models.instance(Models.box(Vector3(0.12, s.y, 0.5)), leg, Vector3(side * (s.x * 0.5 - 0.2), s.y * 0.5, 0)))
	node.add_child(Models.instance(Models.box(Vector3(0.2, 0.2, 0.2)), Models.material(Color(1, 0.6, 0), 0.0, 0.5, 4.0), Vector3(0, s.y + 0.1, 0)))
	return node


static func make_cone() -> Node3D:
	var n = Node3D.new()
	var orange = Models.material(Color(1.0, 0.42, 0.05), 0.0, 0.6, 0.4)
	var white = Models.material(Color(0.95, 0.95, 0.95), 0.0, 0.5, 0.6)
	var cone = CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.24
	cone.height = 0.75
	cone.radial_segments = 10
	n.add_child(Models.instance(cone, orange, Vector3(0, 0.42, 0)))
	n.add_child(Models.instance(Models.cylinder(0.17, 0.1, 10), white, Vector3(0, 0.5, 0)))
	n.add_child(Models.instance(Models.box(Vector3(0.55, 0.05, 0.55)), Models.material(Color(0.1, 0.1, 0.1), 0.0, 0.8), Vector3(0, 0.025, 0)))
	n.scale = Vector3.ONE * 1.3
	return n


static func make_works_sign() -> Node3D:
	var n = Node3D.new()
	var yellow = Models.material(Color(1.0, 0.75, 0.05), 0.0, 0.5, 0.8)
	var dark = Models.material(Color(0.15, 0.15, 0.17), 0.5, 0.5)
	n.add_child(Models.instance(Models.box(Vector3(1.5, 1.1, 0.08)), yellow, Vector3(0, 1.5, 0)))
	for side in [-1, 1]:
		n.add_child(Models.instance(Models.box(Vector3(0.08, 1.0, 0.08)), dark, Vector3(side * 0.6, 0.5, 0)))
	var l = Label3D.new()
	n.scale = Vector3.ONE * 1.5
	l.text = "ROBOTY\n>>>"
	l.font_size = 64
	l.pixel_size = 0.008
	l.modulate = Color(0.05, 0.05, 0.05)
	l.outline_size = 0
	l.position = Vector3(0, 1.5, 0.05)
	n.add_child(l)
	# migające światło ostrzegawcze
	n.add_child(Models.instance(Models.box(Vector3(0.2, 0.2, 0.2)), Models.material(Color(1, 0.6, 0), 0.0, 0.5, 4.0), Vector3(0, 2.15, 0)))
	return n


# Brama z daszkiem nad całą drogą; nad otwartym pasem zielone światło, nad zamkniętymi czerwone.
static func make_toll_gantry(open_lane: int) -> Node3D:
	var n = Node3D.new()
	var grey = Models.material(Color(0.75, 0.77, 0.8), 0.6, 0.4)
	var roof_w = Logic.LANE_WIDTH * Logic.LANE_COUNT + 2.0
	# węzeł stoi na środku otwartego pasa; daszek nad całą drogą
	var cx = -Logic.lane_x(open_lane)
	n.add_child(Models.instance(Models.box(Vector3(roof_w, 0.5, 3.0)), grey, Vector3(cx, 5.2, 0)))
	for i in [0, Logic.LANE_COUNT]:
		var x = cx + Logic.lane_x(0) - Logic.LANE_WIDTH * 0.5 + i * Logic.LANE_WIDTH + (-0.6 if i == 0 else 0.6)
		n.add_child(Models.instance(Models.box(Vector3(0.5, 5.0, 1.2)), grey, Vector3(x, 2.5, 0)))
	for lane in range(Logic.LANE_COUNT):
		var col = Color(0.1, 1.0, 0.3) if lane == open_lane else Color(1.0, 0.1, 0.1)
		n.add_child(Models.instance(Models.box(Vector3(0.7, 0.4, 0.1)), Models.material(col, 0.0, 0.5, 4.0),
			Vector3(cx + Logic.lane_x(lane), 4.7, 1.55)))
	var l = Label3D.new()
	l.text = "BRAMKI  ₿"
	l.font_size = 96
	l.pixel_size = 0.012
	l.modulate = Color(1.0, 0.85, 0.2)
	l.position = Vector3(cx, 5.2, 1.55)
	n.add_child(l)
	return n


# Szlaban zamkniętej bramki (biało-czerwony), można go przeskoczyć jak barierę.
static func make_toll_arm() -> Node3D:
	var n = Node3D.new()
	var red = Models.material(Color(0.9, 0.1, 0.12), 0.0, 0.5, 0.6)
	var white = Models.material(Color(0.95, 0.95, 0.95), 0.0, 0.5, 0.3)
	for i in range(6):
		n.add_child(Models.instance(Models.box(Vector3(0.45, 0.14, 0.14)), red if i % 2 == 0 else white, Vector3(-1.2 + i * 0.45 + 0.1, 0.75, 0)))
	n.add_child(Models.instance(Models.box(Vector3(0.3, 0.9, 0.3)), Models.material(Color(0.2, 0.2, 0.22), 0.5, 0.5), Vector3(-1.35, 0.45, 0)))
	return n


# Pieszy w dresie: tułów, głowa, dwie nogi (machają w biegu).
static func make_person(rng: RandomNumberGenerator) -> Node3D:
	var n = Node3D.new()
	var suits = [Color(0.9, 0.2, 0.5), Color(0.2, 0.5, 1.0), Color(1.0, 0.8, 0.1), Color(0.3, 0.85, 0.4)]
	var suit = Models.material(suits[rng.randi_range(0, suits.size() - 1)], 0.0, 0.7)
	var skin = Models.material(Color(0.95, 0.75, 0.6), 0.0, 0.8)
	var dark = Models.material(Color(0.15, 0.15, 0.2), 0.0, 0.8)
	var body = CapsuleMesh.new()
	body.radius = 0.22
	body.height = 0.8
	n.add_child(Models.instance(body, suit, Vector3(0, 1.25, 0)))
	var head = SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	n.add_child(Models.instance(head, skin, Vector3(0, 1.78, 0)))
	var legs = []
	for side in [-1, 1]:
		var hip = Node3D.new()
		hip.position = Vector3(side * 0.1, 0.88, 0)
		hip.set_meta("dir", side)
		hip.add_child(Models.instance(Models.box(Vector3(0.13, 0.85, 0.15)), dark, Vector3(0, -0.42, 0)))
		n.add_child(hip)
		legs.append(hip)
	for side in [-1, 1]:
		n.add_child(Models.instance(Models.box(Vector3(0.1, 0.55, 0.1)), suit, Vector3(side * 0.28, 1.2, 0)))
	n.set_meta("legs", legs)
	return n
