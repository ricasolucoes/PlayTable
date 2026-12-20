# Identificação por instalação no PlayTable

A distribuição móvel usa a extensão nativa e o serviço HTTPS de jogos da Rica Soluções. O acesso às mesas dispensa cadastro e configuração. Permanecem o desbloqueio pelas partidas clássicas e o aceite do aviso do simulador. As moedas PT só existem dentro do jogo.

## O que fica no aparelho

A carteira continua no diretório original com sufixo `.wallet`. Sua chave aleatória gera uma credencial exclusiva para a comunicação com o servidor. O aplicativo não envia a chave do diário e não usa identificadores de hardware, publicidade, Play Games ou conta Apple.

O arquivo `online` contém o último estado confirmado e uma assinatura local. As recompensas dos clássicos que ainda aguardam envio entram no saldo exibido uma vez. A revisão utilizada para movimentações vem do servidor. Uma falha de integridade interrompe a abertura da carteira. Preserve os arquivos originais ao investigar.

Uma atualização que mantém os dados do aplicativo mantém a instalação. Apagar esses dados ou reinstalar sem restaurar a chave pode criar outra identidade. O placar da nuvem não recupera o saldo.

## Primeira sincronização

Ao abrir o cassino com o aviso aceito, o aplicativo envia a atividade registrada no diário em lotes de até 16 eventos. Isso inclui os resultados dos clássicos necessários para calcular recompensas, as conquistas e os objetivos premiados, a versão e a data do aceite, as seleções e os resultados anteriores do simulador. O servidor guarda o histórico da carteira por instalação para reconciliar as operações.

O servidor recalcula os valores com os motores correspondentes, confere o resumo final com centésimos e só então ativa o perfil. Uma interrupção durante o envio permite retomar da revisão já gravada. Repetir a solicitação de ativação de um perfil existente devolve seu estado atual. Uma divergência mantém a carteira original e impede a ativação de um saldo parcial.

Depois da ativação, o servidor aceita novas recompensas de clássicos em ordem e controla as movimentações do simulador. As mesas da Roleta Americana e de Dragão x Tigre usam o relógio compartilhado. Na mesa online de Dragão x Tigre, as cartas chegam com o verso para cima entre os segundos 12 e 14. Elas ficam três segundos em repouso com as apostas abertas. No segundo 17, o servidor encerra as edições e registra o par. O cliente vira as cartas no lugar e apresenta o resultado no segundo 20.

## Operação e limites

- A sincronização usa `POST /api/v1/casino/sync` com o esquema de autenticação `Installation`. Preserve o cabeçalho de autorização no proxy e mantenha credenciais fora dos logs. O acesso administrativo permanece separado.
- As instalações usam diretórios `profiles/i-…`. Durante a importação o prefixo é `pending-i-…`. O serviço requer um único escritor por diretório de estado. Mantenha os diários das mesas e das carteiras juntos nos backups.
- O servidor mantém compatibilidade com os perfis técnicos de `devices.json`. O aplicativo distribuído não precisa de variáveis de ambiente. O editor mantém o perfil local e admite um servidor de teste em loopback.
- A conferência do histórico atesta consistência matemática. A autenticidade de uma partida offline em um cliente modificado não pode ser garantida. As credenciais são individuais e o servidor decide os resultados novos.
- A suíte Rust exercita a importação interrompida, o saldo fracionado, a adulteração de recibos, a retomada de mesas e o isolamento dos perfis. O teste `tests/run_casino_network.py` reúne três instalações automáticas e três perfis legados na mesma mesa de cada jogo, em loopback.
