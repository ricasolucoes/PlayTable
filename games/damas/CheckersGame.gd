extends BaseGame

## Damas: tabuleiro de bordo e nogueira sobre feltro, peças torneadas de marfim
## e ébano, e o adversário sentado do outro lado.

const Peca := preload("res://games/damas/CheckersPiece3D.gd")
const PECA := preload("res://games/damas/CheckersPiece3D.tscn")
const REFLEXO := preload("res://shared/3d/tabuleiro/salao_reflexo.gdshader")
const Gesto := TableSeat.Kind

const FELTRO := Color("1d5a48")
const INCLINACAO := 56.0
const ASSENTO_MAX := 380.0
const ASSENTO_MIN := 168.0
const ELENCO: Array[String] = ["", "Yumi", "Léo", "Clara", "Raul"]

## Um salto cabe na pausa de 0,4 s entre os saltos da cadeia da máquina.
const SALTO := 0.38
## Fila das capturadas, no tampo rente à moldura.
const FILA_ESCALA := 0.62
const FILA_PASSO := 0.47
const FILA_PX := 58.0
## A quina de perto da moldura projeta um pouco além da conta de `_projecao`.
const FOLGA_PX := 10.0

var grid_data: Grid2D
var selected_pos: Vector2i = Vector2i(-1, -1)
var valid_moves: Array[Dictionary] = []
## Meios-lances seguidos sem captura nem avanço de pedra.
var _sem_progresso := 0
var is_player_turn: bool = true
var continuing_capture_pos: Vector2i = Vector2i(-1, -1)
var pieces_3d: Dictionary = {}

## Degrau de 1 a 10 do DifficultyManager. Vira profundidade de busca da IA.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## Dois no mesmo aparelho: as obsidianas deixam de ser da maquina e passam a
## ser da pessoa ao lado. O tabuleiro nao muda -- o que muda e de quem sao as
## pecas que respondem ao toque agora.
var vs_ai: bool = true

## Partida com outro aparelho. Quem abriu a sala joga de marfim e começa.
var em_rede: bool = false

## O lado da vez na mesa compartilhada e em rede: 1 marfim, -1 obsidiana.
## Contra a maquina nao significa nada, porque quem toca e sempre o marfim.
var _lado_local: int = 1

var assento := TableSeat.new()

@onready var bandeja := Node3D.new()
@onready var board_3d: Board3D = $Board3D
@onready var pieces_root: Node3D = $PiecesRoot
@onready var game_shell: GameShell = $GameShell
@onready var level_label: Label = game_shell.level_label

## Toque e arrasto sobre as 64 casas, projetadas da propria mesa. Dois toques
## continuam valendo; pegar a peca com o dedo e o gesto que a pessoa tenta
## primeiro, e so o Resta Um e o Hanoi o aceitavam.
var picker: DragPicker3D = null

## Peca sendo arrastada, e de onde saiu.
var _drag_piece: Token3D = null
var _drag_from: Vector2i = Vector2i(-1, -1)

## Onde a ultima peca parou, para mostrar o lance de quem joga do outro lado.
var _ultima_origem: Vector2i = Vector2i(-1, -1)
var _ultimo_destino: Vector2i = Vector2i(-1, -1)

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = game_shell.status_label
	btn_restart = game_shell.btn_restart
	game_shell.restart_requested.connect(_on_btn_restart_pressed)
	ai_level = DifficultyManager.get_level(game_id)
	board_3d.setup_walnut_table(env_3d)
	board_3d.ocupada = func(i: int) -> bool: return pieces_3d.has(Vector2i(i / 8, i % 8))
	add_child(bandeja)
	_montar_salao()
	# O botao de modo entra ANTES do enquadramento: ele e HUD ancorada no topo,
	# `measure_hud_bands()` o mede, e o tabuleiro desce o suficiente para nao
	# ficar por baixo dele. Montado depois, a mesa era enquadrada sem saber que
	# ele existia e o botao comia o toque das casas de cima.
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	# O tabuleiro se anuncia para a camera: nao existe distancia escrita a mao.
	fit_table(board_3d.content_size(), Vector3.ZERO, INCLINACAO)
	board_3d.cell_clicked.connect(_on_cell_clicked)
	_setup_picker()
	_start_new_game()


