# Plano: Prontidão Pública Do Workspace Validator

## Objetivo

Preparar `tools/workspace-validator` para distribuição pública como crate e CLI
instalável pelo crates.io, preservando o comportamento atual da ferramenta e
estabelecendo contratos claros para usuários da linha de comando e da API Rust.

O plano cobre:

- definição deliberada da API pública;
- documentação de uso, manutenção, segurança e versionamento;
- metadata e conteúdo do pacote Cargo;
- qualidade do Rustdoc e exemplos compiláveis;
- suporte comprovado aos sistemas operacionais declarados;
- verificação da versão mínima de Rust;
- auditoria de dependências;
- CI específica da crate;
- ensaio completo de empacotamento e instalação.

A execução deste plano **não publica** nenhuma versão no crates.io. O comando
real de publicação permanece uma operação manual e explicitamente autorizada.

## Resultado Esperado

Ao concluir o plano:

- `workspace-validator` continua funcionando como binário e biblioteca;
- a API Rust expõe somente contratos e pontos de extensão intencionais;
- todo item público possui Rustdoc útil;
- existe ao menos um exemplo programático compilado como doctest;
- o README começa pela instalação e pelo uso externo da ferramenta;
- o modelo de confiança da configuração está documentado;
- os schemas versionados continuam disponíveis pela CLI e dentro do pacote;
- o manifesto possui metadata adequada ao crates.io e ao docs.rs;
- o pacote contém licença, changelog e documentos necessários;
- o conteúdo publicado é controlado por uma allowlist explícita;
- o pacote isolado compila e o binário instalado executa smoke tests;
- o MSRV declarado é exercitado por CI;
- Linux, macOS e Windows possuem compilação e testes compatíveis com o suporte
  declarado;
- a verificação de segurança possui política e comandos reproduzíveis;
- `cargo publish --dry-run` pode ser executado a partir de um commit limpo sem
  warnings de metadata ou empacotamento;
- nenhuma credencial de publicação é armazenada no repositório.

## Contratos Preservados

Preservar durante toda a implementação:

- `CONFIG_SCHEMA_VERSION = 6`;
- `REPORT_SCHEMA_VERSION = 4`;
- formato e semântica de `.validation/config.json`;
- comandos, opções e códigos de saída da CLI;
- descoberta ascendente da configuração;
- execução sem shell;
- expansão estruturada dos parâmetros de checks;
- DAG de grupos e suítes;
- timeouts, cancelamento e captura limitada de saída;
- integridade do repositório;
- saída humana acessível e relatório JSON versionado;
- comportamento de `schema config` e `schema report`.

Documentação adicional nos JSON Schemas não altera a semântica estrutural e
não exige elevar suas versões. Qualquer mudança estrutural encontrada durante a
implementação fica fora deste plano e deve ser relatada.

## Limites Da Implementação

Este plano não inclui:

- execução de `cargo publish`;
- criação de conta, token ou owner no crates.io;
- armazenamento de tokens no GitHub Actions;
- automação de publicação contínua;
- geração de binários pré-compilados ou GitHub Releases;
- extração da crate para outro repositório;
- criação de site próprio;
- comandos de migração de configurações;
- suporte simultâneo a versões diferentes dos schemas;
- aliases ou fachadas destinados somente a preservar caminhos internos que
  deixarem de integrar a API pública;
- shell completion ou manpages.

## Pré-Requisitos De Publicação

Antes de finalizar a metadata pública, confirmar manualmente:

1. a URL definitiva do repositório público;
2. o canal público para relatos de segurança;
3. a disponibilidade do nome `workspace-validator` no crates.io;
4. a titularidade e o texto final da licença MIT;
5. os sistemas operacionais anunciados como suportados.

Não inserir URLs presumidas. Enquanto o repositório definitivo não estiver
definido, os campos dependentes dessa URL permanecem como tarefa bloqueada da
preparação, e não como valores fictícios no manifesto.

## Parte 1: Delimitar A API Pública

### 1.1 Inventário

Classificar cada item `pub` atual como uma das categorias:

```text
contrato serializado
entrada programática
ponto de extensão
apresentação reutilizável
detalhe interno
API exclusiva do binário
```

Usar o Rustdoc gerado como inventário efetivo. Um item público sem caso de uso
externo concreto deve receber a menor visibilidade possível.

### 1.2 Superfície Pública Alvo

Manter públicos os seguintes domínios:

```text
workspace_validator
├── config
│   ├── load
│   └── ValidatedConfig
├── contracts
│   ├── config
│   └── report
├── planning
│   ├── ValidationPlan
│   ├── target
│   ├── group
│   ├── suite
│   └── check
├── execution
│   ├── run
│   ├── run_with_progress
│   ├── RunOutcome
│   └── progress
├── reporting
│   ├── result
│   └── theme
├── ValidatorError
└── run_cli
```

Aplicar estas decisões:

- `contracts` permanece público porque define os documentos versionados;
- `config::load` permanece como entrada para carregar e validar o contrato;
- `planning` permanece público para inspeção e composição programática;
- `execution::progress::ProgressReporter` permanece como ponto de extensão;
- os renderizadores de resultado e os temas permanecem reutilizáveis;
- `repository` passa a ser implementação interna da execução;
- a apresentação transitória usada exclusivamente pela CLI passa a ter
  visibilidade interna;
- helpers de níveis, diretórios, subprocessos, DAG e inspeção da CLI usam a
  menor visibilidade possível;
- campos internos de `ValidatedConfig` que não constituem contrato público
  deixam de ser expostos diretamente e recebem getters somente quando houver
  um uso externo legítimo.

`ValidatedConfig` e `ValidationPlan` representam estados que já cumpriram
invariantes. Seus campos estruturais devem ser privados para impedir que um
consumidor externo construa ou mutile manualmente um estado inválido e depois o
entregue ao executor. Expor getters somente de leitura para inspeção de:

- configuração de origem;
- caminho da configuração;
- raiz do workspace;
- seleção planejada;
- grupos, suítes e checks alcançáveis;
- execuções concretas previstas.

Tipos planejados auxiliares também devem impedir mutação externa das relações
que sustentam a execução. A construção desses estados ocorre exclusivamente
por `config::load` e pelas entradas públicas de `planning`.

As funções públicas de planejamento não retornam `String` como erro. Criar um
erro tipado e não exaustivo para seleção inexistente, grupo inexistente, suíte
inexistente, check inexistente e inconsistência de planejamento. Documentar o
contrato de erro e usá-lo em todas as entradas públicas da camada.

Os documentos versionados oferecem contratos Serde completos:

- tipos de configuração implementam `Serialize` e `Deserialize`;
- tipos de relatório implementam `Serialize` e `Deserialize`;
- testes comprovam round-trip sem perda para documentos representativos;
- a forma JSON permanece exatamente a definida pelos schemas atuais.

Adicionar traits como `Eq` e `PartialEq` somente quando representarem a
semântica real do tipo e melhorarem testes ou consumo. Não adicionar derives
por uniformidade estética.

Reexports na raiz são permitidos apenas quando formarem a API pública escolhida.
Não criar reexports para conservar caminhos removidos.

### 1.3 Contratos SemVer

Documentar que os seguintes elementos integram a superfície observável:

- tipos e funções Rust públicos;
- comandos, flags e códigos de saída da CLI;
- schemas de configuração e relatório;
- formato do relatório JSON;
- semântica de execução dos checks;
- nomes das paletas e apresentações públicas.

A versão `0.1.0` comunica que a API ainda pode evoluir. Alterações incompatíveis
devem elevar a versão minor enquanto a crate estiver em `0.x`; correções
compatíveis usam patch.

As versões dos schemas são independentes da versão Cargo. Não renumerar
`schemaVersion` para acompanhar `0.1.0`.

## Parte 2: Completar O Rustdoc E Os Exemplos

### 2.1 Política De Documentação

Manter em `src/lib.rs`:

```rust
#![warn(missing_docs)]
#![deny(rustdoc::broken_intra_doc_links)]
#![deny(rustdoc::bare_urls)]
```

Todo item público deve explicar:

- o que representa;
- quando é usado;
- invariantes que o chamador precisa respeitar;
- efeitos observáveis;
- erros relevantes;
- cancelamento ou segurança quando aplicável.

Usar `# Errors`, `# Panics`, `# Examples` e links intra-doc somente quando forem
verdadeiros para a API. Comentários `//` continuam reservados ao motivo de
decisões internas não óbvias.

### 2.2 Tipos De Configuração E Relatório

Remover supressões amplas de `missing_docs` dos tipos que permanecerem públicos
e documentar seus campos, variantes e unidades. Exemplos:

- caminhos relativos e absolutos;
- milissegundos e segundos;
- limites de saída;
- identidade contextual dos checks;
- diferença entre status concreto e resultado agregado;
- campos opcionais e condições em que são emitidos.

Regenerar os schemas após acrescentar a documentação. Descrições adicionadas
ao schema são informativas; constraints, propriedades obrigatórias e formas
serializadas permanecem inalteradas.

### 2.3 Documentação Da Crate

Expandir o Rustdoc de `lib.rs` com:

- propósito da crate;
- visão do pipeline `config -> planning -> execution -> report`;
- distinção entre CLI e biblioteca;
- exemplo programático mínimo;
- links para os módulos públicos principais;
- nota de confiança sobre comandos declarados na configuração.

O exemplo programático deve compilar como doctest. Quando executar processos
não for apropriado durante o teste, usar `no_run`, mas manter tipos, imports e
tratamento de erros compiláveis.

Adicionar `examples/inspect.rs` com uma leitura não destrutiva da configuração e
do plano selecionado. O exemplo deve usar somente a API pública final.

## Parte 3: Preparar A Documentação Pública

### 3.1 README

Reorganizar `tools/workspace-validator/README.md` nesta ordem:

1. proposta da ferramenta;
2. instalação;
3. início rápido;
4. modelo de configuração;
5. comandos principais;
6. saída humana e JSON;
7. uso como biblioteca;
8. segurança e modelo de confiança;
9. compatibilidade e plataformas;
10. schemas, documentação de design e licença.

A instalação principal deve usar:

```sh
cargo install workspace-validator --locked
```

Os comandos de uso devem chamar `workspace-validator` diretamente. Comandos
`cargo run -p workspace-validator -- ...` podem aparecer somente em uma seção
de desenvolvimento do repositório.

### 3.2 Início Rápido

Fornecer um exemplo mínimo completo de `.validation/config.json` que possa ser
executado sem conhecer este monorepo. O exemplo deve demonstrar:

- uma ferramenta;
- um check;
- uma suíte;
- um grupo padrão;
- parâmetros estruturados;
- diretório de trabalho opcional;
- relatório humano e JSON.

Documentar a geração local do schema:

```sh
workspace-validator schema config > .validation/config.schema.json
workspace-validator schema report > .validation/report.schema.json
```

O exemplo de `$schema` aponta para o arquivo local gerado. Uma URL remota só
entra na documentação quando existir um endereço versionado e estável.

### 3.3 Modelo De Confiança

Declarar de forma visível:

- a configuração escolhe programas e argumentos executados na máquina;
- execução sem shell evita interpretação implícita, mas não torna uma
  configuração não confiável segura;
- executar o validador em um repositório de terceiros exige revisar sua
  configuração;
- checks herdam as permissões do processo que inicia o validador;
- o validador não instala dependências nem corrige arquivos automaticamente;
- detecção de mutações informa alterações Git-visíveis, mas não constitui um
  sandbox do sistema operacional.

### 3.4 Links Empacotados

Revisar todos os links relativos do README e de `CONFIG_DESIGN.md`.

- links para arquivos incluídos no pacote podem permanecer relativos;
- links para fixtures e conteúdo exclusivo do repositório devem usar a URL
  pública canônica;
- nenhum link da página do crates.io deve apontar para um arquivo ausente do
  `.crate`.

### 3.5 Documentos Adicionais

Criar dentro de `tools/workspace-validator/`:

```text
LICENSE
CHANGELOG.md
SECURITY.md
```

`LICENSE` contém somente o texto MIT aplicável à crate.

`CHANGELOG.md` segue `Keep a Changelog` e inicia com:

```text
Unreleased
0.1.0
```

Não inventar datas de publicação. A entrada `0.1.0` descreve o contrato
entregue, sem narrar refatorações internas.

`SECURITY.md` define:

- versões suportadas;
- canal de reporte privado;
- informações necessárias em um relato;
- política para divulgação responsável;
- limite de segurança entre configuração confiável e não confiável.

## Parte 4: Tornar O Manifesto Publicável

### 4.1 Metadata

Atualizar `[package]` em `tools/workspace-validator/Cargo.toml` com:

```toml
description = "Declarative, shell-free validation graphs for heterogeneous workspaces"
documentation = "https://docs.rs/workspace-validator"
readme = "README.md"
repository = "<URL pública canônica confirmada>"
keywords = ["validation", "workspace", "monorepo", "cli", "automation"]
categories = ["command-line-utilities", "development-tools", "development-tools::testing"]
```

