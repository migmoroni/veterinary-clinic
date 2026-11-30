# Servidor De Conhecimento

API Rails com Active Record, SQLite operacional e Active Job/Solid Queue.
A web e o worker usam processos distintos e o mesmo SQLite. O status consulta
armazenamento; não afirma que um worker está ativo.

## Ambiente

Executar os comandos neste diretório (`apps/hub-server`). O `mise.toml` fixa
Ruby 4.0.10. O `Gemfile` fixa Rails 8.1.4.1, SQLite3 2.10.2, Puma 8.1.3,
Solid Queue 1.7.2, RuboCop 1.93.0 e Rails Omakase 1.1.0. O `Gemfile.lock`
registra dependências transitivas, checksums e Bundler 4.0.20.

```sh
mise trust mise.toml
mise install
mise exec -- bundle install
```

## Configuração Local

Copiar [.env.example](.env.example) para um arquivo fora do repositório, por
exemplo `~/.config/vet-hub/environment`, com permissão `0600`. Preencher:

- `HUB_SOURCE_ROOT`: caminho absoluto do acervo sincronizado. Neste workspace,
  `/home/miguel/Projects/proprios/veterinary-clinic-data/knowledge`.
- `HUB_STATE_ROOT`: diretório absoluto já existente e gravável. Por exemplo,
  `~/.local/state/vet-hub` expandido para o caminho absoluto. Criá-lo antes do boot.
- `HUB_OPERATOR_TOKEN`: gerar com `mise exec -- ruby -rsecurerandom -e 'puts SecureRandom.hex(32)'`.
- `SECRET_KEY_BASE`: gerar outro segredo com `mise exec -- ruby -rsecurerandom -e 'puts SecureRandom.hex(64)'`.

Usar aspas nos caminhos se contiverem espaços. O token tem 64 caracteres
hexadecimais minúsculos; o segredo Rails tem pelo menos 64. Valores ausentes,
inválidos ou raízes sobrepostas impedem o boot sem expor os valores. As raízes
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

## Transações E Fila

`ApplicationRecord` e `SolidQueue::Record` compartilham o pool primário.
`ApplicationJob.enqueue_after_transaction_commit` é `false`: a operação grava
seu registro e chama `perform_later` dentro de `ApplicationRecord.transaction`.
Deve lançar erro se `perform_later` retornar falso e deixar exceções de enqueue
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

```sh
mise exec -- bin/rails test test/integration/platform_test.rb test/jobs/persistent_queue_test.rb
mise exec -- bin/rails zeitwerk:check
mise exec -- bin/rubocop
```

`zeitwerk:check` usa a configuração local carregada. Os testes provam saúde,
autenticação, isolamento dos caminhos, configuração inválida, constraints,
falhas de conexão e rollback. A prova de persistência enfileira via HTTP com
worker parado, encerra e reinicia Puma e executa o job pelo `bin/jobs` real em
outro processo. Controller, job e tabela dessa prova existem apenas no suporte
de teste; as rotas da aplicação são `/up` e `/admin/status`.

O andamento e as próximas entregas ficam no
[plano do servidor](../../docs/plans/knowledge-server/README.md).