# --------------------------------------------------------- salão e adversário

## O tampo desce a espessura do tabuleiro, que passa a ter lateral e sombra, e
## o verniz das peças reflete as luzes do salão.
func _montar_salao() -> void:
	_use_theme_room()
	room.set_felt(FELTRO)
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


func _lateral() -> bool:
	return size.x > size.y and size.x - size.y >= 220.0


## Quanto o tabuleiro ocupa acima e abaixo do próprio centro, em pixels, quando
## a largura da tela manda. É a conta do CameraRig3D para as duas bordas.
func _projecao(tela: Vector2) -> Vector2:
	var inclinacao := deg_to_rad(INCLINACAO)
	var meio := board_3d.content_size().x * 0.5 * Tokens3D.CAM_MARGIN
	var vertical := tan(deg_to_rad(Tokens3D.CAM_FOV) * 0.5)
	var perto := meio / (vertical * tela.x / tela.y)
	var longe := perto + 2.0 * meio * cos(inclinacao)
	return Vector2(1.0 / longe, 1.0 / perto) * meio * sin(inclinacao) / vertical * tela.y * 0.5


## Em retrato sobra altura: em cima senta o adversário, embaixo fica a fila das
## capturadas. A mesa não encolhe por causa deles.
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
	var centro := clampf(bandas.x + ASSENTO_MAX + mesa.x, (bandas.x + fundo) * 0.5, fundo - mesa.y - FOLGA_PX)
	return Vector2(centro * 2.0 - fundo, bandas.y)


func _apply_fit() -> void:
	super()
	_acomodar()


## Senta o adversário na borda distante da mesa, entre a placa e as peças.
func _acomodar() -> void:
	if room == null or env_3d == null or not is_inside_tree():
		return
	_arrumar_bandeja()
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
	assento.visible = altura >= ASSENTO_MIN
	if assento.visible:
		assento.size = Vector2(altura - TableSeat.PLATE * 0.62, altura)
		assento.position = Vector2(centro - assento.size.x * 0.5, pe - altura)
	_mostrar_nivel()
	var area := get_mobile_hud_metrics().content_rect
	var borda := pe - TableSeat.PLATE * 0.7 if assento.visible else pe - 24.0
	room.room_share = clampf((borda - area.position.y) / maxf(area.size.y, 1.0) / 0.9, 0.12, 0.36)


## Contra a máquina o assento leva nome e nível; com gente, o nome de quem está
## do outro lado.
func _pintar_assento() -> void:
	var persona := clampi(ai_level / 3, 0, 3) + 1
	assento.persona = persona as TableSeat.Persona
	if em_rede:
		assento.title = net_opponent_name()
		assento.caption = ""
	elif vs_ai:
		assento.title = ELENCO[persona]
		assento.caption = tr(DifficultyManager.tier_name(ai_level))
	else:
		assento.title = tr("SCORE_PLAYER_2").capitalize()
		assento.caption = ""


## A placa do adversário já diz o nível; o rótulo só volta quando ela não cabe.
func _mostrar_nivel() -> void:
	if level_label != null:
		level_label.text = "" if assento.visible else _texto_do_nivel()


## O lado que o assento representa.
func _lado_do_assento() -> int:
	return -_meu_lado() if em_rede else -1


## Quem joga agora, na placa do adversário e no placar.
func _mostrar_vez() -> void:
	var dele := not is_player_turn if em_rede or vs_ai else _lado_local < 0
	assento.active = dele and not game_over
	set_active_side(not dele)


func _reagir(lado: int, comeu: bool, coroou: bool) -> void:
	if lado == _lado_do_assento():
		assento.play(Gesto.WIN if coroou else (Gesto.BET if comeu else Gesto.CHECK))
	elif comeu or coroou:
		assento.play(Gesto.DRAW, 0.3)


