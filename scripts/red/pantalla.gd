extends Node3D
## PANTALLA ANFITRIONA: la computadora (o tele/proyector) que muestra el juego
## y MANDA en la partida. Los celulares solo mandan sus swings.
##
## Flujo: conectar -> sala con código -> calentamiento (mide el desfase de cada
## jugador) -> partido -> revancha o volver a la sala.

enum Fase { CONECTANDO, SALA, CALENTAMIENTO, PARTIDO, FIN }
const TOQUES_CALENTAMIENTO := 4

var red := Red.new()
var sonidos := Sonidos.new()
var cancha := CanchaTenis.new()
var partido := PartidoTenis.new()

var fase := Fase.CONECTANDO
var codigo := ""
var conectados := {}            ## número de jugador -> true
var dificultad := PartidoTenis.Dificultad.FACIL
var desfases := [0.0, 0.0]      ## por lado de la cancha
var _demo := "--demo" in OS.get_cmdline_user_args()
var _demo_ultimo := [-1.0, -1.0]

# Calentamiento
var _tocs: Array[float] = []
var _pitidos_cal: Array = []
var _medidas := {}              ## jugador -> [desfases medidos]
var _t_fin_cal := 0.0

# Interfaz
var _panel_sala: PanelContainer
var _lbl_codigo: Label
var _lbl_jugadores: Label
var _lbl_estado: Label
var _btn_empezar: Button
var _hud: VBoxContainer
var _lbl_marcador: Label
var _lbl_mensaje: Label
var _lbl_golpe: Label
var _btn_terminar: Button
var _fila_fin: HBoxContainer


func _ready() -> void:
	# En pantallas horizontales (PC, tele) se agranda la interfaz para verla de lejos.
	get_viewport().size_changed.connect(_ajustar_escala)
	_ajustar_escala()
	add_child(sonidos)
	add_child(cancha)
	add_child(red)
	_construir_ui()
	red.conectado.connect(func() -> void: red.enviar({"t": "crear"}))
	red.desconectado.connect(_on_desconectado)
	red.mensaje.connect(_on_mensaje)
	red.conectar()
	_poner_fase(Fase.CONECTANDO)


func _process(_delta: float) -> void:
	var t := Red.ahora()
	if fase == Fase.CALENTAMIENTO:
		_actualizar_calentamiento(t)
	if _demo:
		_jugar_demo(t)
	if fase == Fase.PARTIDO or fase == Fase.FIN:
		partido.update(t)
	cancha.actualizar(partido, t)


# ------------------------------------------------------------- Red

func _on_desconectado() -> void:
	if fase != Fase.CONECTANDO:
		_lbl_estado.text = "Se perdió la conexión con el servidor. Reconectando…"
	codigo = ""
	conectados.clear()
	_poner_fase(Fase.CONECTANDO)


func _on_mensaje(m: Dictionary) -> void:
	match m.get("t"):
		"sala":
			codigo = str(m.get("codigo", ""))
			conectados.clear()
			if _demo:
				conectados[1] = true
				get_tree().create_timer(2.0).timeout.connect(_empezar)
			_poner_fase(Fase.SALA)
		"control_entra":
			conectados[int(m.get("jugador", 0))] = true
			sonidos.tocar("punto")
			_actualizar_sala()
		"control_sale":
			conectados.erase(int(m.get("jugador", 0)))
			_actualizar_sala()
			if fase == Fase.PARTIDO:
				_lbl_golpe.text = "Se desconectó el Jugador %d. Puede volver a entrar con el mismo código." % int(m.get("jugador", 0))
		"de":
			var j := int(m.get("jugador", 0))
			var dato: Dictionary = m.get("m", {})
			match dato.get("t"):
				"swing":
					_on_swing_remoto(j, dato)
				"empezar":
					if j == 1 and (fase == Fase.SALA or fase == Fase.FIN):
						_empezar()


func _para(jugador: int, m: Dictionary) -> void:
	red.enviar({"t": "para", "jugador": jugador, "m": m})


