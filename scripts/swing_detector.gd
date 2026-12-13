class_name SwingDetector
extends RefCounted
## Detecta swings (golpes) a partir del giroscopio y el acelerómetro.
##
## Cómo funciona:
##   REPOSO   -> el giro supera `start_threshold` -> SWING
##   SWING    -> guarda el pico de giro; cuando baja de `end_threshold` termina
##   ESPERA   -> unos milisegundos sin detectar (evita contar el regreso del brazo)
## El momento del golpe es el instante del pico de giro.

signal swing_detected(swing: Dictionary)

# --- Ajustes (la calibración los cambia) ---
var start_threshold := 5.0      ## rad/s para empezar a considerar un swing
var end_threshold := 2.5        ## rad/s para darlo por terminado
var min_peak := 7.0             ## pico mínimo para que cuente como golpe
var max_peak := 25.0            ## pico que equivale a potencia 1.0
var cooldown := 0.30            ## segundos de espera tras un swing
var max_duration := 1.0         ## un swing no dura más que esto
var smoothing := 0.35           ## filtro paso bajo: 0 = sin filtro, 0.9 = mucho
var gyro_bias := Vector3.ZERO   ## lo que marca el giroscopio estando quieto
var swing_axis := Vector3(0, 1, 0)  ## eje de giro de un golpe de derecha

enum State { IDLE, SWINGING, COOLDOWN }

var state := State.IDLE
var last_magnitude := 0.0
var last_linear_accel := 0.0

var _filtered := Vector3.ZERO
var _swing_start := 0.0
var _peak_mag := 0.0
var _peak_time := 0.0
var _peak_gyro := Vector3.ZERO
var _peak_gravity := Vector3.ZERO
var _peak_lin := 0.0
var _cooldown_until := 0.0


## Procesa una muestra de los sensores. `t` en segundos.
## Devuelve la magnitud de giro filtrada (útil para graficar).
func process_sample(t: float, gyro: Vector3, accel: Vector3, gravity: Vector3) -> float:
	_filtered = _filtered.lerp(gyro - gyro_bias, 1.0 - smoothing)
	var mag := _filtered.length()
	var lin := linear_acceleration(accel, gravity)
	last_magnitude = mag
	last_linear_accel = lin

	if state == State.COOLDOWN and t >= _cooldown_until:
		state = State.IDLE

	if state == State.IDLE and mag > start_threshold:
		state = State.SWINGING
		_swing_start = t
		_peak_mag = 0.0
		_peak_lin = 0.0

	if state == State.SWINGING:
		if mag > _peak_mag:
			_peak_mag = mag
			_peak_time = t
			_peak_gyro = _filtered
			_peak_gravity = gravity
		_peak_lin = maxf(_peak_lin, lin)
		if mag < end_threshold or t - _swing_start > max_duration:
			_finish(t)

	return mag


## Aceleración sin la gravedad (m/s²). Godot y Android usan signos distintos
## según la versión, así que probamos ambos y nos quedamos con el menor.
static func linear_acceleration(accel: Vector3, gravity: Vector3) -> float:
	if accel.length() < 0.1:
		return 0.0  # sin acelerómetro
	if gravity.length() < 1.0:
		return absf(accel.length() - 9.81)
	return minf((accel - gravity).length(), (accel + gravity).length())


## Inclinación de la pantalla respecto a la vertical, en grados.
static func screen_tilt_deg(gravity: Vector3) -> float:
	if gravity.length() < 1.0:
		return 0.0
	return rad_to_deg(asin(clampf(gravity.z / gravity.length(), -1.0, 1.0)))


func reset() -> void:
	state = State.IDLE
	_filtered = Vector3.ZERO


func _finish(t: float) -> void:
	state = State.COOLDOWN
	_cooldown_until = t + cooldown
	if _peak_mag < min_peak:
		return  # movimiento demasiado débil: no es un golpe
	var power := clampf((_peak_mag - min_peak) / maxf(max_peak - min_peak, 0.1), 0.0, 1.0)
	var side := "derecha" if _peak_gyro.dot(swing_axis) >= 0.0 else "revés"
	swing_detected.emit({
		"time": _peak_time,
		"peak": _peak_mag,
		"power": power,
		"side": side,
		"peak_gyro": _peak_gyro,
		"linear_accel": _peak_lin,
		"tilt_deg": screen_tilt_deg(_peak_gravity),
		"duration": t - _swing_start,
	})
