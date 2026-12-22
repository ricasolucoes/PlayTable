# Política de Privacidade — PlayTable

**Última atualização em 22 de dezembro de 2026**
**Desenvolvedor / Organização:** [Rica Soluções](https://github.com/ricasolucoes)  
**Repositório:** [https://github.com/ricasolucoes/PlayTable](https://github.com/ricasolucoes/PlayTable)

---

## 1. Visão Geral e Princípios Fundamentais

O **PlayTable** é um aplicativo de jogos de tabuleiro e cartas tradicional, gratuito, de código aberto (*open source*, sob licença MIT) e desenvolvido com a filosofia **Offline First** e **Privacidade por Padrão** (*Privacy by Design*).

Nossos compromissos fundamentais:
* **Zero Anúncios:** Não exibimos nenhum tipo de publicidade (banners, vídeos recompensados ou intersticiais).
* **Zero Rastreamento / ID de Publicidade:** O aplicativo **não coleta e não utiliza o ID de Publicidade do Google (Advertising ID / AD_ID)** nem qualquer outro identificador para fins de rastreamento ou marketing.
* **Sem Cadastro Obrigatório:** Não solicitamos nome, e-mail, telefone ou documentos pessoais.
* **Armazenamento local por padrão.** Os jogos clássicos funcionam offline. A carteira do simulador de cassino sincroniza com o servidor quando você usa o módulo, conforme a seção 2.3.

---

## 2. Dados Coletados e Finalidade

### 2.1 Dados Pessoais
O PlayTable dispensa nome, e-mail, telefone e documentos. Para reconhecer a carteira do simulador, o serviço usa um identificador exclusivo da instalação.

### 2.2 Dados de Jogo e Preferências (Armazenamento Local)
O aparelho guarda as seguintes informações em `user://config.save`:
* Preferências de volume e efeitos sonoros;
* Seleção de idioma da interface;
* Estatísticas locais de vitórias, derrotas e recordes nos 22 jogos.

Backups do sistema operacional e os serviços opcionais descritos abaixo podem sincronizar dados de jogo.

### 2.3 Carteira virtual e mesas online

Ao abrir o cassino com o aviso do simulador aceito, o aplicativo usa uma credencial gerada a partir da chave aleatória da carteira local. A chave permanece no aparelho. A instalação é reconhecida sem usar o identificador de publicidade ou o número de série do dispositivo.

O aplicativo envia por HTTPS os resultados dos jogos clássicos necessários para calcular moedas, incluindo pontuações, fases, recordes, conquistas e objetivos premiados. Também envia a data e a versão do aceite e, na primeira sincronização, o histórico da carteira. O servidor da Rica Soluções mantém esses registros, as movimentações de moedas virtuais e as seleções e resultados do simulador para conferir o saldo, evitar duplicações e sincronizar as mesas. O simulador online requer internet. Apagar os dados do aplicativo pode impedir o acesso à carteira anterior.

### 2.4 Amigos (opcional)

O recurso Amigos só cria uma conta quando você toca em **Ativar amigos**. O servidor da Rica Soluções guarda:
* um identificador e um código de amigo gerados por ele;
* um nome sorteado, que você não digita, e o avatar escolhido no aplicativo;
* o resumo criptográfico do segredo que identifica este aparelho;
* seus amigos, pedidos e bloqueios, com as datas.

Enquanto o aplicativo está aberto, seus amigos veem que você está online e qual jogo está jogando. Essa informação e os convites ficam só na memória do servidor e somem em até dois minutos. O apelido do perfil não é enviado. Não há mensagens, texto livre nem busca por nome: a amizade exige trocar um código.

Em **Perfil › Amigos › Apagar conta**, a conta, as amizades, os pedidos e os bloqueios são apagados do servidor na hora. As cópias de segurança podem conservá-los por mais algum tempo.

---

## 3. Serviços Opcionais de Terceiros

### 3.1 Google Play Games (somente Android)

Os builds Android podem integrar opcionalmente o **Google Play Games Services
(PGS v2)**, fornecido pela Google LLC:
* **Finalidade:** permitir conquistas, placares e sincronização opcional do progresso.
* **Tratamento de dados:** dados vinculados à conta Play Games são tratados pela
  infraestrutura da Google conforme a [Política de Privacidade da Google](https://policies.google.com/privacy).
* **Uso offline:** os jogos clássicos funcionam sem conexão e sem login. O build iOS
  submetido à Apple não usa PGS e não exige Game Center ou outra conta.

### 3.2 Multiplayer opcional do PlayTable

O modo local usa a rede Wi-Fi entre dois aparelhos e não envia dados a um
serviço externo. Os três jogos de rede também podem usar opcionalmente o
RicaGames (`https://games.ricasolucoes.com.br/api/v1`) para criar/entrar em uma
sala temporária e o WebSocket retornado para retransmitir jogadas. O serviço
recebe apenas o código da sala e os dados técnicos necessários à partida; não há
publicidade nem conteúdo publicado pelo jogador, e jogar em sala não exige conta.
O modo solo e o multiplayer local continuam funcionando quando esse serviço
está indisponível.

---

## 4. Privacidade de Crianças (COPPA e Política para Famílias da Google Play)

O PlayTable é adequado para todas as faixas etárias, incluindo crianças e famílias:
* Os jogos funcionam sem conta e sem dado pessoal. O recurso Amigos é opcional e guarda só os itens da seção 2.4;
* Recomendamos que responsáveis decidam se crianças podem ativar Amigos;
* Não há compras no app (*In-App Purchases*);
* Não há anúncios direcionados ou comportamentais;
* Não há bate-papo, fóruns nem texto livre entre jogadores. Quem tem Amigos ativo pode bloquear qualquer pessoa da lista.

---

## 5. Permissões Solicitadas

O PlayTable requer apenas as permissões estritamente necessárias para a execução do motor gráfico (Godot Engine) no Android. Não solicitamos permissões invasivas como:
* ❌ Localização (GPS);
* ❌ Câmera ou Microfone;
* ❌ Contatos, Agenda ou SMS;
* ❌ ID de Publicidade (`AD_ID` explicitamente desativado).

---

## 6. Alterações nesta Política de Privacidade

Podemos atualizar esta Política de Privacidade periodicamente para refletir melhorias no aplicativo ou novos requisitos legais/plataformas. A versão mais recente estará sempre disponível publicamente neste repositório.

---

## 7. Contato e Dúvidas

Em caso de dúvidas, sugestões ou solicitações relacionadas a esta Política de Privacidade ou ao aplicativo PlayTable, entre em contato através dos nossos canais oficiais:

* **GitHub:** [https://github.com/ricasolucoes/PlayTable/issues](https://github.com/ricasolucoes/PlayTable/issues)
* **Organização:** [https://github.com/ricasolucoes](https://github.com/ricasolucoes)

---

# Privacy Policy — PlayTable (English Version)

**Last updated on December 22, 2026**
**Developer / Organization:** [Rica Soluções](https://github.com/ricasolucoes)  
**Repository:** [https://github.com/ricasolucoes/PlayTable](https://github.com/ricasolucoes/PlayTable)

### 1. Core Principles
PlayTable is a free, open-source (MIT licensed), offline-first board and card games collection designed with strict Privacy by Design principles.
* **No Ads:** Zero third-party advertisements.
* **No Advertising ID:** We do not collect, request, or use Google's Advertising ID (`AD_ID`).
* **No mandatory account.** We do not require names, email addresses, phone numbers or identity documents.
* **Local storage by default.** Classic games work offline. The casino simulator syncs its virtual wallet when you use the module.

### 1.1 Virtual wallet and online tables

When you open the casino after accepting the simulator notice, the app uses a credential derived from a random key in the local wallet. The key stays on your device. The service identifies each installation without using advertising IDs or device serial numbers.

Over HTTPS, the app sends classic game results needed to calculate rewards, including scores, levels, records, achievements and completed objectives. It also sends the notice version and acceptance time and, during the first sync, the wallet history. The Rica Soluções server keeps these records, virtual coin transactions, simulator selections and results to reconcile balances, prevent duplicates and synchronize the tables. The online simulator requires an internet connection. Clearing app data may prevent access to your previous wallet.

### 1.2 Friends (optional)

Friends creates an account only when you tap **Turn on friends**. The Rica Soluções server stores a generated identifier and friend code, a randomly assigned name, your chosen avatar, a cryptographic hash of this device's secret, and your friends, requests and blocks with their dates. While the app is open, your friends can see that you are online and which game you are playing. That status and room invites stay in server memory only and expire within two minutes. Your profile nickname is not sent. There is no messaging, free text or name search: adding a friend requires exchanging a code.

**Profile › Friends › Delete account** immediately removes the account, friendships, requests and blocks from the server. Backups may retain them for some time.

### 2. Third-Party Services
Android builds may optionally integrate with **Google Play Games Services (PGS v2)** for achievements, leaderboards, and cloud progress, governed by [Google's Privacy Policy](https://policies.google.com/privacy). The iOS build does not require Game Center or any account. The optional PlayTable multiplayer relay uses the RicaGames service at `https://games.ricasolucoes.com.br/api/v1` for temporary room setup and live match relay. Classic games remain available offline without signing in.

### 3. Children's Privacy (COPPA)
Games work without an account or personal data. Friends is optional, stores only the items in section 1.2, and lets you block anyone on your list. We recommend that a parent or guardian decide whether a child may turn it on. We do not knowingly collect names, email addresses or other contact details from children. It is family-safe, ad-free, and contains no in-app purchases.

### 4. Contact
For any questions regarding this policy, please open an issue at [https://github.com/ricasolucoes/PlayTable/issues](https://github.com/ricasolucoes/PlayTable/issues).
