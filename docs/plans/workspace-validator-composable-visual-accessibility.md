# Plano: Acessibilidade Visual Componível No Workspace Validator

## Objetivo

Separar as decisões visuais do `workspace-validator` em dois eixos
independentes e combináveis:

```text
paleta       -> como cores e sinais cromáticos distinguem papéis semânticos
apresentação -> como intensidade, espaçamento e densidade favorecem a leitura
```

Essa composição permite, por exemplo, usar uma paleta adequada à deuteranopia
com a apresentação de baixa visão:

```sh
workspace-validator validate --color=deuteranopia --presentation=low-vision
```

O terminal continua responsável por família e tamanho da fonte. A ferramenta
não tenta controlar zoom, DPI ou configuração tipográfica do emulador de
terminal. O modo `low-vision` atua somente sobre recursos que a aplicação
controla de forma portável: ênfase, intensidade, espaçamento, densidade,
separadores e indicadores de progresso.

## Resultado Esperado

Ao concluir este plano:

- a saída humana permanece sem cor e sem ANSI por padrão;
- `--color` seleciona exclusivamente uma paleta visual;
- `--presentation` seleciona exclusivamente um modo de apresentação;
- qualquer paleta pode ser combinada com qualquer apresentação;
- `standard` e `low-vision` são modos de apresentação;
- `standard`, `high-contrast`, `protanopia`, `deuteranopia`, `tritanopia` e
  `achromatopsia` são paletas;
- `low-vision` funciona com ou sem cor;
- uma apresentação nunca escolhe uma matiz concreta;
- uma paleta nunca altera espaçamento, densidade ou estrutura do relatório;
- execução e resultado usam a mesma combinação resolvida;
- os rótulos textuais continuam carregando todo o significado funcional;
- o resultado JSON permanece sem tema, ANSI ou opções de apresentação;
- configuração, relatório, schemas e suas versões permanecem inalterados.

## Estado Único Da Implementação

Este plano define o contrato visual da ferramenta. Adaptar diretamente a CLI,
o reporting, os testes e a documentação para esse contrato.

Não criar:

- aliases de `--color=low-vision`;
- nomes depreciados para os perfis substituídos;
- parsing duplo dos mesmos modos;
- fallbacks para combinações inválidas;
- preferências visuais em `.validation/config.json`;
- campos de apresentação em `ValidationReport`;
- detecção automática de deficiência visual;
- alteração automática da fonte do terminal;
- escapes ANSI escritos manualmente;
- estado global de estilo;
- migrations, conversores ou camadas de compatibilidade.

`CONFIG_SCHEMA_VERSION` e `REPORT_SCHEMA_VERSION` permanecem em `4`.

## Vocabulário

### Paleta

A paleta define a identidade visual dos papéis semânticos:

- cores de primeiro plano;
- cores dos elementos estruturais;
- sinais tipográficos mínimos necessários à própria paleta;
- estilo-base dos tokens de sucesso, falha, bloqueio e omissão.

A paleta não define:

- linhas em branco;
- largura de indicadores;
- densidade do relatório;
- agrupamento de informações;
- tamanho de fonte;
- disposição de seções.

### Apresentação

A apresentação define como o mesmo conteúdo é disposto e enfatizado:

- intensidade e atributos adicionais;
- atributos removidos, como `dim`;
- espaçamento entre seções;
- largura dos indicadores de progresso;
- força visual de molduras e separadores;
- densidade das linhas.

A apresentação não contém nomes concretos de cores e nunca altera o
foreground definido pela paleta ativa.

### Tema Resolvido

O tema resolvido combina uma paleta e uma apresentação para produzir:

- o estilo final de cada papel semântico;
- os modificadores usados pelo `indicatif`;
- as métricas visuais usadas por execução e resultado;
- as regras de moldura e separação.

## Contrato Da CLI

### Paleta De Cores

Os comandos `validate` e `check` aceitam:

```sh
workspace-validator validate fast --color
workspace-validator validate fast --color=standard
workspace-validator validate fast --color=high-contrast
workspace-validator validate fast --color=protanopia
workspace-validator validate fast --color=deuteranopia
workspace-validator validate fast --color=tritanopia
workspace-validator validate fast --color=achromatopsia
```

