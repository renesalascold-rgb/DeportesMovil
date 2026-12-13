class_name CanchaTenis
extends Node3D
## Cancha 3D sencilla: pasto, líneas, red, dos jugadores, pelota y sombra.
## Se usa igual en el celular (modo solo) y en la pantalla (PC o tele).
## La cámara se acomoda sola si la pantalla es vertical u horizontal.

const RADIO_BOLA := 0.17   ## mucho más grande que una real (0.033 m) para que se vea
const COLORES := [Color(0.15, 0.35, 0.95), Color(0.9, 0.25, 0.2)]

var _bola: MeshInstance3D
var _sombra: MeshInstance3D
var _personajes: Array[Node3D] = []
var _raquetas: Array[Node3D] = []
var _t_swing := [-10.0, -10.0]
var _camara: Camera3D


func _ready() -> void:
	_construir()
	get_viewport().size_changed.connect(_acomodar_camara)
	_acomodar_camara()


## Dibuja el estado del partido en el instante t.
func actualizar(partido: PartidoTenis, t: float) -> void:
	_bola.visible = partido.bola_visible()
	_sombra.visible = _bola.visible
	if _bola.visible:
		var p := partido.posicion_bola(t)
		_bola.position = p + Vector3(0, RADIO_BOLA, 0)
		_sombra.position = Vector3(p.x, 0.015, p.z)
	for i in 2:
		# La pelota pasa por el lado de la raqueta de cada personaje.
		var lado := -0.55 if i == PartidoTenis.JUGADOR else 0.55
		_personajes[i].position.x = partido.x[i] + lado
		var fase := clampf((t - _t_swing[i]) / 0.25, 0.0, 1.0)
		_raquetas[i].rotation.y = lerpf(-1.2, 1.2, fase) if fase < 1.0 else 0.0


func animar_swing(lado: int, t: float) -> void:
	_t_swing[lado] = t


func _acomodar_camara() -> void:
	var tam := get_viewport().get_visible_rect().size
	if tam.x > tam.y:
		# Horizontal (PC, tele, proyector): vista de transmisión de TV.
		_camara.keep_aspect = Camera3D.KEEP_HEIGHT
		_camara.fov = 46.0
		_camara.position = Vector3(0, 13.0, 21.5)
		_camara.look_at(Vector3(0, 0, 0.9))
	else:
		# Vertical (celular).
		_camara.keep_aspect = Camera3D.KEEP_WIDTH
		_camara.fov = 50.0
		_camara.position = Vector3(0, 14.0, 19.5)
		_camara.look_at(Vector3(0, 0, -1.5))


func _construir() -> void:
	var entorno := Environment.new()
	entorno.background_mode = Environment.BG_COLOR
	entorno.background_color = Color(0.55, 0.75, 0.92)
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.ambient_light_color = Color.WHITE
	entorno.ambient_light_energy = 0.55
	var mundo := WorldEnvironment.new()
	mundo.environment = entorno
	add_child(mundo)

	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-55, -25, 0)
	add_child(sol)

	var blanco := Color(0.95, 0.95, 0.95)
	_caja(Vector3(40, 0.02, 44), Vector3(0, -0.02, 0), Color(0.3, 0.5, 0.32))       # pasto
	_caja(Vector3(10.97, 0.02, 23.77), Vector3(0, -0.01, 0), Color(0.2, 0.45, 0.68)) # cancha
	var y := 0.006
	for z in [-11.885, 11.885]:
		_caja(Vector3(10.97, 0.01, 0.06), Vector3(0, y, z), blanco)           # fondo
	for xl in [-5.485, 5.485, -4.115, 4.115]:
		_caja(Vector3(0.05, 0.01, 23.77), Vector3(xl, y, 0), blanco)          # laterales
	for z in [-6.40, 6.40]:
		_caja(Vector3(8.23, 0.01, 0.05), Vector3(0, y, z), blanco)            # línea de saque
	_caja(Vector3(0.05, 0.01, 12.8), Vector3(0, y, 0), blanco)                # línea central

	_caja(Vector3(10.06, 0.914, 0.03), Vector3(0, 0.457, 0), Color(0.08, 0.08, 0.08, 0.55))  # red
	_caja(Vector3(10.06, 0.06, 0.05), Vector3(0, 0.914, 0), blanco)
	for xp in [-5.03, 5.03]:
		_caja(Vector3(0.08, 1.07, 0.08), Vector3(xp, 0.535, 0), Color(0.2, 0.2, 0.2))

	for i in 2:
		var cuerpo := Node3D.new()
		cuerpo.position = Vector3(0, 0, PartidoTenis.Z_LINEA[i] + (0.5 if i == 0 else -0.5))
		add_child(cuerpo)
		var capsula := CapsuleMesh.new()
		capsula.radius = 0.3
		capsula.height = 1.7
		capsula.material = _material(COLORES[i])
		var mi := MeshInstance3D.new()
		mi.mesh = capsula
		mi.position.y = 0.85
		cuerpo.add_child(mi)
		var cabeza := SphereMesh.new()
		cabeza.radius = 0.2
		cabeza.height = 0.4
		cabeza.material = _material(Color(0.95, 0.8, 0.65))
		var mc := MeshInstance3D.new()
		mc.mesh = cabeza
		mc.position.y = 1.9
		cuerpo.add_child(mc)
		# Raqueta: un pivote en la mano con la raqueta.
		var pivote := Node3D.new()
		pivote.position = Vector3(0.35 if i == 0 else -0.35, 1.0, 0)
		cuerpo.add_child(pivote)
		var raqueta := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.6, 0.05, 0.28)
		rm.material = _material(Color(0.15, 0.15, 0.15))
		raqueta.mesh = rm
		raqueta.position.x = 0.35 if i == 0 else -0.35
		pivote.add_child(raqueta)
		_personajes.append(cuerpo)
		_raquetas.append(pivote)

	var esfera := SphereMesh.new()
	esfera.radius = RADIO_BOLA
	esfera.height = RADIO_BOLA * 2.0
	esfera.material = _material(Color(0.9, 1.0, 0.2), true)
	_bola = MeshInstance3D.new()
	_bola.mesh = esfera
	add_child(_bola)

	var disco := CylinderMesh.new()
	disco.top_radius = 0.2
	disco.bottom_radius = 0.2
	disco.height = 0.005
	disco.material = _material(Color(0, 0, 0, 0.35), true)
	_sombra = MeshInstance3D.new()
	_sombra.mesh = disco
	add_child(_sombra)

	_camara = Camera3D.new()
	add_child(_camara)
	_camara.current = true


func _material(color: Color, sin_luz := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if sin_luz:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _caja(tam: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var caja := BoxMesh.new()
	caja.size = tam
	caja.material = _material(color)
	var mi := MeshInstance3D.new()
	mi.mesh = caja
	mi.position = pos
	add_child(mi)
	return mi
