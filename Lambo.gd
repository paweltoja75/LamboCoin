extends Node3D
# Lambo widziane od tyłu. Zmiana pasa: strzałki / A-D / przesunięcie palcem w bok
# (albo stuknięcie w lewą/prawą połowę ekranu). Skok: strzałka w górę / spacja /
# przesunięcie palcem w górę. Przesunięcie w dół = szybkie lądowanie.
# Power-up zamienia Lambo na ~20 s w latającą Teslę (węzły "Huracan" i "Tesla").

signal flight_ended

const Logic = preload("res://lane_logic.gd")
const CarModels = preload("res://car_models.gd")

const JUMP_VELOCITY = 9.5
const GRAVITY = 26.0
const FAST_FALL_GRAVITY = 80.0
const LANE_CHANGE_TIME = 0.11 # s: szybka zmiana pasa z wyhamowaniem na końcu
const FLY_CLIMB_SPEED = 7.0
const LANDING_GRACE = 1.0 # sekundy nietykalności po wylądowaniu

var lane = 1
var vertical_velocity = 0.0
var fast_falling = false
var controls_enabled = true
var lane_speed_mult = 1.0 # ulepszenie "Skrzynia biegów"
var flight_duration = Logic.FLIGHT_DURATION # ulepszenie "Turbo Tesli"
var flight_time_left = 0.0
var landing_grace_left = 0.0
var _landing = false
var ground_speed = 0.0 # m/s, ustawia gra - do kręcenia kołami
var _lane_from_x = 0.0
var _lane_t = 1.0
var _wheels = []
var _pitch = 0.0

# Power-upy na ziemi (sekundy do końca)
var shield_left = 0.0
var magnet_left = 0.0
var nitro_left = 0.0
var floor_height = 0.0 # wysokość nawierzchni pod autem (dach ciężarówki, najazd lawety) - ustawia gra
var prev_lane = 1
var drift_yaw = 0.0 # etap drift: auto jedzie bokiem (ustawia gra)
var _shield_bubble: MeshInstance3D

var _touch_start = Vector2.ZERO
var _touching = false
var _swiped = false # w tym dotknięciu gest już zadziałał
const SWIPE_TRIGGER = 40.0 # pikseli - gest działa od razu w trakcie przesuwania


func _ready():
	position = Vector3(Logic.lane_x(lane), 0.0, 0.0)
	_lane_from_x = position.x
	var huracan = get_node_or_null("Huracan")
	if huracan:
		_wheels = CarModels.wheels(huracan)


func is_on_ground() -> bool:
	return position.y <= floor_height + 0.001 and vertical_velocity <= 0.0 and not is_flying()


# W trakcie zmiany pasa (do otarć bokiem)
func is_changing_lane() -> bool:
	return _lane_t < 1.0


# Otarcie bokiem: auto odbija z powrotem na poprzedni pas
func bounce_back():
	lane = prev_lane
	_lane_from_x = position.x
	_lane_t = 0.0


# Leci albo jeszcze opada po skończonym locie
func is_flying() -> bool:
	return flight_time_left > 0.0 or _landing


func is_invulnerable() -> bool:
	return is_flying() or landing_grace_left > 0.0 or nitro_left > 0.0


func has_shield() -> bool:
	return shield_left > 0.0


# kind: "tesla", "shield", "magnet", "nitro"
func start_powerup(kind: String, duration: float):
	match kind:
		"tesla":
			start_flying()
		"shield":
			shield_left = duration
		"magnet":
			magnet_left = duration
		"nitro":
			nitro_left = duration
	_update_bubble()


# Tarcza przyjęła uderzenie: znika, chwila nietykalności
func use_shield():
	shield_left = 0.0
	landing_grace_left = LANDING_GRACE
	_update_bubble()


func _update_bubble():
	if _shield_bubble == null:
		_shield_bubble = MeshInstance3D.new()
		_shield_bubble.name = "ShieldBubble"
		var m = SphereMesh.new()
		m.radius = 2.6
		m.height = 3.4
		m.radial_segments = 24
		m.rings = 12
		_shield_bubble.mesh = m
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(0.25, 0.6, 1.0, 0.22)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shield_bubble.material_override = mat
		_shield_bubble.position.y = 0.7
		_shield_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shield_bubble)
	_shield_bubble.visible = shield_left > 0.0


func start_flying(duration: float = -1.0):
	flight_time_left = duration if duration > 0.0 else flight_duration
	_landing = false
	vertical_velocity = 0.0
	fast_falling = false
	_set_model(true)


func change_lane(direction: int):
	if not controls_enabled:
		return
	var new_lane = Logic.clamp_lane(lane + direction)
	if new_lane != lane:
		prev_lane = lane
		lane = new_lane
		_lane_from_x = position.x
		_lane_t = 0.0


func jump():
	if controls_enabled and is_on_ground():
		vertical_velocity = JUMP_VELOCITY
		fast_falling = false


func fast_fall():
	if controls_enabled and not is_on_ground() and not is_flying():
		fast_falling = true


