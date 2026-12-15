# AdminGT

Agenda semanal e atualizações da **versão normal** do mod de administração para GTA Torcidas / MoonLoader.

Na **3.3.1**, prints e mensagens de voz passam a aceitar Oracle Object Storage pela API. Os links publicos de leitura ficam separados da autorizacao de upload. O cliente preserva a leitura dos arquivos antigos no R2, e o forum aceita os novos links. [Detalhes da migracao 3.3.1](docs/update-3.3.1.md).

Na **3.3.0**, `/agt admins` usa um painel compacto no estilo textdraw: grafite e ciano, abas, ícones de voz e paginação. X controla o cursor; arrastar o cabeçalho salva a posição. As seis abas e as confirmações de áudio continuam usando a API existente. [Detalhes do novo painel 3.3.0](docs/update-3.3.0.md).

Na **3.2.3**, a CBF corrige a verificação de conexão que misturava o relógio do GTA com o do Windows e bloqueava ações compartilhadas. As falhas agora mostram o motivo específico. [Detalhes da correção 3.2.3](docs/update-3.2.3.md).

Na **3.2.2**, repetir `/olhar` para o jogador atual preserva a confirmação já recebida, evitando bloquear os atalhos enquanto a conexão demora ou o servidor não repete o RPC. Trocar de jogador continua exigindo confirmação. [Detalhes da correção 3.2.2](docs/update-3.2.2.md).

Na **3.2.1**, a conexão com a API é migrada automaticamente para um Lua local criado pelo mod. Os admins que já têm uma credencial instalada atualizam por `/agt update`, sem receber outro ZIP e sem precisar de `AdminOnline.ini`. O R2 continua sendo configurado pela Vercel; as chaves não entram na atualização pública. [Detalhes da correção 3.2.1](docs/update-3.2.1.md).

Na **3.2.0**, o menu de admins reúne responsáveis por RPT, segunda opinião, recados e perfis na nuvem. A CBF compartilha partidas por estádio, e o R2 recebe sua configuração pela API ao conectar. [Detalhes da atualização 3.2.0](docs/update-3.2.0.md).

Na **3.1.4**, `/agt admins` mostra uma lista compacta dos admins usando o mod, versoes, modo e voz, alem de confirmacoes do ultimo audio por HTTPS. A API esta em `https://agtmod-api.vercel.app`, implantada na Vercel com Upstash Redis; o codigo fica em [`services/admin-online`](services/admin-online/README.md). Essa funcao requer `config/BulletTrack/AdminOnline.ini`, incluido no pacote privado completo. Quem atualizar pelo comando precisa receber esse INI uma vez; o fluxo de audio existente continua funcionando enquanto o servico nao estiver configurado. [Detalhes da atualizacao](docs/update-3.1.4.md).

Na **3.1.3**, o chat administrativo destaca mencoes ao seu nick e palavras configuradas, com aviso na tela e som opcional. `/agt config` > **Mencoes no @ e torcida** configura apelido, palavras e sigla da torcida. RPTs contra sua propria torcida ficam ocultos do chat, fila, historico e leituras, reconhecendo variantes de prefixo como `[TOMA]`, `TOMA_` e `TOMA]`. Confira a torcida detectada, especialmente se seu nick usa uma tag de cargo. [Detalhes da atualizacao 3.1.3](docs/update-3.1.3.md).

## Filtrar RPTs

`/agt rpt todos` seleciona denúncias vermelhas e de todas as outras cores. `/agt rpt cf` seleciona apenas as que não sejam vermelhas. O vermelho foi capturado do servidor como `0xFF0000AA` e é comparado pelos canais RGB, sem depender da transparência. O mod não precisa supor que todas as outras cores sejam roxas.

O filtro vale para a fila exibida, a tecla de próximo RPT e as extensões locais de leitura. As mensagens originais continuam aparecendo no chat. Os RPTs vermelhos ficam guardados na fila quando o modo CF está ativo e podem ser selecionados ao voltar para todos; para jogadores com denúncias das duas categorias, o modo CF mostra a contagem, o motivo e a ordem das denúncias não vermelhas. `/agt rpt` mostra o modo atual. A escolha é salva no INI, e o padrão é todos. A depuração temporária de cores foi retirada na 2.5.7.

