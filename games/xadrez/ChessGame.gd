extends BaseGame

## ChessGame: xadrez sobre a mesma mesa de nogueira das Damas.
##
## As peças da pessoa ficam embaixo contra a IA. Em rede quem
## abriu a sala joga de brancas; o convidado ve o tabuleiro virado, com as
## pretas dele embaixo -- as mesmas coordenadas, so a mesa gira.
##
## Toda jogada -- da pessoa, da IA e do outro aparelho -- passa por
## `_aplicar()`. A regra e de `ChessRules`; a cena so anima e pergunta.
## A rede usa o padrao direto do Reversi (`net_send` + `_on_net_move`): o
## xadrez nao sorteia nada, entao nao precisa da semente do `MatchSync`.

## Pausa de encenacao antes de a IA responder. A busca corre durante ela.
const PAUSA_IA := 0.35

var estado: Dictionary = {}
## Peca 3D por casa (indice 0..63).
var pieces_3d: Dictionary = {}
var selected: int = -1
var valid_moves: Array[Dictionary] = []
## "A vez deste aparelho": na mesa compartilhada e sempre verdadeiro.
var is_player_turn: bool = true
var vs_ai: bool = true
var em_rede: bool = false
var ai_level: int = DifficultyManager.DEFAULT_LEVEL
var picker: DragPicker3D = null
var promo_modal: Control = null
var player_side := ChessRules.WHITE
@onready var panel := preload("res://games/xadrez/ChessPanel.gd").new()
var btn_level: Button
var btn_undo: Button
var btn_moves: Button
var btn_view: Button
var classic_view := true
@onready var coordinates := Node3D.new()
var moves := PackedStringArray()

var _drag_piece: Token3D = null
var _drag_from: int = -1
## Antes de cada turno humano, inclusive os fatos para as conquistas.
var _historico: Array[Dictionary] = []
var _pensando: bool = false
## Sobe a cada partida nova: a busca que estava no ar descobre que o lance
## dela e de outro tabuleiro.
var _geracao: int = 0
var _ponder: RefCounted
var _lances_locais: int = 0
var _perdi_peca: bool = false
var _fatos: Dictionary = {}
var _promo_pendente: Dictionary = {}
## A posicao antes do ultimo lance: e nela que se mede o "por um triz".
var _estado_anterior: Dictionary = {}

@onready var board_3d: Board3D = $Board3D
@onready var pieces_root: Node3D = $PiecesRoot
@onready var shell: GameShell = $GameShell
@onready var rodape: BoxContainer = $UI/Rodape
@onready var _aviso := Timer.new()


class ChessPicker extends DragPicker3D:
	var board: Board3D

	func target_at(point: Vector2) -> Variant:
		var world := world_at(point)
		if not world.is_finite():
			return null
		var cell := board.world_to_cell(world)
		return cell.x * 8 + cell.y if cell.x >= 0 else null


func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(restart_game)
	btn_level = UIKit.botao("")
	btn_undo = UIKit.botao(tr("BTN_UNDO"))
	btn_moves = UIKit.botao(tr("XADREZ_MOVES"))
	btn_view = UIKit.botao("3D")
	for button: Button in [btn_level, btn_undo, btn_moves]:
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.x = 172.0
		rodape.add_child(button)
	rodape.add_child(btn_view)
	UIKit.conectar_toque(btn_view, _trocar_vista)
	UIKit.conectar_toque(btn_undo, _desfazer)
	UIKit.conectar_toque(btn_level, _configurar)
	UIKit.conectar_toque(btn_moves, _abrir_historico)
	add_child(panel)
	panel.start_requested.connect(_nova_partida)
	# A súmula continua disponível depois de fechar o cartão de resultado.
	btn_restart.reparent(rodape)
	btn_restart.text = tr("XADREZ_START")
	shell.get_node("ActionRail").set_meta("collapse_when_hidden", true)
	shell.get_node("ActionRail").hide()
	board_3d.setup_walnut_table(env_3d)
	board_3d._mm_marker.hide()
	_aviso.one_shot = true
	add_child(_aviso)
	_aviso.timeout.connect(_pintar_status)
	resized.connect(_layout_actions)
	_layout_actions()
	add_child(coordinates)
	board_3d.cell_clicked.connect(_on_cell_clicked)
	# HUD ancorada antes do enquadramento, para `measure_hud_bands()` medi-la.
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	_montar_promocao()
	_setup_picker()
	_start_new_game()
	begin_match(_modo())


