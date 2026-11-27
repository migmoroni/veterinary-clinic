# Plano: Workspace Docs

## Objetivo

Criar `tools/workspace-docs/`, uma ferramenta CLI genérica para compor um único
site estático de documentação a partir de geradores, documentos Markdown e
sites estáticos independentes.

A ferramenta não interpreta código Rust, TypeScript, Svelte ou qualquer domínio
de produto. Cada gerador especializado continua responsável por sua própria
documentação. `workspace-docs` coordena a execução, normaliza a publicação,
acrescenta navegação comum, constrói a busca global, valida os links e publica o
resultado de forma transacional.

```text
fontes declaradas
├── cargo doc
├── TypeDoc
├── Markdown
└── diretórios estáticos
          |
          v
  workspace-docs build
          |
          +-- valida configuração e ferramentas
          +-- gera cada fonte em isolamento
          +-- monta cada fonte em seu caminho público
          +-- acrescenta navegação compartilhada
          +-- gera portal e busca global
          +-- valida links, âncoras e arquivos
          +-- publica build/docs com staging e rollback
          v
     um único site
```

O resultado constitui um único **site**, não um único documento HTML. Cada
gerador mantém suas páginas e recursos sob um caminho próprio, todos servidos
pela mesma raiz, com uma barra global e uma busca comum.

## Resultado Esperado

Ao concluir este plano:

- `tools/workspace-docs/` contém um crate Rust autocontido e reutilizável;
- `.documentation/config.json` contém somente o perfil deste workspace;
- o crate não conhece `veterinary-clinic`, `vet-app`, `@vet/*` ou nomes de
  módulos do produto;
- Rustdoc, TypeDoc e Markdown são publicados sob uma raiz estática única;
- toda página HTML recebe navegação global sem perder o conteúdo ou os recursos
  de seu gerador;
- a busca consulta conjuntamente todas as fontes habilitadas;
- links internos, fragmentos e recursos referenciados são validados antes da
  publicação;
- uma falha preserva integralmente a última saída válida;
- `workspace-docs serve` oferece visualização local em HTTP;
- relatórios humanos e JSON descrevem ferramentas, fontes, páginas, busca,
  links e publicação;
- schemas versionados documentam a configuração e o relatório;
- `pnpm docs` é a única entrada pnpm e encaminha os subcomandos à CLI;
- a ferramenta possui README, Rustdoc e comentários internos em inglês;
- nenhum código da ferramenta entra nos bundles ou no runtime dos apps.

## Estado Único Da Implementação

`workspace-docs` nasce com um único contrato vigente. Implementar diretamente:

- `schemaVersion: 1` para configuração e relatório;
- os comandos e os módulos finais definidos neste plano;
- somente os três tipos de fonte `command`, `markdown` e `static`;
- somente o provider de busca `pagefind` e a opção explícita `none`;
- somente a estrutura final de saída e os caminhos públicos atuais.

Não criar conversores de configuração, versões alternativas do schema,
aliases, reexports de transição, fallbacks silenciosos, feature flags ou duas
formas de executar a mesma responsabilidade.

## Princípios De Arquitetura

### Orquestração Em Vez De Reimplementação

O crate trata geradores externos como produtores de sites estáticos. Ele não:

- analisa AST de linguagens;
- extrai assinaturas de código;
- reproduz Rustdoc ou TypeDoc;
- converte modelos semânticos entre linguagens;
- altera o conteúdo técnico produzido por cada gerador;
- depende de APIs internas desses geradores.

O contrato comum de uma fonte gerada é um diretório contendo documentos HTML e
seus recursos. A partir desse limite, a composição é independente da linguagem
que originou os arquivos.

### Motor Genérico E Perfil Consumidor

A separação física é:

```text
tools/workspace-docs/             motor, assets, schemas, fixtures e testes
.documentation/config.json        composição deste workspace
.documentation/typedoc.json       configuração própria do TypeDoc
.documentation/tsconfig.json      contexto TypeScript da documentação
package.json                      entrada pnpm do workspace
build/docs/                       saída gerada e ignorada pelo Git
```

O crate pode ser compilado e usado em outro repositório sem os arquivos de
`.documentation/`. A configuração é descoberta pela CLI ou recebida por
`--config`.

### Um Site Com Áreas Independentes

A saída deste workspace segue:

```text
build/docs/
├── index.html
├── _workspace-docs/
│   ├── app.js
│   ├── shell.css
│   ├── site.json
│   └── search/
├── guides/
├── api/
│   ├── rust/
│   └── typescript/
└── workspace-docs-manifest.json
```

`index.html` é o portal principal. As áreas `guides`, `api/rust` e
`api/typescript` preservam a navegação interna produzida por suas fontes. A
barra global fornece retorno ao portal, troca de área e busca.

Não usar `iframe`. Todas as páginas permanecem endereçáveis, pesquisáveis e
navegáveis diretamente.

### Composição HTML Estruturada

Usar um parser/rewriter HTML para modificar documentos gerados. Não localizar
`<head>`, `<body>` ou tags por concatenação e substituição textual.

Cada página recebe:

- referência ao asset global calculada para o `basePath` configurado;
- metadados do site e da fonte;
- um elemento próprio da barra global no início do `body`;
- marcação para excluir a barra do índice de busca;
- atributo que identifica a fonte proprietária da página.

