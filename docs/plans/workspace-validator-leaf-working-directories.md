# Plano: Diretórios De Execução Nas Suítes Folha

## Objetivo

Manter `workingDirectory` como parte do contexto necessário para executar
comandos em um monorepo, com um contrato simples e explícito:

- somente suítes folha podem declarar `workingDirectory`;
- suítes compostas organizam referências e não possuem contexto físico de
  execução;
- checks permanecem reutilizáveis e não declaram diretório;
- uma folha sem `workingDirectory` executa a partir do `workspaceRoot`;
- um valor declarado é sempre relativo ao `workspaceRoot`;
- não existe herança, substituição ou combinação de diretórios entre suítes.

O mesmo check pode integrar folhas diferentes e executar uma vez em cada
contexto. Uma suíte folha compartilhada possui uma única definição, um único
diretório e um único resultado por validação, preservando a memoização por ID de
suíte.

## Resultado Esperado

Ao concluir este plano:

- `LeafSuiteConfig` aceita `workingDirectory` opcional;
- `CompositeSuiteConfig` recusa `workingDirectory` como propriedade
  desconhecida;
- `CheckConfig` continua sem `workingDirectory`;
- cada diretório de folha é validado e resolvido diretamente contra o
  `workspaceRoot`;
- a ausência do campo resolve para o próprio `workspaceRoot`;
- o health check não calcula pais, herança ou conflitos de diretório;
- o plano de execução carrega diretório somente em nós folha;
- o runner obtém o `cwd` exclusivamente da folha que possui o check;
- resultados de suítes compostas não serializam `workingDirectory`;
- resultados de suítes folha serializam o caminho relativo efetivo;
- comandos de inspeção apresentam diretório apenas onde existe execução;
- o perfil do workspace preserva os comandos, a ordem, a cobertura e os
  diretórios efetivos atuais;
- configuração e relatório usam somente o contrato de schema da versão `3`;
- não existe suporte paralelo para contratos de configuração ou relatório
  diferentes do definido neste plano.

## Contrato Conceitual

### Suíte Folha

Uma suíte folha possui checks e representa uma unidade concreta de execução:

```json
{
  "id": "frontend.build",
  "label": "Build frontend",
  "description": "Produz o bundle do aplicativo web.",
  "workingDirectory": "apps/vet-app",
  "checks": ["frontend.vite.build"]
}
```

O campo `workingDirectory` é opcional. Sua ausência equivale ao diretório
relativo `.`:

```json
{
  "id": "rust.compile",
  "label": "Compilação Rust",
  "description": "Compila todo o workspace Rust.",
  "checks": ["rust.workspace.compile"]
}
```

### Suíte Composta

Uma suíte composta possui somente referências a outras suítes:

```json
{
  "id": "frontend",
  "label": "Frontend",
  "description": "Valida análise estática, testes e build do frontend.",
  "suites": [
    "repository.git",
    "frontend.svelte",
    "typescript.tests",
    "frontend.build"
  ]
}
```

`workingDirectory` não pertence ao contrato dessa forma. O diretório do
subprocesso não depende da suíte composta pela qual uma folha foi alcançada.

### Check

O check descreve o comando e suas garantias sem conhecer o local em que será
consumido:

```json
{
  "id": "frontend.vite.build",
  "label": "Build Vite",
  "description": "Comprova que o frontend produz o bundle estático configurado.",
  "toolId": "pnpm",
  "args": ["build"],
  "requiresTools": [],
  "dependsOn": [],
  "timeoutSeconds": 900
}
```

Uma seleção direta por `check <check-id>` continua usando `workspaceRoot` como
`cwd`, pois não existe uma suíte folha proprietária nessa seleção.

## Resolução Do Diretório

Para cada suíte folha:

1. usar `workingDirectory` quando declarado;
2. usar `.` quando o campo estiver ausente;
3. resolver o valor diretamente contra o `workspaceRoot` canônico;
4. canonicalizar o resultado antes de criar o plano;
5. comprovar que o resultado existe, é diretório e permanece dentro do
   `workspaceRoot`;
6. guardar a forma absoluta somente para iniciar o subprocesso;
7. guardar a forma relativa normalizada para inspeção e relatório.

