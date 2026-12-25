extends Control

## Escolher com quem jogar: pela internet ou no mesmo Wi-Fi.
##
## A tela tem dois momentos. Fora de uma sala, mostra as salas abertas de todos
## os jogos, uma aba para a internet e outra para o Wi-Fi; os jogos só aparecem
## na folha do filtro e na de novo jogo. Dentro
## de uma, mostra quem já chegou, os lugares livres e o código ou endereço para
## chamar os outros. Quando a partida começa o `NetworkManager` troca de cena.
##
## Montada em código, como o MainMenu: quase tudo aqui muda com o estado do
## NetworkManager.

const MAIN_MENU := "res://core/telas/MainMenu.tscn"
const CARD := preload("res://core/telas/GameCard.gd")
const UI := preload("res://core/telas/HubUI.gd")
const PAGE := preload("res://core/telas/HubPage.gd")
const SHEET := preload("res://core/telas/HubSheet.gd")
const GAME_SHEET := preload("res://core/telas/GameSheet.gd")
const AVATAR := preload("res://core/telas/AvatarBadge.gd")
const FRIENDS := preload("res://core/telas/FriendsPanel.gd")
const Glyph := TableGlyph.Kind

## O jogo e o tamanho da mesa sobrevivem à ida e volta da partida.
static var _jogo_escolhido: String = ""
static var _lugares: int = 0

var _page: PAGE
var _procurar: VBoxContainer = null
var _sala: VBoxContainer = null
var _capa_jogo: TextureRect = null
var _nome_jogo: Label = null
var _fatos_jogo: Label = null
## Os jogos, para filtrar a lista ou para abrir uma partida.
var _escolha: SHEET = null
var _filtrando := false
var _todos: Button = null
## Tamanho da mesa e como abrir a partida do jogo escolhido.
var _novo: SHEET = null
var _abrir_internet: VBoxContainer = null
var _abrir_wifi: VBoxContainer = null
## Só mostra salas deste jogo; vazio mostra todas.
var _filtro := ""
var _btn_filtro: Button = null
var _grade: GridContainer = null
var _linha_lugares: VBoxContainer = null
var _botoes_lugares: HBoxContainer = null
var _dica_maquina: Label = null
var _status: Label = null
var _abas: HBoxContainer = null
var _porta: String = "internet"
var _internet: Control = null
var _wifi: Control = null
var _online_status: Label = null
var _lista_publica: GridContainer = null
var _lista_salas: GridContainer = null
var _endereco: LineEdit = null
var _codigo: LineEdit = null
var _chips: Dictionary = {}   # game_id -> Button
var _capa_sala: TextureRect = null
var _titulo_sala: Label = null
var _rotulo_codigo: Label = null
var _codigo_sala: Label = null
var _btn_copiar: Button = null
var _presentes: VBoxContainer = null
var _aviso_sala: Label = null
var _btn_comecar: Button = null
var _btn_convidar: Button = null
## Código que veio de um convite aceito.
var _entrar_em: String = ""
var _espera: float = -1.0


## Quem vem da página de um jogo vê as salas dele, com o filtro à mostra.
func on_scene_args(args: Dictionary) -> void:
	if GameCatalog.net_game(str(args.get("game_id", ""))) != null:
		_jogo_escolhido = str(args["game_id"])
		_filtro = _jogo_escolhido
		_lugares = 0
	_entrar_em = str(args.get("join", ""))


func _ready() -> void:
	if GameCatalog.net_game(_jogo_escolhido) == null:
		_jogo_escolhido = GameCatalog.game_id_of(GameCatalog.get_net_games()[0])
	_montar()
	NetworkManager.state_changed.connect(_on_state_changed)
	NetworkManager.rooms_changed.connect(_on_rooms_changed)
	NetworkManager.public_rooms_changed.connect(_on_public_rooms)
	NetworkManager.players_changed.connect(_refrescar)
	NetworkManager.failed.connect(_on_failed)
	_escolher(_jogo_escolhido, false)
	_filtrar(_filtro)
	NetworkManager.start_scan()
	_refrescar()
	if _entrar_em != "":
		NetworkManager.connect_online("", _entrar_em)


