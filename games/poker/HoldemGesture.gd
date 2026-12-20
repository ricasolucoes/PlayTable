extends RefCounted

## Uma trilha por cadeira. Os quadros são poses desenhadas, as posições dos
## objetos são calculadas no feltro a cada renderização, inclusive após girar.
enum Kind { REST, PEEK, WATCH, CHECK, BET, FOLD, WIN, LOSS, DRAW }

const SHEETS := [
	null,
	preload("res://shared/assets/poker/yumi.png"),
	preload("res://shared/assets/poker/leo.png"),
	preload("res://shared/assets/poker/clara.png"),
	preload("res://shared/assets/poker/raul.png"),
]

# Um passo a cada 100 ms. A última pose fica em cena até o próximo gesto.
# Nas linhas de aposta e descarte, as poses 7 e 11 já têm a mão vazia.
const CLIPS := {
	Kind.REST: [0],
	Kind.PEEK: [1, 1, 2, 3, 3, 3, 3, 2, 1, 1, 0],
	Kind.WATCH: [1, 1, 1, 1, 1, 1, 0],
	Kind.CHECK: [1, 11, 11, 1, 0],
	Kind.BET: [4, 5, 5, 6, 7, 7, 11, 1, 0],
	Kind.FOLD: [1, 1, 8, 9, 10, 11, 11, 1, 14, 14, 14, 14, 0],
	Kind.WIN: [0, 12, 12, 13, 13, 13, 13, 12, 12, 13],
	Kind.LOSS: [0, 1, 1, 14, 14, 15, 15, 15, 15, 15, 15, 15, 15, 14],
	Kind.DRAW: [0, 1, 1, 12],
}
const STEP := 0.1
const EPSILON := 0.00001
const BET_RELEASE := 4 * STEP
const FOLD_RELEASE := 5 * STEP
const FLIGHT := 0.36

# Centro da pilha e das cartas nos quadros 6 e 10, em coordenadas da pose.
const CHIPS := [Vector2.ZERO, Vector2(0.70, 0.96), Vector2(0.69, 0.89), Vector2(0.14, 0.95), Vector2(0.14, 0.86)]
const CARDS := [Vector2.ZERO, Vector2(0.70, 0.96), Vector2(0.76, 0.96), Vector2(0.15, 0.95), Vector2(0.13, 0.97)]

var kind := Kind.REST
var time := 0.0


func play(next: Kind, delay := 0.0) -> void:
	kind = next
	time = -delay


func duration() -> float:
	return (CLIPS[kind].size() - 1) * STEP


func moving() -> bool:
	return time < duration()


func frame() -> int:
	var clip: Array = CLIPS[kind]
	return 0 if time < 0 else clip[mini(floori((time + EPSILON) / STEP), clip.size() - 1)]


## Uma atualização pode atravessar vários quadros. O som de soltar o objeto
## só é emitido na passagem e independe da taxa de quadros.
func advance(delta: float, finish := false) -> void:
	var before := time + EPSILON
	time = duration() if finish else minf(time + delta, duration())
	if kind == Kind.BET and before < BET_RELEASE and time + EPSILON >= BET_RELEASE:
		AudioManager.play_chip_drop()
	elif kind == Kind.FOLD and before < FOLD_RELEASE and time + EPSILON >= FOLD_RELEASE:
		AudioManager.play_card_flip()


## 0 = duas cartas no feltro, 1 = as duas já estão desenhadas na mão do ator.
func lift() -> float:
	if kind != Kind.PEEK and kind != Kind.FOLD:
		return 0
	if kind == Kind.PEEK and time + EPSILON >= duration() - 2 * STEP:
		return clampf((duration() - time - EPSILON) / (2 * STEP), 0, 1)
	return clampf((time + EPSILON) / (2 * STEP), 0, 1)


func flight() -> float:
	var release := BET_RELEASE if kind == Kind.BET else FOLD_RELEASE
	return clampf((time + EPSILON - release) / FLIGHT, 0, 1)


func remaining_flight() -> float:
	if kind != Kind.BET and kind != Kind.FOLD:
		return 0
	var release := BET_RELEASE if kind == Kind.BET else FOLD_RELEASE
	return maxf(0, release + FLIGHT - time)


func source(i: int) -> Rect2:
	var cell: Vector2 = SHEETS[i].get_size() / 4.0
	var index := frame()
	var region := Rect2(Vector2(index % 4, floori(index / 4.0)) * cell, cell)
	if i == 4:
		# Na folha de Raul a manga cruza a primeira emenda e o descarte
		# entra seis pixels no alto do quadro de reação seguinte.
		return region.grow_individual(-7 if index % 4 == 1 else -1,
			-7 if index == 14 else -2, -4 if index in [5, 6, 9] else -1, -1)
	return region.grow(-1.5)
