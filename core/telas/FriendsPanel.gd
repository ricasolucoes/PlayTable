extends VBoxContainer

## A aba Amigos do perfil. Só mostra o que o `FriendsService` recebeu.

const UI := preload("res://core/telas/HubUI.gd")
const SHEET := preload("res://core/telas/HubSheet.gd")
const AVATAR := preload("res://core/telas/AvatarBadge.gd")
const Glyph := TableGlyph.Kind

## A tela que hospeda as folhas.
var host: Control
var _code: LineEdit
var _note: Label
var _note_text := ""
var _list := UIKit.vbox(28)


func _init(screen: Control = null) -> void:
	host = screen
	add_theme_constant_override("separation", 28)
	mouse_filter = MOUSE_FILTER_PASS
	size_flags_horizontal = SIZE_EXPAND_FILL


func _ready() -> void:
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	FriendsService.changed.connect(_draw_list)
	FriendsService.failed.connect(_say)
	_build()
	if FriendsService.has_account():
		FriendsService.refresh()


func _build() -> void:
	UI.clear(self)
	_code = null
	if not FriendsService.has_account():
		_list = UIKit.vbox(28)
		add_child(_welcome())
		return
	add_child(_add_box())
	_list = UIKit.vbox(28)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(_list)
	_draw_list()


func _welcome() -> Control:
	var panel := UI.surface(24)
	var column := UIKit.vbox(18)
	panel.add_child(column)
	column.add_child(UI.paragraph(tr("FRIENDS_WELCOME"), UIKit.FONTE_CORPO, UI.TEXT))
	column.add_child(UI.paragraph(tr("FRIENDS_WELCOME_DATA")))
	var go := UI.button(tr("FRIENDS_ACTIVATE"), FriendsService.activate, UI.Look.PRIMARY)
	go.name = "BtnAtivarAmigos"
	column.add_child(go)
	_note = _message()
	column.add_child(_note)
	return panel


func _message() -> Label:
	var out := UI.paragraph(_note_text, UIKit.FONTE_CORPO, TableStyle.RED)
	out.name = "AvisoAmigos"
	out.visible = _note_text != ""
	return out


## O código do jogador e o campo para digitar o do amigo. Fica fora da lista
## que se refaz, para não apagar o que está sendo digitado.
func _add_box() -> Control:
	var panel := UI.surface(22)
	var column := UIKit.vbox(16)
	panel.add_child(column)
	var row := UIKit.hbox(12)
	var texts := UIKit.vbox(0)
	texts.size_flags_horizontal = SIZE_EXPAND_FILL
	texts.add_child(UI.label(tr("FRIENDS_MY_CODE"), UIKit.FONTE_MIUDA, UI.MUTED))
	var mine := UI.trimmed(pretty(str(FriendsService.me.get("friend_code", ""))), UI.FONT_PAGE, UI.ACCENT)
	mine.name = "MeuCodigo"
	texts.add_child(mine)
	row.add_child(texts)
	var copy := UI.button(tr("NET_COPY_CODE"), Callable())
	copy.name = "BtnCopiarCodigo"
	UI.connect_action(copy, func() -> void:
		DisplayServer.clipboard_set(mine.text)
		copy.text = tr("NET_COPIED"))
	row.add_child(copy)
	column.add_child(row)
	var entry := UIKit.hbox(12)
	_code = UI.field("CodigoDoAmigo", tr("FRIENDS_CODE_HINT"), _add)
	_code.max_length = 9
	entry.add_child(_code)
	var add := UI.button(tr("FRIENDS_ADD"), _add, UI.Look.PRIMARY)
	add.name = "BtnAdicionarAmigo"
	entry.add_child(add)
	column.add_child(entry)
	_note = _message()
	column.add_child(_note)
	return panel


static func pretty(code: String) -> String:
	return code.left(4) + "-" + code.substr(4) if code.length() == 8 else code


func _add() -> void:
	if _code.text.strip_edges() == "" or FriendsService.busy:
		return
	_say("")
	if await FriendsService.add(_code.text) and is_instance_valid(_code):
		_code.text = ""


func _say(key: String) -> void:
	_note_text = tr(key) if key != "" else ""
	if is_instance_valid(_note):
		_note.text = _note_text
		_note.visible = _note_text != ""


# ------------------------------------------------------------------- a lista

func _draw_list() -> void:
	# Ativar ou apagar a conta troca a aba inteira.
	if FriendsService.has_account() != (_code != null):
		_build()
		return
	if _code == null:
		return
	var mine := find_child("MeuCodigo", true, false) as Label
	mine.text = pretty(str(FriendsService.me.get("friend_code", "")))
	UI.clear(_list)
	if FriendsService.me.is_empty():
		_list.add_child(UI.empty(tr("FRIENDS_ERR_SERVER" if FriendsService.unreachable else "FRIENDS_LOADING")))
		return
	_group("FRIENDS_RECEIVED", FriendsService.received, func(person: Dictionary, row: HBoxContainer) -> void:
		_action(row, "Aceitar", Glyph.CHECK, "FRIENDS_ACCEPT", person, FriendsService.accept, UI.Look.PRIMARY)
		_action(row, "Recusar", Glyph.CLOSE, "FRIENDS_DECLINE", person, FriendsService.remove))
	var around := FriendsService.friends.filter(func(p: Dictionary) -> bool: return FriendsService.is_online(p["id"]))
	var away := FriendsService.friends.filter(func(p: Dictionary) -> bool: return not FriendsService.is_online(p["id"]))
	_group("FRIENDS_ONLINE", around, _more)
	_group("FRIENDS_OFFLINE", away, _more)
	if FriendsService.friends.is_empty():
		_list.add_child(UI.empty(tr("FRIENDS_EMPTY")))
	_group("FRIENDS_SENT", FriendsService.sent, func(person: Dictionary, row: HBoxContainer) -> void:
		_action(row, "Cancelar", Glyph.CLOSE, "FRIENDS_CANCEL", person, FriendsService.remove))
	_group("FRIENDS_BLOCKED", FriendsService.blocked, func(person: Dictionary, row: HBoxContainer) -> void:
		var free := UI.button(tr("FRIENDS_UNBLOCK"), FriendsService.unblock.bind(person["id"]))
		free.name = "Desbloquear_" + person["id"]
		row.add_child(free))
	_list.add_child(_account())