## Configurar teclas (notebooks e numpad)

Em `/agt config`, abra **Teclas e atalhos**. Cada função possui dois botões de tecla. Clique no botão que deseja alterar e pressione a nova tecla; a outra alternativa continua disponível. Esc cancela; Backspace remove somente a tecla daquele botão. O mod recusa teclas já usadas por outra função e salva as escolhas em `MoonLoader/config/BulletTrack/Settings.ini`, seção Keybinds. O botão Restaurar teclas padrão repõe o esquema original.

As duas opções são atalhos alternativos, não uma combinação de teclas. Os padrões com números mantêm teclado normal e numpad. A função de mídia aceita duas alternativas e mantém toque para print e segurar para áudio. Os nomes mostrados no painel e nos avisos acompanham a configuração. O Enter normal e o Enter do numpad são tratados separadamente. Atalhos não executam ações enquanto o chat ou menus de entrada estiverem abertos.

## Menu reduzido e modo tiro

O mod inicia sempre com o modo tiro desabilitado. `/agt` e `/agt config` abrem o menu reduzido; o painel lateral também esconde os dados de disparos e armas. `/agt modotiro` alterna para a interface completa, mostrando ajustes de trajetórias, no-reload e tiros por parede, além dos dados de arma, pente e recarga. Digitar `/agt` retorna ao modo reduzido. Essa escolha controla a apresentação e não altera os módulos de detecção habilitados.

## Usar a agenda

