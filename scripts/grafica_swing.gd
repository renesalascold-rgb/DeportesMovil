class_name GraficaSwing
extends Control
## Gráfica en vivo: giro (amarillo) y aceleración sin gravedad (azul).
## Las líneas horizontales son los umbrales; las barras verdes, swings detectados.

const MUESTRAS := 360
const ESCALA_GIRO := 30.0   # rad/s en el tope de la gráfica
const ESCALA_ACEL := 40.0   # m/s² en el tope de la gráfica

var umbral_inicio := 5.0
var umbral_golpe := 7.0

var _giro := PackedFloat32Array()
var _acel := PackedFloat32Array()
var _marcas: Array[int] = []
var _contador := 0


func agregar(giro: float, acel: float) -> void:
	_giro.append(giro)
	_acel.append(acel)
	if _giro.size() > MUESTRAS:
		_giro.remove_at(0)
		_acel.remove_at(0)
	_contador += 1
	queue_redraw()


func marcar_swing() -> void:
	_marcas.append(_contador)


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.1, 0.12))
	var paso := w / float(MUESTRAS - 1)

	for m in _marcas:
		var edad := _contador - m
		if edad < MUESTRAS:
			var x := w - edad * paso
			draw_line(Vector2(x, 0), Vector2(x, h), Color(0.2, 0.9, 0.4, 0.6), 3.0)
	while _marcas.size() > 0 and _contador - _marcas[0] >= MUESTRAS:
		_marcas.remove_at(0)

	for u in [[umbral_inicio, Color(1, 1, 1, 0.25)], [umbral_golpe, Color(1, 0.5, 0.3, 0.5)]]:
		var y: float = h - (u[0] / ESCALA_GIRO) * h
		draw_dashed_line(Vector2(0, y), Vector2(w, y), u[1], 2.0, 10.0)

	_dibujar_serie(_acel, ESCALA_ACEL, Color(0.3, 0.7, 1.0), paso)
	_dibujar_serie(_giro, ESCALA_GIRO, Color(1.0, 0.85, 0.2), paso)


func _dibujar_serie(datos: PackedFloat32Array, escala: float, color: Color, paso: float) -> void:
	if datos.size() < 2:
		return
	var puntos := PackedVector2Array()
	var desplazamiento := MUESTRAS - datos.size()
	for i in datos.size():
		var y := size.y - clampf(datos[i] / escala, 0.0, 1.0) * size.y
		puntos.append(Vector2((i + desplazamiento) * paso, y))
	draw_polyline(puntos, color, 3.0, true)