Valores válidos de `--color`:

```text
standard
high-contrast
protanopia
deuteranopia
tritanopia
achromatopsia
```

Regras:

- ausência de `--color` seleciona a paleta `Plain`;
- `--color` sem valor seleciona `Standard`;
- um valor nomeado exige `--color=<PALETTE>`;
- `plain` não é exposto como valor, pois corresponde à ausência da flag;
- `low-vision` não é valor válido de `--color`.

### Modo De Apresentação

Os mesmos comandos aceitam:

```sh
workspace-validator validate fast --presentation=standard
workspace-validator validate fast --presentation=low-vision
```

Valores válidos de `--presentation`:

```text
standard
low-vision
```

Regras:

- ausência da flag seleciona `Standard`;
- o valor é obrigatório quando a flag está presente;
- a forma nomeada exige `--presentation=<MODE>`;
- `--presentation` sem valor é erro de uso;
- `--presentation low-vision` é inválido;
- o modo não ativa uma paleta implicitamente.

### Combinações

Exemplos válidos:

```sh
# Texto plain e apresentação regular.
workspace-validator validate fast

# Paleta padrão e apresentação regular.
workspace-validator validate fast --color

# Sem cor, com ênfase e espaçamento para baixa visão.
workspace-validator validate fast --presentation=low-vision

# Paleta específica combinada com baixa visão.
workspace-validator validate fast \
  --color=deuteranopia \
  --presentation=low-vision

# Paleta de alto contraste com apresentação regular.
workspace-validator check rust.workspace.compile \
  --color=high-contrast \
  --presentation=standard
```

Matriz de resolução:

| `--color` | `--presentation` | Resultado |
| --- | --- | --- |
| ausente | ausente | plain, sem ANSI e com densidade padrão |
| presente | ausente | paleta selecionada com apresentação padrão |
| ausente | `low-vision` | apresentação expandida e não cromática |
| presente | `low-vision` | paleta selecionada com apresentação expandida |

### Relação Com JSON

`--color` e `--presentation` pertencem somente ao formato humano.

São válidos:

```sh
workspace-validator validate fast --format=human
workspace-validator validate fast --format=human --presentation=low-vision
workspace-validator validate fast --format=json
```

São inválidos e retornam código de uso `3`:

```sh
workspace-validator validate fast --format=json --color
workspace-validator validate fast --format=json --presentation=standard
workspace-validator validate fast --format=json \
  --color=deuteranopia \
  --presentation=low-vision
```

Uma solicitação visual explícita não é ignorada silenciosamente.

### Relação Com `NO_COLOR`

`NO_COLOR` controla somente a decisão cromática:

```text
NO_COLOR + sem --color                -> paleta Plain
NO_COLOR + --color                    -> paleta Standard
NO_COLOR + --color=<PALETTE>          -> paleta solicitada
NO_COLOR + --presentation=low-vision  -> sem cor, com apresentação low-vision
```

Uma escolha explícita de `--color` prevalece sobre `NO_COLOR`. Uma escolha de
apresentação pode usar negrito, sublinhado ou intensidade ANSI, mas não passa a
usar matizes quando `--color` está ausente.

Não adicionar ativação automática por TTY.

## Arquitetura Alvo

Organizar o tema como um domínio interno próprio:

```text
tools/workspace-validator/src/reporting/
├── mod.rs
├── execution.rs
├── format.rs
├── theme/
│   ├── mod.rs
│   ├── palette.rs
│   ├── presentation.rs
│   └── style.rs
└── result/
    ├── mod.rs
    ├── human.rs
    └── json.rs
```

Remover `reporting/theme.rs` depois de adaptar seus consumidores. Não manter os
dois caminhos simultaneamente.

### `theme/mod.rs`

É a fronteira do tema resolvido. Contém:

- `Theme`;
- `PaletteProfile`;
- `PresentationProfile`;
- papéis semânticos;
- composição entre paleta e apresentação;
- APIs consumidas pelos renderizadores;
- testes das combinações completas.

Não contém tabelas extensas de cores nem detalhes de `console::Style`.

### `theme/palette.rs`

Contém somente:

- especificações declarativas das paletas;
- cores por papel semântico;
- cor de destaque de cada paleta;
- atributos-base necessários à distinção de tokens;
- invariantes específicas de visão cromática.

