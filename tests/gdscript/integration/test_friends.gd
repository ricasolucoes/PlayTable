extends GutTest

## Amigos: o serviço e as telas, com um servidor de mentira.

const PROFILE := "res://core/telas/PerfilScreen.tscn"
const HOME := "res://core/telas/MainMenu.tscn"
const LOBBY := "res://core/telas/LobbyScreen.tscn"
const ANA := "01jfqk7z3v0000000000000001"
const BIA := "01jfqk7z3v0000000000000002"

var _calls: Array = []
var _reply: Dictionary
var _presence: Dictionary
var _status := 200
var _destinations: Array[String]
var _locale: String


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("pt_BR")
	OS.set_environment("PLAYTABLE_FRIENDS", "1")
	_calls = []
	_status = 200
	_destinations = []
	_presence = {"online": [], "invites": [], "sent": false}
	_reply = {"me": {"id": ANA, "handle": "Torre 1234", "avatar": "dado", "friend_code": "ABCDEFGH"},
		"friends": [], "received": [], "sent": [], "blocked": [], "ticket": "x.y", "ticket_seconds": 900}
	FriendsService.transport = _answer
	SceneManager.scene_changing.connect(_note)
	SceneManager.scene_swapper = func(scene: Node) -> void: scene.free()


func after_each() -> void:
	FriendsService.transport = func(_m: int, _u: String, _h: PackedStringArray, _b: String) -> Array: return [0, ""]
	FriendsService._forget()
	await wait_process_frames(2)
	FriendsService.transport = Callable()
	OS.set_environment("PLAYTABLE_FRIENDS", "")
	SceneManager.scene_changing.disconnect(_note)
	SceneManager.scene_swapper = Callable()
	NetworkManager.leave()
	TranslationServer.set_locale(_locale)


func _note(path: String) -> void:
	_destinations.append(path)


func _answer(method: int, url: String, headers: PackedStringArray, body: String) -> Array:
	_calls.append({"method": method, "url": url, "headers": headers, "body": body})
	if url.ends_with("/api/v2/friends"):
		return [200, JSON.stringify(_presence)]
	if _status != 200:
		return [_status, JSON.stringify({"erro": {"codigo": "codigo_nao_encontrado"}})]
	var data := _reply.duplicate(true)
	if url.ends_with("/players"):
		data["token"] = "t".repeat(64)
	return [200, JSON.stringify({"status": "success", "data": data})]


func _bia() -> Dictionary:
	return {"id": BIA, "handle": "Tigre 5678", "avatar": "tigre"}


func _mount(path: String, extent := Vector2i(720, 1280)) -> Control:
	var view := SubViewport.new()
	view.size = extent
	add_child_autofree(view)
	var screen: Control = (load(path) as PackedScene).instantiate()
	view.add_child(screen)
	await wait_process_frames(4)
	return screen


func _press(host: Node, id: String) -> void:
	var button := host.find_child(id, true, false) as Button
	assert_not_null(button, id)
	if button != null:
		button.pressed.emit()
	await wait_process_frames(4)


func test_desligado_nao_aparece_nem_chama_o_servidor() -> void:
	OS.set_environment("PLAYTABLE_FRIENDS", "")
	assert_false(FriendsService.enabled(), "a flag nasce desligada")
	var screen := await _mount(PROFILE)
	assert_null(screen.find_child("Aba_friends", true, false))
	await FriendsService.beat()
	assert_eq(_calls, [])


func test_a_conta_so_nasce_quando_a_pessoa_ativa() -> void:
	PlayerProfile.set_nickname("Segredo")
	var screen := await _mount(PROFILE)
	screen._trocar_aba("friends")
	await wait_process_frames(3)
	assert_eq(_calls, [], "abrir a aba não cria conta")
	await _press(screen, "BtnAtivarAmigos")
	assert_true(FriendsService.has_account())
	assert_eq((screen.find_child("MeuCodigo", true, false) as Label).text, "ABCD-EFGH")
	for sent: Dictionary in _calls:
		assert_false(str(sent["body"]).contains("Segredo"), "o apelido não sai do aparelho")
	assert_false(JSON.stringify(PlayerProfile.stats).contains("t".repeat(64)), "o segredo não vai para a nuvem")
	PlayerProfile.stats.erase("nickname")


func test_pedido_recebido_aceito_e_opcoes() -> void:
	_reply["received"] = [_bia()]
	await FriendsService.activate()
	var screen := await _mount(PROFILE)
	screen._trocar_aba("friends")
	await wait_process_frames(3)
	_reply["received"] = []
	_reply["friends"] = [_bia()]
	await _press(screen, "Aceitar_" + BIA)
	assert_true(_calls.any(func(c: Dictionary) -> bool: return c["url"].ends_with("/friends/%s/accept" % BIA)))
	await _press(screen, "Opcoes_" + BIA)
	_reply["friends"] = []
	_reply["blocked"] = [_bia()]
	await _press(screen, "BtnBloquear")
	assert_not_null(screen.find_child("Desbloquear_" + BIA, true, false))


