# Estado Do Servidor De Conhecimento

Atualizado em: 2026-11-30.

## Próxima Ação

Executar a [fase 03 — Build DuckDB](03-duckdb-build.md) a partir de uma revisão
validada, pelo worker Rails. A fase 02 está concluída: 30 testes específicos e
os 14 gates gerais PASS, incluindo 47 testes Rails. A dependência aprovada
`json_schemer 2.5.0` está instalada e fixada no lockfile.

O contexto é este state, o [índice](README.md), os [contratos comuns](contracts.md),
o arquivo da fase atual e o [ADR 001](adr/001-rails-owns-pipeline.md). A fase 03
fecha versões Python/DuckDB e o protocolo do processo antes de instalar ou executar.

## Estado Verificado

- [apps/hub-server](../../../apps/hub-server/README.md) opera API Rails e worker
  Solid Queue em processos distintos, inclusive localmente.
- Ruby `4.0.10`, Rails `8.1.4.1`, Bundler/RubyGems `4.0.20`, SQLite3 `2.10.2`,
  Puma `8.1.3`, Solid Queue `1.7.2`, JSONSchemer `2.5.0`, RuboCop `1.93.0` e
  Rails Omakase `1.1.0`. Ruby usa mise; gems e checksums constam no lockfile.
- O SQLite operacional contém execuções, revisões e a fila no mesmo pool primário.
  A criação da execução e o enqueue pertencem à mesma transação. Erro ou abort
  do enqueue reverte ambos; a API não responde `202` para uma gravação parcial.
- O schema canônico é carregado explicitamente somente em banco vazio. Não há
  migrations, conversores de dados privados ou preparo automático no boot.
- `GET /up`, `GET /admin/status`, `POST /admin/source-revisions` e
  `GET /admin/runs/:id` estão implementados. Administração usa Bearer; o servidor
  escuta loopback por padrão. Credenciais e dados operacionais ficam fora do Git.
- Fonte e estado são raízes externas e disjuntas. O produtor usa Linux,
  descritores de diretórios e `NOFOLLOW` para impedir escapes durante a leitura.
- [Contratos e matriz](../../../apps/hub-server/contracts/README.md) definem
  registros JSON tipados em arrays por domínio, traduções, taxonomias, seções
  Markdown, relações e mídia. JSONSchemer valida 2020-12 com regex ECMA e refs
  locais; o parser Ruby rejeita chaves duplicadas e UTF-8 inválido.
- `source.json` sela caminhos, tamanhos e SHA-256. O worker confronta a fonte
  completa antes/depois da cópia em blocos e valida seus registros e vínculos.
  O staging recebe somente leitura antes do rename atômico no mesmo pai.
- Um diretório final só é reutilizado após verificar novamente inventário e
  hashes. Isso cobre interrupção entre fechamento do diretório e commit no banco.
  Uma pasta incompleta ou uma execução interrompida não representa sucesso.
- A operação registra o commit separadamente do digest da fonte. Web e worker
  usam `HUB_CODE_REVISION`; o worker recusa trabalhos de outro commit. A consulta
  reflete falhas registradas pelo Solid Queue sem sobrescrever sucesso concluído.
- Falhas de dados indicam arquivo relativo e registro, quando disponíveis,
  sem expor valores, segredos ou caminhos absolutos.
- O DDL público possui 24 tabelas `STRICT`, PKs não nulas, FKs, checks e índices.
  Textos são materializados por idioma; mídia é descrita no SQLite e seus bytes
  ficam externos por SHA-256. Hash físico e proveniência global não ficam no banco.
- Os testes usam fixtures, credenciais e bancos temporários. O acervo real em
  `../veterinary-clinic-data/knowledge` permanece intacto. Sua reorganização
  completa pertence à fase 05. Nenhum catálogo foi publicado aos clientes.
- O app usa seus defaults e gera `system`/`system_media`. A substituição é da
  fase 08: build sem catálogo, obtenção posterior pela API e uso offline após
  instalar o pacote compatível no idioma escolhido.
- Docker/Kamal e ensaio local são da fase 10. VPS e CI do executável permanecem
  futuras; GitHub Actions → R2 → site é independente deste servidor.

## Identidades Fechadas

A auditoria confronta o acervo com defaults, tipos e repositories do app:

- todos os 62 produtos, 12 fabricantes, uma condição e três protocolos conservam
  seus UUIDs; os dois princípios ativos dos defaults existem entre os 17 autorais;
- as 408 raças possuem IDs únicos e correspondência com termo e perfil no acervo;
  todas as origens resolvem lugares existentes;
- IDs de espécie/raça selecionados pelo app são IDs canônicos dos termos;
  perfis de vida conservam UUIDs próprios e apontam para esses termos em `taxonId`;
- a fase 05 materializa essas identidades nos dados autorais; a geração não
  deriva IDs de nomes, traduções, caminhos ou ordem;
- não há camada de aliases nem conversão de referências privadas. Qualquer
  necessidade de alterar dados privados depende de solicitação específica.

