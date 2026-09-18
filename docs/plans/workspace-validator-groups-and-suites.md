# Plano: Grupos E Suítes Do Workspace Validator

## Objetivo

Formalizar `group`, `suite` e `check` como três conceitos distintos em todo o
`workspace-validator`:

```text
group -> compõe grupos e/ou suítes
suite -> executa checks em um diretório definido
check -> descreve uma validação concreta e reutilizável
```

A distinção deve existir no arquivo de configuração, nos contratos Rust, no
planejamento, na execução, nos relatórios JSON, na apresentação humana e nos
comandos de inspeção. O motor não deve mais representar grupos como uma forma
especial de suíte.

O resultado mantém o caráter agnóstico da ferramenta. Termos como frontend,
Rust, knowledge e Git continuam pertencendo somente ao perfil declarado em
`.validation/config.json`.

## Resultado Esperado

Ao concluir este plano:

- `checks` contém as operações concretas;
- `suites` contém somente unidades executáveis formadas por checks;
- `groups` contém somente composições ordenadas de grupos e suítes;
- `defaultGroup` identifica o grupo executado quando `validate` não recebe um
  alvo explícito;
- grupos e suítes possuem contratos próprios, sem `oneOf` entre forma folha e
  forma composta;
- somente suítes aceitam `workingDirectory`;
- grupos nunca executam checks diretamente;
- a ordem de membros de um grupo é explícita e determinística;
- grupos e suítes compartilhados são executados uma única vez por validação;
- a seleção explícita de uma suíte continua possível;
- a seleção direta de check continua possível pelo comando próprio;
- relatórios humanos e JSON distinguem `GROUP`, `SUITE`, `CHECK`, `TOOL` e
  `GATE` semanticamente;
- apenas checks concretos e o gate do repositório contribuem para o resumo
  geral contabilizado;
- os schemas de configuração e relatório representam somente o contrato
  canônico desta implementação;
- não existem tipos, campos ou caminhos de execução chamados `leaf suite` ou
  `composite suite`.

## Estado Único Da Implementação

Esta alteração define um novo contrato canônico para uma ferramenta ainda em
desenvolvimento. A implementação deve atualizar conjuntamente o perfil do
workspace, os schemas, o código, os testes e a documentação.

Não criar:

- conversores de configuração;
- leitura simultânea de contratos diferentes;
- aliases para `defaultSuite`;
- suporte a suítes compostas;
- enums ou adapters destinados a aceitar as duas representações;
- fallbacks entre `groups` e `suites`;
- avisos de depreciação ou documentação histórica;
- migrations ou rotinas de adoção.

Elevar `CONFIG_SCHEMA_VERSION` e `REPORT_SCHEMA_VERSION` para `4`. Os loaders e
schemas aceitam somente `schemaVersion: 4`.

## Modelo Conceitual

### Check

Um check continua descrevendo uma única invocação reutilizável:

```json
{
  "id": "rust.workspace.compile",
  "label": "Compilação Rust",
  "description": "Compila todos os targets do workspace Rust.",
  "toolId": "cargo",
  "args": ["check", "--workspace", "--all-targets"],
  "requiresTools": ["rustc"],
  "dependsOn": [],
  "timeoutSeconds": 1800
}
```

O check não conhece grupos, suítes nem diretórios. A mesma definição pode ser
usada por suítes diferentes e, nesse caso, produz uma execução contextual para
cada suíte.

### Suite

Uma suíte é sempre uma unidade concreta de execução com um ou mais checks:

```json
{
  "id": "frontend.svelte",
  "label": "Svelte",
  "description": "Valida estaticamente o aplicativo Svelte.",
  "workingDirectory": "apps/vet-app",
  "checks": ["frontend.svelte.static"]
}
```

Regras:

- `checks` deve conter ao menos um ID;
- IDs repetidos na mesma suíte são inválidos;
- dependências locais devem aparecer antes do check dependente;
- `workingDirectory` é opcional e resolve diretamente contra `workspaceRoot`;
- a ausência de `workingDirectory` usa `workspaceRoot`;
- uma suíte não possui `members`, `groups` ou outras suítes;
- a identidade de uma execução concreta de check permanece
  `(suite_id, check_id)`.

### Group

Um grupo organiza um ou mais membros e não executa checks diretamente:

```json
{
  "id": "general",
  "label": "Validação geral",
  "description": "Executa o gate geral completo do workspace.",
  "members": [
    { "kind": "group", "id": "repository" },
    { "kind": "group", "id": "frontend" },
    { "kind": "group", "id": "rust" }
  ]
}
```

Um grupo também pode compor suítes diretamente e misturar ambos os tipos na
ordem desejada:

```json
{
  "id": "fast",
  "label": "Validação rápida",
  "description": "Executa um subconjunto rápido do workspace.",
  "members": [
    { "kind": "suite", "id": "repository.git" },
    { "kind": "suite", "id": "frontend.svelte" },
    { "kind": "suite", "id": "rust.format" },
    { "kind": "suite", "id": "rust.compile" }
  ]
}
```

O array único `members` preserva a ordem total de execução. Cada referência é
tipada por `kind`, portanto a configuração informa expressamente se o membro é
um grupo ou uma suíte.

Regras:

- `members` deve conter ao menos uma referência;
- `kind` aceita somente `group` ou `suite`;
- cada referência deve existir no namespace indicado;
- um membro não pode aparecer duas vezes no mesmo grupo;
- grupos podem ser reutilizados por vários grupos pais;
- suítes podem ser reutilizadas por vários grupos;
- referências entre grupos formam um DAG;
- grupos não possuem `checks` nem `workingDirectory`;
- não existem campos de pai, nível ou categoria fornecidos pelo usuário.

## Contrato Da Configuração

### Documento Principal

O contrato da versão `4` deve possuir esta estrutura:

```rust
struct Config {
    schema: Option<String>,
    schema_version: u32,
    workspace_root: PathBuf,
    default_group: String,
    output_limit_bytes: usize,
    repository: Option<RepositoryConfig>,
    tools: Vec<ToolConfig>,
    checks: Vec<CheckConfig>,
    suites: Vec<SuiteConfig>,
    groups: Vec<GroupConfig>,
}
```

`defaultGroup` deve apontar exclusivamente para um grupo existente. A execução
sem argumento parte desse grupo. Uma suíte continua selecionável quando seu ID
é informado explicitamente a `validate`.

### Tipos Próprios

Substituir as formas folha e composta pelos tipos finais:

```rust
struct SuiteConfig {
    id: String,
    label: String,
    description: String,
    working_directory: Option<PathBuf>,
    checks: Vec<String>,
}

struct GroupConfig {
    id: String,
    label: String,
    description: String,
    members: Vec<GroupMemberRef>,
}

#[serde(tag = "kind", rename_all = "lowercase")]
enum GroupMemberRef {
    Group { id: String },
    Suite { id: String },
}
```

`GroupMemberRef` deve possuir serialização, desserialização e schema únicos para
que configuração, planejamento e relatório compartilhem a mesma definição de
referência ordenada.

Os contratos usam `deny_unknown_fields`. Assim:

- `checks` em um grupo é inválido;
- `members` em uma suíte é inválido;
- `workingDirectory` em um grupo é inválido;
- `kind` ausente ou desconhecido em um membro é inválido.

### Identidade E Namespaces

Validar unicidade dentro de cada coleção e proibir colisão entre IDs de grupos
e suítes. Essa regra mantém `validate <id>` inequívoco sem exigir flags ou
subcomandos adicionais.

Checks e ferramentas continuam em seus namespaces próprios. A identificação
explícita dos comandos `check` e `validate` já torna esses alvos inequívocos.

### Saúde Da Configuração

O carregamento deve validar todo o documento antes de qualquer preflight ou
subprocesso:

1. aceitar somente `schemaVersion: 4`;
2. validar IDs, labels, descrições e limites;
3. coletar ferramentas, checks, suítes e grupos em índices próprios;
4. rejeitar colisões entre IDs de grupos e suítes;
5. comprovar que `defaultGroup` existe em `groups`;
6. validar ferramentas e o DAG de requisitos entre ferramentas;
7. validar checks, ferramentas requeridas e o DAG de `dependsOn`;
8. validar referências, unicidade e ordem dos checks de cada suíte;
9. resolver e validar o `workingDirectory` de cada suíte;
10. validar cada membro de grupo contra o namespace indicado por `kind`;
11. detectar ciclos exclusivamente nas arestas `group -> group`;
12. construir `ValidatedConfig` somente se não houver erro.

Erros independentes devem continuar agregados em uma única execução de
`config validate` quando isso for seguro.

## Perfil Do Workspace

Atualizar `.validation/config.json` para `schemaVersion: 4` e
`defaultGroup: "general"`.

As unidades que executam checks ficam em `suites`:

```text
repository.git
frontend.svelte
typescript.tests
frontend.build
rust.format
rust.compile
rust.lint
rust.tests
knowledge.editorial
knowledge.domain
knowledge.builder
```

As composições ficam em `groups`:

```text
repository
frontend
rust
knowledge
fast
general
```

Preservar exatamente:

- IDs, labels e descrições atuais;
- checks de cada suíte e sua ordem;
- diretórios efetivos de execução;
- membros de cada composição e sua ordem;
- compartilhamento de `repository.git` entre grupos;
- cobertura de `fast`, `frontend`, `rust`, `knowledge` e `general`;
- `pnpm validate` como único script público de entrada no `package.json`.

## Configuração Validada

`ValidatedConfig` deve expor índices semanticamente separados:

```rust
struct ValidatedConfig {
    config: Config,
    path: PathBuf,
    workspace_root: PathBuf,
    tools: BTreeMap<String, ToolConfig>,
    checks: BTreeMap<String, CheckConfig>,
    suites: BTreeMap<String, SuiteConfig>,
    groups: BTreeMap<String, GroupConfig>,
    suite_directories: BTreeMap<String, ResolvedSuiteDirectory>,
}
```

Renomear `ResolvedLeafDirectory` para `ResolvedSuiteDirectory`. Diretórios são
resolvidos somente para suítes; grupos não participam dessa responsabilidade.

## Planejamento

### Seleção

Substituir o planejamento específico de suíte por um planejamento de alvo:

```text
validate sem ID       -> defaultGroup
validate <group-id>   -> grupo explícito
validate <suite-id>   -> suíte explícita
check <check-id>      -> check direto
```

Resolver primeiro pela existência inequívoca nos índices separados. IDs de
grupo e suíte não podem colidir.

O relatório representa a seleção com três variantes:

```rust
enum ValidationSelection {
    Group { id: String },
    Suite { id: String },
    Check { id: String },
}
```

### Plano Imutável

Representar grupos e suítes de forma separada também no plano:

```rust
struct PlannedGroup {
    id: String,
    label: String,
    description: String,
    members: Vec<GroupMemberRef>,
    level: usize,
}

struct PlannedSuite {
    id: String,
    label: String,
    description: String,
    check_ids: Vec<String>,
    working_directory: PathBuf,
    relative_working_directory: String,
}
```

Remover `PlannedSuiteKind::Leaf` e `PlannedSuiteKind::Composite`.

`ValidationPlan` deve conter:

- seleção tipada;
- grupos alcançáveis em ordem estável de primeira visita;
- suítes alcançáveis em ordem estável de primeira visita;
- execuções contextuais de checks;
- ordem concreta de checks;
- fechamento de checks descendentes por grupo;
- checks pertencentes a cada suíte.

### Níveis

O nível permanece uma propriedade derivada para apresentação e inspeção:

```text
nível da suíte = 0
nível do grupo = 1 + maior nível entre seus membros
```

Uma referência compartilhada possui um único nível estrutural calculado a
partir de seus próprios descendentes. O nível não integra a configuração.

### Deduplicação

Manter as seguintes identidades:

- grupo por `group_id`;
- suíte por `suite_id`;
- check contextual por `(suite_id, check_id)`;
- check direto por `check_id` em contexto `Direct`.

Uma suíte compartilhada executa uma vez. Um grupo compartilhado agrega uma vez.
O mesmo check usado por suítes diferentes executa uma vez por suíte. O resumo
de um grupo não deve contar duas vezes a mesma execução contextual alcançada
por caminhos convergentes.

## Execução

### Responsabilidades

Manter `execution/suites.rs` responsável somente por:

- iniciar uma suíte;
- executar seus checks na ordem declarada;
- aplicar o diretório da suíte;
- construir `SuiteResult`;
- memoizar o resultado por `suite_id`.

Adicionar `execution/groups.rs` responsável somente por:

- percorrer grupos iterativamente;
- visitar membros na ordem de `members`;
- delegar membros `suite` ao executor de suítes;
- entrar em membros `group` sem recursão da pilha do processo;
- reutilizar grupos e suítes já concluídos;
- agregar os checks descendentes únicos;
- construir `GroupResult`.

Uma seleção direta de suíte chama o executor de suítes sem fabricar um grupo.
Uma seleção direta de check mantém o fluxo atual no `workspaceRoot`.

### Progresso

O trait de progresso deve possuir eventos semanticamente distintos para grupos
e suítes. Não usar um evento genérico cujo tipo precise ser inferido pela
implementação de terminal.

O caminho ativo deve carregar nós tipados, por exemplo:

```rust
enum ExecutionNodeRef {
    Group { id: String },
    Suite { id: String },
}
```

A apresentação interativa deve mostrar claramente:

- fases operacionais de preflight e repositório;
- `GROUP` para composições;
- `SUITE` para unidades executáveis;
- o check ativo dentro da suíte;
- reutilização de grupos ou suítes compartilhados;
- resultado agregado sem adicionar grupos ou suítes à contagem final.

Não introduzir paralelismo. A execução permanece sequencial e determinística.

## Relatório Versionado

### Estrutura

O relatório da versão `4` deve separar os resultados:

```rust
struct ValidationReport {
    // metadados existentes
    groups: Vec<GroupResult>,
    suites: Vec<SuiteResult>,
    checks: Vec<CheckExecutionResult>,
    // repositório e resumo existentes
}
```

`SuiteResult` representa somente uma suíte concreta:

```rust
struct SuiteResult {
    id: String,
    label: String,
    description: String,
    working_directory: String,
    check_duration_ms: u64,
    summary: Summary,
    check_ids: Vec<String>,
}
```

`GroupResult` representa somente uma composição:

```rust
struct GroupResult {
    id: String,
    label: String,
    description: String,
    level: usize,
    check_duration_ms: u64,
    summary: Summary,
    members: Vec<GroupMemberRef>,
}
```

Remover:

- o enum não marcado `SuiteResult`;
- `LeafSuiteResult`;
- `CompositeSuiteResult`;
- `LeafKind`;
- `CompositeKind`;
- discriminadores `leaf` e `composite`.

Como grupos e suítes ocupam coleções próprias, não é necessário repetir um
campo `kind` em cada resultado. `kind` permanece apenas onde distingue cada
membro ordenado de um grupo e na seleção da validação.

### Contagem

Preservar a regra de contabilização:

```text
resumo geral = checks concretos + repository gate
```

Resultados de grupo, suíte e ferramenta são agregações ou pré-requisitos e não
entram novamente no total. Resumos locais de grupos e suítes continuam úteis
para diagnóstico, mas nunca multiplicam resultados compartilhados.

### Schema

Gerar novamente `schemas/report.schema.json` a partir do contrato Rust e
comprovar que ele contém:

- `GroupResult`;
- `SuiteResult` concreto;
- as três formas de `ValidationSelection`;
- `groups` e `suites` separados em `ValidationReport`;
- ausência das definições `Leaf*` e `Composite*`.

## Relatório Humano

Manter o vocabulário já adotado e fazê-lo derivar dos novos tipos reais:

```text
TOOL   pré-requisito
GROUP  composição e resultado agregado
SUITE  unidade executável e resultado agregado
CHECK  validação concreta contabilizada
GATE   integridade do repositório contabilizada
```

Na árvore de resultado:

- grupos podem conter grupos e suítes;
- suítes contêm checks;
- checks nunca aparecem diretamente sob grupos;
- uma seleção direta de suíte começa em `SUITE`;
- uma seleção direta de check não cria grupo nem suíte artificiais;
- referências reutilizadas são identificadas sem duplicar seus detalhes;
- a seção `Counted outcomes` continua informando separadamente checks e gate.

O bloco de execução concluído permanece no terminal e o relatório detalhado é
impresso abaixo dele, mantendo a mesma fronteira visual entre execuções.

## CLI E Inspeção

### `validate`

Renomear internamente o argumento posicional de `suite` para `target`, sem
alterar a ergonomia externa:

```sh
workspace-validator validate
workspace-validator validate fast
workspace-validator validate frontend.svelte
```

O help deve explicar que o alvo pode ser um grupo ou uma suíte. Sem argumento,
usa `defaultGroup`.

### `list`

Apresentar contagens separadas de grupos e suítes. `list --tree` projeta o
`defaultGroup`, usa rótulos `GROUP` e `SUITE`, mostra checks sob suas suítes e
marca referências reutilizadas.

### `explain`

Disponibilizar alvos explícitos:

```sh
workspace-validator explain group <group-id>
workspace-validator explain suite <suite-id>
workspace-validator explain check <check-id>
```

`explain group` informa membros, nível, árvore alcançável, suítes concretas,
checks, diretórios e ferramentas necessárias.

`explain suite` informa checks, diretório efetivo, comando contextual,
ferramentas e todos os caminhos de participação em grupos.

`explain check` continua informando o comando direto e todas as suítes que o
utilizam; os caminhos até grupos podem ser apresentados a partir dessas
suítes.

### `config validate`

Apresentar a saúde do documento e suas quantidades por conceito:

```text
Tools
Checks
Suites
Groups
Suite directories
Default group
```

Nenhum comando de inspeção inicia preflight, snapshots ou checks.

## Arquivos E Responsabilidades

Atualizar pelo menos:

```text
.validation/config.json

tools/workspace-validator/
├── README.md
├── schemas/
│   ├── config.schema.json
│   └── report.schema.json
├── src/
│   ├── contracts/
│   │   ├── config.rs
│   │   └── report.rs
│   ├── config/
│   │   ├── directories.rs
│   │   └── validation.rs
│   ├── planning/mod.rs
│   ├── execution/
│   │   ├── mod.rs
│   │   ├── groups.rs
│   │   ├── suites.rs
│   │   └── progress.rs
│   ├── reporting/
│   │   ├── mod.rs
│   │   ├── human.rs
│   │   └── terminal.rs
│   └── cli/
│       ├── mod.rs
│       └── inspection.rs
└── tests/
    ├── cli.rs
    ├── config.rs
    ├── execution.rs
    └── schemas.rs
```

Remover nomes de arquivo, funções, variantes e comentários que expressem
`leaf`, `composite` ou suíte composta dentro do código diretamente alterado.
Comentários e Rustdoc permanecem em inglês, explicam contratos e decisões não
óbvias e não narram operações autoexplicativas.

## Sequência De Implementação

### 1. Contratos De Configuração

1. elevar `CONFIG_SCHEMA_VERSION` para `4`;
2. introduzir `GroupMemberRef`, `SuiteConfig` e `GroupConfig`;
3. adicionar `groups` e substituir `defaultSuite` por `defaultGroup`;
4. remover o enum de formas de suíte;
5. gerar e conferir o schema da configuração;
6. converter `.validation/config.json` integralmente para o contrato final.

### 2. Validação Semântica

1. criar índices separados de grupos e suítes;
2. validar colisões de IDs;
3. validar `defaultGroup`;
4. validar suítes e seus checks;
5. renomear e simplificar a resolução de diretórios;
6. validar membros tipados de grupos;
7. validar o DAG formado somente por arestas entre grupos;
8. adaptar mensagens de erro ao vocabulário final.

### 3. Planejamento

1. substituir a seleção de suíte por seleção de alvo;
2. criar representações distintas para grupos e suítes;
3. calcular níveis dos grupos sobre membros tipados;
4. calcular fechamentos de checks sem duplicar suítes compartilhadas;
5. manter a identidade contextual dos checks;
6. cobrir seleção de grupo, suíte e check.

### 4. Execução

1. limitar `execution/suites.rs` a suítes concretas;
2. criar a travessia iterativa em `execution/groups.rs`;
3. separar memoização de grupos e suítes;
4. separar eventos de progresso;
5. construir resultados tipados;
6. preservar cancelamento, timeouts, dependências e continuidade de checks
   independentes.

### 5. Relatórios E Apresentação