func test_erro_aparece_e_guarda_o_que_foi_digitado() -> void:
	await FriendsService.activate()
	var screen := await _mount(PROFILE)
	screen._trocar_aba("friends")
	await wait_process_frames(3)
	var field := screen.find_child("CodigoDoAmigo", true, false) as LineEdit
	field.text = "ZZZZ-ZZZZ"
	_status = 404
	await _press(screen, "BtnAdicionarAmigo")
	assert_eq(field.text, "ZZZZ-ZZZZ")
	assert_eq((screen.find_child("AvisoAmigos", true, false) as Label).text, tr("FRIENDS_ERR_CODE"))


func test_falha_ao_apagar_mantem_a_conta() -> void:
	await FriendsService.activate()
	_status = 500
	assert_false(await FriendsService.delete_account())
	assert_true(FriendsService.has_account(), "senão ninguém mais apagaria a conta do servidor")
	assert_true(FriendsService.unreachable)
	_status = 200
	assert_true(await FriendsService.delete_account())
	assert_false(FriendsService.has_account())


func test_conta_apagada_no_servidor_e_esquecida_aqui() -> void:
	await FriendsService.activate()
	_status = 401
	await FriendsService.refresh()
	assert_false(FriendsService.has_account())


func test_presenca_ignora_quem_nao_e_amigo() -> void:
	_reply["friends"] = [_bia()]
	await FriendsService.activate()
	_presence["online"] = [{"id": BIA, "game": "ludo"}, {"id": ANA, "game": ""}]
	_presence["invites"] = [{"from": ANA, "handle": "X", "code": "AAAAA", "game": "ludo"},
		{"from": BIA, "handle": "Y", "code": "BBBBB", "game": "../nada"}]
	await wait_process_frames(2)
	await FriendsService.beat()
	assert_eq(FriendsService.online, {BIA: "ludo"})
	assert_eq(FriendsService.invites, [])


func test_convite_aparece_uma_vez_e_leva_para_a_sala() -> void:
	_reply["friends"] = [_bia()]
	_presence["invites"] = [{"from": BIA, "handle": "Tigre 5678", "code": "K7PQM", "game": "ludo"}]
	await FriendsService.activate()
	await wait_process_frames(3)
	var screen := await _mount(HOME)
	assert_true(screen.find_child("Convite", true, false).visible)
	await _press(screen, "BtnAceitarConvite")
	await wait_until(func() -> bool: return not SceneManager.is_navigating(), 3.0)
	assert_eq(_destinations, [LOBBY] as Array[String])
	await FriendsService.beat()
	assert_eq(FriendsService.invites, [], "o servidor repete, a tela não")
	var lobby: Control = (load(LOBBY) as PackedScene).instantiate()
	lobby.on_scene_args({"join": "K7PQM"})
	assert_eq(lobby._entrar_em, "K7PQM")
	lobby.free()


func test_convida_da_sala_da_internet_e_nao_do_wifi() -> void:
	_reply["friends"] = [_bia()]
	_presence = {"online": [{"id": BIA, "game": ""}], "invites": [], "sent": true}
	await FriendsService.activate()
	await wait_process_frames(3)
	var lobby := await _mount(LOBBY)
	var net := NetworkManager
	net.game_id = "ludo"
	net.room_code = "K7PQM"
	net.players = [{"name": "A", "on": true}]
	net.room = {"cap": 4}
	net.state = net.State.HOSTING
	net.transport = net.Transport.LAN
	lobby._refrescar()
	assert_false(lobby._btn_convidar.visible)
	net.transport = net.Transport.RELAY
	lobby._refrescar()
	assert_true(lobby._btn_convidar.visible)
	await _press(lobby, "BtnConvidar")
	await _press(lobby, "Convidar_" + BIA)
	var body: Dictionary = JSON.parse_string(_calls.back()["body"])
	assert_eq(body["invite"], {"to": BIA, "code": "K7PQM", "game": "ludo"})
	assert_eq((lobby.find_child("Convidar_" + BIA, true, false) as Button).text, tr("FRIENDS_INVITED"))


func test_a_aba_cabe_nos_tres_idiomas() -> void:
	_reply["friends"] = [_bia()]
	_reply["received"] = [{"id": ANA, "handle": "Coruja 9999", "avatar": "dama"}]
	_reply["blocked"] = [{"id": "01jfqk7z3v0000000000000009", "handle": "Falcão 1111", "avatar": "torre"}]
	await FriendsService.activate()
	for locale in ["pt_BR", "en", "es"]:
		TranslationServer.set_locale(locale)
		assert_ne(tr("FRIENDS_TAB"), "FRIENDS_TAB", locale)
		for extent: Vector2i in [Vector2i(720, 1280), Vector2i(1280, 720), Vector2i(2276, 1280)]:
			var screen := await _mount(PROFILE, extent)
			screen._trocar_aba("friends")
			await wait_process_frames(4)
			for node: Control in screen._conteudo.find_children("*", "Control", true, false):
				if node.is_visible_in_tree() and (node is Button or node is Label or node is LineEdit):
					var area := node.get_global_rect()
					assert_true(area.position.x >= -1 and area.end.x <= extent.x + 1, "%s %s %s" % [locale, extent, node.name])
					if node is Button:
						assert_gte(minf(area.size.x, area.size.y), UIKit.TOQUE_MIN - 0.5, str(node.name))
