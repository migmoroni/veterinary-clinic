# Plano: Reporting Acessível Do Workspace Validator

## Objetivo

Adicionar apresentação colorida opcional e perfis visuais acessíveis ao
`workspace-validator`, mantendo uma saída sem cores como padrão e isolando
integralmente o renderer JSON da apresentação humana.

A arquitetura final separa:

```text
execution    -> progresso humano durante a validação
result/human -> resultado humano concluído
result/json  -> documento JSON concluído e sem apresentação terminal
theme        -> perfis e estilos semânticos compartilhados
format       -> formatação textual pura compartilhada
```

Cor é uma melhoria complementar. Estados, hierarquia e significado continuam
compreensíveis por texto, recuo, conectores e rótulos explícitos.

## Resultado Esperado

Ao concluir este plano:

- a saída humana não contém cores nem estilos ANSI por padrão;
- `--color` ativa a paleta padrão;
- `--color=<profile>` ativa um perfil visual específico;
- execução e resultado humano usam a mesma instância de tema;
- toda decisão de cor e atributo visual vive em `reporting/theme.rs`;
- renderizadores pedem estilos por função semântica, nunca por nome de cor;
- `PASS`, `FAIL`, `BLOCKED` e `SKIPPED` permanecem sempre escritos;
- `GROUP`, `SUITE`, `CHECK`, `TOOL` e `GATE` permanecem sempre escritos;
- os perfis não dependem de cor como única forma de distinção;
- o resultado JSON reside em módulo próprio e não depende de tema;
- JSON nunca contém sequências ANSI;
- largura, alinhamento e molduras continuam estáveis;
- o contrato de configuração, o relatório versionado e seus schemas não
  mudam.

## Estado Único Da Implementação

Esta alteração define a única arquitetura válida da apresentação. Adaptar os
consumidores diretamente para os módulos e APIs finais.

Não criar:

- renderizadores paralelos com e sem cor;
- constantes de cor espalhadas em `execution.rs` ou `result/human.rs`;
- códigos ANSI escritos manualmente;
- fallbacks para caminhos de módulos substituídos;
- aliases para funções anteriores de `result`;
- reexports destinados somente à compatibilidade;
- configurações de tema em `.validation/config.json`;
- persistência de preferências visuais no workspace;
- migrations ou conversores;
- documentação histórica sobre a disposição anterior.

`CONFIG_SCHEMA_VERSION` e `REPORT_SCHEMA_VERSION` permanecem em `4`.

## Arquitetura Alvo

```text
tools/workspace-validator/src/reporting/
├── mod.rs
├── execution.rs
├── format.rs
├── theme.rs
└── result/
    ├── mod.rs
    ├── human.rs
    └── json.rs
```

### `reporting/mod.rs`

Declara somente as fronteiras públicas e o módulo interno de formatação:

```rust
pub mod execution;
pub mod result;
pub mod theme;

mod format;
```

Não contém renderização, paleta, constantes visuais ou aliases.

### `reporting/execution.rs`

Continua responsável pela apresentação interativa dos eventos de
`ProgressReporter`.

Passa a:

- receber um `Theme` no construtor;
- aplicar estilos por papéis semânticos;
- usar templates neutros quando o tema é plain;
- remover estilos fixos como `.green`, `.red`, `.yellow`, `.cyan` e `.dim`;
- manter barras, tempos, conectores e ordem exatamente com a mesma semântica;
- continuar sem renderizar o relatório final.

### `reporting/result/human.rs`

Recebe um `ValidationReport` concluído e uma referência ao mesmo `Theme` usado
na execução:

```rust
pub fn render(report: &ValidationReport, theme: &Theme) -> String;
```

Aplica estilos aos tokens sem alterar o conteúdo textual ou a estrutura do
relatório.

### `reporting/result/json.rs`

Serializa exclusivamente o documento versionado:

```rust
pub fn render(report: &ValidationReport) -> Result<String, serde_json::Error>;
```

Este módulo pode importar somente:

- `ValidationReport`;
- `serde_json`.

Ele não importa:

- `Theme` ou `ThemeProfile`;
- `reporting::format`;
- `indicatif` ou `console`;
- tipos de progresso;
- planejamento;
- tipos da CLI.

