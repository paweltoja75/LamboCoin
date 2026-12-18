extends RefCounted
# Modele aut z assets/cars/*.glb (robione przez tools/blender/build_cars.py).
# Każdy model ma te same węzły: Body (materiał "Paint"), Mirrors, HeadLights,
# BrakeLights, Blinker_L, Blinker_R, Wheel_FL/FR/RL/RR.

const PLAYER_CAR = "toro_verde"
# Auta w dziennym ruchu: zwykłe, tańsze modele
const TRAFFIC_CARS = ["pchelka", "iskra_gti", "sedan_rs", "kaze_r", "stallion_v8", "stuttgart_9"]
# Nocne szybkie auta: supersamochody
const NIGHT_CARS = ["cavallo_rosso", "woking_sport", "spektr", "vento", "molsheim_16"]
const WHEEL_NAMES = ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]

static var _scenes = {}
static var _paints = {}
static var _brake_on: StandardMaterial3D


static func path(key: String) -> String:
	return "res://assets/cars/%s.glb" % key


static func exists(key: String) -> bool:
	return ResourceLoader.exists(path(key))


static func scene(key: String) -> PackedScene:
	if not _scenes.has(key):
		_scenes[key] = load(path(key))
	return _scenes[key]


# Nowe auto z lakierem w danym kolorze. target_length > 0 skaluje auto do tej długości.
static func make(key: String, color: Color, target_length: float = 0.0) -> Node3D:
	var car: Node3D = scene(key).instantiate()
	paint(car, color)
	for b in blinkers(car):
		b.visible = false
	if target_length > 0.0:
		var body = car.find_child("Body", true, false) as MeshInstance3D
		if body:
			var length = body.get_aabb().size.z
			if length > 0.1:
				car.scale = Vector3.ONE * (target_length / length)
	for mi in car.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return car


# Zmienia lakier: materiał "Paint" na nadwoziu i lusterkach (wspólny dla tego koloru).
static func paint(car: Node3D, color: Color):
	for name in ["Body", "Mirrors"]:
		var mi = car.find_child(name, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat = mi.mesh.surface_get_material(s)
			if mat and mat.resource_name == "Paint":
				mi.set_surface_override_material(s, paint_material(mat, color))


static func paint_material(base: Material, color: Color) -> Material:
	var key = color.to_html()
	if not _paints.has(key):
		var mat = base.duplicate() as StandardMaterial3D
		mat.albedo_color = color
		mat.metallic = 0.6
		mat.roughness = 0.3
		# Lakier z lakierem bezbarwnym: ostre odbicia na wierzchu
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.8
		mat.clearcoat_roughness = 0.08
		_paints[key] = mat
	return _paints[key]


static func wheels(car: Node3D) -> Array:
	var result = []
	for n in WHEEL_NAMES:
		var w = car.find_child(n, true, false)
		if w:
			result.append(w)
	return result


static func blinkers(car: Node3D) -> Array:
	var result = []
	for n in ["Blinker_L", "Blinker_R"]:
		var b = car.find_child(n, true, false)
		if b:
			result.append(b)
	return result


# Obrót kół o przejechaną drogę; steer = skręt przednich kół (radiany)
static func roll_wheels(wheel_nodes: Array, distance: float, radius: float, steer: float = 0.0):
	for w in wheel_nodes:
		w.rotation.x -= distance / radius
		if w.name.begins_with("Wheel_F"):
			w.rotation.y = steer


# Światła STOP: jaśniejszy materiał przy hamowaniu
static func set_brake(car: Node3D, on: bool):
	var mi = car.find_child("BrakeLights", true, false) as MeshInstance3D
	if mi == null:
		return
	if on:
		if _brake_on == null:
			var base = mi.mesh.surface_get_material(0)
			_brake_on = base.duplicate() as StandardMaterial3D
			_brake_on.emission_energy_multiplier = 6.0
		mi.material_override = _brake_on
	else:
		mi.material_override = null
