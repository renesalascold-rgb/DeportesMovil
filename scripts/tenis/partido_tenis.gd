class_name PartidoTenis
extends RefCounted
## Reglas y lógica de un partido de tenis 1 vs 1, sin gráficos.
## Cada lado puede ser una persona (con su celular) o la CPU.
## La pantalla solo lee el estado: posición de la pelota, jugadores y marcador.
##
## Cómo se juega:
##  - Tu personaje corre solo hacia la pelota. Tú solo decides CUÁNDO y QUÉ TAN FUERTE.
##  - Pegar temprano manda la pelota cruzada; tarde, paralela.
##  - Más potencia = más rápida y profunda, pero con más riesgo de que salga.

signal sonido(nombre: String)
signal mensaje(texto: String)
signal marcador_cambio(texto: String)
signal golpe_acertado(lado: int, texto: String)
## Momento en que una persona debe pegar (para avisarle con vibración). fuerte = el TOC.
signal aviso(lado: int, t: float, fuerte: bool)
signal termino(ganador: int)

enum Estado { ENTRE_PUNTOS, SAQUE_HUMANO, SAQUE_CPU, PELOTEO, TERMINADO }
enum Dificultad { FACIL, NORMAL, DIFICIL }
const NOMBRES_DIFICULTAD := ["Fácil", "Normal", "Difícil"]

const JUGADOR := 0               ## lado cercano a la cámara
const CPU := 1                   ## lado del fondo (puede ser otra persona)
const Z_LINEA := [11.5, -11.5]   ## donde cada lado le pega a la pelota
const MITAD_ANCHO := 4.115       ## cancha de individuales
const MITAD_LARGO := 11.885
const LINEA_SAQUE := 6.40
const ALTURA_RED := 0.914
const ALTURA_SAQUE := 2.6
const VEL_HUMANO := 9.0          ## m/s (las personas siempre llegan)
const ALCANCE_CPU := 0.9         ## m

var juegos_para_ganar := 3
var asistencia := true           ## tic-TOC que marca cuándo pegar
var humano := [true, false]
var nombres := ["Tú", "CPU"]
var desfase := [0.0, 0.0]        ## desfase medido de cada persona (segundos)
var espera_deteccion := 0.6      ## margen para que llegue el swing (más en red)
var rng := RandomNumberGenerator.new()

# Ajustes de dificultad (ver configurar_dificultad)
var dificultad := Dificultad.NORMAL
var ventana := 0.18              ## ±segundos alrededor del momento ideal
var factor_duracion := 1.15      ## >1 = pelota más lenta
var vel_cpu := 5.5
var error_cpu_extra := 0.0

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


## Compatibilidad: desfase de la persona del lado cercano.
var timing_offset: float:
	get:
		return desfase[JUGADOR]
	set(valor):
		desfase[JUGADOR] = valor


func configurar_dificultad(nivel: int) -> void:
	dificultad = nivel
	match nivel:
		Dificultad.FACIL:
			ventana = 0.30
			factor_duracion = 1.5
			vel_cpu = 4.5
			error_cpu_extra = 0.12
		Dificultad.NORMAL:
			ventana = 0.18
			factor_duracion = 1.15
			vel_cpu = 5.5
			error_cpu_extra = 0.0
		Dificultad.DIFICIL:
			ventana = 0.12
			factor_duracion = 0.9
			vel_cpu = 6.5
			error_cpu_extra = -0.03


func iniciar(t: float) -> void:
	estado = Estado.ENTRE_PUNTOS
	tiro = null
	puntos = [0, 0]
	juegos = [0, 0]
	sacador = JUGADOR
	_faltas = 0
	_t_ultimo = t
	_t_siguiente = t + 1.5
	marcador_cambio.emit(texto_marcador())
	mensaje.emit("¡A jugar!")


func update(t: float) -> void:
	var dt := clampf(t - _t_ultimo, 0.0, 0.1)
	_t_ultimo = t
	for i in 2:
		x[i] = move_toward(x[i], x_meta[i], (VEL_HUMANO if humano[i] else vel_cpu) * dt)
	while _pitidos.size() > 0 and t >= _pitidos[0][0]:
		sonido.emit(_pitidos.pop_front()[1])
	match estado:
		Estado.ENTRE_PUNTOS:
			if t >= _t_siguiente:
				_preparar_saque(t)
		Estado.SAQUE_HUMANO:
			if t > _t_saque + espera_deteccion:
				_falta(t, "No sacó a tiempo" if _varias_personas() else "No sacaste a tiempo")
		Estado.SAQUE_CPU:
			if t >= _t_saque:
				_saca_cpu(t)
		Estado.PELOTEO:
			_actualizar_peloteo(t)