func _layout_actions() -> void:
	var lateral := size.x > size.y and size.x - size.y >= 220.0
	rodape.vertical = lateral
	rodape.set_anchors_preset(Control.PRESET_CENTER_RIGHT if lateral else Control.PRESET_BOTTOM_WIDE)
	rodape.offset_left = -204.0 if lateral else 24.0
	rodape.offset_right = -12.0 if lateral else -24.0
	rodape.offset_top = -132.0 if lateral else -100.0
	rodape.offset_bottom = 256.0 if lateral else -12.0
	_schedule_refit()


func _configurar() -> void:
	if vs_ai and not em_rede and _promo_pendente.is_empty():
		panel.settings(ai_level, player_side)


func _abrir_historico() -> void:
	if not moves.is_empty() and _promo_pendente.is_empty():
		panel.history(moves)


func _nova_partida(level: int, side: int) -> void:
	if em_rede or not vs_ai:
		return
	player_side = side
	DifficultyManager.set_level(game_id, level)
	restart_game()


func voltar_do_aparelho() -> bool:
	if panel.visible:
		panel.hide()
		return true
	if not _promo_pendente.is_empty():
		_promo_pendente.clear()
		promo_modal.hide()
		_limpar_selecao()
		return true
	return super.voltar_do_aparelho()


func _start_new_game() -> void:
	_ponder = null
	_geracao += 1
	game_over = false
	_pensando = false
	em_rede = net_active()
	selected = -1
	valid_moves.clear()
	_historico.clear()
	moves.clear()
	panel.hide()
	_drag_piece = null
	_drag_from = -1
	_promo_pendente.clear()
	_estado_anterior = {}
	_lances_locais = 0
	_perdi_peca = false
	_fatos.clear()
	if promo_modal != null:
		promo_modal.hide()
	if picker != null:
		picker.cancel_drag()
	btn_restart.hide()
	btn_undo.disabled = true
	btn_moves.disabled = true
	ai_level = DifficultyManager.get_level(game_id)
	btn_level.text = tr("XADREZ_LEVEL") % ai_level
	if top_bar != null:
		# Com dois aparelhos na mesa nao ha modo para escolher.
		if not em_rede:
			top_bar.oferecer_modo(vs_ai)
		else:
			top_bar.esconder_modo()
	btn_level.visible = vs_ai and not em_rede
	btn_undo.visible = btn_level.visible
	estado = ChessRules.new_game()
	_orientar()
	_sync_pieces()
	is_player_turn = _vez_e_local()
	_pintar_nivel()
	_pintar_status()
	_update_score()
	shell.timer.reset()
	shell.timer.start()
	# O espaço da mesa depende das faixas de controle do modo escolhido.
	_enquadrar()
	if vs_ai and not em_rede and not is_player_turn:
		_vez_da_ia()


func _modo() -> String:
	if em_rede:
		return "online"
	return "ai" if vs_ai else "versus"


## O lado que este aparelho controla: o assento da sala em rede, a cor escolhida
## contra a maquina, e o lado da vez na mesa compartilhada.
func _meu() -> int:
	if em_rede:
		return ChessRules.WHITE if net_seat() == 1 else ChessRules.BLACK
	if vs_ai:
		return player_side
	return int(estado["turn"])


## O lado e jogado por uma pessoa neste aparelho?
func _lado_e_local(side: int) -> bool:
	if em_rede or vs_ai:
		return side == _meu()
	return true


func _vez_e_local() -> bool:
	return _lado_e_local(int(estado["turn"]))


func _pode_tocar() -> bool:
	return not game_over and not _pensando and not panel.visible and _promo_pendente.is_empty() and _vez_e_local()


## O jogador trocou o modo: a partida recomeca, porque meia partida contra a
## maquina nao vira meia partida entre duas pessoas.
func _close_difficulty(player_won: bool, draw: bool) -> Dictionary:
	if not vs_ai or em_rede:
		return {}
	return super._close_difficulty(player_won, draw)


