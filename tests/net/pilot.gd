extends RefCounted

## O piloto de um jogo na partida em rede de teste. Joga lances legais ao acaso
## pelo mesmo caminho do toque, sem atalho para a rede.

var table: Node
var net: Node
var rng := RandomNumberGenerator.new()


## Este aparelho tem de jogar agora?
func my_turn() -> bool:
	return false


## Faz um lance legal, como se a pessoa tivesse tocado.
func play() -> void:
	pass


## A mesa inteira em tipos simples, vista do mesmo jeito por todos os lugares.
## Inclui o que decide a partida (peças, mãos, placar, de quem é a vez) e nada
## que dependa de quem olha.
func describe() -> Variant:
	return {}


func pick(options: Array) -> Variant:
	return options[rng.randi_range(0, options.size() - 1)]