Recusar antes de qualquer preflight ou subprocesso:

- caminhos absolutos;
- valor vazio;
- bytes NUL;
- componentes `..`;
- arquivo no lugar de diretório;
- caminho inexistente;
- symlink cuja resolução saia do `workspaceRoot`.

O valor explícito `.` é válido, embora o perfil deste workspace omita o campo
quando a folha usa a raiz.

## Modelos Rust

### Configuração

Manter as formas como enum não marcado e estrito:

```rust
enum SuiteConfig {
    Leaf(LeafSuiteConfig),
    Composite(CompositeSuiteConfig),
}

struct LeafSuiteConfig {
    id: String,
    label: String,
    description: String,
    working_directory: Option<PathBuf>,
    checks: Vec<String>,
}

struct CompositeSuiteConfig {
    id: String,
    label: String,
    description: String,
    suites: Vec<String>,
}
```

Não oferecer um método genérico `SuiteConfig::working_directory()`, pois o
campo não existe nas duas formas. O acesso ocorre somente após identificar uma
folha.

### Configuração Validada

Substituir o mapa de diretórios de todas as suítes por diretórios resolvidos de
folhas:

```rust
struct ResolvedLeafDirectory {
    absolute: PathBuf,
    relative: String,
}

struct ValidatedConfig {
    // demais contratos validados
    leaf_directories: BTreeMap<String, ResolvedLeafDirectory>,
}
```

Remover conceitos de origem herdada e conflito entre pais. A informação sobre
uso explícito ou padrão pode ser obtida diretamente de `LeafSuiteConfig` quando
necessária para inspeção.

### Plano De Execução

Representar os dados exclusivos de cada forma de maneira tipada:

```rust
struct PlannedSuite {
    id: String,
    label: String,
    description: String,
    level: usize,
    kind: PlannedSuiteKind,
}

enum PlannedSuiteKind {
    Leaf {
        check_ids: Vec<String>,
        working_directory: PathBuf,
        relative_working_directory: String,
    },
    Composite {
        suite_ids: Vec<String>,
    },
}
```

Não preencher suítes compostas com `workspaceRoot`, `.` ou qualquer diretório
artificial. Somente a variante `Leaf` fornece `cwd` ao runner.

## Health Check

O fluxo de saúde valida o documento integral antes de produzir
`ValidatedConfig`:

1. desserializar somente `schemaVersion: 3`;
2. validar IDs, labels, descrições, ferramentas e checks;
3. validar as formas exclusivas folha e composta;
4. recusar `workingDirectory` em check ou suíte composta;
5. validar referências e o DAG de suítes;
6. validar dependências e ordem dos checks em cada folha;
7. resolver cada diretório de folha diretamente contra o `workspaceRoot`;
8. produzir `ValidatedConfig` somente quando todas as invariáveis forem
   aprovadas.

Não construir mapa de pais para diretórios. O mapa de pais pode existir em
outras responsabilidades do DAG, mas não participa da resolução de `cwd`.

## Execução E Memoização

O runner mantém estas regras:

- uma suíte folha executa seus checks no diretório contido em sua variante
  planejada;
- uma suíte composta percorre apenas `suite_ids`;
- o processo global do validator não altera seu diretório corrente;
- uma folha compartilhada executa uma vez por ID e reutiliza o mesmo resultado;
- o mesmo check em folhas diferentes produz uma execução contextual por folha;
- `dependsOn` consulta somente resultados da própria folha;
- uma seleção direta de check executa na raiz;
- nenhuma decisão de diretório é realizada durante o percurso do runner.

Como o diretório pertence à definição da folha, qualquer caminho que alcance a
mesma folha observa necessariamente o mesmo contexto. Não existe conflito de
diretório entre pais.

## Contratos Versionados

### Configuração V3

Atualizar `CONFIG_SCHEMA_VERSION` para `3` e regenerar
`schemas/config.schema.json`.

O schema deve comprovar:

- `LeafSuiteConfig` possui `workingDirectory` opcional;
- `CompositeSuiteConfig` não possui essa propriedade;
- `CheckConfig` não possui essa propriedade;
- as duas formas continuam em `oneOf` e recusam propriedades desconhecidas;
- `schemaVersion` aceita somente `3`.

