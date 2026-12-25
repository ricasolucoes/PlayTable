extends CanvasLayer

## O aviso de conexão, por cima de qualquer partida em rede: "Reconectando..."
## quando a queda é deste aparelho, o nome de quem caiu e, por alguns segundos,
## o de quem saiu de vez. Mora no `NetworkManager` para nenhum jogo precisar
## cuidar disso.

## Oscilação curta não merece aviso.
const PATIENCE := 1.2
const BELOW_BAR := 104.0
const NEWS_TIME := 4.0
## Tempo na própria vez sem tocar na tela. Pensar no xadrez cabe nele, e
## qualquer toque recomeça a conta.
const IDLE_LIMIT := 180.0
const IDLE_WARNING := 30.0

var _label: Label = null
var _box: PanelContainer = null
var _self_down := false
var _shown_after := 0.0
var _news := ""
var _news_for := 0.0
var _idle := 0.0


func _ready() -> void:
	layer = 60
	_box = UIKit.cartao()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = UIKit.rotulo("", UIKit.FONTE_CORPO)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_label)
	add_child(_box)
	_box.visible = false
	NetworkManager.link_changed.connect(func(online: bool) -> void: _self_down = not online)
	NetworkManager.player_left.connect(func(seat: int) -> void:
		_news = tr("NET_AI_TOOK_OVER") % NetworkManager.player_name_of(seat)
		_news_for = NEWS_TIME)


func _input(event: InputEvent) -> void:
	if event.is_pressed() or event is InputEventScreenDrag or event is InputEventMouseMotion:
		_idle = 0.0


func _process(delta: float) -> void:
	_idle = _idle + delta if NetworkManager.table_waits_for_me() else 0.0
	if _idle >= IDLE_LIMIT:
		_idle = 0.0
		NetworkManager.leave_idle()
	_news_for = maxf(0.0, _news_for - delta)
	var text := _text()
	if text == "":
		_shown_after = 0.0
		_box.visible = false
		return
	_shown_after += delta
	if _shown_after < PATIENCE:
		return
	_label.text = text
	_box.reset_size()
	var view := get_viewport().get_visible_rect().size
	_box.position = Vector2((view.x - _box.size.x) / 2.0, JogosSafeArea.top(get_viewport()) + BELOW_BAR)
	_box.visible = true


func _text() -> String:
	if NetworkManager.state == NetworkManager.State.OFFLINE:
		_self_down = false
		_news_for = 0.0
		return ""
	if _self_down:
		return tr("NET_RECONNECTING")
	if _idle > IDLE_LIMIT - IDLE_WARNING:
		return tr("NET_IDLE_WARNING") % ceili(IDLE_LIMIT - _idle)
	if NetworkManager.is_active():
		if _news_for > 0.0:
			return _news
		for seat in range(1, NetworkManager.players.size() + 1):
			if NetworkManager.has_human(seat) and not NetworkManager.is_online(seat) \
					and seat != NetworkManager.local_seat:
				return tr("NET_PLAYER_AWAY") % NetworkManager.player_name_of(seat)
	return ""
