class_name BattleshipRules
extends RefCounted

## Rules and logic for Batalha Naval.

const GRID_SIZE = 10

## `name` e chave de traducao: o nome do navio aparece no aviso de afundamento
## ("Voce afundou o Cruzador inimigo!"), e quem mostra chama `tr`.
const SHIP_DEFS = [
	{"name": "SHIP_CARRIER", "size": 5},
	{"name": "SHIP_BATTLESHIP", "size": 4},
	{"name": "SHIP_CRUISER", "size": 3},
	{"name": "SHIP_SUBMARINE", "size": 3},
	{"name": "SHIP_DESTROYER", "size": 2}
]

# Estados de célula:
# 0 = Vazio (Água oculta)
# 1 = Navio presente
# 2 = Tiro na Água (Miss)
# 3 = Tiro Certeiro (Hit)

static func create_empty_grid() -> Grid2D:
	return Grid2D.new(GRID_SIZE, GRID_SIZE, 0)

static func place_all_ships_random(grid: Grid2D) -> Array[Dictionary]:
	return place_all_ships_randomly(grid)

static func count_sunk_ships(fleet: Array) -> int:
	var count: int = 0
	for s in fleet:
		if s.get("sunk", false): count += 1
	return count

static func check_ship_sunk(fleet: Array, grid: Grid2D, r: int, c: int) -> Dictionary:
	var pos := Vector2i(r, c)
	for s in fleet:
		if pos in s["cells"]:
			var all_hit: bool = true
			for cell in s["cells"]:
				if grid.get_cell(cell.x, cell.y) != 3:
					all_hit = false
					break
			if all_hit:
				s["sunk"] = true
				return s
			break
	return {}

static func check_all_sunk(fleet: Array) -> bool:
	for s in fleet:
		if not s.get("sunk", false): return false
	return true

## As casas que um navio de `size` ocupa comecando em (r, c). Vazio quando o
## navio sairia do tabuleiro.
static func cells_for(r: int, c: int, size: int, vertical: bool) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i in range(size):
		var cr: int = r + i if vertical else r
		var cc: int = c if vertical else c + i
		if cr < 0 or cr >= GRID_SIZE or cc < 0 or cc >= GRID_SIZE:
			return [] as Array[Vector2i]
		cells.append(Vector2i(cr, cc))
	return cells


## Verdadeiro quando todas as casas estao livres. A regra da casa e a mesma do
## sorteio automatico: navios nao se sobrepoem, mas podem encostar.
static func can_place(grid: Grid2D, cells: Array) -> bool:
	if cells.is_empty():
		return false
	for cell in cells:
		var v: Vector2i = cell
		if grid.get_cell(v.x, v.y) != 0:
			return false
	return true


## A frota como viaja para o outro aparelho: a primeira casa de cada navio e se
## ele esta em pe, na ordem de `SHIP_DEFS`.
static func fleet_to_wire(fleet: Array) -> Array:
	var out: Array = []
	for def in SHIP_DEFS:
		for ship in fleet:
			if ship["name"] == def["name"]:
				var cells: Array = ship["cells"]
				out.append([cells[0], cells[0].x != cells[1].x])
	return out


## Monta em `grid` a frota que chegou de outro aparelho. Vazia quando ela nao
## obedece as regras do posicionamento: navio faltando, fora do mapa ou em cima
## de outro.
static func fleet_from_wire(raw: Variant, grid: Grid2D) -> Array:
	grid.fill(0)
	if not raw is Array or raw.size() != SHIP_DEFS.size():
		return []
	var fleet: Array = []
	for i in SHIP_DEFS.size():
		var entry: Variant = raw[i]
		if not entry is Array or entry.size() != 2 or not entry[0] is Vector2i or not entry[1] is bool:
			return []
		var size: int = SHIP_DEFS[i]["size"]
		var bow: Vector2i = entry[0]
		var cells := cells_for(bow.x, bow.y, size, entry[1])
		if not can_place(grid, cells):
			return []
		for cell in cells:
			grid.set_cell_pos(cell, 1)
		fleet.append({"name": SHIP_DEFS[i]["name"], "size": size, "cells": cells, "hits": 0, "sunk": false})
	return fleet