A barra global é implementada como Web Component com Shadow DOM para isolar seu
estilo dos temas de Rustdoc, TypeDoc e outras fontes. Uma regra global mínima
reserva o espaço vertical da barra sem redefinir tipografia, cores ou layout do
conteúdo proprietário.

Documentos sem estrutura HTML completa, documentos que já contenham os IDs
reservados pela ferramenta e erros de parsing tornam a fonte inválida. A
ferramenta não publica parcialmente esses documentos.

### Busca Estática Global

Pagefind indexa a árvore final depois da composição HTML. A busca:

- usa somente os documentos das fontes com `includeInSearch: true`;
- ignora navegação, scripts, estilos e elementos marcados pela barra global;
- registra a fonte como metadado e filtro;
- retorna links sob o `basePath` configurado;
- funciona sem backend e sem requisições para serviços externos;
- é executada antes da validação e publicação finais.

O suporte a Pagefind fica em um adapter interno próprio. O restante do motor não
importa conceitos de Pagefind.

### Publicação Transacional

Todo build ocorre em um diretório temporário irmão de `outputDirectory`, no
mesmo filesystem. A ferramenta somente substitui a saída configurada depois de:

1. concluir todas as fontes;
2. compor todas as páginas;
3. gerar a busca;
4. validar links, fragmentos e recursos;
5. escrever o manifest final;
6. sincronizar e fechar os arquivos gerados.

Uma falha remove apenas o staging daquela execução. A saída válida já publicada
permanece intacta. A ativação move a saída vigente para um backup irmão, move o
staging para o caminho final e remove o backup somente depois do sucesso. Se a
troca não concluir, o processo restaura o backup. Essa garantia é transacional;
o plano não promete uma troca de diretórios estritamente atômica em todas as
plataformas.

`outputDirectory` deve ser descendente de `workspaceRoot`, não pode ser a raiz
do workspace nem conter a configuração, uma raiz de entrada ou o código da
ferramenta.

### Determinismo

Aplicar as seguintes regras:

- percorrer diretórios e páginas em ordem lexical;
- gerar navegação na ordem declarada das fontes;
- não inserir timestamps no HTML ou no manifest estático;
- normalizar separadores de caminhos públicos para `/`;
- serializar JSON de forma estável;
- produzir o mesmo portal e manifest para as mesmas entradas;
- manter timestamps e durações apenas no relatório de execução.

Não implementar cache nesta versão. Um cache seguro exigiria que cada gerador
declarasse integralmente suas entradas; builds completos mantêm o contrato
correto e previsível.

## Dependências E Checkpoint De Autorização

Antes de alterar manifests ou lockfiles durante a implementação, apresentar ao
usuário a lista final de dependências e solicitar autorização em campo de texto
livre, conforme `AGENTS.md`.

Dependências Rust previstas:

- `clap`, para a CLI;
- `serde` e `serde_json`, para configuração, manifest e relatório;
- `schemars`, para schemas JSON derivados dos contratos Rust;
- `semver`, para requisitos de ferramentas externas;
- `thiserror`, para erros estruturados;
- `ctrlc`, para cancelamento coordenado;
- `indicatif`, para progresso humano;
- `sha2`, para identidade da configuração e do manifest;
- `walkdir` e `globset`, para travessia e seleção determinísticas;
- `pulldown-cmark`, para a fonte Markdown;
- `lol_html`, para composição e inspeção HTML estruturadas;
- `url`, para resolução de links;
- `tiny_http` e `mime_guess`, para o servidor local;
- `tempfile` como dependência de desenvolvimento.

Dependências de desenvolvimento do workspace pnpm previstas:

- `typedoc`, em release estável cujo peer range inclua TypeScript `6.0.x`;
- `pagefind`, em release estável compatível com Node `>=22.0.0`.

Comprovar a compatibilidade declarada antes da instalação. Não forçar peer
dependencies, não reduzir a versão de TypeScript e não instalar prerelease para
contornar incompatibilidade. Se uma release estável compatível não estiver
disponível, interromper o checkpoint e apresentar o bloqueio ao usuário.

Selecionar versões das crates compatíveis com o MSRV declarado pelo novo crate
e registrá-las no `Cargo.lock` da raiz.

## Estrutura Alvo

```text
tools/workspace-docs/
├── Cargo.toml
├── README.md
├── assets/
│   ├── app.js
│   ├── portal.css
│   └── shell.css
├── schemas/
│   ├── config.schema.json
│   └── build-report.schema.json
├── src/
│   ├── lib.rs
│   ├── main.rs
│   ├── error.rs
│   ├── process.rs
│   ├── contracts/
│   │   ├── mod.rs
│   │   ├── config.rs
│   │   └── report.rs
│   ├── config/
│   │   ├── mod.rs
│   │   ├── loader.rs
│   │   ├── paths.rs
│   │   └── validation.rs
│   ├── planning/
│   │   └── mod.rs
│   ├── generation/
│   │   ├── mod.rs
│   │   ├── command.rs
│   │   ├── markdown.rs
│   │   └── static_site.rs
│   ├── composition/
│   │   ├── mod.rs
│   │   ├── assets.rs
│   │   ├── html.rs
│   │   ├── links.rs
│   │   ├── manifest.rs
│   │   ├── portal.rs
│   │   └── publish.rs
│   ├── search/
│   │   ├── mod.rs
│   │   └── pagefind.rs
│   ├── serving/
│   │   └── mod.rs
│   ├── reporting/
│   │   ├── mod.rs
│   │   ├── human.rs
│   │   └── terminal.rs
│   └── cli/
│       └── mod.rs
└── tests/
    ├── cli.rs
    ├── config.rs
    ├── generation.rs
    ├── composition.rs
    ├── publishing.rs
    ├── schemas.rs
    ├── serving.rs
    └── common/
        └── mod.rs

.documentation/
├── config.json
├── typedoc.json
└── tsconfig.json
```