## Momento en que la persona del lado dado debe pegar (INF si no le toca).
func objetivo(lado: int) -> float:
	if estado == Estado.SAQUE_HUMANO and sacador == lado:
		return _t_saque
	if estado == Estado.PELOTEO and receptor == lado and humano[lado]:
		return t_golpe
	return INF


func objetivo_jugador() -> float:
	return objetivo(JUGADOR)


func bola_visible() -> bool:
	return tiro != null or estado == Estado.SAQUE_HUMANO or estado == Estado.SAQUE_CPU


func posicion_bola(t: float) -> Vector3:
	if tiro == null:
		# Lanzamiento para sacar: llega a lo más alto en el momento del saque.
		var dt := t - _t_saque
		var y := maxf(ALTURA_SAQUE + 0.4 - 4.9 * dt * dt, 1.0)
		return Vector3(x[sacador], y, Z_LINEA[sacador])
	return tiro.posicion(minf(t, _t_congelar))


# ------------------------------------------------------------- Golpe de una persona

func golpe_jugador(s: Dictionary) -> void:
	golpe(JUGADOR, s)


## s = {time, power, side} con time en el reloj de este partido.
func golpe(lado: int, s: Dictionary) -> void:
	if not humano[lado]:
		return
	var obj := objetivo(lado)
	if obj == INF:
		return
	var d: float = s.time - obj - desfase[lado]
	if d < -(ventana + 0.25):
		return  # swing de práctica, muy antes de tiempo
	var ms := roundi(d * 1000.0)
	if absf(d) > ventana:
		var texto := ("Muy temprano" if d < 0.0 else "Muy tarde") + " (%+d ms)" % ms
		if _varias_personas():
			texto = nombres[lado] + ": " + texto
		if estado == Estado.SAQUE_HUMANO:
			_falta(s.time, texto)
		else:
			_punto(1 - lado, texto, s.time)
		return

	var a := clampf(-d / ventana, -1.0, 1.0)   # +1 = temprano, -1 = tarde
	var p: float = clampf(s.power, 0.0, 1.0)
	var hacia := _dir_z(lado)
	if estado == Estado.SAQUE_HUMANO:
		var xs: float = x[lado]
		var x_dest := -signf(xs) * lerpf(0.8, 3.7, (a + 1.0) / 2.0) + rng.randf_range(-0.4, 0.4) * p
		var z_dest := hacia * (lerpf(3.5, 6.3, p) + rng.randf_range(-0.3, 0.3) * p)
		var desde := Vector3(xs, ALTURA_SAQUE, Z_LINEA[lado] - hacia * 0.4)
		_dificultad_tiro = p * 0.5
		_lanzar(_crear_tiro(s.time, desde, Vector2(x_dest, z_dest), lerpf(1.1, 0.6, p) * factor_duracion, lado, true), s.time)
	else:
		var golpe_derecha := 1.0 if s.get("side", "derecha") == "derecha" else -1.0
		var bola := tiro.posicion(s.time)
		var desde := Vector3(bola.x, maxf(bola.y, 0.6), Z_LINEA[lado])
		var x_dest := clampf(-golpe_derecha * a * 3.4 * _frente(lado) + rng.randf_range(-0.5, 0.5) * p, -4.8, 4.8)
		var z_dest := hacia * (lerpf(5.5, 10.8, p) + rng.randf_range(-0.6, 0.6) * p)
		_dificultad_tiro = p * absf(a)
		_lanzar(_crear_tiro(s.time, desde, Vector2(x_dest, z_dest), lerpf(1.35, 0.7, p) * factor_duracion, lado), s.time)

	var direccion := "al centro"
	if a > 0.33:
		direccion = "cruzado"
	elif a < -0.33:
		direccion = "paralelo"
	golpe_acertado.emit(lado, "¡Golpe! %+d ms · potencia %d%% · %s" % [ms, roundi(p * 100.0), direccion])


# ------------------------------------------------------------- Lógica interna

## Dirección (en z) hacia el campo contrario.
static func _dir_z(lado: int) -> float:
	return -signf(Z_LINEA[lado])


## +1 si el jugador mira hacia z negativo (su derecha es +x), -1 si mira al revés.
static func _frente(lado: int) -> float:
	return 1.0 if lado == JUGADOR else -1.0


func _varias_personas() -> bool:
	return humano[0] and humano[1]


func _para(lado: int) -> String:
	match nombres[lado]:
		"Tú":
			return "ti"
		"CPU":
			return "la CPU"
	return nombres[lado]


