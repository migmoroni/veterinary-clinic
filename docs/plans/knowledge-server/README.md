# Conhecimento Operado Pelo Servidor Rails

## Invariantes E Fronteiras

Rails controla captura, fila, DuckDB, geração de SQLite e publicação de conteúdos.
A fonte é `knowledge-taxonomies/` junto de exatamente um editorial: `knowledge/`
ou `knowledge-test/`. A autoria permanece no repositório de dados; o monorepo
contém o produtor e os consumidores dos pacotes. IDs e referências são explícitos.

O app é distribuído sem catálogo, obtém o pacote compatível no idioma escolhido
e o utiliza offline após instalar. Atualizações preservam os dados privados.
A operação começa localmente. Docker/Kamal recebem ensaio local antes da VPS;
GitHub Actions → R2 → downloads do executável é uma iniciativa futura separada.
As regras e dependências estão em [contracts.md](contracts.md).

## Comece Aqui

**Próxima execução: [fase 03 do motor único de validação](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/03-release-and-handoff.md), no repositório de dados.**
O [contrato do pacote](../../../../veterinary-clinic-data/docs/validator-package.md)
e sua extração estão aprovados na [validação 02](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/validation-02.md).
O [plano do validador](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/README.md)
entrega o pacote Python usado pela autoria e pelo hub. Depois de suas três fases,
retomar [02 — Contratos da fonte e do SQLite](02-source-revisions.md) aqui.
A [base Rails](01-rails-api.md) está implementada. A integração do contrato de
[autoria entregue](../../../../veterinary-clinic-data/docs/knowledge-source-contract.md)
ainda precisa de captura, projeção e testes próprios. Os gates existentes do hub
não comprovam essa integração. O [state](state.md) distingue o que está verificado
do que depende da execução das fases.

A fase 02 fecha os contratos e sua conformidade antes da mudança operacional.
A fase 03 ativa captura e build juntos, com o contrato único e testes reais.
O primeiro aceite usa `knowledge-test` com as taxonomias compartilhadas; o acervo
oficial participa como autoria incompleta e por seleções publicáveis explícitas.

## Sequência

| Fase | Entrega | Depende de |
| --- | --- | --- |
| [01](01-rails-api.md) | API, persistência e fila Rails locais | — |
| [Motor único](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/README.md) | Pacote de validação, contratos e entrega local | Contrato dos dados |
| [02](02-source-revisions.md) | Dependência do validador, revisão, seleção e SQLite de consumo | 01 e entrega do motor único |
| [03](03-duckdb-build.md) | Captura composta e build real com os 13 perfis | 02 |
| [04](04-markdown-and-media.md) | Páginas, seções, recursos e mídias por proprietário | 03 |
| [05](05-complete-catalogs-and-scale.md) | Acervos, seis idiomas e escala pelo servidor | 04 |
| [06](06-incremental-format.md) | Codec único e prova de atualização entre pacotes | 05 |
| [07](07-publication.md) | Manifesto assinado e distribuição HTTP | 06 |
| [08](08-app-consumption.md) | App sem geração interna, instalação e consumo do pacote | 07 |
| [09](09-incremental-updates.md) | A → B → C no app com preservação do histórico privado | 08 |
| [10](10-deployment.md) | Imagem Docker, Kamal e ensaio local completo | 09 |

Cada fase tem especificação, contrato/schema, testes, implementação mínima e
quality gate. Ler este índice, os contratos comuns, o state e a fase em execução.
Os comandos planejados só dão aceite quando os testes existem e são executados.

## Decisões E Memória

- [ADR 001](adr/001-rails-owns-pipeline.md): Rails controla a operação.
- [ADR 002](adr/002-local-container-packaging.md): imagem e ensaio antes da VPS.
- [ADR 003](adr/003-composed-source-contract.md): fonte composta e contrato fixado.
- [Decisão do motor único](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/adr/001-validator-ownership.md): autoria e hub usam o pacote mantido nos dados.
- [ADR 004](adr/004-catalog-and-private-references.md): SQLite e referências privadas.
- [state.md](state.md): próxima ação e resultados verificáveis.

## Critério De Conclusão

API e worker capturam as duas fontes, geram o pacote localizado e o publicam.
O app empacotado sem catálogo instala esse pacote, consulta todos os domínios,
renderiza páginas e mídia e materializa templates de clinical em dados próprios.
Depois aplica atualizações, inclusive retiradas, preservando o histórico privado
e recuperando falhas. O mesmo fluxo passa com o hub empacotado localmente.
