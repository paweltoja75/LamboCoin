extends Node3D
# Efekty i odczucia z gry w jednym miejscu: iskry monet, kraksa (iskry, dym,
# zwolnione tempo), napisy "NA STYK!", smugi prędkości i wibracje telefonu.
# Cząsteczki są tworzone raz i używane ponownie (bez alokacji w trakcie biegu).

const VIBRATE = true

var camera: Camera3D
var _coin_bursts = []
var _coin_index = 0
var _sparks: CPUParticles3D
var _smoke: CPUParticles3D
var _speed_lines: CPUParticles3D
var _speed_holder: Node3D
var _popups = [] # Label3D
var _popup_index = 0
var _slowmo_left = 0.0


func _ready():
	for i in range(6):
		var p = _burst(14, 0.45, Color(1.0, 0.85, 0.2), 0.07, 6.0)
		_coin_bursts.append(p)
	_sparks = _burst(60, 0.7, Color(1.0, 0.7, 0.25), 0.06, 11.0)
	_sparks.gravity = Vector3(0, -14, 0)
	_smoke = _burst(30, 1.6, Color(0.35, 0.35, 0.38, 0.8), 0.45, 2.5)
	_smoke.gravity = Vector3(0, 1.5, 0)
	_speed_lines = _make_speed_lines()
	for i in range(4):
		var l = Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.font_size = 72
		l.outline_size = 14
		l.pixel_size = 0.01
		l.visible = false
		add_child(l)
		_popups.append(l)


func _process(delta):
	for l in _popups:
		if l.visible:
			l.position.y += delta * 1.6
			l.modulate.a -= delta * 1.4
			if l.modulate.a <= 0.0:
				l.visible = false
	if _slowmo_left > 0.0:
		# Zwolnione tempo liczone w czasie rzeczywistym
		_slowmo_left -= delta / maxf(Engine.time_scale, 0.01)
		if _slowmo_left <= 0.0:
			Engine.time_scale = 1.0


func _exit_tree():
	Engine.time_scale = 1.0


# ---------- Zdarzenia ----------

func coin(pos: Vector3):
	var p: CPUParticles3D = _coin_bursts[_coin_index]
	_coin_index = (_coin_index + 1) % _coin_bursts.size()
	p.global_position = pos
	p.restart()
	vibrate(12)


func near_miss(pos: Vector3, combo: int):
	var text = "NA STYK!" if combo <= 1 else "NA STYK! x%d" % combo
	popup(pos + Vector3(0, 1.8, 0), text, Color(0.4, 1.0, 1.0))
	vibrate(25)


# slowmo = false: krótkie uderzenie (tarcza, nitro) bez zwolnienia czasu
func crash(pos: Vector3, slowmo: bool = true):
	_sparks.global_position = pos + Vector3(0, 0.6, -1.8)
	_sparks.restart()
	_smoke.global_position = pos + Vector3(0, 0.8, -1.5)
	_smoke.restart()
	if slowmo:
		Engine.time_scale = 0.35
		_slowmo_left = 0.7
		vibrate(220)


func popup(pos: Vector3, text: String, color: Color):
	var l: Label3D = _popups[_popup_index]
	_popup_index = (_popup_index + 1) % _popups.size()
	l.text = text
	l.modulate = color
	l.global_position = pos
	l.visible = true


# speed_ratio 0..1: smugi pojawiają się od połowy prędkości maksymalnej
func set_speed(speed_ratio: float):
	if camera == null:
		return
	_speed_holder.global_transform = camera.global_transform
	_speed_lines.emitting = speed_ratio > 0.45


func vibrate(ms: int):
	if VIBRATE and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


# ---------- Budowanie cząsteczek ----------

func _burst(amount: int, lifetime: float, color: Color, size: float, speed: float) -> CPUParticles3D:
	var p = CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6, 0)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		# Dym: miękki obłok zwrócony do kamery zamiast kanciastej kuli
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = _soft_texture()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var quad = QuadMesh.new()
		quad.size = Vector2.ONE * size * 3.0
		quad.material = mat
		p.mesh = quad
	else:
		var mesh = SphereMesh.new()
		mesh.radius = size
		mesh.height = size * 2.0
		mesh.radial_segments = 6
		mesh.rings = 3
		mesh.material = mat
		p.mesh = mesh
	var curve = Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.0 if color.a >= 1.0 else 1.6))
	p.scale_amount_curve = curve
	add_child(p)
	return p


func _make_speed_lines() -> CPUParticles3D:
	var p = CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.35
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.0, 3.0, 2.0)
	p.position = Vector3(0, 0, -14)
	p.direction = Vector3(0, 0, 1)
	p.spread = 0.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 90.0
	var mesh = BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, 2.2)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 0.35)
	mesh.material = mat
	p.mesh = mesh
	# Smugi lecą w lokalnym układzie kamery: węzeł pośredni
	_speed_holder = Node3D.new()
	add_child(_speed_holder)
	_speed_holder.add_child(p)
	return p


func _soft_texture() -> GradientTexture2D:
	var g = Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var tex = GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex
