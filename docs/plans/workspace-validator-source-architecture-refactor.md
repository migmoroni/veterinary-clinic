# Plano: Arquitetura Interna Do Workspace Validator

## Objetivo

Organizar `tools/workspace-validator/src` por responsabilidade, mantendo a
ferramenta pequena, navegável e preparada para receber novos tipos de validação
sem concentrar configuração, execução e apresentação nos mesmos arquivos.

A refatoração estabelece fronteiras explícitas para:

- contratos versionados;
- carregamento e validação da configuração;
- planejamento do DAG selecionado;
- execução de ferramentas, checks e suítes;
- integração com o repositório;
- apresentação de progresso e relatórios;
- comandos e inspeções da CLI.

O comportamento observável da ferramenta permanece idêntico. A mudança trata
somente da organização e da propriedade interna do código.

## Estado Único Da Implementação

Esta ferramenta está em desenvolvimento e possui uma única arquitetura válida.
A implementação deste plano deve:

- mover cada responsabilidade diretamente para seu módulo final;
- atualizar todos os imports e consumidores para os caminhos finais;
- remover os arquivos substituídos dentro da mesma implementação;
- manter somente uma definição para cada tipo, função e constante;
- preservar os contratos atuais sem introduzir caminhos alternativos.

Não criar:

- migrations ou conversores de configuração;
- suporte a versões anteriores dos schemas;
- aliases depreciados;
- reexports destinados a preservar os módulos substituídos;
- wrappers, facades ou bridges de compatibilidade;
- duplicação temporária mantida no resultado final;
- feature flags para alternar entre disposições internas;
- arquivos ou comentários dedicados à arquitetura substituída.

`schemaVersion: 3` continua sendo o único contrato aceito para configuração e
relatório. Esta refatoração não justifica elevar a versão porque o formato
serializado não muda.

## Invariantes Obrigatórias

Preservar integralmente:

- comandos, argumentos e opções da CLI;
- códigos de saída `0`, `1`, `2`, `3`, `4` e `130`;
- descoberta ascendente de `.validation/config.json`;
- seleção da suíte padrão e seleção explícita de suíte ou check;
- validação integral da configuração antes de subprocessos;
- resolução de `workingDirectory` somente em suítes folha;
- planejamento e memoização de suítes compartilhadas;
- ordem dos checks e semântica de `dependsOn`;
- preflight e requisitos de versão das ferramentas;
- timeouts, cancelamento e encerramento do subprocesso ativo;
- continuidade de checks independentes;
- captura limitada de `stdout` e `stderr`;
- snapshots e integridade Git;
- progresso humano e silêncio do modo JSON;
- conteúdo estrutural dos relatórios humano e JSON;
- schemas versionados presentes em `schemas/`;
- `.validation/config.json` e seus diretórios efetivos;
- ausência de mutações inesperadas no workspace durante validações.

Não adicionar crates nem alterar `Cargo.toml`, `Cargo.lock`, os arquivos de
schema ou `.validation/config.json`, salvo se uma validação comprovar que o
estado atual já está inconsistente. Nesse caso, interromper a implementação e
relatar o problema em vez de ampliar o escopo.

## Comentários E Documentação No Código

Todo comentário introduzido ou atualizado nesta refatoração deve ser escrito em
inglês e seguir a finalidade própria de cada forma de comentário Rust.

### Rustdoc Com `///`

Usar comentários de documentação para explicar **o que** uma API representa e
**como** ela deve ser usada. Aplicar Rustdoc aos itens públicos relevantes e
aos contratos internos cuja utilização não seja evidente apenas pela
assinatura, incluindo quando aplicável:

- módulos com responsabilidade arquitetural própria;
- structs e enums que representam contratos ou estados importantes;
- funções que compõem a API de configuração, planejamento e execução;
- traits e métodos destinados a implementações externas ao módulo proprietário;
- invariantes, efeitos, erros e condições de cancelamento relevantes ao uso.

Escrever Rustdoc usando Markdown válido. Usar parágrafos curtos, listas,
backticks para identificadores e seções como `# Errors`, `# Panics` e
`# Examples` somente quando corresponderem ao comportamento real do item.
Referenciar tipos e funções com links intra-doc quando isso melhorar a
navegação.

