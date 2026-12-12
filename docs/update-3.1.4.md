# AdminGT 3.1.4 — admins online e entrega de audio

Versao preparada para ativacao depois do deploy da API e da distribuicao de `AdminOnline.ini`. A implantacao do servico na Vercel e uma etapa separada da montagem deste pacote.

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

Validacao local: testes da API, protocolo, expiracao, isolamento entre servidores, confirmacoes, falhas de reproducao e interface com APIs de jogo simuladas. O funcionamento na Vercel e a aparencia no GTA precisam ser conferidos apos a implantacao.
