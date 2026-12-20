class_name RewardToast
extends CanvasLayer

## RewardToast: o aviso que mostra a gamificacao acontecendo.
##
## O PlayTable ja tinha o motor inteiro -- GamificationManager, XP, nivel,
## streak diaria, AchievementEngine -- ligado no GameEventBus. So que nada
## disso aparecia em lugar nenhum: o jogador ganhava a partida, o XP era
## creditado no perfil, e a tela nao dizia nada. Era gamificacao invisivel.
##
## Este no escuta o barramento e mostra o que aconteceu. BaseGame o pendura
## sozinho em toda partida, entao nenhum dos 19 jogos precisa saber que ele
## existe.

const HOLD := 1.7
const SLIDE := 0.28
const WIDTH := 624.0

## Teto da fila. Uma vitoria boa dispara XP, nivel, missao, maestria, liga e
## tres conquistas -- oito cartoes de 2 s cada sao 16 s de aviso sobre um
## tabuleiro que o jogador quer ver. Passando disto, os ultimos viram um so.
const FILA_MAX := 4

var _queue: Array[Dictionary] = []
var _showing := false
var _animation: Tween
var _card: PanelContainer
var _icon: Label
var _title: Label
var _detail: Label


func _init() -> void:
	# Toast é uma camada transitória intencionalmente acima da HUD; o audit de
	# layout não deve tratá-lo como colisão de controles de jogo.
	set_meta("allow_overlay", true)


func _ready() -> void:
	layer = 100
	_build()
	WalletService.coins_earned.connect(_on_coins_earned)
	if GameEventBus:
		GameEventBus.xp_gained.connect(_on_xp_gained)
		GameEventBus.player_leveled_up.connect(_on_level_up)
		GameEventBus.achievement_unlocked.connect(_on_achievement)
		GameEventBus.daily_streak_updated.connect(_on_streak)
		GameEventBus.toast_requested.connect(_on_toast_requested)


func _build() -> void:
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(WIDTH, 0)
	_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_card.offset_left = -WIDTH * 0.5
	_card.offset_right = WIDTH * 0.5
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.modulate.a = 0.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.12, 0.94)
	style.border_color = Color(0.98, 0.82, 0.34, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 10
	_card.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(row)

	_icon = Label.new()
	_icon.add_theme_font_size_override("font_size", 34)
	_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", UIKit.FONTE_MIUDA)
	_title.add_theme_color_override("font_color", Color(0.99, 0.87, 0.42))
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_title)

	_detail = Label.new()
	_detail.add_theme_font_size_override("font_size", UIKit.FONTE_MIUDA)
	_detail.add_theme_color_override("font_color", Color(0.84, 0.87, 0.94))
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_detail)

	add_child(_card)


# ------------------------------------------------------------------- eventos

func _on_coins_earned(amount: int, unlocked_now: bool) -> void:
	if not WalletService.is_available() or amount <= 0:
		return
	var earned := tr("CASINO_EARNED_ONE") if amount == 1 else tr("CASINO_EARNED") % WalletService.format_coins(amount)
	if unlocked_now:
		# Uma sequência de conquistas na mesma partida não pode apagar o desbloqueio.
		_push("🎰", tr("CASINO_UNLOCKED"), earned, true)
	else:
		_push("🪙", earned, tr("CASINO_BALANCE") % WalletService.format_balance())


func _on_xp_gained(amount: int, _source: String) -> void:
	if amount <= 0:
		return
	var bar := get_parent().get_node_or_null("TopBar") as GameTopBar
	if bar and bar.show_xp_reward(tr("TOAST_XP") % amount):
		if AudioManager:
			AudioManager.play_click()
		return
	# A curva de nivel mora no PlayerProfile: perguntar em vez de repetir a
	# formula aqui, senao o toast passa a mentir na primeira vez que a curva
	# mudar.
	var progresso := Vector2i(PlayerProfile.total_xp, 1000)
	if PlayerProfile.has_method("xp_progress"):
		progresso = PlayerProfile.xp_progress()
	_push("⭐", tr("TOAST_XP") % amount, tr("TOAST_LEVEL_PROGRESS") % [
		PlayerProfile.level, progresso.x, progresso.y])


func _on_level_up(new_level: int) -> void:
	_push("🎖️", tr("TOAST_LEVEL_UP") % new_level, tr("TOAST_LEVEL_UP_DESC"))


## Todas as 55 conquistas tem chave de traducao `<ID>_NAME`; a lista fixa que
## morava aqui cobria seis e as outras apareciam como id cru na tela.
func _on_achievement(id: String) -> void:
	var chave := id + "_NAME"
	var nome := tr(chave)
	_push("🏆", tr("TOAST_ACHIEVEMENT"), id if nome == chave else nome)