func _enviar_estado(texto: String) -> void:
	_para(0, {"t": "estado", "texto": texto, "puede_empezar": fase == Fase.SALA or fase == Fase.FIN})


static func _lado_de(jugador: int) -> int:
	return jugador - 1 if jugador == 1 or jugador == 2 else -1


static func _jugador_de(lado: int) -> int:
	return lado + 1


# ------------------------------------------------------------- Swings

func _on_swing_remoto(j: int, dato: Dictionary) -> void:
	var lado := _lado_de(j)
	if lado < 0:
		return
	var t_local := red.a_local(float(dato.get("time", 0.0)))
	cancha.animar_swing(lado, Red.ahora())
	if fase == Fase.CALENTAMIENTO:
		_medir_calentamiento(j, t_local)
	elif fase == Fase.PARTIDO and partido.humano[lado]:
		partido.golpe(lado, {
			"time": t_local,
			"power": float(dato.get("power", 0.5)),
			"side": str(dato.get("side", "derecha")),
		})


## Modo demo (godot -- --demo): jugadores automáticos, para probar sin celulares.
func _jugar_demo(t: float) -> void:
	if fase == Fase.CALENTAMIENTO:
		for toc in _tocs:
			if t >= toc and toc > _demo_ultimo[0]:
				_demo_ultimo[0] = toc
				_medir_calentamiento(1, toc + 0.08)
	elif fase == Fase.PARTIDO:
		for lado in 2:
			var obj := partido.objetivo(lado)
			if obj != INF and t >= obj and obj != _demo_ultimo[lado]:
				_demo_ultimo[lado] = obj
				cancha.animar_swing(lado, t)
				partido.golpe(lado, {"time": obj + randf_range(-0.1, 0.1), "power": randf(), "side": "derecha"})


# ------------------------------------------------------------- Calentamiento

func _empezar() -> void:
	if conectados.is_empty():
		_lbl_estado.text = "Primero conecta al menos un celular."
		return
	_medidas.clear()
	_tocs.clear()
	_pitidos_cal.clear()
	var t0 := Red.ahora() + 1.0
	for k in TOQUES_CALENTAMIENTO:
		var toc := t0 + 1.0 + k * 1.6
		_tocs.append(toc)
		for p in [[toc - 1.0, false], [toc - 0.5, false], [toc, true]]:
			_pitidos_cal.append(p)
			_para(0, {"t": "pulso", "s": red.a_servidor(p[0]), "ms": 90 if p[1] else 30})
	_t_fin_cal = _tocs[-1] + 1.0
	_poner_fase(Fase.CALENTAMIENTO)
	_lbl_mensaje.text = "Calentamiento: haz swing en cada TOC (%d veces)" % TOQUES_CALENTAMIENTO
	_lbl_golpe.text = "Así medimos el retraso de tu celular y de esta pantalla."
	_enviar_estado("Calentamiento: haz swing en cada TOC")


func _actualizar_calentamiento(t: float) -> void:
	while _pitidos_cal.size() > 0 and t >= _pitidos_cal[0][0]:
		var p: Array = _pitidos_cal.pop_front()
		sonidos.tocar("toc" if p[1] else "tic")
	if t >= _t_fin_cal:
		_terminar_calentamiento()


func _medir_calentamiento(j: int, t_local: float) -> void:
	var mejor := INF
	for toc in _tocs:
		if absf(t_local - toc) < absf(mejor):
			mejor = t_local - toc
	if absf(mejor) > 0.5:
		return
	if not _medidas.has(j):
		_medidas[j] = []
	_medidas[j].append(mejor)
	_lbl_golpe.text = "Jugador %d: %+d ms" % [j, roundi(mejor * 1000.0)]


func _terminar_calentamiento() -> void:
	var resumen: Array[String] = []
	for j in [1, 2]:
		var lado := _lado_de(j)
		desfases[lado] = 0.0
		var lista: Array = _medidas.get(j, [])
		if lista.size() >= 2:
			lista.sort()
			desfases[lado] = clampf(lista[lista.size() / 2], -0.35, 0.35)
		if conectados.has(j):
			resumen.append("J%d: %+d ms" % [j, roundi(desfases[lado] * 1000.0)])
	_lbl_golpe.text = "Desfase medido · " + ", ".join(resumen)
	_iniciar_partido()


