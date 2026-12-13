class_name Calibracion
extends RefCounted
## Datos de calibración de ESTE celular. Se guardan en el teléfono.

const RUTA := "user://calibracion.cfg"

var gyro_bias := Vector3.ZERO
var rest_gravity := Vector3.ZERO
var swing_axis := Vector3(0, 1, 0)
var min_peak := 7.0
var max_peak := 25.0
## Desfase medido entre el sonido y tu swing (audio + sensores), en segundos.
var timing_offset := 0.0
var lista := false


func aplicar(d: SwingDetector) -> void:
	d.gyro_bias = gyro_bias
	d.swing_axis = swing_axis
	d.min_peak = min_peak
	d.max_peak = max_peak
	d.start_threshold = min_peak * 0.6
	d.end_threshold = min_peak * 0.3


func guardar() -> void:
	var cfg := ConfigFile.new()
	for clave in ["gyro_bias", "rest_gravity", "swing_axis", "min_peak", "max_peak", "timing_offset", "lista"]:
		cfg.set_value("calibracion", clave, get(clave))
	cfg.save(RUTA)


func cargar() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(RUTA) != OK:
		return false
	for clave in cfg.get_section_keys("calibracion"):
		set(clave, cfg.get_value("calibracion", clave))
	return lista
