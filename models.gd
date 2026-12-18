extends RefCounted
# Proceduralne modele 3D (bez plików .glb): zaokrąglone karoserie budowane z
# przekrojów ("loft"), koła z felgami, budynki z oknami. Siatki i materiały są
# cache'owane, żeby na telefonie było mało alokacji i mało zmian stanu GPU.

const SEGMENTS = 18 # punktów na obwodzie przekroju

static var _mesh_cache = {}
static var _material_cache = {}


# ---------- Materiały ----------

static func material(color: Color, metallic: float = 0.0, roughness: float = 0.6, emission: float = 0.0) -> StandardMaterial3D:
	var key = "%s|%.2f|%.2f|%.2f" % [color.to_html(), metallic, roughness, emission]
	if _material_cache.has(key):
		return _material_cache[key]
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	_material_cache[key] = mat
	return mat


static func paint(color: Color) -> StandardMaterial3D:
	return material(color, 0.55, 0.28)


static func glass() -> StandardMaterial3D:
	return material(Color(0.04, 0.05, 0.08), 0.6, 0.1)


# ---------- Siatki ----------

# Zaokrąglony "loft": przekroje w kształcie superelipsy rozpięte wzdłuż osi z.
# sections: [[z, szerokość, y_dół, y_góra], ...] od przodu (-z) do tyłu (+z).
# roundness: 2 = elipsa, im więcej tym bardziej "kanciasto-zaokrąglone".
static func loft(key: String, sections: Array, roundness: float = 3.0) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings = []
	for s in sections:
		var ring = []
		var a = s[1] * 0.5
		var b = (s[3] - s[2]) * 0.5
		var cy = (s[2] + s[3]) * 0.5
		for i in range(SEGMENTS):
			var t = TAU * i / SEGMENTS
			var c = cos(t)
			var sn = sin(t)
			var x = a * signf(c) * pow(absf(c), 2.0 / roundness)
			var y = b * signf(sn) * pow(absf(sn), 2.0 / roundness)
			ring.append(Vector3(x, cy + y, s[0]))
		rings.append(ring)

	# Boki
	for r in range(rings.size() - 1):
		for i in range(SEGMENTS):
			var j = (i + 1) % SEGMENTS
			var a0 = rings[r][i]
			var a1 = rings[r][j]
			var b0 = rings[r + 1][i]
			var b1 = rings[r + 1][j]
			_tri(st, a0, b0, a1)
			_tri(st, a1, b0, b1)
	# Dekle z przodu i z tyłu
	var front = rings[0]
	var back = rings[rings.size() - 1]
	var fc = _center(front)
	var bc = _center(back)
	for i in range(SEGMENTS):
		var j = (i + 1) % SEGMENTS
		_tri(st, fc, front[i], front[j])
		_tri(st, bc, back[j], back[i])

	st.index()
	st.generate_normals()
	var mesh = st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3):
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _center(ring: Array) -> Vector3:
	var sum = Vector3.ZERO
	for p in ring:
		sum += p
	return sum / ring.size()


static func cylinder(radius: float, height: float, sides: int = 16) -> CylinderMesh:
	var key = "cyl|%.2f|%.2f|%d" % [radius, height, sides]
	if not _mesh_cache.has(key):
		var m = CylinderMesh.new()
		m.top_radius = radius
		m.bottom_radius = radius
		m.height = height
		m.radial_segments = sides
		m.rings = 1
		_mesh_cache[key] = m
	return _mesh_cache[key]


static func box(size: Vector3) -> BoxMesh:
	var key = "box|%s" % size
	if not _mesh_cache.has(key):
		var m = BoxMesh.new()
		m.size = size
		_mesh_cache[key] = m
	return _mesh_cache[key]


