AdminGT 2.5.6 — depuração de cores do ReportSystem

- `/agt rptcores` alterna a depuração; também aceita `on` e `off`.
- Captura a cor de 32 bits recebida do SA-MP e os códigos de cor inseridos no texto do ReportSystem.
- Mostra uma amostra no chat para cada combinação de cores e registra todas as mensagens capturadas em `%LOCALAPPDATA%\AdminGT\RPTCores\RPTCores.log`.
- O diagnóstico começa desligado em toda abertura do mod. Funciona mesmo com o mod principal desativado e não altera a seleção dos RPTs.
- Nenhuma escrita em arquivo nem mensagem de diagnóstico ocorre dentro do callback de rede; as amostras passam por um buffer limitado.

A diferenciação entre roxo e vermelho depende de conferir os códigos capturados com a cor vista no jogo. Nenhuma regra de prioridade ou filtro por cor foi ativada nesta versão.