Não criar diretórios adicionais para arquivos isolados. Manter primitivas
transversais pequenas em `error.rs` e `process.rs`.

## Direção Das Dependências Internas

Nesta representação, `A -> B` significa que `A` pode importar `B`:

```text
contracts

config      -> contracts, error
planning    -> contracts, config
process     -> error
generation  -> contracts, planning, process
composition -> contracts, planning, generation
search      -> contracts, planning, process
serving     -> config, error
reporting   -> contracts
cli         -> config, planning, generation, composition,
               search, serving, reporting, process
```

Regras:

- `contracts` não importa módulos operacionais;
- `config` não executa ferramentas nem escreve saídas;
- `planning` produz um plano imutável e não inicia processos;
- `generation` não publica a saída final;
- `composition` não conhece Rustdoc, TypeDoc ou comandos específicos;
- `search` recebe o site composto e devolve um resultado estruturado;
- `serving` serve somente uma saída já publicada;
- `reporting` não executa build;
- `cli` é a camada de composição superior;
- nenhuma dependência circular é aceita.

## Contrato Da CLI

### Comandos

```text
workspace-docs config validate
workspace-docs build [--format human|json]
workspace-docs serve [--bind 127.0.0.1] [--port 4174]
workspace-docs list
workspace-docs explain source <source-id>
```

Comportamento:

- `config validate` valida integralmente o documento sem executar ferramentas;
- `list` apresenta fontes, tipos, mounts e participação na busca;
- `explain source` apresenta comando efetivo, diretórios e caminhos públicos sem
  executar a fonte;
- `build` executa o pipeline completo;
- `serve` exige uma saída publicada válida e não inicia build implicitamente;
- `serve` atende somente `GET` e `HEAD`, sem listagem de diretórios;
- `--config <path>` substitui a descoberta para todos os comandos;
- `--format json` não emite progresso transitório em `stdout`.

### Códigos De Saída

| Código | Significado |
| --- | --- |
| `0` | operação concluída |
| `1` | fonte, busca ou validação de conteúdo falhou |
| `2` | ferramenta obrigatória indisponível ou incompatível |
| `3` | uso ou configuração inválida |
| `4` | integridade, composição ou publicação falhou |
| `130` | execução interrompida |

### Entrada pnpm

Adicionar somente:

```json
{
  "scripts": {
    "docs": "cargo run --quiet --locked -p workspace-docs --"
  }
}
```

Uso:

```sh
pnpm docs config validate
pnpm docs list
pnpm docs build
pnpm docs serve
```

Não criar scripts pnpm individuais para cada fonte ou subcomando.

## Contrato Da Configuração

### Descoberta E Caminhos

A CLI procura `.documentation/config.json` no diretório atual e em cada
ancestral até a raiz do filesystem. `--config` recebe um arquivo explícito.

Regras obrigatórias:

- o arquivo deve ser regular;
- `workspaceRoot` é relativo ao diretório da configuração;
- caminhos declarados são relativos a `workspaceRoot`;
- entradas devem existir e permanecer contidas no workspace;
- a saída deve permanecer contida no workspace e respeitar as restrições de
  publicação;
- `mountPath` usa segmentos URL, nunca caminhos do filesystem;
- mounts duplicados, sobrepostos ou reservados são recusados;
- propriedades desconhecidas são recusadas;
- comandos são executados sem shell;
- argumentos não recebem glob, expansão de variável ou substituição de shell;
- o token `{sourceOutput}` só é aceito como argumento completo de fontes
  `command` e é substituído pelo diretório temporário isolado daquela fonte;
- caminhos absolutos específicos da máquina não entram no arquivo versionado.

### Forma Canônica