func _group(title: String, people: Array, actions: Callable) -> void:
	if people.is_empty():
		return
	var block := UIKit.vbox(16)
	block.add_child(UI.section(tr(title), str(people.size())))
	var panel := UI.surface(16)
	var list := UIKit.vbox(14)
	panel.add_child(list)
	for person: Dictionary in people:
		var row := UIKit.hbox(14)
		row.name = "Pessoa_" + person["id"]
		row.add_child(face(person["avatar"], 72, FriendsService.is_online(person["id"])))
		var texts := UIKit.vbox(0)
		texts.size_flags_horizontal = SIZE_EXPAND_FILL
		texts.size_flags_vertical = SIZE_SHRINK_CENTER
		texts.add_child(UI.trimmed(person["handle"]))
		if FriendsService.is_online(person["id"]):
			var game := GameCatalog.find_by_id(str(FriendsService.online[person["id"]]))
			texts.add_child(UI.trimmed(tr("FRIENDS_PLAYING") % game.display_name() if game != null
				else tr("FRIENDS_IN_MENUS"), UIKit.FONTE_MIUDA, UI.MUTED))
		row.add_child(texts)
		actions.call(person, row)
		list.add_child(row)
	block.add_child(panel)
	_list.add_child(block)


static func face(id: String, side: float, on := false) -> Control:
	var out := AVATAR.new(side)
	out.avatar = id
	if on:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", UI.ring(UI.box(TableStyle.GREEN, 12), UI.SURFACE, 4))
		dot.position = Vector2.ONE * (side - 24)
		dot.size = Vector2(24, 24)
		dot.mouse_filter = MOUSE_FILTER_IGNORE
		out.add_child(dot)
	return out


func _action(row: HBoxContainer, id: String, glyph: TableGlyph.Kind, key: String, person: Dictionary,
		action: Callable, look := UI.Look.PLAIN) -> void:
	var out := UI.icon_button(glyph, "%s: %s" % [tr(key), person["handle"]], func() -> void:
		_say("")
		action.call(person["id"]), look)
	out.name = "%s_%s" % [id, person["id"]]
	row.add_child(out)


func _more(person: Dictionary, row: HBoxContainer) -> void:
	var out := UI.icon_button(Glyph.NEXT, "%s: %s" % [tr("FRIENDS_OPTIONS"), person["handle"]], _options.bind(person), UI.Look.QUIET)
	out.name = "Opcoes_" + person["id"]
	row.add_child(out)


func _options(person: Dictionary) -> void:
	var sheet := SHEET.new()
	sheet.name = "OpcoesDoAmigo"
	sheet.title = person["handle"]
	for entry: Array in [["BtnRemoverAmigo", "FRIENDS_REMOVE", FriendsService.remove],
			["BtnBloquear", "FRIENDS_BLOCK", FriendsService.block]]:
		var b := UI.button(tr(entry[1]), func() -> void:
			sheet.close_sheet()
			entry[2].call(person["id"]))
		b.name = entry[0]
		sheet.content.add_child(b)
	sheet.content.add_child(UI.paragraph(tr("FRIENDS_BLOCK_HINT")))
	sheet.open(host)


# -------------------------------------------------------------------- a conta

func _account() -> Control:
	var block := UIKit.vbox(16)
	block.add_child(UI.section(tr("FRIENDS_ACCOUNT")))
	var panel := UI.surface(20)
	var column := UIKit.vbox(14)
	panel.add_child(column)
	column.add_child(UI.paragraph(tr("FRIENDS_HANDLE") % str(FriendsService.me.get("handle", "")), UIKit.FONTE_CORPO, UI.TEXT))
	var fresh := UI.button(tr("FRIENDS_NEW_HANDLE"), FriendsService.new_handle)
	fresh.name = "BtnOutroNome"
	column.add_child(fresh)
	var drop := UI.button(tr("FRIENDS_DELETE"), _confirm_delete, UI.Look.QUIET)
	drop.name = "BtnApagarConta"
	drop.add_theme_color_override("font_color", TableStyle.RED)
	column.add_child(drop)
	block.add_child(panel)
	return block


func _confirm_delete() -> void:
	var sheet := SHEET.new()
	sheet.name = "ApagarConta"
	sheet.title = tr("FRIENDS_DELETE")
	sheet.content.add_child(UI.paragraph(tr("FRIENDS_DELETE_TEXT"), UIKit.FONTE_CORPO, UI.TEXT))
	var stay := UI.button(tr("BTN_CANCEL"), sheet.close_sheet)
	stay.size_flags_horizontal = SIZE_EXPAND_FILL
	sheet.footer.add_child(stay)
	var go := UI.button(tr("FRIENDS_DELETE"), func() -> void:
		sheet.close_sheet()
		FriendsService.delete_account(), UI.Look.PRIMARY)
	go.name = "BtnConfirmarApagar"
	go.size_flags_horizontal = SIZE_EXPAND_FILL
	sheet.footer.add_child(go)
	sheet.open(host)
