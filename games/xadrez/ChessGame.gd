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

const Peca := preload("res://shared/3d/tabuleiro/ChessPiece3D.gd")
const Tabuleiro := preload("res://shared/3d/tabuleiro/ChessBoard3D.gd")
const REFLEXO := preload("res://shared/3d/tabuleiro/salao_reflexo.gdshader")
const Gesto := TableSeat.Kind

## Pausa de encenacao antes de a IA responder. A busca corre durante ela, e a
## peca da pessoa ja assentou quando a resposta sai.
const PAUSA_IA := 0.5

## Inclinacao da camera: baixa o bastante para a peca em pe mostrar o corpo.
const INCLINACAO_3D := 56.0
const INCLINACAO_2D := 74.0

## O adversario por faixa de nivel, na ordem de `TableSeat.Persona`.
const ELENCO: Array[String] = ["", "Yumi", "Léo", "Clara", "Raul"]
const ASSENTO_MAX := 330.0
const ASSENTO_MIN := 168.0

## Fila das capturadas, no tampo rente a moldura.
const FILA_ESCALA := 0.60
const FILA_PASSO := 0.41
const FILA_PX := 58.0

const TAMPO := Color(0.34, 0.205, 0.155)

## Preferencia guardada de quem joga com os simbolos planos.
const VISTA_2D := "xadrez_vista_2d"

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
var classic_view := false
var assento := TableSeat.new()
## Codigos das pecas capturadas, na ordem em que sairam da mesa.
var capturadas: Array[int] = []
@onready var bandeja := Node3D.new()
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

@onready var board_3d: Tabuleiro = $Board3D
@onready var pieces_root: Node3D = $PiecesRoot
@onready var shell: GameShell = $GameShell
@onready var rodape: BoxContainer = $UI/Rodape
@onready var _aviso := Timer.new()


class ChessPicker extends DragPicker3D:
	var board: Board3D
	## (ponto, casa sob o ponto) -> casa da peca cujo corpo foi tocado, ou -1.
	var body_at: Callable

	func target_at(point: Vector2) -> Variant:
		var world := world_at(point)
		if not world.is_finite():
			return null
		var cell := board.world_to_cell(world)
		var idx := cell.x * 8 + cell.y if cell.x >= 0 else -1
		var body: int = body_at.call(point, idx)
		if body >= 0:
			return body
		return idx if idx >= 0 else null


func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(restart_game)
	btn_level = UIKit.botao("")
	btn_undo = UIKit.botao(tr("BTN_UNDO"))
	btn_moves = UIKit.botao(tr("XADREZ_MOVES"))
	classic_view = bool(SaveManager.get_setting(VISTA_2D, false))
	btn_view = UIKit.botao("3D" if classic_view else "2D")
	for button: Button in [btn_level, btn_undo, btn_moves, btn_view]:
		TableStyle.style_button(button)
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.x = 172.0 if button != btn_view else 88.0
		rodape.add_child(button)
	UIKit.conectar_toque(btn_view, _trocar_vista)
	UIKit.conectar_toque(btn_undo, _desfazer)
	UIKit.conectar_toque(btn_level, _configurar)
	UIKit.conectar_toque(btn_moves, _abrir_historico)
	add_child(panel)
	panel.start_requested.connect(_nova_partida)
	# A súmula continua disponível depois de fechar o cartão de resultado.
	btn_restart.reparent(rodape)
	btn_restart.text = tr("XADREZ_START")
	btn_restart.custom_minimum_size.x = 232.0
	shell.get_node("ActionRail").set_meta("collapse_when_hidden", true)
	shell.get_node("ActionRail").hide()
	board_3d.setup_walnut_table(env_3d)
	board_3d.ocupada = func(idx: int) -> bool: return pieces_3d.has(idx)
	add_child(bandeja)
	_montar_salao()
	_aviso.one_shot = true
	add_child(_aviso)
	_aviso.timeout.connect(_pintar_status)
	resized.connect(_layout_actions)
	_layout_actions()
	board_3d.cell_clicked.connect(_on_cell_clicked)
	# HUD ancorada antes do enquadramento, para `measure_hud_bands()` medi-la.
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	_montar_promocao()
	_setup_picker()
	_start_new_game()
	begin_match(_modo())


