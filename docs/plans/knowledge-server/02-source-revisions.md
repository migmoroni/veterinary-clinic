# Fase 02 — Contratos Da Fonte E Do SQLite

Estado: pendente. Dependências: [01](01-rails-api.md) e
[entrega do motor único](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/03-release-and-handoff.md).

Ler [índice](README.md), [state](state.md), [contratos comuns](contracts.md) e
[contrato entregue pelos dados](../../../../veterinary-clinic-data/docs/knowledge-source-contract.md).

## 1. Especificação

Fechar o contrato do produtor para a fonte composta e o SQLite de consumo antes
de alterar captura/build. A fonte já tem autoria, padrões, validações e exemplos.
O objetivo é consumi-la com fidelidade e definir o pacote que o app consultará.

Começar com `knowledge-test` e `knowledge-taxonomies`, incluindo os 13 perfis.
A autoria oficial pode continuar incompleta; ela requer seleção publicável explícita.
Inventariar os consumidores reais em `packages/engine/src/storage`,
`packages/core-local`, `packages/types`, `packages/app-services` e módulos.

## 2. Contrato/Schema

Entregar uma matriz perfil → campo → ID/relação → tabela/coluna → consulta do app.
Cobrir os 13 perfis do registro canônico e os campos presentes em seus exemplos.
Separar identidade global de IDs locais qualificados por proprietário. Incluir:

- `life.entry`, classificação tipada, ranks livres e `parentEntryId`;
- páginas de táxons, `breeds`, MeSH/ChEBI e seus múltiplos vínculos;
- produto individual, composição, apresentações e atribuições regulatórias;
- condições, causalidade, localidades, fontes, direitos e versões externas;
- templates clinical com etapas ordenadas e período até o próximo item;
- documentos, seções, recursos, variantes e locale.

Fechar a versão do DDL SQLite, as constraints, índices e representação numérica.
Quantidades, intervalos e coordenadas precisam de limites e prova de precisão;
não assumir que todo número pode virar REAL. A referência é o valor autoral,
com comparação exata quando exigida pelo tipo, sem tolerância inventada no teste.

Definir os payloads fechados de captura e build: editorial enumerado, revisão,
locales, seleção e idempotência. O inventário é gerado pelo servidor; o autor não
fornece digest de um inventário manual. Snapshot conserva as duas raízes e o
registro de seções. IDs, escolhas de dependências e ausências são verificáveis.

Fixar o wheel entregue de `vet-knowledge`, commit, versão, SHA-256, digest normativo,
protocolo e dependências transitivas com hashes. Fechar a preparação explícita do
ambiente e dos artefatos para o futuro contexto Docker. A instalação usa entrega
local verificada; não importa checkout de dados nem resolve branch/versão na rede.

Adotar o protocolo do motor e definir sua invocação supervisionada, limites e
persistência de diagnósticos. A seleção completa deve caber no transporte; não
herdar o limite atual de 16 KiB do processo de build sem confrontar 100 mil IDs.
JSONSchemer cuida dos pedidos HTTP/operacionais, não das regras autorais.

Fechar o DDL proposto e a matriz em `sqlite-contract.md` neste plano, com uma única fonte
do SQL proposto durante o gate. A fase 03 instala o DDL no caminho canônico do
produtor e mantém no documento apenas a especificação/matriz, sem cópia paralela.

## 3. Teste

Invocar o pacote instalado sobre os casos autorais/publicáveis da entrega e todos
os exemplos de produção como fixtures temporárias. Comparar identidade, validade
e diagnósticos esperados. Executar sem acesso ao checkout dos dados e sem rede,
com refs resolvidos pelo próprio pacote e registro exato dos 13 perfis.
Cobrir dependência ausente, identidade incompatível, pedido grande, timeout,
cancelamento, saída excessiva/truncada, fonte inválida e falha interna.

Criar SQLite vazio com o DDL proposto; inserir e consultar exemplos de cada perfil,
FKs globais/locais, números limítrofes, null, Unicode, ordenação, páginas de
classificações e duas traduções. Recusar referências quebradas, incoerência de
perfil, precisão perdida e constraints ausentes. Abrir com SQLite Rails e rusqlite.

Comparar IDs usados pelo app com as identidades editoriais e classificatórias.
Uma necessidade de converter dados privados é apresentada ao usuário, sem aliases
ou migration implícita. Definir os testes de retirada e de templates independentes.

## 4. Implementação Mínima

Produzir a especificação, matriz, lock da dependência, invocador do motor e provas
de conformidade. Usar o motor entregue, JSONSchemer para os contratos operacionais,
SQLite e os runners existentes. A ativação dos contratos, leitores, DDL e
projeções acontece em conjunto na fase 03, com remoção
das partes substituídas. Não criar um segundo caminho operacional de captura/build.

O pacote e suas dependências Python são declarados no hub e passam pelo checkpoint
antes de instalar. Não adicionar outra biblioteca de regras autorais em Ruby.
O contrato público é fechado por seus consumidores e pela fonte, sem exigir a
mesma organização dos arquivos autorais.

## 5. Quality Gate

Em `apps/hub-server`, criar e executar:

```sh
mise exec -- bin/rails test test/services/source_conformance_test.rb test/services/validator_process_test.rb test/services/catalog_contract_test.rb
```

Na raiz, ampliar a prova existente para o DDL aprovado:

```sh
cargo test -p vet-engine --test knowledge_catalog_contract
```

Esses testes são entregas da fase, não capacidades já implementadas. Exigir os
13 perfis, a matriz completa e o DDL proposto testado; terminar com os
[gates comuns](contracts.md#disciplina-e-gates-comuns). Registrar as decisões e
artefatos em state. Próxima fase: [03](03-duckdb-build.md).