Não documentar APIs inexistentes, propostas futuras ou detalhes históricos.
Não repetir literalmente o nome ou a assinatura do item sem acrescentar seu
contrato de uso.

### Comentários Internos Com `//`

Usar comentários normais para explicar **por que** uma implementação interna
complexa adota determinada decisão. São apropriados para:

- invariantes de travessias iterativas;
- razões para uma ordem operacional específica;
- garantias de segurança de caminhos ou subprocessos;
- decisões não óbvias de memoização, cancelamento ou agregação;
- restrições impostas por Git, pelo sistema operacional ou por uma biblioteca.

Posicionar o comentário imediatamente antes do bloco ao qual se refere. Manter
o texto curto e preciso. Não usar `//` para narrar atribuições, loops, branches
ou chamadas autoexplicativas.

### Regras De Qualidade

- não adicionar comentários como substituto para nomes claros ou funções
  coesas;
- não comentar cada item indiscriminadamente;
- não manter comentário que contradiga o código após uma movimentação;
- mover ou reescrever a documentação junto com seu item proprietário;
- remover comentários redundantes ou sem contexto encontrados nos arquivos
  diretamente refatorados;
- executar `cargo doc -p workspace-validator --no-deps` para comprovar que o
  Rustdoc permanece válido e sem links quebrados;
- executar Clippy com warnings negados para capturar problemas de documentação
  cobertos pela configuração atual do crate.

## Arquitetura Alvo

```text
tools/workspace-validator/src/
├── lib.rs
├── main.rs
├── error.rs
├── dag.rs
├── process.rs
│
├── contracts/
│   ├── mod.rs
│   ├── config.rs
│   └── report.rs
│
├── config/
│   ├── mod.rs
│   ├── loader.rs
│   ├── validation.rs
│   └── directories.rs
│
├── planning/
│   └── mod.rs
│
├── execution/
│   ├── mod.rs
│   ├── checks.rs
│   ├── suites.rs
│   ├── prerequisites.rs
│   └── progress.rs
│
├── repository/
│   ├── mod.rs
│   ├── fingerprint.rs
│   └── status.rs
│
├── reporting/
│   ├── mod.rs
│   ├── human.rs
│   └── terminal.rs
│
└── cli/
    ├── mod.rs
    └── inspection.rs
```

Não criar diretórios adicionais para responsabilidades que permanecem pequenas.
`error.rs`, `dag.rs` e `process.rs` ficam na raiz por serem primitivas
transversais com uma única implementação coesa.

## Direção Das Dependências

Nesta representação, `A -> B` significa que `A` pode importar `B`:

```text
contracts

config      -> contracts, dag, error
planning    -> contracts, config
repository  -> contracts, config, process
execution   -> contracts, config, planning, repository, process, dag
reporting   -> contracts, planning, execution::progress
cli         -> contracts, config, planning, execution, reporting
```

Regras:

- `contracts` não importa módulos operacionais;
- `config` não conhece planejamento, execução ou apresentação;
- `planning` não inicia processos e não produz saída de terminal;
- `repository` não depende do runner;
- `execution` depende apenas do trait de progresso, nunca da implementação de
  terminal;
- `reporting::terminal` implementa o trait definido em
  `execution::progress`;
- `cli` compõe as partes e é a camada superior;
- nenhuma dependência circular é aceita.

## Responsabilidades Dos Módulos

### `contracts`

Contém exclusivamente tipos que definem documentos públicos e versionados.

#### `contracts/config.rs`

Recebe:

- `CONFIG_SCHEMA_VERSION`;
- `Config`;
- `RepositoryConfig`;
- `RepositoryProvider`;
- `ToolConfig`;
- `VersionParser`;
- `CheckConfig`;
- `SuiteConfig`;
- `LeafSuiteConfig`;
- `CompositeSuiteConfig`;
- implementações inerentes que descrevem essas formas.

Os atributos `serde` e `schemars`, nomes, limites, padrões e formas `oneOf`
permanecem exatamente iguais.

#### `contracts/report.rs`

Recebe:

- `REPORT_SCHEMA_VERSION`;
- `Status` e `OverallResult`;
- `ToolResult`;
- `ValidationSelection`;
- `CheckContext` e `CheckExecutionResult`;
- resultados de suítes folha e compostas;
- `RepositoryIntegrityResult` e `RepositoryReport`;
- `Summary`;
- `ValidationReport`;
- funções auxiliares diretamente relacionadas ao contrato do relatório.

`CheckExecutionKey` não é contrato serializado e não pertence a este módulo.
Ele passa a ser um tipo interno de `planning`.

#### `contracts/mod.rs`

Declara `config` e `report`. Usar imports explícitos nos consumidores. Evitar um
reexport global com `*`, pois ele voltaria a misturar os dois contratos.

### `config`

É a fronteira única para transformar um arquivo JSON em configuração validada.

#### `config/loader.rs`

Responsável por:

- descoberta ascendente da configuração;
- exigência de arquivo regular;
- canonicalização do caminho;
- leitura do JSON;
- desserialização para `Config`;
- produção de `ParsedConfig`.

Não realiza validação semântica nem inicia ferramentas.

#### `config/directories.rs`

Responsável por:

- `ResolvedLeafDirectory`;
- validação sintática de caminhos relativos;
- resolução contra `workspaceRoot`;
- canonicalização;
- comprovação de contenção no workspace;
- normalização da forma relativa usada em inspeções e relatórios.

O módulo resolve somente diretórios de suítes folha.

#### `config/validation.rs`

Responsável por:

- `ValidatedConfig`;
- validação de versão, IDs, limites e referências;
- validação de ferramentas, checks e suítes;
- validação de dependências e da ordem dentro das folhas;
- validação do DAG de suítes;
- coordenação da resolução dos diretórios;
- agregação dos diagnósticos de configuração.

Não executa preflight, snapshots ou checks.

#### `config/mod.rs`

Expõe a API coesa:

```rust
config::load(...)
config::ValidatedConfig
config::ResolvedLeafDirectory
```

`load` coordena leitura e validação e devolve `ValidatedConfig`. `ParsedConfig`
e a função intermediária de validação permanecem internas. Detalhes de loader
e diretórios permanecem privados quando não forem parte da API consumida por
planejamento ou execução.

### `dag.rs`

Concentra operações genéricas e iterativas de grafo:

- validação de referências e ciclos;
- ordenação de dependências.

Não conhece configuração, suítes, checks ou ferramentas concretas.

### `planning`

Contém:

- `CheckExecutionKey`;
- `PlannedSuiteKind`;
- `PlannedSuite`;
- `PlannedCheckExecution`;
- `ValidationPlan`;
- planejamento por suíte;
- planejamento por check direto;
- derivação de níveis;
- fechamento de checks descendentes.

O módulo recebe somente `ValidatedConfig` e produz um plano imutável. Ele não
executa subprocessos, não consulta Git e não renderiza saída.

### `process.rs`

Permanece como executor de subprocesso compartilhado por checks, preflight e
integração de repositório. Mantém:

- execução sem shell;
- diretório corrente explícito;
- grupos de processo quando suportados;
- timeout e cancelamento;
- captura concorrente e limitada das saídas;
- encerramento de descendentes.

### `repository`

Adota a disposição Rust convencional com `repository/mod.rs` como raiz.

#### `repository/mod.rs`

Responsável por:

- `RepositorySnapshot`;
- captura do estado Git;
- composição entre status e fingerprints;
- comparação entre snapshots.

#### `repository/fingerprint.rs`

Mantém fingerprint SHA-256 e leitura segura dos conteúdos Git-visíveis.

#### `repository/status.rs`

Mantém parsing do status Git, incluindo renames e cópias.

### `execution`

É a única fronteira que executa um `ValidationPlan`.

#### `execution/mod.rs`

Responsável por:

- `RunOutcome`;
- `run` e `run_with_progress`;
- sequência de preflight, snapshots, execução e comparação final;
- estado agregado da execução;
- montagem de `ValidationReport`;
- resultado geral e interrupção.

#### `execution/checks.rs`

Responsável por:

- execução direta de checks;
- execução contextual dentro de uma folha;
- avaliação de dependências locais;
- avaliação de ferramentas indisponíveis;
- construção de resultados executados e não executados;
- continuidade dos checks independentes.