func _lateral() -> bool:
	return size.x > size.y and size.x - size.y >= 220.0


func _layout_actions() -> void:
	var lateral := _lateral()
	rodape.vertical = lateral
	rodape.set_anchors_preset(Control.PRESET_CENTER_RIGHT if lateral else Control.PRESET_BOTTOM_WIDE)
	rodape.offset_left = -204.0 if lateral else 24.0
	rodape.offset_right = -12.0 if lateral else -24.0
	rodape.offset_top = -132.0 if lateral else -100.0
	rodape.offset_bottom = 256.0 if lateral else -12.0
	_sync_bandeja()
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
	capturadas.clear()
	board_3d.limpar_ameaca()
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
	for idx: int in pieces_3d:
		pieces_3d[idx].assentar(0.012 * ((idx & 7) + absi((idx >> 3) * 2 - 7)))
	assento.winner = false
	assento.play(Gesto.REST)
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
	board_3d.gravar_coordenadas(giro != 0.0)
	_setup_targets()


func _enquadrar() -> void:
	var mesa := board_3d.content_size()
	var tela := get_viewport_rect().size
	if tela.x > tela.y:
		# Deitado, as letras da borda de baixo encostavam no fim da tela.
		mesa.y *= 1.06
	fit_table(mesa, Vector3.ZERO, INCLINACAO_2D if classic_view else INCLINACAO_3D)


## O tampo desce a espessura do tabuleiro, que passa a ter lateral e sombra, e
## o verniz das pecas reflete as luzes do salao em vez do ceu cinza da mesa.
func _montar_salao() -> void:
	_use_theme_room()
	# Bordo tingido de escuro: o veio da nogueira disputa a vista com as casas.
	room.set_surface(MaterialFactory3D.get_wood_maple().albedo_texture, TAMPO, 1.7)
	env_3d.table_felt.position.y -= Tokens3D.BOARD_SLAB_THICKNESS
	var pintura := ShaderMaterial.new()
	pintura.shader = REFLEXO
	var ceu := Sky.new()
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	ceu.process_mode = Sky.PROCESS_MODE_QUALITY
	ceu.sky_material = pintura
	var ambiente := env_3d.world_env.environment
	ambiente.sky = ceu
	ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	assento.name = "Adversario"
	assento.set_meta("allow_overlay", true)
	assento.hide()
	room.add_child(assento)


## So a maquina tem retrato: em rede e na mesa compartilhada quem joga e gente.
func _tem_assento() -> bool:
	return vs_ai and not em_rede


## Quanto o tabuleiro ocupa acima e abaixo do proprio centro, em pixels, quando
## a largura da tela manda. E a conta do CameraRig3D para as duas bordas.
func _projecao(tela: Vector2) -> Vector2:
	var inclinacao := deg_to_rad(INCLINACAO_2D if classic_view else INCLINACAO_3D)
	var meio := board_3d.content_size().x * 0.5 * Tokens3D.CAM_MARGIN
	var vertical := tan(deg_to_rad(Tokens3D.CAM_FOV) * 0.5)
	var perto := meio / (vertical * tela.x / tela.y)
	var longe := perto + 2.0 * meio * cos(inclinacao)
	return Vector2(1.0 / longe, 1.0 / perto) * meio * sin(inclinacao) / vertical * tela.y * 0.5


