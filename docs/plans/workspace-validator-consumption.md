# Plano: Uso Externo Do Workspace Validator

## Objetivo

Usar o `workspace-validator` como CLI externa instalada no ambiente. O
Veterinary Clinic mantém a composição de seu gate em
`.validation/config.json` e executa a ferramenta por meio de `pnpm validate`.

O código-fonte, os schemas, os testes e a distribuição do
`workspace-validator` pertencem ao repositório da ferramenta:

```text
https://github.com/migmoroni/workspace-validator
```

Revisão aprovada para esta integração:

```text
6cff9f6ddfd149ecbeecabc891012cdfb949b7a2
```

## Estado Final

```text
Repositório workspace-validator
└── cargo install
    └── workspace-validator disponível no PATH
        └── workspace-validator validate ...
            └── lê veterinary-clinic/.validation/config.json

Veterinary Clinic
├── .validation/config.json
├── package.json
│   └── pnpm validate -> workspace-validator validate
└── .agents/skills/validate-workspace/SKILL.md
```

O contrato do consumidor usa:

- `workspace-validator 0.1.0`;
- `schemaVersion: 6` em `.validation/config.json`;
- descoberta automática da configuração a partir da raiz do workspace;
- binário instalado no `PATH` do ambiente de desenvolvimento;
- commit completo e revisado para a instalação reproduzível.

## Escopo

### Alterar

```text
package.json
Cargo.toml
Cargo.lock
.validation/config.json
.agents/skills/validate-workspace/SKILL.md
README.md
docs/development-debian13.md
```

### Remover

```text
tools/workspace-validator/
.github/workflows/workspace-validator.yml
```

## Etapa 1: Registrar O Baseline

1. Registrar `git status --short` e preservar todas as mudanças existentes.
2. Executar a implementação presente no workspace:

```sh
pnpm --silent validate fast --format json > /tmp/validator-internal-fast.json
pnpm --silent validate --format json > /tmp/validator-internal-general.json
```

3. Confirmar nos dois relatórios:
   - `summary.result` igual a `pass`;
   - ausência de entradas em `repository.introduced`, `repository.removed` e
     `repository.changed`;
   - versões das ferramentas registradas;
   - IDs e ordem dos grupos, suítes e checks executados.

Os arquivos de baseline permanecem em `/tmp` durante a implementação.

## Etapa 2: Preparar A CLI Externa

### 2.1 Verificar A Fonte Aprovada

Confirmar o checkout irmão usado no desenvolvimento conjunto:

```sh
git -C ../workspace-validator status --short
git -C ../workspace-validator rev-parse HEAD
```

O status deve estar limpo e o `HEAD` deve ser:

```text
6cff9f6ddfd149ecbeecabc891012cdfb949b7a2
```

### 2.2 Instalar O Binário

Após autorização do usuário, instalar a ferramenta:

```sh
cargo install --path ../workspace-validator --locked --force
```

Verificar a instalação:

```sh
command -v workspace-validator
workspace-validator --version
workspace-validator --help
```

O comando de versão deve informar `workspace-validator 0.1.0`.

### 2.3 Comprovar A Execução Externa

Executar diretamente o binário instalado enquanto a configuração e o workspace
Cargo ainda conservam o mesmo escopo do baseline:

```sh
workspace-validator config validate --config .validation/config.json
workspace-validator validate fast --format json \
  > /tmp/validator-external-fast.json
workspace-validator validate --format json \
  > /tmp/validator-external-general.json
```

Comparar os relatórios interno e externo pelos campos estáveis:

- `schemaVersion`, `selection`, `workspaceRoot` e `summary`;
- IDs, ordem, comandos, estados e versões em `tools`;
- IDs, níveis, membros, diretórios e resumos em `groups` e `suites`;
- `checkId`, contexto, comando, estado, código de saída e limites de cada check;
- estado e diferenças da integridade do repositório.

Tempos, timestamp inicial e duração agregada ficam fora da comparação. A troca
prossegue quando as duas execuções forem semanticamente equivalentes.

## Etapa 3: Conectar O Veterinary Clinic À CLI

### 3.1 Atualizar O Comando Do Workspace

Definir em `package.json`:

```json
{
  "scripts": {
    "validate": "workspace-validator validate"
  }
}
```

O script continua encaminhando argumentos à CLI:

```sh
pnpm validate
pnpm validate fast
pnpm validate frontend
pnpm validate rust
pnpm validate knowledge
pnpm --silent validate --format json
pnpm validate fast --color=high-contrast
pnpm validate fast --presentation=low-vision
```