#### `execution/suites.rs`

Responsável por:

- travessia iterativa das suítes;
- memoização por ID;
- sinalização de referências reutilizadas;
- execução das folhas em seu diretório;
- agregação de resultados de folhas e compostas.

#### `execution/prerequisites.rs`

Responsável por:

- fechamento das ferramentas relevantes;
- ordem de dependências de ferramentas;
- comandos de versão;
- parsing semântico de versão;
- classificação de ferramentas disponíveis e bloqueadas.

O cálculo puro dos IDs de ferramentas necessários possui uma única
implementação neste módulo. O preflight usa essa função para executar comandos
de versão e `cli::inspection` usa a mesma função, por meio de uma API interna de
`execution`, para apenas apresentar as ferramentas. A inspeção não replica a
travessia de dependências e não inicia subprocessos.

#### `execution/progress.rs`

Contém somente:

- `ProgressPhase`;
- trait `ProgressReporter`;
- implementação silenciosa usada pelo modo JSON.

Não importa `indicatif` nem conhece apresentação de terminal.

### `reporting`

Transforma resultados e eventos em apresentação, sem executar validações.

#### `reporting/human.rs`

Renderiza o relatório humano final, mantendo:

- projeção iterativa das suítes;
- marcação de referências reutilizadas;
- diretório somente em folhas;
- detalhes de falha;
- resumo e integridade do repositório;
- limite visual de indentação para hierarquias profundas.

#### `reporting/terminal.rs`

Implementa `ProgressReporter` com `indicatif`, incluindo fases, barras de
suítes, checks, reutilização e finalização.

#### `reporting/mod.rs`

Expõe a renderização humana e JSON. A serialização JSON é pequena e fica neste
módulo; não criar um arquivo exclusivo para uma chamada direta a
`serde_json::to_string_pretty`.

Também mantém `format_duration`, compartilhado pelas duas apresentações
humanas.

### `cli`

#### `cli/mod.rs`

Responsável por:

- modelos Clap;
- parsing dos comandos;
- localização de `--config`;
- carregamento da configuração validada;
- dispatch;
- instalação do handler de cancelamento;
- composição entre plano, execução e reporting;
- tradução de erros e resultados em códigos de saída.

`main.rs` continua contendo somente a chamada a `workspace_validator::run_cli`.

#### `cli/inspection.rs`

Responsável pelos comandos que não executam subprocessos:

- `config validate`;
- `list` e `list --tree`;
- `explain suite`;
- `explain check`;
- caminhos de pertencimento;
- hierarquia alcançável;
- comandos contextuais e ferramentas necessárias.

As funções de inspeção escrevem em um destino `std::io::Write` recebido pelo
módulo. A CLI fornece `stdout`; testes podem fornecer um buffer. Caminhos de
pertencimento continuam sendo emitidos incrementalmente e não são armazenados
no plano de execução.

## Superfície Do Crate

`lib.rs` declara somente a superfície atual necessária:

```rust
mod cli;
mod dag;
mod error;
mod process;

pub mod config;
pub mod contracts;
pub mod execution;
pub mod planning;
pub mod reporting;
pub mod repository;

pub use cli::run_cli;
pub use error::ValidatorError;
```

Os testes de integração importam diretamente os novos módulos. Não manter
`model`, `health`, `plan`, `runner`, `progress`, `report`, `graph` ou
`prerequisites` como aliases públicos.

Se algum item só for necessário internamente, usar `pub(crate)` ou
`pub(super)`. Não tornar estruturas públicas apenas para evitar ajustar testes.

## Mapa De Arquivos

| Origem | Destino |
| --- | --- |
| `model.rs` | `contracts/config.rs`, `contracts/report.rs` e `planning/mod.rs` |
| `config.rs` | `config/loader.rs` |
| `health.rs` | `config/validation.rs` e `config/directories.rs` |
| `graph.rs` | `dag.rs` |
| `plan.rs` | `planning/mod.rs` |
| `runner.rs` | `execution/mod.rs`, `execution/checks.rs` e `execution/suites.rs` |
| `prerequisites.rs` | `execution/prerequisites.rs` |
| `progress.rs` | `execution/progress.rs` |
| `repository.rs` | `repository/mod.rs` |
| `report/human.rs` | `reporting/human.rs` |
| `report/terminal.rs` | `reporting/terminal.rs` |
| `report/mod.rs` e `report/json.rs` | `reporting/mod.rs` |
| `cli.rs` | `cli/mod.rs` e `cli/inspection.rs` |