```json
{
  "$schema": "../tools/workspace-docs/schemas/config.schema.json",
  "schemaVersion": 1,
  "workspaceRoot": "..",
  "outputDirectory": "build/docs",
  "site": {
    "title": "Veterinary Apps",
    "description": "Documentação técnica do workspace",
    "language": "pt-BR",
    "basePath": "/"
  },
  "limits": {
    "maxFilesPerSource": 100000,
    "maxBytesPerSource": 2147483648,
    "maxHtmlBytesPerPage": 16777216,
    "maxProcessOutputBytes": 1048576
  },
  "tools": [
    {
      "id": "cargo",
      "program": "cargo",
      "baseArgs": [],
      "requiresTools": [],
      "versionArgs": ["--version"],
      "versionParser": "firstSemver",
      "versionRequirement": ">=1.87.0"
    },
    {
      "id": "node",
      "program": "node",
      "baseArgs": [],
      "requiresTools": [],
      "versionArgs": ["--version"],
      "versionParser": "firstSemver",
      "versionRequirement": ">=22.0.0"
    },
    {
      "id": "pnpm",
      "program": "pnpm",
      "baseArgs": [],
      "requiresTools": ["node"],
      "versionArgs": ["--version"],
      "versionParser": "firstSemver",
      "versionRequirement": ">=11.22.0"
    },
    {
      "id": "typedoc",
      "program": "pnpm",
      "baseArgs": ["exec", "typedoc"],
      "requiresTools": ["pnpm"],
      "versionArgs": ["--version"],
      "versionParser": "firstSemver"
    },
    {
      "id": "pagefind",
      "program": "pnpm",
      "baseArgs": ["exec", "pagefind"],
      "requiresTools": ["pnpm"],
      "versionArgs": ["--version"],
      "versionParser": "firstSemver"
    }
  ],
  "sources": [
    {
      "kind": "markdown",
      "id": "guides",
      "label": "Guias",
      "description": "Arquitetura e desenvolvimento",
      "mountPath": "guides",
      "sourceDirectory": "docs",
      "include": ["*.md"],
      "exclude": [],
      "includeInSearch": true
    },
    {
      "kind": "command",
      "id": "rust",
      "label": "Rust",
      "description": "Referência das APIs Rust",
      "mountPath": "api/rust",
      "workingDirectory": ".",
      "toolId": "cargo",
      "args": [
        "doc",
        "--workspace",
        "--no-deps",
        "--target-dir",
        "{sourceOutput}"
      ],
      "siteRoot": "doc",
      "entryPoint": "index.html",
      "timeoutSeconds": 1800,
      "includeInSearch": true
    },
    {
      "kind": "command",
      "id": "typescript",
      "label": "TypeScript",
      "description": "Referência das APIs TypeScript",
      "mountPath": "api/typescript",
      "workingDirectory": ".",
      "toolId": "typedoc",
      "args": [
        "--options",
        ".documentation/typedoc.json",
        "--out",
        "{sourceOutput}"
      ],
      "siteRoot": ".",
      "entryPoint": "index.html",
      "timeoutSeconds": 1800,
      "includeInSearch": true
    }
  ],
  "search": {
    "provider": "pagefind",
    "toolId": "pagefind"
  }
}
```

O schema usa enums discriminados por `kind` e `provider`. Campos pertencentes a
uma variante não são aceitos em outra.

### Ferramentas

`ToolConfig` define:

- `id` estável;
- `program` sem shell;
- `baseArgs` sempre antepostos aos argumentos da operação;
- dependências entre ferramentas;
- comando e parser de versão;
- requisito SemVer opcional.

Validar IDs, duplicações, dependências ausentes e ciclos antes de qualquer
preflight. O fechamento de ferramentas considera somente as fontes selecionadas
e o provider de busca vigente.

### Fonte `command`

Uma fonte `command`:

- executa um gerador externo;
- recebe um diretório temporário exclusivo em `{sourceOutput}`;
- declara `siteRoot` relativamente a esse diretório;
- deve produzir `entryPoint` como arquivo regular;
- não pode escrever diretamente em `outputDirectory`;
- falha quando o processo, os limites ou a estrutura de saída forem inválidos.

Não inferir o diretório gerado procurando arquivos. `siteRoot` e `entryPoint`
são contratos explícitos.

### Fonte `markdown`

Uma fonte `markdown`:

- seleciona arquivos por globs relativos a `sourceDirectory`;
- recusa symlinks e arquivos fora da raiz;
- exige UTF-8 válido;
- usa o primeiro `#` como título da página;
- converte `README.md` em `index.html`;
- converte `<nome>.md` em `<nome>/index.html`;
- gera um índice da fonte quando nenhum `README.md` é selecionado;
- reescreve links entre Markdown para os caminhos HTML correspondentes;
- preserva fragmentos;
- renderiza tabelas, listas de tarefas, notas de rodapé e blocos de código
  habilitados explicitamente pelo parser;
- escapa HTML bruto em vez de executá-lo;
- não executa componentes, templates ou scripts embutidos.

O portal Markdown usa os mesmos assets do site principal. Não introduzir outro
framework de frontend.

### Fonte `static`

Uma fonte `static` copia um site HTML já produzido:

```json
{
  "kind": "static",
  "id": "components",
  "label": "Componentes",
  "description": "Referência visual dos componentes",
  "mountPath": "components",
  "sourceDirectory": "build/component-docs",
  "entryPoint": "index.html",
  "includeInSearch": true
}
```

Ela não executa comandos. Aplicar as mesmas regras de arquivos, limites,
composição HTML e validação usadas para saídas de `command`.

### Mounts E Caminhos Reservados

Reservar:

- `index.html`;
- `_workspace-docs/`;
- `workspace-docs-manifest.json`;
- qualquer caminho interno temporário da publicação.

Um mount não pode ser prefixo segmentado de outro. Por exemplo, `api` e
`api/rust` não podem pertencer a fontes distintas. `api/rust` e
`api/typescript` são válidos porque nenhum contém o outro.

### `basePath`

`basePath`:

- começa e termina com `/`;
- usa somente segmentos URL válidos;
- vale para portal, assets, busca e páginas compostas;
- permite servir o mesmo build em `/` ou em um subcaminho como
  `/veterinary-apps/`;
- não altera caminhos físicos no staging.

Todos os links globais são produzidos a partir desse contrato. As referências
internas já geradas dentro de cada fonte permanecem relativas ao próprio mount.

## Contrato Do TypeDoc Deste Workspace

