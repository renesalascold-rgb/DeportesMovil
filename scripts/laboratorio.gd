extends Control
## FASE 0 — Laboratorio de swing.
## Prueba que el celular detecte bien los golpes ANTES de hacer el juego:
##  - Gráfica en vivo de los sensores.
##  - Calibración guiada para cada celular.
##  - Práctica de ritmo: suenan "tic, tic, tic, TOC" y debes pegar en el TOC.
##    Así medimos si el momento del golpe es preciso (meta: 9 de 10).

const VENTANA_GOLPE := 0.15    ## ±150 ms alrededor del TOC cuenta como golpe
const VENTANA_ASOCIAR := 0.6   ## swings más lejos que esto no cuentan para esa pelota

var detector := SwingDetector.new()
var calibracion := Calibracion.new()
var asistente: AsistenteCalibracion
var sonidos := Sonidos.new()

# Interfaz
var lbl_sensores: Label
var grafica: GraficaSwing
var lbl_golpe: Label
var barra_potencia: ProgressBar
var lbl_instruccion: Label
var lbl_stats: Label
var btn_calibrar: Button
var btn_practica: Button
var btn_desfase: Button

# Diagnóstico de sensores
var _t_arranque := 0.0
var _t_hz := 0.0
var _cambios := 0
var _hz := 0.0
var _ultimo_giro := Vector3.ZERO
var _vio_giro := false
var _vio_acel := false
var _swings := 0

# Práctica de ritmo
var _practica := false
var _t_toc := 0.0
var _pitidos: Array = []   # [[tiempo, nombre], ...]
var _esperando := false
var _intentos := 0
var _aciertos := 0
var _desfases: Array[float] = []


func _ready() -> void:
	add_child(sonidos)
	_construir_ui()
	detector.swing_detected.connect(_on_swing)
	if calibracion.cargar():
		calibracion.aplicar(detector)
		lbl_instruccion.text = "Calibración cargada. Haz swings para probar, o entra a Práctica de ritmo."
	else:
		lbl_instruccion.text = "Primero toca CALIBRAR."
	_actualizar_umbrales()
	_t_arranque = _ahora()
	_t_hz = _t_arranque


static func _ahora() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


func _physics_process(_delta: float) -> void:
	var t := _ahora()
	var giro := Input.get_gyroscope()
	var acel := Input.get_accelerometer()
	var grav := Input.get_gravity()
	_medir_sensores(t, giro, acel)

	if asistente and asistente.activo():
		asistente.procesar(t, giro, acel, grav)
		grafica.agregar(giro.length(), SwingDetector.linear_acceleration(acel, grav))
		return

	var mag := detector.process_sample(t, giro, acel, grav)
	grafica.agregar(mag, detector.last_linear_accel)
	if _practica:
		_procesar_practica(t)


# ---------------------------------------------------------------- Sensores

func _medir_sensores(t: float, giro: Vector3, acel: Vector3) -> void:
	if giro != _ultimo_giro:
		_cambios += 1
		_ultimo_giro = giro
		_vio_giro = true
	if acel.length() > 0.1:
		_vio_acel = true
	if t - _t_hz < 1.0:
		return
	_hz = _cambios / (t - _t_hz)
	_cambios = 0
	_t_hz = t
	if t - _t_arranque < 2.0:
		return
	if not _vio_giro and not _vio_acel:
		lbl_sensores.text = "No se detectan sensores. ¿Lo estás abriendo en una PC?"
	elif not _vio_giro:
		lbl_sensores.text = "Ojo: este celular no reporta giroscopio. La detección será pobre."
	else:
		lbl_sensores.text = "Giroscopio: %d lecturas/s   Swings detectados: %d" % [roundi(_hz), _swings]


# ---------------------------------------------------------------- Swings

func _on_swing(s: Dictionary) -> void:
	_swings += 1
	grafica.marcar_swing()
	barra_potencia.value = s.power * 100.0
	var inclinacion: float = s.tilt_deg - SwingDetector.screen_tilt_deg(calibracion.rest_gravity)
	var efecto := "plano"
	if inclinacion > 20.0:
		efecto = "cortado"
	elif inclinacion < -20.0:
		efecto = "liftado"
	lbl_golpe.text = "%s  |  potencia %d%%  |  pico %.1f rad/s\nInclinación %+d°, efecto: %s (experimental)" % [
		s.side.to_upper(), roundi(s.power * 100.0), s.peak, roundi(inclinacion), efecto]
	if _practica:
		_evaluar_golpe(s)
	else:
		sonidos.tocar("golpe")
		Input.vibrate_handheld(40)


# ---------------------------------------------------------------- Calibración

func _on_calibrar() -> void:
	_detener_practica()
	asistente = AsistenteCalibracion.new()
	asistente.instruccion.connect(func(texto: String) -> void: lbl_instruccion.text = texto)
	asistente.terminado.connect(_on_calibrado)
	asistente.iniciar(_ahora())


func _on_calibrado(c: Calibracion) -> void:
	c.timing_offset = calibracion.timing_offset  # conserva el desfase medido antes
	calibracion = c
	calibracion.guardar()
	calibracion.aplicar(detector)
	detector.reset()
	_actualizar_umbrales()
	Input.vibrate_handheld(150)


func _actualizar_umbrales() -> void:
	grafica.umbral_inicio = detector.start_threshold
	grafica.umbral_golpe = detector.min_peak


# ---------------------------------------------------------------- Práctica de ritmo

