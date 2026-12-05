# Servidor De Conhecimento

API Rails com Active Record, SQLite operacional e Active Job/Solid Queue.
A web e o worker usam processos distintos e o mesmo SQLite. O status consulta
armazenamento; não afirma que um worker está ativo.

A próxima implementação segue o [plano do servidor](../../docs/plans/knowledge-server/README.md):
receber pacotes prontos do produtor mantido em `veterinary-clinic-data`.
O [state](../../docs/plans/knowledge-server/state.md) indica executar P01–P07 nos
dados antes de H02/H03. O [mapa da fase 02](../../docs/plans/knowledge-server/phase-02-review.md)
identifica os contratos/provas aproveitados e a retirada da produção no hub.
Os comandos abaixo descrevem o código operacional presente; sua substituição
pelo recebimento e a revisão deste guia pertencem a H03.

## Ambiente

Executar os comandos neste diretório (`apps/hub-server`). O `mise.toml` fixa
Ruby 4.0.10 e Python 3.14.10. O `Gemfile` fixa Rails 8.1.4.1, SQLite3 2.10.2, Puma 8.1.3,
Solid Queue 1.7.2, JSONSchemer 2.5.0, Commonmarker 2.10.1, RuboCop 1.93.0 e Rails Omakase 1.1.0. O `Gemfile.lock`
registra dependências transitivas, checksums e Bundler 4.0.20.

```sh
mise trust mise.toml
mise install
mise exec -- bundle install
mise exec -- python -m venv pipeline/.venv
pipeline/.venv/bin/python -m pip install --require-hashes --only-binary=:all: -r pipeline/requirements-dev.txt
```

O [pipeline](pipeline/README.md) fixa DuckDB 2.0.1 e as ferramentas Ruff 0.17.6 e
Mypy 2.4.1. Requirements incluem versões transitivas e SHA-256 dos wheels para
CPython 3.14/Linux x86_64. O produtor usa `sqlite3` da biblioteca padrão Python;
o relatório registra sua versão efetiva. Em execução, apenas `requirements.txt`
é necessário. Não há download de extensões nem instalação automática no build.

## Configuração Local

Copiar [.env.example](.env.example) para um arquivo fora do repositório, por
exemplo `~/.config/vet-hub/environment`, com permissão `0600`. Preencher:

- `HUB_SOURCE_ROOT`: caminho absoluto do acervo sincronizado. Neste workspace,
  `/home/miguel/Projects/proprios/veterinary-clinic-data/knowledge`.
- `HUB_STATE_ROOT`: diretório absoluto já existente e gravável. Por exemplo,
  `~/.local/state/vet-hub` expandido para o caminho absoluto. Criá-lo antes do boot.
- `HUB_OPERATOR_TOKEN`: gerar com `mise exec -- ruby -rsecurerandom -e 'puts SecureRandom.hex(32)'`.
- `SECRET_KEY_BASE`: gerar outro segredo com `mise exec -- ruby -rsecurerandom -e 'puts SecureRandom.hex(64)'`.
- `HUB_CODE_REVISION`: commit do código executado, obtido com `git rev-parse HEAD`.
  Exigido para capturas e builds, com 40 caracteres hexadecimais; web e worker usam o mesmo valor.

Usar aspas nos caminhos se contiverem espaços. O token tem 64 caracteres
hexadecimais minúsculos; o segredo Rails tem pelo menos 64. Credenciais inválidas
ou raízes ausentes, inválidas ou sobrepostas impedem o boot sem expor os valores. As raízes
resolvem links simbólicos e ficam fora do repositório. Subdiretórios e arquivos
operacionais não podem redirecionar escritas por links simbólicos.

Carregar a configuração em cada terminal que executará web ou worker:

```sh
set -a
. "$HOME/.config/vet-hub/environment"
set +a
```

O acervo sincronizado é a fonte editorial. A raiz operacional contém arquivos
ativos do servidor e deve usar armazenamento local persistente, fora da pasta
sincronizada da fonte. Nenhum desses arquivos pertence ao Git.

## Banco Vazio

```sh
mise exec -- bin/rails hub:db:init
```

O comando carrega [db/schema.rb](db/schema.rb) em uma transação e recusa bancos
com qualquer tabela. O schema inclui as tabelas oficiais do Solid Queue 1.7.2,
com seus índices e chaves estrangeiras. O boot não cria tabelas. Alterações de
schema são feitas no estado canônico para bancos novos.

A raiz operacional recebe:

```text
db/development.sqlite3        registros operacionais e fila
log/development.log           logs Rails e jobs
tmp/development/cache/        temporários
tmp/development/pids/web.pid  PID da web
revisions/development/<digest>/source.json  inventário da revisão fechada
revisions/development/<digest>/...          arquivos imutáveis da revisão
releases/development/<id>/<locale>.sqlite3  catálogos fechados por idioma
releases/development/<id>/report.json       proveniência, versões e hashes físicos
releases/development/<id>/media.json        inventário dos objetos dessa release
objects/development/<sha256>               mídia compartilhada, somente leitura
```