### `reporting/result/mod.rs`

Declara explicitamente os formatos finais:

```rust
pub mod human;
pub mod json;
```

Não contém renderer, serialização ou reexports de funções.

### `reporting/format.rs`

Continua produzindo somente texto sem estilo:

- seleção;
- duração;
- resumo;
- rótulos de estado;
- molduras;
- largura estrutural.

Todo cálculo de tamanho acontece antes da aplicação de estilos. O módulo não
produz sequências ANSI e não depende de `Theme`.

### `reporting/theme.rs`

É a única fonte de estilos visuais. Contém:

- `Theme`;
- `ThemeProfile`;
- papéis semânticos;
- especificações das paletas;
- atributos tipográficos de cada perfil;
- aplicação local de estilo;
- suporte necessário aos tokens do `indicatif`;
- testes das invariantes visuais.

O módulo não conhece conteúdo de grupos, suítes ou checks. Ele estiliza papéis,
não dados de domínio.

## Contrato Da CLI

### Sintaxe

Adicionar `--color` aos comandos `validate` e `check`:

```sh
workspace-validator validate fast
workspace-validator validate fast --color
workspace-validator validate fast --color=high-contrast
workspace-validator check rust.workspace.compile --color=deuteranopia
```

Sem a flag:

```text
ThemeProfile::Plain
```

Com a flag sem valor:

```text
ThemeProfile::Standard
```

Com valor:

```text
ThemeProfile selecionado pelo usuário
```

### Parsing Sem Ambiguidade

O argumento `validate` já aceita um alvo posicional. Valores nomeados de cor
devem, portanto, exigir `=`:

```text
--color                  válido; seleciona standard
--color=deuteranopia     válido
--color deuteranopia     inválido
```

Configurar Clap com valor opcional, `default_missing_value = "standard"` e
`require_equals = true`. A forma exata deve ser comprovada por testes da CLI
antes de concluir a implementação.

### Perfis Expostos

Aceitar estes valores em kebab-case:

```text
standard
high-contrast
protanopia
deuteranopia
tritanopia
achromatopsia
low-vision
```

Não expor `plain` como valor de `--color`: a ausência da flag já representa a
saída plain.

### Relação Com `--format`

`--color` pertence somente à apresentação humana.

Estas combinações são válidas:

```sh
--format=human
--format=human --color
--format=human --color=protanopia
--format=json
```

Esta combinação é inválida e deve encerrar como erro de uso da CLI, código `3`:

```sh
--format=json --color
```

Recusar é preferível a ignorar silenciosamente uma solicitação explícita.

### `NO_COLOR`

A ferramenta já usa saída plain quando `--color` não está presente. Dessa
forma, respeita `NO_COLOR` por construção.

Uma opção explícita da linha de comando prevalece sobre o ambiente:

```text
NO_COLOR definido + sem --color -> plain
NO_COLOR definido + --color     -> standard
NO_COLOR definido + --color=X   -> perfil X
```

Não adicionar `auto`: cor nunca é ativada implicitamente por detecção de TTY.

## Modelos Rust

### Argumento Da CLI

Manter o tipo dependente de Clap dentro da camada `cli`:

```rust
#[derive(Clone, Copy, ValueEnum)]
enum ColorProfileArgument {
    Standard,
    HighContrast,
    Protanopia,
    Deuteranopia,
    Tritanopia,
    Achromatopsia,
    LowVision,
}
```

Implementar uma conversão explícita para o contrato de apresentação. O módulo
`reporting` não deve depender de Clap.

### Perfil De Tema

```rust
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ThemeProfile {
    Plain,
    Standard,
    HighContrast,
    Protanopia,
    Deuteranopia,
    Tritanopia,
    Achromatopsia,
    LowVision,
}
```

### Tema Resolvido

```rust
#[derive(Clone)]
pub struct Theme {
    profile: ThemeProfile,
    // estilos semânticos privados
}
```

API pública mínima:

```rust
impl Theme {
    pub fn plain() -> Self;
    pub fn for_profile(profile: ThemeProfile) -> Self;
    pub fn profile(&self) -> ThemeProfile;
}
```

