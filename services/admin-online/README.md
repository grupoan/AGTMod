# AdminGT Online API

API Node.js preparada para Vercel Functions, com Upstash Redis. Nao requer um servidor local ligado, dependencias npm ou um processo permanente. O mod usa `/agt admins` para mostrar os administradores com sinal recente de atividade.

## Deploy pelo site da Vercel

1. Em **Add New > Project**, importe `grupoan/AGTMod`.
2. Defina **Root Directory** como `services/admin-online` e **Framework Preset** como **Other**. Nao use a raiz do repositorio como raiz do projeto.
3. Mantenha Node.js 22.x e nao adicione um comando de build ou uma pasta de saida personalizada. As funcoes ficam em `api/`.
4. Em **Storage / Marketplace**, conecte um **Upstash Redis** ao projeto e habilite suas variaveis para Production. Escolha o plano e a regiao na sua conta. A API aceita `UPSTASH_REDIS_REST_URL` + `UPSTASH_REDIS_REST_TOKEN`, ou os aliases `KV_REST_API_URL` + `KV_REST_API_TOKEN` da integracao.
5. Em **Settings > Environment Variables**, adicione `AGT_ADMIN_TOKEN`: uma chave compartilhada aleatoria com pelo menos 32 caracteres. Ela identifica os clientes do mod; a 3.2.1 migra automaticamente as credenciais ja instaladas para uma conexao Lua local. Use somente letras, numeros, `_`, `-` ou `.` no token do cliente. A chave preparada para esta instalacao fica apenas nos arquivos privados de distribuicao, nunca neste repositorio.
6. Opcionalmente configure `AGT_ALLOWED_ROOMS` com o endereco SA-MP, por exemplo `192.0.2.10:7777`. Para varios servidores, separe os enderecos por virgula. Sem essa variavel, os dados continuam separados por servidor, usando a chave compartilhada de acesso.
7. Faca o deploy ou redeploy depois de alterar as variaveis. O cliente MoonLoader precisa acessar a API sem uma tela de login da Vercel; a propria API exige Bearer token. Ajuste **Deployment Protection** da implantacao de producao se o projeto estiver protegido pelo login da Vercel.
8. Abra `https://SEU-PROJETO.vercel.app/api/health`. Deve responder `configured: true`. Esse endpoint verifica a presenca das variaveis; o acesso real ao Redis e validado na primeira sincronizacao do mod.

## Configurar os clientes

Na 3.2.1, os administradores ja configurados usam `/agt update`, sem receber um novo ZIP nem criar `AdminOnline.ini`. O mod importa uma configuracao antiga valida ou usa `R2Credentials.curl` existente para autenticar em `POST /api/connect`. A rota exige a chave e o segredo R2 atuais via HTTP Basic sobre HTTPS, compara em tempo constante e limita tentativas por endereco de transporte. Ela devolve somente a conexao de cliente da API; nunca devolve credenciais de Redis.

A conexao fica em memoria e e salva automaticamente como dados em `config/BulletTrack/ApiConnection.lua`. Esse arquivo nao e executado: o cliente reconhece apenas um literal estrito com Endpoint e Token. O INI antigo e opcional, usado apenas como origem de migracao quando existe. Uma instalacao sem qualquer credencial valida nao recebe acesso anonimo. As credenciais nao entram no GitHub nem no atualizador publico. Novas instalacoes devem receber uma credencial valida pelo mantenedor; a migracao evita redistribuir arquivos aos admins que ja possuem uma.

O endpoint publico padrao e `https://agtmod-api.vercel.app`; `AGT_PUBLIC_ORIGIN` permite definir outra origem HTTPS na Vercel. As chaves R2 continuam sendo obtidas de `/api/storage` depois da autenticacao. Configuracoes do Redis permanecem exclusivamente no servidor.

## Menu e funcionamento

- `/agt admins` abre/fecha a janela. Tambem ha um botao no `/agt config`.
- Mostra nick, versao, modo Admin/CBF e voz ON/OFF. Versoes diferentes da sua ficam amarelas; isso nao presume qual e a ultima release publicada.
- Heartbeat a cada 60 segundos com o painel fechado, consultas a cada 10 segundos com ele aberto e sincronizacoes extras para entrega de audio. As chamadas sao limitadas e usam espera progressiva em caso de erro.
- Um administrador e considerado ativo por 120 segundos depois do ultimo contato com a API. Nao mostra quem nao instalou esta funcao ou nao possui uma conexao valida.
- A lista representa informacoes declaradas pelos mods autenticados com a chave compartilhada, e nao comprova permissao administrativa no servidor SA-MP.
- O fluxo original `[AGT-A1]` de audio continua compativel. A API vincula o digest, remetente e anuncio recente a um identificador unico de envio. Nao mistura dois envios com o mesmo arquivo nem conta a reproducao de teste do proprio remetente.
- Os estados sao **recebido**, **baixado**, **reproducao iniciada** e **falhou**. Reproducao iniciada significa que o dispositivo de audio aceitou o arquivo; nao comprova que o usuario ouviu.
- A API guarda metadados, nao arquivos de audio. Os WAV e prints continuam no R2.
- Confirmacoes expiram em ate sete dias apos o envio. Dados de presenca expiram automaticamente. A consulta e restrita ao servidor correspondente; o detalhamento do ultimo audio e devolvido somente a sessao que o publicou.
- Uma falha na API nao interrompe o fluxo original de audio. O menu informa a indisponibilidade e remove usuarios vencidos, em vez de mostrar uma lista antiga como se estivesse atualizada.

## Endpoints

