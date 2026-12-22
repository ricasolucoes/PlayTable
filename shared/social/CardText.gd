extends RefCounted

## Fragmentos da vista pública do motor. Não traduzir comandos, nomes nem cartas.
const TEXT := {
	"Sua vez • Compre uma carta ou pegue o descarte.": ["Your turn • Draw or take the discard.", "Tu turno • Roba o toma el descarte."],
	"Marque cartas para baixar ou uma para descartar.": ["Select cards to meld or one to discard.", "Marca cartas para bajar o una para descartar."],
	"Escolha uma carta para descartar.": ["Choose a card to discard.", "Elige una carta para descartar."],
	"Não devolva a carta recém-retirada do descarte.": ["You cannot return the card you just took.", "No devuelvas la carta que acabas de tomar."],
	"Você pode bater com 10!": ["You can go out with 10!", "¡Puedes cerrar con 10!"],
	"Monte esgotado": ["Stock empty", "Mazo agotado"],
	"Mão empatada": ["Tied hand", "Mano empatada"],
	"Monte ": ["Stock ", "Mazo "],
	"Descarte": ["Discard", "Descarte"],
	"Comprar": ["Draw", "Robar"],
	"Descartar ": ["Discard ", "Descartar "],
	"Lixo (": ["Pile (", "Pila ("],
	"Pegar ": ["Take ", "Tomar "],
	"Por naipe": ["By suit", "Por palo"],
	"Por valor": ["By rank", "Por valor"],
	"Baixar": ["Meld", "Bajar"],
	"Encaixar ": ["Add to ", "Añadir a "],
	"Desmarcar": ["Clear", "Desmarcar"],
	"Dica": ["Hint", "Pista"],
	"Bater com 10": ["Go out with 10", "Cerrar con 10"],
	"Batida": ["Going out", "Cierre"],
	"Você comprou ": ["You drew ", "Robaste "],
	"Você pegou o descarte.": ["You took the discard.", "Tomaste el descarte."],
	" descartou ": [" discarded ", " descartó "],
	" pegou o morto": [" took the reserve", " tomó el muerto"],
	" bateu com ": [" went out with ", " cerró con "],
	" cartas!": [" cards!", " cartas!"],
	" bateu (+100)": [" went out (+100)", " cerró (+100)"],
	"morto pego": ["reserve taken", "muerto tomado"],
	"sem morto": ["no reserve", "sin muerto"],
	"baixados": ["melded", "bajados"],
	"limpa +200": ["clean +200", "limpia +200"],
	"suja +100": ["dirty +100", "sucia +100"],
	"com curinga": ["with wild card", "con comodín"],
	"Rivais": ["Rivals", "Rivales"],
	"Vez de ": ["Turn · ", "Turno de "],
	" comprou uma carta.": [" drew a card.", " robó una carta."],
	" pegou o descarte.": [" took the discard.", " tomó el descarte."],
	" venceram": [" won", " ganaron"],
	"Fim da partida": ["Final result", "Resultado final"],
	"3 jogos de 3": ["3 sets of 3", "3 grupos de 3"],
	"Vira ": ["Upcard ", "Muestra "],
	"Manilha ": ["Trump ", "Triunfo "],
	"Manilhas ": ["Trumps ", "Triunfos "],
	"Você abre a vaza": ["You lead", "Tú sales"],
	" abre a vaza": [" leads", " sale"],
	"Curinga ": ["Wild ", "Comodín "],
	"Você venceu!": ["You won!", "¡Ganaste!"],
	"A banca venceu": ["Dealer won", "Ganó la banca"],
	"Chegue perto de 7,5": ["Get close to 7.5", "Acércate a 7,5"],
	"Compre uma carta ou pare.": ["Draw a card or stand.", "Roba una carta o plántate."],
	"Parar": ["Stand", "Plantarse"],
	"Banca": ["Dealer", "Banca"],
	"Sua soma": ["Your total", "Tu suma"],
	"Você passou de 7,5.": ["You went over 7.5.", "Superaste 7,5."],
	"A banca passou de 7,5. Você levou!": ["Dealer went over 7.5. You win!", "La banca superó 7,5. ¡Ganaste!"],
	"Você fez mais pontos que a banca.": ["You beat the dealer.", "Superaste a la banca."],
	"A banca fez mais pontos.": ["Dealer scored more.", "La banca sumó más."],
	"Empate. Ponto da banca.": ["Tie. Dealer scores.", "Empate. Punto para la banca."],
	"Próxima mão": ["Next hand", "Siguiente mano"],
	"Próxima vaza": ["Next trick", "Siguiente baza"],
	"Fim da mão": ["End of hand", "Fin de la mano"],
	"Fim da vaza": ["End of trick", "Fin de la baza"],
	"Fim da ": ["End of trick ", "Fin de la baza "],
	"ª vaza": ["", ""],
	"Quantas vazas vai ganhar?": ["How many tricks will you win?", "¿Cuántas bazas ganarás?"],
	"Menos erros vence. Escolha seu palpite.": ["Fewest errors wins. Make your bid.", "Gana quien falle menos. Haz tu pronóstico."],
	"Escolha seu palpite.": ["Make your bid.", "Haz tu pronóstico."],
	"Menos erros": ["Fewest errors", "Menos errores"],
	"Erros ·": ["Errors ·", "Errores ·"],
	"Último a falar. O palpite ": ["Last bid. Choosing ", "Último turno. Elegir "],
	" fecharia a soma.": [" would match the total.", " igualaría el total."],
	"Seu erro nesta mão foi ": ["Your error this hand was ", "Tu error en esta mano fue "],
	"Vazas ganhas / palpite de cada jogador.": ["Tricks won / bid per player.", "Bazas ganadas / pronóstico por jugador."],
	"Vaza nossa.": ["We won the trick.", "Ganamos la baza."],
	"Vaza delas.": ["They won the trick.", "Ganaron la baza."],
	"Vaza empatada.": ["Tied trick.", "Baza empatada."],
	"Vaza de Você.": ["You won the trick.", "Ganaste la baza."],
	"Vaza de ": ["Trick won by ", "Baza de "],
	"Empate. Ninguém leva a vaza.": ["Tie. Nobody wins this trick.", "Empate. Nadie gana esta baza."],
	"Vazas ·": ["Tricks ·", "Bazas ·"],
	"Vaza ": ["Trick ", "Baza "],
	"Sua vez": ["Your turn", "Tu turno"],
	"Jogue uma carta": ["Play a card", "Juega una carta"],
	" · seu parceiro": [" · your partner", " · tu compañero"],
	"Nova mão. Você joga com ": ["New hand. You play with ", "Nueva mano. Juegas con "],
	" contra ": [" vs ", " contra "],
	"Três empates. Ninguém pontuou.": ["Three ties. No points.", "Tres empates. Sin puntos."],
	"Pedido aceito. Vale ": ["Raise accepted. Value ", "Subida aceptada. Vale "],
	" pediu ": [" called ", " pidió "],
	"Pedir ": ["Call ", "Pedir "],
	"Aceitar": ["Accept", "Aceptar"],
	"Aumentar": ["Raise", "Subir"],
	"Correr": ["Fold", "Retirarse"],
	"Jogar": ["Play", "Jugar"],
	"Mão de ferro! Escolha sem olhar.": ["Blind hand! Pick without looking.", "¡Mano a ciegas! Elige sin mirar."],
	"Confira a mão de ": ["Check the hand of ", "Mira la mano de "],
	" Jogar vale ": [" Playing is worth ", " Jugar vale "],
	" estão decidindo.": [" are deciding.", " están decidiendo."],
	"Mão de ": ["Hand at ", "Mano de "],
	"Mão ": ["Hand ", "Mano "],
	"Sua dupla venceu!": ["Your team won!", "¡Ganó tu equipo!"],
	"Sua dupla aceitou jogar.": ["Your team agreed to play.", "Tu equipo aceptó jugar."],
	"Sua dupla correu.": ["Your team folded.", "Tu equipo se retiró."],
	" aceitaram jogar.": [" agreed to play.", " aceptaron jugar."],
	"Sua dupla": ["Your team", "Tu equipo"],
	"Elas correram.": ["They folded.", "Se retiraron."],
	"Empate": ["Tie", "Empate"],
	"Vale ": ["Worth ", "Vale "],
	"Nós": ["Us", "Nosotros"],
	"Elas": ["Them", "Ellas"],
	"Você e ": ["You and ", "Tú y "],
	"Você": ["You", "Tú"],
	" e ": [" and ", " y "],
}