### 3.2 Atualizar A Configuração

Em `.validation/config.json`:

1. retirar o campo `$schema` que aponta para
   `../tools/workspace-validator/schemas/config.schema.json`;
2. manter `schemaVersion: 6`;
3. preservar integralmente tools, checks, suítes, grupos, parâmetros,
   dependências e diretórios de execução;
4. validar o resultado:

```sh
workspace-validator config validate --config .validation/config.json
pnpm --silent validate fast --format json
```

## Etapa 4: Retirar A Implementação Interna

### 4.1 Atualizar O Workspace Cargo

Deixar o workspace raiz com estes membros:

```toml
[workspace]
resolver = "2"
members = [
	"apps/vet-app/src-tauri",
	"packages/engine",
	"tools/knowledge-builder"
]
```

Executar o Cargo para atualizar `Cargo.lock`:

```sh
cargo metadata --no-deps --format-version 1 \
  > /tmp/veterinary-clinic-cargo-metadata.json
```

Revisar o diff do lockfile para confirmar a retirada do package
`workspace-validator` e das dependências usadas exclusivamente por ele.
Dependências compartilhadas permanecem no grafo.

Comprovar o estado final do workspace Cargo:

```sh
cargo metadata --locked --no-deps --format-version 1 \
  > /tmp/veterinary-clinic-cargo-metadata.json
```

O documento deve listar somente:

```text
veterinary_clinic
vet-engine
knowledge-builder
```

### 4.2 Remover Os Arquivos Da Ferramenta

Remover:

```text
tools/workspace-validator/
.github/workflows/workspace-validator.yml
```

## Etapa 5: Atualizar Os Consumidores Ativos

### 5.1 Skill De Validação

Atualizar `.agents/skills/validate-workspace/SKILL.md` para:

- executar o gate com `pnpm --silent validate --format json`;
- executar checks isolados com `workspace-validator check <check-id>`;
- classificar a ausência da CLI como `BLOCKED`;
- informar o comando de instalação e aguardar autorização livre do usuário;
- conservar o fluxo de diagnóstico, autorização de correções e repetição do
  gate.

### 5.2 Documentação Do Projeto

Atualizar `README.md` e `docs/development-debian13.md` com:

- link para o repositório do `workspace-validator`;
- instalação reproduzível pelo repositório Git e revisão aprovada:

```sh
cargo install \
  --git https://github.com/migmoroni/workspace-validator.git \
  --rev 6cff9f6ddfd149ecbeecabc891012cdfb949b7a2 \
  --locked
```

- verificação por `workspace-validator --version`;
- execução das validações por `pnpm validate`.

## Etapa 6: Validação Final

Executar:

```sh
workspace-validator --version
workspace-validator config validate --config .validation/config.json
pnpm validate fast
pnpm --silent validate fast --format json
pnpm --silent validate --format json
cargo metadata --locked --no-deps --format-version 1
```

Examinar referências operacionais somente nos consumidores ativos:

```sh
rg -n 'tools/workspace-validator|cargo run[^\n]*workspace-validator' \
  package.json Cargo.toml .validation .agents README.md \
  docs/development-debian13.md .github/workflows
```

O resultado esperado é nenhuma correspondência. Nessa situação, o código `1`
do `rg` significa que a inspeção foi aprovada. O código `2` continua indicando
erro de leitura ou execução e interrompe a validação.

Concluir com a skill `$validate-workspace` como gate geral. Comparar o
`git status --short` final com o estado inicial e confirmar que as validações
não introduziram mudanças próprias.

## Critérios De Aceite

- [ ] o checkout externo usado na integração corresponde à revisão aprovada;
- [ ] `workspace-validator` executa diretamente pelo `PATH`;
- [ ] `pnpm validate` encaminha comandos e opções à CLI externa;
- [ ] `.validation/config.json` é aceito com `schemaVersion: 6`;
- [ ] os relatórios interno e externo do baseline são semanticamente
      equivalentes;
- [ ] o workspace Cargo contém somente as três crates do Veterinary Clinic;
- [ ] `Cargo.lock` é aceito por `cargo metadata --locked`;
- [ ] código, schemas, testes e fixtures da ferramenta residem no repositório
      externo;
- [ ] a skill trata a CLI como pré-requisito externo;
- [ ] a documentação descreve instalação e uso da CLI;
- [ ] o gate geral termina em `PASS` e preserva o estado do repositório.