A aplicação de papéis pode permanecer `pub(super)` para os renderizadores do
próprio módulo `reporting`.

### Reporter De Execução

Alterar o construtor para receber o tema:

```rust
impl TerminalExecutionReporter {
    pub fn new(theme: Theme) -> Self;
}
```

`Default` deve produzir `Theme::plain()`. Não criar um segundo construtor para
preservar a assinatura sem tema.

### Composição Na CLI

```rust
let theme = Theme::for_profile(resolved_profile);
let mut reporter = TerminalExecutionReporter::new(theme.clone());
let outcome = execution::run_with_progress(
    validated,
    plan,
    cancelled,
    &mut reporter,
);
let rendered = reporting::result::human::render(&outcome.report, &theme);
```

Para JSON:

```rust
let outcome = execution::run(validated, plan, cancelled);
let rendered = reporting::result::json::render(&outcome.report)?;
```

## Papéis Semânticos

Definir papéis suficientes para que os renderizadores nunca peçam cores
diretamente:

```text
heading
section
border
metadata
duration
path
shared
tool
group
suite
check
gate
success
failure
blocked
skipped
diagnostic_label
diagnostic_content
active_spinner
progress_complete
progress_pending
```

O nome exato do enum interno pode variar, mas cada uso visual deve corresponder
a um papel deste tipo.

Exemplo conceitual:

```rust
theme.paint(Role::Group, "GROUP")
theme.paint(Role::Success, "PASS")
theme.paint(Role::Duration, "10.42 s")
```

Não permitir chamadas como:

```rust
green("PASS")
cyan("GROUP")
```

## Perfis Visuais

### Regras Comuns

Todos os perfis devem preservar:

- rótulos textuais de estado e tipo;
- hierarquia por recuo e conectores;
- duração e caminhos em texto;
- marca `(shared)` para reutilização;
- detalhes de erro introduzidos por labels como `Reason`, `stdout` e `stderr`;
- conteúdo idêntico quando sequências de estilo são removidas.

Nenhuma informação pode ser comunicada somente por cor. A cor serve para
localização e leitura rápida.

### `Plain`

- não emite sequências SGR de cor ou atributo;
- não usa negrito, dim, sublinhado, itálico ou inversão ANSI;
- mantém todos os caracteres estruturais e rótulos;
- é o perfil padrão.

### `Standard`

- usa convenções familiares para sucesso, falha, bloqueio e omissão;
- diferencia tipos de nó sem colorir linhas completas;
- colore somente tokens semânticos;
- mantém contraste estrutural por texto, não apenas por tonalidade;
- evita excesso de fundo colorido.

### `HighContrast`

- prioriza intensidade e peso;
- não usa `dim`;
- usa negrito, sublinhado ou inversão somente em tokens curtos;
- mantém bordas legíveis sem competir com falhas;
- não depende apenas da diferença de matiz.

### `Protanopia`

- não usa vermelho versus verde como distinção;
- não depende de vermelho para destacar falha;
- combina tonalidade fora do eixo vermelho-verde com peso ou sublinhado;
- considera que tons vermelhos podem parecer menos luminosos.

### `Deuteranopia`

- não usa verde versus vermelho como distinção;
- diferencia sucesso e falha também por atributo visual;
- reserva as tonalidades mais distinguíveis para estados críticos;
- mantém tipos de nó identificáveis pelos próprios labels.

### `Tritanopia`

- não depende de azul versus verde;
- não depende de roxo versus vermelho;
- não depende de amarelo versus rosa;
- usa atributos e diferenças de intensidade junto das tonalidades escolhidas.

### `Achromatopsia`

- não usa matiz cromática;
- diferencia tokens por negrito, sublinhado, inversão e intensidade;
- mantém cada estado escrito integralmente;
- não é equivalente a `Plain`, pois ainda fornece hierarquia tipográfica ANSI.

### `LowVision`

- não usa `dim`;
- evita estilos de baixa intensidade;
- aplica ênfase forte e parcimoniosa;
- evita colorir blocos extensos;
- mantém duração, caminho e diagnóstico legíveis;
- não pressupõe que matiz compensa baixo contraste.

