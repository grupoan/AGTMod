# AdminGT 3.3.0 — novo painel da equipe

O `/agt admins` recebeu um painel local no estilo textdraw, seguindo a proposta visual: fundo grafite, detalhes em ciano, cabeçalho compacto com versão e conexão, abas discretas e ícones de voz. As funções e operações existentes da API foram preservadas; não foram adicionadas as sugestões de disponibilidade, canais ou novos históricos.

- **X** ativa ou solta o cursor. O painel pode ficar visível sem capturar o mouse. As teclas administrativas continuam bloqueadas enquanto ele está aberto.
- Arraste o **cabeçalho** e solte para salvar a posição. Ela fica no computador e é ajustada aos limites da tela ao mudar a resolução.
- A lista mostra **seis admins por página**, com nick, modo, versão e voz. Versões diferentes aparecem em amarelo; o responsável por um RPT pode ter uma segunda linha com o ID, respeitando o filtro de torcida.
- **Admins, RPTs, Ajuda, Recados, Perfis e CBF** continuam disponíveis. Os formulários usam o novo contêiner e a mesma API.
- O botão de **último áudio** abre os destinatários e suas confirmações; outro clique volta à lista de admins.
- **Atualizar**, **Pedir ajuda** e o botão de fechar ficam no próprio painel. X digitado em um campo de texto não desativa o cursor.

Use `/agt update`, aguarde o download e execute novamente para recarregar. Não exige outro ZIP, novas bibliotecas ou configuração manual da API. A extensão privada e as credenciais locais permanecem preservadas.

## Validação

O desenho foi conferido por uma prévia gerada diretamente das chamadas do código, com dados de exemplo. Os testes cobrem resoluções de 640×480 a 3840×2160, paginação de 200 admins, posição salva e falha de gravação, cursor, janelas sobrepostas, campos de texto, confirmação de áudio e ações das seis abas. O núcleo completo também foi exercitado com APIs de jogo simuladas para X, bloqueio de teclas e restauração de perfil. A aparência final e a interação no GTA ainda precisam ser conferidas pelo administrador; a instalação do jogo não foi alterada.

A integração existente da CBF também foi reconferida com o núcleo atual, transporte Lua nativo, Vercel e Redis reais: partida, gol, confirmação e placar recebido por outro cliente de teste. Os comandos do jogo foram simulados e os dados da sala de QA foram removidos.
