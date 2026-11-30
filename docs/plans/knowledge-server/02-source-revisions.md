# Fase 02 — Acervo E Captura Pela API

Dependência: [fase 01](01-rails-api.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Implementar pelo servidor o primeiro trabalho real: capturar e validar uma revisão
do acervo configurado. Montar a matriz domínio → ID → relações → traduções →
consumidores → tabelas de saída. Cobrir produtos, fabricantes, princípios ativos,
condições, vida/animais, geografia, taxonomias e protocolos de tratamento.

Consultar os defaults e queries em `packages/types`, `packages/core-local` e
`packages/modules`, além da abertura de bancos em `packages/engine/src/storage`.
Resolver diferenças de identidade antes da geração. Necessidade de migrar dados
privados exige solicitação explícita; não implementar um conversor nesta fase.

## 2. Contrato/Schema

Fixar em `apps/hub-server/contracts` os schemas fechados de autoria, revisão,
execução, parâmetros de build e DDL SQLite. Definir entidade, tradução, taxonomia,
seção, associação e descritor de mídia. Escolher e declarar um validador maduro;
campos desconhecidos, JSON com chaves duplicadas e relações quebradas são erros.

Os arquivos declarativos e a matriz de consumidores ficam em
[contracts](../../../apps/hub-server/contracts/README.md). O estado da sua
validação e da implementação da captura está no [state](state.md).

Fechar `POST /admin/source-revisions` e `GET /admin/runs/:id`. A revisão é uma
captura imutável com lista de caminhos relativos, tamanhos, hashes e prova de
completude. Definir a condição verificável de fonte estabilizada antes da cópia;
comparar com a revisão fechada após copiar, sem aceitar mistura de estados da
sincronização. O manifesto não inclui seu próprio hash de forma circular.

## 3. Teste

Pela API e worker reais, capturar uma fixture externa, reiniciar e consultar o
resultado. Cobrir repetição idempotente, fonte ausente, placeholders sem bytes,
alteração durante captura, path traversal, symlinks externos, disco insuficiente,
locale obrigatório ausente, IDs duplicados e relações cíclicas. Testar constraints
do DDL em SQLite nativo e sua leitura pela versão usada pelo engine.

## 4. Implementação Mínima

Adicionar modelos de execução/revisão, validações, job e serviços Rails de captura
em blocos. Registrar fonte e versão do código separadamente. Usar staging fora da
árvore sincronizada e só finalizar a revisão após todas as verificações. Começar
com fixtures do contrato; a reorganização completa do acervo ocorre na fase 05.

## 5. Quality Gate

```sh
bin/rails test test/integration/source_revisions_test.rb test/services/source_contract_test.rb test/models/knowledge_run_test.rb
```

Exigir revisão real e imutável obtida pela API; repetir a solicitação sem duplicar
trabalho. Completar os gates comuns e a skill. Próxima fase: 03.
