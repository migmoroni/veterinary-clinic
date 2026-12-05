# Fonte E Pacotes De Conhecimento

## Autoria E Produção

`veterinary-clinic-data` mantém dados, contratos e validador. O
[plano do produtor](../../veterinary-clinic-data/docs/plans/knowledge-producer/README.md)
organiza o motor completo de captura, validação, DuckDB, SQLite, documentos,
mídias e deltas naquele repositório. Sua implementação está pendente.

```text
veterinary-clinic-data/
  knowledge-taxonomies/             classificações compartilhadas
  knowledge/                        objetos oficiais
  knowledge-test/                   objetos demonstrativos
  src/vet_knowledge/                motor Python e contratos
```

Uma execução combina as taxonomias com um editorial. Objetos/definições têm
`_entity.json`, páginas em `_content/` e recursos locais em `_media/`.
Pastas organizam a autoria; campos e IDs explícitos definem relações.
`life.entry` referencia sua classificação sem limitar objetos a Animalia ou a
um rank terminal. Taxonomias também têm descrições, páginas, fontes e mídia.

Referências: [autoria](../../veterinary-clinic-data/knowledge-authoring.md),
[composição](../../veterinary-clinic-data/docs/source-composition.md),
[entrada](../../veterinary-clinic-data/docs/knowledge-source-contract.md) e
[validador instalado](../../veterinary-clinic-data/docs/validator-package.md).
Com dependências já preparadas, os gates existentes dos dados incluem:

```sh
mise run check
mise run check:publication
mise run check:duckdb
mise run check:handoff
```

Esses gates comprovam autoria/leitura; os gates do produtor comprovam a geração
completa. O oficial admite fatos ausentes; publicação exige seleção suficiente
e fechada para o locale. O acervo de teste demonstra estrutura, sem certificação clínica.

## Entrega Ao Hub E Ao App

A fronteira é o [pacote pronto](../../veterinary-clinic-data/docs/knowledge-artifact-contract.md):
SQLite por idioma, objetos, manifesto, proveniência/direitos e deltas quando
disponíveis. O hub verifica/recebe e publica por operações separadas. Não lê a
autoria ou executa o motor. O app é buildado sem catálogo e o obtém depois.

Ordem: [P01–P07](../../veterinary-clinic-data/docs/plans/knowledge-producer/README.md)
→ [H02–H07](plans/knowledge-server/README.md). A
[revisão da fase 02](plans/knowledge-server/phase-02-review.md) orienta o
aproveitamento de contratos e a retirada do pipeline no hub.

O empacotamento usa duas imagens independentes e dados externos. Produtor é
tarefa finita; hub mantém web/worker e distribui suas cópias verificadas. Ensaio
local, VPS e CI do executável seguem o [roteiro futuro](plans/future/local-knowledge-app-validation.md).