## Definição Das Paletas

As paletas devem existir como dados declarativos dentro de `theme.rs`, e não
como branches espalhados pelos renderizadores.

Cada perfil define todos os papéis. Não usar herança parcial que possa deixar
um novo papel sem decisão explícita.

Registrar junto de cada perfil:

- cor de primeiro plano, quando aplicável;
- atributos como bold, underline ou reverse;
- estilo do spinner ativo;
- estilo das partes concluída e pendente da barra;
- ausência explícita de `dim` nos perfis que o proíbem.

As cores concretas devem ser avaliadas com simulação dos três eixos de
deficiência de visão cromática. Como o terminal controla fundo, fonte e sua
própria paleta, não declarar conformidade absoluta de contraste para todas as
máquinas. Os rótulos textuais permanecem a garantia funcional.

## Biblioteca De Estilo

Adicionar `console = "0.16"` como dependência direta do
`workspace-validator`. A crate já integra o ecossistema usado por `indicatif` e
fornece estilos aplicáveis sem escrever escapes ANSI manualmente.

Regras:

- usar estilos por instância;
- não alterar estado global de cores do processo;
- forçar estilo somente quando o usuário seleciona `--color`;
- forçar ausência de estilo no perfil plain;
- usar `console::strip_ansi_codes` nas comparações entre saídas estilizadas e
  plain;
- resetar cada token após sua aplicação;
- não permitir que uma execução afete outra execução no mesmo processo;
- manter testes paralelos determinísticos.

Se a API concreta da versão resolvida não satisfizer alguma dessas garantias,
interromper antes de introduzir escapes manuais e avaliar uma biblioteca de
estilo equivalente com o mesmo contrato local.

## Integração Com `indicatif`

Os templates continuam pertencendo a `execution.rs`, pois definem layout e
progresso, não paleta.

As especificações visuais usadas nos placeholders devem vir do `Theme`.
Remover dos templates literais como:

```text
.green
.red
.yellow
.cyan
.blue
.dim
.bold
```

`theme.rs` pode fornecer especificações próprias para placeholders do
`indicatif`, desde que os valores cromáticos continuem centralizados e os
templates estruturais permaneçam no renderer de execução.

O perfil plain deve produzir templates sem atributos ANSI. Spinners, barras,
posições, tempos e mensagens continuam presentes.

## Integridade Do Layout

Sequências ANSI não contam como largura visível. Para evitar desalinhamento:

1. produzir labels, durações, resumos e molduras em texto plain;
2. calcular padding e largura sobre esse texto;
3. aplicar o tema somente aos tokens já dimensionados;
4. não truncar strings depois da inserção de escapes;
5. usar medição ANSI-aware apenas quando uma composição posterior for
   inevitável.

Comprovar por testes que:

- molduras continuam com a largura visual esperada;
- perfis não deslocam colunas;
- recuos e conectores não mudam;
- remover ANSI de uma saída colorida produz o mesmo conteúdo plain;
- textos longos não deixam resets ou escapes incompletos.

## Separação Do Resultado

Mover o conteúdo humano de `reporting/result.rs` para
`reporting/result/human.rs`.

Mover a serialização JSON para `reporting/result/json.rs`.

Criar `reporting/result/mod.rs` somente com as declarações dos dois módulos.

Remover `reporting/result.rs` após adaptar todos os consumidores. Não manter as
funções `reporting::result::human` e `reporting::result::json` como wrappers.

APIs finais:

```rust
reporting::result::human::render(&report, &theme)
reporting::result::json::render(&report)
```

## Direção Das Dependências

```text
contracts
    ↑
format      theme
   ↑          ↑
   ├──── execution ──── execution::progress + planning + indicatif
   └──── result::human

contracts ──── result::json ──── serde_json

cli -> reporting::theme
cli -> reporting::execution
cli -> reporting::result::human
cli -> reporting::result::json
```

Invariantes:

- `result::json` não depende de nenhum outro módulo de reporting;
- `theme` não depende da CLI;
- `format` não depende de `theme`;
- `execution` e `result::human` não dependem um do outro;
- `execution::progress` não depende de reporting;
- a CLI escolhe e compõe o perfil;
- nenhuma dependência circular é aceita.

