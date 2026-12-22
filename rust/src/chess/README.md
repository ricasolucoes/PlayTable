# Motor de xadrez do PlayTable

O nível 10 pesquisa localmente, com até duas buscas independentes e ordem de lances diferente. A escolha considera mate, profundidade concluída e avaliação. A busca adaptativa usa 2,3 s para decisões estáveis, 3,5 s normalmente e até 4,8 s quando há xeque, sacrifício ou grande oscilação. O motor pode concluir antes em aberturas, finais cobertos e lances forçados. O cálculo especulativo durante a vez do adversário dura até 2,4 s após a previsão. A tabela só é reutilizada se a posição e o relógio de meios-lances coincidirem.

## Arena

Os comandos abaixo partem da raiz do projeto. O exemplo usa o mesmo módulo Rust do Godot. Sem argumentos usa a busca adaptativa. Os argumentos opcionais são o tempo fixo em milissegundos e o número de buscas paralelas. Use um arquivo de saída novo para cada confronto.

```sh
cargo build --offline --locked --manifest-path rust/Cargo.toml --release --example chess_arena
PT=rust/target/release/examples/chess_arena
python3 tools/chess_arena.py "$PT 3500 1" fixo.pgn --stockfish /caminho/stockfish
python3 tools/chess_arena.py "$PT" completo.pgn --stockfish /caminho/stockfish --ponder --name "V3 completa"
python3 tools/chess_arena.py "$PT 3500 1" pares.pgn --peer /caminho/motor-v2 --opening "e4 c5 Nf3 d6" --opening "d4 Nf6 c4 e6"
python3 tools/chess_score.py fixo.pgn completo.pgn pares.pgn
```

A opção `--peer` espera um executável que recebe a FEN e as chaves de repetição anteriores separadas por barras verticais e devolve um lance UCI. A arena inverte as cores para cada abertura. A diferença Elo calculada pela proporção de pontos é apenas descritiva, indefinida em placares de 100% ou 0%. Para comparar versões mantenha iguais as condições de tempo, hardware, antecipação e número de buscas.

## Finais de três peças

`dtz.bin` contém distâncias calculadas localmente a partir dos resultados Syzygy de KPvK, KRvK e KQvK, com simetria de cor e coluna. Os arquivos de entrada usados estão em [python-chess, data/syzygy/regular](https://github.com/niklasf/python-chess/tree/master/data/syzygy/regular). A conversão usa arquivos .rtbw. Para validar distâncias e subpromoções com python-chess, inclua também .rtbz, KBvK e KNvK. A consulta na raiz prioriza vitória dentro da regra dos 50 lances, empate e maior resistência em derrota. Posições com direito a roque e outros finais seguem a busca normal.

```sh
python3 tools/chess_syzygy.py /caminho/tabelas /tmp/wdl.bin
cargo run --manifest-path rust/Cargo.toml --release --example chess_dtz -- /tmp/wdl.bin /tmp/dtz.bin
```

## Treino opcional

A compilação inclui `weights-v3.bin`. Para gerar um candidato separado, execute na raiz com Python 3.13, chess 2.0, NumPy e um executável local do Stockfish 19. Os PGNs adicionais são opcionais e podem vir de partidas de treino entre versões. Reserve os confrontos de avaliação para teste.

```sh
python3 tools/train_chess.py /caminho/stockfish /tmp/playtable-candidato.bin treino.pgn
cargo test --offline --locked --manifest-path rust/Cargo.toml --lib --release chess
```

O script gera partidas aleatórias com preferência por capturas e filtra posições para aprender a componente posicional da avaliação estática do Stockfish. A rede compartilha 768 × 16 pesos entre as perspectivas das duas cores e usa 16 pesos de saída. O arquivo contém inteiros de 16 bits em little endian com escala 256. Os testes usam os pesos incorporados ao motor. O treino é independente da execução do jogo.

A métrica do treino compara o erro absoluto médio no último décimo das posições com o erro de usar apenas material. O alvo residual é limitado a dois peões para cada lado. Essa métrica mede aproximação da avaliação estática. Para avaliar força, alterne as cores em cada abertura, mantenha tempo e hardware constantes e registre à parte os testes com antecipação. Compare também os lances em posições idênticas com um orçamento fixo de nós.
