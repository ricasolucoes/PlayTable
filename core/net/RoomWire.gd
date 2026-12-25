extends RefCounted

## O que viaja entre o aparelho e a sala, igual no Wi-Fi e na internet.
##
## Controle é texto (JSON); jogada é binário, com cinco bytes na frente:
##
##   sobe:  [para: u8] [n: u32]   [carga]
##   desce: [de:   u8] [seq: u32] [carga]
##
## O contrato completo está em `docs/server/salas.md`. O servidor
## (`rust/rooms`) e a sala da rede local (`LanHub.gd`) são duas implementações
## dele, e `test_rooms.gd` passa as mesmas situações pelas duas.

## Muda quando o contrato OU a regra de um jogo em rede muda: os aparelhos
## calculam a mesma partida, e versões diferentes chegariam a mesas diferentes.
const PROTOCOL := 3
const MAX_SEATS := 8
const HEADER := 5
const MAX_FRAME := 16384

## Fechamento definitivo; o motivo vem junto. Qualquer outro código é queda, e
## dá para voltar.
const FINAL := 1008

## Destinos especiais de uma jogada.
const OTHERS := 0
const EVERYONE := 255

## Remetente das mensagens da própria sala.
const ROOM := 0


static func frame(head: int, number: int, body: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(HEADER)
	out[0] = head
	out.encode_u32(1, number)
	out.append_array(body)
	return out


static func pack(payload: Dictionary) -> PackedByteArray:
	return var_to_bytes(payload)


## `bytes_to_var` não constrói objetos, então uma mensagem forjada vira no
## máximo dados errados, que cada jogo confere antes de aplicar.
static func unpack(body: PackedByteArray) -> Dictionary:
	if body.size() < 4:
		return {}
	var value: Variant = bytes_to_var(body)
	return value if value is Dictionary else {}


static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	return json.data


static func clean_name(raw: String) -> String:
	var out := ""
	for c in raw:
		var code := c.unicode_at(0)
		if code < 32 or (code >= 127 and code < 160) or (code >= 0x200b and code <= 0x200f) \
				or (code >= 0x202a and code <= 0x202e) or (code >= 0x2066 and code <= 0x2069):
			continue
		out += c
		if out.length() == 24:
			break
	return out.strip_edges()