# ----------------------------------------------------------------- capturadas

func _esvaziar_bandeja() -> void:
	for velha in bandeja.get_children():
		bandeja.remove_child(velha)
		velha.queue_free()


## Lugar da n-ésima peça capturada de um lado: diante de quem a capturou.
func _vaga(lado: int, n: int) -> Vector3:
	var meia := board_3d.content_size().x * 0.5
	var fora := meia + 0.30
	var corre := meia - 0.26 - n * FILA_PASSO
	var embaixo := 1 if is_zero_approx(board_3d.rotation.y) else -1
	var sinal := 1.0 if lado != embaixo else -1.0
	var chao := -Tokens3D.BOARD_SLAB_THICKNESS
	if _lateral():
		return Vector3(fora * sinal, chao, corre * sinal)
	return Vector3(-corre, chao, fora * sinal)


func _na_bandeja(lado: int) -> Array:
	var nome := "ivory" if lado > 0 else "obsidian"
	return bandeja.get_children().filter(func(p: Peca) -> bool: return p.material_name == nome)


func _arrumar_bandeja() -> void:
	for lado: int in [1, -1]:
		var fila := _na_bandeja(lado)
		for n in fila.size():
			var peca: Peca = fila[n]
			var lugar := _vaga(lado, n)
			if not peca._destino.is_equal_approx(lugar):
				peca.concluir()
				peca.position = lugar
				peca._destino = lugar


## Tira a vítima da casa e a manda para a borda depois que a outra passou.
func _recolher(casa: Vector2i) -> void:
	var peca: Peca = pieces_3d.get(casa)
	if peca == null:
		return
	pieces_3d.erase(casa)
	peca.concluir()
	var lado := 1 if peca.material_name == "ivory" else -1
	var n := _na_bandeja(lado).size()
	peca.reparent(bandeja)
	peca.sair(_vaga(lado, n), FILA_ESCALA, SALTO * 0.55)


func _mover_peca(peca: Peca, destino: Vector2i, comeu: bool) -> void:
	peca.viajar(_cell_pos(destino.x, destino.y), 0.50 if comeu else 0.24, SALTO, _pousou.bind(comeu))


func _pousou(comeu: bool) -> void:
	if AudioManager:
		if comeu:
			AudioManager.play_capture()
		else:
			AudioManager.play_piece_place()


func _coroar(peca: Peca, casa: Vector2i) -> void:
	peca.coroada.connect(func() -> void:
		board_3d.festejar_coroa(casa.x, casa.y)
		if AudioManager:
			AudioManager.play_card_match(), CONNECT_ONE_SHOT)
	peca.promote_queen()


## O picker fica por cima do picking fisico do Board3D e passa a ser a porta do
## toque: o toque simples continua caindo em `_on_cell_clicked`, e o arrasto
## ganha os tres sinais abaixo.
func _setup_picker() -> void:
	picker = DragPicker3D.new()
	add_child(picker)
	picker.attach(env_3d, Tokens3D.TILE_THICKNESS)
	_mirar_casas()
	picker.target_tapped.connect(func(id: Variant) -> void:
		var casa: Vector2i = id
		_on_cell_clicked(casa.x, casa.y))
	picker.drag_started.connect(_on_peca_pega)
	picker.drag_moved.connect(_on_peca_movida)
	picker.drag_ended.connect(_on_peca_solta)

## Quem entrou na sala joga de obsidiana e ve o tabuleiro do lado dele, entao
## as casas mudam de lugar na tela.
func _mirar_casas() -> void:
	var alvos: Dictionary = {}
	for r in range(CheckersRules.ROWS):
		for c in range(CheckersRules.COLS):
			alvos[Vector2i(r, c)] = board_3d.to_global(_cell_pos(r, c))
	picker.set_targets(alvos)


