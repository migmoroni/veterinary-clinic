# ADR 001 — Hub Recebe E Distribui Artefatos

Status: adotada para implementação em H02/H03.

## Decisão

Rails mantém API, autenticação, persistência operacional, Active Job/Solid Queue,
recebimento, verificação, publicação e downloads. O produtor completo pertence
ao repositório dos dados e entrega SQLite, mídias, manifesto e deltas concluídos.
O hub não executa validação autoral, captura da fonte, DuckDB ou projeções.

A unidade de integração é o pacote imutável. Recebimento por ID na inbox,
verificação nativa e cópia para armazenamento próprio precedem registro de
sucesso. Publicação é outra operação. Conteúdo novo compatível não exige
atualizar o executável do app ou a imagem do hub.

## Motivo E Consequências

O motor e seus contratos podem evoluir/testar juntos sem Rails. O hub permanece
consumidor de uma saída versionada e não carrega o runtime de produção. A
contrapartida é implementar recebimento idempotente, compatibilidade e recuperação.

O [mapa da fase 02](../phase-02-review.md) orienta reaproveitamento e remoções.
A [ADR do produtor](../../../../../veterinary-clinic-data/docs/plans/knowledge-producer/adr/001-producer-ownership.md)
define o proprietário. Não preservar geração paralela, migrations ou adaptação
de contratos substituídos. Operação por Rails começa no recebimento dos resultados.
