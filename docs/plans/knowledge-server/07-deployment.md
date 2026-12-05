# H07 — Imagem Rails, Kamal E Ensaio Local Das Duas Imagens

Estado: pendente. Dependências: [H06](06-incremental-updates.md) e P07 aprovadas.
Ler [state](state.md), [contratos](contracts.md) e [ADR 002](adr/002-local-container-packaging.md).

## 1. Especificação

Entregar a imagem Rails e a configuração Kamal; ensaiar localmente produtor,
hub e app antes de contratar VPS. Usar a imagem independente do produtor
entregue em P07. Não depende de domínio, SSH remoto, registry público ou CI.

## 2. Contrato/Schema

Fixar Docker/Buildx e Kamal, base por digest, locks e arquitetura de CPU. Contexto
do hub contém Rails e kit declarativo fixado; exclui acervo, Python/DuckDB,
pipeline, bancos, artefatos operacionais, restante do monorepo e segredos.
Dependências são preparadas com autorização; runtime não instala nem busca código.

Definir Dockerfile, `.dockerignore`, `config/deploy.yml` e destino local.
Kamal constrói a imagem Rails; web e worker a executam em containers distintos.
O produtor tem sua própria imagem e execução finita, iniciada pelo operador.
Duas imagens de aplicação podem ter três containers simultâneos; não inferir
imagens diferentes a partir de papéis Kamal ou montar Docker socket no Rails.

Fechar mounts/permissões: produtor lê fonte, escreve workspace/outbox; hub lê
somente a outbox pronta como inbox e escreve bancos/fila/objetos/releases próprios.
Recriar containers conserva estado. Recebimento copia/fecha os bytes do hub;
limpar saídas do produtor não remove publicações. Segredos entram em execução.
Limitar CPU/RSS/disco, logs e tempo a partir das medições. HTTP somente em loopback.

## 3. Teste

Construir imagem Rails com Kamal local; inspecionar imagens e iniciar web/worker
pelos digests produzidos. Conferir parâmetros contra a configuração Kamal
resolvida. Executar produtor real com fonte externa e rede desabilitada, sem
montar código. Gerar A/B/C e percorrer recebimento → publicação → app → update.

Repetir as provas H05/H06 no app empacotado. Conferir ausência de catálogo no
executável, primeira obtenção, offline, mídia, templates e bancos privados.
Provar publicação/consulta de A durante geração de B, limites e encerramento
do gerador sem interromper o hub. Após receber, remover sua inbox temporária
e provar que os arquivos registrados continuam acessíveis.

Enfileirar recebimento com worker parado, recriar containers e executar depois.
Interromper geração/recebimento/publicação, conferindo disponibilidade somente
de conjuntos completos. Conferir que o hub não acessa autoria ou runtime Python.
Docker ausente, imagens não construídas ou fluxo simulado não dão aceite.

## 4. Implementação Mínima

Adicionar empacotamento/Kamal e teste integrado usando as ferramentas existentes.
Documentar os comandos locais de geração, recebimento, publicação, logs e
recriação; a inicialização não recria bancos persistentes. Limpar apenas os
containers/volumes/fixtures temporários do ensaio.

Preparar procedimento futuro para mesma VPS: implantar hub via Kamal e executar
imagem do produtor como tarefa com mounts/limites definidos. Deploy remoto,
registry, domínio/HTTPS, sincronização de nuvem e agendamento recebem destinos,
autorizações e validações próprios quando solicitados.

## 5. Quality Gate

Com a imagem do produtor P07 preparada, em `apps/hub-server`:

```sh
mise exec -- bundle exec kamal config -d local
mise exec -- bundle exec kamal build dev -d local
mise exec -- bin/rails test test/integration/deployment_test.rb
```

O teste exige ambas as imagens por digest, containers reais e fluxo completo.
Registrar versões, arquitetura, digests, mounts, resultados e limites da prova
local. Não afirmar deploy remoto validado. Completar os
[gates comuns](contracts.md#disciplina-e-gates-comuns).