## `names` são os nomes em volta da mesa, com quem lê no índice 0.
static func rules(id: String, locale: String, original: String, names: Array) -> String:
	var text := _rules(id, locale, original)
	if names.size() < 4 or locale not in ["en", "es"]:
		return text
	return text.format({"p": names[2], "a": names[1], "b": names[3]})


static func _rules(id: String, locale: String, original: String) -> String:
	if locale not in ["en", "es"]:
		return original
	var en := locale == "en"
	match id:
		"sete_e_meio":
			return ("First to 3 points wins. Aces count as 1, cards 2–7 at face value and J, Q and K as half a point.\n\nDraw to approach 7.5. Go over and the dealer wins. Stand or reach 7.5 and the dealer reveals the hidden card and draws until reaching your total. You win if the dealer goes over. Ties go to the dealer."
				if en else "Gana quien llegue a 3 puntos. El as vale 1, las cartas del 2 al 7 su valor y J, Q y K medio punto.\n\nRoba para acercarte a 7,5. Si te pasas gana la banca. Al plantarte o llegar a 7,5 la banca revela su carta y roba hasta alcanzar tu suma. Si se pasa ganas tú. La banca gana los empates.")
		"fodinha":
			return ("Predict how many tricks you will win. Play any card, regardless of suit. The last bid cannot make all bids add up to the number of tricks.\n\nLow to high · 4, 5, 6, 7, Q, J, K, A, 2, 3. The rank after the upcard is trump (4 after 3). Trumps rank ♣ above ♥, ♠ and ♦. The winner leads next. A tie for highest cancels the trick and keeps the leader.\n\nYour error is the difference between tricks won and your bid. Hands grow from 1 to 5 cards and shrink back to 1. Fewest total errors wins."
				if en else "Pronostica cuántas bazas ganarás. Juega cualquier carta sin seguir el palo. El último pronóstico no puede hacer que la suma iguale el número de bazas.\n\nDe menor a mayor · 4, 5, 6, 7, Q, J, K, A, 2, 3. El valor siguiente a la muestra es triunfo (4 tras 3). Entre triunfos gana ♣ sobre ♥, ♠ y ♦. Quien gana sale en la siguiente baza. Un empate en la carta más alta anula la baza y mantiene la salida.\n\nEl error es la diferencia entre bazas ganadas y pronóstico. Las manos suben de 1 a 5 cartas y vuelven a 1. Gana quien acumule menos errores.")
		"truco_mineiro", "truco_paulista":
			var mineiro := id == "truco_mineiro"
			var variant := ("Fixed trumps, highest first · 4♣, 7♥, A♠, 7♦. Stakes · 2, 4, 6, 10, 12." if en else "Triunfos fijos de mayor a menor · 4♣, 7♥, A♠, 7♦. Valores · 2, 4, 6, 10, 12.")
			if not mineiro:
				variant = ("The rank after the upcard is trump (4 after 3). Trumps rank ♣ above ♥, ♠ and ♦. Stakes · 1, 3, 6, 9, 12." if en else "El valor siguiente a la muestra es triunfo (4 tras 3). Entre triunfos gana ♣ sobre ♥, ♠ y ♦. Valores · 1, 3, 6, 9, 12.")
			var body := ("You and {p} play {a} and {b}. First to 12 wins. Each player plays one card. Highest wins and leads next. Win two tricks to take the hand. If one ties, the first trick winner takes the hand. Three ties cancel the hand.\n\nLow to high · 4, 5, 6, 7, Q, J, K, A, 2, 3, then trumps. %s\n\nOnly the challenged team may raise again. Folding gives the other team the previous value. At %d points, see your partner’s cards and fold or play for %d without raises. If both teams reach that threshold, play blind."
				if en else "Tú y {p} contra {a} y {b}. Gana quien llegue a 12. Cada persona juega una carta. La más alta gana y abre la siguiente baza. Dos bazas ganan la mano. Si hay empate en una, decide la primera victoria. Tres empates anulan la mano.\n\nDe menor a mayor · 4, 5, 6, 7, Q, J, K, A, 2, 3 y triunfos. %s\n\nSolo la pareja desafiada puede volver a subir. Retirarse concede el valor anterior al rival. Con %d puntos mira las cartas de tu compañero y retírate o juega por %d sin subidas. Si ambas parejas llegan a ese límite, juegan a ciegas.")
			return body % [variant, 10 if mineiro else 11, 4 if mineiro else 3]
		"buraco":
			return ("You and {p} vs {a} and {b}. Two decks, 11 cards each. Draw one or take the whole discard pile. If you take a single discard, keep it this turn. Meld runs of at least three cards of one suit or add to your team’s runs. Aces go low or high. One 2 may stand in. Discard once per turn.\n\nEmpty your hand to take the team reserve. Keep playing if you did so without discarding. To go out, make a clean run of 7+, use the reserve and discard your last card. The final draw ends the hand after discarding.\n\nHighest score wins. Add melds and deduct cards held. Aces 15, twos and 8–K 10, others 5. Clean +200, dirty +100, going out +100, unused reserve −100."
				if en else "Tú y {p} contra {a} y {b}. Dos barajas y 11 cartas por persona. Roba una o toma toda la pila. Si tomas un solo descarte, no lo devuelvas en ese turno. Baja escaleras de 3 o más cartas del mismo palo o añade a las de tu equipo. As alto o bajo. Un 2 puede sustituir una carta. Descarta una por turno.\n\nAl vaciar tu mano toma el muerto de tu pareja. Sin descarte sigues jugando. Para cerrar necesitas una canasta limpia de 7 o más, usar el muerto y descartar la última carta. El último robo cierra la mano tras descartar.\n\nGana la mayor puntuación. Suma lo bajado y resta lo que queda en mano. As 15, dos y 8 a K 10, otras 5. Limpia +200, sucia +100, cierre +100, muerto sin usar −100.")
		"cacheta", "pife":
			var base := ("Draw from the stock or take the top discard. Choose a different card to discard. Make sets of equal rank in different suits or runs of one suit. Aces can be low or high. Three separate groups of three after discarding end the hand automatically. You can only go out on your turn."
				if en else "Roba del mazo o toma el último descarte. Elige otra carta para descartar. Forma tríos de igual valor y palos distintos o escaleras del mismo palo. As alto o bajo. Tres grupos separados de tres tras descartar cierran la mano automáticamente. Solo puedes cerrar en tu turno.")
			if id == "pife":
				return base + ("\n\nTwo decks, no wild cards. If nobody goes out by the final draw, the hand is tied." if en else "\n\nDos barajas sin comodines. Si nadie cierra al final del mazo, hay empate.")
			return base + ("\n\nFirst to 3 wins. The rank after the upcard is wild (A after K), one wild per group. Going out scores 1, or 2 with ten cards before discarding (3 + 3 + 4). Nobody scores if the stock runs out without a winner." if en else "\n\nGana quien llegue a 3. El valor siguiente a la muestra es comodín (A tras K), uno por grupo. Cerrar vale 1, o 2 con diez cartas antes de descartar (3 + 3 + 4). Si se agota el mazo sin ganador nadie puntúa.")
	return original


static func display(source: String, locale: String) -> String:
	if locale not in ["en", "es"]:
		return source
	var translated := source
	for fragment: String in TEXT:
		if translated.contains(fragment):
			translated = translated.replace(fragment, TEXT[fragment][0 if locale == "en" else 1])
	if locale == "en" and source.contains(" · Sua vez"):
		translated = translated.replace(" de ", " of ")
	return translated