# ------------------------------------------------------------- Partido

func _iniciar_partido() -> void:
	partido = PartidoTenis.new()
	var dos := conectados.has(1) and conectados.has(2)
	partido.humano = [true, dos]
	partido.nombres = ["Jugador 1", "Jugador 2"] if dos else ["Tú", "CPU"]
	partido.desfase = desfases.duplicate()
	partido.espera_deteccion = 0.9  # el swing tarda un poco más en llegar por internet
	partido.configurar_dificultad(dificultad)
	partido.rng.randomize()
	partido.sonido.connect(sonidos.tocar)
	partido.mensaje.connect(func(texto: String) -> void: _lbl_mensaje.text = texto)
	partido.marcador_cambio.connect(func(texto: String) -> void:
		_lbl_marcador.text = texto
		_enviar_estado(texto))
	partido.golpe_acertado.connect(func(lado: int, texto: String) -> void:
		_lbl_golpe.text = (partido.nombres[lado] + " · " if dos else "") + texto
		_para(_jugador_de(lado), {"t": "vibrar", "ms": 70}))
	partido.aviso.connect(func(lado: int, t: float, fuerte: bool) -> void:
		_para(_jugador_de(lado), {"t": "pulso", "s": red.a_servidor(t), "ms": 90 if fuerte else 30}))
	partido.termino.connect(func(_g: int) -> void:
		_poner_fase(Fase.FIN)
		_enviar_estado(partido.texto_marcador()))
	_poner_fase(Fase.PARTIDO)
	partido.iniciar(Red.ahora())


func _terminar_partido() -> void:
	partido = PartidoTenis.new()
	_poner_fase(Fase.SALA)


# ------------------------------------------------------------- Interfaz

func _poner_fase(nueva: Fase) -> void:
	fase = nueva
	_panel_sala.visible = fase == Fase.CONECTANDO or fase == Fase.SALA
	_hud.visible = not _panel_sala.visible
	_btn_terminar.visible = fase == Fase.PARTIDO or fase == Fase.CALENTAMIENTO
	_fila_fin.visible = fase == Fase.FIN
	if fase == Fase.CONECTANDO:
		_lbl_codigo.text = "····"
		_lbl_estado.text = "Conectando con el servidor… La primera vez del día puede tardar hasta 1 minuto."
	_actualizar_sala()


func _actualizar_sala() -> void:
	if fase == Fase.SALA:
		_lbl_codigo.text = codigo
		_lbl_estado.text = ""
	var lineas: Array[String] = []
	for j in [1, 2]:
		lineas.append("Jugador %d: %s" % [j, "conectado" if conectados.has(j) else "esperando…"])
	_lbl_jugadores.text = "\n".join(lineas)
	var dos := conectados.has(1) and conectados.has(2)
	_btn_empezar.disabled = conectados.is_empty()
	_btn_empezar.text = "Empezar: Jugador 1 contra Jugador 2" if dos else "Empezar: 1 jugador contra la CPU"
	if fase == Fase.SALA:
		_enviar_estado("Sala %s · %s" % [codigo, "listos para empezar" if not conectados.is_empty() else ""])


func _ajustar_escala() -> void:
	var tam := get_window().size
	get_window().content_scale_size = Vector2i(1280, 720) if tam.x > tam.y else Vector2i(720, 1280)


func _elegir_dificultad(nivel: int) -> void:
	dificultad = nivel


