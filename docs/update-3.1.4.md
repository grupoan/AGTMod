# AdminGT 3.1.4 — admins online e entrega de audio

API de presenca e entrega implantada em `https://agtmod-api.vercel.app`, com Vercel Functions e Upstash Redis. O pacote privado completo inclui `AdminOnline.ini` configurado; quem atualizar pelo comando precisa receber esse INI uma vez em `MoonLoader/config/BulletTrack/`, pois o atualizador publico preserva e nao distribui credenciais.

- Novo comando `/agt admins` e botao no `/agt config` para uma janela compacta com nick, versao, modo Admin/CBF e voz ON/OFF.
- Versoes diferentes da sua aparecem em amarelo.
- Presenca pela API HTTPS: contato a cada minuto, lista atualizada a cada dez segundos com o menu aberto e expiracao depois de dois minutos sem contato.
- Confirmacoes do ultimo audio dentro do menu: recebido, baixado, reproducao iniciada ou falha. Nenhuma mensagem adicional e enviada ao `@`.
- Cada envio tem um identificador proprio, mesmo quando o arquivo de audio e identico ao anterior. A reproducao do proprio remetente nao e contada como entrega para outro admin.
- A reproducao original do audio continua funcionando se a API estiver indisponivel. O painel informa falhas e nao mantem usuarios vencidos como online.
- Novo modulo **Admins online e entrega de audio**; pode ser desativado em `/agt config`.
- O pacote publico nao inclui chaves da API ou do Redis. O INI de conexao entra somente no pacote privado de administradores.
- Mantida a lista de 26 arquivos do atualizador Lua, sem nova biblioteca obrigatoria.

Deploy: [services/admin-online/README.md](../services/admin-online/README.md).

Validacao: testes locais da API, protocolo, expiracao, isolamento entre servidores, confirmacoes, falhas de reproducao e interface com APIs de jogo simuladas. Testes reais em Vercel + Upstash confirmaram autenticacao, lista de admins, versoes e estados de entrega; o cliente Lua tambem foi exercitado com BCrypt e curl nativos do Windows, sem iniciar o GTA ou o microfone. Os dados de teste foram removidos. A aparencia e o audio efetivo em dois clientes do GTA ainda precisam ser conferidos no jogo.