`error.rs`, `process.rs`, `main.rs`, `repository/fingerprint.rs` e
`repository/status.rs` permanecem em suas responsabilidades finais, com imports
atualizados.

## Sequência De Implementação

### 1. Registrar O Baseline

Antes das movimentações:

1. registrar `git status --short`;
2. executar os testes específicos do crate;
3. executar Clippy e formatação em modo de verificação;
4. confirmar que os schemas gerados coincidem com os arquivos versionados;
5. registrar as saídas estruturais de `config validate`, `list --tree`,
   `explain suite repository.git` e `explain check repository.git.diff`.

O baseline serve apenas para comparação durante a mesma implementação. Não
criar snapshots temporários versionados.

### 2. Separar Os Contratos

1. criar `contracts/config.rs` com os tipos de configuração;
2. criar `contracts/report.rs` com os tipos serializados de resultado;
3. mover `CheckExecutionKey` para `planning`;
4. atualizar imports explicitamente;
5. remover `model.rs`;
6. executar os testes de schemas antes de continuar.

Os nomes Rust dos tipos permanecem iguais para preservar os `$defs` gerados por
`schemars`.

### 3. Consolidar Configuração E DAG

1. criar `config/loader.rs` a partir do carregamento atual;
2. criar `config/directories.rs` para as regras de caminho;
3. criar `config/validation.rs` para a saúde semântica;
4. definir a fachada em `config/mod.rs`;
5. mover as operações genéricas de grafo para `dag.rs`;
6. atualizar todos os consumidores;
7. remover `config.rs`, `health.rs` e `graph.rs` da raiz.

Não alterar mensagens de erro nem a ordem dos diagnósticos.

### 4. Estabelecer Planning

1. mover tipos e funções de plano para `planning/mod.rs`;
2. manter travessias iterativas e visita única por suíte;
3. manter níveis, fechamento de checks e ordem atuais;
4. atualizar consumidores e testes;
5. remover `plan.rs`.

### 5. Consolidar Repository E Reporting

1. mover a raiz da integração Git para `repository/mod.rs`;
2. preservar `fingerprint.rs` e `status.rs` como submódulos;
3. criar `reporting/mod.rs`, `human.rs` e `terminal.rs`;
4. incorporar a serialização JSON em `reporting/mod.rs`;
5. manter o trait de progresso fora de reporting;
6. remover `repository.rs`, `report/` e seus módulos substituídos.

### 6. Separar Execution

1. criar `execution/progress.rs`;
2. mover o preflight para `execution/prerequisites.rs`;
3. extrair execução de checks para `execution/checks.rs`;
4. extrair percurso e agregação de suítes para `execution/suites.rs`;
5. manter a orquestração e montagem do relatório em `execution/mod.rs`;
6. usar visibilidade interna entre os submódulos;
7. remover `runner.rs`, `prerequisites.rs` e `progress.rs` da raiz.

Não alterar a sequência operacional entre preflight, snapshot inicial, checks,
snapshot final e relatório.

### 7. Separar CLI E Inspeção

1. criar `cli/inspection.rs` com toda inspeção somente leitura;
2. tornar as renderizações testáveis por meio de `std::io::Write`;
3. manter tipos Clap, dispatch e execução em `cli/mod.rs`;
4. atualizar o uso de reporting e execution;
5. remover `cli.rs` da raiz;
6. confirmar que comandos de inspeção iniciam zero ferramentas e snapshots.

### 8. Fechar A Superfície Pública

1. atualizar `lib.rs` para os módulos finais;
2. usar caminhos públicos intencionais nos testes de integração;
3. aplicar visibilidade mínima aos itens internos;
4. pesquisar referências aos módulos removidos;
5. confirmar que não existem aliases, módulos vazios ou reexports de transição.

