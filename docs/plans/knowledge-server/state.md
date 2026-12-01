# Estado Do Servidor De Conhecimento

Atualizado em: 2026-11-30.

## Próxima Ação

Implementar a [fase 06 — Formato incremental](06-incremental-format.md): fechar
um codec de delta, provar sua aplicação e medir o resultado. As fases 01–05 estão
concluídas. O acervo externo gera os seis SQLite pelo servidor; os gates específicos
e os 14 gates da skill `validate-workspace` estão `PASS`, sem testes ignorados.

O contexto é este state, o [índice](README.md), os [contratos comuns](contracts.md),
a fase 06 e o [ADR 001](adr/001-rails-owns-pipeline.md). Publicação, consumo pelo
app e empacotamento permanecem nas fases seguintes.

## Estado Verificado

- [apps/hub-server](../../../apps/hub-server/README.md) opera API e worker Rails em
  processos separados. Administração usa Bearer, `no-store` e loopback por padrão.
- Ruby `4.0.10`, Rails `8.1.4.1`, Bundler/RubyGems `4.0.20`, SQLite3 `2.10.2`,
  Puma `8.1.3`, Solid Queue `1.7.2`, JSONSchemer `2.5.0`, RuboCop `1.93.0` e
  Rails Omakase `1.1.0`, Commonmarker `2.10.1` e Marcel `1.2.1`; gems e checksums
  fixados no lockfile.
- Python `3.14.10` instalado pelo mise, DuckDB `2.0.1`, Ruff `0.17.6` e Mypy
  `2.4.1` na `.venv` privativa autorizada. Oito packages têm versões e SHA-256
  dos wheels fixados para CPython 3.14/Linux x86_64. O SQLite Python é `3.54.1`.
  Outra arquitetura exige fechar seus hashes na preparação da imagem.
- O banco operacional contém execuções, revisões, releases e Solid Queue no mesmo
  pool primário. Criação de execução e enqueue são uma transação. Falha real da
  fila ou abort do callback reverte ambos. Não há segundo scheduler ou ledger.
- O schema canônico cria somente bancos vazios. Não há migrations, preparo de
  schema no boot, conversores de dados privados ou caminhos de compatibilidade.
- Rotas: `GET /up`, `GET /admin/status`, `POST /admin/source-revisions`,
  `POST /admin/builds`, `GET /admin/runs/:id` e `GET /admin/releases/:id`.
  Revisão desconhecida é `404`; idempotência liga operação, chave e payload.
  Locales do build são um conjunto explícito ordenado; não há fallback de idioma.
- Fonte e estado são raízes externas e disjuntas. `source.json` sela inventário,
  tamanhos e SHA-256. A captura verifica/copia todos os bytes, valida dados e
  vínculos e confronta a fonte novamente antes do fechamento atômico e do ledger.
  Um snapshot existente só é reutilizado após verificar seu inventário e hashes.
- O produtor Linux percorre descritores com `NOFOLLOW`, inclusive em componentes
  intermediários. Symlinks, arquivos especiais, traversal, placeholders e arquivos
  fora do inventário são recusados. Falhas informam localização relativa quando
  disponível, sem valores inválidos, caminhos absolutos ou segredos.
- A [autoria e matriz](../../../apps/hub-server/contracts/README.md) usam arrays
  JSON tipados, referências explícitas, traduções completas, taxonomias, seções
  Markdown e mídia. JSONSchemer valida 2020-12 com refs locais e regex ECMA;
  o parser Ruby rejeita chaves duplicadas e UTF-8 inválido.
- O [processo interno](../../../apps/hub-server/pipeline/README.md) recebe JSON
  fechado do worker e devolve relatório estruturado. Não recebe credenciais,
  caminhos da requisição HTTP ou a fonte sincronizada mutável. DuckDB lê JSON
  com tipos explícitos; SQL faz as projeções e `sqlite3` insere lotes no DDL público.
  Não há extensões de exportação, NumPy/Pandas ou downloads no build.
- O worker verifica o snapshot antes/depois do filho. Um flock limita a um build
  por vez. Há limites de memória, endereço virtual, spill, arquivo, staging,
  saída e tempo; timeout/cancelamento encerra e aguarda o processo. Linux
  `PR_SET_PDEATHSIG` encerra o Python se perder o worker, inclusive por SIGKILL.
- Cada idioma recebe SQLite com 27 tabelas `STRICT`, PKs não nulas, FKs, checks e
  índices. IDs persistem; relações são tabulares e o texto já está localizado.
  O digest lógico usa dados em ordem canônica e REAL como IEEE-754 big endian;
  fonte global, caminhos de autoria/máquina, release, commit e datas ficam fora
  desse digest/SQLite.
