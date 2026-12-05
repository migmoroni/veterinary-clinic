# Estado Do Hub De Conhecimento

Atualizado em: 2026-12-05.

## Próxima Ação

Executar [P01 — Produtor nos dados](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/01-producer-contract.md).
Ordem global: P01 → P07 → H02 → H07. O produtor gera pacotes completos e tem
imagem própria; o hub recebe/distribui artefatos e tem outra imagem.
P01 também organiza o motor como monólito modular e os três acervos sob `data/`,
com gates de imports/layout e atualização dos consumidores de caminhos afetados.
Ler [índice](README.md), [contratos](contracts.md),
[artefatos](../../../../veterinary-clinic-data/docs/knowledge-artifact-contract.md)
e [revisão da fase 02](phase-02-review.md).

## O Que Tem Evidência

- H01: API Rails, Bearer, Active Record, SQLite operacional e Solid Queue reais.
- Validador único nos dados: [entrega verificada](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/state.md).
- [Evidência da fase 02](validation-02.md): SQLite proposto versão 2, 81 tabelas,
  matriz de 286 campos, precisão e conformidade; também comprova a integração
  do validador instalada no hub. Essa integração é retirada em H03.
- Os arquivos SQL/JSON da proposta permanecem em `contracts/` até sua
  transferência/revisão em P01. Não há uma segunda cópia canônica neste planejamento.
- Ruby 4.0.10/Rails 8.1.4.1 e Python 3.14.10/DuckDB 2.0.1 são versões já fixadas
  nos ambientes correspondentes. A separação dos runtimes ainda precisa ser implementada.

O código operacional ainda precisa de substituição. Não anunciar recebimento,
build autônomo, remoção do pipeline ou duas imagens como capacidades entregues.
Gates anteriores de código não aprovam estes novos fluxos.

## Fases

| Fase | Estado | Próxima prova |
| --- | --- | --- |
| H01 — Base Rails | Concluída no escopo de infraestrutura | Regressões nos gates gerais |
| P01–P07 — Produtor nos dados | Pendente; executar antes de H02 | Contrato, motor, escala, delta e imagem |
| H02 — Contratos de pacotes | Pendente; revalidação necessária | Kit declarativo e SQLite nativo |
| H03 — Recebimento | Pendente | API/fila, atomicidade e hub sem motor autoral |
| H04 — Publicação | Pendente | Assinatura, retenção e HTTP real |
| H05 — Consumo no app | Pendente | Build sem conteúdo, obtenção, consultas e templates |
| H06 — Atualização no app | Pendente | A/B/C, falhas e histórico privado |
| H07 — Docker/Kamal local | Pendente | Duas imagens, mounts e fluxo integral |

O app tem [consumidores auditados](app-consumers.md); sua adaptação e os gates
nativos pertencem a H05/H06. VPS, CI do executável e publicação em R2 continuam
no [roteiro futuro](../future/local-knowledge-app-validation.md).
Auditoria documental desta reorganização: [validation-plan.md](validation-plan.md).