### Relatório V3

Atualizar `REPORT_SCHEMA_VERSION` para `3` e regenerar
`schemas/report.schema.json`.

Definir resultados distintos:

```text
LeafSuiteResult
  id
  label
  description
  kind = leaf
  level
  workingDirectory
  checkDurationMs
  summary
  checkIds

CompositeSuiteResult
  id
  label
  description
  kind = composite
  level
  checkDurationMs
  summary
  suiteIds
```

`CompositeSuiteResult` não serializa `workingDirectory`. O relatório completo
continua usando `workspaceRoot: "."` e não serializa caminhos absolutos em
campos estruturais.

Não criar conversor, fallback, alias ou leitura alternativa de contratos de
configuração e relatório.

## CLI E Apresentação

### `config validate`

Apresentar:

- caminho da configuração;
- `workspaceRoot`;
- quantidade de ferramentas, checks e suítes;
- quantidade de suítes folha;
- quantidade de diretórios efetivos distintos entre as folhas.

### `list --tree`

- suítes compostas exibem ID, label e nível sem diretório;
- suítes folha exibem seu diretório efetivo relativo;
- checks permanecem abaixo da folha proprietária;
- referências compartilhadas continuam marcadas sem duplicar definições.

### `explain suite`

Para folha, apresentar:

- diretório declarado ou indicação de uso da raiz;
- diretório efetivo relativo;
- checks e comandos contextuais.

Para composta, apresentar sua composição sem campo de diretório. Não imprimir
`workingDirectory: .` para representar ausência de execução.

### `explain check`

Manter:

- `workspaceRoot` como diretório da seleção direta;
- cada suíte folha que referencia o check;
- o diretório efetivo de cada ocorrência.

### Relatório Humano E Progresso

- linhas de suítes folha podem apresentar o diretório efetivo;
- linhas de suítes compostas não apresentam diretório;
- barras, níveis, contadores, memoização e duração permanecem associados à
  composição existente;
- o formato JSON continua sem progresso transitório.

## Perfil Do Workspace

Configurar diretório explicitamente somente nas folhas fora da raiz:

```text
repository.git       -> . por padrão
frontend.svelte      -> apps/vet-app
typescript.tests     -> apps/vet-app
frontend.build       -> apps/vet-app
rust.format          -> . por padrão
rust.compile         -> . por padrão
rust.lint            -> . por padrão
rust.tests           -> . por padrão
knowledge.editorial  -> . por padrão
knowledge.domain     -> . por padrão
knowledge.builder    -> tools/knowledge-builder
```

Remover `workingDirectory` das suítes compostas:

```text
repository
frontend
rust
knowledge
fast
general
```

Essa configuração mantém os mesmos comandos efetivos:

- `frontend.vite.build` passa a declarar explicitamente seu contexto por meio
  de `frontend.build`;
- `rust.workspace.compile`, `rust.workspace.lint` e `rust.workspace.tests`
  usam a raiz pelo padrão de suas folhas;
- folhas compartilhadas, como `repository.git` e `rust.format`, mantêm contexto
  único e memoização por suíte.

## Arquivos A Alterar

O escopo inclui:

```text
.validation/config.json
tools/workspace-validator/src/model.rs
tools/workspace-validator/src/health.rs
tools/workspace-validator/src/plan.rs
tools/workspace-validator/src/runner.rs
tools/workspace-validator/src/cli.rs
tools/workspace-validator/src/report/human.rs
tools/workspace-validator/src/report/terminal.rs
tools/workspace-validator/schemas/config.schema.json
tools/workspace-validator/schemas/report.schema.json
tools/workspace-validator/tests/
tools/workspace-validator/README.md
```

Atualizar a documentação da ferramenta onde o contrato de diretório ou a
versão dos schemas é apresentado. A entrada pública `pnpm validate`, a skill do
workspace e os comandos dos checks permanecem os mesmos.

## Estratégia De Testes

### Configuração E Saúde

Comprovar:

- folha sem diretório resolve para `workspaceRoot`;
- folha com diretório explícito resolve diretamente contra a raiz;
- folha aninhada sob qualquer quantidade de compostas mantém seu próprio
  diretório;