Não conhece CLI, relatórios, grupos, suítes, checks ou métricas de layout.

### `theme/presentation.rs`

Contém somente:

- especificações declarativas de apresentação;
- atributos adicionados ou removidos por papel;
- uso estrutural da cor de destaque, sem conhecer sua matiz;
- espaçamento e densidade;
- largura de indicadores;
- regras de intensidade.

Não define `Red`, `Green`, `Cyan` ou qualquer outra cor concreta.

### `theme/style.rs`

Contém os primitivos privados de resolução:

- cor terminal;
- conjunto de atributos;
- estilo-base;
- modificadores de apresentação;
- merge determinístico;
- conversão para `console::Style`;
- conversão para modificadores do `indicatif`.

Não conhece conteúdo do relatório nem opções da CLI.

## Modelos Rust

### Argumentos Da CLI

Tipos dependentes de Clap permanecem em `cli`:

```rust
#[derive(Clone, Copy, ValueEnum)]
enum ColorPaletteArgument {
    Standard,
    HighContrast,
    Protanopia,
    Deuteranopia,
    Tritanopia,
    Achromatopsia,
}

#[derive(Clone, Copy, ValueEnum)]
enum PresentationArgument {
    Standard,
    LowVision,
}
```

Nos comandos `Validate` e `Check`:

```rust
color: Option<ColorPaletteArgument>,
presentation: Option<PresentationArgument>,
```

Manter conversões explícitas para os tipos do reporting. O módulo `theme` não
depende de Clap.

### Perfis De Reporting

```rust
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum PaletteProfile {
    Plain,
    Standard,
    HighContrast,
    Protanopia,
    Deuteranopia,
    Tritanopia,
    Achromatopsia,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum PresentationProfile {
    Standard,
    LowVision,
}
```

Não manter `ThemeProfile`, pois ele representa dois eixos diferentes no mesmo
tipo.

### Tema Resolvido

```rust
#[derive(Clone)]
pub struct Theme {
    palette_profile: PaletteProfile,
    presentation_profile: PresentationProfile,
    // estilos e métricas resolvidos permanecem privados
}
```

API pública mínima:

```rust
impl Theme {
    pub fn plain() -> Self;

    pub fn resolve(
        palette: PaletteProfile,
        presentation: PresentationProfile,
    ) -> Self;

    pub fn palette_profile(&self) -> PaletteProfile;
    pub fn presentation_profile(&self) -> PresentationProfile;
}
```

`Theme::plain()` equivale exatamente a:

```rust
Theme::resolve(PaletteProfile::Plain, PresentationProfile::Standard)
```

A aplicação de papéis, molduras e métricas pode permanecer `pub(super)`.

### Composição Na CLI

A CLI resolve uma única instância para todo o ciclo humano:

```rust
let palette = color
    .map(PaletteProfile::from)
    .unwrap_or(PaletteProfile::Plain);

let presentation = presentation
    .map(PresentationProfile::from)
    .unwrap_or(PresentationProfile::Standard);

let theme = Theme::resolve(palette, presentation);
let mut reporter = TerminalExecutionReporter::new(theme.clone());
```

O mesmo `theme` é entregue a:

```text
reporting::execution::TerminalExecutionReporter
reporting::result::human::render
```

O fluxo JSON não cria `Theme`.

## Algoritmo De Composição

Para cada papel semântico, resolver o estilo nesta ordem:

1. começar com um estilo vazio;
2. aplicar foreground e atributos-base da paleta;
3. remover os atributos proibidos pela apresentação;
4. adicionar os atributos exigidos pela apresentação;
5. aplicar a política estrutural da apresentação;
6. produzir um `ResolvedStyle` imutável.

Regras obrigatórias:

- `PresentationProfile` nunca fornece uma cor concreta;
- `PaletteProfile::Plain` nunca fornece foreground ou destaque cromático;
- `LowVision` remove `DIM` depois da paleta;
- um atributo removido pela apresentação não pode reaparecer no merge;
- a resolução não depende de ordem de renderização;
- cada instância é local e não altera estado global;
- todos os papéis possuem decisão explícita em todas as paletas e
  apresentações;