func _exit_tree() -> void:
	NetworkManager.stop_scan()


func _process(delta: float) -> void:
	if _espera <= 0.0 or not NetworkManager.in_lobby():
		return
	_espera = maxf(_espera - delta, 0.0)
	_aviso_sala.text = tr("NET_STARTS_SOON") % ceili(_espera)


# ------------------------------------------------------------------ montagem

func _montar() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_page = PAGE.new()
	_page.setup("online")
	add_child(_page)

	_status = UI.paragraph("", UIKit.FONTE_CORPO, TableStyle.RED)
	_status.name = "Status"
	_page.body.add_child(_status)
	_procurar = UIKit.vbox(24)
	_procurar.name = "Procurar"
	_page.body.add_child(_procurar)
	_sala = UIKit.vbox(24)
	_sala.name = "Sala"
	_page.body.add_child(_sala)

	_abas = UI.choices([["internet", tr("NET_ONLINE_TITLE")], ["wifi", tr("NET_LAN_TITLE")]],
		_porta, _abrir_porta, "Porta_")
	_procurar.add_child(UI.strip(_abas))
	var acoes := UIKit.hbox(12)
	acoes.add_child(_botao("BtnNovoJogo", "NET_NEW_GAME", _novo_jogo, UI.Look.PRIMARY))
	_btn_filtro = _botao("BtnFiltro", "NET_FILTER", _abrir_escolha.bind(true))
	_btn_filtro.clip_text = true
	_btn_filtro.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	acoes.add_child(_btn_filtro)
	for b: Button in acoes.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_procurar.add_child(acoes)
	_internet = _secao_online()
	_procurar.add_child(_internet)
	_wifi = _secao_lan()
	_procurar.add_child(_wifi)
	var sala := _secao_sala()
	var dispor := func() -> void:
		_dispor(_sala, sala[0], sala[1])
		for lista: GridContainer in [_lista_publica, _lista_salas]:
			lista.columns = 2 if _page.wide else 1
		if _grade != null:
			_grade.columns = _colunas_escolha()
	dispor.call()
	_page.layout_changed.connect(dispor)
	_montar_escolha()
	_montar_novo()
	_abrir_porta(_porta)


## Em tela larga o jogo fica à esquerda e o resto à direita. Os blocos são os
## mesmos: remontar perderia o código que a pessoa já digitou.
func _dispor(caixa: Control, jogo: Control, resto: Control) -> void:
	for bloco: Control in [jogo, resto]:
		if bloco.get_parent() != null:
			bloco.get_parent().remove_child(bloco)
	UI.clear(caixa)
	jogo.custom_minimum_size.x = minf(600.0, _page.content_width() * 0.4) if _page.wide else 0.0
	resto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _page.wide:
		var linha := UIKit.hbox(32)
		jogo.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		linha.add_child(jogo)
		linha.add_child(resto)
		caixa.add_child(linha)
	else:
		caixa.add_child(jogo)
		caixa.add_child(resto)


func _botao(nome: String, chave: String, acao: Callable, look := UI.Look.PLAIN) -> Button:
	var b := UI.button(tr(chave), acao, look)
	b.name = nome
	return b


func _campo(nome: String, dica: String, acao: Callable, botao: String) -> Array:
	var linha := UIKit.hbox(12)
	var campo := UI.field(nome, tr(dica), acao)
	linha.add_child(campo)
	var entrar := _botao(botao, "NET_JOIN", acao)
	entrar.custom_minimum_size.x = 150
	linha.add_child(entrar)
	return [linha, campo]


func _bloco(filhos: Array) -> PanelContainer:
	var painel := UI.surface(22)
	var coluna := UIKit.vbox(16)
	painel.add_child(coluna)
	for filho: Control in filhos:
		coluna.add_child(filho)
	return painel


