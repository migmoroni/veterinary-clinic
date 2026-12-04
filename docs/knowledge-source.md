# Fonte Externa De Conhecimento

A autoria vive no repositório próprio `veterinary-clinic-data`. JSON e Markdown
seguem seus contratos; mídias podem ser materializadas pela sincronização de
nuvem na máquina que opera o produtor. O monorepo contém Rails, pipeline e app.

## Composição E Autoria

```text
veterinary-clinic-data/
  knowledge-taxonomies/             classificações compartilhadas
  knowledge/                        objetos oficiais
  knowledge-test/                   objetos demonstrativos
```

Uma execução combina as taxonomias com um único editorial. Objetos e definições
têm `_entity.json`, páginas em `_content/` e recursos locais em `_media/`.
As pastas organizam a autoria; os IDs e campos explícitos definem as relações.
`life.entry` referencia sua classificação sem limitar os objetos a Animalia nem
a um rank terminal. Taxonomias também podem ter resumo, página, fontes e mídia.

Contratos, modelos e validações de autoria:

- [Guia dos dados](../../veterinary-clinic-data/knowledge-authoring.md).
- [Composição](../../veterinary-clinic-data/docs/source-composition.md).
- [Contrato de entrada do produtor](../../veterinary-clinic-data/docs/knowledge-source-contract.md).

No repositório de dados, com as dependências já preparadas:

```sh
mise run check
mise run check:publication
mise run check:duckdb
mise run check:handoff
```

A autoria oficial aceita fatos ausentes. O teste exemplifica a estrutura completa;
seus fatos não recebem certificação clínica. Publicação exige seleção fechada e
conteúdo suficiente no idioma escolhido.

## Integração Com O Hub

O [plano do motor único](../../veterinary-clinic-data/docs/plans/knowledge-validator/README.md)
empacota código e contratos no repositório de dados, para autoria local e hub.
Após sua entrega, o [plano do servidor](plans/knowledge-server/README.md) fixa e
testa essa dependência na [fase 02](plans/knowledge-server/02-source-revisions.md).
A [fase 03](plans/knowledge-server/03-duckdb-build.md) ativa a captura composta
e o build juntos. O [state](plans/knowledge-server/state.md) registra as provas
operacionais e a fase disponível; a aprovação da leitura no repositório de dados
não comprova geração SQLite pelo hub.

O fluxo especificado é sincronizar/materializar arquivos, solicitar captura pelo
Rails escolhendo o editorial, obter revisão imutável e solicitar build com seleção
e locales explícitos. O servidor gera inventário e hashes, lê os originais pelo
DuckDB e produz um SQLite por idioma com as mídias necessárias. A autoria não
mantém inventário global. A operação usa estado externo e não escreve na fonte.
O motor instalado valida autoria/publicação; Rails não mantém outra implementação
dessas regras. A identidade do pacote é fixada separadamente da revisão do conteúdo.

O app é empacotado sem conhecimento e obtém o pacote pela API após instalar,
conforme a [fase 08](plans/knowledge-server/08-app-consumption.md). CI do executável
e VPS seguem o [roteiro futuro de validação local](plans/future/local-knowledge-app-validation.md).