## Onde o navio comeca para ficar CENTRADO na casa tocada, sem sair do
## tabuleiro. O dedo mira o meio do navio, nao a proa: ancorar na proa faz o
## porta-avioes de cinco casas nascer sempre para a direita do toque, e perto
## da borda nao nascer de jeito nenhum.
static func anchor_for(r: int, c: int, size: int, vertical: bool) -> Vector2i:
	var recuo: int = int(floor(float(size - 1) * 0.5))
	var ar: int = (r - recuo) if vertical else r
	var ac: int = c if vertical else (c - recuo)
	var limite: int = GRID_SIZE - size
	if vertical:
		ar = clampi(ar, 0, limite)
	else:
		ac = clampi(ac, 0, limite)
	return Vector2i(ar, ac)


static func place_all_ships_randomly(grid: Grid2D) -> Array[Dictionary]:
	grid.fill(0)
	var placed_ships: Array[Dictionary] = []
	
	for s_def in SHIP_DEFS:
		var placed: bool = false
		var attempts: int = 0
		var size = s_def["size"]
		
		while not placed and attempts < 300:
			attempts += 1
			var horizontal := randi() % 2 == 0
			var max_r = GRID_SIZE - 1 if horizontal else GRID_SIZE - size
			var max_c = GRID_SIZE - size if horizontal else GRID_SIZE - 1
			var r = randi() % (max_r + 1)
			var c = randi() % (max_c + 1)
			
			var can_place: bool = true
			var cells: Array[Vector2i] = []
			for i in range(size):
				var cr = r if horizontal else r + i
				var cc = c + i if horizontal else c
				if grid.get_cell(cr, cc) != 0:
					can_place = false
					break
				cells.append(Vector2i(cr, cc))
				
			if can_place:
				for cell in cells:
					grid.set_cell(cell.x, cell.y, 1)
				placed_ships.append({
					"name": s_def["name"],
					"size": size,
					"cells": cells,
					"hits": 0,
					"sunk": false
				})
				placed = true
	return placed_ships

static func register_shot(grid: Grid2D, pos: Vector2i, fleet: Array) -> Dictionary:
	if not grid.is_valid_pos(pos):
		return {"valid": false, "is_hit": false, "sunk_ship": null, "all_sunk": false}
	var cell_val: int = grid.get_cell(pos.x, pos.y)
	if cell_val == 2 or cell_val == 3:
		return {"valid": false, "is_hit": false, "sunk_ship": null, "all_sunk": false}
		
	var is_hit = (cell_val == 1)
	grid.set_cell(pos.x, pos.y, 3 if is_hit else 2)
	
	var sunk_ship = null
	if is_hit:
		for s in fleet:
			if pos in s["cells"]:
				s["hits"] += 1
				if s["hits"] >= s["size"]:
					s["sunk"] = true
					sunk_ship = s
				break
				
	var all_sunk: bool = true
	for s in fleet:
		if not s["sunk"]:
			all_sunk = false
			break
			
	return {
		"valid": true,
		"is_hit": is_hit,
		"sunk_ship": sunk_ship,
		"all_sunk": all_sunk
	}

## A escolha do tiro da IA mora em `BattleshipAI`, com memoria explicita.
##
## Aqui havia um `get_ai_shot(arg1, arg2 = null)` com duas sobrecargas num
## parametro sem tipo: passando a grade, sorteava casa; passando pilha de caca
## e disparados, fazia caca com paridade. A cena passava a grade -- entao a IA
## boa era testada e nunca jogava. Sem tipo no parametro, nada denunciava isso.
