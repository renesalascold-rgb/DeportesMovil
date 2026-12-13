extends SceneTree
## Prueba de red: una "pantalla" y un "celular" de mentira hablan por el servidor.
## Necesita el servidor corriendo:  cd server && node servidor.js
## Ejecutar: godot --headless --path . --script res://tests/prueba_red.gd -- --servidor=ws://localhost:8080

var _fallos := 0


func _initialize() -> void:
	_correr()


func _comprobar(cond: bool, texto: String) -> void:
	print(("  ok    " if cond else "  FALLO ") + texto)
	if not cond:
		_fallos += 1


func _esperar(red: Red, tipo: String, buzon: Array, limite := 5.0) -> Dictionary:
	var fin := Red.ahora() + limite
	while Red.ahora() < fin:
		for i in buzon.size():
			if buzon[i].get("t") == tipo:
				return buzon.pop_at(i)
		await process_frame
	return {}


func _correr() -> void:
	print("Red (pantalla + celular por el servidor):")
	var pantalla := Red.new()
	var celular := Red.new()
	var buzon_p: Array = []
	var buzon_c: Array = []
	pantalla.mensaje.connect(func(m: Dictionary) -> void: buzon_p.append(m))
	celular.mensaje.connect(func(m: Dictionary) -> void: buzon_c.append(m))
	root.add_child(pantalla)
	root.add_child(celular)
	pantalla.conectar()
	celular.conectar()

	var fin := Red.ahora() + 5.0
	while Red.ahora() < fin and not (pantalla.esta_conectado() and celular.esta_conectado()):
		await process_frame
	_comprobar(pantalla.esta_conectado() and celular.esta_conectado(), "ambos se conectan a " + pantalla.url)

	pantalla.enviar({"t": "crear"})
	var sala := await _esperar(pantalla, "sala", buzon_p)
	_comprobar(sala.has("codigo"), "la pantalla recibe código de sala: %s" % sala.get("codigo", "?"))

	celular.enviar({"t": "unir", "codigo": sala.get("codigo", ""), "token": "prueba"})
	var unido := await _esperar(celular, "unido", buzon_c)
	_comprobar(int(unido.get("jugador", 0)) == 1, "el celular entra como jugador 1")
	var entra := await _esperar(pantalla, "control_entra", buzon_p)
	_comprobar(not entra.is_empty(), "la pantalla se entera de que entró")

	fin = Red.ahora() + 4.0
	while Red.ahora() < fin and not (pantalla.sincronizado and celular.sincronizado):
		await process_frame
	_comprobar(celular.sincronizado, "el reloj se sincroniza (ida y vuelta %d ms)" % roundi(celular.rtt * 1000))
	# Ambos están en la misma máquina: deben coincidir en la hora del servidor.
	var t := Red.ahora()
	var dif := absf(pantalla.a_servidor(t) - celular.a_servidor(t))
	_comprobar(dif < 0.02, "pantalla y celular coinciden en la hora (diferencia %.1f ms)" % (dif * 1000))

	var hora_swing := celular.a_servidor(Red.ahora())
	celular.enviar({"t": "al_host", "m": {"t": "swing", "time": hora_swing, "power": 0.8, "side": "revés"}})
	var de := await _esperar(pantalla, "de", buzon_p)
	var m: Dictionary = de.get("m", {})
	_comprobar(m.get("t") == "swing" and is_equal_approx(float(m.get("power", 0)), 0.8), "el swing llega a la pantalla")
	_comprobar(absf(float(m.get("time", 0)) - hora_swing) < 0.0001, "con la hora exacta del swing")

	pantalla.enviar({"t": "para", "jugador": 1, "m": {"t": "pulso", "s": hora_swing + 1.0, "ms": 80}})
	var pulso := await _esperar(celular, "pulso", buzon_c)
	_comprobar(int(pulso.get("ms", 0)) == 80, "la pantalla programa una vibración en el celular")

	print("RESULTADO: ", "OK" if _fallos == 0 else "%d FALLO(S)" % _fallos)
	quit(1 if _fallos > 0 else 0)
