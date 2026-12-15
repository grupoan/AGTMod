# AdminGT 3.3.1 — armazenamento Oracle Cloud

Prints compartilhados, capturas de INICIO/FIM e mensagens de voz passam a aceitar Oracle Object Storage, configurado pela API. Os administradores continuam atualizando pelo `/agt update`, sem receber outro ZIP ou editar credenciais.

- A API entrega a configuracao Oracle somente a clientes autenticados e compativeis. A chave de assinatura da conta Oracle nao e distribuida.
- O upload usa uma autorizacao restrita ao prefixo do AdminGT. Os links compartilhados e publicados no forum usam o endereco publico de leitura, sem a autorizacao de escrita e sem prazo de expiracao.
- O cliente procura no R2 os prints e audios antigos que ainda nao existem na Oracle. Os links anteriores publicados no forum continuam intactos; esta atualizacao nao apaga nem migra os arquivos antigos.
- A integracao do forum aceita os novos links Oracle e os links R2 existentes. O tamanho das mensagens de compartilhamento no chat permanece igual, pois o protocolo continua enviando o hash do arquivo.
- Releases anteriores continuam recebendo a configuracao R2 durante a transicao. Todos os administradores devem atualizar para visualizar os novos arquivos enviados a Oracle.

No servidor, importe `STORAGE_PROVIDER=oci`, `OCI_UPLOAD_URL` e `OCI_PUBLIC_URL` e faca redeploy. Preserve as variaveis `R2_*` para os clientes anteriores e a leitura dos arquivos antigos. O endereco de upload e privado e exige renovacao antes da expiracao configurada na Oracle; os links publicos de leitura nao dependem dessa renovacao.

Validacao: testes da API, LuaJIT e upload/download real de PNG e WAV pelo curl do Windows, com verificacao de MIME e SHA-256. Os objetos de teste foram removidos. A instalacao local do GTA e a previa mimgui permanecem preservadas; a validacao dentro do jogo deve ser feita apos atualizar.
