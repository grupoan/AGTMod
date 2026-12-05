AdminGT 3.0.1 — HUD adaptado para telas menores

- Corrigida a coluna de atalhos que ocupava a largura do painel e deixava as descrições cortadas.
- No HUD, nomes de teclas ficam mais curtos, como `Del`, `Num1` e `NumEnter`. A configuração continua mostrando os nomes completos e as duas alternativas permanecem funcionando.
- A largura do painel considera as duas colunas, e as descrições dos atalhos quebram em linhas quando necessário.
- O painel respeita a altura disponível. Quando não há espaço para listar os atalhos, mostra como acessá-los em `/agt config`.
- O HUD mostra até seis jogadores recentes da fila que couberem na tela, com indicação dos demais. O histórico de RPTs e a seleção pelo atalho não são reduzidos.
- Mantidos o modo tiro, os filtros de RPT, a releitura do alvo atual e o módulo privado compartilhado.

Verificação: 144 cenários com o núcleo real e APIs de jogo simuladas, de 800×600 a 3840×2160, incluindo escalas de texto, modo tiro, presença/ausência da extensão privada e fila de 100 jogadores. A aparência final ainda depende do teste no GTA.
