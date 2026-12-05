# Roteiro — Produção, Obtenção E Validação Local Do Conhecimento

Status: planejado; implementação e validação pendentes.

## Invariantes E Fronteiras

Validar o ciclo na máquina do autor antes de CI hospedada ou VPS. O app é
empacotado sem catálogo, sem acervo e sem depender de hub disponível para build.
Depois de instalar, obtém conteúdo compatível e mantém uso offline do pacote válido.

O motor completo Python/DuckDB pertence a `veterinary-clinic-data`. O hub recebe,
verifica, publica e distribui pacotes prontos; não executa a produção. Imagens
independentes permitem executar os dois na mesma máquina com versões e recursos
próprios. Fonte, outbox e estado do hub ficam fora das imagens.

## Topologia E Dependências

```text
veterinary-clinic-data/             autoria, contratos e monólito modular Python
  data/                            três acervos e licença de conteúdo
<fonte materializada>/             conteúdo de data/, composição somente leitura
<workspace/outbox do produtor>/    snapshots temporários e pacotes prontos
apps/hub-server/                   Rails, recebimento, publicação e downloads
<estado próprio do hub>/           banco/fila, objetos e releases registradas
apps/vet-app/                      build independente; obtenção pela API
```

O operador gera os pacotes e solicita recebimento/publicação no hub. Duas
imagens podem usar três containers: gerador finito, web e worker Rails.
Recebimento conserva uma cópia própria do hub, independente da outbox.

## Sequência Local

1. **Construir e instalar o app sem conteúdo.** Build com fonte/hub indisponíveis,
   inspeção do instalador e perfil novo offline. Conferir estado sem pacote e
   funções independentes do catálogo. Integração: [H05](../knowledge-server/05-app-consumption.md).
2. **Gerar A pelo produtor autônomo.** Usar `data/knowledge-taxonomies/` e
   `data/knowledge-test/` (ou a mesma composição sincronizada), seleção explícita
   e locales. Registrar revisão, motor, schema e hashes. Executar o
   [plano do produtor](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/README.md).
3. **Receber e publicar A no hub.** Verificar artefatos, registrar release e
   promover explicitamente. Publicação é distinta de recebimento e não refaz
   o build. Implementação: [H03](../knowledge-server/03-package-reception.md) e
   [H04](../knowledge-server/04-publication.md).
4. **Obter A e usar offline.** App seleciona locale, verifica manifesto assinado,
   baixa/ativa snapshot e mídias; consulta domínios, páginas e protocolos.
   Registrar uso clínico, parar hub e reiniciar app. Cobrir rede/disco/corrupção.
5. **Gerar B/C e atualizar.** Produtor entrega snapshots/deltas; hub recebe e
   publica. O mesmo executável atualiza por HTTP local, preservando fatos privados,
   referências retiradas e templates materializados. Provar download apenas do
   necessário, recuperação e compatibilidade em [H06](../knowledge-server/06-incremental-updates.md).
6. **Repetir com duas imagens.** P07 prova o gerador; [H07](../knowledge-server/07-deployment.md)
   prova Rails/Kamal, mounts, persistência e o ciclo completo. HTTP em loopback,
   fonte somente leitura, estado temporário e nenhuma dependência de VPS.

## Aceite E Memória

Cada fase referenciada segue o [Meta-Harness](../../meta-harness-simple.md), seus
gates específicos e a skill validate-workspace. Este roteiro não substitui
aceites. Registrar imagem/commit do produtor/hub, instalador, A/B/C, idiomas,
bytes/hashes, métricas, interrupções e consultas privadas verificadas.

Os estados do [produtor](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/state.md)
e do [hub](../knowledge-server/state.md) registram os resultados. A atualização
do executável tem [plano próprio](app-distribution/01-tauri-updater.md).

## Depois Do Ensaio Local

GitHub Actions executa build do app sem catálogo e envia instaladores ao R2/site,
conforme [distribuição do executável](app-distribution/README.md).

A VPS pode executar as duas imagens com fonte sincronizada e volumes externos.
Kamal implanta o hub; o gerador executa como tarefa separada. Destino, registry,
SSH, domínio/HTTPS e agendamento recebem configuração/autorização e aceite
próprios quando solicitados. CI e VPS podem ser adotadas em momentos distintos.