- bordas recebem estilo separadamente dos labels para evitar vazamento visual;
- cálculo de largura acontece sobre texto sem ANSI.

As apresentações preservam o foreground de cada papel semântico. A paleta
`HighContrast` define diretamente suas cores estruturais, enquanto `Plain`
mantém o foreground padrão do terminal.

## Modos De Apresentação

### `Standard`

- mantém a densidade atual do relatório;
- não adiciona espaçamento vertical;
- mantém indicadores de progresso com largura regular;
- não promove bordas para a cor de destaque;
- com paleta `Plain`, não emite ANSI;
- com outra paleta, preserva os estilos-base da paleta.

### `LowVision`

- remove `DIM` de todos os papéis;
- não usa estilos de baixa intensidade;
- enfatiza labels, estados e cabeçalhos curtos;
- mantém texto diagnóstico em foreground legível, sem inversão extensa;
- adiciona duas linhas visuais de respiro acima e abaixo de cada divisão
  principal do resultado, inclusive depois do cabeçalho geral e antes do
  rodapé final;
- usa os mesmos conectores explícitos de `GROUP`, `SUITE` e `CHECK` nas árvores
  de execução e resultado em todas as apresentações;
- adiciona uma linha visual de respiro entre itens individuais de listas e
  entre nós internos das árvores de execução e resultado;
- mantém os conectores verticais das hierarquias atravessando esse respiro;
- usa duas linhas entre etapas principais da execução e uma linha entre os nós
  internos de cada etapa;
- separa metadados, árvore, resultados contabilizados e resumo com clareza;
- usa indicadores de progresso mais largos, respeitando a largura visível da
  moldura;
- mantém conectores e profundidade da árvore;
- mantém uma informação lógica por linha quando a apresentação compacta puder
  prejudicar a leitura;
- não ativa cor por conta própria;
- não tenta aumentar a fonte do terminal.

O modo deve favorecer leitura sem transformar o relatório em uma interface
diferente. Conteúdo, ordem, contagens, IDs, durações e diagnósticos permanecem
semanticamente iguais.

## Métricas De Apresentação

Definir um contrato privado e declarativo, por exemplo:

```rust
struct PresentationMetrics {
    progress_width: usize,
    section_gap: usize,
    item_gap: usize,
    execution_gap: usize,
}
```

Os nomes podem ser refinados durante a implementação, mas as decisões devem
ficar centralizadas em `theme/presentation.rs`.

Regras:

- `execution.rs` e `result/human.rs` consultam métricas do `Theme`;
- renderizadores não comparam diretamente `PresentationProfile`;
- não espalhar `if low_vision` pelos renderizadores;
- valores de largura não ficam duplicados em templates;
- nenhuma métrica altera conteúdo do `ValidationReport`;
- as linhas continuam dentro da largura visual definida pela moldura;
- ANSI nunca participa do cálculo de padding.

## Paletas

### `Plain`

- não fornece matiz;
- não fornece atributos-base;
- combinada com `Standard`, produz saída totalmente sem ANSI;
- combinada com `LowVision`, recebe somente os atributos da apresentação.

### `Standard`

- usa convenções familiares de terminal;
- colore somente tokens semânticos;
- mantém bordas estruturais no foreground padrão do terminal;
- não depende de cor para comunicar estado.

### `HighContrast`

- usa cores brilhantes para separar papéis semânticos;
- define diretamente uma cor estrutural de alta visibilidade;
- pode ser combinada com `Standard` ou `LowVision`.

### `Protanopia` E `Deuteranopia`

- não usam vermelho versus verde como distinção;
- definem cores estruturais compatíveis com a própria paleta;
- mantêm estado escrito integralmente;
- continuam válidas quando combinadas com qualquer apresentação.

### `Tritanopia`

- não depende de azul versus verde;
- não depende de roxo versus vermelho;
- não depende de amarelo versus rosa;
- define papéis cromáticos coerentes com essas restrições.

### `Achromatopsia`

- não usa matiz cromática;
- usa somente foreground padrão, branco e atributos não cromáticos;
- mantém distinção textual e tipográfica;
- pode ser combinada com `Standard` ou `LowVision`.

## Integração Com O Reporting

### Execução

`reporting::execution` continua responsável somente pelo progresso ativo.

