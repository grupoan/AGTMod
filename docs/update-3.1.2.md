Ao encerrar uma partida CBF, o anúncio do placar final é seguido automaticamente pelo resumo no `/asaycbf`.

- Intervalo mínimo de **2 segundos** entre mensagens, incluindo a espera após o anúncio de encerramento.
- Cada comando completo tem no máximo **127 caracteres em CP1252**, contando `/asaycbf `. Listas longas são divididas entre mensagens.
- Totais de gols, amarelos, vermelhos, advertências e expulsões; detalhes por jogador e torcida quando identificados pelo mod. Os gols totais seguem o placar final, inclusive suas correções manuais.
- Dois amarelos contam como dois cartões amarelos e uma expulsão; vermelho direto também conta como expulsão. Nicks mantêm sua grafia original.
- As estatísticas ficam salvas por partida. Jogos iniciados em versões anteriores recuperam seus registros do LOG, incluindo a troca de dia; registros incompletos são identificados como parciais.

O painel informa o envio e permite cancelar as mensagens restantes. Se ocorrer falha, troca de modo ou reinício durante o resumo, ele fica pausado: confira a última mensagem no chat/LOG e use **Retomar resumo** ou `/agt cbf resumo`. Depois de concluído, esse comando solicita confirmação para reenviar o resumo completo. Iniciar uma nova partida interrompe o resumo anterior.

Cada mensagem passa pelo LOG antes do envio. Resumos excepcionalmente grandes limitam a quantidade de mensagens e apontam os detalhes restantes no LOG. As mensagens confirmam somente o envio local; a aceitação continua dependendo do servidor.
