AdminGT 2.5.7 — filtro dos RPTs e cancelamento de evento

- `/agt rpt todos`: seleciona RPTs vermelhos e de todas as outras cores.
- `/agt rpt cf`: seleciona somente RPTs cuja cor não seja a vermelha capturada do servidor (`0xFF0000AA`, comparando RGB sem depender da transparência).
- O filtro vale para a fila, o atalho de próximo RPT e os recursos de leitura de extensões locais. As mensagens originais continuam no chat.
- A fila guarda os RPTs excluídos da seleção para permitir voltar ao modo todos. Quando o mesmo jogador tem RPTs dos dois tipos, CF usa os dados e a contagem das denúncias não vermelhas.
- O modo escolhido é salvo no INI e exibido no painel. O padrão inicial é todos.
- Removidos o comando e o código da depuração temporária de cores; o log já criado permanece no computador.
- Novo botão Cancelar na agenda expandida. Ele descarta o evento aberto selecionado, sem enviar AD de fim, sem registrar o confronto no TXT e sem publicar no fórum.
- Cancelar fica indisponível durante a captura do print, para outro confronto ou quando não existe evento aberto. O mesmo comportamento está disponível em `/agt evento cancelar`.

O cancelamento não desfaz o AD de início já enviado nem remove do R2 um print que já foi enviado.
