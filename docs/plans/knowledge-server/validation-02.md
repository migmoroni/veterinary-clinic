# Validação 02 — Contratos, Validador Instalado E SQLite

Data: 2026-12-04. Resultado: **PASS**.

## Entrega

O [contrato SQLite](../../../../veterinary-clinic-data/docs/knowledge-sqlite-contract.md) fecha versão 2, identidades globais/locais,
precisão, locale, digest, referências privadas e templates. O
[DDL único proposto](contracts/catalog.sql) contém 81 tabelas STRICT/WITHOUT ROWID,
PKs não nulas, FKs tipadas/qualificadas, checks, índices e restrições de locale.
SHA-256 dos bytes: `f233a676883c212b93a7fad50c49c0cee79ec51c226317b470c2fda492d8082c`.
A [matriz](contracts/catalog-fields.json) associa 34 campos comuns e 252 dos
13 perfis a destinos concretos, relações e 100 consultas executáveis.

A [auditoria dos consumidores](app-consumers.md) identifica consultas, tipos e
constraints privados a ajustar na fase 08. IDs textuais públicos não são
convertidos implicitamente dos UUID atuais. Clinical é materializado em cópias
privadas independentes. Nenhuma migration ou alteração do app foi implementada.

Captura, build, revisão e supervisão têm schemas operacionais fechados em
[contracts/](contracts/). A revisão inclui editorial selecionado, taxonomias,
registro de seções, LICENSE e identidade completa do motor. A seleção é explícita,
com dependências declaradas. Proveniência permanece externa ao digest localizado.

## Artefato Fixado E Invocação

[validator.lock.json](../../../apps/hub-server/pipeline/validator.lock.json) fixa
`vet-knowledge 0.1.0`, protocolo 1, código
`50d6d088ac6c1011408ad86845b8beaca90f1c64`, 106.548 bytes e SHA-256
`748b0a664a46703b5df1a510368f16185cc46841766bd34e14b010ebcd08201a`.
Digest normativo: `9ac2e085e575dee8621b65c9a0e9f88bec7349a2bcb971c31b18054be0795008`.
Digest das entradas: `7aaf7315cac102da57f38d9980b909b171aba0332d2a08093de3d839ed556f39`.
O descritor tem 19.370 bytes e SHA-256
`d750fced916f8e4aaa0f6f3c11bf33e14126c86ad3b419bbcfc982e8f3058f39`.

Oito dependências de runtime e seus wheels, nove recursos do protocolo e o wheel
DuckDB 2.0.1 estão fixados por tamanho/hash. O preparo reproduz os artefatos locais
sem instalar ou baixar. Instalações nas duas venvs dos dados e na venv do hub foram
explicitamente autorizadas e realizadas offline, sem Python global ou editable.
O [guia operacional](../../../apps/hub-server/pipeline/validator.md) documenta preparo,
instalação separada, invocação e contexto do futuro build da imagem.

O supervisor confere identidade/status/exit code/modo, limita stdin/stdout/stderr,
RSS agregado, tempo e grupo de processos. O launcher Linux protege contra perda
do worker. Falhas de transporte, dependência, identidade, processo e fonte são
distintas. Reports completos valid/invalid são persistidos atomicamente.
JSONSchemer usa os schemas de protocolo instalados e contratos operacionais;
as regras autorais permanecem no pacote Python.

## Gates Específicos

| Prova | Resultado |
| --- | --- |
| Novos testes Rails de conformidade, invocação e catálogo | PASS — 31 testes, incluídos na suíte completa |
| Corpus separado de conformidade | PASS — 15 casos, reports completos e identidade exatos |
| Exemplos de produção originais | PASS — 12 composições e todos os 13 perfis, sem rede/checkout nos subprocessos |
| Matriz, DDL e SQLite Ruby | PASS — 286 mapeamentos e 100 consultas, relações globais/locais e duas traduções |
| `cargo test -p vet-engine --test knowledge_catalog_contract` | PASS — cinco testes, incluindo três do DDL proposto e preparo das consultas em rusqlite |
| `pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'` | PASS — 12 testes |
| Ruff lint e format do pipeline e preparador | PASS — configuração existente, sem supressões |
| `pipeline/.venv/bin/mypy --strict pipeline/src script/prepare_validator_artifacts.py` | PASS — quatro arquivos |
| Gates offline dos dados após licença | PASS — 22 testes de pacote, 19 de distribuição, 15 casos em três interfaces e reprodução |