`RAILS_ENV=test` e `RAILS_ENV=production` usam nomes e diretórios próprios.
O SQLite usa WAL, foreign keys e timeout de escrita pelo adapter Active Record.
O pool possui cinco conexões; a web tem três threads e o worker uma thread de
execução. Solid Queue usa um processo worker e um dispatcher.

## Web E Worker

No primeiro terminal:

```sh
mise exec -- bin/rails server
```

Puma escuta `127.0.0.1:3000`; `PORT` escolhe outra porta. No segundo terminal,
com a mesma configuração carregada:

```sh
mise exec -- bin/jobs
```

Interromper com `Ctrl+C` ou enviar `TERM` ao processo de cada comando. O Solid
Queue coordena o encerramento dos seus processos filhos. Jobs enfileirados ficam
no SQLite enquanto o worker está parado.

## HTTP

```sh
curl http://127.0.0.1:3000/up
curl -H "Authorization: Bearer $HUB_OPERATOR_TOKEN" http://127.0.0.1:3000/admin/status
```

`GET /up` retorna `200 {"status":"ok"}` quando o processo atende HTTP.
O status autenticado retorna:

```json
{"status":"ok","database":"ok","queue":{"adapter":"solid_queue","storage":"ok"}}
```

Administração sem Bearer válido retorna `401` e código `unauthorized`. Falhas de
conexão ou armazenamento retornam `503` e código `storage_unavailable`. As
respostas administrativas usam `Cache-Control: no-store`; erros não revelam
exceções, caminhos ou segredos. A credencial é recebida somente no header.

## Captura Da Fonte

A fonte precisa cumprir os [contratos de autoria](contracts/README.md), incluindo
o selo `source.json` com inventário, tamanhos e hashes. A captura usa exclusivamente
a raiz configurada; requisições não fornecem caminhos de arquivos ou URLs.

Com web e worker iniciados, no terminal com a configuração carregada:

```sh
hub_source_digest=$(mise exec -- ruby -rdigest -e 'puts Digest::SHA256.file(File.join(ENV.fetch("HUB_SOURCE_ROOT"), "source.json")).hexdigest')
hub_capture_key=$(mise exec -- ruby -rsecurerandom -e 'puts SecureRandom.uuid')
curl -i -X POST http://127.0.0.1:3000/admin/source-revisions \
  -H "Authorization: Bearer $HUB_OPERATOR_TOKEN" \
  -H "Idempotency-Key: $hub_capture_key" \
  -H "Content-Type: application/json" \
  --data "{\"sourceDigest\":\"$hub_source_digest\"}"
```

O `202` devolve a execução e seu endereço no header `Location`. Consultar
`GET /admin/runs/<id>` com o mesmo Bearer até `succeeded` ou `failed`. Repetir a
mesma chave e digest devolve a execução existente; outro digest com a mesma chave
retorna `409`. Uma nova tentativa deliberada usa outra chave.

Sucesso contém `sourceRevision` com ID, versão do formato, idiomas, quantidade de
arquivos e bytes. Falha contém código/mensagem controlados e, quando disponível,
arquivo relativo e índice do registro inválido, sem expor os valores do acervo.
A consulta também reflete falhas registradas pelo Solid Queue. Um worker de outro
commit recusa a tarefa, preservando a proveniência do resultado.

O worker verifica a fonte completa, copia em blocos, valida os dados e confronta
a fonte novamente. Só então fecha o diretório com hashes verificados e somente
leitura e registra o sucesso. O produtor usa Linux e descritores com `NOFOLLOW`
para impedir escapes por symlinks, inclusive durante trocas de diretórios.

## Build De Conhecimento

Após uma captura bem-sucedida, enviar o ID de `sourceRevision` e os idiomas
explicitamente necessários a `POST /admin/builds`, com Bearer, JSON e uma nova
chave UUIDv4 em `Idempotency-Key`:

```json
{"sourceRevisionId":"<id da revisão capturada>","locales":["pt-BR","en-US"]}
```

Consultar o endereço de execução em `Location`. O worker inicia o processo
Python/DuckDB, exporta usando o DDL explícito e verifica cada SQLite novamente
com o SQLite nativo do Rails. Arquivos fechados recebem somente leitura; o
sucesso registra uma `KnowledgeRelease` validada. `GET /admin/releases/<id>`
oferece seus metadados ao operador. A API não disponibiliza downloads nem
publica conteúdo nesta etapa.

IDs persistem entre idiomas e builds. Cada SQLite guarda somente dados do idioma
selecionado e seu digest lógico; commit, fonte, datas e hashes físicos ficam no
relatório externo. Reordenar arquivos ou alterar uma tradução não regrava o
conteúdo lógico de outros idiomas.