func _start_new_game() -> void:
	picker.cancel_drag()
	_drag_piece = null
	_drag_from = Vector2i(-1, -1)
	game_over = false
	em_rede = net_active()
	is_player_turn = not em_rede or net_side() == 1
	_lado_local = 1
	_sem_progresso = 0
	selected_pos = Vector2i(-1, -1)
	continuing_capture_pos = Vector2i(-1, -1)
	valid_moves.clear()
	btn_restart.hide()
	
	ai_level = DifficultyManager.get_level(game_id)
	_update_level_label()
	grid_data = CheckersRules.create_initial_board()
	_sync_pieces_3d()
	if top_bar != null:
		if em_rede:
			top_bar.esconder_modo()
		else:
			top_bar.oferecer_modo(vs_ai)
	board_3d.rotation.y = PI if em_rede and net_side() == 2 else 0.0
	pieces_root.rotation.y = board_3d.rotation.y
	_mirar_casas()
	assento.winner = false
	assento.play(Gesto.REST)
	_entrar_em_cena()
	_abrir_vez()


## As peças descem fileira por fileira, das duas bordas para o centro.
func _entrar_em_cena() -> void:
	for casa: Vector2i in pieces_3d:
		var fileira := mini(casa.x, 7 - casa.x)
		pieces_3d[casa].assentar(0.05 * fileira + 0.012 * casa.y)


## Anuncia a vez de quem joga daqui, já com as peças que têm de capturar.
func _abrir_vez() -> void:
	_mostrar_vez()
	var obrigada := is_player_turn and _marcar_obrigatorias()
	if obrigada:
		for casa: Vector2i in pieces_3d:
			if board_3d.state_of(casa.x, casa.y) == Board3D.CellState.VALID and not pieces_3d[casa]._viajando:
				pieces_3d[casa].festejar(SALTO)
	set_status(tr("CHECKERS_MUST_CAPTURE") if obrigada and (vs_ai or em_rede) else _frase_da_vez())


## Acende as peças obrigadas a capturar. Falso quando a captura não se impõe.
func _marcar_obrigatorias() -> bool:
	var moves := CheckersRules.get_all_valid_moves(grid_data, _lado())
	if moves.is_empty() or moves[0]["captures"].is_empty():
		return false
	board_3d.set_cells_state(moves.map(func(m: Dictionary) -> Vector2i: return m["from"]), Board3D.CellState.VALID)
	return true


func _frase_da_vez() -> String:
	if em_rede:
		return tr("NET_YOUR_TURN") if is_player_turn else tr("NET_THEIR_TURN") % net_opponent_name()
	return tr("CHECKERS_YOUR_TURN") if vs_ai else tr("TURN_PLAYER") % _numero_do_lado(_lado())


## De quem sao as pecas que o toque move agora. Contra a maquina e sempre o
## marfim; na mesa compartilhada alterna.
func _lado() -> int:
	return _lado_local if em_rede or not vs_ai else 1


## O lado das minhas pecas em rede.
func _meu_lado() -> int:
	return 1 if net_side() == 1 else -1


## O lado como numero de jogador, para as frases: marfim e o 1, obsidiana o 2.
static func _numero_do_lado(lado: int) -> int:
	return 1 if lado > 0 else 2