static func instance(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---------- Koła ----------

static func add_wheels(parent: Node3D, half_width: float, axle_z: Array, radius: float = 0.34, rim_color: Color = Color(0.75, 0.75, 0.78)) -> Array:
	var wheels = []
	for z in axle_z:
		for side in [-1, 1]:
			var wheel = Node3D.new()
			wheel.position = Vector3(side * half_width, radius, z)
			wheel.rotation.z = PI / 2
			wheel.add_child(instance(cylinder(radius, 0.3), material(Color(0.04, 0.04, 0.045), 0.0, 0.9)))
			wheel.add_child(instance(cylinder(radius * 0.62, 0.32, 10), material(rim_color, 0.9, 0.25)))
			parent.add_child(wheel)
			wheels.append(wheel)
	return wheels


static func add_tail_lights(parent: Node3D, z: float, y: float, half_spread: float, color: Color = Color(1, 0.08, 0.05)):
	var mat = material(color, 0.0, 0.5, 3.0)
	for side in [-1, 1]:
		parent.add_child(instance(box(Vector3(0.42, 0.09, 0.06)), mat, Vector3(side * half_spread, y, z)))


# ---------- Samochody ----------

# Zielone Lamborghini Huracan: niski klin, szyba jak kropla, dyfuzor i spojler.
static func huracan(color: Color = Color(0.12, 0.85, 0.2)) -> Node3D:
	var car = Node3D.new()
	car.name = "Huracan"
	var body = loft("huracan_body", [
		[-1.95, 1.50, 0.20, 0.42],
		[-1.70, 1.82, 0.16, 0.50],
		[-0.80, 1.92, 0.14, 0.60],
		[0.40, 1.96, 0.14, 0.70],
		[1.50, 1.94, 0.16, 0.74],
		[1.95, 1.80, 0.22, 0.70],
	], 3.2)
	car.add_child(instance(body, paint(color)))
	var cabin = loft("huracan_cabin", [
		[-1.00, 1.10, 0.52, 0.56],
		[-0.40, 1.38, 0.54, 0.98],
		[0.40, 1.40, 0.56, 1.02],
		[1.10, 1.20, 0.60, 0.84],
		[1.45, 0.90, 0.64, 0.70],
	], 2.6)
	car.add_child(instance(cabin, glass()))
	# Dyfuzor, lampy w kształcie "Y", spojler
	car.add_child(instance(box(Vector3(1.5, 0.16, 0.1)), material(Color(0.03, 0.03, 0.03)), Vector3(0, 0.28, 1.93)))
	add_tail_lights(car, 1.96, 0.55, 0.62)
	car.add_child(instance(box(Vector3(1.7, 0.05, 0.28)), paint(color.darkened(0.25)), Vector3(0, 0.78, 1.78)))
	for side in [-1, 1]:
		car.add_child(instance(box(Vector3(0.05, 0.12, 0.2)), material(Color(0.03, 0.03, 0.03)), Vector3(side * 0.6, 0.71, 1.78)))
	add_wheels(car, 0.9, [-1.25, 1.2])
	return car


# Latająca Tesla: gładka biała limuzyna bez skrzydeł. Dym robi Main/Lambo.
static func tesla(color: Color = Color(0.93, 0.94, 0.96)) -> Node3D:
	var car = Node3D.new()
	car.name = "Tesla"
	var body = loft("tesla_body", [
		[-2.0, 1.55, 0.24, 0.50],
		[-1.75, 1.86, 0.20, 0.66],
		[-0.6, 1.94, 0.18, 0.78],
		[0.8, 1.96, 0.18, 0.82],
		[1.75, 1.90, 0.22, 0.80],
		[2.0, 1.70, 0.30, 0.74],
	], 2.8)
	car.add_child(instance(body, paint(color)))
	var cabin = loft("tesla_cabin", [
		[-1.2, 1.20, 0.70, 0.74],
		[-0.5, 1.50, 0.72, 1.22],
		[0.6, 1.52, 0.74, 1.28],
		[1.4, 1.36, 0.76, 1.02],
		[1.8, 1.10, 0.76, 0.82],
	], 2.4)
	car.add_child(instance(cabin, glass()))
	# Pasek świateł przez całą szerokość tyłu
	car.add_child(instance(box(Vector3(1.5, 0.06, 0.06)), material(Color(1, 0.1, 0.08), 0.0, 0.5, 3.0), Vector3(0, 0.68, 2.0)))
	add_wheels(car, 0.92, [-1.3, 1.3], 0.35, Color(0.2, 0.2, 0.22))
	return car


# Auta w ruchu ulicznym: "sedan", "suv", "van", "sport" (nocne, szybkie)
static func traffic_car(kind: String, color: Color) -> Node3D:
	var car = Node3D.new()
	match kind:
		"suv":
			car.add_child(instance(loft("suv_body", [
				[-2.1, 1.80, 0.32, 0.80], [-1.8, 1.98, 0.28, 0.95], [1.8, 2.0, 0.28, 1.0], [2.1, 1.92, 0.32, 0.98],
			], 5.0), paint(color)))
			car.add_child(instance(loft("suv_cabin", [
				[-1.1, 1.60, 0.95, 1.0], [-0.6, 1.78, 0.95, 1.62], [1.8, 1.80, 0.95, 1.66], [2.0, 1.72, 0.95, 1.55],
			], 5.0), glass()))
			add_tail_lights(car, 2.11, 0.85, 0.72)
			add_wheels(car, 0.95, [-1.35, 1.35], 0.4)
		"van":
			car.add_child(instance(loft("van_body", [
				[-2.2, 1.85, 0.35, 1.2], [-1.6, 2.0, 0.32, 2.15], [2.1, 2.0, 0.32, 2.2], [2.2, 1.95, 0.35, 2.15],
			], 6.0), paint(color)))
			car.add_child(instance(box(Vector3(1.7, 0.55, 0.05)), glass(), Vector3(0, 1.55, -1.95)))
			add_tail_lights(car, 2.21, 0.8, 0.75)
			add_wheels(car, 0.95, [-1.4, 1.4], 0.4)
		"sport":
			car.add_child(instance(loft("sport_body", [
				[-2.05, 1.55, 0.16, 0.38], [-1.6, 1.95, 0.13, 0.48], [0.6, 2.0, 0.12, 0.66], [2.05, 1.88, 0.16, 0.62],
			], 3.2), paint(color)))
			car.add_child(instance(loft("sport_cabin", [
				[-0.9, 1.10, 0.46, 0.5], [-0.3, 1.36, 0.48, 0.92], [0.8, 1.30, 0.5, 0.88], [1.4, 0.9, 0.56, 0.64],
			], 2.6), glass()))
			add_tail_lights(car, 2.06, 0.48, 0.66)
			add_wheels(car, 0.95, [-1.3, 1.3], 0.33, Color(0.1, 0.1, 0.1))
			# Neonowe podświetlenie podwozia
			car.add_child(instance(box(Vector3(1.7, 0.03, 3.6)), material(color.lightened(0.3), 0.0, 0.5, 2.5), Vector3(0, 0.08, 0)))
		_: # sedan
			car.add_child(instance(loft("sedan_body", [
				[-2.1, 1.70, 0.28, 0.62], [-1.8, 1.94, 0.24, 0.78], [1.7, 1.96, 0.24, 0.84], [2.1, 1.82, 0.30, 0.80],
			], 3.6), paint(color)))
			car.add_child(instance(loft("sedan_cabin", [
				[-0.9, 1.40, 0.78, 0.82], [-0.4, 1.66, 0.78, 1.32], [0.9, 1.66, 0.8, 1.34], [1.5, 1.50, 0.82, 1.0],
			], 3.0), glass()))
			add_tail_lights(car, 2.11, 0.68, 0.68)
			add_wheels(car, 0.95, [-1.3, 1.3])
	return car


# Kierunkowskaz (dla aut zmieniających pas); widoczność ustawia gra
static func blinker(parent: Node3D, side: int) -> MeshInstance3D:
	var b = instance(box(Vector3(0.22, 0.14, 0.08)), material(Color(1.0, 0.6, 0.0), 0.0, 0.5, 4.0), Vector3(side * 0.95, 0.75, 2.15))
	b.visible = false
	parent.add_child(b)
	return b


# ---------- Miasto ----------

# Tekstury okien generowane raz w pamięci (bez plików).
# lit=false: wygląd w dzień (ściana biała = kolor elewacji, okna ciemne szkło)
# lit=true: maska świecenia w nocy (czarne tło, część okien zapalona)
static func window_texture(lit: bool) -> ImageTexture:
	var key = "win_tex|%s" % lit
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var img = Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.fill(Color.BLACK if lit else Color.WHITE)
	var rng = RandomNumberGenerator.new()
	rng.seed = 42
	for wy in range(4):
		for wx in range(4):
			var r = rng.randf()
			var c: Color
			if lit:
				c = Color(1.0, 0.85, 0.55) * (0.4 + r * 0.6) if r > 0.3 else Color(0.03, 0.04, 0.08)
			else:
				c = Color(0.3, 0.4, 0.55).lerp(Color(0.55, 0.65, 0.8), r)
			img.fill_rect(Rect2i(wx * 16 + 3, wy * 16 + 4, 10, 9), c)
	img.generate_mipmaps()
	var tex = ImageTexture.create_from_image(img)
	_mesh_cache[key] = tex
	return tex


# Materiał elewacji: kolor ściany + okna; okna świecą w nocy (emission).
static func facade(color: Color) -> StandardMaterial3D:
	var key = "facade|" + color.to_html()
	if _material_cache.has(key):
		return _material_cache[key]
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = window_texture(false)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.25, 0.25, 0.25)
	mat.emission_enabled = true
	mat.emission_texture = window_texture(true)
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY # świecą tylko okna
	mat.emission = Color.WHITE
	mat.emission_energy_multiplier = 0.15
	mat.roughness = 0.5
	mat.metallic = 0.3
	_material_cache[key] = mat
	return mat