Manter:

```toml
version = "0.1.0"
edition = "2021"
rust-version = "1.87"
license = "MIT"
```

Remover `publish = false` somente depois que a URL canônica e os documentos de
licença estiverem definidos. Não adicionar `homepage` enquanto não existir uma
página própria diferente do repositório e do docs.rs.

### 4.2 Conteúdo Do Pacote

Adicionar uma allowlist explícita:

```toml
include = [
  "/src/**",
  "/examples/**",
  "/schemas/**",
  "/README.md",
  "/CONFIG_DESIGN.md",
  "/CHANGELOG.md",
  "/SECURITY.md",
  "/LICENSE",
]
```

`Cargo.toml` e o lockfile normalizado continuam sendo tratados pelo Cargo.
Testes internos e fixtures permanecem no repositório, mas não integram o pacote
distribuído. A confiança no artefato publicado vem dos testes executados antes
do empacotamento, do build isolado feito por `cargo package` e dos doctests
incluídos no código-fonte.

### 4.3 docs.rs

Não adicionar configuração específica de docs.rs sem uma necessidade concreta.
O build padrão deve funcionar com a crate publicada. A CI local trata warnings
de Rustdoc como erro antes da publicação.

## Parte 5: Comprovar Portabilidade

### 5.1 Contrato De Plataformas

O suporte público alvo compreende:

```text
Linux
macOS
Windows
```

O comportamento funcional permanece equivalente entre as plataformas:

- resolução de executáveis;
- diretórios de trabalho;
- timeout;
- cancelamento;
- captura de `stdout` e `stderr`;
- códigos de saída;
- relatórios;
- Git como provider de integridade.

### 5.2 Fixtures Portáveis

Substituir dependências desnecessárias de `/bin/sh` nos testes de integração por
um executável fixture em Rust. O fixture deve conseguir, por argumentos:

- imprimir versão semântica;
- emitir stdout e stderr;
- gravar marcador em arquivo;
- retornar código configurável;
- aguardar para testar timeout;
- iniciar um descendente para testar encerramento da árvore de processos.

O fixture pertence exclusivamente aos testes e não entra no pacote publicado.
Os testes específicos de permissões Unix continuam protegidos por `cfg(unix)`;
os fluxos funcionais gerais deixam de ser omitidos integralmente no Windows.

### 5.3 Encerramento Da Árvore De Processos

Manter process groups em Unix. Em Windows, implementar encerramento de toda a
árvore por meio de Job Objects ou de uma abstração consolidada que ofereça a
mesma garantia.

Adicionar dependência target-specific somente após autorização explícita do
usuário. A escolha deve:

- evitar shell;
- não alterar Unix;
- fechar handles corretamente;
- encerrar descendentes em timeout e `Ctrl+C`;
- possuir teste real no runner Windows.

Não anunciar suporte completo a Windows enquanto esse teste não passar.

## Parte 6: Verificar MSRV E Dependências

### 6.1 MSRV

Executar na toolchain Rust `1.87`:

```sh
cargo +1.87 check -p workspace-validator --all-targets
cargo +1.87 test -p workspace-validator --all-targets
cargo +1.87 test -p workspace-validator --doc
```

Se uma dependência impedir o MSRV declarado, escolher entre:

- restringir sua versão a uma release compatível;
- elevar `rust-version` de forma explícita e documentada.

Não ignorar `rust-version` nem usar flags que mascarem incompatibilidade.

### 6.2 Segurança E Licenças

Adicionar verificações reproduzíveis para:

- advisories conhecidas;
- licenças das dependências;
- fontes de dependência permitidas;
- múltiplas versões ou crates proibidas quando houver política explícita.

Usar `cargo audit` para advisories. Usar `cargo deny` somente acompanhado de um
`deny.toml` revisado, com allowlist de licenças deliberada. Instalação dessas
ferramentas exige autorização conforme as regras do workspace.

No monorepo, deixar claro quando uma auditoria examina o `Cargo.lock` completo.
Não apresentar uma auditoria do workspace inteiro como se fosse exclusiva da
crate.

## Parte 7: CI Da Crate

Criar um workflow dedicado, sem etapa de publicação e sem secrets do crates.io.

### 7.1 Matriz De Plataforma

Executar em:

```text
ubuntu-latest
macos-latest
windows-latest
```

Cada plataforma executa:

```sh
cargo test -p workspace-validator --all-targets
cargo test -p workspace-validator --doc
```

O runner Linux também executa:

```sh
cargo fmt --all -- --check
cargo clippy -p workspace-validator --all-targets -- -D warnings
RUSTDOCFLAGS="-D warnings -D missing-docs" cargo doc -p workspace-validator --no-deps
```

### 7.2 Job De MSRV

Um job independente usa Rust `1.87` e executa check, testes e doctests da crate.
O job não reutiliza artefatos compilados pela toolchain estável.

### 7.3 Job De Pacote

Em commit limpo, executar:

```sh
cargo package -p workspace-validator --list
cargo package -p workspace-validator
```

Inspecionar e registrar o tamanho do `.crate`. O job falha com warnings de
metadata tratados pela revisão do log, arquivos inesperados ou falha do build
isolado.

Fixar actions externas por commit SHA e limitar permissões do `GITHUB_TOKEN` a
`contents: read`.

## Parte 8: Ensaiar Instalação E Release

### 8.1 Smoke Tests Do Binário

Instalar em um diretório temporário a partir do pacote local e verificar:

```sh
workspace-validator --version
workspace-validator --help
workspace-validator schema config
workspace-validator schema report
workspace-validator config validate --config <fixture-válida>
```

Validar que nenhum comando depende da estrutura deste monorepo depois de
instalado.

### 8.2 Conteúdo Do `.crate`

Confirmar que o pacote contém exatamente:

- fonte necessária à biblioteca e ao binário;
- exemplo programático;
- schemas versionados;
- README;
- design da configuração;
- changelog;
- política de segurança;
- licença.

Confirmar que não contém:

- `target/`;
- fixtures intencionais de falha;
- configurações específicas deste workspace;
- planos de implementação;
- credenciais;
- assets ou logs de testes;
- documentação com links relativos quebrados.

### 8.3 Ensaio De Publicação

Depois de todas as alterações estarem em commit limpo, executar:

```sh
cargo publish -p workspace-validator --dry-run
```

O dry-run deve terminar sem warnings relevantes. Não usar `--no-verify`.
`--allow-dirty` pode ser usado durante desenvolvimento, mas não comprova o
estado final de publicação.

### 8.4 Checkpoint Manual

Após o dry-run, apresentar ao usuário:

- versão;
- URL do repositório;
- licença;
- MSRV;
- plataformas testadas;
- lista e tamanho dos arquivos empacotados;
- resultado dos testes e auditorias;
- disponibilidade atual do nome;
- conteúdo da entrada de changelog;
- comando exato que publicaria a crate.

Somente uma nova autorização explícita permite executar `cargo publish`.

## Verificações Específicas Da Implementação

Executar durante o desenvolvimento:

```sh
cargo fmt --all -- --check
cargo clippy -p workspace-validator --all-targets -- -D warnings
cargo test -p workspace-validator --all-targets
cargo test -p workspace-validator --doc
RUSTDOCFLAGS="-D warnings -D missing-docs" cargo doc -p workspace-validator --no-deps
cargo package -p workspace-validator --allow-dirty --list
cargo package -p workspace-validator --allow-dirty
git diff --check
```

Executar separadamente os fixtures opt-in de resultados e os testes reais de
timeout, cancelamento, falha, bloqueio e omissão.

## Critérios De Aceite

O plano está concluído quando:

- o manifesto não bloqueia publicação e contém metadata pública completa;
- nenhuma URL fictícia permanece;
- o pacote inclui o texto da licença;
- a API pública está inventariada, reduzida e documentada;
- o Rustdoc não possui warnings ou itens públicos sem documentação;
- existe exemplo programático compilável;
- README e `CONFIG_DESIGN.md` não possuem links empacotados quebrados;
- a documentação explica instalação, segurança, schemas e compatibilidade;
- o pacote usa allowlist de conteúdo;
- Linux, macOS e Windows passam pela matriz definida;
- Rust `1.87` passa pelos testes definidos ou o MSRV é corrigido de forma
  explícita;
- a árvore de subprocessos é encerrada em todas as plataformas suportadas;
- auditoria e política de licenças possuem resultado conhecido;
- `cargo package` compila o artefato isolado;
- a instalação temporária passa pelos smoke tests;
- `cargo publish --dry-run` passa a partir de commit limpo;
- não existe token ou etapa automática de publicação;
- a publicação real aguarda autorização específica do usuário.