func _on_quest(quest_id: String) -> void:
	# O id carrega escopo e janela ("daily:2026-08-27:d_win_3"); o nome esta na
	# ultima parte.
	var modelo := quest_id.get_slice(":", 2)
	var chave := "QUEST_" + modelo.to_upper()
	var nome := tr(chave)
	_push("📋", tr("TOAST_QUEST"), quest_id if nome == chave else nome)


func _on_mastery(game_id: String, novo_nivel: int) -> void:
	var def := GameCatalog.find_by_id(game_id)
	var nome := def.display_name() if def != null else game_id
	_push("📈", tr("TOAST_MASTERY") % [novo_nivel, nome], "")


func _on_league(league_id: String, promovido: bool) -> void:
	var nome := tr("LEAGUE_" + league_id.to_upper())
	if promovido:
		_push("🏅", tr("TOAST_LEAGUE_UP") % nome, "")
	else:
		_push("🏅", tr("TOAST_LEAGUE_DOWN") % nome, "")


func _on_reward(reward_id: String, kind: String) -> void:
	if kind == "streak_freeze":
		return  # o congelamento so interessa no dia em que for usado
	var chave := "ITEM_" + reward_id.to_upper()
	var nome := tr(chave)
	if nome == chave:
		return  # recompensa sem nome visivel nao vira aviso
	_push("🎨", tr("TOAST_ITEM"), nome)


func _on_streak_freeze(dias: int) -> void:
	_push("❄", tr("TOAST_STREAK_FREEZE"), tr("TOAST_STREAK_FREEZE_DESC") % dias)


func _on_streak(days: int) -> void:
	if days <= 1:
		return
	_push("🔥", tr("TOAST_STREAK") % days, tr("TOAST_STREAK_DESC"))


func _on_toast_requested(message: String, _duration: float = 2.0) -> void:
	_push("🔒", message, "")


# --------------------------------------------------------------------- fila

## Os avisos entram numa fila em vez de se atropelarem: uma vitoria pode
## disparar XP, subida de nivel e conquista no mesmo quadro.
func _push(icon: String, title: String, detail: String, priority: bool = false) -> void:
	if _queue.size() >= FILA_MAX:
		_queue.pop_back()
	var item := {"icon": icon, "title": title, "detail": detail}
	if priority:
		_queue.push_front(item)
	else:
		_queue.append(item)
	if not _showing:
		_drain()


func clear_round_notices() -> void:
	var bar := get_parent().get_node_or_null("TopBar") as GameTopBar
	if bar:
		bar.clear_xp_reward()
	_queue.clear()
	if _animation and _animation.is_valid():
		_animation.kill()
	_showing = false
	if _card:
		_card.modulate.a = 0.0


func _drain() -> void:
	if _queue.is_empty():
		_showing = false
		return
	_showing = true
	var item: Dictionary = _queue.pop_front()
	_icon.text = item["icon"]
	_title.text = item["title"]
	_detail.text = item["detail"]

	if AudioManager and AudioManager.has_method("play_click"):
		AudioManager.play_click()

	var bar := get_parent().get_node_or_null("TopBar") as GameTopBar
	var rest := bar.BANDA + 12.0 if bar and bar.visible else 24.0
	var host := get_parent() as BaseGame
	var on_result := host != null and host.game_over and host.uses_result_panel
	_card.anchor_top = 1.0 if on_result else 0.0
	_card.anchor_bottom = _card.anchor_top
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN if on_result else Control.GROW_DIRECTION_END
	if on_result:
		# Deixe o anúncio do vencedor visível acima do cartão de resultado.
		# Copas mantém os quatro totais no rodapé após a última vaza.
		var bottom := -134.0 if host.game_id == "copas" else -24.0
		_card.offset_bottom = bottom
		_card.offset_top = bottom
	else:
		_card.offset_bottom = rest
	var reduced := Quality3D.reduced_motion()
	if not on_result:
		_card.offset_top = rest if reduced else rest + 18.0
	var tw := create_tween()
	_animation = tw
	tw.set_parallel(true)
	tw.tween_property(_card, "modulate:a", 1.0, SLIDE).set_trans(Tween.TRANS_SINE)
	if not reduced and not on_result:
		tw.tween_property(_card, "offset_top", rest, SLIDE) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(HOLD)
	tw.chain().tween_property(_card, "modulate:a", 0.0, SLIDE).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_callback(_drain)