func _on_practica() -> void:
	if _practica:
		_detener_practica()
		return
	if asistente and asistente.activo():
		return
	_practica = true
	_intentos = 0
	_aciertos = 0
	_desfases.clear()
	btn_practica.text = "Detener práctica"
	lbl_instruccion.text = "Escucha: tic, tic, tic, TOC. Pega justo en el TOC."
	_actualizar_stats()
	_programar_pelota(_ahora() + 0.8)


func _detener_practica() -> void:
	_practica = false
	_esperando = false
	_pitidos.clear()
	btn_practica.text = "Práctica de ritmo"


func _programar_pelota(t_inicio: float) -> void:
	_t_toc = t_inicio + 1.5
	_pitidos = [[_t_toc - 1.5, "tic"], [_t_toc - 1.0, "tic"], [_t_toc - 0.5, "tic"], [_t_toc, "toc"]]
	_esperando = true


func _procesar_practica(t: float) -> void:
	while _pitidos.size() > 0 and t >= _pitidos[0][0]:
		sonidos.tocar(_pitidos[0][1])
		_pitidos.pop_front()
	if _esperando and t > _t_toc + VENTANA_ASOCIAR:
		_esperando = false
		_intentos += 1
		sonidos.tocar("fallo")
		lbl_instruccion.text = "No detecté tu swing. Pega un poco más fuerte."
		_actualizar_stats()
		_programar_pelota(t + 1.0)


func _evaluar_golpe(s: Dictionary) -> void:
	if not _esperando:
		return
	var bruto: float = s.time - _t_toc
	if absf(bruto) > VENTANA_ASOCIAR:
		return
	_esperando = false
	_intentos += 1
	_desfases.append(bruto)
	if _desfases.size() > 10:
		_desfases.remove_at(0)
	var d := bruto - calibracion.timing_offset
	var ms := roundi(d * 1000.0)
	if absf(d) <= VENTANA_GOLPE:
		_aciertos += 1
		sonidos.tocar("golpe")
		Input.vibrate_handheld(60)
		var direccion := "al centro"
		if d < -0.05:
			direccion = "cruzado (temprano)"
		elif d > 0.05:
			direccion = "paralelo (tarde)"
		lbl_instruccion.text = "¡GOLPE! %+d ms, iría %s" % [ms, direccion]
	else:
		sonidos.tocar("fallo")
		lbl_instruccion.text = ("Muy temprano" if d < 0.0 else "Muy tarde") + " (%+d ms)" % ms
	_actualizar_stats()
	_programar_pelota(_ahora() + 1.0)


func _actualizar_stats() -> void:
	var texto := "Aciertos: %d de %d" % [_aciertos, _intentos]
	if _desfases.size() > 0:
		texto += "   |   Desfase típico: %+d ms" % roundi(_mediana(_desfases) * 1000.0)
	if absf(calibracion.timing_offset) > 0.001:
		texto += "\nCompensación guardada: %+d ms" % roundi(calibracion.timing_offset * 1000.0)
	lbl_stats.text = texto
	btn_desfase.visible = _desfases.size() >= 5


func _on_usar_desfase() -> void:
	calibracion.timing_offset = _mediana(_desfases)
	calibracion.guardar()
	_desfases.clear()
	lbl_instruccion.text = "Compensación guardada. Sigue practicando: ahora debería sentirse a tiempo."
	_actualizar_stats()


static func _mediana(valores: Array[float]) -> float:
	var copia := valores.duplicate()
	copia.sort()
	return copia[copia.size() / 2]


# ---------------------------------------------------------------- Interfaz

func _construir_ui() -> void:
	var tema := Theme.new()
	tema.default_font_size = 26
	theme = tema

	var fondo := ColorRect.new()
	fondo.color = Color(0.12, 0.14, 0.16)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)

	var margen := MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 24)
	margen.add_theme_constant_override("margin_top", 56)
	add_child(margen)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 14)
	margen.add_child(caja)

	caja.add_child(_etiqueta("Laboratorio de swing", 40))
	lbl_sensores = _etiqueta("Leyendo sensores…", 22)
	caja.add_child(lbl_sensores)

	grafica = GraficaSwing.new()
	grafica.custom_minimum_size = Vector2(0, 360)
	caja.add_child(grafica)
	caja.add_child(_etiqueta("Amarillo: giro   Azul: aceleración   Verde: swing", 20))

	lbl_golpe = _etiqueta("Haz un swing…", 28)
	caja.add_child(lbl_golpe)
	barra_potencia = ProgressBar.new()
	barra_potencia.custom_minimum_size = Vector2(0, 36)
	caja.add_child(barra_potencia)

	lbl_instruccion = _etiqueta("", 30)
	caja.add_child(lbl_instruccion)
	lbl_stats = _etiqueta("", 24)
	caja.add_child(lbl_stats)

	var espacio := Control.new()
	espacio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(espacio)

	btn_calibrar = _boton("Calibrar", _on_calibrar)
	caja.add_child(btn_calibrar)
	btn_practica = _boton("Práctica de ritmo", _on_practica)
	caja.add_child(btn_practica)
	btn_desfase = _boton("Usar desfase medido como compensación", _on_usar_desfase)
	btn_desfase.visible = false
	caja.add_child(btn_desfase)
	caja.add_child(_boton("Volver al menú", _al_menu))
	caja.add_child(_etiqueta("Usa correa de muñeca o sujeta firme el celular.", 20))


func _al_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_al_menu()


func _etiqueta(texto: String, tam: int) -> Label:
	var l := Label.new()
	l.text = texto
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	return l


func _boton(texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(0, 88)
	b.pressed.connect(accion)
	return b
