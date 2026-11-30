# Estado Do Servidor De Conhecimento

Atualizado em: 2026-11-30.

## Próxima Ação

Executar a [fase 01 — API Rails local](01-rails-api.md).
Configurar o ambiente com as [versões definidas](01-rails-api.md#ambiente-e-versões-definidas),
validar os contratos de saúde/administração e criar a API com persistência e fila.
Nenhuma geração DuckDB precede essa entrega.

O contexto de execução é este state, o [índice](README.md), os
[contratos comuns](contracts.md), o arquivo da fase atual e o
[ADR 001](adr/001-rails-owns-pipeline.md), conforme necessário. Para o empacotamento,
ler também o [ADR 002](adr/002-local-container-packaging.md). Cada fase tem seu
próprio arquivo; não compor a execução com outros planos.

## Estado Verificado

- Planejamento; nenhuma fase implementada ou aprovada.
- `apps/hub-server` e seus comandos de teste não existem neste checkout.
- `mise` acessível; execução de Ruby, RubyGems e Bundler verificada via
  `mise exec`. As versões estão registradas na fase 01; Rails ainda não instalado.
- O acervo externo está em `../veterinary-clinic-data/knowledge`. Seu conteúdo
  atualizado é a base de autoria, com reorganização permitida.
- O app ainda importa defaults e cria/popula `system` e `system_media`.
- `vet-engine` usa `rusqlite` com `bundled`, `modern_sqlite` e `session`.
- A auditoria `knowledge:audit -- --source <raiz>` existe; não é o pipeline Rails.
- O plano inclui imagem Docker e configuração Kamal ensaiadas na máquina do autor.
  A VPS é futura e não bloqueia a conclusão da fase 10.
- O contrato do app prevê build sem catálogo e obtenção posterior pela API,
  conforme idioma e compatibilidade. O uso offline do conteúdo exige o pacote
  instalado; ausência e falhas de obtenção têm estados explícitos na fase 08.
- Não houve instalação de dependências do hub, execução de servidor, mudança no
  acervo ou publicação.

## Fases

| Fase | Estado | Evidência |
| --- | --- | --- |
| 01 — API Rails | Pendente | — |
| 02 — Fonte e contratos | Pendente | — |
| 03 — Build DuckDB pelo worker | Pendente | — |
| 04 — Markdown e mídia | Pendente | — |
| 05 — Acervo completo e escala | Pendente | — |
| 06 — Delta | Pendente | — |
| 07 — Publicação Rails | Pendente | — |
| 08 — Consumo no app | Pendente | — |
| 09 — Atualização incremental | Pendente | — |
| 10 — Imagem Docker, Kamal e ensaio local | Pendente | — |

## Decisões A Fechar Na Fase Responsável

- 01: versões das demais gems e do RuboCop, organização dos bancos da fila e
  credencial local.
- 02: formato canônico da fonte, revisão estável, validador e matriz de identidades.
- 03: versões Python/DuckDB e protocolo fechado do processo interno.
- 04: parser Markdown, renderização e formatos de mídia aceitos.
- 06: codec único, prova final e medições de delta.
- 07: assinatura assimétrica e contrato completo de distribuição.
- 10: versões Docker/Buildx/Kamal, imagem base, arquitetura e configuração do ensaio.
- Implantação futura: VPS, domínio/HTTPS, SSH e registry, quando solicitados;
  não são decisões bloqueantes para o empacotamento local.

## Memória De Execução

Após cada fase, registrar comando, diretório, código de saída, resultado dos
gates específicos/comuns e da skill `$validate-workspace`, decisões e próxima ação.
Em caso de falha, registrar causa e pendência; não marcar a fase como concluída.
Manter referências a relatórios, sem transcrições extensas ou acervo real no Git.

## Verificação Do Planejamento

- Links, âncoras, sequência de fases e ciclos Meta-Harness conferidos.
- Gates específicos presentes nas dez fases; gates comuns e skill obrigatórios
  ao implementar. Nenhum teste de implementação foi executado por esta tarefa.
- README como índice, dez fases em arquivos próprios e contratos comuns separados.
- A fase 10 exige build Kamal e execução real em containers locais com persistência;
  implantação remota recebe validação própria quando for solicitada.
- A fase 08 e o roteiro em `future` exigem app sem conteúdo incluído, primeiro
  download completo e uso offline após a instalação do pacote.
- Revisão documental não conclui uma fase nem comprova a construção da imagem.
