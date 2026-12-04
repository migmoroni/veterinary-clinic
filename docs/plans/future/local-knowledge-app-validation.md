# Roteiro — Obtenção Do Conhecimento E Validação Local Do App

Status: planejado; implementação e validação pendentes.

## Invariantes E Fronteiras

Validar o ciclo completo na máquina do autor antes de automatizar builds no
GitHub Actions ou hospedar o hub numa VPS. O aplicativo é empacotado sem catálogo
de conhecimento. Após a instalação, obtém pelo servidor Rails o pacote de que
precisa e recebe por ele as atualizações de conteúdo.

- Rails controla a geração e a publicação de SQLite, mídias e deltas via DuckDB.
- Os comandos de build do `vet-app` produzem o executável sem catálogo, sem
  gerar SQLite e sem depender de acervo ou servidor de conhecimento disponível.
- O app instalado seleciona pelo manifesto uma release compatível com seu
  contrato e idioma, verificando assinatura e hashes antes de ativá-la.
- A seleção não depende de procurar o arquivo mais recente ou consumir staging.
- A primeira obtenção usa snapshot completo e mídias necessárias. O conteúdo
  fica disponível offline após a instalação; sua ausência tem estado explícito.
- Atualizar o conteúdo compatível não exige recompilar o executável e preserva
  as referências e os dados clínicos privados.
- CI, VPS, domínio público e publicação externa ficam para depois da prova local.

## Topologia E Dependências

```text
veterinary-clinic-data/
  knowledge-taxonomies/           classificações compartilhadas
  knowledge/                      objetos oficiais
  knowledge-test/                 objetos de teste
apps/hub-server/                   Rails, worker e pipeline Python/DuckDB
<raiz operacional configurada>/    releases locais prontas, fora do Git
apps/vet-app/                      build local sem conteúdo; obtenção pela API no app
```

A build do app é independente da produção dos conteúdos. O app instalado depende
do artefato publicado para consultar o conhecimento correspondente. Rails e
comandos de build do app operam na mesma máquina, com caminhos explícitos e uma
origem HTTP configurada para testar a obtenção e a atualização dos pacotes.

## Sequência Local

1. **Buildar e instalar o app sem catálogo.** Executar a build local do `vet-app`
   com o servidor indisponível e sem acervo no ambiente de build. Conferir que o
   instalador não inclui dados editoriais do catálogo. Em um perfil novo, iniciar sem rede
   e verificar o estado de pacote ausente, mantendo utilizáveis as funções que
   não dependem dele. A integração segue a
   [fase 08 — consumo no app](../knowledge-server/08-app-consumption.md).

2. **Gerar e publicar o catálogo A.** Operar pela API Rails: capturar uma revisão
   estável das taxonomias com um editorial escolhido, executar DuckDB e
   publicar SQLite e mídias. O ensaio inicial usa `knowledge-test`. Registrar a
   identidade de A, idiomas, versão do schema e hashes. A implementação segue
   as [fases de produção e publicação](../knowledge-server/README.md).

3. **Obter A pelo app e provar o uso offline.** Selecionar o idioma, descobrir A
   pelo manifesto e baixar o snapshot completo com as mídias necessárias pela
   API local. Verificar e ativar o pacote. Consultar o catálogo, renderizar textos
   e mídias e registrar uma referência clínica. Desligar o servidor e reiniciar
   o app para comprovar o uso offline. Exercitar também perda de rede, pacote
   inválido e nova tentativa, sem ativar conteúdo parcial. A evidência precisa
   vir do aplicativo empacotado, além dos testes automatizados.

4. **Publicar B e atualizar o mesmo app.** Alterar conteúdo de teste, produzir e
   publicar B compatível pelo Rails local. O app já instalado consulta essa origem
   HTTP e atualiza A para B sem nova build do executável. Verificar o uso do delta,
   o download somente das mídias necessárias, a recuperação após interrupção e
   a preservação dos dados privados, conforme a
   [fase 09 — atualizações](../knowledge-server/09-incremental-updates.md).

5. **Repetir com o hub empacotado.** Construir sua imagem Docker pelo Kamal e
   executar API e worker em containers locais. Validar o fluxo e a persistência
   ao recriar containers, conforme a
   [fase 10 — ensaio local](../knowledge-server/10-deployment.md).

A atualização A → B deste roteiro é de conhecimento. A atualização do executável
tem sua própria [fase futura de updater](app-distribution/01-tauri-updater.md).

## Aceite E Memória De Execução

Cada fase referenciada executa seu ciclo de especificação, contrato, teste,
implementação mínima e quality gate, conforme o
[Meta-Harness](../../meta-harness-simple.md). Cumprir seus comandos de validação
e a skill `$validate-workspace`; este roteiro não substitui esses gates.

Registrar versão e origem do código do app, identidade do instalador, release A
obtida, release B aplicada, idiomas, hashes, comandos e resultados. O aceite
inclui build independente de conteúdo, estado sem pacote, primeira obtenção pela
API, uso offline após instalar o catálogo, atualização real pelo servidor local
e integridade após falhas. Salvar evidências nos estados do
[servidor de conhecimento](../knowledge-server/state.md) e da
[distribuição do app](app-distribution/state.md), conforme a fase executada.

## Depois Da Validação Local

O GitHub Actions passa a executar os mesmos comandos de build do app, sem incluir
catálogo e sem exigir uma release de conhecimento para gerar o executável.
Os instaladores são enviados ao R2 e oferecidos pelo site, conforme o
[plano de distribuição](app-distribution/README.md).

A VPS recebe a imagem do hub, o acervo sincronizado e o armazenamento persistente
configurados para esse ambiente. O deploy segue o
[ADR de empacotamento](../knowledge-server/adr/002-local-container-packaging.md)
e recebe sua própria validação no destino. CI e VPS podem ser adotadas em momentos
distintos; ambas aproveitam o fluxo já comprovado localmente.
