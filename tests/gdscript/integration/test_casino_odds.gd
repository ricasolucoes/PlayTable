extends GutTest

const Odds := preload("res://shared/casino/CasinoOdds.gd")
var _locale: String


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("pt_BR")


func after_each() -> void:
	TranslationServer.set_locale(_locale)


func test_probabilities_describe_net_gain_loss_and_unchanged_balance() -> void:
	var wheel := Odds.sections("roda_da_fortuna")[0]
	assert_eq(wheel.metrics, ["25,00%", "58,33%", "16,67%"])
	assert_string_contains(wheel.average, "91,67%")
	assert_string_contains(wheel.details[3], "−0,50 PT")
	var slots := Odds.sections("caca_niqueis")[0]
	assert_eq(slots.metrics[0], "20,00%")
	assert_string_contains(slots.details[0], "0,80%")
	var dragon := Odds.sections("dragon_tiger")[0]
	assert_eq(dragon.metrics[1], "53,73%")
	assert_string_contains(dragon.details[2], "−0,50 PT")
	var banker := Odds.sections("baccarat")[1]
	assert_eq(banker.metrics[2], "9,52%")
	assert_string_contains(banker.details[1], "+0,95 PT")
	var combined := Odds.sections("roleta_americana", 1, {"red": 1, "black": 1})[0]
	assert_string_contains(combined.title, "2 PT")
	assert_eq(combined.metrics, ["0,00%", "5,26%", "94,74%"])
	assert_string_contains(combined.details[0], "1–36")
	assert_string_contains(combined.details[1], "0, 00")


func test_rarest_keno_event_is_nonzero_in_every_language() -> void:
	for locale: String in ["pt_BR", "en", "es"]:
		TranslationServer.set_locale(locale)
		var tickets := Odds.sections("keno", 2)
		assert_eq(tickets.size(), 10)
		assert_string_contains(tickets[0].details[0], "+5.60 PT" if locale == "en" else "+5,60 PT")
		assert_string_contains(tickets[9].details[0], "0.000011%" if locale == "en" else "0,000011%")
		assert_string_contains(tickets[9].details[0], "+9,998 PT" if locale == "en" else "+9.998 PT")
