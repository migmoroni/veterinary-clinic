# Plano: Ciclo De Vida Do Reporting No Workspace Validator

## Objetivo

Organizar `tools/workspace-validator/src/reporting` pelas duas etapas distintas
da apresentação:

```text
execution -> apresenta o progresso enquanto a validação está em andamento
result    -> apresenta o relatório imutável depois que a validação termina
```

A estrutura deve expressar essa separação nos nomes dos módulos, nas APIs
públicas, nos imports e na documentação. Funções puras usadas pelas duas etapas
ficam em um módulo interno de formatação.

Esta é uma refatoração arquitetural. Comandos, códigos de saída, contratos,
schemas, conteúdo apresentado e comportamento de execução permanecem
inalterados.

## Resultado Esperado

Ao concluir este plano:

- `reporting::execution` contém somente a apresentação interativa da execução;
- `reporting::result` contém somente renderizadores de um resultado concluído;
- `reporting::format` contém somente formatação pura compartilhada;
- `reporting::mod` declara a arquitetura e não concentra implementação;
- o executor continua publicando eventos por
  `execution::progress::ProgressReporter`;
- o reporting de execução apenas observa eventos e nunca inicia processos;
- o reporting de resultado recebe um `ValidationReport` pronto e nunca observa
  eventos de progresso;
- o modo humano mantém o bloco de execução seguido pelo bloco de resultado;
- o modo JSON permanece silencioso durante a execução;
- os testes unitários permanecem junto aos módulos proprietários;
- os testes externos continuam em `tools/workspace-validator/tests`;
- não permanecem módulos chamados `reporting::terminal` ou
  `reporting::human`.

## Estado Único Da Implementação

A ferramenta está em desenvolvimento e possui somente a arquitetura final
definida neste plano. Mover as implementações diretamente para seus módulos
proprietários e adaptar todos os consumidores na mesma alteração.

Não criar:

- reexports para os caminhos substituídos;
- aliases para `TerminalProgress`;
- wrappers para `reporting::human` ou `reporting::json`;
- módulos duplicados durante o resultado final;
- adapters de compatibilidade;
- feature flags para alternar disposições;
- migrations ou scripts de conversão;
- documentação sobre nomes ou caminhos anteriores.

`CONFIG_SCHEMA_VERSION` e `REPORT_SCHEMA_VERSION` permanecem em `4`. Nenhum
campo serializado da configuração ou do relatório muda.

## Arquitetura Alvo

```text
tools/workspace-validator/src/reporting/
├── mod.rs
├── format.rs
├── execution.rs
└── result.rs
```

### API Exposta

`reporting/mod.rs` deve declarar:

```rust
/// Interactive presentation of an active validation run.
pub mod execution;

/// Rendering of an immutable completed validation report.
pub mod result;

mod format;
```

Não reexportar as funções e os tipos na raiz de `reporting`. Os consumidores
devem declarar a etapa do ciclo de vida que utilizam:

```rust
reporting::execution::TerminalExecutionReporter::new();
reporting::result::human(&report);
reporting::result::json(&report);
```

Essa forma impede chamadas semanticamente vagas como `reporting::human` e
mantém a fronteira visível nos imports.

## Responsabilidades

### `reporting::execution`

Apresenta o estado transitório de uma validação em andamento. O módulo recebe
eventos tipados, conserva somente estado visual e escreve por meio de
`indicatif`.

Contém:

- `TerminalExecutionReporter`;
- implementação de `Default`;
- implementação de `ProgressReporter`;
- estado das barras e linhas ativas;
- apresentação das fases operacionais;
- apresentação de `GROUP`, `SUITE` e check ativo;
- indicação de grupos e suítes reutilizados;
- cabeçalho e rodapé do bloco `Execution`;
- estilos e helpers exclusivos das barras;
- testes unitários dos helpers visuais de execução.

Não contém:

- serialização JSON;
- travessia de `ValidationReport` concluído;
- renderização da seção `Counted outcomes`;
- execução de comandos ou checks;
- acesso ao repositório;
- planejamento do DAG;
- regras de contabilização do resultado final.

O tipo público final deve ser:

```rust
pub struct TerminalExecutionReporter {
    // estado visual privado
}
```

O nome mantém explícitos o meio (`Terminal`), a etapa (`Execution`) e o papel
(`Reporter`). Não introduzir um nome genérico que sugira ser o próprio executor.

### `reporting::result`

Renderiza um `ValidationReport` completo sem consultar estado transitório da
execução.

Expõe:

```rust
pub fn human(report: &ValidationReport) -> String;

pub fn json(report: &ValidationReport) -> Result<String, serde_json::Error>;
```

`human` contém:

- moldura `Workspace Validator`;
- seleção, resultado e duração;
- ferramentas requeridas;
- árvore concluída de grupos, suítes e checks;
- marcação de referências compartilhadas;
- checks e gate contabilizados;
- detalhes de falha;
- resumo final e fechamento do bloco.

`json` serializa o mesmo contrato imutável com `serde_json::to_string_pretty`.
Não deve produzir progresso, mensagens auxiliares ou escrita própria em
`stdout`/`stderr`.

