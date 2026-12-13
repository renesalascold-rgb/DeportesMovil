class_name PartidoTenis
extends RefCounted
## Reglas y lógica de un partido de tenis 1 vs 1, sin gráficos.
## La pantalla solo lee el estado (posición de la pelota, jugadores, marcador).
## La misma lógica servirá después para el modo en línea.
##
## Cómo se juega:
##  - Tu personaje corre solo hacia la pelota. Tú solo decides CUÁNDO y QUÉ TAN FUERTE.
##  - Pegar temprano manda la pelota cruzada; tarde, paralela.
##  - Más potencia = más rápida y profunda, pero con más riesgo de que salga.

signal sonido(nombre: String)
signal mensaje(texto: String)
signal marcador_cambio(texto: String)
signal golpe_acertado(texto: String)
signal termino(gano_jugador: bool)

enum Estado { ENTRE_PUNTOS, SAQUE_JUGADOR, SAQUE_CPU, PELOTEO, TERMINADO }

const JUGADOR := 0
const CPU := 1
const Z_LINEA := [11.5, -11.5]   ## donde cada jugador le pega a la pelota
const MITAD_ANCHO := 4.115       ## cancha de individuales
const MITAD_LARGO := 11.885
const LINEA_SAQUE := 6.40
const ALTURA_RED := 0.914
const ALTURA_SAQUE := 2.6
const VENTANA := 0.15            ## ±150 ms para que el golpe cuente
const IGNORAR_ANTES := 0.4       ## swings más tempranos que esto se ignoran
const ESPERA_DETECCION := 0.6    ## margen para que el detector termine el swing
const VEL_JUGADOR := 9.0         ## m/s
const VEL_CPU := 5.5             ## m/s: los tiros con ángulo le ganan
const ALCANCE_CPU := 0.9         ## m

var juegos_para_ganar := 3
var asistencia := true           ## tic-TOC que marca cuándo pegar
var timing_offset := 0.0         ## desfase medido en el laboratorio
var rng := RandomNumberGenerator.new()

var estado := Estado.ENTRE_PUNTOS
var tiro: Tiro = null
var receptor := CPU
var t_golpe := INF               ## cuándo debe pegar el receptor
var sacador := JUGADOR
var puntos := [0, 0]
var juegos := [0, 0]
var x := [0.0, 0.0]              ## posición lateral de cada jugador
var x_meta := [0.0, 0.0]

var _t_siguiente := 0.0
var _t_saque := 0.0
var _t_ultimo := 0.0
var _faltas := 0
var _pitidos: Array = []         ## [[tiempo, sonido], ...]
var _boto := false
var _t_red := INF
var _pasa_red := true
var _t_congelar := INF
var _dificultad_tiro := 0.0


func iniciar(t: float) -> void:
	estado = Estado.ENTRE_PUNTOS
	puntos = [0, 0]
	juegos = [0, 0]
	sacador = JUGADOR
	_faltas = 0
	_t_ultimo = t
	_t_siguiente = t + 1.5
	marcador_cambio.emit(texto_marcador())
	mensaje.emit("¡A jugar! Sacas tú.")


func update(t: float) -> void:
	var dt := clampf(t - _t_ultimo, 0.0, 0.1)
	_t_ultimo = t
	x[JUGADOR] = move_toward(x[JUGADOR], x_meta[JUGADOR], VEL_JUGADOR * dt)
	x[CPU] = move_toward(x[CPU], x_meta[CPU], VEL_CPU * dt)
	while _pitidos.size() > 0 and t >= _pitidos[0][0]:
		sonido.emit(_pitidos.pop_front()[1])
	match estado:
		Estado.ENTRE_PUNTOS:
			if t >= _t_siguiente:
				_preparar_saque(t)
		Estado.SAQUE_JUGADOR:
			if t > _t_saque + ESPERA_DETECCION:
				_falta(t, "No sacaste a tiempo")
		Estado.SAQUE_CPU:
			if t >= _t_saque:
				_saca_cpu(t)
		Estado.PELOTEO:
			_actualizar_peloteo(t)


## Momento en que el jugador debe pegar (INF si no le toca).
func objetivo_jugador() -> float:
	if estado == Estado.SAQUE_JUGADOR:
		return _t_saque
	if estado == Estado.PELOTEO and receptor == JUGADOR:
		return t_golpe
	return INF


func bola_visible() -> bool:
	return tiro != null or estado == Estado.SAQUE_JUGADOR or estado == Estado.SAQUE_CPU


func posicion_bola(t: float) -> Vector3:
	if tiro == null:
		# Lanzamiento de la pelota para sacar: llega a lo más alto en el momento del saque.
		var dt := t - _t_saque
		var y := maxf(ALTURA_SAQUE + 0.4 - 4.9 * dt * dt, 1.0)
		return Vector3(x[sacador], y, Z_LINEA[sacador])
	return tiro.posicion(minf(t, _t_congelar))


# ------------------------------------------------------------- Golpe del jugador

