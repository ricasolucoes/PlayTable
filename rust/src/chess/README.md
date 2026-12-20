# Motor de xadrez do PlayTable

O nível 10 usa a busca local em Rust. Para medir o custo por turno, use `choose` a partir da FEN e do histórico anterior, com o tempo padrão de 3,5 s. Para simular a partida no Godot, depois do lance do motor inicie `Ponder::start` com a posição já atualizada. Entregue o objeto a `choose_warm` depois da resposta adversária. A busca extra dura até 2,4 s após a previsão. Apenas a tabela da posição prevista com o mesmo relógio de meios-lances pode ser reaproveitada.

## Treino opcional

A compilação inclui `weights.bin`. Para gerar um candidato separado, execute na raiz com Python 3.13, chess 2.0, NumPy e um executável local do Stockfish 19.

```sh
python3 tools/train_chess.py /caminho/stockfish /tmp/playtable-candidato.bin
cargo test --offline --locked --manifest-path rust/Cargo.toml --lib --release chess
```

O script gera partidas aleatórias com preferência por capturas e filtra posições para aprender a componente posicional da avaliação estática do Stockfish. A rede compartilha 768 × 16 pesos entre as perspectivas das duas cores e usa 16 pesos de saída. O arquivo contém inteiros de 16 bits em little endian com escala 256. Os testes usam os pesos incorporados ao motor. O treino é independente da execução do jogo.

A métrica do treino compara o erro absoluto médio no último décimo das posições com o erro de usar apenas material. O alvo residual é limitado a dois peões para cada lado. Essa métrica mede aproximação da avaliação estática. Para avaliar força, alterne as cores em cada abertura, mantenha tempo e hardware constantes e registre à parte os testes com antecipação. Compare também os lances em posições idênticas com um orçamento fixo de nós.
