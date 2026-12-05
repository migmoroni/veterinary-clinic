# Estado Do Servidor De Conhecimento

Atualizado em: 2026-12-04.

## Próxima Ação

Executar [02 — Contratos da fonte e do SQLite](02-source-revisions.md): fixar a
dependência entregue, a matriz dos 13 perfis, revisão composta, seleção e DDL.
O [plano do motor](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/README.md)
está concluído na [validação 03](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/validation-03.md).
A ativação da captura/build e a remoção das regras autorais Ruby pertencem à fase 03.
Delta depende do aceite completo da fase 05.

Contexto: este state, [índice](README.md), [contratos](contracts.md), plano do motor,
[ADR 003](adr/003-composed-source-contract.md) e
[contrato dos dados](../../../../veterinary-clinic-data/docs/knowledge-source-contract.md).

## Fonte Entregue

- Repositório de dados: commit de runtime/contratos `6b80a146f61ffc5a4f56e270f6c695703a5e955c`.
- Fingerprint contratual:
  `27f892273b46cd8bb0b9fabddcc4c2e7d7fd547eeee2218f15fdf54bc6635dad`.
- Composição: `knowledge-taxonomies` com `knowledge` ou `knowledge-test`.
  São 13 perfis, com schemas, padrões, seções e referências explícitas.
- Life usa `life.entry`, `life.taxon` e `life.breed-classification`.
  MeSH é compartilhado por substance e conditions; ChEBI e regulação têm perfis próprios.
- O catálogo de teste possui 3.148 entidades na composição; o oficial, 3.598.
  A publicação do teste é verificada nos seis idiomas; a autoria oficial tem
  lacunas conhecidas e exige seleção publicável.
- [Entrega do motor](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/validation-03.md):
  649 testes, 19 de distribuição, 15 casos em três interfaces e 14 checks gerais PASS.
- `vet-knowledge 0.1.0`, protocolo 1. Entrega local em
  `veterinary-clinic-data/.work/package/delivery/`, com wheel, oito dependências,
  descritor, lock e corpus separado; a fase 02 fixa seus hashes/identidade.
- Escala do motor/leitura: 53.148 entidades, 571 MiB JSON e cenário separado
  com 1 GiB de mídia, dentro dos budgets. Não é aceite do produtor SQLite no hub.

## Infraestrutura Verificada

A API Rails, autenticação, Active Record, banco operacional SQLite, Solid Queue,
transação/enqueue e separação web/worker estão implementados. O hub também possui
serviços de captura, supervisão do processo, objetos de mídia e verificação de
artefatos. A aderência de cada componente à fonte entregue depende das fases abaixo.

Ruby `4.0.10`, Rails `8.1.4.1`, Bundler/RubyGems `4.0.20`, Python `3.14.10` e
DuckDB `2.0.1` são as versões fixadas. Gems e wheels usam os lockfiles do hub.
A checagem geral registrada na validação dos dados executa 112 testes Rails,
211 Vitest e 40 Rust, com todos os 14 comandos em PASS. Ela verifica o código
presente e não é evidência de integração dos novos perfis no servidor.

Os consumidores atuais do app e seus bancos são auditados na fase 02 e adaptados
na fase 08. O app deve ser compilado sem catálogo e obter o conteúdo pela API.
A VPS, CI do executável e distribuição no R2 permanecem futuras e independentes.

## Fases

| Fase | Estado | Prova exigida |
| --- | --- | --- |
| 01 — Base Rails | Concluída | API, autenticação, banco vazio e fila persistente reais |
| Motor único — plano nos dados | Concluído; versão 0.1.0 entregue | Pacote instalado, reproduzível e entregue |
| 02 — Contratos da fonte e SQLite | Pendente; próxima | Dependência fixada, conformidade, matriz e DDL testado |
| 03 — Captura e build DuckDB | Pendente | API → fila → snapshot composto → SQLite atual |
| 04 — Editorial e mídia | Pendente | Páginas taxonômicas, recursos, variantes e direitos |
| 05 — Acervos, idiomas e escala | Pendente | Dois editoriais separados, seis locales e orçamento completo |
| 06 — Delta | Pendente | Codec escolhido e A → B → C verificado |
| 07 — Publicação | Pendente | Manifesto assinado e bytes imutáveis por HTTP |
| 08 — Consumo no app | Pendente | Build sem conteúdo, obtenção, consultas e templates independentes |
| 09 — Atualização no app | Pendente | Delta, recuperação e histórico privado preservado |
| 10 — Docker/Kamal local | Pendente | Imagem real, web/worker e fluxo completo com volumes persistentes |

## Decisões A Fechar Nas Fases Responsáveis

- 02: versão/DDL do SQLite, precisão numérica, matriz de consultas, payloads de
  revisão/seleção, lock/instalação do motor e limites de sua invocação.
- 03: captura e ativação conjunta dos consumidores, com parâmetros e limites do processo.
- 04: política editorial completa e formatos de mídia admitidos pelo consumidor.
- 05: recursos medidos para dados, documentos e mídias do produtor inteiro.
- 06: codec incremental e identidade de base/destino.
- 07: algoritmo, biblioteca de assinatura e política de confiança/retenção.
- 08: resolução de IDs retirados e materialização dos templates no app.
- 10: Docker/Buildx/Kamal, imagens por digest e arquitetura ensaiada.

Qualquer dependência ainda não declarada passa por revisão e autorização antes
de instalar. Sem migrations ou compatibilidade com contratos substituídos.

## Memória E Validação

Decisões: [001](adr/001-rails-owns-pipeline.md),
[002](adr/002-local-container-packaging.md),
[003](adr/003-composed-source-contract.md) e
[004](adr/004-catalog-and-private-references.md).
Cada fase acrescenta evidência própria e atualiza este state de forma compacta.
A [revisão do plano](validation-plan.md) registra apenas verificações documentais.
A [decisão do motor](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/adr/001-validator-ownership.md)
fixa a autoria única das regras e a divisão de responsabilidades.