## O jogo escolhido, o tamanho da mesa e os botões que abrem a partida.
func _montar_novo() -> void:
	_novo = SHEET.new()
	_novo.name = "NovoJogo"
	_novo.title = tr("NET_NEW_GAME")
	_novo.keep = true
	add_child(_novo)
	_capa_jogo = UI.cover(null, Vector4.ONE * UI.RADIUS_SMALL)
	_capa_jogo.custom_minimum_size.y = 250
	_nome_jogo = UI.trimmed("", UI.FONT_SECTION)
	_nome_jogo.accessibility_name = tr("NET_PICK_GAME")
	_fatos_jogo = UI.trimmed("", UIKit.FONTE_MIUDA, UI.MUTED)
	var textos := UIKit.vbox(0)
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textos.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	textos.add_child(_nome_jogo)
	textos.add_child(_fatos_jogo)
	var linha := UIKit.hbox(12)
	linha.add_child(textos)
	linha.add_child(_botao("BtnTrocar", "NET_CHANGE_GAME", func() -> void:
		_novo.close_sheet()
		_abrir_escolha(false)))

	_linha_lugares = UIKit.vbox(10)
	_linha_lugares.add_child(UI.label(tr("NET_SEATS"), UIKit.FONTE_MIUDA, UI.MUTED))
	_botoes_lugares = UIKit.hbox(8)
	_botoes_lugares.name = "Lugares"
	_linha_lugares.add_child(_botoes_lugares)
	_dica_maquina = UI.paragraph(tr("NET_FILL_BOTS"))

	_abrir_internet = UIKit.vbox(12)
	_abrir_internet.add_child(_botao("BtnQuick", "NET_QUICK_MATCH", _on_quick, UI.Look.PRIMARY))
	_abrir_internet.add_child(_botao("BtnPublicHost", "NET_PUBLIC_ROOM", _on_online_host.bind(true)))
	_abrir_internet.add_child(_botao("BtnOnlineHost", "NET_ONLINE_HOST", _on_online_host.bind(false)))
	_abrir_wifi = UIKit.vbox(12)
	_abrir_wifi.add_child(_botao("BtnHost", "NET_HOST", _on_host, UI.Look.PRIMARY))
	for bloco: Control in [_capa_jogo, linha, _linha_lugares, _dica_maquina, _abrir_internet, _abrir_wifi]:
		_novo.content.add_child(bloco)


## A escolha do jogo fica pronta e escondida: trocar não derruba a tela.
func _montar_escolha() -> void:
	_escolha = SHEET.new()
	_escolha.name = "EscolhaDeJogo"
	_escolha.title = tr("NET_PICK_GAME")
	_escolha.keep = true
	_escolha.span = 1080
	add_child(_escolha)
	_todos = _botao("BtnTodos", "NET_ALL_GAMES", _filtrar.bind(""))
	_escolha.content.add_child(_todos)
	_grade = UI.grid(_colunas_escolha())
	_escolha.content.add_child(_grade)
	for def in GameCatalog.get_net_games():
		var id := GameCatalog.game_id_of(def)
		var chip := CARD.build_for(def, _pessoas(def), _tocou_jogo.bind(id), 130)
		chip.name = "Jogo_" + id
		_grade.add_child(chip)
		_chips[id] = chip


func _colunas_escolha() -> int:
	return 4 if _page.wide else 2


func _pessoas(def: GameDefinition) -> String:
	return tr("HUB_SEAT_RANGE") % [def.net_min, def.net_max] if def.net_max > def.net_min \
		else tr("HUB_SEATS") % def.net_max


func _secao_online() -> Control:
	var coluna := UIKit.vbox(20)
	_online_status = UI.paragraph("", UIKit.FONTE_CORPO, TableStyle.RED)
	_online_status.name = "OnlineStatus"
	coluna.add_child(_online_status)

	var campo := _campo("Codigo", "NET_ONLINE_CODE_HINT", _on_online_join, "BtnOnlineJoin")
	_codigo = campo[1]
	_codigo.max_length = 5
	coluna.add_child(campo[0])

	var titulo := UIKit.hbox(12)
	titulo.add_child(UI.trimmed(tr("NET_PUBLIC_ROOMS"), UI.FONT_SECTION))
	var atualizar := UI.icon_button(Glyph.RESTART, tr("NET_REFRESH"), _buscar_publicas, UI.Look.QUIET)
	atualizar.name = "BtnAtualizar"
	titulo.add_child(atualizar)
	coluna.add_child(titulo)
	_lista_publica = UI.grid(1, 12)
	_lista_publica.name = "SalasPublicas"
	coluna.add_child(_lista_publica)
	return coluna