Atualize a instalação normal existente com o ZIP da [última versão](https://github.com/grupoan/AGTMod/releases/latest), copiando o conteúdo para a pasta MoonLoader, e reinicie o GTA. O pacote é uma atualização: mantém as bibliotecas e credenciais da instalação existente.

O painel começa **compacto**, com o CF previsto para o horário atual, o próximo, INÍCIO, FIM e Expandir. Use `/agt cf` para ativar ou soltar o cursor e clicar nos controles. Use **Expandir** para consultar Hoje ou Semana, filtrar CF, X5 e campeonatos e escolher um confronto. `/agt cf expandir` abre diretamente a lista. O painel pode ser arrastado pela barra de título. Feche pelo X ou desative o módulo Agenda CF em `/agt config` para ocultar.

**INÍCIO** usa as equipes e a modalidade selecionadas, envia o `/ad`, captura o print e faz o upload pelo fluxo de eventos já existente. **FIM** encerra apenas o evento aberto correspondente, envia o `/ad` e captura o print final. O TXT semanal continua funcionando; o fórum é atualizado quando a conta estiver vinculada em `/agt forum` e seu módulo estiver ativo. O atalho `/` do numpad continua disponível para eventos manuais.

Na agenda expandida, **Cancelar** descarta o evento aberto selecionado sem enviar AD de fim nem registrar o confronto no TXT ou fórum. Ele exige que a captura do print tenha terminado e também pode ser acionado por `/agt evento cancelar`. Se houver falha ao salvar o cancelamento, o evento continua aberto. Cancelar não apaga o AD de início já enviado nem um print que já foi enviado ao R2.

Os horários seguem **Brasília (UTC−3)**. “Atual” significa horário previsto: a lista não confirma o andamento do confronto no servidor. O mod consulta o GitHub a cada dez minutos, guarda cache local e não repete uma agenda vencida na semana seguinte. Não inicia nem encerra eventos sozinho. Ações exigem conexão, mod e prints de eventos ativos; a agenda permite iniciar confrontos do dia, enquanto FIM depende do evento que você abriu.

## Mensagens de voz

F11: toque para enviar um print; segure para gravar áudio e solte para enviar. A versão 2.5.3 ativa a voz uma vez para todos os usuários que atualizarem, inclusive se o INI antigo estiver com `Voice=false`. Após essa ativação, é possível desativar em `/agt config`, e a escolha passa a ser preservada. Todos os destinatários precisam usar uma versão com mensagens de voz e estar com o módulo ativo. Na 2.5.10, o retorno do próprio áudio foi habilitado novamente para testes: depois do envio, o remetente baixa e confere o WAV pelo endereço público e ouve uma reprodução. A notificação do próprio print continua desativada.

## Atualização automática

Na **3.0.0**, o módulo Atualização automática em `/agt config` verifica a release normal ao entrar no jogo e a cada seis horas. O download usa a função nativa do MoonLoader: não inicia PowerShell, curl ou um executável de instalação para atualizar o mod. Uma barra compacta mostra consulta, percentual, versão e arquivo atual, sem precisar abrir o menu.

Cada versão fica em `MoonLoader/AdminGT/versions/VERSAO/`. O inicializador fixo lê `MoonLoader/config/AdminGT/loader.ini`, com a versão ativa, anterior e a confirmação de inicialização. O INI só muda depois que todos os arquivos foram baixados e verificados. `/agt update` verifica imediatamente; quando uma nova versão estiver pronta, o mesmo comando solicita recarregar o mod. O recarregamento aguarda sair do `/olhar` e terminar eventos, gravações, envios e operações do fórum. A nova versão também será carregada na próxima abertura do GTA.

O inicializador volta à versão anterior se a nova falhar na carga ou na inicialização. Uma tentativa interrompida antes da confirmação será revertida na próxima abertura. As versões preservadas não são removidas automaticamente. Isso não cobre travamentos nativos depois da confirmação de uma inicialização bem-sucedida.

**Transição das versões 2.x:** `/agt update` ainda usa o instalador antigo com PowerShell uma última vez, ao fechar o GTA, para instalar a 3.0.0. Alternativamente, extraia o ZIP de atualização com o GTA fechado. Na primeira abertura, o inicializador prepara a primeira pasta e o INI; a partir daí, as próximas atualizações usam Lua. A barra nova só aparece depois dessa transição.

O atualizador aceita somente arquivos Lua da versão normal publicados em releases de `grupoan/AGTMod`. Configurações, contas do fórum, cookies, chaves R2, logs e vídeos não entram na lista de arquivos atualizáveis. O SHA-256 verifica a integridade do download; a origem de confiança é este repositório. A variante é separada e não participa deste canal.

O código de versões, o INI do inicializador e os downloads 3.x ficam no MoonLoader. O cache da agenda e as sessões do fórum continuam em `%LOCALAPPDATA%\AdminGT\Agenda` e `Forum`. Configurações e credenciais existentes continuam compartilhadas. O código usa LuaJIT x86; os outros recursos de mídia e fórum continuam usando o curl já existente no Windows. Não exige servidor Node ou token GitHub nos computadores dos administradores.

## Publicar a agenda da próxima semana

1. Copie os confrontos do tópico oficial para um arquivo UTF-8 com cabeçalhos SEGUNDA-FEIRA, TERÇA-FEIRA etc. e as linhas `20:30 - JGT x FJY | CF Global - 9ª Rodada`. Use `VAGO` para dia sem jogos. Há um exemplo em `data/agenda-2026-11-30.txt`.
2. Execute `python tools/import_agenda.py data/sua-agenda.txt --monday AAAA-MM-DD --source "LINK_DO_TOPICO"`. A data deve ser a segunda-feira. O conversor recusa linhas inválidas e duplicadas.
3. Revise `data/agenda.json` e envie o commit para `main`. Todos os administradores recebem a nova agenda sem atualizar o mod. A conversão e a publicação da nova semana são tarefas do mantenedor; o mod não faz login no fórum para buscar calendários.

## Publicar uma versão do mod

Atualize a versão e o número em `mod/AdminGT/core.lua` e `mod/lib/BulletTrack/github_source.lua`, e escreva `docs/update-VERSAO.md`. `mod/AdminGT.lua` é o modelo do inicializador; use o arquivo gerado na release para instalar, pois o montador incorpora o primeiro núcleo e seu manifesto. Execute `python tools/build_release.py` para montar e revisar os dois canais: `update-normal.json` (transição 2.x, 26 arquivos compatíveis) e `update-lua.json` (núcleo e bibliotecas versionadas, protocolo 1). O ZIP manual contém o inicializador gerado e as bibliotecas da primeira versão. Faça commit/push antes de publicar com o GitHub CLI ou `./tools/publish_release.ps1`. Não inclua a pasta pessoal de configuração no repositório.

## Validação

A versão 2.5.0 foi verificada com a agenda pública de 30/11 a 04/12/2026 (31 eventos), testes de horário, seleção e interface, chamadas de AD/prints/TXT/fórum com APIs de jogo simuladas e instalador real em pasta isolada. SHA-256, persistência e sintaxe foram testados no LuaJIT x86 do GTA. A aparência e a interação dentro do GTA precisam de validação pelo administrador no jogo.

Créditos do script base: Dima_Fax. Integrações e manutenção: projeto AdminGT.


## Extensões locais

**Reler RPT do jogador em /olhar** é uma opção pública de `/agt config`, habilitada por padrão. Quando chega uma nova denúncia do jogador que já está sendo observado, o mod envia `/olhar ID` novamente. Ela respeita `/agt rpt todos` e `/agt rpt cf`, exige que o modo espectador esteja confirmado e não troca automaticamente para outro jogador. Desativar essa opção também impede releituras que ainda estavam pendentes.

O código público não contém a implementação das funções pessoais. A presença de um módulo local compatível disponibiliza sua opção; sem esse arquivo, a opção e seus atalhos ficam desativados, inclusive quando um INI antigo os habilitava. O pacote e o atualizador não distribuem nem substituem esse arquivo. O histórico de RPTs e a tecla * para selecionar uma denúncia manualmente funcionam no pacote público.

O módulo local é ignorado pelo Git e é recusado pelo montador de releases. A versão 2.5.2 foi testada com e sem o módulo, incluindo configurações antigas e preservação da leitura manual.


## Arbitragem CBF e cursor compartilhado (3.1.0)

Use `/agt modo cbf` para o painel de arbitragem e `/agt modo admin` para voltar. Numpad 0 define os nomes reais das torcidas; 1 dá advertência, 2/3 controlam a bola, 4/5 enviam PI, 6/7 aplicam amarelo/vermelho e 8/9 registram gols. As duas teclas de cada função podem ser alteradas no menu, separadamente por modo. Cartões e gols pedem o ID e mostram confirmação antes do envio.

Dois amarelos ou vermelho anunciam a expulsão e enviam `/spawn ID jogador expulso`, com espaçamento entre os comandos e nova conferência do nick. O botão LOG mostra os registros diários em `%LOCALAPPDATA%\AdminGT\CBF`, junto da partida salva. Filas de expulsão interrompidas precisam de retomada explícita após conferir o servidor. `/agt cf` mostra/oculta a agenda; X permite clicar e arrastar tanto a agenda quanto a HUD principal.

Detalhes e atalhos: [atualização 3.1.0](docs/update-3.1.0.md).

Na 3.1.1, o botao **Encerrar jogo** (ou `/agt cbf encerrar`) confirma e anuncia o placar final, preserva o resultado e os cartoes no LOG e marca a partida como encerrada. Definir os times inicia outra partida. Expulsoes pendentes devem ser concluidas ou canceladas antes de encerrar.

Na 3.1.2, o encerramento envia um resumo automatico no /asaycbf: gols, autores registrados, cartoes, advertencias e expulsos. Os comandos completos respeitam 127 caracteres e um intervalo minimo de 2 segundos. Estatisticas ficam salvas por partida; /agt cbf resumo solicita retomada ou reenvio com confirmacao. O painel permite cancelar o restante. [Detalhes da atualizacao 3.1.2](docs/update-3.1.2.md).

## Equipe conectada e CBF compartilhada (3.2.0)

`/agt admins` reúne a lista de admins, responsáveis por RPT, segunda opinião, recados com confirmação de leitura, perfis de configuração e partidas CBF por estádio. Atalhos de comando: `/agt equipe`, `/agt ajuda`, `/agt recados` e `/agt perfis`. A reserva de RPT considera o denunciado e mantém o bloqueio da própria torcida. Perfis usam um código individual para vincular computadores e não incluem credenciais nem módulos privados.

O R2 é configurado pela API ao conectar, a partir das cinco variáveis `R2_*` da Vercel. A 3.2.1 migra automaticamente as credenciais antigas para a conexão Lua, dispensando um INI separado e novos ZIPs para os admins já configurados. Redis permanece exclusivo da API. A CBF sincroniza placar, cartões e estatísticas com revisão atômica; somente o autor executa comandos no jogo. [Funcionamento da equipe na 3.2.0](docs/update-3.2.0.md) e [migração da conexão na 3.2.1](docs/update-3.2.1.md).
