# AdminGT 3.2.2 — confirmação do /olhar em conexões lentas

Corrige um bloqueio dos atalhos após repetir `/olhar` para o jogador que já estava confirmado. O mod substituía o perfil por dados pendentes e exigia outra resposta do servidor; essa resposta pode demorar ou não ser reenviada quando o alvo continua o mesmo.

A confirmação e os dados carregados agora são preservados para o mesmo jogador. Uma troca de ID ou de nick continua exigindo confirmação do servidor. Sair do modo espectador, desconectar ou reutilizar o ID invalida a confirmação anterior.

Enquanto um novo alvo ainda aguarda confirmação, o chat explica essa espera. A demora não confirma ninguém automaticamente, e atalhos pressionados durante a espera não são executados depois por conta própria.

Atualize por `/agt update` e recarregue. A correção foi reproduzida a partir do log local e verificada com os callbacks e atalhos reais do código, usando APIs de jogo simuladas: atrasos de 20 e 45 segundos, repetição sem novo RPC, troca de alvo, veículo, saída e reutilização de ID. A instalação do GTA não foi alterada; a validação com a conexão real permanece para o teste no jogo.