func _secao_lan() -> Control:
	var coluna := UIKit.vbox(20)
	coluna.add_child(UI.paragraph(tr("NET_LAN_HINT")))
	_lista_salas = UI.grid(1, 12)
	_lista_salas.name = "Salas"
	coluna.add_child(_lista_salas)
	var campo := _campo("Endereco", "NET_ADDRESS_HINT", _on_join, "BtnJoin")
	_endereco = campo[1]
	_endereco.placeholder_text = "%s (192.168.1.5)" % tr("NET_ADDRESS")
	_endereco.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	coluna.add_child(campo[0])
	return coluna


func _abrir_porta(id: String) -> void:
	_porta = id
	UI.select(_abas, id)
	_internet.visible = id == "internet"
	_wifi.visible = id == "wifi"
	_abrir_internet.visible = _internet.visible
	_abrir_wifi.visible = _wifi.visible


## O cartão com o jogo e o código, e a coluna com os lugares e as ações.
func _secao_sala() -> Array[Control]:
	_capa_sala = UI.cover(null, Vector4.ONE * UI.RADIUS_SMALL)
	_capa_sala.custom_minimum_size.y = 220
	_titulo_sala = UI.trimmed("", UI.FONT_PAGE)
	var topo := UIKit.vbox(16)
	topo.add_child(_capa_sala)
	topo.add_child(_titulo_sala)

	_rotulo_codigo = UI.label("", UIKit.FONTE_MIUDA, UI.MUTED)
	_codigo_sala = UI.trimmed("", 60, UI.ACCENT)
	_codigo_sala.name = "CodigoDaSala"
	_codigo_sala.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var linha := UIKit.hbox(12)
	linha.add_child(_codigo_sala)
	_btn_copiar = _botao("BtnCopiar", "NET_COPY_CODE", func() -> void:
		DisplayServer.clipboard_set(NetworkManager.room_code)
		_btn_copiar.text = tr("NET_COPIED"))
	linha.add_child(_btn_copiar)

	_presentes = UIKit.vbox(14)
	_presentes.name = "Presentes"
	_aviso_sala = UI.paragraph("", UIKit.FONTE_CORPO, UI.TEXT)
	_aviso_sala.name = "AvisoSala"
	_btn_comecar = _botao("BtnComecar", "NET_START_NOW", NetworkManager.start_match, UI.Look.PRIMARY)
	var coluna := UIKit.vbox(20)
	coluna.add_child(_bloco([_presentes, _aviso_sala]))
	coluna.add_child(_btn_comecar)
	_btn_convidar = _botao("BtnConvidar", "FRIENDS_INVITE", _convidar)
	coluna.add_child(_btn_convidar)
	coluna.add_child(_botao("BtnCancelar", "NET_LEAVE_ROOM", _on_cancelar))
	return [_bloco([topo, _rotulo_codigo, linha]), coluna]


# ------------------------------------------------------------------- estado

func _refrescar() -> void:
	var estado: int = NetworkManager.state
	var procurando := estado == NetworkManager.State.OFFLINE or estado == NetworkManager.State.ONLINE_UNAVAILABLE
	_procurar.visible = procurando
	_sala.visible = not procurando
	# Sair pela navegação deixaria a sala aberta sem ninguém olhando.
	_page.set_nav_visible(procurando)
	if not procurando:
		SHEET.dismiss(self)
	_online_status.text = tr("NET_ONLINE_UNAVAILABLE") if estado == NetworkManager.State.ONLINE_UNAVAILABLE else ""
	_online_status.visible = _online_status.text != ""
	_status.visible = _status.text != ""
	if procurando:
		_btn_copiar.text = tr("NET_COPY_CODE")
		_on_rooms_changed(NetworkManager.rooms())
	else:
		_refrescar_sala()


