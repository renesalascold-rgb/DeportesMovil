extends Node3D
## FASE 1 — Tenis contra la computadora.
## Esta pantalla solo DIBUJA y escucha los sensores; las reglas viven en PartidoTenis.

const RADIO_BOLA := 0.17   # mucho más grande que una real (0.033 m) para que se vea

var partido := PartidoTenis.new()
var detector := SwingDetector.new()
var calibracion := Calibracion.new()
var sonidos := Sonidos.new()

var _bola: MeshInstance3D
var _sombra: MeshInstance3D
var _personajes: Array[Node3D] = []
var _raquetas: Array[Node3D] = []
var _lbl_marcador: Label
var _lbl_mensaje: Label
var _lbl_golpe: Label
var _btn_asistencia: Button
var _btn_revancha: Button
var _t_swing_anim := -10.0
var _demo := "--demo" in OS.get_cmdline_user_args()
var _demo_ultimo := -1.0


func _ready() -> void:
	add_child(sonidos)
	var calibrado := calibracion.cargar()
	if calibrado:
		calibracion.aplicar(detector)
	partido.timing_offset = calibracion.timing_offset
	partido.rng.randomize()
	_construir_escena()
	_construir_ui()
	detector.swing_detected.connect(_on_swing)
	partido.sonido.connect(_on_sonido)
	partido.mensaje.connect(func(texto: String) -> void: _lbl_mensaje.text = texto)
	partido.marcador_cambio.connect(func(texto: String) -> void: _lbl_marcador.text = texto)
	partido.golpe_acertado.connect(_on_golpe_acertado)
	partido.termino.connect(_on_termino)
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
	_dibujar(t)


## Modo demo para pruebas en PC (godot -- --demo): un "jugador" automático pega a tiempo.
func _jugar_demo(t: float) -> void:
	var obj := partido.objetivo_jugador()
	if obj != INF and t >= obj and obj != _demo_ultimo:
		_demo_ultimo = obj
		_on_swing({"time": obj + randf_range(-0.1, 0.1), "power": randf(), "side": "derecha"})


func _dibujar(t: float) -> void:
	_bola.visible = partido.bola_visible()
	_sombra.visible = _bola.visible
	if _bola.visible:
		var p := partido.posicion_bola(t)
		_bola.position = p + Vector3(0, RADIO_BOLA, 0)
		_sombra.position = Vector3(p.x, 0.015, p.z)
	for i in 2:
		# La pelota pasa por el lado derecho del personaje (donde lleva la raqueta).
		var lado := -0.55 if i == PartidoTenis.JUGADOR else 0.55
		_personajes[i].position.x = partido.x[i] + lado
	# Pequeña animación de la raqueta de tu personaje al hacer swing.
	var fase := clampf((t - _t_swing_anim) / 0.25, 0.0, 1.0)
	_raquetas[PartidoTenis.JUGADOR].rotation.y = lerpf(-1.2, 1.2, fase) if fase < 1.0 else 0.0


func _on_swing(s: Dictionary) -> void:
	_t_swing_anim = _ahora()
	partido.golpe_jugador(s)


func _on_golpe_acertado(texto: String) -> void:
	_lbl_golpe.text = texto
	Input.vibrate_handheld(60)


func _on_sonido(nombre: String) -> void:
	sonidos.tocar(nombre)
	if nombre == "fallo":
		Input.vibrate_handheld(200)


func _on_termino(_gano: bool) -> void:
	_btn_revancha.visible = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_al_menu()


func _al_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _cambiar_asistencia() -> void:
	partido.asistencia = not partido.asistencia
	_btn_asistencia.text = "Tic-TOC: " + ("sí" if partido.asistencia else "no")


# ------------------------------------------------------------- Escena 3D