1. elevar `REPORT_SCHEMA_VERSION` para `4`;
2. separar `GroupResult` e `SuiteResult`;
3. atualizar `ValidationReport` e `ValidationSelection`;
4. adaptar JSON e schema;
5. adaptar progresso terminal e relatório humano;
6. conferir que as contagens gerais continuam baseadas somente em checks e
   gate.

### 6. CLI E Documentação

1. adaptar resolução de alvos em `validate`;
2. adicionar `explain group`;
3. atualizar `list`, `list --tree`, `explain suite` e `explain check`;
4. atualizar help, erros e README;
5. documentar configuração, execução, compartilhamento e relatório com os
   termos finais.

### 7. Testes E Verificação Específica

1. atualizar fixtures para `schemaVersion: 4`;
2. cobrir contratos e erros de configuração;
3. cobrir DAG profundo e ciclos entre grupos;
4. cobrir grupo com grupos e suítes intercalados;
5. cobrir grupo e suíte compartilhados;
6. comprovar execução única de suíte compartilhada;
7. comprovar execução contextual do mesmo check em suítes distintas;
8. cobrir seleção direta de grupo, suíte e check;
9. cobrir diretórios somente em suítes;
10. cobrir relatórios humano e JSON;
11. cobrir schemas sem definições folha/composta;
12. executar as verificações específicas do crate e uma validação real do
    perfil `fast`.

## Matriz Mínima De Testes

### Configuração Válida

- grupo contendo apenas suítes;
- grupo contendo apenas grupos;
- grupo com grupos e suítes em ordem intercalada;
- grupo compartilhado por dois pais;
- suíte compartilhada por dois grupos;
- suíte com e sem `workingDirectory`;
- mesmo check usado por suítes distintas;
- `defaultGroup` válido.

### Configuração Inválida

- ID repetido de ferramenta, check, suíte ou grupo;
- colisão entre ID de grupo e suíte;
- `defaultGroup` ausente ou apontando para suíte;
- grupo vazio;
- suíte vazia;
- grupo com check direto;
- grupo com `workingDirectory`;
- suíte com `members`;
- membro com `kind` inválido;
- membro apontando para namespace incorreto;
- grupo ou suíte ausente;
- membro imediato repetido;
- ciclo entre grupos;
- check ausente ou dependência fora de ordem;
- diretório inválido ou fora do workspace;
- schema diferente da versão `4`.

### Execução E Resultado

- grupo executa membros na ordem declarada;
- suíte executa checks na ordem declarada;
- grupo compartilhado produz reutilização explícita;
- suíte compartilhada não repete subprocessos;
- resumos de grupos não duplicam checks convergentes;
- seleção de suíte não fabrica grupo;
- seleção de check não fabrica grupo nem suíte;
- falha e bloqueio propagam para resumos agregados;
- o resumo geral contabiliza somente checks e gate;
- interrupção preserva o código `130`;
- JSON permanece silencioso durante execução.

## Critérios De Aceite

- não existe suíte capaz de conter outra suíte;
- não existe grupo capaz de conter check diretamente;
- `.validation/config.json` possui coleções distintas `groups` e `suites`;
- todo membro de grupo informa `kind` e `id`;
- a ordem declarada dos membros é a ordem observada;
- `defaultGroup` aponta para `general`;
- `pnpm validate fast` seleciona um grupo;
- `validate frontend.svelte` seleciona uma suíte;
- relatórios JSON separam `groups`, `suites` e `checks`;
- relatórios humanos identificam cada camada pelo termo correto;
- os totais finais não contam ferramentas, grupos ou suítes;
- schemas publicados correspondem exatamente aos contratos Rust;
- README, help, erros, comentários e testes usam o vocabulário final;
- não permanecem variantes, APIs ou documentação de suíte folha/composta;
- formatação, testes, Clippy e Rustdoc do crate passam sem warnings;
- o perfil real `fast` conclui com a mesma cobertura efetiva esperada.

## Fora Do Escopo

- paralelismo entre checks ou suítes;
- diretório de trabalho em grupos ou checks;
- categorias de domínio codificadas no motor;
- condições, filtros ou expressões em membros de grupo;
- instalação automática de ferramentas;
- correção automática de falhas;
- novos linters ou checks para o workspace;
- novos scripts públicos no `package.json`;
- alterações no comportamento dos comandos executados pelos checks atuais.