## O jogador trocou o modo: a partida recomeca, porque meia partida contra a
## maquina nao vira meia partida entre duas pessoas.
func _on_modo_trocado(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


func _update_level_label() -> void:
	_pintar_assento()
	_mostrar_nivel()


func _texto_do_nivel() -> String:
	if em_rede:
		return tr("NET_MODE_LABEL") % net_opponent_name()
	if not vs_ai:
		# Sem maquina na mesa nao ha degrau de IA para mostrar.
		return tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS")
	return DifficultyManager.label_for(game_id)

func _sync_pieces_3d() -> void:
	for p in pieces_root.get_children(): p.queue_free()
	pieces_3d.clear()
	_esvaziar_bandeja()
	_clear_marks()

	for r in range(CheckersRules.ROWS):
		for c in range(CheckersRules.COLS):
			var val: int = grid_data.get_cell(r, c)
			if val != 0:
				var piece: Peca = PECA.instantiate()
				piece.material_name = "ivory" if val > 0 else "obsidian"
				piece.position = _cell_pos(r, c)
				pieces_root.add_child(piece)
				pieces_3d[Vector2i(r, c)] = piece

				if absi(val) == 2:
					piece.vestir_coroa()

	_update_score()

## Altura de apoio da peca: o topo da casa, nunca um valor solto.
func _cell_pos(r: int, c: int) -> Vector3:
	return board_3d.get_cell_position_3d(r, c, Tokens3D.TILE_THICKNESS)

func _update_score() -> void:
	var player_count: int = 0
	var ai_count: int = 0
	for r in range(CheckersRules.ROWS):
		for c in range(CheckersRules.COLS):
			var val: int = grid_data.get_cell(r, c)
			if val > 0: player_count += 1
			elif val < 0: ai_count += 1
	if em_rede:
		var meu := player_count if _meu_lado() == 1 else ai_count
		set_duel_score(meu, player_count + ai_count - meu, "SCORE_YOU", net_opponent_name())
	elif vs_ai:
		set_duel_score(player_count, ai_count)
	else:
		set_duel_score(player_count, ai_count, "SCORE_PLAYER_1", "SCORE_PLAYER_2")

func _on_cell_clicked(r: int, c: int) -> void:
	if game_over or not is_player_turn: return
	
	var clicked_pos := Vector2i(r, c)
	
	for vm in valid_moves:
		if vm["to"] == clicked_pos:
			_jogar_daqui(selected_pos, vm)
			return
			
	if continuing_capture_pos != Vector2i(-1, -1):
		return
		
	var val: int = grid_data.get_cell(r, c)
	if val != 0 and signi(val) == _lado(): # Peça de quem joga agora
		_try_select(clicked_pos)
	else:
		_clear_selection()


func _try_select(origin: Vector2i) -> bool:
	var moves := CheckersRules.get_all_valid_moves(grid_data, _lado())
	for move in moves:
		if move["from"] == origin:
			selected_pos = origin
			valid_moves = CheckersRules.get_valid_moves_for_piece(grid_data, origin)
			_show_selection(origin)
			if continuing_capture_pos == Vector2i(-1, -1) and move["captures"].is_empty():
				set_status(_frase_da_vez())
			return true

	_clear_selection()
	var recusada: Peca = pieces_3d.get(origin)
	if recusada != null:
		recusada.concluir()
		recusada.reject()
	if moves.is_empty() or moves[0]["captures"].is_empty():
		set_status(tr("CHECKERS_BLOCKED"))
	else:
		set_status(tr("CHECKERS_MUST_CAPTURE"))
	return false


func _clear_marks() -> void:
	board_3d.alvo = -1
	board_3d.clear_states()


## Marca a origem, levanta a peca e aponta cada destino possivel. O destaque
## usa tom E anel: quem nao distingue as cores ainda ve a marca.
func _show_selection(origin: Vector2i) -> void:
	_clear_marks()
	board_3d.set_cell_state(origin.x, origin.y, Board3D.CellState.SELECTED)
	var destinations: Array = []
	var vitimas: Array = []
	for vm in valid_moves:
		destinations.append(vm["to"])
		if vm["captured"] != Vector2i(-1, -1):
			vitimas.append(vm["captured"])
	board_3d.set_cells_state(destinations, Board3D.CellState.VALID)
	board_3d.set_cells_state(vitimas, Board3D.CellState.INVALID)

	_lower_all_pieces()
	var piece = pieces_3d.get(origin)
	if piece:
		piece.select(true)

func _clear_selection() -> void:
	selected_pos = Vector2i(-1, -1)
	valid_moves.clear()
	_clear_marks()
	_lower_all_pieces()
	if is_player_turn and not game_over:
		_marcar_obrigatorias()

func _lower_all_pieces() -> void:
	for piece in pieces_3d.values():
		piece.select(false)

## O lance da pessoa daqui. Em rede ele viaja salto a salto, como e jogado.
func _jogar_daqui(from_pos: Vector2i, move_dict: Dictionary) -> void:
	var to_pos: Vector2i = move_dict["to"]
	if em_rede:
		net_send({"from": from_pos, "to": to_pos})
	_execute_player_move(from_pos, move_dict)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or is_player_turn:
		return
	if not (payload.get("from") is Vector2i and payload.get("to") is Vector2i):
		return
	# No meio de uma captura em cadeia so a peca que esta comendo pode andar.
	if continuing_capture_pos != Vector2i(-1, -1) and payload.get("from") != continuing_capture_pos:
		return
	# A lista geral traz a captura obrigatoria; a da peca, o lance pronto.
	var same := func(move: Dictionary) -> bool:
		return move["from"] == payload.get("from") and move["to"] == payload.get("to")
	if not CheckersRules.get_all_valid_moves(grid_data, _lado()).any(same):
		return
	var origin: Vector2i = payload["from"]
	for move in CheckersRules.get_valid_moves_for_piece(grid_data, origin):
		if same.call(move):
			_execute_player_move(origin, move)
			return


func _execute_player_move(from_pos: Vector2i, move_dict: Dictionary) -> void:
	var to_pos = move_dict["to"]
	var captured_pos = move_dict["captured"]
	
	var piece_3d = pieces_3d.get(from_pos)
	if piece_3d:
		pieces_3d.erase(from_pos)
		pieces_3d[to_pos] = piece_3d
		piece_3d.select(false)
		_mover_peca(piece_3d, to_pos, captured_pos != Vector2i(-1, -1))
		
	if captured_pos != Vector2i(-1, -1):
		_recolher(captured_pos)

	# `apply_move` devolve um Dicionario, e todo Dicionario cheio e verdadeiro:
	# lido como bandeira, ele coroava TODA peca a cada lance -- a coroa nascia
	# na primeira jogada de cada peca e a animacao rodava de novo a cada passo.
	# A coroacao de verdade e a peca simples que virou dama neste lance.
	var era_dama := _is_queen(from_pos)
	_contar_progresso(era_dama, captured_pos)
	CheckersRules.apply_move(grid_data, from_pos, to_pos, captured_pos)
	var coroou := not era_dama and _is_queen(to_pos)
	if piece_3d and coroou:
		_coroar(piece_3d, to_pos)
	_reagir(signi(int(grid_data.get_cell(to_pos.x, to_pos.y))), captured_pos != Vector2i(-1, -1), coroou)

	_clear_marks()

	if captured_pos != Vector2i(-1, -1):
		var further_captures := CheckersRules.get_captures_for_piece(grid_data, to_pos)
		if further_captures.size() > 0:
			_update_score()
			continuing_capture_pos = to_pos
			selected_pos = to_pos
			valid_moves = further_captures
			# `_show_selection` ja pinta origem e destinos pelos estados certos.
			# Aqui a cena voltava a API por cor, cuja comparacao nao casava, e o
			# realce sumia justamente na captura multipla -- a jogada em que mais
			# se precisa ver para onde a peca ainda pode ir.
			if not is_player_turn:
				return  # quem escolhe a continuacao esta no outro aparelho
			_show_selection(to_pos)
			set_status(tr("CHECKERS_MUST_CHAIN"))
			return
			
	continuing_capture_pos = Vector2i(-1, -1)
	selected_pos = Vector2i(-1, -1)
	valid_moves.clear()
	_ultima_origem = from_pos
	_ultimo_destino = to_pos
	_check_game_end_or_ai_turn()

func _check_game_end_or_ai_turn() -> void:
	var round_id := _round_serial
	_update_score()
	var winner := CheckersRules.check_game_over(grid_data, -_lado_local if em_rede or not vs_ai else -1)
	if winner != 0 or _sem_progresso >= CheckersRules.DRAW_LIMIT:
		_end_game(winner)
		return
		
	if em_rede:
		_lado_local = -_lado_local
		is_player_turn = _lado_local == _meu_lado()
		_clear_selection()
		_marcar_ultimo_lance()
		_abrir_vez()
		return

	# Mesa compartilhada: a vez atravessa o tabuleiro sem sair do aparelho, e
	# `is_player_turn` continua verdadeiro porque quem joga agora tambem esta aqui.
	if not vs_ai:
		_lado_local = -_lado_local
		_clear_selection()
		_marcar_ultimo_lance()
		_abrir_vez()
		return

	is_player_turn = false
	_marcar_ultimo_lance()
	_mostrar_vez()
	set_status(tr("CHECKERS_AI_TURN"))

	# A busca roda fora da linha principal e comeca junto com a pausa de
	# encenacao: no degrau 10 ela leva perto de meio segundo aqui e mais num
	# telefone, e travar a tela por isso e defeito. Como ela corre durante a
	# pausa que ja existia, na pratica a IA continua respondendo no mesmo tempo.
	var saida: Array = []
	var tarefa := WorkerThreadPool.add_task(
		CheckersAI.pensar_em_tarefa.bind(grid_data.clone(), -1, ai_level, saida))

	await _collect_search(get_tree(), tarefa)
	if _same_round(round_id) and vs_ai and not game_over:
		_play_ai_turn(saida[0] if not saida.is_empty() else {})


func _marcar_ultimo_lance() -> void:
	board_3d.set_cells_state([_ultima_origem, _ultimo_destino], Board3D.CellState.LAST_MOVE)


## A espera não depende da cena: recolha a tarefa mesmo ao voltar ao menu.
static func _collect_search(tree: SceneTree, task: int) -> void:
	await tree.create_timer(0.6).timeout
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)


