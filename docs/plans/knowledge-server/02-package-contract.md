# H02 — Contrato De Pacotes E Verificação Nativa

Estado: pendente; revalidação da fronteira. Dependências: H01 e P07 concluídas.
Ler [state](state.md), [contratos](contracts.md), [revisão da fase 02](phase-02-review.md)
e [artefatos](../../../../veterinary-clinic-data/docs/knowledge-artifact-contract.md).

## 1. Especificação

Fixar e testar o kit declarativo do produtor e o contrato de recebimento do hub.
Reaproveitar as provas SQLite sem importar ou executar o motor Python.
O aceite desta fase cobre contratos; H03 ativa o fluxo operacional completo.

## 2. Contrato/Schema

Materializar schemas/DDL de saída por versão/hash verificados, com uma origem
editável nos dados. Fechar requisição `artifactSetId`, Idempotency-Key, recibo,
run, release e erros; a API não recebe caminhos/comandos/URLs arbitrários.
Definir inbox somente leitura, estado disjunto, budgets e conjunto completo.

Reutilizar Ruby/JSONSchemer e SQLite nativo para formato/schema, manifesto,
hashes, locales, objetos, direitos, base/destino dos deltas, DDL/FKs/integridade
e digest. O contrato distingue versão de pacote, schema SQLite e versão do
produtor; mudanças compatíveis de conteúdo não exigem novo deploy do hub.

## 3. Teste

Executar fixtures reais produzidas em P07: A/B/C, 13 perfis, seis locales,
precisão, páginas, fontes, mídia e relações qualificadas. Confrontar consultas
Rails/rusqlite e a matriz; evitar testes que apenas repitam o manifesto recebido.

Rejeitar versão desconhecida, DDL adulterado, arquivo/objeto ausente, corrupção,
inventário divergente, duplicidade, traversal, symlink, locale trocado e base
incompatível. Conferir kit contra o lock e executar sem Python/fonte disponíveis.

## 4. Implementação Mínima

Adicionar/adaptar contrato HTTP e verificadores nativos de artefatos; preparar
kit/fixtures por comando explícito Ruby, sem instalar o pacote do produtor.
Atualizar provas de contrato existentes e criar casos de recebimento.
Registrar a origem dos recursos, capacidade aceita e procedimento de atualização.
Não ativar rotas de recebimento ou manter dois fluxos de produção nesta fase.

## 5. Quality Gate

Em `apps/hub-server`, criar/adaptar e executar:

```sh
mise exec -- bin/rails test test/services/catalog_contract_test.rb test/services/artifact_contract_test.rb
```

Na raiz, executar a prova de consumo nativo adaptada:

```sh
cargo test -p vet-engine --test knowledge_catalog_contract
```

Exigir fixtures preparadas, zero skips e driver real; completar os
[gates comuns](contracts.md#disciplina-e-gates-comuns). Registrar o novo aceite
em `validation-02-packages.md`. Próxima: [H03](03-package-reception.md).
