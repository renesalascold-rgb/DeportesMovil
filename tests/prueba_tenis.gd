extends SceneTree
## Pruebas de la física de la pelota y de las reglas del tenis.
## Ejecutar: godot --headless --path . --script res://tests/prueba_tenis.gd

var _fallos := 0


func _init() -> void:
	_prueba_trayectoria()
	_prueba_marcador()
	_prueba_partido_completo()
	_prueba_jugador_que_no_pega()
	_prueba_dos_personas()
	_prueba_dificultad()
	print("RESULTADO: ", "OK" if _fallos == 0 else "%d FALLO(S)" % _fallos)
	quit(1 if _fallos > 0 else 0)


func _comprobar(cond: bool, texto: String) -> void:
	print(("  ok    " if cond else "  FALLO ") + texto)
	if not cond:
		_fallos += 1


func _prueba_trayectoria() -> void:
	print("Trayectoria:")
	var t := Tiro.crear(10.0, Vector3(0.5, 1.0, 11.5), Vector2(-2.0, -8.0), 1.0, 0)
	_comprobar(t.posicion(11.0).distance_to(Vector3(-2.0, 0.0, -8.0)) < 0.001, "bota donde se apuntó y a tiempo")
	_comprobar(t.posicion(10.0).distance_to(Vector3(0.5, 1.0, 11.5)) < 0.001, "sale desde el punto de golpe")
	_comprobar(t.pasa_la_red(0.914), "pasa la red")
	var tz := t.tiempo_en_z(-11.5)
	_comprobar(tz > 11.0 and tz < 12.5, "llega al rival después de botar (%.2f s)" % tz)
	_comprobar(t.posicion(tz).y > 0.3, "llega a una altura golpeable (%.2f m)" % t.posicion(tz).y)
	var baja := Tiro.crear(0.0, Vector3(0, 0.3, 11.5), Vector2(0, -3.0), 0.5, 0)
	_comprobar(not baja.pasa_la_red(0.914), "un tiro muy bajo pega en la red")
	# Los tiros extremos del jugador también deben pasar la red.
	var m := PartidoTenis.new()
	for p in [0.0, 0.5, 1.0]:
		var dur: float = lerpf(1.35, 0.7, p)
		var zd: float = -lerpf(5.5, 10.8, p)
		var tr := m._crear_tiro(0.0, Vector3(0, 0.6, 11.5), Vector2(3.4, zd), dur, 0)
		_comprobar(tr.pasa_la_red(0.914), "tiro con potencia %d%% pasa la red" % roundi(p * 100))


func _prueba_marcador() -> void:
	print("Marcador:")
	var m := PartidoTenis.new()
	m.iniciar(0.0)
	for i in 3:
		m._punto(PartidoTenis.JUGADOR, "", 0.0)
	for i in 3:
		m._punto(PartidoTenis.CPU, "", 0.0)
	_comprobar(m.texto_marcador().contains("Iguales"), "40-40 son iguales")
	m._punto(PartidoTenis.CPU, "", 0.0)
	_comprobar(m.texto_marcador().contains("Ventaja CPU"), "ventaja para la CPU")
	m._punto(PartidoTenis.JUGADOR, "", 0.0)
	m._punto(PartidoTenis.JUGADOR, "", 0.0)
	m._punto(PartidoTenis.JUGADOR, "", 0.0)
	_comprobar(m.juegos[0] == 1 and m.juegos[1] == 0, "tras ventaja y punto, juego para ti")
	_comprobar(m.sacador == PartidoTenis.CPU, "cambia el saque")


## Un jugador perfecto contra la CPU: el partido debe terminar y ganarlo.
func _prueba_partido_completo() -> void:
	print("Partido simulado (jugador perfecto):")
	var m := PartidoTenis.new()
	m.rng.seed = 12345
	var fin: Array = []
	var golpes := [0]
	m.termino.connect(func(ganador: int) -> void: fin.append(ganador == 0))
	m.golpe_acertado.connect(func(_l: int, _t: String) -> void: golpes[0] += 1)
	m.iniciar(0.0)
	var t := 0.0
	var ultimo_objetivo := -1.0
	while t < 3000.0 and fin.is_empty():
		t += 1.0 / 60.0
		var obj := m.objetivo_jugador()
		if obj != INF and t >= obj and obj != ultimo_objetivo:
			ultimo_objetivo = obj
			m.golpe_jugador({"time": obj, "power": 0.5, "side": "derecha"})
		m.update(t)
	_comprobar(fin.size() == 1, "el partido termina (%.0f s simulados)" % t)
	_comprobar(fin.size() == 1 and fin[0], "el jugador perfecto gana %d-%d" % [m.juegos[0], m.juegos[1]])
	_comprobar(golpes[0] > 12, "hubo peloteo (%d golpes tuyos)" % golpes[0])


