# AdminGT 3.2.0 — equipe conectada e CBF sincronizada

O `/agt admins` agora reúne **Admins, RPTs, Ajuda, Recados, Perfis e CBF** na mesma janela.

- **RPT com responsável:** `*` solicita o RPT livre mais recente e confirma a reserva pela API antes do `/olhar`. Os outros admins veem o responsável. Na aba RPTs, o responsável pode concluir ou liberar o atendimento. A reserva expira após dois minutos sem sincronização. O filtro de cor e o bloqueio de denúncias contra a própria torcida continuam valendo.
- **Segunda opinião:** `/agt ajuda` permite selecionar o jogador observado, escrever o motivo e pedir acompanhamento. Outro admin aceita e observa o mesmo jogador, sem mensagens extras no `@`.
- **Recados internos:** `/agt recados` publica avisos da equipe, com notificação no HUD e confirmação de leitura. O autor pode encerrar o recado.
- **Perfis na nuvem:** `/agt perfis` salva teclas, módulos públicos e posições dos painéis. Salve perfis separados para PC e notebook; use o código individual de vínculo para acessar seus perfis em outro computador. A restauração pede confirmação e aguarda o mod estar livre de operações. Credenciais, sessões do fórum, logs e o módulo privado AutoOlhar ficam fora dos perfis.
- **R2 pela API:** ao conectar, o mod busca os cinco dados do armazenamento nas variáveis de ambiente da Vercel. As credenciais ficam na memória da sessão e são passadas ao curl pela entrada padrão. Os novos pacotes dispensam `R2Credentials.curl` e `R2Prints.ini`.
- **CBF compartilhada:** admins no modo CBF acompanham a mesma partida por estádio LS, SF ou LV: torcidas, placar, cartões, estatísticas e encerramento. Cada alteração depende da revisão atual da API; se dois árbitros alterarem o mesmo estado, o segundo precisa conferir o placar atualizado e repetir a ação. Somente o autor envia os comandos no GTA. Receber a atualização de outro árbitro não repete anúncios ou expulsões.

Para uma partida antiga que ainda está somente no computador, abra a aba CBF e use **Compartilhar partida local**. Para entrar em uma partida já compartilhada, selecione o estádio ou **Acompanhar**. O modo CBF exige contato recente com a API para alterar a partida. Uma falha de envio local tenta desfazer sua própria alteração sem sobrescrever ações posteriores de outro árbitro; situações incertas aparecem no status e precisam de conferência no LOG e no jogo.

Comandos diretos: `/agt equipe`, `/agt ajuda`, `/agt recados` e `/agt perfis`. As funções dependem do módulo **Admins online e equipe** e do `AdminOnline.ini` do pacote privado. Sem a API, a leitura manual de RPT conserva o funcionamento local, sem garantia de reserva compartilhada.

## Atualização e instalação

Use `/agt update`. O atualizador mantém o protocolo Lua existente e as 26 entradas permitidas, preservando configurações e a extensão pessoal. O ZIP completo dos admins é distribuído separadamente: inclui a chave compartilhada da API, mas nenhuma variável do Redis nem implementação privada do AutoOlhar. Quem atualiza pelo comando precisa já ter o `AdminOnline.ini` fornecido pelo mantenedor.

## Validação

Testes locais verificaram o cliente Lua, perfis, isolamento das filas CBF, conflitos e regressões de atalhos, HUD, fórum e inicializador. A API publicada com Redis real passou pelos fluxos de recados, ajuda, reserva concorrente de RPT, perfis individuais, cartões e placar concorrente. Dois clientes LuaJIT também foram testados pelo transporte nativo; o R2 recebeu e serviu um áudio isolado sem arquivo local de credenciais. Os dados desses testes foram removidos. A aparência e a operação entre jogadores reais ainda precisam de validação no GTA.