## Em retrato a largura limita o tabuleiro e sobra altura. A sobra vira lugar
## para o adversario em cima e para a fila das capturadas embaixo, sempre sem
## encolher a mesa: o que nao couber fica de fora.
func measure_hud_bands() -> Vector2:
	var bandas := super()
	var tela := get_viewport_rect().size
	if _lateral() or tela.y <= 0.0:
		return bandas
	var mesa := _projecao(tela)
	var sobra := tela.y - bandas.x - bandas.y - mesa.y * 2.0
	if sobra <= 0.0:
		return bandas
	bandas.y += minf(FILA_PX, sobra * 0.5)
	var fundo := tela.y - bandas.y
	var centro := clampf(bandas.x + ASSENTO_MAX + mesa.x, (bandas.x + fundo) * 0.5, fundo - mesa.y)
	return Vector2(centro * 2.0 - fundo, bandas.y)


func _apply_fit() -> void:
	super()
	_acomodar()


## Senta o adversario na borda distante da mesa, entre a placa e as pecas.
func _acomodar() -> void:
	if room == null or env_3d == null or not is_inside_tree():
		return
	var camera := env_3d.camera
	var meia := board_3d.content_size().x * 0.5
	var topo := _game_header_end() + 14.0
	var altura := 0.0
	var centro := size.x * 0.5
	var pe := camera.unproject_position(Vector3(0.0, 0.0, -meia)).y - 34.0
	if _lateral():
		var livre := camera.unproject_position(Vector3(-meia, 0.0, meia)).x - 40.0
		altura = minf(livre + 40.0, ASSENTO_MAX)
		centro = livre * 0.5 + 12.0
		pe = topo + altura
	else:
		altura = minf(pe - topo, ASSENTO_MAX)
	assento.visible = _tem_assento() and altura >= ASSENTO_MIN
	if assento.visible:
		assento.size = Vector2(altura - TableSeat.PLATE * 0.62, altura)
		assento.position = Vector2(centro - assento.size.x * 0.5, pe - altura)
	# A borda de latao passa atras da placa do adversario.
	var area := get_mobile_hud_metrics().content_rect
	var borda := pe - TableSeat.PLATE * 0.7 if assento.visible else pe - 24.0
	room.room_share = clampf((borda - area.position.y) / maxf(area.size.y, 1.0) / 0.9, 0.12, 0.36)


func _pintar_assento() -> void:
	var persona := clampi(ai_level / 3, 0, 3) + 1
	assento.persona = persona as TableSeat.Persona
	assento.title = ELENCO[persona]
	assento.caption = tr(DifficultyManager.tier_name(ai_level))


func _trocar_vista() -> void:
	if _drag_piece != null or not _promo_pendente.is_empty():
		return
	classic_view = not classic_view
	SaveManager.set_setting(VISTA_2D, classic_view)
	btn_view.text = "3D" if classic_view else "2D"
	for idx in pieces_3d:
		pieces_3d[idx].queue_free()
		pieces_3d[idx] = _criar_peca(idx, estado.b[idx])
	_sync_bandeja()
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
	_sync_bandeja()
	board_3d.clear_states()
	_marcar_xeque()


func _criar_peca(idx: int, peca: int) -> Peca:
	var tok: Peca = ChessPieces3D.criar(absi(peca), signi(peca))
	tok.position = _cell_pos(idx)
	# A mesa gira para as pretas; a peca continua de frente para quem joga.
	tok.rotation.y = -pieces_root.rotation.y
	pieces_root.add_child(tok)
	ChessPieces3D.vestir(tok, absi(peca), classic_view)
	return tok


## Refaz a fila das capturadas de uma vez: lance desfeito, vista ou tela nova.
func _sync_bandeja() -> void:
	for velha in bandeja.get_children():
		velha.queue_free()
	var contagem := {ChessRules.WHITE: 0, ChessRules.BLACK: 0}
	for peca in capturadas:
		var tok: Peca = ChessPieces3D.criar(absi(peca), signi(peca))
		tok.position = _vaga(signi(peca), contagem[signi(peca)])
		tok.scale = Vector3.ONE * FILA_ESCALA
		bandeja.add_child(tok)
		ChessPieces3D.vestir(tok, absi(peca), classic_view)
		contagem[signi(peca)] += 1