O build opera um processo por vez, com limites de tempo, memória, arquivo e spill.
Falha, cancelamento ou timeout encerram seu grupo; perda do worker também encerra
o filho por sinal do kernel Linux. Staging parcial é removido e não vira release.
Os [contratos do processo](pipeline/README.md) detalham limites e códigos de erro.

O mesmo build inclui seções Markdown, HTML pronto, referências e mídia. Rails
usa Commonmarker `2.10.1` e Marcel `1.2.1`; o processo DuckDB recebe dados
editoriais tipados e verificados. Arquivos de mídia são preservados por hash,
compartilhados entre idiomas e releases, fora dos SQLite. O `media.json` registra
os objetos necessários; seu hash e tamanho aparecem na release. Consulte o
[contrato editorial](contracts/editorial.md) para autoria, links e formatos.
O [contrato de acervo e escala](contracts/corpus.md) define limites de registros,
memória e disco. A autoria externa usa o mesmo contrato tabular validado pelo
Rails; as provas incluem o acervo real e um perfil sintético em gigabytes.

Depois de editar a fonte materializada, declarar novos caminhos/tipos em
`source.json` e usar, com o ambiente do operador:

```sh
mise exec -- bin/rails hub:source:seal
mise exec -- bin/rails hub:source:audit
```

`seal` atualiza somente tamanhos/hashes declarados e troca o manifesto
atomicamente, após validar a fonte e conferir os bytes novamente. `audit` lê
e confere inventário, hashes, registros, relações e cobertura dos seis idiomas.
Nenhum deles captura revisão, gera SQLite ou publica conteúdo. Captura e build
continuam sendo solicitados exclusivamente pela API.

## Consistência Da Operação

`ApplicationRecord` e `SolidQueue::Record` compartilham o pool primário.
`ApplicationJob.enqueue_after_transaction_commit` é `false`: cada operação constrói
o job, grava sua execução e chama `enqueue` dentro de `ApplicationRecord.transaction`.
Lança erro se `enqueue` retornar falso e deixa exceções de enqueue
abortarem a transação. O controller responde `202` somente após o commit.
O teste da fila comprova o rollback com falha real de inserção e com um callback
que aborta o enqueue. Não mover a fila para outro pool sem rever esse contrato.

## Testes E Gates

Para a validação geral, usar a skill
[$validate-workspace](../../.agents/skills/validate-workspace/SKILL.md). Seu bloco
Ruby/Rails confere Bundler, schema canônico, todos os testes Rails, Zeitwerk,
Solid Queue e RuboCop com configuração e bancos temporários.

A suíte Rails cria raízes, credenciais e SQLite temporários em `/tmp`, usa o adapter
Solid Queue e remove esses arquivos ao encerrar. Não lê o acervo real nem usa
as credenciais locais. Exige sockets de loopback e processos filhos.
O teste de build também usa Cargo offline para abrir os mesmos arquivos gerados
com o `rusqlite` do engine. O exemplo `verify_knowledge_catalog` apenas inspeciona
SQLite pronto; não executa o gerador.

```sh
mise exec -- ruby -e 'tests = Dir["test/**/*_test.rb"].sort; abort "Nenhum teste Rails encontrado" if tests.empty?; exec("bin/rails", "test", *tests)'
mise exec -- bin/rails zeitwerk:check
mise exec -- bin/rubocop
pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'
pipeline/.venv/bin/ruff check pipeline
pipeline/.venv/bin/mypy --strict pipeline/src
```

`zeitwerk:check` usa a configuração local carregada. Os testes provam saúde,
autenticação, isolamento dos caminhos, configuração inválida, constraints,
falhas de conexão e rollback. A prova de persistência enfileira via HTTP com
worker parado, encerra e reinicia Puma e executa o job pelo `bin/jobs` real em
outro processo. Controller, job e tabela dessa prova existem apenas no suporte
de teste. A suíte da captura usa as rotas administrativas da aplicação e o worker
real, com fixtures externas de todos os domínios; cobre revisões imutáveis,
reinício, idempotência, referências, idiomas, alteração durante a cópia e falta
de espaço. `corpus_build_test.rb` confere domínios e os seis idiomas, inclusive
falha em um locale sem release parcial. `scale_build_test.rb` escreve pelo menos
1 GiB de textos e 1 GiB de mídias, solicita builds de um e seis idiomas e mede
RSS agregado do supervisor/worker/Python, web separado, status, tempo e disco.
Esse teste integra a suíte normal, sem opt-out; exige espaço temporário para
fonte, snapshot, objetos, staging e saídas. O relatório fica em `/tmp` após a
remoção dos dados sintéticos. O acervo real tem prova complementar isolada,
registrada no state do plano, e não é lido pela suíte geral.

O andamento e as próximas entregas ficam no
[plano do servidor](../../docs/plans/knowledge-server/README.md).