## Testes

### Tema

Adicionar testes unitários em `theme.rs` para comprovar:

- `Plain` não produz escapes ANSI;
- todos os perfis definem todos os papéis;
- perfis coloridos produzem estilos locais e completos;
- `Achromatopsia` não usa matiz cromática;
- `HighContrast` e `LowVision` não usam `dim`;
- `Protanopia` e `Deuteranopia` não dependem de pares vermelho-verde;
- `Tritanopia` não depende dos pares de confusão documentados;
- cada estado conserva um atributo ou label distinguível além da cor;
- estilos não vazam entre instâncias de `Theme`.

### Resultado Humano

Mover os testes atuais para `result/human.rs` e adicionar:

- renderização plain sem ANSI;
- renderização standard com ANSI;
- conteúdo plain equivalente após remoção dos estilos;
- moldura com largura visual estável;
- estados e tipos sempre presentes em texto;
- execução compartilhada continua marcada por `(shared)`;
- detalhes de falha permanecem legíveis em todos os perfis.

### Resultado JSON

Adicionar testes em `result/json.rs` e nos testes externos:

- serialização continua idêntica ao contrato atual;
- nenhuma sequência ANSI existe no resultado;
- JSON é válido e desserializável como documento JSON;
- escolha de tema não participa da assinatura nem do conteúdo;
- schema e `schemaVersion` permanecem inalterados.

### Execução Interativa

Comprovar:

- `TerminalExecutionReporter::default()` usa plain;
- reporter com tema selecionado usa a mesma paleta do resultado humano;
- templates plain não contêm especificações de estilo;
- status concluídos continuam escritos;
- grupo, suíte e check ativo permanecem identificáveis;
- rodapé da execução mantém resultado e duração;
- barras e conectores preservam a largura visual.

### CLI

Cobrir:

- ausência de `--color`;
- `--color` sem valor;
- cada valor nomeado;
- valor desconhecido;
- exigência de `=` para valor nomeado;
- alvo posicional não consumido como perfil;
- uso nos comandos `validate` e `check`;
- rejeição com `--format=json`;
- código de saída `3` para uso inválido;
- opção explícita prevalecendo sobre `NO_COLOR`;
- help listando todos os perfis.

## Documentação

Atualizar `tools/workspace-validator/README.md` com:

- saída plain como padrão;
- exemplos de `--color` e perfis;
- tabela de perfis e finalidade;
- garantia de que cor não carrega significado exclusivo;
- precedência em relação a `NO_COLOR`;
- incompatibilidade entre JSON e `--color`;
- arquitetura `execution`, `result/human`, `result/json`, `theme` e `format`;
- limitação de contraste imposta pela paleta e pelo fundo do terminal;
- orientação para escolher perfis por necessidade visual.

Todo Rustdoc e comentário novo ou alterado permanece em inglês. Rustdoc explica
contratos e uso; comentários internos explicam decisões não óbvias.

## Referências De Acessibilidade

Usar como base:

- [W3C WCAG 2.2 — Use of Color](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color):
  informação não depende somente de cor;
