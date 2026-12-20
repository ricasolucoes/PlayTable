# Keno do PlayTable

O jogador escolhe de 1 a 10 números distintos entre 1 e 80. A seleção aleatória pode ser editada. Uma ficha cobre todo o cartão. O motor sorteia 20 bolas sem reposição e a interface revela a sequência registrada no recibo.

A versão 2 da tabela conserva as regras da versão 1, as faixas de acertos premiadas e o prêmio máximo de 5.000×. O retorno inclui a ficha. Por exemplo, marcar um número e acertá-lo paga 3,80 PT para uma ficha de 1 PT, com ganho líquido de 2,80 PT. A tabela usa décimos inteiros e a carteira guarda os centésimos de cada prêmio até completar uma moeda. O histórico conserva os valores antigos.

## Pagamentos e retorno teórico

Os multiplicadores começam em zero acertos e terminam com todos os números marcados acertados. Os percentuais estão arredondados a seis casas.

| Marcados | Multiplicadores por acertos de 0 a n | Retorno médio |
| ---: | :--- | ---: |
| 1 | 0 · 3,8 | 95,000000% |
| 2 | 0 · 0 · 15,8 | 95,000000% |
| 3 | 0 · 0 · 3,2 · 36,5 | 95,046251% |
| 4 | 0 · 0 · 1,8 · 7,4 · 80,7 | 94,999399% |
| 5 | 0 · 0 · 0 · 6,9 · 23,1 · 141,9 | 94,999968% |
| 6 | 0 · 0 · 0 · 3,4 · 10,4 · 51,8 · 399 | 94,999987% |
| 7 | 0 · 0 · 0 · 1,9 · 5,8 · 23,1 · 134,1 · 700,1 | 94,999994% |
| 8 | 0 · 0 · 0 · 0 · 5,3 · 15,9 · 66,2 · 397,6 · 1506,3 | 95,000001% |
| 9 | 0 · 0 · 0 · 0 · 2,7 · 10,8 · 31,8 · 134,4 · 805,2 · 3000,3 | 95,000000% |
| 10 | 0 · 0 · 0 · 0 · 0 · 8,3 · 24,9 · 102,7 · 414,4 · 2478,5 · 5000 | 95,000000% |

## Prova por contagem

Fixado o sorteio, o total de cartões possíveis é `C(80,n)`. Para acertar exatamente `k`, escolhemos `k` das 20 bolas sorteadas e `n−k` das 60 restantes. Se `t[n,k]` é o multiplicador em décimos, o retorno bruto esperado é

```text
R(n) = Σ[k=0..n] C(20,k) C(60,n−k) t[n,k] / (10 C(80,n))
```

Fixando o cartão, obtemos o mesmo resultado ao contar os sorteios. Para cada número de acertos há `C(n,k) C(80−n,20−k)` sorteios dentre `C(80,20)`. A identidade vale para qualquer cartão, pois os números são equiprováveis. As 65 classes disjuntas cobrem todos os cartões e sorteios, inclusive os que pagam zero.

Com três números, há 11.400 cartões com dois acertos e 1.140 com três. Mantendo somente essas faixas premiadas, a soma ponderada em décimos é múltipla de 1.140. O alvo é 780.520 e o múltiplo mais próximo é 780.900. Isso explica o maior desvio da tabela, de 0,046252 ponto percentual ou menos. O retorno teórico não garante o resultado de uma sessão.

O [teste Rust](../rust/src/engines/keno.rs) confere as 65 classes com sete valores de ficha, incluindo 1 PT. O [teste de integração](../tests/run_casino_rounds.py) recalcula as probabilidades a partir da configuração recebida pelo Godot e confere a tabela acima. Ambos exigem desvio de no máximo 0,05 ponto percentual em cada linha.

```sh
cargo test --manifest-path rust/Cargo.toml --locked engines::keno
python3 -B tests/run_casino_rounds.py
```
