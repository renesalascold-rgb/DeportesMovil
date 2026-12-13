class_name AsistenteCalibracion
extends RefCounted
## Guía paso a paso para calibrar los sensores de cada celular.
##   Paso 0: quieto 3 s  -> ruido del giroscopio y postura de reposo
##   Paso 1: 3 swings suaves de derecha
##   Paso 2: 3 swings fuertes de derecha
## Con eso calcula umbrales, potencia máxima y el eje del golpe de derecha.

signal instruccion(texto: String)
signal terminado(c: Calibracion)

const SEGUNDOS_QUIETO := 3.0
const GOLPES_POR_PASO := 3

var paso := -1
var _t_inicio := 0.0
var _suma_gyro := Vector3.ZERO
var _suma_grav := Vector3.ZERO
var _muestras := 0
var _suaves: Array[float] = []
var _fuertes: Array[float] = []
var _ejes: Array[Vector3] = []
var _det := SwingDetector.new()
var _resultado := Calibracion.new()


func _init() -> void:
	# Detector muy permisivo mientras calibramos.
	_det.start_threshold = 3.0
	_det.end_threshold = 1.5
	_det.min_peak = 3.5
	_det.max_peak = 40.0
	_det.swing_detected.connect(_on_swing)


func iniciar(t: float) -> void:
	paso = 0
	_t_inicio = t + 1.0  # 1 s para acomodarse
	instruccion.emit("Sostén el celular QUIETO como el mango de una raqueta, pantalla hacia ti (3 s)")


func activo() -> bool:
	return paso >= 0


func procesar(t: float, gyro: Vector3, accel: Vector3, gravity: Vector3) -> void:
	match paso:
		0:
			if t < _t_inicio:
				return
			_suma_gyro += gyro
			_suma_grav += gravity
			_muestras += 1
			if t >= _t_inicio + SEGUNDOS_QUIETO:
				_resultado.gyro_bias = _suma_gyro / maxi(_muestras, 1)
				_resultado.rest_gravity = _suma_grav / maxi(_muestras, 1)
				_det.gyro_bias = _resultado.gyro_bias
				paso = 1
				instruccion.emit("Haz 3 swings SUAVES de derecha (0/3)")
		1, 2:
			_det.process_sample(t, gyro, accel, gravity)


func _on_swing(s: Dictionary) -> void:
	_ejes.append(s.peak_gyro.normalized())
	if paso == 1:
		_suaves.append(s.peak)
		if _suaves.size() < GOLPES_POR_PASO:
			instruccion.emit("Haz 3 swings SUAVES de derecha (%d/3)" % _suaves.size())
		else:
			paso = 2
			instruccion.emit("Ahora 3 swings FUERTES de derecha (0/3)")
	elif paso == 2:
		_fuertes.append(s.peak)
		if _fuertes.size() < GOLPES_POR_PASO:
			instruccion.emit("Ahora 3 swings FUERTES de derecha (%d/3)" % _fuertes.size())
		else:
			_terminar()


func _terminar() -> void:
	var suave := _promedio(_suaves)
	var fuerte := _promedio(_fuertes)
	_resultado.min_peak = maxf(suave * 0.6, 3.0)
	_resultado.max_peak = maxf(fuerte, _resultado.min_peak + 3.0)
	var eje := Vector3.ZERO
	for e in _ejes:
		eje += e
	_resultado.swing_axis = eje.normalized() if eje.length() > 0.5 else Vector3(0, 1, 0)
	_resultado.lista = true
	paso = -1
	var aviso := ""
	if fuerte < suave * 1.2:
		aviso = "\nOjo: tus swings fuertes y suaves se parecen mucho. Repite la calibración marcando más la diferencia."
	instruccion.emit("¡Calibración lista! Suave ≈ %.1f, fuerte ≈ %.1f rad/s%s" % [suave, fuerte, aviso])
	terminado.emit(_resultado)


static func _promedio(a: Array[float]) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxi(a.size(), 1)
