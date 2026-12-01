# Conhecimento Operado Pelo Servidor Rails

## Invariantes E Fronteiras

A API Rails é a primeira implementação e controla toda a operação: captura do
acervo externo, jobs DuckDB, geração de SQLite/mídias e distribuição aos apps.
Identidades estáveis, integridade e atualização incremental fazem parte da entrega.
O app é empacotado sem conhecimento e obtém depois o pacote compatível necessário
para o idioma escolhido; o conteúdo instalado fica disponível offline.
A CI futura do executável segue separada: GitHub Actions → R2 → downloads no site.
A entrega inclui imagem Docker do hub e configuração Kamal ensaiadas localmente,
antes de contratar uma VPS. A implantação remota fica para uma solicitação futura.
As regras completas, a topologia e as dependências estão em [contracts.md](contracts.md).

## Comece Aqui

**Próxima fase: [06 — Formato incremental](06-incremental-format.md).**
As fases [01 — API Rails local](01-rails-api.md),
[02 — Acervo e captura pela API](02-source-revisions.md),
[03 — Build DuckDB pelo worker](03-duckdb-build.md),
[04 — Markdown e mídia](04-markdown-and-media.md) e
[05 — Acervo completo e escala](05-complete-catalogs-and-scale.md) estão concluídas com
todos os gates aprovados. A operação da API, captura e build está documentada em
[apps/hub-server](../../../apps/hub-server/README.md).

Cada fase tem seu próprio arquivo com especificação, contrato, testes,
implementação mínima e gate. Acompanhe as evidências e a próxima ação em
[state.md](state.md).

## Sequência

| Fase | Entrega | Depende de |
| --- | --- | --- |
| [01](01-rails-api.md) | API Rails, persistência e fila funcionando localmente | — |
| [02](02-source-revisions.md) | Contratos dos dados e revisão da fonte obtida por job | 01 |
| [03](03-duckdb-build.md) | Primeiro SQLite gerado a partir de uma solicitação à API | 02 |
| [04](04-markdown-and-media.md) | Documentos e arquivos de mídia no mesmo fluxo | 03 |
| [05](05-complete-catalogs-and-scale.md) | Todos os catálogos e idiomas; medição em gigabytes | 04 |
| [06](06-incremental-format.md) | Um formato de delta comprovado | 05 |
| [07](07-publication.md) | Releases autenticadas disponíveis pela API | 06 |
| [08](08-app-consumption.md) | Substituição da geração interna do catálogo no app | 07 |
| [09](09-incremental-updates.md) | Atualização completa A → B pelo servidor local | 08 |
| [10](10-deployment.md) | Imagem Docker, configuração Kamal e ensaio local completo | 09 |

## Arquivos De Apoio

- [contracts.md](contracts.md): invariantes, arquitetura, contratos e gates comuns.
- [state.md](state.md): andamento, evidências e próxima ação.
- [ADR 001](adr/001-rails-owns-pipeline.md): Rails controla o pipeline.
- [ADR 002](adr/002-local-container-packaging.md): imagem do hub e ensaio antes da VPS.

Para executar uma fase, leia este índice, os contratos, o state e o arquivo
correspondente. As dependências indicam fases já aprovadas, não tarefas paralelas.
Cada gate específico é seguido pelos gates comuns e pela skill `$validate-workspace`.

## Critério De Conclusão

O trabalho local está completo quando a API Rails controla captura, build e
publicação, o app é instalado sem catálogo, obtém SQLite/mídias prontos no idioma
escolhido e os utiliza offline. Depois, aplica B incrementalmente sobre A
preservando suas referências privadas, inclusive após falhas. A imagem do hub e
a configuração Kamal também passam pelo ensaio local da fase 10, sem depender
de uma VPS. Os gates precisam provar o fluxo, a escala e o empacotamento; criar
arquivos de código ou marcar tarefas no state não substitui essas evidências.
