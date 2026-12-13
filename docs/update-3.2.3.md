# AdminGT 3.2.3 — sincronização das ações CBF

Corrige o erro **“Não foi possível sincronizar a ação CBF”** ao preparar ações de uma partida compartilhada. A verificação de conexão comparava o tempo do GTA com o tempo de atividade do Windows usado pela API; assim, uma resposta recente podia ser considerada expirada.

Agora a verificação usa o mesmo relógio da presença. Os horários dos RPTs enviados à API também usam esse relógio, evitando reservas com datas incorretas.

Falhas de preparação passam a informar o motivo: módulo da equipe desativado, conexão ainda não pronta, resposta realmente antiga ou fila de operações cheia. Uma exceção local é registrada no `moonloader.log` e no LOG CBF. Não há envio de comando antes da aprovação da API; placar e comandos permanecem preservados quando a preparação falha.

Use `/agt update` e recarregue. A correção foi testada com relógios de origens diferentes, expiração real da conexão, retorno do contador do Windows ao zero, fila cheia, exceção e resposta atrasada após uma preparação abandonada. A instalação do GTA não foi alterada.

O fluxo real do núcleo Lua também passou pela API Vercel e Redis publicados: criação de partida, aprovação de gol, uma única chamada de comando simulada e placar recebido por um segundo cliente. Os dados da sala isolada de teste foram removidos. Os comandos no servidor GTA continuam dependendo da validação no jogo.
