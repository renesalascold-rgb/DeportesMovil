class_name Tiro
extends RefCounted
## Trayectoria de la pelota calculada con fórmulas, sin simular paso a paso.
## Un tiro queda definido por: desde dónde sale, dónde bota y cuánto tarda.
## Con esos datos, cualquier celular (o el servidor) calcula EXACTAMENTE la
## misma trayectoria. Eso será clave para el modo en línea.
##
## Coordenadas (metros): x = lado a lado, y = altura,
## z = a lo largo de la cancha (tú en z positivo, la CPU en z negativo).

const G := 9.81
const REBOTE := 0.7      ## cuánto rebota (0 = nada, 1 = todo)
const FRICCION := 0.85   ## velocidad horizontal que conserva en cada bote
const MAX_BOTES := 6

var golpeador := 0
var es_saque := false
var t0 := 0.0
var p0 := Vector3.ZERO
var v0 := Vector3.ZERO
var duracion := 1.0

# Cada tramo entre botes: [t_inicio, posición, velocidad, t_fin]
var _tramos: Array = []


static func crear(t_inicio: float, desde: Vector3, destino: Vector2, dur: float, quien: int, saque := false) -> Tiro:
	var t := Tiro.new()
	t.golpeador = quien
	t.es_saque = saque
	t.t0 = t_inicio
	t.p0 = desde
	t.duracion = maxf(dur, 0.2)
	var d := t.duracion
	t.v0 = Vector3(
		(destino.x - desde.x) / d,
		(0.5 * G * d * d - desde.y) / d,
		(destino.y - desde.z) / d)
	t._calcular_tramos()
	return t


func _calcular_tramos() -> void:
	_tramos.clear()
	var ti := t0
	var p := p0
	var v := v0
	var tf := t0 + duracion
	for i in MAX_BOTES:
		_tramos.append([ti, p, v, tf])
		var dt := tf - ti
		var llegada := p + v * dt
		llegada.y = 0.0
		var vy_llegada := v.y - G * dt
		v = Vector3(v.x * FRICCION, -vy_llegada * REBOTE, v.z * FRICCION)
		p = llegada
		ti = tf
		tf = ti + 2.0 * v.y / G
	_tramos.append([ti, p, Vector3(v.x, 0.0, v.z), INF])  # al final rueda


## Momento del primer bote.
func t_bote() -> float:
	return t0 + duracion


## Dónde bota por primera vez.
func punto_bote() -> Vector3:
	return _tramos[1][1]


func posicion(t: float) -> Vector3:
	if t <= t0:
		return p0
	for tramo in _tramos:
		if t <= tramo[3]:
			var dt: float = t - tramo[0]
			var v: Vector3 = tramo[2]
			var pos: Vector3 = tramo[1] + v * dt
			if v.y != 0.0:
				pos.y -= 0.5 * G * dt * dt
			pos.y = maxf(pos.y, 0.0)
			return pos
	return _tramos[-1][1]


## Primer momento en que la pelota pasa por la coordenada z dada (INF si nunca).
func tiempo_en_z(z: float) -> float:
	for tramo in _tramos:
		var v: Vector3 = tramo[2]
		if absf(v.z) < 0.0001:
			continue
		var dt: float = (z - tramo[1].z) / v.z
		if dt >= 0.0 and tramo[0] + dt <= tramo[3]:
			return tramo[0] + dt
	return INF


## ¿Pasa por encima de la red antes de botar?
func pasa_la_red(altura_red: float) -> bool:
	var t_red := tiempo_en_z(0.0)
	if t_red > t_bote():
		return false
	return posicion(t_red).y > altura_red + 0.05