- O Python fecha e reabre os arquivos somente leitura para checar integridade e
  FKs. Rails repete essas provas com seu SQLite nativo e verifica DDL, metadados,
  digest lógico, nomes, idiomas, tamanhos e hashes físicos. O relatório externo
  registra proveniência e versões. Rename no mesmo pai fecha o diretório somente
  leitura antes da transação que registra release e sucesso.
- Staging interrompido é removido sob o lock. Diretório final sem commit não vira
  sucesso por existir. A consulta projeta falhas do Solid Queue; repetir job ou
  chave concluída não gera outra release. FK composta liga resultado à execução,
  fonte, commit e locales. Releases registradas são imutáveis.
- Seções, documentos, assets, mídia e vínculos usam o mesmo build. O
  [contrato editorial](../../../apps/hub-server/contracts/editorial.md) fecha
  CommonMark/GFM, links e formatos. Rails recusa HTML cru, imagens remotas,
  referências inexistentes e MIME divergente. Preserva Markdown e gera HTML.
  Objetos são copiados em blocos para `objects/<ambiente>/<sha256>`, conferidos
  antes de reutilizar e compartilhados entre idiomas/releases. `media.json`
  inventaria os objetos; o relatório registra seu digest, tamanho e contagens.
  A projeção é comparada com os JSONL selados antes do fechamento.
- Os testes usam fixtures e bancos/credenciais temporários. A fonte real em
  `../veterinary-clinic-data/knowledge` contém somente `source.json` e seus
  arquivos. JSON usa arrays tipados, IDs/pais/posições explícitos e traduções por
  idioma; os documentos foram separados em seções preservando todos os bytes.
  O guia e modelos editoriais ficam ao lado de `knowledge/`. A cópia integral da
  pasta de entrada está em `../veterinary-clinic-data/backups/knowledge-20261201-015322`.
  Não há conteúdo publicado aos clientes.
- O app mantém seus consumidores até a fase 08. O estado final é build sem
  catálogo, obtenção posterior do pacote compatível no idioma escolhido e uso
  offline após instalá-lo. O app não recebe DuckDB.
- Docker/Kamal e ensaio local pertencem à fase 10. VPS e CI do executável são
  futuras; GitHub Actions → R2 → site é independente do servidor de conteúdo.

## Identidades Fechadas

A auditoria confronta acervo, defaults, tipos e repositories do app:

- os 62 produtos, 12 fabricantes, uma condição e três protocolos conservam UUIDs;
  os dois princípios ativos dos defaults existem entre os 17 registros autorais;
- as 408 raças têm IDs únicos e correspondência com termo e perfil no acervo;
  todas as origens resolvem lugares existentes;
- referências de espécie/raça usam IDs canônicos dos termos; perfis conservam
  UUIDs próprios e apontam para esses termos em `taxonId`;
- a autoria materializa essas identidades. A geração não deriva IDs
  de nome, tradução, pasta ou posição. Não há conversão de referências privadas;
  qualquer necessidade dessa conversão depende de solicitação específica.

## Fases

| Fase | Estado | Evidência |
| --- | --- | --- |
| 01 — API Rails | Concluída | HTTP, configuração, persistência e fila com rollback |
| 02 — Fonte e contratos | Concluída | Captura imutável, validação e identidades auditadas |
| 03 — Build DuckDB pelo worker | Concluída | Build real, SQLite Ruby/rusqlite, integridade e supervisão |
| 04 — Markdown e mídia | Concluída | 27 testes específicos, SQLite Ruby/rusqlite, objetos compartilhados e 14 gates gerais PASS |
| 05 — Acervo completo e escala | Concluída | Acervo real/seis idiomas, dois ensaios em gigabytes e 14 gates gerais PASS |
| 06 — Delta | Pendente | — |
| 07 — Publicação Rails | Pendente | — |
| 08 — Consumo no app | Pendente | — |
| 09 — Atualização incremental | Pendente | — |
| 10 — Imagem Docker, Kamal e ensaio local | Pendente | — |

## Decisões Da Próxima Fase Responsável

- 06: codec único, prova final e medições de delta.
- 07: assinatura assimétrica e contrato de distribuição.
- 10: Docker/Buildx/Kamal, imagem base, arquitetura e ensaio local; conferir hashes
  dos wheels para a arquitetura escolhida.