- `POST /api/connect`: migra clientes que comprovam a credencial R2 instalada; sem cache e com limite de tentativas.
- `GET /api/health`: configuracao do servico, sem segredos.
- `POST /api/sync`: Bearer token, JSON limitado a 16 KiB, identidade de sessao, presenca, publicacoes e confirmacoes. Campos e limites sao validados antes das operacoes no banco.

Credenciais de Redis ficam apenas no ambiente da Vercel. Os erros publicos nao incluem tokens ou detalhes internos. Ha limite por endereco de transporte e por sessao. A autenticacao compartilhada nao substitui identificacao individual de cada administrador nem concede acesso a comandos no servidor do jogo.

## Equipe, perfis e CBF compartilhada (3.2.0)

O mesmo `POST /api/sync` aceita uma secao opcional `team` de schema 1, preservando clientes 3.1.4. A chave individual de vinculo, gerada no mod e persistida em `Settings.ini`, identifica a propriedade das operacoes e dos perfis; ela nao e incluida no backup. O banco usa o hash dessa chave. O nick e a permissao de usar comandos no SA-MP continuam sendo declarados pelo cliente e conferidos pelo proprio servidor do jogo.

Recados incluem confirmacao de leitura; pedidos de segunda opiniao podem ser aceitos e encerrados; o responsavel por RPT e reservado atomicamente no Redis, com renovacao e expiracao de dois minutos. O bloqueio da propria torcida considera o denunciado, incluindo variantes de prefixo, e vale para operacoes e listas de RPT/ajuda.

Perfis guardam somente teclas publicas, modulos publicos e posicoes dos paineis. Credenciais, sessao do forum, codigo de vinculo e extensao privada sao recusados pelo validador. Cada identidade pode guardar ate 20 perfis; revisoes evitam sobrescrever uma alteracao simultanea. O codigo de vinculo permite acessar os mesmos perfis em outro computador.

Partidas CBF sao compartilhadas por estadio (`ls`, `sf`, `lv`), com revisao atomica. Somente o autor da acao executa os comandos no jogo. Outros clientes recebem os dados publicos de placar, cartoes e estatisticas, sem filas locais de expulsao ou de resumo. Conflitos exigem nova conferência do placar. Uma falha local tenta reverter somente a propria revisao; se outra acao ja ocorreu, a operacao e marcada como incerta para revisao, sem sobrescrever mudancas de outro arbitro.

## Dados R2 pela API

Configure na Vercel as cinco variaveis `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_ENDPOINT`, `R2_BUCKET` e `R2_PUBLIC_URL`. A rota `POST /api/storage` exige o mesmo Bearer token dos clientes, aplica limite de consultas e devolve a configuracao via HTTPS com cache desativado. Conforme a configuracao escolhida para este projeto, os administradores autenticados recebem as credenciais de upload; nao se trata de uma URL pre-assinada.

O mod busca esses dados ao conectar e os mantem somente em memoria. O curl recebe as credenciais pela entrada padrao; `R2Credentials.curl` deixa de ser necessario nos novos pacotes. `/api/health` informa `teamSchema` e `storageConfigured` sem divulgar segredos. As variaveis de Redis permanecem exclusivas do servidor e nunca sao devolvidas ao mod.

## Armazenamento Oracle Cloud

Configure `STORAGE_PROVIDER=oci`, `OCI_UPLOAD_URL` e `OCI_PUBLIC_URL` na Vercel e faca redeploy. O upload deve usar uma PAR de escrita restrita ao prefixo `admingt/`, sem permissao de listar objetos. A leitura usa uma URL nativa publica terminada em `/n/NAMESPACE/b/BUCKET/o/admingt`, sem token PAR. Use um bucket dedicado ao mod com visibilidade `ObjectReadWithoutList`; nao torne publico um bucket compartilhado com outros sistemas.

O bucket e a regiao dos dois enderecos devem coincidir. A chave PEM de assinatura da conta Oracle nao e necessaria na API nem no mod. Nunca inclua a URL privada de upload no GitHub. Registre a expiracao da PAR na operacao do servidor e substitua `OCI_UPLOAD_URL` antes dela expirar. Essa renovacao nao muda os links publicos ja publicados.

Clientes 3.3.1 enviam `X-AGT-Storage-Protocol: 2` e recebem `{provider: "oci", uploadUrl, publicUrl, fallbackPublicUrls}`. A versao anterior recebe o formato R2 durante a transicao. Mantenha `R2_*` para o bootstrap de credenciais ja instaladas, os clientes antigos e a leitura dos objetos anteriores. O cliente atual reconhece como origem legada o bucket R2 publico original deste projeto. Atualize todos os admins para que eles possam abrir os novos prints e ouvir os novos audios Oracle.

Nenhum objeto antigo e removido ou copiado automaticamente. O mod verifica MIME e SHA-256 antes de mostrar um print ou reproduzir um audio. Se o download Oracle falhar, tenta a origem R2 legada e mantem a mesma verificacao de integridade.

## Testes locais

```powershell
cd services/admin-online
npm test
```

Testes do mod: `tests/admin_online.lua`, `tests/team_client.lua`, `tests/team_profiles.lua`, `tests/r2_api.lua` e `tests/cbf_shared.lua`, executados com LuaJIT e APIs de jogo simuladas. A publicacao 3.2.0 tambem foi conferida com Redis real, API Vercel publicada, dois clientes LuaJIT pelo curl nativo e upload R2 isolado. Os dados de QA foram removidos; isso nao substitui a validacao visual e de comandos com dois clientes reais do GTA.