Criar `.documentation/typedoc.json` para documentar a API pública dos packages:

- `packages/types`;
- `packages/core-local`;
- `packages/ui`;
- `packages/modules`;
- `packages/app-services`.

Criar `.documentation/tsconfig.json` com resolução `bundler`, modo estrito e os
tipos necessários para resolver os imports atuais dos packages. A configuração
não muda os tsconfigs de build do aplicativo.

Regras:

- os entry points correspondem às APIs exportadas pelos packages;
- subpath exports públicos permanecem navegáveis;
- símbolos externos e dependências não são copiados como APIs próprias;
- warnings de links ou exports inválidos falham o gerador;
- código de `apps/vet-app/src/routes` não vira API pública;
- arquivos `.svelte` não recebem um parser próprio dentro de
  `workspace-docs`;
- a documentação visual de componentes não integra esta implementação.

Não massificar comentários TypeScript neste plano. A ferramenta publica os
contratos atuais; o enriquecimento editorial de cada package pertence ao módulo
proprietário e pode ocorrer incrementalmente.

## Pipeline De Build

### 1. Configuração

1. descobrir ou receber o arquivo;
2. desserializar;
3. validar o schema versionado;
4. validar referências, IDs, mounts, limites e caminhos;
5. produzir `ValidatedConfig` sem efeitos colaterais.

### 2. Planejamento

Produzir um plano imutável contendo:

- ferramentas necessárias e sua ordem;
- fontes na ordem declarada;
- diretórios de entrada canônicos;
- staging de cada fonte;
- mounts físicos e públicos;
- etapas de composição, busca, validação e publicação.

### 3. Preflight

Executar comandos de versão somente das ferramentas necessárias. Uma ferramenta
indisponível ou incompatível bloqueia suas fontes e impede o build antes da
criação do staging.

### 4. Geração Isolada

Criar um staging por fonte e processá-las sequencialmente. A execução sequencial
evita concorrência em caches e arquivos auxiliares dos geradores externos.

Para cada fonte:

1. emitir progresso;
2. gerar ou copiar o site;
3. validar limites de arquivos e bytes;
4. recusar symlinks, sockets, devices e outros arquivos especiais;
5. confirmar `entryPoint` quando aplicável;
6. registrar páginas, recursos, duração e saída do processo.

Falhas encerram o pipeline sem montar ou publicar saídas parciais.

### 5. Montagem

Copiar cada site validado para seu `mountPath` dentro do staging final. Não
sobrescrever arquivos. Qualquer colisão constitui erro de integridade.

### 6. Portal E Assets

Gerar:

- portal responsivo em `index.html`;
- navegação global na ordem das fontes;
- manifest público do site;
- assets compartilhados sob `_workspace-docs/`;
- metadados de título, idioma e descrição.

O portal apresenta o nome do workspace como primeiro sinal visual, lista as
áreas documentais e oferece busca. Usar HTML semântico, foco visível, contraste
adequado e navegação completa por teclado. Não carregar fontes, analytics ou
recursos externos.

### 7. Composição Das Páginas

Percorrer todos os HTMLs montados em ordem lexical e aplicar o rewriter
estruturado. O processo:

- preserva doctype e encoding;
- não formata novamente o documento inteiro;
- não altera links internos da fonte sem necessidade;
- injeta exatamente uma barra global;
- calcula URLs a partir de `basePath`;
- adiciona metadados da fonte usados pela busca;
- falha de maneira explícita ao encontrar documento inválido.

### 8. Busca

O adapter Pagefind executa sobre o staging final. A CLI monta os argumentos
necessários; a configuração não recebe comandos livres para essa etapa.

Validar:

- exit code do indexador;
- presença do bundle esperado;
- ausência de caminhos absolutos da máquina nos assets públicos;
- capacidade de carregar o módulo principal da busca;
- existência de ao menos uma página indexada quando há fontes pesquisáveis.

### 9. Integridade De Links

Construir um índice das páginas, arquivos e IDs HTML. Validar:

- `href`, `src` e cada candidato de `srcset` local;
- links relativos e absolutos sob `basePath`;
- diretórios que resolvem para `index.html`;
- fragmentos na mesma página e em outras páginas;
- links Markdown reescritos;
- entry points das fontes;
- links globais da barra e do portal.

Ignorar somente protocolos externos reconhecidos, como `http`, `https`,
`mailto` e `tel`. Recusar URLs locais que escapem da raiz publicada. Elementos
executáveis com esquemas inseguros não são introduzidos pela ferramenta.

### 10. Manifest E Publicação

Gerar `workspace-docs-manifest.json` com:

- versão do contrato;
- hash da configuração normalizada;
- título, idioma e `basePath`;
- fontes, tipos, mounts e entry points;
- contagens de páginas, arquivos e bytes;
- provider de busca e caminho de seus assets.

O manifest não inclui timestamps, caminhos absolutos ou saídas de subprocessos.
Depois da validação, publicar transacionalmente e emitir o relatório final.

## Servidor Local

`workspace-docs serve` serve `outputDirectory` em HTTP para que módulos,
WebAssembly e busca funcionem sem limitações de `file://`.

Regras:

- bind padrão `127.0.0.1`;
- porta padrão `4174`;
- bind não local exige argumento explícito;
- somente `GET` e `HEAD`;
- sem directory listing;
- diretórios resolvem para `index.html`;
- MIME types corretos;
- caminhos percent-decoded são normalizados e não podem escapar da saída;
- symlinks não são seguidos;
- respostas incluem `X-Content-Type-Options: nosniff`;
- a URL final é exibida no terminal;
- `Ctrl+C` encerra o servidor com código `130`.

O servidor não observa arquivos e não reconstrói o site automaticamente.

## Progresso E Relatório

### Terminal Humano

Usar `indicatif` com:

- uma linha para o pipeline geral;
- uma linha para a fonte ativa;
- uma linha para composição, busca, links e publicação;
- posição, total, duração e estado final;
- relatório final conciso com contagens e diretório publicado.

Limpar barras antes de imprimir diagnósticos extensos. Não imprimir animações
quando `stderr` não for TTY.

### Relatório JSON

`--format json` emite um único documento em `stdout`. Logs de ferramentas ficam
capturados no resultado da fonte e respeitam o limite configurado.

O contrato inclui:

- versão do schema;
- seleção e configuração efetiva portável;
- ferramentas e versões;
- resultados das fontes;
- contagens da composição;
- resultado da busca;
- resultado dos links;
- publicação;
- duração e resumo geral.

Não serializar caminhos absolutos da máquina. Caminhos do relatório são
relativos a `workspaceRoot` ou URLs públicas.

## Segurança E Limites

- executar programas diretamente, sem shell;
- aceitar `{sourceOutput}` somente como token de argumento completo;
- limitar tempo e captura de saída dos subprocessos;
- encerrar o grupo do processo ativo em timeout ou cancelamento;
- validar contenção depois de canonicalização;
- recusar symlinks e arquivos especiais nas entradas e saídas;
- limitar número de arquivos, bytes por fonte e tamanho de páginas HTML;
- escapar todos os textos de configuração inseridos em HTML;
- serializar dados do frontend com JSON seguro, sem concatenação em scripts;
- escapar HTML bruto dos documentos Markdown;
- não ler secrets nem arquivos `.env`;
- não acessar a rede por responsabilidade própria;
- não instalar ferramentas ou dependências durante o build;
- não executar JavaScript produzido pelas fontes durante a composição;
- não publicar quando a integridade estiver incompleta.

Geradores externos podem executar seu comportamento normal, mas apenas comandos
declarados explicitamente no perfil são iniciados.

## Arquitetura Do Crate

### `contracts`

Contém os documentos públicos versionados:

- configuração;
- variantes de fontes;
- ferramentas e busca;
- relatório de build;
- estados e resumos.

Os atributos `serde` e `schemars` vivem junto aos contratos. Schemas gerados
devem coincidir exatamente com os arquivos versionados.

### `config`

Responsável por descoberta, parsing, paths e validação semântica. Não executa
preflight nem cria staging.

### `planning`

Transforma `ValidatedConfig` em um plano imutável e portável. Resolve ordem,
ferramentas, mounts e etapas sem executar efeitos.

### `process.rs`

Executa subprocessos com:

- argv estruturado;
- diretório explícito;
- timeout;
- cancelamento;
- grupos de processo nas plataformas suportadas;
- drenagem concorrente de `stdout` e `stderr`;
- captura limitada preservando a parte final do diagnóstico.

### `generation`

Implementa os três adapters de fonte e produz `GeneratedSource` normalizado.
Nenhum adapter escreve na saída final.

### `composition`

Monta fontes, gera o portal, injeta a barra, valida links, escreve o manifest e
publica. Não inicia geradores nem Pagefind.

### `search`

Define uma interface interna de indexação e a implementação `pagefind`. O
provider `none` encerra a etapa sem assets ou controles de busca.

### `serving`

Implementa o servidor HTTP local sobre uma saída já validada.

### `reporting`

Renderiza progresso e relatórios sem executar operações de build.

### `cli`

Contém modelos Clap, descoberta da configuração, dispatch, cancelamento e
tradução de resultados em códigos de saída. `main.rs` apenas chama
`workspace_docs::run_cli`.

## Comentários E Documentação Do Código

Todo comentário da ferramenta é escrito em inglês.

Usar:

- `//!` para responsabilidade e invariantes de crates e módulos;
- `///` para explicar o contrato, uso, erros e efeitos de APIs relevantes;
- `//` para justificar decisões internas não óbvias.

Documentar especialmente:

- limites de confiança entre geradores e composição;
- invariantes de caminhos e publicação transacional;
- cancelamento de subprocessos;
- regras de reescrita HTML;
- resolução de links e fragmentos;
- escaping de Markdown e dados do portal;
- contrato de adapters e providers.

Não narrar código autoexplicativo. Adicionar `#![warn(missing_docs)]` ao crate e
validar Rustdoc com warnings negados.

## Integração Com O Workspace

### Cargo

Adicionar `tools/workspace-docs` aos membros do workspace raiz. O package usa:

- `name = "workspace-docs"`;
- versão inicial `0.1.0`;
- edição Rust compatível com o workspace;
- MSRV explícito;
- licença `MIT`;
- `publish = false`.

### pnpm

Adicionar TypeDoc e Pagefind como `devDependencies` da raiz depois do checkpoint
de autorização. Atualizar `pnpm-lock.yaml` por meio do pnpm vigente.

### Git

`/build` já contém a saída ignorada. Não versionar HTML, índices de busca,
artefatos TypeDoc, Rustdoc ou staging.

### Liknon