## Encena o turno que a busca escolheu, salto a salto.
##
## `turno` traz a cadeia de capturas inteira. Antes a cena continuava a cadeia
## sozinha pegando `further[0]`, a primeira da lista, e desmanchava a linha que
## a busca tinha calculado.
func _play_ai_turn(turno: Dictionary) -> void:
	var round_id := _round_serial
	if turno.is_empty():
		_end_game(1)
		return

	var origem: Vector2i = turno["from"]
	var pos: Vector2i = origem
	var piece_3d = pieces_3d.get(origem)
	if piece_3d:
		piece_3d.select(false)

	for i in range(turno["hops"].size()):
		if i > 0:
			await get_tree().create_timer(0.4).timeout
			if not _same_round(round_id) or not vs_ai or game_over:
				return
		var hop: Dictionary = turno["hops"][i]
		var destino: Vector2i = hop["to"]
		var comida: Vector2i = hop["captured"]

		if piece_3d:
			pieces_3d.erase(pos)
			pieces_3d[destino] = piece_3d
			_mover_peca(piece_3d, destino, comida != Vector2i(-1, -1))

		if comida != Vector2i(-1, -1):
			_recolher(comida)

		var era_dama := _is_queen(pos)
		_contar_progresso(era_dama, comida)
		CheckersRules.apply_move(grid_data, pos, destino, comida)
		var coroou := not era_dama and _is_queen(destino)
		if piece_3d and coroou:
			_coroar(piece_3d, destino)
		_reagir(-1, comida != Vector2i(-1, -1), coroou)
		pos = destino
		_update_score()

	_ultima_origem = origem
	_ultimo_destino = pos
	_clear_marks()
	_marcar_ultimo_lance()
	var winner := CheckersRules.check_game_over(grid_data, 1)
	if winner != 0 or _sem_progresso >= CheckersRules.DRAW_LIMIT:
		_end_game(winner)
		return

	is_player_turn = true
	_abrir_vez()


