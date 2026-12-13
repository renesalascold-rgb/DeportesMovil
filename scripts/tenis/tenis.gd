extends Node3D
## Tenis en el celular (modo solo, contra la CPU).
## Esta pantalla solo dibuja y escucha los sensores; las reglas viven en PartidoTenis.

const RUTA_AJUSTES := "user://ajustes.cfg"

var partido := PartidoTenis.new()
var detector := SwingDetector.new()
var calibracion := Calibracion.new()
var sonidos := Sonidos.new()
var cancha := CanchaTenis.new()

var _lbl_marcador: Label
var _lbl_mensaje: Label
var _lbl_golpe: Label
var _btn_asistencia: Button
var _btn_dificultad: Button
var _btn_revancha: Button
var _demo := "--demo" in OS.get_cmdline_user_args()
var _demo_ultimo := -1.0


func _ready() -> void:
	add_child(sonidos)
	add_child(cancha)
	var calibrado := calibracion.cargar()
	if calibrado:
		calibracion.aplicar(detector)
	partido.timing_offset = calibracion.timing_offset
	partido.rng.randomize()
	partido.configurar_dificultad(_dificultad_guardada())
	_construir_ui()
	detector.swing_detected.connect(_on_swing)
	partido.sonido.connect(_on_sonido)
	partido.mensaje.connect(func(texto: String) -> void: _lbl_mensaje.text = texto)
	partido.marcador_cambio.connect(func(texto: String) -> void: _lbl_marcador.text = texto)
	partido.golpe_acertado.connect(_on_golpe_acertado)
	partido.termino.connect(func(_g: int) -> void: _btn_revancha.visible = true)
	partido.iniciar(_ahora())
	if not calibrado:
		_lbl_golpe.text = "Aviso: no has calibrado. Ve al laboratorio para que el swing se detecte bien."


static func _ahora() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


func _physics_process(_delta: float) -> void:
	var t := _ahora()
	detector.process_sample(t, Input.get_gyroscope(), Input.get_accelerometer(), Input.get_gravity())
	if _demo:
		_jugar_demo(t)
	partido.update(t)
	cancha.actualizar(partido, t)


## Modo demo para pruebas en PC (godot -- --demo): un "jugador" automático pega a tiempo.
func _jugar_demo(t: float) -> void:
	var obj := partido.objetivo_jugador()
	if obj != INF and t >= obj and obj != _demo_ultimo:
		_demo_ultimo = obj
		_on_swing({"time": obj + randf_range(-0.1, 0.1), "power": randf(), "side": "derecha"})


func _on_swing(s: Dictionary) -> void:
	cancha.animar_swing(PartidoTenis.JUGADOR, _ahora())
	partido.golpe_jugador(s)


func _on_golpe_acertado(_lado: int, texto: String) -> void:
	_lbl_golpe.text = texto
	Input.vibrate_handheld(60)


func _on_sonido(nombre: String) -> void:
	sonidos.tocar(nombre)
	if nombre == "fallo":
		Input.vibrate_handheld(200)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_al_menu()


func _al_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _cambiar_asistencia() -> void:
	partido.asistencia = not partido.asistencia
	_btn_asistencia.text = "Tic-TOC: " + ("sí" if partido.asistencia else "no")


func _cambiar_dificultad() -> void:
	var nivel := (partido.dificultad + 1) % 3
	var cfg := ConfigFile.new()
	cfg.load(RUTA_AJUSTES)
	cfg.set_value("tenis", "dificultad", nivel)
	cfg.save(RUTA_AJUSTES)
	get_tree().reload_current_scene()  # nuevo partido con la nueva dificultad


func _dificultad_guardada() -> int:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_AJUSTES)
	return cfg.get_value("tenis", "dificultad", PartidoTenis.Dificultad.FACIL)


func _construir_ui() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UI.tema()
	capa.add_child(raiz)

	var margen := MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	margen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for lado in ["left", "right", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 20)
	margen.add_theme_constant_override("margin_top", 50)
	raiz.add_child(margen)

	var caja := VBoxContainer.new()
	caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caja.add_theme_constant_override("separation", 12)
	margen.add_child(caja)

	_lbl_marcador = UI.etiqueta_juego("", 30)
	caja.add_child(_lbl_marcador)
	_lbl_mensaje = UI.etiqueta_juego("", 44)
	caja.add_child(_lbl_mensaje)
	_lbl_golpe = UI.etiqueta_juego("", 26)
	caja.add_child(_lbl_golpe)

	var relleno := Control.new()
	relleno.size_flags_vertical = Control.SIZE_EXPAND_FILL
	relleno.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caja.add_child(relleno)

	_btn_revancha = UI.boton("Revancha", func() -> void: get_tree().reload_current_scene(), 100)
	_btn_revancha.visible = false
	caja.add_child(_btn_revancha)

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	caja.add_child(fila)
	var menu := UI.boton("Menú", _al_menu, 76)
	_btn_dificultad = UI.boton(PartidoTenis.NOMBRES_DIFICULTAD[partido.dificultad], _cambiar_dificultad, 76)
	_btn_asistencia = UI.boton("Tic-TOC: sí", _cambiar_asistencia, 76)
	for b in [menu, _btn_dificultad, _btn_asistencia]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(b)
