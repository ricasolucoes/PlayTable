class_name ResultPanel
extends CanvasLayer

## O cartao de fim de partida: o que aconteceu e o que fazer em seguida.
##
## Ate aqui a partida terminava num rotulo de status e num botao de reiniciar
## que nem toda cena mostrava. Na Torre de Hanoi a pessoa vencia e a tela nao
## dizia mais nada -- "depois que ganhei nao deu pra fazer mais nada". E a
## escada de dificuldade andava a cada partida sem ninguem ver.
##
## Este cartao e comum aos jogos: `BaseGame.finish_game()` o apresenta com o
## resultado, o degrau em que a partida foi jogada e para onde a escada foi, e
## oferece o proximo passo -- **Proximo nivel** quando a escada subiu, jogar de
## novo caso contrario, e o menu. Tocar fora do cartao o esconde para a pessoa
## olhar a mesa; o botao de reiniciar de cada cena continua la.

signal primary_pressed
signal menu_pressed
signal dismissed
## A pessoa tocou fora do cartão para olhar a mesa.
signal put_away

## A cena não tem outro botão de recomeçar: o toque fora não fecha o cartão.
var sticky := false

## Quanto a comemoracao da mesa fica sozinha antes de o cartao entrar.
const ATRASO := 0.9
const FADE := 0.25
const LARGURA := 600.0

## Deitado: parte da largura da tela, o minimo legivel, e a largura abaixo da
## qual os dois botoes nao cabem lado a lado.
const FATIA_DEITADO := 0.30
const LARGURA_MIN := 380.0
const LARGURA_FILA := 520.0

var _veu: Control = null
var _card: PanelContainer = null
var _titulo: Label = null
var _mensagem: Label = null
var _degrau: Label = null
var _btn_primario: Button = null
var _btn_menu: Button = null
var _fila: BoxContainer = null

var _pendente: int = 0
var _mostrando: bool = false
var _primario_e_proximo: bool = false


func _init() -> void:
	set_meta("allow_overlay", true)


func _ready() -> void:
	layer = 90
	_montar()
	_esconder_agora()
	get_viewport().size_changed.connect(_ao_girar)


func _ao_girar() -> void:
	if _mostrando:
		_posicionar()


func _montar() -> void:
	_veu = Control.new()
	_veu.name = "Veu"
	_veu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veu.mouse_filter = Control.MOUSE_FILTER_STOP
	_veu.gui_input.connect(_on_veu_input)
	add_child(_veu)

	_card = PanelContainer.new()
	_card.name = "Cartao"
	_card.custom_minimum_size = Vector2(LARGURA, 0)
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 0.5
	_card.anchor_bottom = 0.5
	_card.offset_left = -LARGURA * 0.5
	_card.offset_right = LARGURA * 0.5
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	# O cartao engole o toque para o veu nao o ler como "tocou fora".
	_card.mouse_filter = Control.MOUSE_FILTER_STOP

	var style := TableStyle.plate(TableStyle.NIGHT, TableStyle.GOLD, 22)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	_card.add_theme_stylebox_override("panel", style)
	_veu.add_child(_card)

	var col := UIKit.vbox(12)
	_card.add_child(col)

	_titulo = UIKit.rotulo("", UIKit.FONTE_TITULO, UIKit.OURO)
	_titulo.name = "Titulo"
	_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_titulo)

	_mensagem = UIKit.paragrafo("", UIKit.FONTE_CORPO, UIKit.TEXTO)
	_mensagem.name = "Mensagem"
	_mensagem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_mensagem)

	_degrau = UIKit.paragrafo("", UIKit.FONTE_MIUDA, UIKit.OURO_FRACO)
	_degrau.name = "Degrau"
	_degrau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_degrau)

	_fila = BoxContainer.new()
	_fila.add_theme_constant_override("separation", 12)
	_fila.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(_fila)

	_btn_menu = UIKit.botao(tr("BTN_MENU"), UIKit.FONTE_CORPO)
	_btn_menu.name = "BtnMenu"
	_btn_menu.custom_minimum_size = Vector2(150, UIKit.TOQUE_MIN)
	TableStyle.style_button(_btn_menu)
	UIKit.conectar_toque(_btn_menu, func() -> void: menu_pressed.emit())
	_fila.add_child(_btn_menu)

	_btn_primario = UIKit.botao("", UIKit.FONTE_SECAO)
	_btn_primario.name = "BtnPrimario"
	_btn_primario.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TableStyle.style_button(_btn_primario, true)
	UIKit.conectar_toque(_btn_primario, func() -> void: primary_pressed.emit())
	_fila.add_child(_btn_primario)


## Anuncia o fim da partida e, passado `ATRASO`, mostra o cartao.
##
## `level` e o degrau em que a escada ficou e `delta` quanto ela andou (+1, -1
## ou 0). Chamadas repetidas cancelam a anterior: so o ultimo resultado vale.
func present(won: bool, draw: bool, level: int, delta: int, message: String = "", dupla: bool = false) -> void:
	_preencher(won, draw, level, delta, message, dupla)
	_pendente += 1
	var minha := _pendente
	if ATRASO > 0.0 and is_inside_tree():
		await get_tree().create_timer(ATRASO).timeout
	if minha != _pendente or not is_inside_tree():
		return
	_revelar()