func _unhandled_input(event):
	if not controls_enabled:
		return

	if event.is_action_pressed("ui_left") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_A):
		change_lane(-1)
	elif event.is_action_pressed("ui_right") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_D):
		change_lane(1)
	elif event.is_action_pressed("ui_up") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_W]):
		jump()
	elif event.is_action_pressed("ui_down") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_S):
		fast_fall()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_start = event.position
			_touching = true
			_swiped = false
		elif _touching:
			_touching = false
			if not _swiped:
				_swiped = _apply_swipe(event.position - _touch_start, SWIPE_TRIGGER)
			if not _swiped:
				# Krótkie stuknięcie: lewa połowa = pas w lewo, prawa = pas w prawo
				var width = get_viewport().get_visible_rect().size.x
				change_lane(-1 if event.position.x < width * 0.5 else 1)
	elif event is InputEventScreenDrag and _touching and not _swiped:
		# Jak w Subway Surfers: pas zmienia się od razu, bez czekania na puszczenie palca
		_swiped = _apply_swipe(event.position - _touch_start, SWIPE_TRIGGER)


# Zwraca true, jeśli ruch palca był gestem i został wykonany.
func _apply_swipe(delta: Vector2, min_distance: float) -> bool:
	match Logic.swipe_direction(delta, min_distance):
		"left":
			change_lane(-1)
		"right":
			change_lane(1)
		"up":
			jump()
		"down":
			fast_fall()
		_:
			return false
	return true


func _physics_process(delta):
	# Zmiana pasa: szybki start i miękkie wyhamowanie (ease-out), przechył nadwozia
	# na zewnątrz zakrętu, lekkie odbicie przy lądowaniu i pochylenie w skoku.
	var target_x = Logic.lane_x(lane)
	var prev_x = position.x
	if _lane_t < 1.0:
		_lane_t = minf(1.0, _lane_t + delta / (LANE_CHANGE_TIME / lane_speed_mult))
		var e = 1.0 - pow(1.0 - _lane_t, 3.0)
		position.x = lerpf(_lane_from_x, target_x, e)
	else:
		position.x = target_x
	var lateral_v = (position.x - prev_x) / maxf(delta, 0.0001)
	rotation.z = lerpf(rotation.z, clampf(lateral_v * 0.006, -0.12, 0.12), 12.0 * delta)
	rotation.y = lerpf(rotation.y, clampf(-lateral_v * 0.004, -0.1, 0.1) + drift_yaw, 10.0 * delta)
	var pitch_target = 0.0 if is_on_ground() or is_flying() else clampf(-vertical_velocity * 0.012, -0.12, 0.1)
	_pitch = lerpf(_pitch, pitch_target, 8.0 * delta)
	rotation.x = _pitch
	CarModels.roll_wheels(_wheels, ground_speed * delta, 0.34, clampf(-lateral_v * 0.01, -0.3, 0.3))

	if landing_grace_left > 0.0:
		landing_grace_left = maxf(0.0, landing_grace_left - delta)
	magnet_left = maxf(0.0, magnet_left - delta)
	nitro_left = maxf(0.0, nitro_left - delta)
	if shield_left > 0.0:
		shield_left = maxf(0.0, shield_left - delta)
		# Ostatnie 2 s: tarcza miga
		_shield_bubble.visible = shield_left > 2.0 or fmod(shield_left, 0.3) > 0.15
		_shield_bubble.rotation.y += delta
		if shield_left == 0.0:
			_shield_bubble.visible = false

	if is_flying():
		_process_flight(delta)
		return

	# Najazd: nawierzchnia pod autem wyżej (rampa, dach) - auto na nią wjeżdża
	if vertical_velocity <= 0.0 and position.y < floor_height and position.y > floor_height - 0.6:
		position.y = floor_height
	# Skok, grawitacja i zjazd z dachu w powietrze
	if not is_on_ground():
		var g = FAST_FALL_GRAVITY if fast_falling else GRAVITY
		vertical_velocity -= g * delta
		position.y += vertical_velocity * delta
		if position.y <= floor_height:
			position.y = floor_height
			vertical_velocity = 0.0
			fast_falling = false


func _process_flight(delta):
	if flight_time_left > 0.0:
		flight_time_left = maxf(0.0, flight_time_left - delta)
		position.y = move_toward(position.y, Logic.FLY_HEIGHT, FLY_CLIMB_SPEED * delta)
		# Miganie przez ostatnie 3 sekundy - zaraz koniec lotu
		var tesla = get_node_or_null("Tesla")
		if tesla:
			tesla.visible = flight_time_left > 3.0 or fmod(flight_time_left, 0.4) > 0.2
		if flight_time_left == 0.0:
			_landing = true
	else:
		position.y = move_toward(position.y, 0.0, FLY_CLIMB_SPEED * 1.3 * delta)
		if position.y == 0.0:
			_landing = false
			landing_grace_left = LANDING_GRACE
			_set_model(false)
			flight_ended.emit()


func _set_model(flying: bool):
	var huracan = get_node_or_null("Huracan")
	var tesla = get_node_or_null("Tesla")
	if huracan:
		huracan.visible = not flying
	if tesla:
		tesla.visible = flying
		# Dym spod kół i biały "hiperdopalacz" z tyłu
		for child in tesla.get_children():
			if child is CPUParticles3D:
				child.emitting = flying
