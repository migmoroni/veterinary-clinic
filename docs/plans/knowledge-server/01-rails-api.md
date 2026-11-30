# Fase 01 — API Rails Local

Dependências: nenhuma. Esta é a primeira fase de implementação.

Estado: concluída. Evidências dos testes e gates no
[state](state.md#memória-de-execução--fase-01).

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Criar `apps/hub-server` como API Rails executável na máquina do autor. A primeira
entrega já inclui web, Active Record, SQLite operacional, Active Job e Solid
Queue persistente. Usar as versões definidas abaixo, com lockfile e procedimento
reproduzível. Declarar também as versões das demais gems e do RuboCop antes de
usá-las. A operação inicial é via HTTP; interface gráfica não é requisito desta
fase. O modo API usa as convenções do
[Rails para APIs](https://guides.rubyonrails.org/api_app.html).

### Ambiente E Versões Definidas

| Componente | Versão | Definição |
| --- | --- | --- |
| Ruby | `4.0.10` | Runtime escolhido, gerenciado pelo `mise` |
| Rails | `8.1.4.1` | Versão escolhida para a API |
| Bundler | `4.0.20` | Versão disponível no ambiente e adotada para gerar o lockfile |
| RubyGems | `4.0.20` | Versão verificada no ambiente Ruby usado pelo projeto |
| SQLite3 (gem) | `2.10.2` | Driver SQLite do Active Record |
| Puma | `8.1.3` | Servidor HTTP |
| Solid Queue | `1.7.2` | Backend persistente do Active Job |
| RuboCop | `1.93.0` | Gate de análise Ruby |
| RuboCop Rails Omakase | `1.1.0` | Regras Rails do linter |

Fixar Ruby na configuração `mise.toml` do hub e Rails no `Gemfile`. Versionar o
`Gemfile.lock`, incluindo a versão do Bundler, para reproduzir as dependências.
Usar `mise exec` para executar as ferramentas sem depender da ativação do shell.
Ruby, RubyGems, Bundler e as gems declaradas estão instalados. O conjunto
executa a API e o worker; as evidências e o resultado dos gates estão no
[state](state.md#memória-de-execução--fase-01).

## 2. Contrato/Schema

Fechar configuração, `GET /up`, `GET /admin/status`, autenticação do operador e
respostas de erro. Escolher explicitamente a organização dos bancos do hub/fila
e a política de transação/enfileiramento. SQLite é o armazenamento operacional;
não contém os catálogos. Usar schemas canônicos e constraints para bancos novos.
A fila deve funcionar também no ambiente local, conforme o
[Solid Queue](https://github.com/rails/solid_queue).

### Configuração E Persistência

- `HUB_SOURCE_ROOT`: diretório absoluto, existente e legível do acervo externo.
- `HUB_STATE_ROOT`: diretório absoluto, existente, legível e gravável dos arquivos
  operacionais. As raízes são resolvidas por `realpath`, externas ao repositório
  e disjuntas, inclusive por ancestralidade e links simbólicos.
- `HUB_OPERATOR_TOKEN`: credencial Bearer de 64 caracteres hexadecimais, fornecida
  pelo ambiente; `SECRET_KEY_BASE`: segredo Rails de pelo menos 64 caracteres
  hexadecimais. Guardar a configuração local fora do repositório e não registrar
  valores de segredos em erros ou logs.
- O SQLite de cada ambiente fica em `HUB_STATE_ROOT/db/<ambiente>.sqlite3`.
  Logs e temporários também ficam sob a raiz operacional, separados por ambiente.
- Application Record e Solid Queue compartilham a conexão primária e a mesma
  transação. `ApplicationJob.enqueue_after_transaction_commit = false`.
  Uma operação assíncrona grava seu registro e chama `perform_later` dentro de
  `ApplicationRecord.transaction`; erro ou retorno falso aborta a transação e
  impede `202`. A fase 02 aplica esse contrato aos registros de execução.
- O schema canônico inclui as tabelas oficiais do Solid Queue e é carregado
  somente em banco vazio. Não usar migrations nem preparar/alterar bancos no
  boot. O comando explícito de criação recusa um banco que já contenha tabelas.
- Usar Solid Queue em todos os ambientes, inclusive nos testes da fila. Web e
  worker são processos separados; Puma escuta `127.0.0.1` por padrão.

### Respostas HTTP

| Requisição | Status e corpo JSON |
| --- | --- |
| `GET /up` | `200`, `{"status":"ok"}`; verifica que o processo atende HTTP |
| `GET /admin/status`, Bearer válido | `200`, `{"status":"ok","database":"ok","queue":{"adapter":"solid_queue","storage":"ok"}}` |
| Administração sem credencial ou com credencial inválida | `401`, `{"error":{"code":"unauthorized","message":"Credencial do operador inválida."}}` |
| Falha de conexão, leitura da fila ou enfileiramento | `503`, `{"error":{"code":"storage_unavailable","message":"Armazenamento operacional indisponível."}}` |

As respostas administrativas usam `Cache-Control: no-store`. A saúde pública não
consulta armazenamento; o status autenticado consulta o banco e as tabelas da
fila. Disponibilidade do armazenamento não afirma que existe um worker ativo.
Detalhes de exceções, caminhos e segredos não aparecem nas respostas. Rotas de
enfileiramento usadas pela prova desta fase existem somente no suporte de teste.

## 3. Teste

Provar boot, acesso autorizado/não autorizado, configuração inválida e ausência
de segredos nas respostas. Um job definido somente no teste é enfileirado com o
worker parado, sobrevive ao reinício do processo web e é executado pelo worker
real depois. O teste usa o backend persistente, não o adapter de teste em memória.
Conferir falha de conexão e falha de enfileiramento sem resposta falsa de sucesso.

## 4. Implementação Mínima

Criar a aplicação API, configuração, schemas, autenticação e health/status.
Documentar como iniciar/parar web e `bin/jobs`, preparar bancos vazios e executar
testes com bancos temporários. Manter secrets e arquivos operacionais fora do Git.
Não implementar DuckDB nem endpoints fictícios de geração nesta fase.

## 5. Quality Gate

```sh
bin/rails test test/integration/platform_test.rb test/jobs/persistent_queue_test.rb
```

Exigir fila real e processos distintos na prova de persistência. Completar os
gates comuns e a skill antes de marcar a API como pronta. Próxima fase: 02.
