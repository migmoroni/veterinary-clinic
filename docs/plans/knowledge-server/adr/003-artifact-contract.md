# ADR 003 — Contrato Declarativo Dos Artefatos

Status: adotada; fixação/verificação em P01/H02 e operação em H03.

## Decisão

O produtor mantém schemas de saída, DDL SQLite, matriz e casos de conformidade.
Entrega um kit declarativo versionado, com hashes, para os consumidores. O hub
fixa esse kit e o verifica por Ruby/SQLite; o app confere suas capacidades por
seus drivers nativos. Não importar código Python ou schemas de autoria.

Há uma origem editável do contrato nos dados. A cópia de dependência no
consumidor é materializada explicitamente, com divergência causando falha.
Runtime não depende de checkout irmão, rede ou geração implícita de fixtures.

## Consequências

Uma alteração compatível de conteúdo não exige novo motor ou deploy do hub.
Uma mudança de formato/schema exige atualizar explicitamente capacidades e
testes; o consumidor rejeita o que não suporta. Manifesto de entrega e manifesto
público assinado têm proprietários e finalidades distintos.

Contrato: [artefatos](../../../../../veterinary-clinic-data/docs/knowledge-artifact-contract.md).
O [SQLite](../../../../../veterinary-clinic-data/docs/knowledge-sqlite-contract.md)
define identidades e relações; as provas Ruby/Rust conferem sua implementação.