func _refrescar_sala() -> void:
	var def := GameCatalog.find_by_id(NetworkManager.game_id)
	_titulo_sala.text = def.display_name() if def != null else ""
	_titulo_sala.visible = def != null
	_capa_sala.visible = def != null
	if def != null:
		_capa_sala.texture = CARD.art_of(def)
	var internet: bool = NetworkManager.transport == NetworkManager.Transport.RELAY
	_rotulo_codigo.text = tr("NET_ROOM_CODE" if internet else "NET_ADDRESS")
	_codigo_sala.text = NetworkManager.room_code
	for no in [_rotulo_codigo, _codigo_sala.get_parent()]:
		no.visible = NetworkManager.room_code != ""

	UI.clear(_presentes)
	var gente: Array = NetworkManager.players
	for i in gente.size():
		var nota := ""
		if not bool(gente[i].get("on", true)):
			nota = tr("NET_AWAY")
		elif i + 1 == NetworkManager.host_seat:
			nota = tr("NET_SIDE_HOST")
		_presentes.add_child(_lugar(i + 1, NetworkManager.player_name_of(i + 1), nota))
	var cap := int(NetworkManager.room.get("cap", 0))
	for i in range(gente.size(), cap):
		_presentes.add_child(_lugar(i + 1, "", ""))
	var espera: Variant = NetworkManager.room.get("wait")
	_espera = float(espera) if espera != null else -1.0
	if not NetworkManager.in_lobby():
		_aviso_sala.text = tr("NET_CONNECTED") if NetworkManager.is_active() else tr("NET_CONNECTING") % _destino()
	elif _espera > 0.0:
		_aviso_sala.text = tr("NET_STARTS_SOON") % ceili(_espera)
	else:
		_aviso_sala.text = tr("NET_WAIT_PLAYERS") % [gente.size(), cap]
		if not NetworkManager.is_host():
			_aviso_sala.text += "\n" + tr("NET_WAIT_HOST")
	_btn_comecar.visible = NetworkManager.can_start()
	# O convite leva um código da internet; no Wi-Fi ele não serviria.
	_btn_convidar.visible = internet and NetworkManager.in_lobby() and NetworkManager.room_code != "" \
		and gente.size() < cap and FriendsService.enabled() and FriendsService.has_account()
	_btn_comecar.text = tr("NET_START_NOW") % gente.size()


func _convidar() -> void:
	FriendsService.beat()
	var folha := SHEET.new()
	folha.name = "ConvidarAmigos"
	folha.title = tr("FRIENDS_INVITE")
	var lista := UIKit.vbox(14)
	folha.content.add_child(lista)
	var chamados := {}
	var desenhar := func() -> void:
		UI.clear(lista)
		var perto := FriendsService.friends.filter(func(p: Dictionary) -> bool: return FriendsService.is_online(p["id"]))
		if perto.is_empty():
			lista.add_child(UI.paragraph(tr("FRIENDS_NONE_ONLINE"), UIKit.FONTE_CORPO))
		for pessoa: Dictionary in perto:
			var linha := UIKit.hbox(14)
			linha.add_child(FRIENDS.face(pessoa["avatar"], 72, true))
			var nome := UI.trimmed(pessoa["handle"])
			nome.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			linha.add_child(nome)
			var id: String = pessoa["id"]
			var b := UI.button(tr(chamados.get(id, "FRIENDS_INVITE_ONE")), Callable())
			b.name = "Convidar_" + id
			b.disabled = chamados.has(id)
			UI.connect_action(b, func() -> void:
				b.disabled = true
				var foi: bool = await FriendsService.invite(id, NetworkManager.room_code, NetworkManager.game_id)
				chamados[id] = "FRIENDS_INVITED" if foi else "FRIENDS_NOT_ONLINE"
				if is_instance_valid(b):
					b.text = tr(chamados[id]))
			linha.add_child(b)
			lista.add_child(linha)
	desenhar.call()
	FriendsService.changed.connect(desenhar)
	folha.closed.connect(func() -> void: FriendsService.changed.disconnect(desenhar))
	folha.tree_exiting.connect(func() -> void:
		if FriendsService.changed.is_connected(desenhar):
			FriendsService.changed.disconnect(desenhar))
	folha.open(self)