- Implantação futura: VPS, domínio/HTTPS, SSH e registry, quando solicitados.

## Implementação Da Fase 05

- Autoria externa: 598 entidades, 994 termos, 77 seções, 3588 traduções e 388
  associações. Todos os bytes dos documentos foram preservados na separação por
  seção. Os títulos vêm das traduções do app. Rótulos e textos demonstrativos
  são preservados; a validação técnica não certifica qualidade linguística/clínica.
- Espécies/raças declaram os IDs canônicos; perfis conservam seus UUIDs. Os demais
  termos possuem IDs explícitos persistentes. Regiões apontam para lugares, e
  `variable_origin` conserva a semântica do lugar de origem variada.
- Métricas incluem comprimento e períodos em minutos/horas/dias/semanas/meses/anos,
  com DDL e SQL explícitos. Os fixtures exercitam esses campos nos seis idiomas.
- `SourceRecords` percorre um JSON por vez. A validação conserva índices limitados
  e máscaras de cobertura de idioma, sem guardar todos os textos traduzidos.
  Limites: 10.000 linhas/arquivo, 1.000.000/revisão, 128 KiB/registro e 64 MiB
  de registros indexados. O watchdog cobre a validação Ruby e o digest do SQLite.
- `hub:source:seal` atualiza atomicamente tamanhos/hashes dos caminhos declarados;
  `hub:source:audit` verifica bytes antes/depois, contratos e cobertura. O comando
  pnpm delega ao Rails com estado/credenciais temporários. O auditor tem somente
  o contrato canônico. Guias e relatórios ficam fora da raiz inventariada.
- DuckDB usa armazenamento privativo, dois threads de consulta e dois de I/O.
  JSONL usa lotes de até 8 MiB ou um registro limitado a 32 MiB. A projeção de
  documentos passa por um SQLite temporário de até 2 GiB, contado no staging,
  antes da cópia por PK para o SQLite público. Processa um idioma por vez.
  O [contrato de escala](../../../apps/hub-server/contracts/corpus.md) fecha os
  limites; mídias não são duplicadas por idioma.
- O monitor de disco contabiliza os temporários visíveis de `.spill`. Tolera
  somente o desaparecimento dessa área entre a listagem e o stat; artefatos
  ausentes fora dela e symlinks são recusados. Seis regressões determinísticas
  cobrem a corrida, o prefixo exato, a integridade e o orçamento compartilhado.

## Evidências Da Fase 05

| Comando/prova | Estado | Resultado |
| --- | --- | --- |
| `mise exec -- bin/rails test test/integration/corpus_build_test.rb test/integration/scale_build_test.rb` | PASS | 3 testes, 3886 assertions, zero falhas/erros/skips |
| `mise exec -- bin/rails test test/services/corpus_contract_test.rb test/services/source_records_test.rb test/services/source_manifest_test.rb test/services/source_contract_test.rb` | PASS | 26 testes, 160 assertions, zero falhas/erros/skips |
| `mise exec -- bin/rails test test/services/pipeline_process_test.rb test/jobs/knowledge_build_job_test.rb` | PASS | 20 testes, 146 assertions, zero falhas/erros/skips |
| Prova complementar do acervo real por HTTP/fila | PASS | 1 teste, 14295 assertions; seis SQLite, IDs, nomes, aliases, termos, seções e 408 raças conferidos |
| `pnpm knowledge:audit -- --source ../veterinary-clinic-data/knowledge` | PASS | Launcher delega ao auditor Rails; 598 traduções por idioma e inventário íntegro |
| `pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'` | PASS | 4 testes |
| `pipeline/.venv/bin/ruff check pipeline` | PASS | Sem apontamentos |
| `pipeline/.venv/bin/mypy --strict pipeline/src` | PASS | Tipagem estrita aprovada |

Revisão real: `6109b4a027afe62faca91393cb51d8dced33643e6f4ef7da07ac1ddca6aeb23e`.
Captura: `1fbaec98-03ca-4eb2-9f61-9fbe1de46626`.
Build/release: `0882ccbe-c89c-415b-a126-6288221f1b0b`.
Relatório e SQLite: `/tmp/knowledge-phase05-corpus/real-build.json` e
`/tmp/knowledge-phase05-corpus/artifacts/0882ccbe-c89c-415b-a126-6288221f1b0b/`.
O build usa `codeRevision` `79620f3e8f8dcb54cefa65d6c52eb9f579e50a76`,
commit da implementação, incluindo a correção do monitor em `58fbeae`.
Não há publicação para clientes nem credenciais operacionais nesse ensaio.