Os casos adversos cobrem dependência/identidade incompatíveis, recursos alterados,
pedido máximo de 100 mil IDs, truncamento explícito dos diagnósticos, timeout,
cancelamento, saída parcial/excessiva, sinais e morte do worker. O DDL recusa
perfis/FKs incorretos e números não canônicos, distingue NULL, nomes repetidos,
Unicode, ordem dos templates e direitos. Páginas taxonômicas e mídia têm relações
próprias, sem inferência pela pasta.

A prova numérica faz JSON original → joins DuckDB → SQLite com comparação decimal
exata: fração de 39 dígitos, inteiro maior que 2^53, mil dígitos e expoentes ±10.000.
O leitor JSON do DuckDB pode arredondar números mesmo como JSON/VARCHAR. A solução
omite folhas numéricas da leitura tipada e as relaciona por coeficiente/expoente
em tabela técnica limitada ao lote. Não reescreve o corpus autoral. A projeção
completa do produtor tem aceite na fase 03.

## Validate Workspace

Skill: [validate-workspace](../../../.agents/skills/validate-workspace/SKILL.md).
Node 22.21.1, pnpm 11.22.0, Rust/Cargo 1.95.0, mise 2026.11.15,
Ruby 4.0.10, Rails 8.1.4.1, Bundler/RubyGems 4.0.20 e Python 3.14.10.

| Comando | Resultado |
| --- | --- |
| `git diff --check` | PASS |
| `pnpm check` | PASS |
| `pnpm test:run` | PASS |
| `pnpm build` | PASS |
| `cargo fmt --all -- --check` | PASS |
| `cargo check --workspace --all-targets` | PASS |
| `cargo clippy --workspace --all-targets -- -D warnings` | PASS |
| `cargo test --workspace --all-targets` | PASS |
| `mise exec -- bundle check` | PASS |
| `mise exec -- bin/rails hub:db:init` | PASS |
| `mise exec -- ruby -e tests = Dir["test/**/*_test.rb"].sort; abort "Nenhum teste Rails encontrado" if tests.empty?; exec("bin/rails", "test", *tests)` | PASS |
| `mise exec -- bin/rails zeitwerk:check` | PASS |
| `mise exec -- bin/jobs check` | PASS |
| `mise exec -- bin/rubocop` | PASS |

Totais: 211 Vitest, 43 Rust e 143 Rails / 9047 assertions; zero falhas,
erros ou skips. Fonte/estado Rails foram temporários, com segredos efêmeros e
Solid Queue/processos reais, encerrados pelos próprios testes.

A primeira execução dentro do sandbox encontrou EPERM ao abrir sockets locais;
a execução completa com permissão passou. O gate Python encontrou formatação em
dois arquivos existentes e no novo preparador. O formatador configurado corrigiu
os três com AST idêntica; testes e suíte geral foram executados depois.
As ferramentas de validação não alteraram arquivos rastreados. As alterações
planejadas são contratos, invocador, pins, testes, documentação e essa formatação.
Os três acervos autorais permaneceram intactos.

Evidências locais: `apps/hub-server/pipeline/.artifacts/evidence/phase02/`,
com logs e resultados gerais em `workspace/`. Artefatos/exemplos de teste ficam
fora do Git em `pipeline/.artifacts/validator/`.

## Handoff

Os resultados acima comprovam os contratos e a invocação descritos neste relatório.
O [mapa de aproveitamento](phase-02-review.md) define seu uso no produtor e a
retirada da integração autoral no hub. A próxima execução é
[P01 nos dados](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/01-producer-contract.md).
H02 exige novo aceite do contrato de pacotes. Este relatório não comprova o
produtor completo, recebimento, consumo pelo app, publicação, delta ou as imagens.
