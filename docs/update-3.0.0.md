AdminGT 3.0.0 — inicializador Lua, versões separadas e barra de atualização

- Novo inicializador fixo `AdminGT.lua`. A versão ativa fica em `MoonLoader/config/AdminGT/loader.ini`; cada núcleo e suas bibliotecas ficam em `MoonLoader/AdminGT/versions/VERSAO/`.
- A partir da 3.0.0, o atualizador usa o download nativo do MoonLoader, sem PowerShell ou executável de instalação, e sem iniciar curl para atualizar o mod.
- `/agt update` verifica a release. Quando houver uma versão mais recente, baixa todos os arquivos para uma pasta de preparação e valida tamanho, SHA-256, sintaxe, versão, protocolo e lista de caminhos antes de selecionar a nova versão no INI.
- Barra compacta dentro do jogo, com animação na consulta, percentual do download, versão de destino, contagem de arquivos, conclusão e falha. A barra não aparece nos prints de eventos nem ao compartilhar screenshots.
- Ao concluir, `/agt update` novamente solicita o recarregamento do mod. A nova versão também será carregada na próxima abertura do GTA. O recarregamento aguarda sair do `/olhar`, finalizar o evento aberto, gravações, envios e operações do fórum, para não interrompê-los.
- A versão anterior permanece na pasta. Se a nova versão falhar ao carregar ou durante a inicialização, o inicializador seleciona a anterior e recarrega. Uma tentativa interrompida antes da confirmação também retorna à versão anterior na próxima abertura. Isso não garante recuperação de travamentos nativos ocorridos depois de uma inicialização já concluída.
- Configurações, credenciais, sessões, histórico e o AutoOlhar privado continuam compartilhados fora das pastas de versões. O módulo privado não entra nos pacotes públicos.
- Mantidas a releitura pública do alvo atual, os filtros de RPT, teclas configuráveis, agenda CF, Cancelar evento, fórum, prints e o retorno do próprio áudio habilitado para testes.

Transição de versões 2.x:

- O atualizador antigo recebe a 3.0.0 pelo manifesto compatível e usa PowerShell uma última vez, ao fechar o GTA, para instalar o novo inicializador e as bibliotecas iniciais.
- Para fazer a transição sem PowerShell, extraia o ZIP da 3.0.0 na pasta MoonLoader com o GTA fechado. No pacote completo para admins, extraia na pasta principal do GTA.
- Na primeira abertura, o inicializador prepara a pasta 3.0.0 e o INI. As próximas atualizações usam o fluxo Lua.
- Instalações 2.x existentes só passam a exibir a barra nova depois de carregar a 3.0.0.

Testes: armazenamento e seleção de versões, falhas de gravação e download, proteção de caminhos, barra em quatro resoluções, compatibilidade com a política 2.x, núcleo público/privado com APIs simuladas e inicializador real no LuaJIT x86 em pasta isolada. A integração dentro do GTA ainda depende do teste em jogo do administrador.