- [W3C — Contrast Minimum](https://www.w3.org/WAI/WCAG21/Understanding/contrast-minimum):
  contraste de luminância é relevante para baixa visão e percepção reduzida;
- [W3C — Atypical colour response](https://www.w3.org/Graphics/atypical-color-response):
  diferentes deficiências possuem eixos de confusão distintos e uma única
  paleta não atende todas as pessoas;
- [National Eye Institute — Types of Color Vision Deficiency](https://www.nei.nih.gov/eye-health-information/eye-conditions-and-diseases/color-blindness/types-color-vision-deficiency):
  referência para protanopia, deuteranopia, tritanopia e acromatopsia;
- [NO_COLOR](https://no-color.org/): convenção de saída sem cor e precedência
  da escolha explícita da linha de comando.

Não afirmar certificação médica ou conformidade universal. Os perfis são
adaptações de apresentação que complementam os sinais textuais obrigatórios.

## Sequência De Implementação

### 1. Separar Os Formatos De Resultado

1. criar `reporting/result/`;
2. mover o renderer humano para `result/human.rs`;
3. mover o renderer JSON para `result/json.rs`;
4. criar `result/mod.rs` sem lógica;
5. adaptar imports e consumidores;
6. remover `reporting/result.rs`.

### 2. Introduzir O Contrato De Tema

1. adicionar a dependência direta de estilo;
2. criar `theme.rs`;
3. definir perfis e papéis semânticos;
4. definir todas as paletas declarativamente;
5. implementar aplicação local e sem estado global;
6. escrever testes das invariantes de cada perfil.

### 3. Adaptar A Execução

1. fazer `TerminalExecutionReporter` possuir um `Theme`;
2. tornar `Default` explicitamente plain;
3. remover cores fixas dos templates;
4. aplicar papéis semânticos a status, tipos e metadados;
5. preservar barras, árvore e tempos;
6. validar largura visível.

### 4. Adaptar O Resultado Humano

1. receber `&Theme` em `render`;
2. estilizar headings, seções, tipos, estados e metadados por papel;
3. manter toda informação textual;
4. aplicar estilo somente depois do cálculo estrutural;
5. preservar diagnósticos e conteúdo de subprocesso;
6. validar equivalência entre plain e saída colorida sem ANSI.

### 5. Integrar A CLI

1. adicionar o argumento nos comandos humanos executáveis;
2. implementar parsing sem ambiguidade;
3. mapear argumento de CLI para `ThemeProfile`;
4. resolver plain quando a flag estiver ausente;
5. rejeitar combinação com JSON;
6. fornecer o mesmo tema à execução e ao resultado.

### 6. Atualizar Testes E Documentação

1. atualizar testes unitários e externos;
2. atualizar help e README;
3. revisar Rustdoc;
4. procurar cores fixas fora de `theme.rs`;
5. procurar caminhos substituídos de `result`;
6. inspecionar saídas reais plain e de cada perfil.

## Verificações Específicas

Executar durante a implementação:

```sh
cargo fmt --all -- --check
cargo test -p workspace-validator --all-targets
cargo clippy -p workspace-validator --all-targets -- -D warnings
cargo doc -p workspace-validator --no-deps
pnpm validate fast
pnpm validate fast --color
pnpm validate fast --color=deuteranopia
```

Validar separadamente o JSON por parsing, sem misturá-lo com saída de progresso.

## Critérios De Aceite

- a estrutura física de `reporting` corresponde à arquitetura definida;
- `result/human.rs` e `result/json.rs` possuem dependências separadas;
- JSON não importa nem recebe tema;
- sem `--color`, execução e resultado não contêm estilo ANSI;
- `--color` seleciona `Standard`;
- todos os perfis nomeados são aceitos e documentados;
- valores nomeados exigem `=`;
- `--color` com JSON é recusado com erro de uso;
- execução e resultado humano usam exatamente o mesmo perfil;
- todas as cores e atributos estão centralizados em `theme.rs`;
- não existem literais de cores nos renderizadores;
- nenhum estado ou tipo depende apenas de cor;
- `Achromatopsia` não usa matiz;
- `LowVision` e `HighContrast` não usam `dim`;
- perfis de visão cromática evitam seus eixos de confusão principais;
- texto plain e texto colorido sem ANSI são semanticamente idênticos;
- molduras e colunas mantêm largura visual;
- JSON permanece idêntico em estrutura e conteúdo;
- schemas e versões permanecem inalterados;
- não existem wrappers ou reexports dos caminhos substituídos;
- README e Rustdoc descrevem somente a arquitetura final;
- testes, formatação, Clippy, Rustdoc e validações reais passam.

## Fora Do Escopo

- detecção automática de TTY para ativar cor;
- ativação implícita de cores;
- configuração de tema em `.validation/config.json`;
- temas personalizados por arquivo do usuário;
- persistência da escolha de perfil;
- certificação médica dos perfis;
- garantia de contraste sobre qualquer tema de terminal;
- alteração do contrato JSON;
- alteração de schemas ou versões;
- alteração da lógica de execução dos checks;
- novos formatos além de human e JSON;
- modo alternativo de progresso para leitores de tela;
- paralelismo ou mudanças no DAG.
