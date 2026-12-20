extends RefCounted

## A extensão devolve casos equiprováveis e retornos exatos por resultado.
## Só a apresentação usa porcentagens arredondadas.
const ROULETTE_TYPES := {36: "STRAIGHT", 18: "SPLIT", 12: "STREET", 9: "CORNER",
	6: "LINE", 7: "BASKET", 3: "GROUP", 2: "EVEN_MONEY"}


static func intro(stake: int = 1) -> String:
	return TranslationServer.translate("CASINO_ODDS_INTRO") % WalletService.format_coins(stake)


static func sections(game_id: String, stake: int = 1, bets: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for section: Dictionary in WalletService.odds(game_id, stake, bets):
		var total := 0
		var wins := 0
		var losses := 0
		var gross := 0.0
		var cost: int = section.stake * 100
		for row: Dictionary in section.rows:
			var paid := int(row.cents)
			total += row.count
			gross += float(paid) * row.count
			if paid > cost:
				wins += row.count
			elif paid < cost:
				losses += row.count
		var metrics: Array[String] = [
			_percent(float(wins) / total), _percent(float(losses) / total),
			_percent(float(total - wins - losses) / total)]
		var average := TranslationServer.translate("CASINO_ODDS_AVERAGE") % _percent(gross / total / cost)
		var details: Array[String] = []
		for row: Dictionary in section.rows:
			var paid := int(row.cents)
			var net := paid - cost
			var label := _outcome(game_id, row, total)
			var probability := _percent(float(row.count) / total)
			var caption := "%s  ·  %s" % [label, probability]
			# Uma seleção de várias posições pode ter razão não decimal.
			if section.id != "selection":
				@warning_ignore("integer_division")
				caption += "  ·  %s×" % WalletService.format_cents(paid / int(section.stake))
			var payout := TranslationServer.translate("CASINO_ODDS_PAYOUT") % [
				WalletService.format_cents(paid), ("+" if net > 0 else "") + WalletService.format_cents(net)]
			details.append(caption + "\n" + payout)
		result.append({"id": section.id, "title": _title(game_id, section),
			"metrics": metrics, "average": average, "details": details})
	return result


static func _title(game: String, section: Dictionary) -> String:
	var id: String = section.id
	if id == "selection":
		return TranslationServer.translate("CASINO_ODDS_SELECTION") % WalletService.format_coins(section.stake)
	match game:
		"roleta_americana":
			return TranslationServer.translate("ROULETTE_" + ROULETTE_TYPES[int(id)])
		"keno":
			return TranslationServer.translate("CASINO_ODDS_TICKET") % int(id)
		"roda_da_fortuna":
			return TranslationServer.translate("CASINO_ODDS_WHEEL")
		"caca_niqueis":
			return TranslationServer.translate("SLOTS_LINE")
	return TranslationServer.translate("CARD_" + id.to_upper())


static func _outcome(game: String, row: Dictionary, total: int) -> String:
	var event: String = row.event
	match game:
		"roleta_americana":
			var pockets := TranslationServer.translate("CASINO_ODDS_POCKETS") % [row.count, total]
			return pockets if event.is_empty() else _ranges(event) + "\n" + pockets
		"keno":
			return TranslationServer.translate("CASINO_ODDS_HITS") % int(event)
		"roda_da_fortuna":
			return TranslationServer.translate("FORTUNE_SECTORS") % [row.count, total]
		"caca_niqueis":
			var name := TranslationServer.translate("SLOTS_" + event.to_upper())
			return name if event in ["pair", "other"] else TranslationServer.translate("CASINO_ODDS_TRIPLE") % name
	return TranslationServer.translate("CARD_" + event.to_upper())


static func _ranges(event: String) -> String:
	var labels := PackedStringArray()
	var numbers: Array[int] = []
	for pocket in event.split(", "):
		if pocket in ["0", "00"]:
			labels.append(pocket)
		else:
			numbers.append(int(pocket))
	numbers.sort()
	var i := 0
	while i < numbers.size():
		var start := numbers[i]
		var end := start
		i += 1
		while i < numbers.size() and numbers[i] == end + 1:
			end = numbers[i]
			i += 1
		if end - start >= 2:
			labels.append("%d–%d" % [start, end])
		else:
			labels.append(str(start))
			if end != start:
				labels.append(str(end))
	return ", ".join(labels)


static func _percent(ratio: float) -> String:
	# 10 de 10 no Keno é cerca de 0,000011%. Não arredondar para zero.
	var value := ratio * 100.0
	var text := ("%.6f" if value > 0.0 and value < 0.01 else "%.2f") % value
	if not TranslationServer.get_locale().begins_with("en"):
		text = text.replace(".", ",")
	return text + "%"
