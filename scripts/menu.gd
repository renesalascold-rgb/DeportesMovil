extends Control
## Menú principal.


func _ready() -> void:
	# En la página web (o con --pantalla) este dispositivo es la pantalla grande.
	if OS.has_feature("web") or "--pantalla" in OS.get_cmdline_user_args():
		_ir.call_deferred("res://scenes/pantalla.tscn")
		return
	theme = UI.tema()
	var fondo := ColorRect.new()
	fondo.color = Color(0.1, 0.24, 0.18)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)

	var margen := MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right"]:
		margen.add_theme_constant_override("margin_" + lado, 48)
	margen.add_theme_constant_override("margin_top", 120)
	margen.add_theme_constant_override("margin_bottom", 60)
	add_child(margen)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 24)
	margen.add_child(caja)

	caja.add_child(UI.etiqueta("Deportes Móvil", 64, true))
	caja.add_child(UI.etiqueta("Tu celular es la raqueta", 30, true))
	var espacio := Control.new()
	espacio.custom_minimum_size = Vector2(0, 40)
	caja.add_child(espacio)

	caja.add_child(UI.boton("Jugar con pantalla (PC, tele o proyector)", _ir.bind("res://scenes/control.tscn"), 130))
	caja.add_child(UI.boton("Tenis en el celular (solo)", _ir.bind("res://scenes/tenis.tscn"), 100))
	caja.add_child(UI.boton("Laboratorio de swing (calibrar)", _ir.bind("res://scenes/laboratorio.tscn"), 100))

	var calibracion := Calibracion.new()
	var estado := "Celular calibrado." if calibracion.cargar() else "Aún no calibras: entra primero al laboratorio."
	caja.add_child(UI.etiqueta(estado, 24, true))

	var relleno := Control.new()
	relleno.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(relleno)
	caja.add_child(UI.boton("Usar este dispositivo como pantalla", _ir.bind("res://scenes/pantalla.tscn"), 70))
	caja.add_child(UI.etiqueta("Usa correa de muñeca o sujeta firme el celular.", 22, true))


func _ir(escena: String) -> void:
	get_tree().change_scene_to_file(escena)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()