### 9. Atualizar Documentação

Atualizar `tools/workspace-validator/README.md` com:

- mapa resumido da arquitetura;
- responsabilidade de cada módulo;
- direção das dependências;
- localização dos contratos e do fluxo de execução;
- orientação para adicionar um check, uma suíte ou uma apresentação.

Escrever somente sobre a arquitetura vigente, sem histórico de movimentações.

## Estratégia De Testes

### Contratos

- configuração e relatório continuam usando somente a versão `3`;
- schemas gerados coincidem exatamente com os arquivos versionados;
- nomes, propriedades obrigatórias, `oneOf`, limites e padrões permanecem;
- relatório JSON não ganha nem perde campos;
- nenhum caminho absoluto aparece em campos estruturais portáveis.

### Configuração

- descoberta explícita e ascendente permanece;
- configuração inválida inicia zero subprocessos;
- referências, ciclos, IDs e dependências continuam validados;
- diretórios de folhas permanecem seguros e canônicos;
- compostas continuam sem diretório.

### Planejamento E Execução

- DAG convergente visita cada suíte uma vez;
- folha compartilhada executa uma vez;
- o mesmo check em folhas diferentes executa por contexto;
- falha pula dependentes e não interrompe trabalho independente;
- ferramenta ausente produz bloqueio;
- timeout e cancelamento encerram subprocessos;
- seleção direta usa `workspaceRoot`;
- resumos e códigos de saída permanecem.

### Repository

- estado inicialmente sujo continua aceito;
- fingerprints detectam mudança de conteúdo;
- renames e cópias continuam interpretados;
- integridade aparece uma única vez no resumo;
- execução não deixa mutações inesperadas.

### CLI E Reporting

- `config validate`, `list` e `explain` não executam ferramentas;
- árvore marca referências compartilhadas;
- `explain suite` mostra todos os caminhos, comandos e ferramentas;
- hierarquias profundas permanecem iterativas;
- progresso humano continua funcional;
- modo JSON permanece sem progresso transitório;
- saídas `pass`, `fail`, `blocked`, `skipped` e interrupção continuam cobertas.

## Validação Final

Executar, nesta ordem:

```sh
cargo fmt --all -- --check
cargo clippy -p workspace-validator --all-targets -- -D warnings
cargo test -p workspace-validator --all-targets
cargo doc -p workspace-validator --no-deps
cargo run --quiet --locked -p workspace-validator -- config validate
cargo run --quiet --locked -p workspace-validator -- list --tree
cargo run --quiet --locked -p workspace-validator -- explain suite repository.git
cargo run --quiet --locked -p workspace-validator -- explain check repository.git.diff
pnpm --silent validate knowledge --format json
```

Depois das validações específicas, executar a skill `$validate-workspace` uma
única vez como gate geral final, conforme `AGENTS.md`. A skill é a responsável
por executar `pnpm --silent validate --format json`; não repetir manualmente o
mesmo gate. Não instalar dependências nem corrigir falhas fora do escopo sem
autorização do usuário.

## Critérios De Aceite

- a árvore final de `src` corresponde à arquitetura deste plano;
- cada tipo e função possui um único módulo proprietário;
- `model.rs`, `health.rs`, `plan.rs`, `runner.rs`, `prerequisites.rs`,
  `progress.rs`, `report/`, `graph.rs`, `repository.rs` e `cli.rs` não existem;
- não há imports ou reexports para os módulos removidos;
- não há migration, conversor, fallback, alias ou camada de legado;
- `schemaVersion: 3` permanece inalterado;
- schemas versionados permanecem exatamente iguais;
- `.validation/config.json`, `Cargo.toml` e `Cargo.lock` permanecem inalterados;
- comandos, códigos de saída, relatórios e progresso mantêm seu comportamento;
- comentários e Rustdoc estão em inglês e seguem a distinção entre contrato de
  uso (`///`) e justificativa interna (`//`);
- `cargo doc -p workspace-validator --no-deps` conclui sem erros ou links
  quebrados;
- testes específicos, suíte `knowledge` e gate `general` passam;
- a integridade Git confirma ausência de mutações causadas pelas validações;
- README descreve somente a arquitetura final.