## Um lugar da mesa: quem sentou nele, ou livre.
func _lugar(numero: int, nome: String, nota: String) -> Control:
	var livre := nome == ""
	var eu := numero == NetworkManager.local_seat
	var linha := UIKit.hbox(16)
	if eu:
		linha.add_child(AVATAR.of_player(64))
	else:
		var marca := Panel.new()
		marca.custom_minimum_size = Vector2(64, 64)
		marca.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marca.add_theme_stylebox_override("panel", UI.box(UI.BACK if livre else UI.RAISED, 32))
		marca.draw.connect(func() -> void:
			TableGlyph.draw(marca, Glyph.PERSON, Rect2(16, 16, 32, 32), UI.LINE if livre else UI.TEXT))
		linha.add_child(marca)
	var texto := UI.trimmed(tr("HUB_SEAT_FREE") if livre else nome + (" (%s)" % tr("NET_YOU") if eu else ""),
		UIKit.FONTE_CORPO, UI.MUTED if livre else UI.TEXT)
	texto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(texto)
	if nota != "":
		linha.add_child(UI.label(nota, UIKit.FONTE_MIUDA, UI.MUTED))
	return linha


func _destino() -> String:
	if NetworkManager.transport == NetworkManager.Transport.RELAY or NetworkManager.room_code == "":
		return tr("NET_ONLINE_TITLE") if NetworkManager.transport == NetworkManager.Transport.RELAY else tr("NET_LAN_TITLE")
	return NetworkManager.room_code


func _no_filtro(salas: Array) -> Array:
	return salas.filter(func(s: Dictionary) -> bool: return _filtro == "" or str(s["game_id"]) == _filtro)


func _on_rooms_changed(todas: Array) -> void:
	var salas := _no_filtro(todas)
	UI.clear(_lista_salas)
	# A aba conta as salas do Wi-Fi: quem está na outra porta fica sabendo.
	(_abas.get_node("Porta_wifi") as Button).text = tr("NET_LAN_TITLE") \
		+ ("" if salas.is_empty() else " · %d" % salas.size())
	if salas.is_empty():
		_lista_salas.add_child(UI.paragraph(tr("NET_SCAN_HINT")))
	for info in salas:
		_lista_salas.add_child(_linha_sala(info, NetworkManager.join.bind(str(info["ip"]))))


func _on_public_rooms(todas: Array) -> void:
	var salas := _no_filtro(todas)
	UI.clear(_lista_publica)
	if salas.is_empty():
		_lista_publica.add_child(UI.paragraph(tr("NET_NO_ROOMS" if _filtro == "" else "NET_NO_PUBLIC_ROOMS")))
	for info in salas:
		_lista_publica.add_child(_linha_sala(info, NetworkManager.connect_online.bind("", str(info["code"]))))


func _linha_sala(info: Dictionary, entrar: Callable) -> Button:
	var def := GameCatalog.find_by_id(str(info["game_id"]))
	var host := UI.pressable(func() -> void:
		_status.text = ""
		entrar.call(), 14)
	var linha := UIKit.hbox(16)
	linha.add_child(UI.thumb(CARD.art_of(def), Vector2(128, 72)))
	var textos := UIKit.vbox(0)
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textos.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	textos.add_child(UI.trimmed(def.display_name()))
	textos.add_child(UI.trimmed(str(info["name"]), UIKit.FONTE_MIUDA, UI.MUTED))
	linha.add_child(textos)
	linha.add_child(UI.label("%d / %d" % [info["players"], info["cap"]], UIKit.FONTE_CORPO, UI.TEXT))
	linha.add_child(UI.icon(Glyph.NEXT, 28))
	UI.fill(host, linha, tr("NET_ROOM_COUNT") % [
		tr("NET_ROOM_ROW") % [str(info["name"]), def.display_name()], info["players"], info["cap"]])
	return host


func _on_state_changed(estado: int) -> void:
	# Tentar a internet parou a procura no Wi-Fi, que é o que sobra sem servidor.
	if estado == NetworkManager.State.ONLINE_UNAVAILABLE:
		NetworkManager.start_scan()
	_refrescar()


