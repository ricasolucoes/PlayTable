extends "res://shared/3d/tabuleiro/ChessBoard3D.gd"

## O tabuleiro do Xadrez com as marcas das Damas. Aqui o destino é sempre casa
## vazia, então a casa ocupada acesa quer dizer outra coisa: esta peça tem de
## capturar. Cada aviso tem forma própria, para quem não separa as cores.

## Todas as peças andam na casa escura: um tom acima do Xadrez separa o ébano.
func _style_materials() -> Array[StandardMaterial3D]:
	var materiais := super()
	materiais[1].albedo_color = Color(0.60, 0.42, 0.32)
	return materiais


func _pintar_marcas() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := cell_size * 0.5
	for i in _states.size():
		var state := _states[i]
		if state == CellState.NORMAL:
			continue
		var o := get_cell_position_3d(i / cols, i % cols, ALTURA_MARCA)
		match state:
			CellState.SELECTED:
				_quadro(st, o, m * 0.97, 0.0, Color(TableStyle.AMBER, 0.42))
				_quadro(st, o, m * 0.97, m * 0.86, TableStyle.GOLD)
			CellState.LAST_MOVE:
				_quadro(st, o, m * 0.97, 0.0, Color(TableStyle.AMBER, 0.16))
				_cantos(st, o, m * 0.95, Color("fff0c4"))
			CellState.INVALID:
				# A peça que vai sair: um X cujos braços escapam por baixo dela.
				_quadro(st, o, m * 0.97, 0.0, Color(0.55, 0.05, 0.03, 0.55))
				_xis(st, o, m * 0.95, Color("ff7a63"))
			CellState.VALID:
				if ocupada.is_valid() and ocupada.call(i):
					_quadro(st, o, m * 0.97, 0.0, Color(0.05, 0.02, 0.01, 0.78))
					_setas(st, o + Vector3.UP * 0.001, m * 0.98, Color("ffa51f"))
				else:
					if i == alvo:
						_quadro(st, o, m * 0.97, 0.0, Color(TableStyle.GREEN, 0.45))
					_anel(st, o, m * 0.42, 0.0, Color(0.03, 0.12, 0.09, 0.8))
					_anel(st, o + Vector3.UP * 0.001, m * 0.33, 0.0, TableStyle.GREEN)
	_marcas.mesh = st.commit()


## Quatro pontas grossas nos cantos, apontando para a peça.
static func _setas(st: SurfaceTool, o: Vector3, fora: float, cor: Color) -> void:
	st.set_color(cor)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var c := Vector3(x, 0, z) * fora
			for v: Vector3 in [c, c - Vector3(x * fora * 0.80, 0, 0), c - Vector3(0, 0, z * fora * 0.80)]:
				st.add_vertex(o + v)


static func _xis(st: SurfaceTool, o: Vector3, fora: float, cor: Color) -> void:
	st.set_color(cor)
	for sinal: float in [-1.0, 1.0]:
		var a := Vector3(fora, 0, fora * sinal)
		var lado := Vector3(-sinal, 0, 1.0).normalized() * fora * 0.13
		for v: Vector3 in [a + lado, a - lado, -a - lado, a + lado, -a - lado, -a + lado]:
			st.add_vertex(o + v)


## Aro de latão que se abre na casa da coroação.
func festejar_coroa(r: int, c: int) -> void:
	var d := Quality3D.duration(0.5, false)
	if d <= 0.0:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_anel(st, Vector3.ZERO, cell_size * 0.5, cell_size * 0.42, TableStyle.GOLD)
	var aro := MeshInstance3D.new()
	aro.mesh = st.commit()
	aro.material_override = _tinta()
	aro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aro)
	aro.position = get_cell_position_3d(r, c, ALTURA_MARCA + 0.004)
	var tw := aro.create_tween().set_parallel(true)
	tw.tween_property(aro, "scale", Vector3(2.4, 1.0, 2.4), d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(aro, "transparency", 1.0, d)
	tw.chain().tween_callback(aro.queue_free)
