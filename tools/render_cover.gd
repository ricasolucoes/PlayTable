extends SceneTree

## Fotografa a capa de um jogo com as peças, a luz e o salão do próprio jogo.
## A capa não tem texto: o nome vem do catálogo, no idioma da pessoa.
##
## Usage: tools/cover.sh <id> [<id>...]
##
## A receita mora em `tools/covers/<id>.gd` e estende `cover_recipe.gd`.

const SIZE := Vector2i(1280, 720)
const OUT := Vector2i(1024, 576)
const QUALITY := 0.88


func _initialize() -> void:
	var ids := OS.get_cmdline_user_args()
	# Com sincronização vertical, o macOS segura os quadros de janela coberta e
	# a captura ficava parada por minutos.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_size(SIZE)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = SIZE
	root.size = SIZE
	await process_frame
	TranslationServer.set_locale("pt_BR")
	var failures := 0
	for id in ids:
		if not await _render(id):
			failures += 1
	print("COVERS_DONE falhas=%d" % failures)
	quit(1 if failures else 0)


func _render(id: String) -> bool:
	var path := "res://tools/covers/%s.gd" % id
	if not ResourceLoader.exists(path):
		printerr("COVER_FAIL %s: falta %s" % [id, path])
		return false
	var recipe: Node = load(path).new()
	root.add_child(recipe)
	await recipe.compose()
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(OUT.x, OUT.y, Image.INTERPOLATE_LANCZOS)
	var out := OS.get_environment("COVER_OUT")
	var target := out.path_join(id + ".jpg") if out else "res://games/%s/intro.jpg" % id
	var error := image.save_jpg(target, QUALITY)
	if error == OK and not out:
		var note := FileAccess.open("res://games/%s/intro.prompt.md" % id, FileAccess.WRITE)
		note.store_string("---\nmodel: nenhum (foto do próprio jogo no Godot)\ndate: %s\n---\n\n# intro.jpg\n\nReceita: `tools/covers/%s.gd`. Para refazer: `tools/cover.sh %s`.\n" % [
			Time.get_date_string_from_system(), id, id])
	print("COVER_%s %s" % ["OK" if error == OK else "FAIL", id])
	recipe.queue_free()
	for i in 3:
		await process_frame
	return error == OK