## Lugar da n-esima peca capturada de um lado: diante de quem a capturou. Deitada
## a tela sobra nas laterais, e a fila sobe rente ao tabuleiro.
func _vaga(lado: int, n: int) -> Vector3:
	var meia := board_3d.content_size().x * 0.5
	var fora := meia + 0.30
	var corre := meia - 0.26 - n * FILA_PASSO
	var embaixo := ChessRules.WHITE if is_zero_approx(board_3d.rotation.y) else ChessRules.BLACK
	var sinal := 1.0 if lado != embaixo else -1.0
	var chao := -Tokens3D.BOARD_SLAB_THICKNESS
	if _lateral():
		return Vector3(fora * sinal, chao, corre * sinal)
	return Vector3(-corre, chao, fora * sinal)


## O rei em xeque fica marcado em vermelho enquanto o xeque durar.
func _marcar_xeque() -> void:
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
	_pintar_assento()
	# A placa do adversario ja diz o nivel, e o placar ja diz que sao dois.
	shell.level_label.visible = em_rede
	if em_rede:
		shell.set_level(tr("NET_MODE_LABEL") % net_opponent_name())
	elif not vs_ai:
		shell.set_level(tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS"))
	else:
		var cor := tr("XADREZ_WHITE") if player_side == ChessRules.WHITE else tr("XADREZ_BLACK")
		shell.set_level("%s  ·  %s" % [cor, tr(DifficultyManager.tier_name(ai_level))])


func _pintar_status() -> void:
	_aviso.stop()
	assento.active = _pensando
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
	chess_picker.body_at = _corpo_sob
	picker = chess_picker
	add_child(picker)
	picker.attach(env_3d, Tokens3D.TILE_THICKNESS)
	_setup_targets()
	picker.target_tapped.connect(func(id: Variant) -> void:
		var idx := int(id)
		_on_cell_clicked(idx >> 3, idx & 7))
	picker.drag_started.connect(_on_peca_pega)
	picker.drag_moved.connect(_on_peca_movida)
	picker.drag_ended.connect(_on_peca_solta)


## De pe, a peca cobre a casa de tras: o dedo na cabeca do rei cai na casa da
## frente. Vale o corpo tocado, salvo quando a casa sob o dedo ja e um destino
## ou outra peca da vez.
func _corpo_sob(ponto: Vector2, casa: int) -> int:
	if classic_view or estado.is_empty():
		return -1
	var b: PackedInt32Array = estado["b"]
	var vez := int(estado["turn"])
	if casa >= 0 and signi(b[casa]) == vez:
		return -1
	for vm in valid_moves:
		if int(vm["to"]) == casa:
			return -1
	var camera := env_3d.camera
	var melhor := -1
	var menor := INF
	for idx: int in pieces_3d:
		if signi(b[idx]) != vez:
			continue
		var pe := board_3d.to_global(_cell_pos(idx))
		var baixo := camera.unproject_position(pe)
		var alto := camera.unproject_position(pe + Vector3.UP * ChessPieces3D.ALTURA[absi(b[idx])])
		var raio := baixo.distance_to(camera.unproject_position(pe + Vector3.RIGHT * board_3d.cell_size)) * 0.32
		var d := ponto.distance_to(Geometry2D.get_closest_point_to_segment(ponto, baixo, alto))
		if d < raio and d < menor:
			menor = d
			melhor = idx
	return melhor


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


func _on_peca_movida(_from_id: Variant, over: Variant, world: Vector3) -> void:
	if _drag_piece == null or world == Vector3.INF:
		return
	board_3d.alvo = int(over) if over != null else -1
	# Acompanha o dedo sem tween: tween aqui atrasaria a peca em relacao ao
	# ponto tocado, e o gesto pareceria emperrado.
	var local: Vector3 = pieces_root.to_local(world)
	_drag_piece.position = Vector3(local.x, Tokens3D.TILE_THICKNESS, local.z)


func _on_peca_solta(_from_id: Variant, to: Variant) -> void:
	var tok := _drag_piece
	var origem := _drag_from
	_drag_piece = null
	_drag_from = -1
	board_3d.alvo = -1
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
			"perdi": _perdi_peca, "fatos": _fatos.duplicate(), "capturadas": capturadas.size()})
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
		_recolher(pieces_3d.get(comida), b[comida])
		pieces_3d.erase(comida)
		if (em_rede or vs_ai) and -side == _meu():
			_perdi_peca = true

	var tok: Peca = pieces_3d.get(from)
	pieces_3d.erase(from)
	board_3d.limpar_ameaca()
	if tok != null:
		pieces_3d[to] = tok
		# O cavalo salta por cima; a captura tambem chega por cima da vitima.
		var altura := 0.80 if absi(b[from]) == ChessRules.KNIGHT else (0.45 if comida >= 0 else 0.20)
		tok.viajar(_cell_pos(to), altura, Peca.DURACAO, _pousou.bind(comida >= 0, moves.size() + 1))

	if bool(m["castle"]):
		var linha := to & ~7
		var lado_rei := (to & 7) == 6
		var torre_de := linha + 7 if lado_rei else linha
		var torre_para := linha + 5 if lado_rei else linha + 3
		var torre: Peca = pieces_3d.get(torre_de)
		pieces_3d.erase(torre_de)
		if torre != null:
			pieces_3d[torre_para] = torre
			# A torre passa por cima do rei, como na mesa de verdade.
			torre.viajar(_cell_pos(torre_para), 1.2, Peca.DURACAO + 0.12)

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
	if _tem_assento() and local and (ChessRules.is_in_check(estado) or (comida >= 0 and absi(b[comida]) >= ChessRules.ROOK)):
		assento.play(Gesto.DRAW, 0.3)
	_update_score()