func _on_modo_trocado(novo_vs_ai: bool) -> void:
	if not game_over and not moves.is_empty():
		top_bar.oferecer_modo(vs_ai)
		_confirm_restart(_change_mode.bind(novo_vs_ai))
		var mode := tr("MODE_VS_AI") if novo_vs_ai else tr("MODE_TWO_PLAYERS")
		_restart_dialog.title = tr("MODE_LABEL") % mode
		_restart_dialog.ok_button_text = mode
		_restart_dialog.reset_size()
		return
	_change_mode(novo_vs_ai)


func _change_mode(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


# --------------------------------------------------------------- mesa

## Em rede o convidado joga de pretas: a mesa gira meia volta para as pecas
## dele ficarem embaixo. Tabuleiro e pecas giram juntos, e os alvos do toque
## sao reprojetados da mesa girada.
func _orientar() -> void:
	var giro := PI if ((em_rede or vs_ai) and _meu() == ChessRules.BLACK) else 0.0
	board_3d.rotation.y = giro
	pieces_root.rotation.y = giro
	for old in coordinates.get_children():
		old.queue_free()
	var borda := 4.0 * board_3d.cell_size + Tokens3D.BOARD_FRAME_WIDTH * 0.5
	for i in 8:
		var casa := board_3d.get_cell_position_3d(i, i)
		var n := 7 - i if giro != 0.0 else i
		_coordenada("abcdefgh"[n], Vector3(casa.x, 0.04, borda))
		_coordenada(str(8 - n), Vector3(-borda, 0.04, casa.z))
	_setup_targets()


func _coordenada(texto: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = texto
	label.font_size = 48
	label.pixel_size = 0.0043
	label.modulate = Color("#ffe4ac")
	label.outline_size = 6
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	coordinates.add_child(label)


func _enquadrar() -> void:
	fit_table(board_3d.content_size(), Vector3.ZERO, -1.0 if classic_view else 60.0)


func _trocar_vista() -> void:
	if _drag_piece != null or not _promo_pendente.is_empty():
		return
	classic_view = not classic_view
	btn_view.text = "3D" if classic_view else "2D"
	for idx in pieces_3d:
		pieces_3d[idx].queue_free()
		pieces_3d[idx] = _criar_peca(idx, estado.b[idx])
	_enquadrar()
	if selected >= 0:
		_mostrar_selecao()


func _cell(idx: int) -> Vector2i:
	return Vector2i(idx >> 3, idx & 7)


## Altura de apoio da peca: o topo da casa, nunca um valor solto.
func _cell_pos(idx: int) -> Vector3:
	return board_3d.get_cell_position_3d(idx >> 3, idx & 7, Tokens3D.TILE_THICKNESS)


func _sync_pieces() -> void:
	for p in pieces_root.get_children():
		p.queue_free()
	pieces_3d.clear()
	var b: PackedInt32Array = estado["b"]
	for idx in 64:
		if b[idx] != 0:
			pieces_3d[idx] = _criar_peca(idx, b[idx])
	board_3d.clear_states()
	_marcar_xeque()


func _criar_peca(idx: int, peca: int) -> Token3D:
	var tok := ChessPieces3D.criar(absi(peca), signi(peca))
	tok.position = _cell_pos(idx)
	pieces_root.add_child(tok)
	ChessPieces3D.vestir(tok, absi(peca), classic_view)
	return tok


## O rei em xeque fica marcado em vermelho enquanto o xeque durar.
func _marcar_xeque() -> void:
	picker.queue_redraw()
	if not ChessRules.is_in_check(estado):
		return
	var k := ChessRules.king_square(estado["b"], int(estado["turn"]))
	if k >= 0:
		board_3d.set_cells_state([_cell(k)], Board3D.CellState.INVALID)


func _update_score() -> void:
	var brancas := int(estado.get("white_score", 0))
	var pretas := int(estado.get("black_score", 0))
	if em_rede:
		var sou_branco := _meu() == ChessRules.WHITE
		set_duel_score(brancas if sou_branco else pretas, pretas if sou_branco else brancas, "NET_YOU", "NET_OPPONENT")
	elif not vs_ai:
		set_duel_score(brancas, pretas, "XADREZ_WHITE", "XADREZ_BLACK")
	elif player_side == ChessRules.BLACK:
		set_duel_score(pretas, brancas)
	else:
		set_duel_score(brancas, pretas)


func _pintar_nivel() -> void:
	if em_rede:
		shell.set_level(tr("NET_MODE_LABEL") % net_opponent_name())
	elif not vs_ai:
		shell.set_level(tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS"))
	else:
		var cor := tr("XADREZ_WHITE") if player_side == ChessRules.WHITE else tr("XADREZ_BLACK")
		shell.set_level("%s  ·  %s" % [cor, tr(DifficultyManager.tier_name(ai_level))])


func _pintar_status() -> void:
	_aviso.stop()
	var texto := ""
	if em_rede:
		texto = tr("NET_YOUR_TURN") if is_player_turn else tr("NET_THEIR_TURN") % net_opponent_name()
	elif not vs_ai:
		texto = tr("XADREZ_TURN_WHITE") if int(estado["turn"]) == ChessRules.WHITE else tr("XADREZ_TURN_BLACK")
	else:
		texto = tr("XADREZ_YOUR_TURN") if is_player_turn else tr("XADREZ_AI_TURN")
	if ChessRules.is_in_check(estado):
		texto = "%s %s" % [tr("XADREZ_CHECK"), texto]
	if not moves.is_empty():
		var i := (moves.size() - 1) & ~1
		texto += "   ·   %d. %s" % [1 + (i >> 1), "  ".join(moves.slice(i))]
	set_status(texto)
	if em_rede or vs_ai:
		set_active_side(is_player_turn)
	else:
		set_active_side(int(estado["turn"]) == ChessRules.WHITE)


# --------------------------------------------------------------- toque

## O picker fica por cima do picking fisico do Board3D e passa a ser a porta
## do toque: o toque simples cai em `_on_cell_clicked`, o arrasto nos tres
## sinais abaixo.
func _setup_picker() -> void:
	var chess_picker := ChessPicker.new()
	chess_picker.board = board_3d
	picker = chess_picker
	add_child(picker)
	picker.draw.connect(_draw_marks)
	env_3d.framing_changed.connect(func(_size: Vector2): picker.queue_redraw())
	picker.attach(env_3d, Tokens3D.TILE_THICKNESS)
	_setup_targets()
	picker.target_tapped.connect(func(id: Variant) -> void:
		var idx := int(id)
		_on_cell_clicked(idx >> 3, idx & 7))
	picker.drag_started.connect(_on_peca_pega)
	picker.drag_moved.connect(_on_peca_movida)
	picker.drag_ended.connect(_on_peca_solta)


func _draw_marks() -> void:
	for idx in 64:
		var state := board_3d.state_of(idx >> 3, idx & 7)
		if state == Board3D.CellState.NORMAL:
			continue
		var pos := _cell_pos(idx)
		var center := env_3d.camera.unproject_position(board_3d.to_global(pos))
		var ink := Color("#102532")
		var color := Color("#ffdf56")
		if state == Board3D.CellState.INVALID:
			color = Color("#ff534b")
		elif state == Board3D.CellState.VALID:
			color = Color("#65ffd6")
			if not pieces_3d.has(idx):
				var edge := pos + Vector3.RIGHT * board_3d.cell_size
				var radius := center.distance_to(env_3d.camera.unproject_position(board_3d.to_global(edge))) * 0.14
				picker.draw_circle(center, radius, ink, true, -1, true)
				picker.draw_circle(center, radius * 0.65, color, true, -1, true)
				continue
		var corners := PackedVector2Array()
		for dir in [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(1,0,1), Vector3(-1,0,1)]:
			var corner: Vector3 = pos + dir * board_3d.cell_size * 0.43
			corners.append(env_3d.camera.unproject_position(board_3d.to_global(corner)))
		for i in 4:
			var a := corners[i]
			var b := corners[(i + 1) % 4]
			if state == Board3D.CellState.LAST_MOVE:
				picker.draw_dashed_line(a, b, ink, 4, 6)
				picker.draw_dashed_line(a, b, Color.WHITE, 2, 6)
			else:
				for point in [b, corners[i - 1]]:
					var end := a.lerp(point, 0.3)
					picker.draw_line(a, end, ink, 6, true)
					picker.draw_line(a, end, color, 3, true)


func _setup_targets() -> void:
	if picker == null or not board_3d.is_inside_tree():
		return
	var alvos: Dictionary = {}
	for idx in 64:
		alvos[idx] = board_3d.to_global(_cell_pos(idx))
	picker.set_targets(alvos)


func _on_cell_clicked(r: int, c: int) -> void:
	if not _pode_tocar():
		return
	var idx := r * 8 + c
	for vm in valid_moves:
		if int(vm["to"]) == idx:
			_jogar_humano(vm)
			return
	var b: PackedInt32Array = estado["b"]
	var p := b[idx]
	if p != 0 and signi(p) == int(estado["turn"]):
		_selecionar(idx)
	elif selected >= 0:
		_rejeitar()


func _rejeitar() -> void:
	set_status(tr("XADREZ_BLOCKED") if valid_moves.is_empty() else tr("XADREZ_INVALID"))
	_aviso.start(1.5)
	AudioManager.play_error()


func _selecionar(idx: int) -> void:
	_pintar_status()
	selected = idx
	valid_moves = ChessRules.legal_moves(estado, idx)
	_mostrar_selecao()
	if valid_moves.is_empty():
		# Recusar calado e o que faz o jogo parecer quebrado: a peca treme.
		var tok: Token3D = pieces_3d.get(idx)
		if tok != null:
			tok.reject()
		_rejeitar()


## Marca a origem, levanta a peca e aponta cada destino. A ultima jogada e o
## xeque continuam marcados: sao informacao, nao selecao.
func _mostrar_selecao() -> void:
	board_3d.clear_states(Board3D.CellState.LAST_MOVE)
	_marcar_xeque()
	if selected < 0:
		return
	board_3d.set_cells_state([_cell(selected)], Board3D.CellState.SELECTED)
	var destinos: Array = []
	for vm in valid_moves:
		destinos.append(_cell(int(vm["to"])))
	board_3d.set_cells_state(destinos, Board3D.CellState.VALID)
	_baixar_pecas()
	var tok: Token3D = pieces_3d.get(selected)
	if tok != null:
		tok.select(true)


func _limpar_selecao() -> void:
	selected = -1
	valid_moves.clear()
	board_3d.clear_states(Board3D.CellState.LAST_MOVE)
	_marcar_xeque()
	_baixar_pecas()


func _baixar_pecas() -> void:
	for tok in pieces_3d.values():
		tok.select(false)


func _on_peca_pega(id: Variant) -> void:
	var origem := int(id)
	var b: PackedInt32Array = estado["b"]
	if not _pode_tocar() or b[origem] == 0 or signi(b[origem]) != int(estado["turn"]):
		picker.cancel_drag()
		return
	var tok: Token3D = pieces_3d.get(origem)
	if tok == null:
		picker.cancel_drag()
		return
	_selecionar(origem)
	_drag_piece = tok
	_drag_from = origem
	tok.set_lift(Tokens3D.LIFT_DRAG)


func _on_peca_movida(_from_id: Variant, _over: Variant, world: Vector3) -> void:
	if _drag_piece == null or world == Vector3.INF:
		return
	# Acompanha o dedo sem tween: tween aqui atrasaria a peca em relacao ao
	# ponto tocado, e o gesto pareceria emperrado.
	var local: Vector3 = pieces_root.to_local(world)
	_drag_piece.position = Vector3(local.x, Tokens3D.TILE_THICKNESS, local.z)


func _on_peca_solta(_from_id: Variant, to: Variant) -> void:
	var tok := _drag_piece
	var origem := _drag_from
	_drag_piece = null
	_drag_from = -1
	if tok == null:
		return
	tok.set_lift(0.0)
	if to != null:
		var destino := int(to)
		for vm in valid_moves:
			if int(vm["to"]) == destino:
				if int(vm["promo"]) != 0:
					# A escolha da peca vem antes do lance: o peao espera na
					# casa dele enquanto o modal esta aberto.
					tok.slide_to(_cell_pos(origem))
				_jogar_humano(vm)
				return
		if destino != origem and not valid_moves.is_empty():
			_rejeitar()
	# Soltou fora de um destino: a peca volta. A selecao continua de pe para
	# quem prefere jogar com dois toques.
	tok.slide_to(_cell_pos(origem))
	tok.select(true)


# --------------------------------------------------------------- lances

func _jogar_humano(m: Dictionary) -> void:
	if int(m["promo"]) != 0:
		_promo_pendente = m
		_abrir_promocao()
		return
	_confirmar_humano(m)


func _confirmar_humano(m: Dictionary) -> void:
	if vs_ai and not em_rede:
		_historico.append({"estado": estado, "moves": moves.size(),
			"perdi": _perdi_peca, "fatos": _fatos.duplicate()})
	if em_rede:
		net_send({"from": int(m["from"]), "to": int(m["to"]), "promo": ChessRules.promo_letter(int(m["promo"]))})
	_aplicar(m)
	_depois_do_lance()


## Executa o lance na mesa e no estado. E o mesmo caminho para a pessoa, a
## IA e o outro aparelho: a mesa nao sabe quem jogou.
func _aplicar(m: Dictionary) -> void:
	var b: PackedInt32Array = estado["b"]
	var side := int(estado["turn"])
	var from := int(m["from"])
	var to := int(m["to"])
	var local := _lado_e_local(side)
	_estado_anterior = estado

	var comida := -1
	if bool(m["ep"]):
		comida = to + (8 if side > 0 else -8)
	elif b[to] != 0:
		comida = to
	if comida >= 0:
		var vitima: Token3D = pieces_3d.get(comida)
		if vitima != null:
			vitima.vanish()
		pieces_3d.erase(comida)
		if (em_rede or vs_ai) and -side == _meu():
			_perdi_peca = true

	var tok: Token3D = pieces_3d.get(from)
	pieces_3d.erase(from)
	if tok != null:
		pieces_3d[to] = tok
		tok.select(false)
		# O cavalo salta por cima; a captura tambem chega por cima da vitima.
		if absi(b[from]) == ChessRules.KNIGHT or comida >= 0:
			tok.jump_to(_cell_pos(to), Tokens3D.ARC_LONG if comida >= 0 else Tokens3D.ARC_SHORT)
		else:
			tok.slide_to(_cell_pos(to))

	if bool(m["castle"]):
		var linha := to & ~7
		var lado_rei := (to & 7) == 6
		var torre_de := linha + 7 if lado_rei else linha
		var torre_para := linha + 5 if lado_rei else linha + 3
		var torre: Token3D = pieces_3d.get(torre_de)
		pieces_3d.erase(torre_de)
		if torre != null:
			pieces_3d[torre_para] = torre
			torre.slide_to(_cell_pos(torre_para))

	estado = ChessRules.apply_move(estado, m)
	moves.append(ChessRules.san(_estado_anterior, m, estado))
	btn_moves.disabled = false
	if panel.visible and panel.showing_history:
		panel.history(moves)
	var promo := int(m["promo"])
	if promo != 0:
		_promover_visual(to, promo * side)

	if local:
		_lances_locais += 1
		if bool(m["castle"]):
			_fatos["xadrez_roque"] = true
		if bool(m["ep"]):
			_fatos["xadrez_en_passant"] = true
		if promo != 0:
			_fatos["xadrez_promocao"] = true

	selected = -1
	valid_moves.clear()
	board_3d.clear_states()
	board_3d.set_cells_state([_cell(from), _cell(to)], Board3D.CellState.LAST_MOVE)
	_marcar_xeque()
	_baixar_pecas()
	if AudioManager:
		if comida >= 0:
			AudioManager.play_capture()
		else:
			AudioManager.play_piece_place()
	_update_score()


## A peca promovida aparece quando o peao chega a casa, nao antes.
func _promover_visual(casa: int, peca: int) -> void:
	var tw := create_tween()
	tw.tween_interval(maxf(Quality3D.duration(Tokens3D.DUR_NORMAL), 0.001))
	tw.tween_callback(_trocar_peca.bind(casa, peca))


func _trocar_peca(casa: int, peca: int) -> void:
	var b: PackedInt32Array = estado["b"]
	# A partida pode ter recomecado, ou o lance sido desfeito, no meio do
	# deslize: so troca se a peca ainda e a promovida.
	if b[casa] != peca:
		return
	var velha: Token3D = pieces_3d.get(casa)
	if velha != null:
		velha.queue_free()
	pieces_3d[casa] = _criar_peca(casa, peca)
	if AudioManager:
		AudioManager.play_card_match()


func _depois_do_lance() -> void:
	var resultado := ChessRules.game_state(estado)
	if resultado != ChessRules.Result.PLAYING:
		_terminar(resultado)
		return
	is_player_turn = _vez_e_local()
	_pintar_status()
	if vs_ai and not em_rede and not is_player_turn:
		_vez_da_ia()


## Pensa fora da linha principal, durante a pausa de encenacao. A tarefa
## recebe copias planas do estado, nunca a cena: a cena pode ser fechada com
## a busca ainda rodando.
func _vez_da_ia() -> void:
	is_player_turn = false
	_pensando = true
	btn_undo.disabled = true
	_pintar_status()
	ChessAI.request_move(get_tree(), estado, ai_level, PAUSA_IA, _resposta_ia.bind(_geracao), _ponder)
	_ponder = null


func _resposta_ia(m: int, geracao: int) -> void:
	if not is_inside_tree() or geracao != _geracao or not _pensando or game_over:
		return
	_pensando = false
	btn_undo.disabled = _historico.is_empty()
	if m >= 0:
		_aplicar(ChessRules.decode(m, estado["b"]))
	_depois_do_lance()
	if ai_level == 10 and not game_over and is_player_turn and vs_ai and not em_rede:
		_ponder = ChessAI.ponder(estado)


## Desfaz o par de lances -- a resposta da maquina e o lance da pessoa. So
## contra a maquina: entre duas pessoas ou dois aparelhos nao se volta atras.
func _desfazer() -> void:
	if not vs_ai or em_rede or game_over or _pensando or _historico.is_empty():
		return
	play_click()
	_ponder = null
	var alvo: Dictionary = _historico.pop_back()
	estado = alvo.estado
	moves.resize(alvo.moves)
	_perdi_peca = alvo.perdi
	_fatos = alvo.fatos
	btn_moves.disabled = moves.is_empty()
	btn_undo.disabled = _historico.is_empty()
	picker.cancel_drag()
	_drag_piece = null
	_drag_from = -1
	_promo_pendente.clear()
	promo_modal.hide()
	_lances_locais = maxi(0, _lances_locais - 1)
	selected = -1
	valid_moves.clear()
	_sync_pieces()
	is_player_turn = _vez_e_local()
	_pintar_status()
	_update_score()


# --------------------------------------------------------------- rede

func _on_net_peer_left() -> void:
	# Sair da sala depois do mate ou empate preserva o resultado da partida.
	if game_over or not em_rede:
		return
	panel.hide()
	_promo_pendente.clear()
	promo_modal.hide()
	picker.cancel_drag()
	shell.timer.stop()
	super._on_net_peer_left()


## A jogada do outro aparelho. So na vez dele, e so se for legal aqui tambem.
func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or int(estado["turn"]) == _meu():
		return
	var from := int(payload.get("from", -1))
	var to := int(payload.get("to", -1))
	if from < 0 or from > 63 or to < 0 or to > 63:
		return
	var m := ChessRules.find_move(estado, from, to, ChessRules.promo_code(str(payload.get("promo", ""))))
	if m < 0:
		return
	_aplicar(ChessRules.decode(m, estado["b"]))
	_depois_do_lance()


# --------------------------------------------------------------- promocao

## O modal de promocao: quatro botoes grandes sobre um veu. Fica escondido e
## so aparece quando um peao da pessoa chega a ultima fileira.
func _montar_promocao() -> void:
	promo_modal = Control.new()
	promo_modal.name = "PromoModal"
	promo_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	promo_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	promo_modal.visible = false
	var veu := ColorRect.new()
	veu.color = Color(0.0, 0.0, 0.0, 0.55)
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veu.mouse_filter = Control.MOUSE_FILTER_STOP
	promo_modal.add_child(veu)
	var cartao := UIKit.cartao()
	cartao.set_anchors_preset(Control.PRESET_CENTER)
	cartao.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cartao.grow_vertical = Control.GROW_DIRECTION_BOTH
	var caixa := UIKit.vbox(12)
	caixa.add_child(UIKit.rotulo(tr("XADREZ_PROMOTE_TITLE"), UIKit.FONTE_SECAO, UIKit.OURO))
	var opcoes := [
		[ChessRules.QUEEN, "XADREZ_PROMO_QUEEN"],
		[ChessRules.ROOK, "XADREZ_PROMO_ROOK"],
		[ChessRules.BISHOP, "XADREZ_PROMO_BISHOP"],
		[ChessRules.KNIGHT, "XADREZ_PROMO_KNIGHT"],
	]
	for par in opcoes:
		var botao := UIKit.botao(tr(par[1]), UIKit.FONTE_SECAO)
		botao.custom_minimum_size = Vector2(320.0, UIKit.TOQUE_MIN)
		botao.focus_mode = Control.FOCUS_NONE
		UIKit.conectar_toque(botao, _on_promo_escolhida.bind(int(par[0])))
		caixa.add_child(botao)
	cartao.add_child(caixa)
	promo_modal.add_child(cartao)
	add_child(promo_modal)


func _abrir_promocao() -> void:
	if promo_modal != null:
		promo_modal.show()


func _on_promo_escolhida(peca: int) -> void:
	promo_modal.hide()
	if _promo_pendente.is_empty():
		return
	var from := int(_promo_pendente["from"])
	var to := int(_promo_pendente["to"])
	_promo_pendente = {}
	play_click()
	var m := ChessRules.find_move(estado, from, to, peca)
	if m < 0:
		return
	_confirmar_humano(ChessRules.decode(m, estado["b"]))


# --------------------------------------------------------------- fim

func _motivo(resultado: int) -> String:
	match resultado:
		ChessRules.Result.CHECKMATE:
			return tr("XADREZ_CHECKMATE")
		ChessRules.Result.STALEMATE:
			return tr("XADREZ_STALEMATE")
		ChessRules.Result.DRAW_MATERIAL:
			return tr("XADREZ_DRAW_MATERIAL")
		ChessRules.Result.DRAW_50:
			return tr("XADREZ_DRAW_50")
		ChessRules.Result.DRAW_REPETITION:
			return tr("XADREZ_DRAW_REPETITION")
		_:
			return ""


func _terminar(resultado: int) -> void:
	shell.timer.stop()
	panel.hide()
	btn_undo.hide()
	btn_level.hide()
	_baixar_pecas()
	var vencedor := 0
	if resultado == ChessRules.Result.CHECKMATE:
		vencedor = -int(estado["turn"])
	var motivo := _motivo(resultado)
	var flags: Array = _fatos.keys()
	if resultado == ChessRules.Result.STALEMATE:
		flags.append("xadrez_afogamento")
	var extra := {
		"mode": _modo(),
		"moves": _lances_locais,
		"time": float(shell.timer.get_time()),
		"flags": flags,
	}
	if not vs_ai and not em_rede:
		# Os dois estao na mesma mesa: o cartao anuncia o lado, nao "voce".
		if vencedor == 0:
			extra["draw"] = true
			finish_game(motivo, false, extra)
		else:
			var white := vencedor == ChessRules.WHITE
			var winner := tr("XADREZ_WHITE_WINS") if white else tr("XADREZ_BLACK_WINS")
			finish_game("%s — %s" % [winner, motivo], white, extra)
		return
	var meu := _meu()
	if vencedor == meu:
		extra["perfect"] = not _perdi_peca
		extra["close_call"] = not _estado_anterior.is_empty() \
			and ChessRules.has_mate_in_one(_estado_anterior, -meu)
		flags.append("xadrez_mate")
		finish_game("%s — %s" % [motivo, tr("RESULT_YOU_WIN")], true, extra)
	elif vencedor == -meu:
		var msg := tr("NET_OPPONENT_WINS") % net_opponent_name() if em_rede else tr("RESULT_AI_WINS")
		finish_game("%s — %s" % [motivo, msg], false, extra)
	else:
		extra["draw"] = true
		finish_game(motivo, false, extra)
