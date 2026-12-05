# Recebimento E Distribuição De Conhecimento

## Invariantes E Fronteiras

O hub Rails recebe pacotes concluídos, verifica seus artefatos, registra releases
e publica conteúdos para os apps. O motor completo Python/DuckDB pertence a
`veterinary-clinic-data`; o hub não depende da fonte de autoria ou desse runtime.
O contrato de integração é SQLite por idioma, mídias, manifesto e deltas prontos.

O app é empacotado sem catálogo, obtém conteúdo compatível depois de instalar e
o utiliza offline. Atualização preserva fatos privados e referências públicas.
Produtor e hub têm duas imagens independentes, ensaiadas localmente antes da VPS.
CI do executável → R2 → site permanece iniciativa futura separada.
Fronteiras, topologia e restrições: [contracts.md](contracts.md).

## Comece Aqui

**Próxima execução global: [P01 — Produtor nos dados](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/01-producer-contract.md).**
Concluir P01–P07 daquele plano; depois executar [H02](02-package-contract.md).
A infraestrutura Rails H01 tem aceite. O [state](state.md) identifica os gates
pendentes; o [aproveitamento da fase 02](phase-02-review.md) registra o que se
transfere, se retira e precisa de nova validação para esta fronteira.

O contrato SQLite e os testes existentes são insumos verificáveis. O planejamento
não comprova recebimento de pacotes, remoção do pipeline ou isolamento das imagens.
O [inventário dos consumidores do app](app-consumers.md) orienta sua adaptação.

## Sequência

| Fase | Entrega | Depende de |
| --- | --- | --- |
| [H01](01-rails-api.md) | Infraestrutura Rails, autenticação, persistência e fila | Concluída |
| [P01–P07](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/README.md) | Produtor completo, deltas, imagem e kit declarativo | Validador existente |
| [H02](02-package-contract.md) | Contrato de recebimento e verificação nativa dos pacotes | H01 e P07 |
| [H03](03-package-reception.md) | Recebimento real, registros e remoção do motor do hub | H02 |
| [H04](04-publication.md) | Publicação assinada e downloads HTTP | H03 |
| [H05](05-app-consumption.md) | App sem geração interna; obtenção e consumo | H04 |
| [H06](06-incremental-updates.md) | Atualização A/B/C e preservação do histórico privado | H05 |
| [H07](07-deployment.md) | Imagem Rails/Kamal e ensaio local com a imagem do produtor | H06 e P07 |

P identifica o plano do produtor; H identifica este plano. A ordem global é
P01 → P07 → H02 → H07, com H01 já verificada. As fases ficam em arquivos próprios
e seguem especificação → contrato/schema → teste → implementação mínima → gate.
Ler índice, contratos, state e somente a fase em execução.

## Decisões E Conclusão

- [ADR 001](adr/001-artifact-distribution.md): hub recebe e distribui artefatos.
- [ADR 002](adr/002-local-container-packaging.md): duas imagens e ensaio antes da VPS.
- [ADR 003](adr/003-artifact-contract.md): dependência declarativa e compatibilidade.
- [ADR 004](adr/004-catalog-and-private-references.md): catálogo e referências privadas.
- [Validação documental](validation-plan.md): escopo e checks deste planejamento.

O aceite exige pacote produzido fora do hub, recebimento/publicação reais e app
empacotado sem catálogo obtendo e usando esse conteúdo offline. Atualizações,
retiradas, mídias e templates independentes precisam passar pelas falhas previstas.
O mesmo fluxo passa com as duas imagens, persistência e recursos verificados
localmente. VPS, registry remoto e CI de executáveis não condicionam esse aceite.