## A vitima sai para a fila de quem a capturou enquanto a outra chega.
func _recolher(tok: Peca, peca: int) -> void:
	var n := 0
	for outra in capturadas:
		if signi(outra) == signi(peca):
			n += 1
	capturadas.append(peca)
	if tok != null:
		tok.reparent(bandeja)
		tok.recolher(_vaga(signi(peca), n), FILA_ESCALA)


## A peca tocou a casa. `lance` e o numero do lance que a trouxe: se a posicao
## ja andou, o xeque anunciado seria o de outra jogada.
func _pousou(captura: bool, lance: int) -> void:
	if AudioManager:
		if captura:
			AudioManager.play_capture()
		else:
			AudioManager.play_piece_place()
	if lance != moves.size() or game_over or not ChessRules.is_in_check(estado):
		return
	var turno := int(estado["turn"])
	var rei := ChessRules.king_square(estado["b"], turno)
	for m in ChessRules.pseudo_moves(estado["b"], -turno, 0, -1):
		if ChessRules.move_to(m) == rei:
			board_3d.mostrar_ameaca(ChessRules.move_from(m), rei)
			break
	if pieces_3d.has(rei):
		pieces_3d[rei].reject()


## A peca promovida aparece quando o peao chega a casa, nao antes.
func _promover_visual(casa: int, peca: int) -> void:
	var tw := create_tween()
	tw.tween_interval(maxf(Quality3D.duration(Peca.DURACAO), 0.001))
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
	pieces_3d[casa].nascer()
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
		assento.play(Gesto.CHECK)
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
	capturadas.resize(alvo.capturadas)
	board_3d.limpar_ameaca()
	assento.play(Gesto.REST)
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
	var cartao := PanelContainer.new()
	var placa := TableStyle.plate(Color("1d1317"))
	placa.set_content_margin_all(20)
	cartao.add_theme_stylebox_override("panel", placa)
	cartao.set_anchors_preset(Control.PRESET_CENTER)
	cartao.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cartao.grow_vertical = Control.GROW_DIRECTION_BOTH
	var caixa := UIKit.vbox(16)
	var titulo := UIKit.rotulo(tr("XADREZ_PROMOTE_TITLE"), UIKit.FONTE_SECAO, TableStyle.GOLD)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caixa.add_child(titulo)
	var grade := GridContainer.new()
	grade.columns = 2
	grade.add_theme_constant_override("h_separation", 12)
	grade.add_theme_constant_override("v_separation", 12)
	caixa.add_child(grade)
	var opcoes := [
		[ChessRules.QUEEN, "XADREZ_PROMO_QUEEN"],
		[ChessRules.ROOK, "XADREZ_PROMO_ROOK"],
		[ChessRules.BISHOP, "XADREZ_PROMO_BISHOP"],
		[ChessRules.KNIGHT, "XADREZ_PROMO_KNIGHT"],
	]
	for par in opcoes:
		var botao := UIKit.botao(tr(par[1]))
		TableStyle.style_button(botao)
		botao.custom_minimum_size = Vector2(232.0, 176.0)
		botao.focus_mode = Control.FOCUS_NONE
		botao.icon = _retrato(par[0])
		botao.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		botao.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		UIKit.conectar_toque(botao, _on_promo_escolhida.bind(int(par[0])))
		grade.add_child(botao)
	cartao.add_child(caixa)
	promo_modal.add_child(cartao)
	add_child(promo_modal)


