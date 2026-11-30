# Estado Do Servidor De Conhecimento

Atualizado em: 2026-11-30.

## Próxima Ação

Executar a [fase 02 — Fonte e contratos](02-source-revisions.md): confrontar o
acervo externo com os consumidores atuais do app, fechar o contrato da fonte e
implementar sua captura por job. A fase 01 está concluída, com gates específicos,
comuns e gerais aprovados. A geração DuckDB pertence à fase 03.

O contexto de execução é este state, o [índice](README.md), os
[contratos comuns](contracts.md), o arquivo da fase atual e o
[ADR 001](adr/001-rails-owns-pipeline.md). Para o empacotamento, ler também o
[ADR 002](adr/002-local-container-packaging.md). As dependências são fases
aprovadas; não executar DuckDB antes do aceite da API e da fonte.

## Estado Verificado

- [apps/hub-server](../../../apps/hub-server/README.md) possui API Rails, configuração,
  schema canônico, autenticação Bearer e Solid Queue persistente.
- Ruby `4.0.10`, Rails `8.1.4.1`, Bundler/RubyGems `4.0.20`, SQLite3 `2.10.2`,
  Puma `8.1.3`, Solid Queue `1.7.2`, RuboCop `1.93.0` e Rails Omakase `1.1.0`.
  Ruby é gerenciado pelo mise; dependências e checksums estão no lockfile.
- Um SQLite por ambiente contém registros operacionais e fila, compartilhando o
  pool primário. Enqueue participa da transação; erro ou retorno falso impede `202`.
- Configuração vem do ambiente; credenciais, raízes, bancos, logs e temporários
  ficam fora do Git. O schema é carregado explicitamente somente em banco vazio.
- `/up` e `/admin/status` funcionam em development e production. O comando
  `bin/rails server` usa loopback por padrão; web e worker são processos distintos.
- Os testes usam raízes, credenciais e bancos temporários. O acervo externo em
  `../veterinary-clinic-data/knowledge` permanece intacto; não houve publicação.
- O app ainda importa defaults e cria/popula `system` e `system_media`.
  Sua substituição pertence à fase 08: build sem catálogo, obtenção posterior pela
  API e uso offline após a instalação do pacote compatível no idioma escolhido.
- A auditoria `knowledge:audit -- --source <raiz>` existe; não é o pipeline Rails.
- Docker/Kamal são entregas da fase 10; VPS e CI do executável permanecem futuras.

## Fases

| Fase | Estado | Evidência |
| --- | --- | --- |
| 01 — API Rails | Concluída | 17 testes/177 assertions Rails; 14 checagens da skill geral PASS |
| 02 — Fonte e contratos | Pendente | — |
| 03 — Build DuckDB pelo worker | Pendente | — |
| 04 — Markdown e mídia | Pendente | — |
| 05 — Acervo completo e escala | Pendente | — |
| 06 — Delta | Pendente | — |
| 07 — Publicação Rails | Pendente | — |
| 08 — Consumo no app | Pendente | — |
| 09 — Atualização incremental | Pendente | — |
| 10 — Imagem Docker, Kamal e ensaio local | Pendente | — |

## Decisões A Fechar Na Fase Responsável

- 02: formato canônico da fonte, revisão estável, validador e matriz de identidades.
- 03: versões Python/DuckDB e protocolo fechado do processo interno.
- 04: parser Markdown, renderização e formatos de mídia aceitos.
- 06: codec único, prova final e medições de delta.
- 07: assinatura assimétrica e contrato completo de distribuição.
- 10: versões Docker/Buildx/Kamal, imagem base, arquitetura e configuração do ensaio.
- Implantação futura: VPS, domínio/HTTPS, SSH e registry, quando solicitados.

## Memória De Execução — Fase 01

Em `apps/hub-server`, via `mise exec --`, todos com saída `0`:

| Comando | Resultado |
| --- | --- |
| `bundle check` | PASS: gems instaladas conforme o lockfile |
| `bin/rails hub:db:init` | PASS: schema canônico criado em banco temporário vazio |
| `ruby -e 'tests = Dir["test/**/*_test.rb"].sort; abort "Nenhum teste Rails encontrado" if tests.empty?; exec("bin/rails", "test", *tests)'` | PASS: 17 testes, 177 assertions, zero falhas/erros/skips |
| `bin/rails zeitwerk:check` | PASS |
| `bin/jobs check` | PASS: configuração Solid Queue válida |
| `bin/rubocop` | PASS: 26 arquivos, zero offenses |

A skill [$validate-workspace](../../../.agents/skills/validate-workspace/SKILL.md)
inclui essas seis checagens no gate geral. A descoberta abrange todos os arquivos
`test/**/*_test.rb`. Bundler usa o lockfile congelado, sem instalação automática;
raízes, banco operacional, credenciais e cache do RuboCop são temporários.

A prova usa HTTP, reinício real da web e `bin/jobs` com processos separados.
O job aguarda com worker parado, sobrevive ao reinício e executa em outro PID.
Falha real de inserção na fila e abort do enqueue revertem o registro operacional
sem responder sucesso. Testes adicionais cobrem autenticação, secrets, falha de
conexão, schema, constraints e isolamento dos caminhos.

Ensaio adicional com bancos temporários: `bin/rails server` em development e
production atende saúde e status autenticado, escutando exclusivamente em loopback.
O adapter confirma `journal_mode=wal` e `foreign_keys=1`.

### Gate Geral — Validate Workspace

Executado da raiz, em sequência, com Node `22.21.1`, pnpm `11.28.12` e
Cargo/rustc `1.95.0`. Usou instalações existentes, Cargo offline e pnpm sem
instalação automática nem troca de versão antes dos scripts. Não instalou
nenhuma dependência do workspace.

| Comando | Estado | Saída e evidência |
| --- | --- | --- |
| `git diff --check` | PASS | `0` |
| `pnpm check` | PASS | `0`; zero erros/warnings Svelte |
| `pnpm test:run` | PASS | `0`; 37 arquivos, 211 testes |
| `pnpm build` | PASS | `0`; build Vite gerado |
| `cargo fmt --all -- --check` | PASS | `0` |
| `cargo check --workspace --all-targets` | PASS | `0` |
| `cargo clippy --workspace --all-targets -- -D warnings` | PASS | `0`; zero apontamentos |
| `cargo test --workspace --all-targets` | PASS | `0`; 38 testes, zero falhas/ignorados |

### Correções E Aceite

As correções autorizadas removem empréstimos redundantes, simplificam condições
e usam `std::io::Error::other` no Tauri. `StorageDomain` usa os nomes Rust
`Data`, `Media` e `Logs`, com todos os consumidores ajustados. Os valores
serializados e de armazenamento são `userData`, `userMedia` e `userLogs`.
O teste `replication::types::tests::storage_domains_use_canonical_transport_names`
confere serialização, desserialização e conversão desses identificadores.

Validação diretamente afetada: `cargo test -p vet-engine --lib`, com 38 testes
aprovados, e Clippy estrito do workspace aprovado. O gate Rails, Zeitwerk e
RuboCop também foram aprovados. A suíte geral completa passou nas 14 checagens
dos blocos Ruby/Rails e Node/Rust. Não existem falhas, bloqueios ou comandos
omitidos nessa validação.

O `git status --short` permaneceu igual antes/depois da suíte; nenhuma ferramenta
de validação alterou arquivos rastreados. Logs e resultados estão temporariamente
em `/tmp/knowledge-phase01-validation/` para Node/Rust e em
`/tmp/knowledge-workspace-ruby-validation/` para Ruby/Rails. O resumo persistente
é este state.
