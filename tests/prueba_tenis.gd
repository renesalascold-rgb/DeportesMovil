extends SceneTree
## Pruebas de la física de la pelota y de las reglas del tenis.
## Ejecutar: godot --headless --path . --script res://tests/prueba_tenis.gd

var _fallos := 0


func _init() -> void:
	_prueba_trayectoria()
	_prueba_marcador()
	_prueba_partido_completo()
	_prueba_jugador_que_no_pega()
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
	m.termino.connect(func(gano: bool) -> void: fin.append(gano))
	m.golpe_acertado.connect(func(_t: String) -> void: golpes[0] += 1)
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
	m.termino.connect(func(gano: bool) -> void: fin.append(gano))
	m.iniciar(0.0)
	var t := 0.0
	while t < 3000.0 and fin.is_empty():
		t += 1.0 / 60.0
		m.update(t)
	_comprobar(fin.size() == 1 and not fin[0], "la CPU gana %d-%d" % [m.juegos[1], m.juegos[0]])