func _contar_progresso(dama: bool, captured: Vector2i) -> void:
	_sem_progresso = _sem_progresso + 1 if dama and captured == Vector2i(-1, -1) else 0


func _is_queen(pos: Vector2i) -> bool:
	return absi(int(grid_data.get_cell(pos.x, pos.y))) == 2


# ---------------------------------------------------------------------------
# Arrastar peca
# ---------------------------------------------------------------------------

func _on_peca_pega(id: Variant) -> void:
	var origem: Vector2i = id
	var dono := signi(int(grid_data.get_cell(origem.x, origem.y)))
	if game_over or not is_player_turn or dono != _lado():
		picker.cancel_drag()
		return
	# No meio de uma captura em cadeia so a peca que esta comendo pode andar.
	if continuing_capture_pos != Vector2i(-1, -1) and origem != continuing_capture_pos:
		picker.cancel_drag()
		return
	var piece: Token3D = pieces_3d.get(origem)
	if piece == null or not _try_select(origem):
		picker.cancel_drag()
		return
	_drag_piece = piece
	_drag_from = origem
	piece.set_lift(Tokens3D.LIFT_DRAG)


func _on_peca_movida(_from_id: Variant, over: Variant, world: Vector3) -> void:
	if _drag_piece == null or world == Vector3.INF:
		return
	board_3d.alvo = over.x * CheckersRules.COLS + over.y if over is Vector2i else -1
	# Acompanha o dedo sem tween: tween aqui atrasaria a peca em relacao ao
	# ponto tocado, e o gesto pareceria emperrado.
	var local: Vector3 = pieces_root.to_local(world)
	_drag_piece.position = Vector3(local.x, Tokens3D.TILE_THICKNESS, local.z)