func _construir_escena() -> void:
	var entorno := Environment.new()
	entorno.background_mode = Environment.BG_COLOR
	entorno.background_color = Color(0.55, 0.75, 0.92)
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.ambient_light_color = Color.WHITE
	entorno.ambient_light_energy = 0.55
	var mundo := WorldEnvironment.new()
	mundo.environment = entorno
	add_child(mundo)

	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-55, -25, 0)
	add_child(sol)

	var blanco := Color(0.95, 0.95, 0.95)
	_caja(Vector3(24, 0.02, 42), Vector3(0, -0.02, 0), Color(0.3, 0.5, 0.32))      # pasto
	_caja(Vector3(10.97, 0.02, 23.77), Vector3(0, -0.01, 0), Color(0.2, 0.45, 0.68)) # cancha
	var y := 0.006
	for z in [-11.885, 11.885]:
		_caja(Vector3(10.97, 0.01, 0.06), Vector3(0, y, z), blanco)           # fondo
	for xl in [-5.485, 5.485, -4.115, 4.115]:
		_caja(Vector3(0.05, 0.01, 23.77), Vector3(xl, y, 0), blanco)          # laterales
	for z in [-6.40, 6.40]:
		_caja(Vector3(8.23, 0.01, 0.05), Vector3(0, y, z), blanco)            # línea de saque
	_caja(Vector3(0.05, 0.01, 12.8), Vector3(0, y, 0), blanco)                # línea central

	_caja(Vector3(10.06, 0.914, 0.03), Vector3(0, 0.457, 0), Color(0.08, 0.08, 0.08, 0.55))  # red
	_caja(Vector3(10.06, 0.06, 0.05), Vector3(0, 0.914, 0), blanco)
	for xp in [-5.03, 5.03]:
		_caja(Vector3(0.08, 1.07, 0.08), Vector3(xp, 0.535, 0), Color(0.2, 0.2, 0.2))

	var colores := [Color(0.15, 0.35, 0.95), Color(0.9, 0.25, 0.2)]
	for i in 2:
		var cuerpo := Node3D.new()
		cuerpo.position = Vector3(0, 0, PartidoTenis.Z_LINEA[i] + (0.5 if i == 0 else -0.5))
		add_child(cuerpo)
		var capsula := CapsuleMesh.new()
		capsula.radius = 0.3
		capsula.height = 1.7
		capsula.material = _material(colores[i])
		var mi := MeshInstance3D.new()
		mi.mesh = capsula
		mi.position.y = 0.85
		cuerpo.add_child(mi)
		var cabeza := SphereMesh.new()
		cabeza.radius = 0.2
		cabeza.height = 0.4
		cabeza.material = _material(Color(0.95, 0.8, 0.65))
		var mc := MeshInstance3D.new()
		mc.mesh = cabeza
		mc.position.y = 1.9
		cuerpo.add_child(mc)
		# Raqueta: un pivote en la mano con el mango y la cabeza.
		var pivote := Node3D.new()
		pivote.position = Vector3(0.35 if i == 0 else -0.35, 1.0, 0)
		cuerpo.add_child(pivote)
		var raqueta := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.6, 0.05, 0.28)
		rm.material = _material(Color(0.15, 0.15, 0.15))
		raqueta.mesh = rm
		raqueta.position.x = 0.35 if i == 0 else -0.35
		pivote.add_child(raqueta)
		_personajes.append(cuerpo)
		_raquetas.append(pivote)

	var esfera := SphereMesh.new()
	esfera.radius = RADIO_BOLA
	esfera.height = RADIO_BOLA * 2.0
	esfera.material = _material(Color(0.9, 1.0, 0.2), true)
	_bola = MeshInstance3D.new()
	_bola.mesh = esfera
	add_child(_bola)

	var disco := CylinderMesh.new()
	disco.top_radius = 0.2
	disco.bottom_radius = 0.2
	disco.height = 0.005
	disco.material = _material(Color(0, 0, 0, 0.35), true)
	_sombra = MeshInstance3D.new()
	_sombra.mesh = disco
	add_child(_sombra)

	var camara := Camera3D.new()
	camara.keep_aspect = Camera3D.KEEP_WIDTH
	camara.fov = 50.0
	add_child(camara)
	camara.position = Vector3(0, 14.0, 19.5)
	camara.look_at(Vector3(0, 0, -1.5))
	camara.current = true


func _material(color: Color, sin_luz := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if sin_luz:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _caja(tam: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var caja := BoxMesh.new()
	caja.size = tam
	caja.material = _material(color)
	var mi := MeshInstance3D.new()
	mi.mesh = caja
	mi.position = pos
	add_child(mi)
	return mi


# ------------------------------------------------------------- Interfaz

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
	fila.add_theme_constant_override("separation", 16)
	caja.add_child(fila)
	var menu := UI.boton("Menú", _al_menu, 76)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(menu)
	_btn_asistencia = UI.boton("Tic-TOC: sí", _cambiar_asistencia, 76)
	_btn_asistencia.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(_btn_asistencia)