static func facade_materials() -> Array:
	var result = []
	for key in _material_cache:
		if key.begins_with("facade|"):
			result.append(_material_cache[key])
	return result


static func building(rng: RandomNumberGenerator, palette: Array, neon: Color, sign_text: String = "", min_h: float = 10.0, max_h: float = 34.0) -> Node3D:
	var b = Node3D.new()
	var w = rng.randf_range(5.0, 8.0)
	var d = rng.randf_range(6.0, 10.0)
	var h = rng.randf_range(min_h, max_h)
	var wall = palette[rng.randi_range(0, palette.size() - 1)]
	var mat = facade(wall)
	# Wieża + węższa nadbudówka (uskok jak w wieżowcach)
	b.add_child(instance(box(Vector3(w, h, d)), mat, Vector3(0, h * 0.5, 0)))
	var top_h = rng.randf_range(2.0, 7.0)
	if rng.randf() < 0.65:
		b.add_child(instance(box(Vector3(w * 0.7, top_h, d * 0.7)), mat, Vector3(0, h + top_h * 0.5, 0)))
		h += top_h
	# Neonowy gzyms
	b.add_child(instance(box(Vector3(w + 0.1, 0.25, d + 0.1)), material(neon, 0.0, 0.5, 2.0), Vector3(0, h - 0.3, 0)))
	# Neon na dachu, zwrócony w stronę kamery
	if sign_text != "":
		var board = Label3D.new()
		board.text = sign_text
		board.pixel_size = 0.03
		board.font_size = 96
		board.outline_size = 18
		board.modulate = neon
		board.position = Vector3(0, h + 1.6, d * 0.5 - 0.5)
		b.add_child(board)
	# Antena
	elif rng.randf() < 0.4:
		b.add_child(instance(cylinder(0.08, 4.0, 6), material(Color(0.6, 0.6, 0.65), 0.8, 0.3), Vector3(0, h + 2.0, 0)))
		b.add_child(instance(box(Vector3(0.25, 0.25, 0.25)), material(Color(1, 0.1, 0.1), 0.0, 0.5, 4.0), Vector3(0, h + 4.0, 0)))
	return b


static func street_lamp(side: int) -> Node3D:
	var lamp = Node3D.new()
	var metal = material(Color(0.35, 0.37, 0.4), 0.8, 0.35)
	lamp.add_child(instance(cylinder(0.09, 6.0, 6), metal, Vector3(0, 3.0, 0)))
	lamp.add_child(instance(box(Vector3(1.6, 0.1, 0.18)), metal, Vector3(-side * 0.75, 6.0, 0)))
	var head = instance(box(Vector3(0.6, 0.12, 0.3)), material(Color(1.0, 0.92, 0.7), 0.0, 0.5, 0.2), Vector3(-side * 1.4, 5.92, 0))
	head.name = "Head"
	lamp.add_child(head)
	return lamp
