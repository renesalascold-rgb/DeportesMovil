class_name Sonidos
extends Node
## Sonidos generados por código (no hace falta ningún archivo de audio).

var _tonos := {}
var _reproductores: Array[AudioStreamPlayer] = []
var _siguiente := 0


func _ready() -> void:
	_tonos["tic"] = _tono(880.0, 0.06, 0.35)
	_tonos["toc"] = _tono(1320.0, 0.12, 0.6)
	_tonos["golpe"] = _tono(220.0, 0.15, 0.8, true)
	_tonos["fallo"] = _tono(140.0, 0.25, 0.4)
	_tonos["golpe_rival"] = _tono(260.0, 0.12, 0.5, true)
	_tonos["bote"] = _tono(180.0, 0.06, 0.5, true)
	_tonos["punto"] = _tono(990.0, 0.25, 0.4)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_reproductores.append(p)


func tocar(nombre: String) -> void:
	var p := _reproductores[_siguiente]
	_siguiente = (_siguiente + 1) % _reproductores.size()
	p.stream = _tonos[nombre]
	p.play()


static func _tono(freq: float, dur: float, vol: float, ruido := false) -> AudioStreamWAV:
	var tasa := 22050
	var n := int(tasa * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	for i in n:
		var env := pow(1.0 - float(i) / n, 2.0)
		var s := sin(TAU * freq * i / tasa)
		if ruido:
			s = s * 0.5 + randf_range(-0.5, 0.5)
		datos.encode_s16(i * 2, int(clampf(s * vol * env, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = tasa
	w.stereo = false
	w.data = datos
	return w
