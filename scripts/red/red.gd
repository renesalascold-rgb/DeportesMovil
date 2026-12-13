class_name Red
extends Node
## Conexión con el servidor de salas por WebSocket.
## También sincroniza el reloj con el del servidor: así la pantalla y los
## celulares hablan del MISMO instante aunque haya retraso de internet.

signal conectado
signal desconectado
signal mensaje(m: Dictionary)

## Dirección del servidor. Se puede cambiar con "--servidor=ws://..." al abrir
## el juego, o en la web con ?servidor=ws://... en la dirección.
const SERVIDOR_PREDETERMINADO := "wss://deportesmovil-salas.onrender.com"

var url := ""
var reintentar := true            ## reconectar solo si se cae
var offset := 0.0                 ## hora del servidor - hora local (segundos)
var rtt := 0.0                    ## ida y vuelta medido (segundos)
var sincronizado := false

var _ws := WebSocketPeer.new()
var _estado_anterior := WebSocketPeer.STATE_CLOSED
var _muestras: Array = []         ## [[rtt, offset], ...] más recientes
var _t_ping := 0.0
var _t_reintento := 0.0
var _activo := false


static func ahora() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


static func url_servidor() -> String:
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--servidor="):
			return arg.substr(11)
	if OS.has_feature("web"):
		var busqueda = JavaScriptBridge.eval("new URLSearchParams(location.search).get('servidor') || ''")
		if busqueda is String and busqueda != "":
			return busqueda
	return SERVIDOR_PREDETERMINADO


func conectar(direccion := "") -> void:
	url = direccion if direccion != "" else url_servidor()
	_activo = true
	_abrir()


func cerrar() -> void:
	_activo = false
	_ws.close()


func esta_conectado() -> bool:
	return _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func enviar(m: Dictionary) -> void:
	if esta_conectado():
		_ws.send_text(JSON.stringify(m))


## Convierte una hora local a hora del servidor y al revés.
func a_servidor(t_local: float) -> float:
	return t_local + offset


func a_local(t_servidor: float) -> float:
	return t_servidor - offset


func _abrir() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	var err := _ws.connect_to_url(url)
	if err != OK:
		_t_reintento = ahora() + 3.0


func _process(_delta: float) -> void:
	if not _activo:
		return
	_ws.poll()
	var estado := _ws.get_ready_state()
	var t := ahora()
	if estado != _estado_anterior:
		if estado == WebSocketPeer.STATE_OPEN:
			_muestras.clear()
			sincronizado = false
			_t_ping = 0.0
			conectado.emit()
		elif estado == WebSocketPeer.STATE_CLOSED:
			desconectado.emit()
			_t_reintento = t + 2.0
		_estado_anterior = estado

	if estado == WebSocketPeer.STATE_OPEN:
		while _ws.get_available_packet_count() > 0:
			var texto := _ws.get_packet().get_string_from_utf8()
			var m = JSON.parse_string(texto)
			if m is Dictionary:
				if m.get("t") == "pong":
					_registrar_pong(m, t)
				else:
					mensaje.emit(m)
		# Pings seguidos al principio para sincronizar rápido; luego cada 2 s.
		var cada := 0.25 if _muestras.size() < 8 else 2.0
		if t >= _t_ping:
			_t_ping = t + cada
			enviar({"t": "ping", "c": t})
	elif estado == WebSocketPeer.STATE_CLOSED and reintentar and t >= _t_reintento:
		_t_reintento = t + 3.0
		_abrir()


func _registrar_pong(m: Dictionary, t: float) -> void:
	var enviado: float = m.get("c", t)
	var ida_vuelta := t - enviado
	var off: float = float(m.get("s", 0.0)) - (enviado + ida_vuelta / 2.0)
	_muestras.append([ida_vuelta, off])
	if _muestras.size() > 12:
		_muestras.remove_at(0)
	# La muestra con menos retraso es la más confiable.
	var mejor: Array = _muestras[0]
	for s in _muestras:
		if s[0] < mejor[0]:
			mejor = s
	rtt = mejor[0]
	offset = mejor[1]
	sincronizado = _muestras.size() >= 4