- duas folhas com o mesmo check podem usar diretórios diferentes;
- folha compartilhada mantém um único diretório e um único resultado;
- composta com `workingDirectory` é recusada;
- check com `workingDirectory` é recusado;
- caminho absoluto, vazio, inexistente, arquivo, `..` e symlink externo são
  recusados;
- configuração inválida inicia zero preflights, snapshots ou checks;
- o schema gerado coincide exatamente com o arquivo versionado.

### Plano E Runner

Comprovar:

- diretório absoluto e relativo existem somente na variante planejada de folha;
- composta não recebe diretório sintético;
- subprocesso usa o `cwd` da folha;
- seleção direta de check usa o `workspaceRoot`;
- diretório corrente global do validator permanece inalterado;
- mesmo check executa separadamente em duas folhas;
- folha compartilhada executa uma única vez;
- ordem, dependências, cancelamento, continuidade e agregação permanecem
  preservados.

### Relatórios E CLI

Comprovar:

- resultado de folha contém `workingDirectory` relativo;
- resultado de composta não contém `workingDirectory`;
- nenhum campo estrutural contém caminho absoluto da máquina;
- `config validate`, `list --tree`, `explain suite` e `explain check` refletem o
  contrato das folhas sem executar ferramentas;
- relatório humano diferencia folhas executáveis de compostas estruturais;
- schemas de configuração e relatório representam somente a versão `3`;
- JSON permanece válido e silencioso nos estados `pass`, `fail` e `blocked`.

### Perfil Real

Executar as suítes `fast`, `frontend`, `rust`, `knowledge` e `general` para
comprovar:

- comandos iniciados nos mesmos diretórios efetivos definidos pelo perfil;
- oito checks únicos em `general`;
- reutilização de `repository.git` e `rust.format` quando alcançadas por mais de
  um caminho;
- contadores e códigos de saída preservados;
- ausência de mutações inesperadas no repositório.

## Sequência De Implementação

1. Elevar os contratos de configuração e relatório para `schemaVersion: 3`.
2. Remover `workingDirectory` de `CompositeSuiteConfig` e manter o campo
   opcional em `LeafSuiteConfig`.
3. Remover o acesso genérico ao diretório por `SuiteConfig`.
4. Simplificar o health check para validar e resolver somente diretórios de
   folhas contra o `workspaceRoot`.
5. Remover origem herdada, mapa de pais para diretórios e diagnóstico de
   conflito entre contextos parentais.
6. Tornar `PlannedSuiteKind` responsável pelos dados exclusivos de folha e
   composta, sem diretório sintético.
7. Adaptar runner e agregação para obter `cwd` exclusivamente da variante folha.
8. Adaptar os resultados JSON para manter diretório somente em
   `LeafSuiteResult`.
9. Adaptar CLI, relatório humano e terminal ao contrato estrutural das
   compostas.
10. Atualizar `.validation/config.json`, declarando diretório somente nas folhas
    que executam fora da raiz e removendo diretórios das compostas.
11. Regenerar e conferir os schemas versionados.
12. Atualizar testes específicos e preservar as garantias de execução já
    existentes.
13. Atualizar a documentação afetada pelo contrato.
14. Executar as validações específicas do crate e as suítes reais definidas na
    estratégia de testes.

## Critérios De Aceite

- `workingDirectory` existe somente em `LeafSuiteConfig`;
- suítes compostas e checks recusam o campo;
- folhas sem o campo executam na raiz;
- folhas com o campo executam no caminho canônico declarado;
- não existe herança, substituição ou conflito de diretórios entre suítes;
- uma folha possui o mesmo contexto independentemente do caminho usado para
  alcançá-la;
- o mesmo check pode executar em diretórios diferentes quando pertence a folhas
  diferentes;
- o planner não atribui diretório a suítes compostas;
- o runner nunca resolve ou recalcula diretórios;
- o JSON inclui `workingDirectory` somente em resultados de folhas;
- configuração e relatório aceitam somente `schemaVersion: 3`;
- o perfil executa os mesmos comandos nos mesmos diretórios efetivos;
- a composição, os níveis, a memoização, o progresso, os resumos e a integridade
  do repositório permanecem corretos;
- testes específicos e validações reais terminam sem mutações inesperadas.