## Fotografa a peca de verdade para o botao, em vez de um simbolo de fonte.
func _retrato(tipo: int) -> ViewportTexture:
	var palco := SubViewport.new()
	palco.size = Vector2i(120, 120)
	palco.own_world_3d = true
	palco.transparent_bg = true
	palco.msaa_3d = Viewport.MSAA_4X
	palco.render_target_update_mode = SubViewport.UPDATE_ONCE
	var peca := MeshInstance3D.new()
	peca.mesh = ChessPieces3D.malha(tipo)
	peca.material_override = ChessPieces3D.material(true)
	palco.add_child(peca)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-42.0, -40.0, 0.0)
	luz.light_color = Color(1.0, 0.91, 0.78)
	luz.light_energy = 1.5
	palco.add_child(luz)
	var camera := Camera3D.new()
	camera.fov = 24.0
	palco.add_child(camera)
	var meio: float = ChessPieces3D.ALTURA[tipo] * 0.5
	camera.look_at_from_position(Vector3(0.0, meio + 1.3, 2.9), Vector3(0.0, meio, 0.0))
	promo_modal.add_child(palco)
	return palco.get_texture()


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


## O rei vencido deita para o lado mais livre, de preferencia para fora da mesa.
func _tombar_rei(lado: int) -> void:
	var casa := ChessRules.king_square(estado["b"], lado)
	var tok: Peca = pieces_3d.get(casa)
	if tok == null or classic_view:
		return
	var melhor := Vector2i(0, 1)
	var menor := INF
	for passo: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0),
			Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var custo := 0.0
		for n in [1, 2]:
			var c: Vector2i = _cell(casa) + passo * n
			if board_3d.is_valid_cell(c.x, c.y) and pieces_3d.has(c.x * 8 + c.y):
				custo += 3.0 - n
		if custo < menor:
			menor = custo
			melhor = passo
	# O token desfaz o giro da mesa; a direcao tem de passar por ele.
	tok.tombar(pieces_root.basis * Vector3(melhor.y, 0.0, melhor.x), Peca.DURACAO)
	env_3d.focus_on(tok.global_position)


func _terminar(resultado: int) -> void:
	shell.timer.stop()
	panel.hide()
	btn_undo.hide()
	btn_level.hide()
	_baixar_pecas()
	var vencedor := 0
	if resultado == ChessRules.Result.CHECKMATE:
		vencedor = -int(estado["turn"])
		_tombar_rei(-vencedor)
	if _tem_assento():
		assento.active = false
		assento.react(0 if vencedor == 0 else (-1 if vencedor == _meu() else 1), 0.5)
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