## Si nunca haces swing, la CPU gana.
func _prueba_jugador_que_no_pega() -> void:
	print("Partido simulado (sin swings):")
	var m := PartidoTenis.new()
	m.rng.seed = 7
	var fin: Array = []
	m.termino.connect(func(ganador: int) -> void: fin.append(ganador == 0))
	m.iniciar(0.0)
	var t := 0.0
	while t < 3000.0 and fin.is_empty():
		t += 1.0 / 60.0
		m.update(t)
	_comprobar(fin.size() == 1 and not fin[0], "la CPU gana %d-%d" % [m.juegos[1], m.juegos[0]])


## Dos personas (dos celulares, una pantalla): ambos lados pegan perfecto.
func _prueba_dos_personas() -> void:
	print("Partido de 2 personas:")
	var m := PartidoTenis.new()
	m.rng.seed = 99
	m.humano = [true, true]
	m.nombres = ["Jugador 1", "Jugador 2"]
	var fin: Array = []
	var avisos := [0, 0]
	var hacia_lado0 := [0]
	m.termino.connect(func(g: int) -> void: fin.append(g))
	m.aviso.connect(func(lado: int, _t: float, _f: bool) -> void: avisos[lado] += 1)
	var t := 0.0
	m.iniciar(0.0)
	var ultimo := [-1.0, -1.0]
	var falla_cada := 9
	var golpes := 0
	while t < 3000.0 and fin.is_empty():
		t += 1.0 / 60.0
		for lado in 2:
			var obj := m.objetivo(lado)
			if obj != INF and t >= obj and obj != ultimo[lado]:
				ultimo[lado] = obj
				golpes += 1
				# Cada tantos golpes, alguien pega tarde para que haya puntos.
				var tarde := 0.4 if golpes % falla_cada == 0 else 0.0
				m.golpe(lado, {"time": obj + tarde, "power": 0.6, "side": "derecha"})
				if lado == 1 and m.tiro != null and m.tiro.golpeador == 1 and m.tiro.punto_bote().z > 0.0:
					hacia_lado0[0] += 1
		m.update(t)
	_comprobar(fin.size() == 1, "el partido termina con ganador (Jugador %d)" % (fin[0] + 1 if fin.size() > 0 else 0))
	_comprobar(hacia_lado0[0] > 5, "el jugador 2 manda la pelota hacia el lado del jugador 1")
	_comprobar(avisos[0] > 5 and avisos[1] > 5, "ambos reciben avisos para vibrar (%d y %d)" % avisos)


func _prueba_dificultad() -> void:
	print("Dificultad:")
	var m := PartidoTenis.new()
	m.configurar_dificultad(PartidoTenis.Dificultad.FACIL)
	var facil := [m.ventana, m.factor_duracion]
	m.configurar_dificultad(PartidoTenis.Dificultad.DIFICIL)
	_comprobar(facil[0] > m.ventana, "en Fácil la ventana para pegar es más amplia (%.2f vs %.2f s)" % [facil[0], m.ventana])
	_comprobar(facil[1] > m.factor_duracion, "en Fácil la pelota va más lenta")
	# En Fácil, un golpe 250 ms tarde todavía cuenta.
	var f := PartidoTenis.new()
	f.rng.seed = 3
	f.configurar_dificultad(PartidoTenis.Dificultad.FACIL)
	var ok := [false]
	f.golpe_acertado.connect(func(_l: int, _t: String) -> void: ok[0] = true)
	f.iniciar(0.0)
	var t := 0.0
	while t < 5.0 and f.objetivo(0) == INF:
		t += 1.0 / 60.0
		f.update(t)
	f.golpe(0, {"time": f.objetivo(0) + 0.25, "power": 0.5, "side": "derecha"})
	_comprobar(ok[0], "en Fácil un saque 250 ms tarde sí cuenta")