func _on_failed(reason_key: String) -> void:
	_status.text = tr(reason_key)
	NetworkManager.start_scan()
	_refrescar()
	_buscar_publicas()


# -------------------------------------------------------------------- ações

## Com um jogo no filtro, o novo jogo já é ele.
func _novo_jogo() -> void:
	if _filtro == "":
		_abrir_escolha(false)
	else:
		_escolher(_filtro, true)
		_novo.open(self)


func _abrir_escolha(filtrar: bool) -> void:
	_filtrando = filtrar
	_todos.visible = filtrar
	_escolha.title = tr("NET_FILTER" if filtrar else "NET_PICK_GAME")
	_escolha.open(self)


func _tocou_jogo(id: String) -> void:
	if _filtrando:
		_filtrar(id)
		return
	_escolher(id, true)
	_escolha.close_sheet()
	_novo.open(self)


func _filtrar(id: String) -> void:
	_filtro = id
	_escolha.close_sheet()
	_btn_filtro.text = tr("NET_FILTER") if id == "" else GameCatalog.net_game(id).display_name()
	_btn_filtro.accessibility_name = tr("NET_FILTER") + ("" if id == "" else ": " + _btn_filtro.text)
	_on_rooms_changed(NetworkManager.rooms())
	_buscar_publicas()


func _escolher(id: String, tocou: bool) -> void:
	var def := GameCatalog.net_game(id)
	if tocou or _lugares < def.net_min or _lugares > def.net_max:
		_lugares = def.net_max
	_jogo_escolhido = id
	_nome_jogo.text = def.display_name()
	_fatos_jogo.text = _pessoas(def)
	_capa_jogo.texture = CARD.art_of(def)
	_linha_lugares.visible = def.net_max > def.net_min
	_dica_maquina.visible = def.net_bots
	UI.clear(_botoes_lugares)
	var opcoes := []
	for n in range(def.net_min, def.net_max + 1):
		opcoes.append([n, str(n)])
	var linha := UI.choices(opcoes, _lugares, _on_lugares, "Lugares")
	for b in linha.get_children():
		linha.remove_child(b)
		(b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = UI.RAISED
		_botoes_lugares.add_child(b)
	linha.free()


func _on_lugares(n: int) -> void:
	_lugares = n
	UI.select(_botoes_lugares, n)


func _buscar_publicas() -> void:
	UI.clear(_lista_publica)
	_lista_publica.add_child(UI.paragraph(tr("HUB_LOOKING")))
	NetworkManager.fetch_public_rooms(_filtro)


func _on_quick() -> void:
	_status.text = ""
	_novo.close_sheet()
	NetworkManager.quick_match(_jogo_escolhido, _lugares)


## A pública aparece em "Salas abertas" para qualquer pessoa; a privada só abre
## com o código.
func _on_online_host(publica: bool) -> void:
	_status.text = ""
	_novo.close_sheet()
	NetworkManager.connect_online(_jogo_escolhido, "", _lugares, publica)


func _on_online_join() -> void:
	_status.text = ""
	if _codigo.text.strip_edges() != "":
		NetworkManager.connect_online("", _codigo.text)


func _on_host() -> void:
	_status.text = ""
	_novo.close_sheet()
	NetworkManager.host(_jogo_escolhido, _lugares)


func _on_join() -> void:
	_status.text = ""
	if _endereco.text.strip_edges() != "":
		NetworkManager.join(_endereco.text)


func _on_cancelar() -> void:
	NetworkManager.leave()
	NetworkManager.start_scan()
	_refrescar()
	_buscar_publicas()


func _on_voltar() -> void:
	if not NetworkManager.is_active():
		NetworkManager.leave()
	SceneManager.goto_scene(MAIN_MENU)


## O Voltar do aparelho fecha a folha aberta; dentro de uma sala sai dela; fora,
## sobe para o início.
func voltar_do_aparelho() -> bool:
	if SHEET.dismiss(self):
		return true
	if _sala.visible:
		_on_cancelar()
	else:
		_on_voltar()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		voltar_do_aparelho()