Adaptar para:

- obter largura da barra pelo tema;
- obter modificadores já resolvidos pelo tema;
- manter labels explícitos de `GROUP`, `SUITE`, `CHECK`, `PASS`, `FAIL`,
  `BLOCKED` e `SKIPPED`;
- usar espaçamento definido pela apresentação;
- preservar o bloco concluído antes do resultado;
- não conhecer nomes de paleta ou apresentação.

### Resultado Humano

`reporting::result::human` continua recebendo:

```rust
pub fn render(report: &ValidationReport, theme: &Theme) -> String;
```

Adaptar para:

- consultar espaçamento e densidade no tema;
- preservar todas as seções e informações;
- inserir o respiro de `LowVision` somente por API semântica do tema;
- estilizar bordas e labels em segmentos independentes;
- não comparar perfis diretamente.

### Resultado JSON

`reporting::result::json` permanece isolado e não importa:

- `Theme`;
- `PaletteProfile`;
- `PresentationProfile`;
- `console`;
- `indicatif`;
- métricas de layout.

## Direção Das Dependências

Nesta representação, `A -> B` significa que `A` pode importar `B`:

```text
theme::palette      -> theme::style
theme::presentation -> theme::style
theme::mod          -> theme::palette + theme::presentation + theme::style

reporting::execution    -> theme + format
reporting::result::human -> theme + format
reporting::result::json  -> contracts + serde_json

cli -> theme + execution + result
```

Invariantes:

- `palette` não depende de `presentation`;
- `presentation` não depende de `palette`;
- somente `theme::mod` compõe os dois eixos;
- `theme` não depende da CLI;
- `format` não depende de `theme`;
- `result::json` não depende de nenhum módulo visual;
- execução e resultado humano não dependem entre si;
- nenhuma dependência circular é aceita.

## Testes

### Composição Do Tema

Cobrir a matriz completa entre:

```text
7 paletas x 2 apresentações = 14 combinações
```

Comprovar que:

- toda combinação resolve todos os papéis;
- `Plain + Standard` não emite ANSI;
- `Plain + LowVision` não introduz matiz;
- `LowVision` remove `DIM` de qualquer paleta;
- apresentações não substituem foreground por cor concreta;
- paletas não alteram métricas;
- o merge é determinístico;
- estilos não vazam entre instâncias.

### Invariantes Das Paletas

Comprovar que:

- `Achromatopsia` não usa matiz cromática;
- `Protanopia` e `Deuteranopia` não dependem de vermelho ou verde;
- `Tritanopia` evita os pares de confusão definidos;
- todas as paletas mantêm labels textuais;
- stripping de ANSI preserva tokens, IDs, ordem e contagens;
- bordas comuns usam foreground do terminal;
- a paleta `HighContrast` define diretamente sua cor de borda.

### Métricas E Layout

Comprovar que:

- `Standard` mantém densidade regular;
- `LowVision` adiciona o espaçamento definido entre seções;
- `LowVision` adiciona uma linha entre itens individuais, mantendo diagnósticos
  junto ao resultado a que pertencem;
- `LowVision` usa a largura expandida de progresso;
- molduras mantêm largura visual estável nas 14 combinações;
- linhas não recebem escapes antes do cálculo de padding;
- cantos, separadores e linhas verticais usam o mesmo estilo estrutural;
- conectores hierárquicos permanecem contínuos nas linhas de respiro;
- labels não vazam cor para as bordas;
- conteúdo e hierarquia permanecem completos em todos os modos.

### CLI

Cobrir em `tests/cli.rs`:

- ausência das duas flags;
- `--color` sem valor;
- cada valor de paleta;
- cada valor de apresentação;
- combinações representativas entre os dois eixos;
- `--presentation` sem valor;
- exigência de `=` para valores nomeados;
- aceitação de `--color=high-contrast`;
- rejeição de `--color=low-vision`;
- valores desconhecidos;
- comportamento nos comandos `validate` e `check`;
- precedência explícita sobre `NO_COLOR`;
- apresentação sem cor quando `--color` está ausente;
- rejeição das duas opções com `--format=json`;
- código de saída `3` para uso inválido;
- help com paletas e apresentações em categorias distintas.

### Reporting

Comprovar que:

