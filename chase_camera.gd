extends Camera3D
# Filmowa kamera zza auta: nisko i blisko, z opóźnionym podążaniem w bok,
# przechyłem przy zmianie pasa, uniesieniem przy skoku, poszerzeniem kadru przy
# prędkości i wstrząsem przy kraksie. Parametry dobrane tak, żeby auto nie
# zasłaniało przeszkód na żadnym pasie (sprawdza to test widoczności).

const OFFSET = Vector3(0, 2.3, 6.3) # względem auta (nad, za)
const LOOK_AHEAD = Vector3(0, 0.9, -16.0) # punkt na drodze, w który patrzy kamera
const FOLLOW_X = 0.8 # kamera przesuwa się w bok o 80% ruchu auta: auto zawsze w kadrze, sąsiednie pasy widać
const BASE_FOV = 66.0
const SPEED_FOV = 8.0 # dodatkowe stopnie przy maksymalnej prędkości
const FLY_PULLBACK = Vector3(0, 1.6, 3.2)

var target: Node3D
var speed_ratio = 0.0 # 0..1, ustawia gra
var curve_roll = 0.0 # przechył kadru w zakręcie (ustawia gra)
var boost = 0.0 # 0..1, chwilowy "kopniak" kadru (nitro, wyprzedzenie)
var _x = 0.0
var _lift = 0.0
var _roll = 0.0
var _shake = 0.0
var _fly = 0.0
var _rng = RandomNumberGenerator.new()


func _ready():
	keep_aspect = Camera3D.KEEP_WIDTH # pion: stała szerokość kadru, trzy pasy zawsze się mieszczą
	fov = BASE_FOV
	far = 320
	snap()


func shake(amount: float):
	_shake = maxf(_shake, amount)


# Ustawia kamerę od razu w docelowym miejscu (start gry, testy)
func snap():
	if target:
		_x = target.position.x * FOLLOW_X
	_apply(0.0)


func _physics_process(delta):
	if target == null:
		return
	var flying = target.has_method("is_flying") and target.is_flying()
	_fly = lerpf(_fly, 1.0 if flying else 0.0, minf(1.0, 2.0 * delta))
	# Sprężyna w bok: kamera dogania auto z lekkim opóźnieniem
	var tx = target.position.x * FOLLOW_X
	var prev = _x
	_x = lerpf(_x, tx, minf(1.0, 9.0 * delta))
	var lateral = (_x - prev) / maxf(delta, 0.0001)
	_roll = lerpf(_roll, clampf(-lateral * 0.012, -0.06, 0.06), minf(1.0, 8.0 * delta))
	# Skok: kamera unosi się o część wysokości; lot: prawie cała wysokość
	var lift_target = target.position.y * lerpf(0.6, 0.92, _fly)
	_lift = lerpf(_lift, lift_target, minf(1.0, 5.0 * delta))
	boost = maxf(0.0, boost - delta * 1.5)
	fov = lerpf(fov, BASE_FOV + SPEED_FOV * speed_ratio + 6.0 * boost, minf(1.0, 4.0 * delta))
	_shake = maxf(0.0, _shake - delta * 1.4)
	_apply(delta)


func _apply(_delta: float):
	var base = Vector3(_x, 0.0, 0.0)
	var pos = base + OFFSET + FLY_PULLBACK * _fly + Vector3(0, _lift, 0)
	var look = base + LOOK_AHEAD + Vector3(0, _lift * 0.85, 0)
	look_at_from_position(pos, look)
	rotate_object_local(Vector3.FORWARD, _roll + curve_roll)
	if _shake > 0.0:
		h_offset = _rng.randf_range(-1, 1) * _shake * 0.5
		v_offset = _rng.randf_range(-1, 1) * _shake * 0.5
	else:
		h_offset = 0.0
		v_offset = 0.0
