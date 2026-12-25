# Publicar as salas online

O serviço `rust/rooms` guarda as salas na memória. Não usa banco, Redis nem disco, e não depende do RicaGames. Fica na máquina de `games.ricasolucoes.com.br`. As salas v1 e o relay foram desligados em 2026-12-24.

## Compilar

Para o Linux x86-64 do servidor, a partir do macOS com `cargo-zigbuild`, ou na própria arquitetura:

```sh
cargo test --manifest-path rust/rooms/Cargo.toml --locked
cargo zigbuild --manifest-path rust/rooms/Cargo.toml --locked --release --target x86_64-unknown-linux-gnu.2.31
shasum -a 256 rust/rooms/target/x86_64-unknown-linux-gnu/release/playtable-rooms
```

O sufixo `.2.31` fixa a glibc mínima, para o executável abrir em um servidor mais antigo que a máquina de compilação. Confira com `ldd --version` no servidor.

## Instalar

1. Copie o executável para `/usr/local/bin/playtable-rooms`, root:root, 0755. Guarde o anterior, se houver.
2. Copie `playtable-rooms.service` para `/etc/systemd/system/`, rode `systemd-analyze verify` nele, `systemctl daemon-reload` e `systemctl enable --now playtable-rooms`.
3. Confira na máquina: `curl -s http://127.0.0.1:8092/health`.
4. Copie `nginx-http.conf` para `/etc/nginx/conf.d/00-playtable-rooms.conf`, `nginx-cloudflare.conf` e `nginx-locations.conf` para `/etc/nginx/snippets/playtable-rooms-cloudflare.conf` e `playtable-rooms.conf`, e inclua o segundo no `server` HTTPS, antes do `location /`. Rode `nginx -t` e recarregue.
5. Confira de fora: `curl -s 'https://games.ricasolucoes.com.br/api/v2/rooms?game=damas'` devolve `{"rooms":[]}`, e `/health` não responde pelo endereço público.
6. Jogue uma partida entre dois aparelhos em redes diferentes, uma delas no 4G, e tire um deles do ar por alguns segundos.

### Endereço do jogador atrás do Cloudflare

Os limites por endereço dependem de `X-Real-IP` trazer o jogador, e não a borda do Cloudflare. `nginx-cloudflare.conf` cuida disso só nos caminhos das salas. As faixas mudam raramente; confira a lista oficial quando atualizar o serviço.

## Atualizar

Reiniciar encerra as partidas em andamento. Os aparelhos recebem o código 1012, tentam voltar e, como a sala não existe mais, mostram que a conexão se perdeu. Veja `playing` no `/health` e escolha um horário vazio.

Mudança de contrato ou de regra de jogo aumenta `PROTOCOL` em `core/net/RoomWire.gd` e em `rust/rooms/src/wire.rs`. Mantenha `OLDEST_PROTOCOL` na versão que ainda está nas lojas; o que for mais antigo recebe `version` e avisa que os aparelhos precisam da mesma versão.

## Reverter

Retire os dois `location`, recarregue o Nginx e pare a unidade. O aplicativo mostra "Servidor online indisponível", e a rede local segue funcionando.
