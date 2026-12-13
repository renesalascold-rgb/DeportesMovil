extends SceneTree
## Prueba de extremo a extremo: la PANTALLA real + un CELULAR simulado por el servidor.
## El celular hace swing justo cuando la pantalla le programa la vibración fuerte (TOC),
## como lo haría una persona. Comprueba que los golpes cuentan y el partido avanza.
## Necesita el servidor:  cd server && node servidor.js
## Ejecutar: godot --headless --path . --script res://tests/prueba_extremo.gd -- --servidor=ws://localhost:8080

var _fallos := 0
var _cel: Red
var _pulsos_fuertes: Array[float] = []
var _vibraciones := 0
var _estados: Array[String] = []
var _golpes := 0


func _initialize() -> void:
	_correr()


func _comprobar(cond: bool, texto: String) -> void:
	print(("  ok    " if cond else "  FALLO ") + texto)
	if not cond:
		_fallos += 1


func _correr() -> void:
	print("Extremo a extremo (pantalla + celular simulado):")
	var pantalla: Node = load("res://scenes/pantalla.tscn").instantiate()
	root.add_child(pantalla)

	var fin := Red.ahora() + 8.0
	while Red.ahora() < fin and pantalla.codigo == "":
		await process_frame
	_comprobar(pantalla.codigo != "", "la pantalla muestra el código %s" % pantalla.codigo)

	_cel = Red.new()
	var cel := _cel
	cel.mensaje.connect(_on_mensaje_celular)
	root.add_child(cel)
	cel.conectar()
	while not cel.esta_conectado():
		await process_frame
	cel.enviar({"t": "unir", "codigo": pantalla.codigo, "token": "e2e"})
	fin = Red.ahora() + 3.0
	while Red.ahora() < fin and not pantalla.conectados.has(1):
		await process_frame
	_comprobar(pantalla.conectados.has(1), "la pantalla ve al Jugador 1 conectado")
	while not cel.sincronizado:
		await process_frame

	# El celular pide empezar (botón "Empezar partido").
	cel.enviar({"t": "al_host", "m": {"t": "empezar"}})

	# Simula a la persona: hace swing en cada vibración fuerte, con 60 ms de retraso humano.
	# En el partido deja pasar una de cada 4 pelotas para que haya puntos.
	var hechos := {}
	fin = Red.ahora() + 45.0
	var conectado_senal := false
	while Red.ahora() < fin:
		if not conectado_senal and pantalla.fase == 3:  # Fase.PARTIDO
			conectado_senal = true
			pantalla.partido.golpe_acertado.connect(_on_golpe)
		var t := Red.ahora()
		for p in _pulsos_fuertes:
			if t >= p + 0.06 and not hechos.has(p):
				hechos[p] = true
				if pantalla.fase == 3 and hechos.size() % 4 == 0:
					continue
				cel.enviar({"t": "al_host", "m": {"t": "swing", "time": cel.a_servidor(p + 0.06), "power": 0.5, "side": "derecha"}})
		await process_frame

	_comprobar(pantalla.fase == 3 or pantalla.fase == 4, "pasó el calentamiento y se juega el partido")
	_comprobar(absf(pantalla.desfases[0] - 0.06) < 0.03, "el calentamiento midió el retraso (%+d ms, real +60 ms)" % roundi(pantalla.desfases[0] * 1000))
	_comprobar(_golpes >= 5, "los swings del celular cuentan como golpes (%d)" % _golpes)
	_comprobar(_vibraciones >= 5, "el celular recibe vibración al pegar (%d)" % _vibraciones)
	var p: Array = pantalla.partido.puntos
	var j: Array = pantalla.partido.juegos
	_comprobar(j[0] + j[1] + p[0] + p[1] > 0, "el marcador avanza (juegos %d-%d, puntos %d-%d)" % [j[0], j[1], p[0], p[1]])
	_comprobar(_estados.size() > 0, "el celular recibe el marcador")

	print("RESULTADO: ", "OK" if _fallos == 0 else "%d FALLO(S)" % _fallos)
	quit(1 if _fallos > 0 else 0)


func _on_golpe(_lado: int, _texto: String) -> void:
	_golpes += 1


func _on_mensaje_celular(m: Dictionary) -> void:
	match m.get("t"):
		"pulso":
			if int(m.get("ms", 0)) >= 90:
				_pulsos_fuertes.append(_cel.a_local(float(m.get("s", 0.0))))
		"vibrar":
			_vibraciones += 1
		"estado":
			_estados.append(str(m.get("texto", "")))
