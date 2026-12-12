# AdminGT 3.2.1 — conexão automática, sem distribuir INI ou ZIP

Corrige a exigência de `AdminOnline.ini` introduzida na integração da equipe. Os administradores que já possuem o mod configurado podem usar **`/agt update`**, recarregar e conectar normalmente. Não é necessário reenviar o ZIP para todos.

O cliente importa automaticamente uma configuração antiga válida ou autentica na API usando a credencial R2 já instalada. A conexão recebida fica salva como dados em `config/BulletTrack/ApiConnection.lua`, criado pelo próprio mod. Nas próximas aberturas, esse Lua é suficiente; não é necessário fornecer ou manter o INI separado. Se a gravação local falhar, a conexão ainda funciona na memória da sessão e a migração pode ser repetida na próxima abertura.

As cinco configurações R2 continuam vindo das variáveis de ambiente da Vercel. Nenhuma chave real de R2, da API ou do Redis é colocada no código público ou nos arquivos de atualização. A migração exige uma credencial válida já instalada; um cliente sem credencial alguma não recebe acesso anônimo à API. O Lua local de conexão não é executado: o mod aceita somente o formato de dados que ele mesmo gera.

O aviso de arquivo ausente foi substituído pelo status de vinculação automática. A presença passa a conectar assim que a migração termina. O atualizador mantém o protocolo e as 26 entradas existentes; módulos e preferências ficam preservados.

Validação: migração real pelo LuaJIT e curl nativo, sem `AdminOnline.ini`, com autenticação na Vercel, criação do Lua local, upload R2 e conferência pública. Uma segunda conexão funcionou depois de remover a credencial antiga da pasta isolada, usando somente o Lua gerado. O objeto de teste e os arquivos locais de QA foram removidos. A instalação do GTA não foi alterada.