func _preparar_saque(t: float) -> void:
	tiro = null
	_t_congelar = INF
	var lado_cancha := 1.0 if (puntos[0] + puntos[1]) % 2 == 0 else -1.0
	var xs := 0.6 * lado_cancha * _frente(sacador)
	x[sacador] = xs
	x_meta[sacador] = xs
	x[1 - sacador] = -xs * 4.0
	x_meta[1 - sacador] = -xs * 4.0
	_t_saque = t + 1.2
	var segundo := "Segundo saque. " if _faltas == 1 else ""
	_pitidos.clear()
	if humano[sacador]:
		estado = Estado.SAQUE_HUMANO
		_programar_pitido(sacador, t + 0.2, false)
		_programar_pitido(sacador, t + 0.7, false)
		_programar_pitido(sacador, _t_saque, true)
		var quien: String = ("Saca " + nombres[sacador]) if _varias_personas() else "Tu saque"
		mensaje.emit(segundo + quien + ": pega en el TOC")
	else:
		estado = Estado.SAQUE_CPU
		mensaje.emit(segundo + "Saca " + nombres[sacador])


func _programar_pitido(lado: int, t: float, fuerte: bool) -> void:
	_pitidos.append([t, "toc" if fuerte else "tic"])
	aviso.emit(lado, t, fuerte)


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
	sonido.emit("golpe" if humano[tiro.golpeador] else "golpe_rival")
	mensaje.emit("")
	_pitidos.clear()
	if humano[receptor] and asistencia and t_golpe < INF:
		if t_golpe - 0.5 > t:
			_programar_pitido(receptor, t_golpe - 0.5, false)
		_programar_pitido(receptor, t_golpe, true)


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
	if humano[receptor]:
		if t > t_golpe + espera_deteccion:
			_punto(1 - receptor, nombres[receptor] + " no le dio" if _varias_personas() else "No le diste", t)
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
	var lado := receptor
	var bola := tiro.posicion(t_golpe)
	if absf(x[lado] - bola.x) > ALCANCE_CPU:
		_punto(1 - lado, "¡Punto ganador! " + nombres[lado] + " no llegó", t)
		return
	var x_dest := rng.randf_range(-3.3, 3.3)
	var z_dest := _dir_z(lado) * rng.randf_range(6.0, 10.5)
	var prob_error := 0.06 + 0.3 * _dificultad_tiro + error_cpu_extra
	if rng.randf() < prob_error:
		x_dest = rng.randf_range(4.5, 5.5) * (1.0 if rng.randf() < 0.5 else -1.0)  # se le va
	var desde := Vector3(bola.x, maxf(bola.y, 0.6), Z_LINEA[lado])
	_dificultad_tiro = 0.0
	var dur := rng.randf_range(0.95, 1.4) * factor_duracion
	_lanzar(_crear_tiro(t_golpe, desde, Vector2(x_dest, z_dest), dur, lado), t)


func _saca_cpu(t: float) -> void:
	var lado := sacador
	var xs: float = x[lado]
	var x_dest := -signf(xs) * rng.randf_range(1.0, 3.6)
	var z_dest := _dir_z(lado) * rng.randf_range(3.8, 6.0)
	if rng.randf() < 0.08:
		z_dest = _dir_z(lado) * rng.randf_range(6.6, 7.5)  # la CPU también hace faltas
	var desde := Vector3(xs, ALTURA_SAQUE, Z_LINEA[lado] - _dir_z(lado) * 0.4)
	var dur := rng.randf_range(0.8, 1.05) * factor_duracion
	_lanzar(_crear_tiro(t, desde, Vector2(x_dest, z_dest), dur, lado, true), t)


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
		texto += "\nJuego para " + _para(ganador)
		if juegos[ganador] >= juegos_para_ganar:
			estado = Estado.TERMINADO
			if _varias_personas():
				texto += "\n¡Gana " + nombres[ganador] + "!"
			else:
				texto += "\n" + ("¡GANASTE EL PARTIDO!" if humano[ganador] else "Perdiste el partido")
	var bueno: bool = humano[ganador] or _varias_personas()
	sonido.emit("punto" if bueno else "fallo")
	mensaje.emit(texto)
	marcador_cambio.emit(texto_marcador())
	if estado == Estado.TERMINADO:
		termino.emit(ganador)


func texto_marcador() -> String:
	var etiquetas := ["0", "15", "30", "40"]
	var a: int = puntos[JUGADOR]
	var b: int = puntos[CPU]
	var p := ""
	if a >= 3 and b >= 3:
		if a == b:
			p = "Iguales"
		else:
			p = "Ventaja " + (nombres[JUGADOR] if a > b else nombres[CPU])
	else:
		p = "%s - %s" % [etiquetas[mini(a, 3)], etiquetas[mini(b, 3)]]
	return "%s %d - %d %s  (juegos)\n%s   ·   saca %s" % [
		nombres[JUGADOR], juegos[JUGADOR], juegos[CPU], nombres[CPU], p, nombres[sacador]]