- execução e resultado usam a mesma combinação;
- o bloco de execução permanece concluído no terminal;
- uma linha vazia separa o bloco de execução do resultado em todas as
  apresentações humanas;
- o resultado é impresso logo abaixo dessa separação;
- `LowVision` é aplicado igualmente às duas etapas;
- o renderer JSON não recebe tema e não contém ANSI;
- `ValidationReport` serializado permanece inalterado;
- schemas versionados permanecem inalterados.

### Comandos Específicos

Executar durante a implementação:

```sh
cargo fmt --all -- --check
cargo test -p workspace-validator --all-targets
cargo clippy -p workspace-validator --all-targets -- -D warnings
cargo doc -p workspace-validator --no-deps
git diff --check
```

Exercitar também a saída real:

```sh
pnpm validate fast
pnpm validate fast --color
pnpm validate fast --presentation=low-vision
pnpm validate fast --color=deuteranopia --presentation=low-vision
pnpm validate fast --color=high-contrast --presentation=standard
```

Inspecionar largura, bordas, espaçamento e continuidade visual no terminal.

## Documentação

Atualizar `tools/workspace-validator/README.md` para documentar:

- os dois eixos independentes;
- a tabela de paletas;
- a tabela de apresentações;
- exemplos de composição;
- saída plain como padrão;
- relação com `NO_COLOR`;
- incompatibilidade com JSON;
- ausência de controle sobre tamanho de fonte;
- recomendação de usar zoom e fonte do próprio terminal quando necessário;
- garantia de que cor não carrega significado exclusivo;
- arquitetura interna de `reporting/theme/`.

Todo Rustdoc e comentário novo ou alterado permanece em inglês. Rustdoc explica
contratos e uso; comentários `//` explicam decisões internas não óbvias.

## Sequência De Implementação

### 1. Criar O Domínio De Tema

1. criar `reporting/theme/`;
2. mover papéis e composição para `theme/mod.rs`;
3. mover paletas para `theme/palette.rs`;
4. mover primitivas para `theme/style.rs`;
5. criar apresentações em `theme/presentation.rs`;
6. implementar o merge determinístico;
7. remover `reporting/theme.rs`.

### 2. Adaptar A CLI

1. separar os enums dependentes de Clap;
2. manter `high-contrast` e retirar `low-vision` dos valores de `--color`;
3. adicionar `--presentation=<MODE>` a `validate` e `check`;
4. resolver os dois eixos antes da execução humana;
5. rejeitar opções visuais com JSON;
6. atualizar help e erros de uso.

### 3. Adaptar A Execução

1. consumir métricas do tema;
2. centralizar a largura da barra;
3. aplicar modificadores resolvidos;
4. aplicar espaçamento entre seções e entre itens de `LowVision` sem branches
   por enum;
5. preservar o encerramento do bloco de execução.

### 4. Adaptar O Resultado Humano

1. consumir métricas do tema;
2. aplicar espaçamento entre seções e entre itens individuais;
3. preservar conteúdo e ordem;
4. manter bordas e labels estilizados separadamente;
5. validar largura visual.

### 5. Consolidar Testes E Documentação

1. testar as 14 combinações no domínio do tema;
2. testar parsing e incompatibilidades da CLI;
3. testar execução e resultado;
4. comprovar isolamento do JSON;
5. atualizar o README;
6. executar os comandos específicos da implementação.

## Critérios De Aceite

O plano está concluído quando:

- paleta e apresentação possuem tipos e módulos distintos;
- `--color` e `--presentation` podem ser usados separadamente ou juntos;
- `high-contrast` existe exclusivamente como paleta;
- `standard` e `low-vision` são as únicas apresentações;
- `low-vision` existe somente como apresentação;
- a ausência das flags produz saída sem ANSI;
- `low-vision` funciona com todas as paletas e também sem cor;
- nenhuma apresentação escolhe uma cor concreta;
- nenhuma paleta altera layout;
- a ferramenta não tenta alterar tamanho de fonte;
- execução e resultado apresentam a mesma combinação;
- JSON permanece estruturalmente e visualmente isolado;
- schemas e versões permanecem em `4`;
- os testes específicos e a inspeção real do terminal são aprovados;
- a documentação descreve somente o contrato final.
