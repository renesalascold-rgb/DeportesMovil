class_name UI
extends RefCounted
## Ayudas para crear la interfaz con el mismo estilo en todas las pantallas.


static func tema() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	return t


static func etiqueta(texto: String, tam: int, centrada := false) -> Label:
	var l := Label.new()
	l.text = texto
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	if centrada:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Etiqueta con borde negro, para leerse encima del juego.
static func etiqueta_juego(texto: String, tam: int) -> Label:
	var l := etiqueta(texto, tam, true)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 10)
	return l


static func boton(texto: String, accion: Callable, alto := 88) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(0, alto)
	b.pressed.connect(accion)
	return b
