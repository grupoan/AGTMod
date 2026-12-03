AdminGT 2.5.9 — releitura do jogador observado

- Nova opção pública **Reler RPT do jogador em /olhar**, disponível em `/agt config` e habilitada por padrão.
- Ao receber outra denúncia do jogador que já está sendo observado, envia `/olhar ID` novamente para atender o novo RPT.
- Respeita o filtro selecionado: `/agt rpt todos` aceita todas as cores; `/agt rpt cf` ignora as vermelhas.
- Não seleciona outro jogador automaticamente e não repete denúncias antigas sem receber uma nova mensagem.
- Desativar a opção impede também as releituras ainda pendentes. Trocar de alvo, sair do modo espectador ou desconectar o jogador impede uma releitura do alvo anterior.
- O recurso pessoal de armar a leitura da próxima denúncia com `+` continua exclusivo do módulo privado, que não é distribuído nem alterado por esta atualização.
