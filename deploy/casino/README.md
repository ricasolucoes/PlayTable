# Serviço de cassino

Aplique os arquivos somente no host que termina o HTTPS e executa o
`playtable-casino.service` em `127.0.0.1:8076`. Preserve o arquivo de ambiente,
o diretório de estado e o limite de memória da unidade existente.

* Instale `nginx-upstream.conf` em `/etc/nginx/conf.d/00-playtable-casino.conf`
  no contexto HTTP, antes do virtual host de jogos.
* Instale `nginx-sync.conf` em `/etc/nginx/snippets/playtable-casino.conf`,
  incluído uma única vez no servidor HTTPS. Mantenha a zona existente
  `playtable_sync` de 40 requisições por segundo por IP.
* Instale `resources.conf` como
  `/etc/systemd/system/playtable-casino.service.d/30-resources.conf`.
  Os pesos são relativos e a proteção de 8 MiB é flexível.

Guarde os arquivos anteriores e confirme que as mesas estão vazias antes
de trocar o binário. As mesas do Blefe ficam em memória. Confira também as
métricas privadas de ocupação do Blefe. Execute `nginx -t` antes de recarregar
o proxy e `systemctl daemon-reload` para atualizar a unidade. Reinicie somente
o cassino quando houver mudança de executável.

O proxy reutiliza até 16 conexões ociosas por worker. O limite de conexão
é de quatro segundos e a leitura tem seis segundos de tolerância sem tráfego.
A versão da jogada é controlada pelo cliente e pelo servidor da mesa. O proxy
não repete POSTs por conta própria.

Valide a nova versão com o hash de `/proc/<PID>/exe`, as métricas privadas
e uma partida. Um pedido de sincronização válido sem credencial deve retornar
401. O endereço público de métricas deve retornar 404. Confira erros de
conexão no log do proxy sem registrar cabeçalhos ou corpos de requisição.

Para reverter, restaure os arquivos anteriores, retire os novos arquivos que
não existiam antes e confira novamente a configuração do Nginx. Recarregue
o proxy, recarregue a unidade e retome o binário anterior com as mesas vazias.
