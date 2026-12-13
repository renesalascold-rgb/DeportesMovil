extends Control
## El celular como CONTROL (raqueta) de la pantalla grande.
## No hace falta mirarlo: detecta el swing, lo manda a la pantalla y vibra
## para avisarte cuándo pegar y cuándo le diste.

const RUTA := "user://control.cfg"

var red := Red.new()
var detector := SwingDetector.new()
var calibracion := Calibracion.new()

var _token := ""
var _codigo := ""
var _jugador := 0
var _pulsos: Array = []   ## [[hora_local, ms], ...]

var _lbl_estado: Label
var _entrada: LineEdit
var _btn_entrar: Button
var _panel_codigo: VBoxContainer
var _panel_juego: VBoxContainer
var _lbl_jugador: Label
var _lbl_marcador: Label
var _lbl_swing: Label
var _btn_empezar: Button


func _ready() -> void:
	theme = UI.tema()
	_cargar_token()
	if calibracion.cargar():
		calibracion.aplicar(detector)
	detector.swing_detected.connect(_on_swing)
	add_child(red)
	red.conectado.connect(_on_conectado)
	red.desconectado.connect(func() -> void: _lbl_estado.text = "Sin conexión. Reintentando…")
	red.mensaje.connect(_on_mensaje)
	_construir_ui()
	if not calibracion.lista:
		_lbl_estado.text = "Consejo: calibra primero en el Laboratorio de swing."


func _physics_process(_delta: float) -> void:
	var t := Red.ahora()
	detector.process_sample(t, Input.get_gyroscope(), Input.get_accelerometer(), Input.get_gravity())
	# Vibraciones programadas por la pantalla (con el reloj sincronizado).
	while _pulsos.size() > 0 and t >= _pulsos[0][0]:
		var p: Array = _pulsos.pop_front()
		if t - p[0] < 0.15:  # si llegó muy tarde, ya no sirve
			Input.vibrate_handheld(p[1])


func _entrar() -> void:
	_codigo = _entrada.text.strip_edges().to_upper()
	if _codigo.length() != 4:
		_lbl_estado.text = "El código tiene 4 letras o números."
		return
	_btn_entrar.disabled = true
	_lbl_estado.text = "Conectando… (la primera vez puede tardar hasta 1 minuto)"
	if red.esta_conectado():
		_on_conectado()
	else:
		red.conectar()


func _on_conectado() -> void:
	if _codigo != "":
		red.enviar({"t": "unir", "codigo": _codigo, "token": _token, "nombre": OS.get_model_name()})


func _on_mensaje(m: Dictionary) -> void:
	match m.get("t"):
		"unido":
			_jugador = int(m.get("jugador", 0))
			_panel_codigo.visible = false
			_panel_juego.visible = true
			_lbl_jugador.text = "Eres el Jugador %d" % _jugador
			_btn_empezar.visible = _jugador == 1
			_lbl_estado.text = "Conectado a la sala " + _codigo
			Input.vibrate_handheld(150)
		"error":
			_btn_entrar.disabled = false
			_lbl_estado.text = str(m.get("msg", "Error"))
			red.cerrar()
		"host_sale":
			_lbl_estado.text = "La pantalla cerró la sala."
			_volver_a_codigo()
		"pulso":
			_programar_pulso(float(m.get("s", 0.0)), int(m.get("ms", 40)))
		"vibrar":
			Input.vibrate_handheld(int(m.get("ms", 60)))
		"estado":
			_lbl_marcador.text = str(m.get("texto", ""))
			_btn_empezar.visible = _jugador == 1 and bool(m.get("puede_empezar", false))


func _programar_pulso(hora_servidor: float, ms: int) -> void:
	_pulsos.append([red.a_local(hora_servidor), ms])
	_pulsos.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _on_swing(s: Dictionary) -> void:
	if _jugador == 0:
		return
	red.enviar({"t": "al_host", "m": {
		"t": "swing",
		"time": red.a_servidor(s.time),
		"power": s.power,
		"side": s.side,
	}})
	_lbl_swing.text = "Swing de %s · potencia %d%%" % [s.side, roundi(s.power * 100.0)]


func _empezar() -> void:
	red.enviar({"t": "al_host", "m": {"t": "empezar"}})


func _volver_a_codigo() -> void:
	_jugador = 0
	_panel_codigo.visible = true
	_panel_juego.visible = false
	_btn_entrar.disabled = false


func _salir() -> void:
	red.cerrar()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_salir()


func _cargar_token() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA)
	_token = cfg.get_value("control", "token", "")
	if _token == "":
		_token = "%x%x" % [randi(), randi()]
		cfg.set_value("control", "token", _token)
		cfg.save(RUTA)


func _construir_ui() -> void:
	var fondo := ColorRect.new()
	fondo.color = Color(0.1, 0.14, 0.24)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)

	var margen := MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right"]:
		margen.add_theme_constant_override("margin_" + lado, 40)
	margen.add_theme_constant_override("margin_top", 90)
	margen.add_theme_constant_override("margin_bottom", 50)
	add_child(margen)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 24)
	margen.add_child(caja)
	caja.add_child(UI.etiqueta("Celular como raqueta", 44, true))

	_panel_codigo = VBoxContainer.new()
	_panel_codigo.add_theme_constant_override("separation", 24)
	caja.add_child(_panel_codigo)
	_panel_codigo.add_child(UI.etiqueta("En la computadora o tele abre la página del juego. Escribe aquí el código que aparece:", 26, true))
	_entrada = LineEdit.new()
	_entrada.placeholder_text = "CÓDIGO"
	_entrada.max_length = 4
	_entrada.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_entrada.custom_minimum_size = Vector2(0, 130)
	_entrada.add_theme_font_size_override("font_size", 72)
	_entrada.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	_entrada.text_changed.connect(func(texto: String) -> void:
		var col := _entrada.caret_column
		_entrada.text = texto.to_upper()
		_entrada.caret_column = col)
	_entrada.text_submitted.connect(func(_t: String) -> void: _entrar())
	_panel_codigo.add_child(_entrada)
	_btn_entrar = UI.boton("Entrar a la sala", _entrar, 110)
	_panel_codigo.add_child(_btn_entrar)

	_panel_juego = VBoxContainer.new()
	_panel_juego.add_theme_constant_override("separation", 24)
	_panel_juego.visible = false
	caja.add_child(_panel_juego)
	_lbl_jugador = UI.etiqueta("", 56, true)
	_panel_juego.add_child(_lbl_jugador)
	_panel_juego.add_child(UI.etiqueta("Mira la pantalla grande. Haz swing cuando suene el TOC o cuando vibre fuerte.", 28, true))
	_lbl_marcador = UI.etiqueta("", 30, true)
	_panel_juego.add_child(_lbl_marcador)
	_lbl_swing = UI.etiqueta("", 24, true)
	_panel_juego.add_child(_lbl_swing)
	_btn_empezar = UI.boton("Empezar partido", _empezar, 110)
	_btn_empezar.visible = false
	_panel_juego.add_child(_btn_empezar)

	_lbl_estado = UI.etiqueta("", 24, true)
	caja.add_child(_lbl_estado)
	var relleno := Control.new()
	relleno.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(relleno)
	caja.add_child(UI.boton("Salir", _salir, 80))
	caja.add_child(UI.etiqueta("Usa correa de muñeca o sujeta firme el celular.", 22, true))
