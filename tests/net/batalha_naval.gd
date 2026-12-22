extends "res://tests/net/pilot.gd"

## Posiciona a frota à mão, casa a casa. Na batalha dois tiros em cada três vão
## num navio: aqui interessa a rede, não a pontaria, e a partida acaba logo.


func my_turn() -> bool:
	return table.fase == table.Fase.POSICIONANDO or table._can_shoot()


func play() -> void:
	if table.fase != table.Fase.POSICIONANDO:
		_shoot()
	elif not table.btn_start.disabled:
		table._on_btn_start_pressed()
	else:
		if rng.randi_range(0, 1) == 1:
			table._on_btn_rotate_pressed()
		var row := rng.randi_range(0, 9)
		var col := rng.randi_range(0, 9)
		table._on_fleet_cell_clicked(row, col)
		table._on_fleet_cell_released(row, col)


func _shoot() -> void:
	var cells: Array = table.ai_grid.find_all_matching(1)
	if rng.randi_range(0, 2) == 0:
		cells += table.ai_grid.find_all_matching(0)
	var at: Vector2i = pick(cells)
	table._begin_aim(at.x, at.y)
	table._release_aim(at.x, at.y)


## Os dois mapas na ordem dos lugares, com os tiros recebidos em cada um. A vez
## sai da conta dos tiros: no lugar 1, tantos quantos no 2 é a vez do 1.
func describe() -> Variant:
	var maps: Array = [table.player_grid.cells, table.ai_grid.cells]
	var fleets: Array = [table.player_ships, table.ai_ships]
	if net.local_seat == 2:
		maps.reverse()
		fleets.reverse()
	var taken: Array = maps.map(func(cells: Array) -> int:
		return cells.count(2) + cells.count(3))
	return {
		"maps": maps,
		"ships": fleets.map(BattleshipRules.fleet_to_wire),
		"sunk": fleets.map(BattleshipRules.count_sunk_ships),
		"turn": 1 if taken[0] == taken[1] else 2,
	}