func _on_peca_solta(_from_id: Variant, to: Variant) -> void:
	var piece: Token3D = _drag_piece
	var origem: Vector2i = _drag_from
	_drag_piece = null
	_drag_from = Vector2i(-1, -1)
	if piece == null:
		return
	piece.set_lift(0.0)
	board_3d.alvo = -1
	# A partida pode ter acabado com a peça no dedo: o outro saiu da sala.
	if to != null and not game_over:
		var destino: Vector2i = to
		for vm in valid_moves:
			if vm["to"] == destino:
				# `viajar` sai de onde a peca esta -- debaixo do dedo -- e nao
				# da casa de origem, que e o que faz o pouso parecer continuar
				# o gesto em vez de recomecar.
				_jogar_daqui(origem, vm)
				return
	# Soltou fora de um destino: a peca volta para a casa dela. A selecao
	# continua de pe para quem prefere jogar com dois toques.
	piece.slide_to(_cell_pos(origem.x, origem.y))
	piece.select(true)



## O lado que venceu pula em onda e o adversário reage ao resultado.
func _encenar_fim(winner: int) -> void:
	_clear_marks()
	_lower_all_pieces()
	assento.active = false
	assento.react(0 if winner == 0 else (1 if winner == _lado_do_assento() else -1), SALTO)
	var ordem := 0
	for casa: Vector2i in pieces_3d:
		if signi(int(grid_data.get_cell(casa.x, casa.y))) == winner and casa != _ultimo_destino:
			pieces_3d[casa].festejar(SALTO + 0.05 * ordem)
			ordem += 1


func _end_game(winner: int) -> void:
	_encenar_fim(winner)
	if winner == 0:
		finish_game(tr("DRAW_TITLE"), false, {"draw": true,
			"mode": "online" if em_rede else ("ai" if vs_ai else "versus")})
		return
	if em_rede:
		var venci := winner == _meu_lado()
		finish_game(tr("RESULT_YOU_WIN") if venci else tr("NET_OPPONENT_WINS") % net_opponent_name(),
			venci, {"mode": "online"})
		return
	if not vs_ai:
		# Os dois estao na mesma mesa: o cartao anuncia o lado que venceu.
		var numero := _numero_do_lado(winner)
		finish_game(tr("PLAYER_WINS") % numero, numero == 1, {"mode": "versus"})
		return
	var antes := DifficultyManager.get_level(game_id)
	if winner == 1:
		finish_game(tr("RESULT_YOU_WIN"), true)
	else:
		finish_game(tr("RESULT_AI_WINS"))

	# `finish_game` publica a partida e o BaseGame move o degrau. O aviso vem
	# depois porque so ai o degrau novo existe.
	var depois := DifficultyManager.get_level(game_id)
	ai_level = depois
	_update_level_label()
	var aviso := DifficultyManager.change_notice(depois, depois - antes)
	if aviso != "":
		set_status("%s\n%s" % [status_label.text, aviso])


func net_waiting_me() -> bool:
	return is_player_turn