func golpe_jugador(s: Dictionary) -> void:
	var objetivo := objetivo_jugador()
	if objetivo == INF:
		return
	var d: float = s.time - objetivo - timing_offset
	if d < -IGNORAR_ANTES:
		return  # swing de práctica, muy antes de tiempo
	var ms := roundi(d * 1000.0)
	if absf(d) > VENTANA:
		var texto := ("Muy temprano" if d < 0.0 else "Muy tarde") + " (%+d ms)" % ms
		if estado == Estado.SAQUE_JUGADOR:
			_falta(s.time, texto)
		else:
			_punto(CPU, texto, s.time)
		return

	var a := clampf(-d / VENTANA, -1.0, 1.0)   # +1 = temprano, -1 = tarde
	var p: float = s.power
	if estado == Estado.SAQUE_JUGADOR:
		var xs: float = x[JUGADOR]
		var x_dest := -signf(xs) * lerpf(0.8, 3.7, (a + 1.0) / 2.0) + rng.randf_range(-0.4, 0.4) * p
		var z_dest := -lerpf(3.5, 6.3, p) + rng.randf_range(-0.3, 0.3) * p
		var desde := Vector3(xs, ALTURA_SAQUE, Z_LINEA[JUGADOR] + 0.4)
		_dificultad_tiro = p * 0.5
		_lanzar(_crear_tiro(s.time, desde, Vector2(x_dest, z_dest), lerpf(1.1, 0.6, p), JUGADOR, true), s.time)
	else:
		var lado := 1.0 if s.side == "derecha" else -1.0
		var bola := tiro.posicion(s.time)
		var desde := Vector3(bola.x, maxf(bola.y, 0.6), Z_LINEA[JUGADOR])
		var x_dest := clampf(-lado * a * 3.4 + rng.randf_range(-0.5, 0.5) * p, -4.8, 4.8)
		var z_dest := -lerpf(5.5, 10.8, p) + rng.randf_range(-0.6, 0.6) * p
		_dificultad_tiro = p * absf(a)
		_lanzar(_crear_tiro(s.time, desde, Vector2(x_dest, z_dest), lerpf(1.35, 0.7, p), JUGADOR), s.time)

	var direccion := "al centro"
	if a > 0.33:
		direccion = "cruzado"
	elif a < -0.33:
		direccion = "paralelo"
	golpe_acertado.emit("¡Golpe! %+d ms · potencia %d%% · %s" % [ms, roundi(p * 100.0), direccion])


# ------------------------------------------------------------- Lógica interna

func _preparar_saque(t: float) -> void:
	tiro = null
	_t_congelar = INF
	var lado := 1.0 if (puntos[0] + puntos[1]) % 2 == 0 else -1.0
	var xs := 0.6 * lado * (1.0 if sacador == JUGADOR else -1.0)
	x[sacador] = xs
	x_meta[sacador] = xs
	x[1 - sacador] = -xs * 4.0
	x_meta[1 - sacador] = -xs * 4.0
	_t_saque = t + 1.2
	var segundo := "Segundo saque. " if _faltas == 1 else ""
	if sacador == JUGADOR:
		estado = Estado.SAQUE_JUGADOR
		_pitidos = [[t + 0.2, "tic"], [t + 0.7, "tic"], [_t_saque, "toc"]]
		mensaje.emit(segundo + "Tu saque: pega en el TOC")
	else:
		estado = Estado.SAQUE_CPU
		_pitidos.clear()
		mensaje.emit(segundo + "Saca la CPU")


## Crea un tiro y, si no pasaría la red, le da más arco (como un golpe con efecto).
func _crear_tiro(t0: float, desde: Vector3, destino: Vector2, dur: float, quien: int, saque := false) -> Tiro:
	var nuevo := Tiro.crear(t0, desde, destino, dur, quien, saque)
	var intentos := 0
	while not nuevo.pasa_la_red(ALTURA_RED) and intentos < 15:
		dur += 0.06
		intentos += 1
		nuevo = Tiro.crear(t0, desde, destino, dur, quien, saque)
	return nuevo


func _lanzar(nuevo: Tiro, t: float) -> void:
	tiro = nuevo
	estado = Estado.PELOTEO
	receptor = 1 - tiro.golpeador
	_boto = false
	_t_congelar = INF
	_t_red = tiro.tiempo_en_z(0.0)
	_pasa_red = tiro.pasa_la_red(ALTURA_RED)
	t_golpe = tiro.tiempo_en_z(Z_LINEA[receptor])
	var bx := tiro.posicion(t_golpe).x if t_golpe < INF else 0.0
	x_meta[receptor] = clampf(bx, -6.0, 6.0)
	x_meta[tiro.golpeador] = 0.0
	sonido.emit("golpe" if tiro.golpeador == JUGADOR else "golpe_rival")
	mensaje.emit("")
	_pitidos.clear()
	if receptor == JUGADOR and asistencia and t_golpe < INF:
		if t_golpe - 0.5 > t:
			_pitidos.append([t_golpe - 0.5, "tic"])
		_pitidos.append([t_golpe, "toc"])