Adicionar à `.validation/config.json`:

- ferramenta `workspace-docs` executada por Cargo;
- check de saúde da configuração;
- check de build integral;
- suíte folha `documentation` na raiz do workspace.

A suíte `documentation` permanece especializada e não é inserida
implicitamente em `general`. A implementação executa essa suíte como validação
específica e depois executa o gate geral exigido por `AGENTS.md`.

## Sequência De Implementação

### 1. Registrar O Baseline

1. registrar `git status --short`;
2. executar o gate geral atual;
3. confirmar versões de Rust, Node, pnpm e TypeScript;
4. registrar a árvore atual de `docs/*.md` e os packages TypeScript públicos;
5. não gerar ou versionar snapshots temporários.

### 2. Autorizar E Fixar Dependências

1. verificar releases compatíveis com Rust, Node e TypeScript vigentes;
2. apresentar crates e packages ao usuário;
3. aguardar autorização em resposta livre;
4. adicionar somente o conjunto autorizado;
5. atualizar `Cargo.lock` e `pnpm-lock.yaml` pelas ferramentas oficiais;
6. comprovar versões e peer dependencies sem flags de força.

### 3. Criar Contratos E Schemas

1. criar o crate e adicioná-lo ao workspace;
2. implementar tipos de configuração e relatório;
3. derivar schemas com `schemars`;
4. versionar os dois schemas gerados;
5. testar igualdade exata entre contratos e schemas;
6. implementar erros e códigos de saída.

### 4. Implementar Configuração E Planejamento

1. implementar descoberta ascendente e `--config`;
2. validar paths, IDs, mounts, variantes e limites;
3. validar grafo de ferramentas;
4. implementar token `{sourceOutput}` restrito;
5. produzir plano imutável;
6. adicionar `config validate`, `list` e `explain source`.

### 5. Implementar Processos E Preflight

1. criar executor sem shell;
2. implementar captura limitada e concorrente;
3. implementar timeout e cancelamento de descendentes;
4. executar fechamento e versões das ferramentas necessárias;
5. cobrir indisponibilidade, incompatibilidade e interrupção.

### 6. Implementar Fontes

1. implementar staging isolado por fonte;
2. implementar `command`;
3. implementar seleção e renderização `markdown`;
4. implementar cópia `static`;
5. validar arquivos, symlinks, limites e entry points;
6. produzir o mesmo contrato `GeneratedSource` para as três variantes.

### 7. Implementar Composição

1. montar fontes sem colisão;
2. gerar portal e assets compilados no binário;
3. implementar Web Component da barra global;
4. integrar o rewriter HTML estruturado;
5. adicionar metadados de fonte e busca;
6. preservar HTML e assets dos geradores.

### 8. Implementar Busca E Links

1. implementar adapter Pagefind;
2. gerar e validar o índice global;
3. implementar inventário de páginas, IDs e recursos;
4. validar URLs, fragmentos e `srcset`;
5. provar funcionamento sob `/` e sob um `basePath` com subdiretório.

### 9. Implementar Manifest E Publicação

1. gerar manifest determinístico;
2. implementar staging final no mesmo filesystem;
3. publicar por rename;
4. preservar a saída válida diante de falhas;
5. remover staging da execução malsucedida;
6. testar recuperação na troca de diretórios.

### 10. Implementar Relatórios E Servidor

1. implementar progresso humano;
2. implementar relatório humano e JSON;
3. implementar servidor estático seguro;
4. tratar `GET`, `HEAD`, MIME, diretórios e cancelamento;
5. cobrir traversal e métodos recusados.

### 11. Configurar Este Workspace

1. criar `.documentation/config.json` conforme o contrato canônico;
2. criar `.documentation/typedoc.json`;
3. criar `.documentation/tsconfig.json`;
4. configurar os cinco packages TypeScript públicos;
5. configurar Rustdoc para todo o workspace Cargo;
6. publicar somente `docs/*.md` na fonte de guias;
7. adicionar o script único `docs`;
8. adicionar a suíte especializada `documentation` ao validator;
9. executar um build real e abrir o site pelo servidor local;
10. verificar navegação, busca e links em viewport desktop e mobile.

### 12. Documentar E Fechar

Atualizar `tools/workspace-docs/README.md` com:

- finalidade e limites;
- instalação e compilação;
- comandos;
- descoberta de configuração;
- contrato dos três tipos de fonte;
- placeholders;
- montagem e `basePath`;
- busca;
- publicação transacional;
- relatório e códigos de saída;
- exemplo mínimo independente deste repositório;
- arquitetura interna e orientação para novos adapters.

Escrever a documentação no presente e sem referências ao domínio veterinário no
exemplo genérico do crate.

## Estratégia De Testes

### Contratos E Configuração

- schemas coincidem exatamente com os contratos Rust;
- somente `schemaVersion: 1` é aceito;
- propriedades desconhecidas falham;
- variantes recusam campos de outros tipos;
- IDs, ferramentas e referências são validados;
- mounts duplicados, sobrepostos e reservados falham;
- paths absolutos, traversal e escapes por symlink falham;
- `{sourceOutput}` parcial ou em tipos indevidos falha;
- configuração inválida executa zero subprocessos.

### Processos

- argv chega ao processo sem shell;
- `baseArgs` precede argumentos da operação;
- stdout e stderr grandes não causam deadlock;
- captura respeita limite e preserva diagnóstico final;
- timeout e cancelamento encerram descendentes;
- preflight respeita dependências e requisitos SemVer.