## Fases

| Fase | Estado | Evidência |
| --- | --- | --- |
| 01 — API Rails | Concluída | Saúde em development/production, loopback, fila persistente e rollback; gates aprovados |
| 02 — Fonte e contratos | Concluída | 30 testes específicos; 47 testes Rails e os 14 gates gerais PASS; DDL validado no produtor/engine |
| 03 — Build DuckDB pelo worker | Pendente | — |
| 04 — Markdown e mídia | Pendente | — |
| 05 — Acervo completo e escala | Pendente | — |
| 06 — Delta | Pendente | — |
| 07 — Publicação Rails | Pendente | — |
| 08 — Consumo no app | Pendente | — |
| 09 — Atualização incremental | Pendente | — |
| 10 — Imagem Docker, Kamal e ensaio local | Pendente | — |

## Decisões Da Próxima Fase Responsável

- 03: versões Python/DuckDB e protocolo fechado do processo interno.
- 04: parser Markdown, renderização e validação dos formatos de mídia.
- 05: materialização de todo o acervo e medição em gigabytes, incluindo memória
  usada na validação de metadados. Os testes atuais não provam essa escala.
- 06: codec único, prova final e medições de delta.
- 07: assinatura assimétrica e contrato de distribuição.
- 10: versões Docker/Buildx/Kamal, imagem base, arquitetura e ensaio local.
- Implantação futura: VPS, domínio/HTTPS, SSH e registry, quando solicitados.

## Evidências Da Fase 02

| Checagem | Resultado |
| --- | --- |
| Meta schemas 2020-12 | PASS: os sete arquivos de schema; refs locais e regex ECMA |
| `mise exec -- bin/rails test test/integration/source_revisions_test.rb test/services/source_contract_test.rb test/models/knowledge_run_test.rb` | PASS: 30 testes, 362 assertions, zero falhas/erros/skips |
| SQLite nativo do produtor | PASS: arquivo fechado, reaberto somente leitura, constraints e integridade |
| `cargo test -p vet-engine --test knowledge_catalog_contract` | PASS: 2 testes do DDL na versão SQLite do engine |

A prova usa HTTP e worker reais. Enfileira com worker parado, reinicia a web,
consulta a execução e fecha a revisão pelo worker separado. Testa idempotência
concorrente, conflito de payload, rollback com falha real da fila e abort do
callback; fonte ausente, arquivo ausente/placeholder, symlink, traversal,
locale ausente, IDs duplicados, referências e ciclos. Exercita alteração após a
cópia, falta de espaço por injeção na escrita, limites e bytes maiores que um
buffer; não enche o disco do host. Confere hashes, permissões de somente leitura,
limpeza do staging, reuso após interrupção entre rename/commit e recusa de
snapshot corrompido. Também prova rejeição de outro commit no worker e projeção
de falha da fila sem sobrescrever um sucesso já registrado.

## Gate Geral — Validate Workspace

Executado após o gate específico, com Node `22.21.1`, pnpm `11.28.12`,
Cargo/rustc `1.95.0` e as versões Ruby/Rails acima. Usou instalações locais,
Cargo offline, pnpm sem instalação/troca automática e Bundler congelado. Bancos,
raízes, credenciais e cache do RuboCop são temporários e foram removidos.

| Comando | Estado | Evidência |
| --- | --- | --- |
| `git diff --check` | PASS | Sem problemas de whitespace |
| `pnpm check` | PASS | Zero erros/warnings Svelte |
| `pnpm test:run` | PASS | 37 arquivos, 211 testes |
| `pnpm build` | PASS | Build Vite gerado |
| `cargo fmt --all -- --check` | PASS | Formatação aprovada |
| `cargo check --workspace --all-targets` | PASS | Todos os targets |
| `cargo clippy --workspace --all-targets -- -D warnings` | PASS | Zero apontamentos |
| `cargo test --workspace --all-targets` | PASS | 38 testes unitários e 2 testes do DDL |
| `mise exec -- bundle check` | PASS | Gems conforme o lockfile |
| `mise exec -- bin/rails hub:db:init` | PASS | Schema em banco temporário vazio |
| Descoberta e execução de `test/**/*_test.rb` via Ruby/Rails | PASS | 47 testes, 540 assertions, zero falhas/erros/skips |
| `mise exec -- bin/rails zeitwerk:check` | PASS | Carregamento aprovado |
| `mise exec -- bin/jobs check` | PASS | Configuração da fila válida |
| `mise exec -- bin/rubocop` | PASS | 42 arquivos, zero offenses |

Não há checagens exigidas com falha, bloqueadas ou omitidas. O `git status --short`
permaneceu igual antes/depois de cada bloco; as ferramentas não alteraram arquivos
rastreados. Logs e resultados temporários: `/tmp/knowledge-phase02-validation/`,
com o bloco Ruby/Rails em `ruby/`. O resultado foi apresentado antes do aceite.
