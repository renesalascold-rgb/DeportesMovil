extends SceneTree
## Pruebas automáticas del detector y la calibración con swings simulados.
## Ejecutar: godot --headless --path . --script res://tests/prueba_detector.gd

var _fallos := 0


func _init() -> void:
	_prueba_derecha_y_reves()
	_prueba_movimiento_debil()
	_prueba_calibracion()
	print("RESULTADO: ", "OK" if _fallos == 0 else "%d FALLO(S)" % _fallos)
	quit(1 if _fallos > 0 else 0)


func _comprobar(cond: bool, texto: String) -> void:
	print(("  ok    " if cond else "  FALLO ") + texto)
	if not cond:
		_fallos += 1


## Genera un swing con forma de campana: pico `pico` rad/s en el instante `centro`.
func _simular(d: SwingDetector, eje: Vector3, pico: float, centro: float, t_desde: float, t_hasta: float, hz := 60.0) -> void:
	var g := Vector3(0, -9.81, 0)
	var n := int((t_hasta - t_desde) * hz)
	for i in n:
		var t := t_desde + i / hz
		var mag := pico * exp(-pow((t - centro) / 0.07, 2.0))
		d.process_sample(t, eje * mag, g + Vector3(0, 0, mag * 0.8), g)


func _prueba_derecha_y_reves() -> void:
	print("Derecha y revés:")
	var d := SwingDetector.new()
	var swings: Array = []
	d.swing_detected.connect(func(s: Dictionary) -> void: swings.append(s))
	_simular(d, Vector3(0, 1, 0), 18.0, 1.0, 0.0, 2.0)
	_simular(d, Vector3(0, -1, 0), 12.0, 3.0, 2.0, 4.0)
	_comprobar(swings.size() == 2, "detecta 2 swings (detectó %d)" % swings.size())
	if swings.size() == 2:
		_comprobar(absf(swings[0].time - 1.0) < 0.04, "momento del golpe preciso (%.3f s)" % swings[0].time)
		_comprobar(swings[0].side == "derecha", "el primero es derecha")
		_comprobar(swings[1].side == "revés", "el segundo es revés")
		_comprobar(swings[0].power > swings[1].power, "el swing fuerte tiene más potencia")


func _prueba_movimiento_debil() -> void:
	print("Movimiento débil:")
	var d := SwingDetector.new()
	var swings: Array = []
	d.swing_detected.connect(func(s: Dictionary) -> void: swings.append(s))
	_simular(d, Vector3(1, 0, 0), 4.0, 1.0, 0.0, 2.0)
	_comprobar(swings.is_empty(), "no cuenta un movimiento suave de la mano")


func _prueba_calibracion() -> void:
	print("Calibración:")
	var a := AsistenteCalibracion.new()
	var resultado: Array = []
	a.terminado.connect(func(c: Calibracion) -> void: resultado.append(c))
	a.iniciar(0.0)
	var g := Vector3(0, -9.81, 0)
	var sesgo := Vector3(0.02, -0.01, 0.03)
	var eje := Vector3(0, 0.6, 0.8)
	var t := 0.0
	var hz := 60.0
	while t < 4.5:  # 1 s para acomodarse + 3 s quieto
		a.procesar(t, sesgo, g, g)
		t += 1.0 / hz
	for pico in [8.0, 8.0, 8.0, 20.0, 20.0, 20.0]:
		var centro := t + 0.4
		var fin := t + 1.2
		while t < fin:
			var mag: float = pico * exp(-pow((t - centro) / 0.07, 2.0))
			a.procesar(t, sesgo + eje * mag, g, g)
			t += 1.0 / hz
	_comprobar(resultado.size() == 1, "la calibración termina")
	if resultado.size() == 1:
		var c: Calibracion = resultado[0]
		_comprobar(c.gyro_bias.distance_to(sesgo) < 0.001, "mide el ruido del giroscopio")
		_comprobar(c.swing_axis.distance_to(eje) < 0.05, "aprende el eje del golpe %s" % c.swing_axis)
		_comprobar(c.min_peak > 3.0 and c.min_peak < 8.0, "umbral mínimo razonable (%.1f)" % c.min_peak)
		_comprobar(c.max_peak > 15.0, "potencia máxima razonable (%.1f)" % c.max_peak)
		var d := SwingDetector.new()
		c.aplicar(d)
		_comprobar(d.start_threshold < d.min_peak, "umbral de inicio menor que el de golpe")