O módulo não importa:

- `indicatif`;
- `ProgressReporter`;
- `ProgressPhase`;
- `PlannedGroup`;
- `PlannedSuite`;
- `ExecutionNodeRef`;
- tipos de processo, cancelamento ou repositório operacional.

### `reporting::format`

Contém somente funções puras necessárias às duas apresentações:

- formatação de seleção;
- formatação de duração;
- formatação de resumo;
- rótulo textual de `Status`;
- conversão visual de `OverallResult` para `Status`, caso compartilhada;
- construção das linhas de moldura;
- largura estável da moldura.

As funções devem usar visibilidade `pub(super)` ou a menor visibilidade que
permita o consumo pelos módulos irmãos. `format` não faz I/O, não mantém estado
e não conhece `indicatif`.

Helpers usados por uma única etapa permanecem no módulo proprietário. Exemplos:

```text
tree_prefix            -> execution
active_check_message   -> execution
phase_label            -> execution
indent                 -> result
render_failure         -> result
render_group_tree      -> result
```

Não transformar `format` em uma coleção genérica de utilitários.

### `reporting::mod`

Contém somente:

- Rustdoc da responsabilidade geral;
- declaração dos módulos;
- nenhuma regra de apresentação;
- nenhum estado;
- nenhum renderer intermediário;
- nenhum alias de API.

## Direção Das Dependências

Nesta representação, `A -> B` significa que `A` pode importar `B`:

```text
reporting::format    -> contracts
reporting::execution -> contracts, planning, execution::progress,
                        reporting::format, indicatif
reporting::result    -> contracts, reporting::format, serde_json
cli                  -> execution, reporting::execution, reporting::result
```

Regras obrigatórias:

- `reporting::format` não depende de `execution` nem dos renderizadores;
- `reporting::result` não depende de `reporting::execution`;
- `reporting::execution` não depende de `reporting::result`;
- os dois módulos podem compartilhar somente funções puras de `format`;
- `execution::progress` continua definindo o trait e não importa `reporting`;
- a implementação terminal continua sendo conectada pela camada `cli`;
- nenhuma dependência circular é aceita.

## Relação Com O Executor

Existem duas responsabilidades diferentes chamadas de execução no domínio:

```text
crate::execution
    executa ferramentas, checks, grupos, suítes e repositório

crate::reporting::execution
    apresenta os eventos emitidos por crate::execution
```

O Rustdoc de `reporting::execution` deve registrar explicitamente que esse
módulo é um observador e não possui comportamento operacional.

O trait continua em:

```text
execution/progress.rs
```

Isso preserva a inversão existente:

```text
executor -> ProgressReporter <- TerminalExecutionReporter
```

O executor conhece apenas o trait. A CLI escolhe entre:

- `TerminalExecutionReporter` para formato humano;
- `SilentProgress` para formato JSON e consumidores programáticos silenciosos.

## Integração Na CLI

Atualizar a composição humana para:

```rust
let mut reporter = reporting::execution::TerminalExecutionReporter::new();
let outcome = execution::run_with_progress(
    validated,
    plan,
    cancelled,
    &mut reporter,
);
let rendered = reporting::result::human(&outcome.report);
```

Atualizar a composição JSON para:

```rust
let outcome = execution::run(validated, plan, cancelled);
let rendered = reporting::result::json(&outcome.report)?;
```

Preservar:

- instalação do handler de cancelamento;
- códigos de saída;
- silêncio do progresso em JSON;
- impressão única do resultado concluído;
- ordem `Execution` seguida de `Result` no modo humano;
- separação visual entre execuções consecutivas.

## Formatação Compartilhada

Mover de `reporting/mod.rs` para `reporting/format.rs`:

```text
FRAME_WIDTH
format_selection
format_duration
format_summary
frame_rule
```

Avaliar a duplicação atual dos rótulos de status. Quando as duas etapas
produzem exatamente o mesmo texto para `PASS`, `FAIL`, `BLOCKED` e `SKIPPED`,
usar uma função pura compartilhada `status_label`. Manter no módulo proprietário
qualquer transformação que possua semântica exclusiva de uma etapa.

Não alterar:

- largura da moldura;
- precisão de duração;
- textos dos estados;
- pluralização;
- símbolos e conectores da árvore;
- uso de cor e estilo do `indicatif`;
- ordem das seções.

## Testes

### Testes Unitários Em `src`

Manter testes junto ao código proprietário com `#[cfg(test)] mod tests`:

```text
format.rs
    duração, resumo, status e largura da moldura

execution.rs
    conectores da árvore, mensagem do check ativo e helpers de progresso

result.rs
    árvore concluída, referências compartilhadas, contagem e limites visuais
```

Não mover esses testes para `tools/workspace-validator/tests`, pois eles
validam helpers privados e detalhes internos de apresentação.

### Testes Externos

Atualizar consumidores públicos em `tools/workspace-validator/tests` para os
novos caminhos. O teste de repositório, por exemplo, deve usar:

```rust
reporting::result::human(&outcome.report)
```

Manter em testes externos somente comportamento observável pela API pública,
como:

- resultado humano contém o gate;
- resultado JSON corresponde ao contrato versionado;
- CLI humana apresenta execução e resultado;
- CLI JSON não apresenta progresso.

### Verificações Específicas

Executar durante a implementação:

```sh
cargo fmt --all -- --check
cargo test -p workspace-validator --all-targets
cargo clippy -p workspace-validator --all-targets -- -D warnings
cargo doc -p workspace-validator --no-deps
pnpm validate fast
```

Inspecionar também uma execução humana real e confirmar a permanência de:

```text
Workspace Validator · Execution
...
Execution PASS/FAIL/BLOCKED
Workspace Validator · Result
...
Validation complete
```

## Documentação

Atualizar `tools/workspace-validator/README.md` para explicar:

- execução e resultado como etapas diferentes;
- `reporting::execution` como adapter interativo de `ProgressReporter`;
- `reporting::result` como renderização de `ValidationReport`;
- `reporting::format` como implementação interna compartilhada;
- modo humano com duas etapas visuais;
- modo JSON silencioso durante a execução.

Atualizar o Rustdoc de módulos, tipos e funções diretamente alterados. Todo
comentário novo ou modificado permanece em inglês:

- `///` explica o contrato e o uso de APIs;
- `//` explica decisões internas não óbvias;
- comentários não narram movimentações de arquivos;
- documentação descreve somente a arquitetura vigente.

## Sequência De Implementação

### 1. Extrair Formatação Pura

1. criar `reporting/format.rs`;
2. mover constantes e helpers compartilhados;
3. mover seus testes unitários;
4. ajustar visibilidade e imports;
5. comprovar que nenhuma função faz I/O ou conhece estado de execução.

### 2. Formalizar Reporting De Execução

1. mover a implementação interativa para `reporting/execution.rs`;
2. renomear `TerminalProgress` para `TerminalExecutionReporter`;
3. manter a implementação de `ProgressReporter`;
4. manter helpers e testes exclusivos da apresentação ativa;
5. adaptar imports para `reporting::format`;
6. remover `reporting/terminal.rs`.

### 3. Formalizar Reporting De Resultado

1. mover o renderer concluído para `reporting/result.rs`;
2. manter `human` como renderer textual;
3. mover `json` para o mesmo módulo;
4. manter helpers e testes exclusivos do relatório final;
5. adaptar imports para `reporting::format`;
6. remover `reporting/human.rs`.

### 4. Reduzir A Fachada

1. deixar `reporting/mod.rs` somente com documentação e módulos;
2. remover funções e constantes deslocadas;
3. não criar reexports de compatibilidade;
4. atualizar a documentação da arquitetura no módulo.

### 5. Atualizar Consumidores

1. atualizar `cli/mod.rs`;
2. atualizar testes externos;
3. atualizar imports e documentação do crate;
4. procurar referências a `TerminalProgress`, `reporting::terminal`,
   `reporting::human` e `reporting::json`;
5. comprovar que nenhuma referência substituída permanece.

### 6. Validar Comportamento

1. executar testes unitários e externos;
2. executar Clippy e Rustdoc;
3. comparar visualmente o fluxo humano;
4. comprovar silêncio do fluxo JSON;
5. executar o perfil real `fast`.

## Critérios De Aceite

- a pasta `reporting` contém somente `mod.rs`, `format.rs`, `execution.rs` e
  `result.rs`;
- `reporting::execution::TerminalExecutionReporter` é a implementação
  interativa de `ProgressReporter`;
- `reporting::result::{human, json}` renderiza relatórios concluídos;
- `reporting::format` não é parte da API pública;
- `reporting/mod.rs` não contém lógica de renderização;
- `reporting::execution` não serializa nem percorre o relatório final;
- `reporting::result` não importa `indicatif` nem eventos de progresso;
- `reporting::format` contém somente funções puras compartilhadas;
- a CLI compõe explicitamente execução e resultado;
- o bloco de execução permanece visível antes do resultado humano;
- JSON permanece sem progresso interativo;
- conteúdo, ordem, estilos e contagens das saídas permanecem equivalentes;
- códigos de saída e cancelamento permanecem equivalentes;
- schemas e versões permanecem inalterados;
- testes unitários permanecem nos módulos proprietários;
- não existem aliases, reexports ou módulos dos caminhos substituídos;
- README e Rustdoc representam somente a arquitetura final;
- formatação, testes, Clippy, Rustdoc e o perfil `fast` passam.

## Fora Do Escopo

- alterar o layout visual da execução;
- alterar o layout visual do resultado;
- adicionar novos formatos de saída;
- introduzir logs estruturados;
- mudar o contrato de `ProgressReporter`;
- mudar `ValidationReport`;
- alterar schemas ou suas versões;
- alterar planejamento ou ordem dos checks;
- introduzir paralelismo;
- mover testes unitários para a pasta externa `tests`;
- criar abstrações para múltiplos terminais ou múltiplos backends ainda
  inexistentes.