## O mesmo que `present`, sem espera. Para a suite e para quem ja esperou.
func present_now(won: bool, draw: bool, level: int, delta: int, message: String = "") -> void:
	_pendente += 1
	_preencher(won, draw, level, delta, message)
	_revelar()


## `resultado` é o da partida que já tinha acabado, `[mensagem, vitória, empate,
## dupla]`; vazio quando a saída foi no meio dela.
func present_disconnect(message: String, against_ai: bool, resultado: Array = []) -> void:
	_pendente += 1
	if resultado.is_empty():
		_preencher(false, false, 0, 0, message, true)
	else:
		_preencher(resultado[1], resultado[2], 0, 0, "%s\n%s" % [resultado[0], message], resultado[3])
	_btn_primario.text = tr("NET_PLAY_AI" if against_ai else "NET_PLAY_LOCAL")
	_revelar()


func _preencher(won: bool, draw: bool, level: int, delta: int, message: String, dupla: bool = false) -> void:
	if draw:
		_titulo.text = tr("DRAW_TITLE")
	elif won and not dupla:
		_titulo.text = tr("WIN_TITLE")
	else:
		_titulo.text = tr("RESULT_END_TITLE")

	if draw and message.get_slice("\n", 0).trim_prefix("🤝 ").strip_edges() == _titulo.text:
		message = message.substr(message.find("\n") + 1) if message.contains("\n") else ""
	_mensagem.text = message
	_mensagem.visible = message != ""

	_primario_e_proximo = won and delta > 0 and not dupla
	_btn_primario.text = tr("BTN_NEXT_LEVEL") if _primario_e_proximo else tr("BTN_RESTART")

	if dupla or level < 1:
		_degrau.text = ""
		_degrau.visible = false
	elif DifficultyManager != null:
		var aviso: String = DifficultyManager.change_notice(level, delta)
		if aviso == "":
			aviso = tr("DIFF_LABEL") % [level, DifficultyManager.MAX_LEVEL, tr(DifficultyManager.tier_name(level))]
		_degrau.text = aviso
		_degrau.visible = true
	else:
		_degrau.visible = false


## O cartao sai de cima da posicao final, que e o que a pessoa quer olhar: em
## retrato vai para o rodape; deitado, para a direita, onde sobra mesa.
func _posicionar() -> void:
	var tela := get_viewport().get_visible_rect().size
	var recorte := JogosSafeArea.insets(get_viewport())
	var em_pe := tela.y > tela.x
	var largura := LARGURA if em_pe else clampf(tela.x * FATIA_DEITADO, LARGURA_MIN, LARGURA)
	var ancora := 0.5 if em_pe else 1.0
	var direita := largura * 0.5 if em_pe else -(24.0 + recorte.z)
	_card.custom_minimum_size.x = largura
	_card.anchor_left = ancora
	_card.anchor_right = ancora
	_card.offset_left = direita - largura
	_card.offset_right = direita
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH if em_pe else Control.GROW_DIRECTION_BEGIN

	ancora = 1.0 if em_pe else 0.5
	var folga := -(24.0 + recorte.w) if em_pe else 0.0
	_card.anchor_top = ancora
	_card.anchor_bottom = ancora
	_card.offset_top = folga
	_card.offset_bottom = folga
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN if em_pe else Control.GROW_DIRECTION_BOTH

	# Empilhados, o principal vem em cima.
	_fila.vertical = largura < LARGURA_FILA
	_fila.move_child(_btn_primario, 0 if _fila.vertical else 1)


func _revelar() -> void:
	_posicionar()
	_mostrando = true
	visible = true
	_veu.visible = true
	_card.modulate.a = 0.0
	_card.scale = Vector2.ONE
	var tw := create_tween()
	tw.tween_property(_card, "modulate:a", 1.0, FADE)


## Esconde o cartao. O botao de reiniciar da cena continua valendo.
func dismiss() -> void:
	if not _mostrando and _pendente == 0:
		return
	_pendente += 1
	_esconder_agora()
	dismissed.emit()


func _esconder_agora() -> void:
	_mostrando = false
	visible = false
	if _veu:
		_veu.visible = false


func _on_veu_input(evento: InputEvent) -> void:
	var toque := evento is InputEventScreenTouch and (evento as InputEventScreenTouch).pressed
	var clique := evento is InputEventMouseButton and (evento as InputEventMouseButton).pressed
	if toque or clique:
		_veu.accept_event()
		if sticky:
			return
		dismiss()
		put_away.emit()


# -------------------------------------------------------------- para a suite

func is_showing() -> bool:
	return _mostrando


## Verdadeiro quando o botao principal leva ao proximo degrau.
func offers_next_level() -> bool:
	return _primario_e_proximo


func primary_text() -> String:
	return _btn_primario.text if _btn_primario else ""


func title_text() -> String:
	return _titulo.text if _titulo else ""


func difficulty_text() -> String:
	return _degrau.text if _degrau else ""
