extends RefCounted
# Budynki z assets/buildings/*.glb (robione przez tools/blender/build_buildings.py).
# Materiały z Blendera są podmieniane: Wall = kolor z palety miasta, Sign = neon miasta,
# Glass = szyby z atlasem 4x4 (w nocy świeci część okien), ShopGlass = witryny.

const TYPES = ["office_a", "office_b", "glass_tower", "residential", "tenement", "tenement_flat", "desert_tower", "neo_tower"]

static var _scenes = {}
static var _mats = {}
static var _night_mats = [] # materiały świecące w nocy (szyby, witryny)


static func path(key: String) -> String:
	return "res://assets/buildings/%s.glb" % key


static func exists(key: String) -> bool:
	return ResourceLoader.exists(path(key))


static func make(key: String, wall: Color, neon: Color) -> Node3D:
	if not _scenes.has(key):
		_scenes[key] = load(path(key))
	var node: Node3D = _scenes[key].instantiate()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(mi.mesh.get_surface_count()):
			var base = mi.mesh.surface_get_material(s)
			if base == null:
				continue
			var m = material_for(base.resource_name, wall, neon)
			if m:
				mi.set_surface_override_material(s, m)
	return node


static func material_for(name: String, wall: Color, neon: Color) -> Material:
	match name:
		"Wall":
			return _cached("wall|" + wall.to_html(), func():
				var m = StandardMaterial3D.new()
				m.albedo_color = wall
				m.albedo_texture = _concrete()
				m.uv1_triplanar = true
				m.uv1_scale = Vector3(0.35, 0.35, 0.35)
				m.roughness = 0.85
				return m)
		"Trim":
			return _cached("trim|" + wall.to_html(), func():
				var m = StandardMaterial3D.new()
				m.albedo_color = wall.darkened(0.45) if wall.get_luminance() > 0.35 else wall.lightened(0.35)
				m.roughness = 0.6
				m.metallic = 0.2
				return m)
		"Sign":
			return _cached("sign|" + neon.to_html(), func():
				var m = StandardMaterial3D.new()
				m.albedo_color = neon
				m.emission_enabled = true
				m.emission = neon
				m.emission_energy_multiplier = 2.2
				return m)
		"Glass":
			return _cached("glass", func():
				var m = StandardMaterial3D.new()
				m.albedo_color = Color(0.16, 0.24, 0.34)
				m.metallic = 0.85
				m.roughness = 0.06
				m.emission_enabled = true
				m.emission_texture = _lit_atlas()
				m.emission = Color.WHITE
				m.emission_energy_multiplier = 0.0
				_night_mats.append(m)
				return m)
		"ShopGlass":
			return _cached("shop", func():
				var m = StandardMaterial3D.new()
				m.albedo_color = Color(0.06, 0.08, 0.1)
				m.metallic = 0.7
				m.roughness = 0.1
				m.emission_enabled = true
				m.emission = Color(1.0, 0.85, 0.6)
				m.emission_energy_multiplier = 0.1
				_night_mats.append(m)
				return m)
	return null # Roof i Metal zostają z Blendera


static func _cached(key: String, maker: Callable) -> Material:
	if not _mats.has(key):
		_mats[key] = maker.call()
	return _mats[key]


# Nocne światło w oknach: 0 = dzień, 1 = noc
static func set_night(d: float):
	for m in _night_mats:
		m.emission_energy_multiplier = lerpf(0.0, 0.9, d) if m.emission_texture else lerpf(0.05, 0.6, d)


# Atlas 4x4: część pól świeci ciepło, część zimno, reszta ciemna
static func _lit_atlas() -> ImageTexture:
	var img = Image.create(4, 4, false, Image.FORMAT_RGB8)
	var rng = RandomNumberGenerator.new()
	rng.seed = 3
	for y in range(4):
		for x in range(4):
			var r = rng.randf()
			var c = Color(0.0, 0.0, 0.0)
			if r > 0.62:
				c = Color(1.0, 0.8, 0.5)
			elif r > 0.42:
				c = Color(0.55, 0.75, 1.0) * 0.8
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static var _concrete_tex: Texture2D
static func _concrete() -> Texture2D:
	if _concrete_tex == null:
		var noise = FastNoiseLite.new()
		noise.frequency = 0.08
		var tex = NoiseTexture2D.new()
		tex.width = 128
		tex.height = 128
		tex.seamless = true
		tex.noise = noise
		var g = Gradient.new()
		g.set_color(0, Color(0.82, 0.82, 0.82))
		g.set_color(1, Color(1, 1, 1))
		tex.color_ramp = g
		_concrete_tex = tex
	return _concrete_tex