### Fontes

- `command` usa somente seu staging;
- falha de gerador não publica conteúdo;
- `siteRoot` e `entryPoint` são obrigatoriamente respeitados;
- Markdown produz URLs determinísticas e reescreve links;
- HTML bruto em Markdown não é executado;
- `static` preserva bytes de assets;
- symlinks e arquivos especiais são recusados;
- limites de arquivos, bytes e páginas são aplicados.

### Composição

- portal contém todas as fontes na ordem declarada;
- rewriter injeta exatamente uma barra;
- documentos permanecem válidos com atributos, casing e whitespace variados;
- assets e links internos dos geradores permanecem funcionais;
- metadados identificam corretamente cada fonte;
- strings da configuração são escapadas;
- `basePath` funciona na raiz e em subdiretório.

### Busca E Links

- somente fontes habilitadas entram no índice;
- barra global não entra nos resultados;
- resultados preservam fonte e URL pública;
- ausência ou falha do Pagefind bloqueia o build;
- links relativos, absolutos locais e fragmentos válidos passam;
- arquivos, fragmentos e escapes ausentes falham;
- protocolos externos reconhecidos não são tratados como arquivos locais.

### Publicação

- build válido substitui a saída anterior;
- falha antes da publicação preserva integralmente a saída anterior;
- colisões entre fontes falham;
- manifest é determinístico e não contém caminhos absolutos;
- staging não permanece após sucesso ou falha tratada.

### Servidor E CLI

- servidor atende `GET` e `HEAD` com MIME correto;
- diretórios resolvem para índices;
- traversal percent-encoded é recusado;
- métodos não suportados são recusados;
- `Ctrl+C` encerra corretamente;
- modo JSON permanece silencioso durante o progresso;
- comandos de inspeção executam zero geradores;
- códigos de saída seguem o contrato.

### Testes Reais Do Workspace

- Rustdoc gera documentação de todos os crates sem dependências externas;
- TypeDoc documenta os cinco packages configurados;
- os nove documentos `docs/*.md` são renderizados;
- Pagefind encontra resultados de Rust, TypeScript e guias;
- o link checker aceita a árvore final;
- o servidor carrega portal, páginas, assets e busca;
- o site permanece utilizável em desktop e mobile.

## Validação Específica

Executar, nesta ordem:

```sh
cargo fmt --all -- --check
cargo clippy -p workspace-docs --all-targets -- -D warnings
cargo test -p workspace-docs --all-targets
RUSTDOCFLAGS="-Dwarnings" cargo doc -p workspace-docs --no-deps
cargo run --quiet --locked -p workspace-docs -- config validate
cargo run --quiet --locked -p workspace-docs -- list
pnpm docs build --format json
pnpm --silent validate documentation --format json
git diff --check
```

Inspecionar o site servido localmente e verificar ao menos:

- portal em viewport desktop e mobile;
- navegação entre as três áreas;
- busca por um símbolo Rust, um símbolo TypeScript e um termo dos guias;
- deep link direto para cada área;
- carregamento sob o `basePath` configurado;
- ausência de sobreposição da barra global com o conteúdo proprietário.

Depois dos testes específicos, executar a skill `$validate-workspace` uma única
vez como gate geral final. A skill executa o comando geral; não repeti-lo
manualmente. Dependências ou correções externas ao escopo seguem os checkpoints
de autorização definidos em `AGENTS.md`.

## Critérios De Aceite

- `tools/workspace-docs` não contém nomes ou regras deste produto;
- `.documentation/config.json` concentra o perfil do workspace;
- configuração e relatório possuem schemas versionados e testados;
- os três tipos de fonte convergem para um contrato estático comum;
- Rustdoc, TypeDoc e guias aparecem sob uma única raiz;
- todas as páginas possuem navegação global sem `iframe`;
- temas e navegação interna dos geradores continuam funcionais;
- busca global retorna resultados das três fontes e permite identificar a
  origem;
- links, fragmentos e recursos locais são válidos;
- publicação transacional preserva a última saída válida diante de falhas;
- servidor local não permite traversal ou listagem de diretórios;
- subprocessos usam argv estruturado, timeout e cancelamento;
- HTML e JSON gerados não recebem dados por concatenação insegura;
- saída e manifest não contêm caminhos absolutos da máquina;
- HTML e índices gerados permanecem fora do Git;
- `pnpm docs` é a única entrada pnpm;
- a suíte especializada `documentation` passa;
- o gate geral do workspace passa;
- README, Rustdoc e comentários descrevem somente a arquitetura vigente;
- Rustdoc e comentários estão em inglês e facilitam manutenção humana;
- nenhuma migration, compatibilidade implícita ou segunda fonte de verdade é
  introduzida.

## Referências Técnicas

- [Cargo `doc`](https://doc.rust-lang.org/cargo/commands/cargo-doc.html)
- [Customização do Rustdoc](https://doc.rust-lang.org/rustdoc/command-line-arguments.html)
- [TypeDoc](https://typedoc.org/)
- [Temas e hooks do TypeDoc](https://typedoc.org/documents/Development.Custom_Themes.html)
- [Indexação do Pagefind](https://pagefind.app/docs/indexing/)
- [LOL HTML](https://docs.rs/lol_html/)
