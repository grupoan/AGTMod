# AdminGT 3.1.3

## Mencoes no chat administrativo

- Mensagens do `@` que citam seu nick completo ou palavras configuradas recebem destaque amarelo no chat e um aviso de seis segundos na tela.
- O modulo vem habilitado. Em `/agt config`, use **Mencoes no @ e torcida** para definir um apelido adicional, editar as palavras separadas por `;` e ativar/desativar o som.
- As palavras iniciais sao `ajuda; urgente; cf`. A busca ignora maiusculas/minusculas, procura palavras completas e verifica somente o corpo da mensagem.
- Suas proprias mensagens e envelopes de prints/audios do AdminGT nao geram alertas. O som respeita um intervalo de cinco segundos; outras mencoes continuam destacadas.
- O aviso nao captura o cursor, expira automaticamente e fica oculto durante prints de eventos e compartilhamento.

## Bloqueio de RPT da propria torcida

- O mod identifica a torcida pelo prefixo do seu nick e oculta RPTs contra jogadores dessa torcida, independentemente da cor e de `/agt rpt todos` ou `/agt rpt cf`.
- Reconhece variantes como `[TOMA]China`, `TOMA_china`, `TOMA].China`, `[TOMA_China`, `TOMA]China`, `TOMA.China` e `T.O.M.A]China`, sem confundir `TOMA` com `TOMATE`.
- O bloqueio considera o denunciado, nao quem enviou a denuncia. Por exemplo, sendo TOMA, um RPT de `[TOCV]Ricardo` contra `[TOMA]China` fica oculto.
- RPTs bloqueados nao entram na fila, na tecla de proximo RPT, no historico, na releitura do alvo atual nem na extensao pessoal de leitura automatica. O envio de `/olhar` originado de RPT confere novamente a torcida do nick atual do alvo.
- Em `/agt config` > **Mencoes no @ e torcida**, confira **Torcida detectada**. Se seu nick usar uma tag de cargo ou nao identificar a torcida, preencha a sigla correta. Deixar vazio restaura a deteccao automatica. Sem prefixo reconhecivel e sem sigla configurada, o mod nao adivinha a torcida.
- Esse filtro e local ao AdminGT. Nao altera os RPTs dos demais administradores nem substitui as regras e permissoes do servidor.

## Atualizacao e validacao

Use `/agt update` para baixar a versao e, quando estiver pronta, solicite o recarregamento pelo mesmo comando. Configuracoes, credenciais e extensoes pessoais sao preservadas. Nenhuma nova biblioteca e necessaria.

Testes em LuaJIT verificaram as variacoes de torcida, filtros de cor, supressao no chat, fila e extensao, palavras completas, mensagens proprias, avisos e intervalo entre sons. A aparencia e o som precisam ser conferidos no GTA; os testes de jogo usam APIs simuladas.
