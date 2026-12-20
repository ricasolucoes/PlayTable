extends Control

## Jogos sociais pontuam apenas na partida, sem débitos ou créditos.
const SOCIAL_UI := preload("res://core/telas/CasinoUI.gd")
const LOBBY := "res://core/telas/MenuCassino.tscn"
var game_id: String
var state: Dictionary
var body: VBoxContainer
var _native: RefCounted
var _safe: MarginContainer
var _help: ColorRect


func _ready() -> void:
	game_id = GameCatalog.id_from_scene_path(scene_file_path)
	# Uma só textura para o feltro evita repintar a tela inteira em camadas.
	var felt := GradientTexture2D.new()
	felt.fill = GradientTexture2D.FILL_RADIAL
	felt.fill_from = Vector2(0.5, 0.42)
	felt.fill_to = Vector2(1.0, 1.0)
	felt.gradient = Gradient.new()
	felt.gradient.colors = PackedColorArray([Color("164933"), Color("051b16")])
	var bg := TextureRect.new()
	bg.texture = felt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_safe = MarginContainer.new()
	add_child(_safe)
	_safe.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(_insets)
	_insets()
	var root := UIKit.vbox(14)
	_safe.add_child(root)
	var header := UIKit.hbox(12)
	root.add_child(header)
	var back := button("‹", voltar_do_aparelho)
	back.name = "Back"
	back.accessibility_name = tr("BTN_BACK")
	back.add_theme_font_size_override("font_size", 48)
	header.add_child(back)
	var title := label(GameCatalog.bar_title(game_id), 36)
	title.add_theme_color_override("font_color", UIKit.OURO)
	header.add_child(title)
	var help := button("?", _toggle_help)
	help.name = "Help"
	help.accessibility_name = local_text("Regras", "Rules", "Reglas")
	header.add_child(help)
	var scroll := UIKit.rolagem()
	scroll.follow_focus = true
	root.add_child(scroll)
	body = UIKit.vbox(14)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(body)
	if ClassDB.class_exists("SocialMatch"):
		_native = ClassDB.instantiate("SocialMatch")
		restart()
	if state.is_empty():
		body.add_child(label(tr("CASINO_UNAVAILABLE")))
		return
	_start()


func _insets() -> void:
	var inset := JogosSafeArea.insets(get_viewport())
	var side := maxi(24, int((size.x - 1100) * 0.5))
	_safe.add_theme_constant_override("margin_left", side + ceili(inset.x))
	_safe.add_theme_constant_override("margin_right", side + ceili(inset.z))
	_safe.add_theme_constant_override("margin_top", 18 + ceili(inset.y))
	_safe.add_theme_constant_override("margin_bottom", 18 + ceili(inset.w))


func _start() -> void:
	pass


func rules() -> String:
	return state.get("rules", "")


func restart() -> void:
	var raw: String = _native.start(game_id)
	state = WalletService._decode(raw) if not raw.is_empty() else {}


func play(action: String) -> bool:
	var raw: String = _native.play(action)
	if raw.is_empty():
		return false
	state = WalletService._decode(raw)
	return true


func local_text(pt: String, en: String, es: String) -> String:
	match TranslationServer.get_locale().left(2):
		"en": return en
		"es": return es
	return pt


func label(text: String, font_size: int = 32) -> Label:
	var l := UIKit.paragrafo(text, font_size, UIKit.TEXTO)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = MOUSE_FILTER_IGNORE
	return l


func button(text: String, action: Callable, main: bool = false) -> Button:
	var b := UIKit.chip(text, UIKit.OURO if main else UIKit.COLOR_ACCENT)
	b.add_theme_font_size_override("font_size", 30 if main else 27)
	b.accessibility_name = text
	b.custom_minimum_size.y = 94 if main else UIKit.TOQUE_MIN
	if main:
		var fill := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		fill.bg_color = Color("f3bb5a")
		b.add_theme_stylebox_override("normal", fill)
		b.add_theme_color_override("font_color", Color("182533"))
	if action.is_valid():
		(b as JogosTapButton).tap_group = self
		SOCIAL_UI.connect_action(b, action)
	return b


func _toggle_help() -> void:
	if is_instance_valid(_help):
		_help.queue_free()
		_help = null
		return
	_help = ColorRect.new()
	_help.color = Color(0.016, 0.04, 0.08, 0.98)
	add_child(_help)
	_help.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var box := UIKit.vbox(18)
	_help.add_child(box)
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = _safe.get_theme_constant("margin_left") + 10
	box.offset_right = -_safe.get_theme_constant("margin_right") - 10
	box.offset_top = _safe.get_theme_constant("margin_top") + 18
	box.offset_bottom = -_safe.get_theme_constant("margin_bottom") - 18
	var title := label(GameCatalog.bar_title(game_id), 40)
	title.add_theme_color_override("font_color", UIKit.OURO)
	box.add_child(title)
	var scroll := UIKit.rolagem()
	box.add_child(scroll)
	box.add_child(button(local_text("Fechar", "Close", "Cerrar"), _toggle_help, true))
	scroll.add_child(UIKit.paragrafo(rules(), 30, UIKit.TEXTO))


func voltar_do_aparelho() -> bool:
	if is_instance_valid(_help):
		_toggle_help()
	else:
		SceneManager.goto_scene(LOBBY)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		voltar_do_aparelho()