O perfil específico escreve fisicamente 1.0078125 GiB de Markdown distribuído
nos seis idiomas e 1 GiB de oito mídias distintas, com dois usos cada. Cada locale
possui 172 documentos; os sete SQLite das duas releases referenciam somente oito
objetos. A prova de erro em um locale preserva a release anterior completa.

Máquina: Intel Core i5-12450H, 12 CPUs lógicas, 32570124 KiB de RAM; `/tmp` em
`tmpfs`. RSS amostrado a cada 100 ms, disco a cada segundo. A tabela registra a
repetição aprovada dentro da suíte geral. Os dois ensaios completos passam sem
alterar os limites. O filesystem do ensaio não permite extrapolar tempos para
SSD ou VPS nem representa o consumo total de RAM de um host que use tmpfs.

| Operação | Tempo | RSS agregado supervisor/worker/Python | RSS web | Maior tempo de status |
| --- | --- | --- | --- | --- |
| Captura | 26,522 s | 387,76 MiB | 113,34 MiB | 8 ms |
| Um idioma | 43,041 s | 547,27 MiB | 113,93 MiB | 21 ms |
| Seis idiomas | 136,702 s | 503,55 MiB | 135,56 MiB | 21 ms |

Fonte alocada e snapshot: 2056,29 MiB cada; objetos: 1024 MiB;
duas releases (sete SQLite): 2415,45 MiB; pico de staging no build de seis: 4301,52 MiB.
O relatório registra I/O por processo/execução. São picos de cada parcela,
não uma medição simultânea de ocupação total.
RSS e staging ficam abaixo das metas nesse ensaio. Os limites permanecem
512 MiB no DuckDB, 1 GiB de RSS agregado, 4 GiB de endereço/spill, 2 GiB por
arquivo do filho/SQLite, 8 GiB de staging e 600 s por build. Mídias continuam
limitadas a 8 GiB/arquivo e a fonte a 64 GiB. O teste integra a suíte normal,
sem opt-out. Os dados sintéticos são removidos ao encerrar.

## Gate Geral — Validate Workspace

Executado após o gate específico, com Node `22.21.1`, pnpm `11.28.12`,
Cargo/rustc `1.95.0` e as versões Ruby/Rails acima. Cargo offline, pnpm sem troca
ou instalação automática, Bundler congelado. Raízes, credenciais, bancos e cache
Ruby são temporários e removidos ao encerrar.

| Comando | Estado | Evidência |
| --- | --- | --- |
| `git diff --check` | PASS | Sem problemas de whitespace |
| `pnpm check` | PASS | Zero erros/warnings Svelte |
| `pnpm test:run` | PASS | 37 arquivos, 211 testes |
| `pnpm build` | PASS | Build Vite gerado |
| `cargo fmt --all -- --check` | PASS | Formatação aprovada |
| `cargo check --workspace --all-targets` | PASS | Todos os targets |
| `cargo clippy --workspace --all-targets -- -D warnings` | PASS | Zero apontamentos |
| `cargo test --workspace --all-targets` | PASS | 38 testes unitários e 2 testes de DDL |
| `mise exec -- bundle check` | PASS | Gems conforme o lockfile |
| `mise exec -- bin/rails hub:db:init` | PASS | Banco temporário vazio |
| `mise exec -- ruby -e 'tests = Dir["test/**/*_test.rb"].sort; abort "Nenhum teste Rails encontrado" if tests.empty?; exec("bin/rails", "test", *tests)'` | PASS | 111 testes, 5484 assertions; zero falhas/erros/skips |
| `mise exec -- bin/rails zeitwerk:check` | PASS | Carregamento aprovado |
| `mise exec -- bin/jobs check` | PASS | Configuração da fila válida |
| `mise exec -- bin/rubocop` | PASS | 78 arquivos, zero offenses |

O `git status --short` permaneceu igual antes/depois de cada bloco; as ferramentas
não alteraram arquivos rastreados. Não houve instalação de dependências. Logs e
resultados: `/tmp/knowledge-phase05-validation/`, com o bloco Ruby em `ruby/`.
O relatório integral de escala desse bloco é
`/tmp/knowledge-scale-f8af4d56-e1f4-41a4-b565-c5eb29d6eaea.json`.
O perfil específico está em
`/tmp/knowledge-scale-80e1ee28-dc1b-414f-b02e-a510021879d4.json`.
Todos os 14 gates estão `PASS`; o resultado foi apresentado antes do fechamento
da fase. As correções e os commits seguem a autorização do usuário.
