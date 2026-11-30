# Plano Futuro — Distribuição Do Aplicativo

## Invariantes E Fronteiras

Esta é uma iniciativa futura, sem execução no trabalho atual. Os builds do
`vet-app` permanecem neste repositório e serão gerados por CI no GitHub Actions.
Os artefatos serão enviados ao Cloudflare R2 e disponibilizados para download
pelo site. O destino de distribuição é o R2; GitHub executa a CI.

O executável é gerado sem catálogo de conhecimento. Após a instalação, o app
obtém pelo hub o pacote compatível necessário; a build local ou na CI não depende
da disponibilidade do acervo ou de uma release de conteúdo.

Esta iniciativa distribui e atualiza o executável Tauri. O catálogo é atualizado pelo
[servidor de conhecimento](../../knowledge-server/README.md), com versões,
artefatos e ciclo de publicação próprios. Nenhuma fase daqui é pré-requisito para
construir ou atualizar o catálogo local.

O hub Rails oferta conteúdos adicionais que os apps podem obter. A geração e a
publicação de executáveis não passam pelo hub nem dependem dele. O R2 escolhido
para executáveis não determina a hospedagem dos conteúdos do hub.

O plugin oficial do updater pertence à composição do app; a origem de distribuição
fornece seu manifest e arquivos assinados. O app não implementa criptografia ou instalação
de executáveis por conta própria. Chaves privadas ficam fora do Git e do bundle.

Dependências: `apps/vet-app` → plugin oficial; CI → comandos de build do app;
publicador → artefatos finalizados. CI e hospedagem não importam módulos de domínio.

## Topologia Planejada

```text
apps/vet-app/                 código e comandos de build neste repositório
.github/workflows/            CI futura de build, assinatura e publicação no R2
Cloudflare R2                 executáveis e metadados de distribuição
site                         links de download para os artefatos publicados
```

O site não compila o app e não inicia builds no hub. Bucket, domínio público,
credenciais e integração concreta com o site serão definidos na execução futura.

## Sequência

1. [Updater local](01-tauri-updater.md).
2. [Publicação de executáveis](02-app-releases.md).

Os documentos são fases futuras, iniciadas somente mediante solicitação específica
e acompanhadas em [state.md](state.md). A
[decisão de separação](adr/001-independent-releases.md) fixa a fronteira com o
conhecimento. Registrar versões/dependências aprovadas e decisões de plataforma
antes da implementação. Aplicar o [Meta-Harness](../../../meta-harness-simple.md), com contratos
antes da lógica e `$validate-workspace` após cada gate específico.

Os comandos `app-release:verify` indicados nas fases são interfaces planejadas,
a criar junto com seus testes. Não são comandos existentes nem evidência de aceite.
Ambiguidade estrutural ou biblioteca não declarada exige o checkpoint do protocolo.
Não aceitar testes vazios/ignorados, supressões de lint, casts sem validação,
fallbacks de assinatura ou versões incompatíveis para forçar aprovação.