func _actualizar_peloteo(t: float) -> void:
	if not _pasa_red and t >= _t_red:
		_t_congelar = _t_red
		_punto_o_falta(receptor, "¡A la red!", t)
		return
	if not _boto and t >= tiro.t_bote():
		_boto = true
		sonido.emit("bote")
		if not _bote_valido():
			_punto_o_falta(receptor, "¡Fuera!", t)
			return
	if t_golpe == INF:
		if t > tiro.t_bote() + 1.0:
			_punto(tiro.golpeador, "¡Punto ganador!", t)
		return
	if receptor == JUGADOR:
		if t > t_golpe + ESPERA_DETECCION:
			_punto(CPU, "No le diste", t)
	elif t >= t_golpe:
		_golpea_cpu(t)


func _bote_valido() -> bool:
	var b := tiro.punto_bote()
	if signf(b.z) != signf(Z_LINEA[receptor]):
		return false  # botó en su propio lado
	if absf(b.x) > MITAD_ANCHO:
		return false
	if tiro.es_saque:
		return absf(b.z) <= LINEA_SAQUE and signf(b.x) != signf(tiro.p0.x)
	return absf(b.z) <= MITAD_LARGO


func _golpea_cpu(t: float) -> void:
	var bola := tiro.posicion(t_golpe)
	if absf(x[CPU] - bola.x) > ALCANCE_CPU:
		_punto(JUGADOR, "¡Punto ganador! La CPU no llegó", t)
		return
	var x_dest := rng.randf_range(-3.3, 3.3)
	var z_dest := rng.randf_range(6.0, 10.5)
	var prob_error := 0.06 + 0.3 * _dificultad_tiro
	if rng.randf() < prob_error:
		x_dest = rng.randf_range(4.5, 5.5) * (1.0 if rng.randf() < 0.5 else -1.0)  # se le va
	var desde := Vector3(bola.x, maxf(bola.y, 0.6), Z_LINEA[CPU])
	_dificultad_tiro = 0.0
	_lanzar(_crear_tiro(t_golpe, desde, Vector2(x_dest, z_dest), rng.randf_range(0.95, 1.4), CPU), t)


func _saca_cpu(t: float) -> void:
	var xs: float = x[CPU]
	var x_dest := -signf(xs) * rng.randf_range(1.0, 3.6)
	var z_dest := rng.randf_range(3.8, 6.0)
	if rng.randf() < 0.08:
		z_dest = rng.randf_range(6.6, 7.5)  # la CPU también hace faltas
	var desde := Vector3(xs, ALTURA_SAQUE, Z_LINEA[CPU] - 0.4)
	_lanzar(_crear_tiro(t, desde, Vector2(x_dest, z_dest), rng.randf_range(0.8, 1.05), CPU, true), t)


func _punto_o_falta(ganador: int, motivo: String, t: float) -> void:
	if tiro.es_saque:
		_falta(t, motivo)
	else:
		_punto(ganador, motivo, t)


func _falta(t: float, motivo: String) -> void:
	_faltas += 1
	if _faltas >= 2:
		_punto(1 - sacador, motivo + " · Doble falta", t)
		return
	estado = Estado.ENTRE_PUNTOS
	_t_siguiente = t + 1.5
	_pitidos.clear()
	sonido.emit("fallo")
	mensaje.emit(motivo + " · Falta")


func _punto(ganador: int, motivo: String, t: float) -> void:
	if estado == Estado.TERMINADO:
		return
	estado = Estado.ENTRE_PUNTOS
	_t_siguiente = t + 2.2
	_faltas = 0
	_pitidos.clear()
	puntos[ganador] += 1
	var otro := 1 - ganador
	var texto := motivo
	if puntos[ganador] >= 4 and puntos[ganador] - puntos[otro] >= 2:
		juegos[ganador] += 1
		puntos = [0, 0]
		sacador = 1 - sacador
		texto += "\nJuego para " + ("ti" if ganador == JUGADOR else "la CPU")
		if juegos[ganador] >= juegos_para_ganar:
			estado = Estado.TERMINADO
			texto += "\n" + ("¡GANASTE EL PARTIDO!" if ganador == JUGADOR else "Perdiste el partido")
	sonido.emit("punto" if ganador == JUGADOR else "fallo")
	mensaje.emit(texto)
	marcador_cambio.emit(texto_marcador())
	if estado == Estado.TERMINADO:
		termino.emit(ganador == JUGADOR)


func texto_marcador() -> String:
	var nombres := ["0", "15", "30", "40"]
	var a: int = puntos[JUGADOR]
	var b: int = puntos[CPU]
	var p := ""
	if a >= 3 and b >= 3:
		if a == b:
			p = "Iguales"
		else:
			p = "Ventaja " + ("tú" if a > b else "CPU")
	else:
		p = "%s - %s" % [nombres[mini(a, 3)], nombres[mini(b, 3)]]
	var saca := "tú" if sacador == JUGADOR else "CPU"
	return "Tú %d - %d CPU  (juegos)\n%s   ·   saca %s" % [juegos[JUGADOR], juegos[CPU], p, saca]
