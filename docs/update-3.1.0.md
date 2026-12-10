O AdminGT agora tem dois modos de trabalho: `/agt modo admin` e `/agt modo cbf`. A escolha fica salva no computador. No modo CBF, a mesma HUD apresenta os nomes das torcidas, o placar e os controles da arbitragem.

Defina os nomes ou siglas de Torcida A e Torcida B em **Editar times** ou Numpad 0. Eles são usados no painel, nos comandos, nos anúncios e nos logs. Uma nova partida começa em 0 x 0 e reinicia os cartões. O estádio pode ser LS, SF ou LV.

Atalhos padrão da CBF, todos configuráveis com duas alternativas em `/agt config`:

| Numpad / número | Função |
| --- | --- |
| 0 | Definir as torcidas |
| 1 | Advertência por ID: `/cb ADVERTENCIA NICK` |
| 2 / 3 | `/bola ESTADIO aqui` / `/bola ESTADIO meio` |
| 4 / 5 | `/cb PI NOME_DA_TORCIDA` para A / B |
| 6 / 7 | Cartão amarelo / vermelho; escolher time e informar ID |
| 8 / 9 | Gol para A / B; informar ID do autor |

Cartões e gols mostram a confirmação com o nick obtido pelo ID antes do envio. O gol soma +1 ao time escolhido e anuncia, por exemplo, `/asaycbf GOL Jogador - TOR. PLACAR TOR [2]X[1] JGT`. **Corrigir placar** ajusta os números locais sem anunciar outro gol.

Dois amarelos na mesma partida ou vermelho direto anunciam a expulsão e enviam `/spawn ID jogador expulso`. Os comandos são espaçados, e o nick é conferido novamente antes de usar o ID. A contagem é por nick e partida, preservada na partida salva. Se houver falha ou reinício durante uma expulsão, os comandos pendentes ficam pausados para conferência no LOG e retomada explícita; não há reenvio automático da punição.

O botão **LOG** ou `/agt cbf log` abre os registros. Arquivos diários e a partida local ficam em `%LOCALAPPDATA%\AdminGT\CBF`. “Enviado” registra o envio local, e o retorno do servidor ainda deve ser conferido.

`/agt cf` agora mostra/oculta o painel da agenda. **X** habilita o cursor dos dois painéis: arraste seus cabeçalhos para reposicionar. As posições compacta e expandida da agenda ficam salvas separadamente. A atualização preserva as mensagens locais de diagnóstico da sincronização da agenda.

Os atalhos dos modos Admin e CBF têm contextos separados: os números podem ser usados em ambos, sem executar punições administrativas no modo CBF. A troca de modo espera soltar as teclas. A extensão pessoal de observação continua opcional e não é distribuída.

Validação: regras e comandos com servidor simulado, falhas de gravação/envio, troca de dono do ID, reinício com expulsão pendente, cursor compartilhado, atalhos por modo, limites do layout e sintaxe no LuaJIT x86. A interação e a aceitação dos comandos pelo servidor aguardam o teste dentro do GTA.
