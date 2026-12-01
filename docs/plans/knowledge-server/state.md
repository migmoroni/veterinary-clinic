# Estado Do Servidor De Conhecimento

Atualizado em: 2026-11-30.

## Próxima Ação

Executar a [fase 05 — Acervo completo e escala](05-complete-catalogs-and-scale.md).
As fases 01–04 estão concluídas. O Rails opera a captura e o build de SQLite por
idioma, incluindo Markdown, HTML, relações e mídias compartilhadas por hash.
Os 27 testes específicos, as checagens Python e os 14 gates da skill
`$validate-workspace` passaram. A reorganização do acervo real e a medição em
gigabytes ainda precisam ser executadas; as fixtures não provam essa escala.

O contexto é este state, o [índice](README.md), os [contratos comuns](contracts.md),
o arquivo da fase atual e o [ADR 001](adr/001-rails-owns-pipeline.md).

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
- Os testes usam fixtures e bancos/credenciais temporários. O acervo real em
  `../veterinary-clinic-data/knowledge` permanece intacto. Sua reorganização e
  medição em gigabytes são da fase 05, incluindo memória da validação Ruby.
  As fixtures não provam essa escala. Não há conteúdo publicado aos clientes.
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
- a fase 05 materializa essas identidades na autoria. A geração não deriva IDs
  de nome, tradução, pasta ou posição. Não há conversão de referências privadas;
  qualquer necessidade dessa conversão depende de solicitação específica.

## Fases

| Fase | Estado | Evidência |
| --- | --- | --- |
| 01 — API Rails | Concluída | HTTP, configuração, persistência e fila com rollback |
| 02 — Fonte e contratos | Concluída | Captura imutável, validação e identidades auditadas |
| 03 — Build DuckDB pelo worker | Concluída | Build real, SQLite Ruby/rusqlite, integridade e supervisão |
| 04 — Markdown e mídia | Concluída | 27 testes específicos, SQLite Ruby/rusqlite, objetos compartilhados e 14 gates gerais PASS |
| 05 — Acervo completo e escala | Pendente | Próxima execução |
| 06 — Delta | Pendente | — |
| 07 — Publicação Rails | Pendente | — |
| 08 — Consumo no app | Pendente | — |
| 09 — Atualização incremental | Pendente | — |
| 10 — Imagem Docker, Kamal e ensaio local | Pendente | — |

## Decisões Da Próxima Fase Responsável

- 05: materializar todo o acervo e medir escala em gigabytes, inclusive memória
  da validação de metadados, I/O e espaço de snapshots/objetos/artefatos. Os
  limites atuais precisam dessa prova; snapshots preservam uma cópia completa
  da revisão e objetos de mídia usam seu próprio armazenamento por hash.
- 06: codec único, prova final e medições de delta.
- 07: assinatura assimétrica e contrato de distribuição.
- 10: Docker/Buildx/Kamal, imagem base, arquitetura e ensaio local; conferir hashes
  dos wheels para a arquitetura escolhida.
- Implantação futura: VPS, domínio/HTTPS, SSH e registry, quando solicitados.

## Evidências Da Fase 04

| Comando/prova | Estado | Resultado |
| --- | --- | --- |
| `mise exec -- bin/rails test test/integration/editorial_build_test.rb test/services/media_integrity_test.rb` | PASS | 14 testes, 618 assertions, zero falhas/erros/skips |
| `mise exec -- bin/rails test test/services/editorial_contract_test.rb test/services/markdown_document_test.rb test/services/editorial_projection_test.rb` | PASS | 13 testes, 134 assertions, zero falhas/erros/skips |
| `pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'` | PASS | 4 testes, zero falhas/erros/skips |
| `pipeline/.venv/bin/ruff check pipeline` | PASS | Sem apontamentos |
| `pipeline/.venv/bin/mypy --strict pipeline/src` | PASS | Tipagem estrita aprovada |
| Leitura com SQLite Ruby e `rusqlite` | PASS | Mesmos arquivos do build real solicitado por HTTP; textos, Unicode, alternativas e vínculos com assets |

As provas cobrem perfil CommonMark/GFM e referências, HTML/scripts recusados,
UTF-8 inválido, caminhos inseguros e symlinks, MIME/extensão divergentes,
checksums, falha de leitura, interrupção em blocos, falta de espaço e saída de
cópia danificada. Os dez tipos MIME do contrato têm fixtures sintéticas para
identificação, sem alegar validação integral dos codecs. A mesma mídia aparece
uma vez no armazenamento, mesmo usada por dois idiomas, várias entidades,
chaves distintas e releases. Alterar texto/alternativa em português preserva o
SQLite inglês; mudar bytes conserva chaves editoriais e acrescenta um objeto.
Mover arquivos editoriais e reordenar registros preserva catálogos e manifesto.

O worker recusa textos adulterados mesmo após recalcular hashes lógico/físico,
JSONL alterado, manifesto substituído ou objeto corrompido depois do filho.
A conferência sincroniza objetos e diretório antes do fechamento da release.
Os 13 testes específicos de mídia/projeção passam com 79 assertions, além da
suíte geral completa abaixo.
Os cenários de fila, supervisão e falhas das demais etapas também integram essa
suíte. O acervo real e o banco operacional do usuário permanecem intactos.

## Gate Geral — Validate Workspace

Executado após o gate específico com Node `22.21.1`, pnpm `11.28.12`,
Cargo/rustc `1.95.0` e as versões Ruby/Rails acima. Instalações locais, Cargo
offline, pnpm sem instalação/troca automática e Bundler congelado. Raízes,
credenciais, bancos e cache Ruby são temporários e removidos ao encerrar.

| Comando | Estado | Evidência |
| --- | --- | --- |
| `git diff --check` | PASS | Sem problemas de whitespace |
| `pnpm check` | PASS | Zero erros/warnings Svelte |
| `pnpm test:run` | PASS | 37 arquivos, 211 testes |
| `pnpm build` | PASS | Build Vite gerado |
| `cargo fmt --all -- --check` | PASS | Formatação aprovada |
| `cargo check --workspace --all-targets` | PASS | Todos os targets |
| `cargo clippy --workspace --all-targets -- -D warnings` | PASS | Zero apontamentos |
| `cargo test --workspace --all-targets` | PASS | 38 testes unitários e 2 testes de DDL; exemplo de inspeção compilado |
| `mise exec -- bundle check` | PASS | Gems conforme o lockfile |
| `mise exec -- bin/rails hub:db:init` | PASS | Schema em banco temporário vazio |
| `mise exec -- ruby -e 'tests = Dir["test/**/*_test.rb"].sort; abort "Nenhum teste Rails encontrado" if tests.empty?; exec("bin/rails", "test", *tests)'` | PASS | 94 testes, 1626 assertions, zero falhas/erros/skips |
| `mise exec -- bin/rails zeitwerk:check` | PASS | Carregamento aprovado |
| `mise exec -- bin/jobs check` | PASS | Configuração da fila válida |
| `mise exec -- bin/rubocop` | PASS | 66 arquivos, zero offenses |

Todos os gates exigidos passaram; não há falhas, bloqueios ou omissões. O
`git status --short` permaneceu igual antes/depois de cada bloco; as ferramentas
não alteraram arquivos rastreados. Logs/resultados: `/tmp/knowledge-phase04-validation/`,
com o bloco Ruby/Rails em `ruby/`. O resultado foi apresentado antes do aceite.