func _construir_ui() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UI.tema()
	capa.add_child(raiz)

	# --- Panel de la sala (centrado) ---
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(centro)
	_panel_sala = PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.05, 0.08, 0.12, 0.88)
	estilo.set_corner_radius_all(24)
	estilo.set_content_margin_all(36)
	_panel_sala.add_theme_stylebox_override("panel", estilo)
	
	centro.add_child(_panel_sala)

	var columnas := HBoxContainer.new()
	columnas.add_theme_constant_override("separation", 48)
	_panel_sala.add_child(columnas)

	# Columna izquierda: código e instrucciones.
	var izq := VBoxContainer.new()
	izq.add_theme_constant_override("separation", 10)
	izq.custom_minimum_size = Vector2(480, 0)
	izq.alignment = BoxContainer.ALIGNMENT_CENTER
	columnas.add_child(izq)
	izq.add_child(UI.etiqueta("Deportes Móvil · Tenis", 38, true))
	izq.add_child(UI.etiqueta("Código de la sala", 26, true))
	_lbl_codigo = UI.etiqueta("····", 120, true)
	_lbl_codigo.add_theme_color_override("font_color", Color(1.0, 0.92, 0.3))
	izq.add_child(_lbl_codigo)
	izq.add_child(UI.etiqueta("En tu celular abre Deportes Móvil, toca «Jugar con pantalla» y escribe este código.", 24, true))

	# Columna derecha: jugadores, dificultad y botones.
	var der := VBoxContainer.new()
	der.add_theme_constant_override("separation", 14)
	der.custom_minimum_size = Vector2(480, 0)
	der.alignment = BoxContainer.ALIGNMENT_CENTER
	columnas.add_child(der)
	_lbl_jugadores = UI.etiqueta("", 30, true)
	der.add_child(_lbl_jugadores)
	der.add_child(UI.etiqueta("Dificultad", 22, true))
	var fila_dif := HBoxContainer.new()
	fila_dif.add_theme_constant_override("separation", 8)
	der.add_child(fila_dif)
	var grupo := ButtonGroup.new()
	for nivel in 3:
		var b := UI.boton(PartidoTenis.NOMBRES_DIFICULTAD[nivel], _elegir_dificultad.bind(nivel), 64)
		b.toggle_mode = true
		b.button_group = grupo
		b.button_pressed = nivel == dificultad
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila_dif.add_child(b)
	_btn_empezar = UI.boton("Empezar", _empezar, 84)
	der.add_child(_btn_empezar)
	var fila_extra := HBoxContainer.new()
	fila_extra.add_theme_constant_override("separation", 8)
	der.add_child(fila_extra)
	var completa := UI.boton("Pantalla completa", _pantalla_completa, 60)
	completa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_extra.add_child(completa)
	if not OS.has_feature("web"):
		var volver := UI.boton("Menú", _al_menu, 60)
		volver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila_extra.add_child(volver)
	_lbl_estado = UI.etiqueta("", 22, true)
	der.add_child(_lbl_estado)

	# --- Marcador y mensajes durante el partido ---
	var margen := MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	margen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for lado in ["left", "right", "bottom", "top"]:
		margen.add_theme_constant_override("margin_" + lado, 24)
	raiz.add_child(margen)
	_hud = VBoxContainer.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_constant_override("separation", 10)
	margen.add_child(_hud)
	_lbl_marcador = UI.etiqueta_juego("", 34)
	_hud.add_child(_lbl_marcador)
	_lbl_mensaje = UI.etiqueta_juego("", 52)
	_hud.add_child(_lbl_mensaje)
	_lbl_golpe = UI.etiqueta_juego("", 28)
	_hud.add_child(_lbl_golpe)
	var relleno := Control.new()
	relleno.size_flags_vertical = Control.SIZE_EXPAND_FILL
	relleno.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(relleno)
	_fila_fin = HBoxContainer.new()
	_fila_fin.add_theme_constant_override("separation", 16)
	_fila_fin.alignment = BoxContainer.ALIGNMENT_CENTER
	_hud.add_child(_fila_fin)
	_fila_fin.add_child(UI.boton("  Revancha  ", _iniciar_partido, 90))
	_fila_fin.add_child(UI.boton("  Volver a la sala  ", _terminar_partido, 90))
	_btn_terminar = UI.boton("Terminar partido", _terminar_partido, 60)
	_btn_terminar.size_flags_horizontal = Control.SIZE_SHRINK_END
	_hud.add_child(_btn_terminar)


func _pantalla_completa() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _al_menu() -> void:
	red.cerrar()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_al_menu()
