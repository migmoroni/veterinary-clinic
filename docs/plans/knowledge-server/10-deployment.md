# Fase 10 — Imagem Docker, Kamal E Ensaio Local

Estado: pendente. Dependência: [fase 09](09-incremental-updates.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Entregar uma imagem Docker do hub e sua configuração Kamal, construídas e
validadas na máquina do autor antes de contratar uma VPS. A imagem contém Rails,
contratos, pacote `vet-knowledge`, pipeline Python/DuckDB e dependências de execução; API e worker usam
a mesma imagem em containers distintos. O código permanece no monorepo.

Esta fase termina com o empacotamento e o ensaio local aprovados. A VPS fica para
uma implantação futura, sem bloquear o aceite. Não inclui CI dos executáveis,
R2 do app ou integração do site. A decisão está no
[ADR 002](adr/002-local-container-packaging.md).

## 2. Contrato/Schema

Fixar versões de Docker/Buildx e Kamal, imagens base por digest, lockfiles e
arquitetura de CPU ensaiada. A unidade de build é `apps/hub-server`: declarar
explicitamente contexto, Dockerfile e exclusões para não incorporar o restante
do monorepo, acervo, bancos, artefatos operacionais ou segredos. A preparação do
contexto materializa somente os wheels verificados pelo lock, em área ignorada
pelo Git. O build da imagem recebe esses arquivos locais sem acessar o checkout
dos dados; pacote ausente ou hash divergente impede o build. O runtime contém
o motor instalado e seus contratos, e não depende de
checkout Git, código montado do host ou instalação de gems/pacotes ao iniciar.

Definir `Dockerfile`, `.dockerignore`, `config/deploy.yml` e o destino
`config/deploy.local.yml`. O Dockerfile produz a imagem de execução; Kamal
coordena build e deploy. O destino local resolve configurações com credenciais
de teste e permite construir no armazenamento local do Docker, sem publicar
em registry ou conectar a uma VPS. Usar o mesmo alvo de imagem de produção;
`kamal build dev` indica a origem no checkout, não outro runtime da aplicação.
[Configuração](https://kamal-deploy.org/docs/configuration/overview/),
[builder](https://kamal-deploy.org/docs/configuration/builders/) e
[build local](https://kamal-deploy.org/docs/commands/build/).

Fechar comandos, ambiente e permissões dos papéis web e worker, incluindo
`bin/jobs`, healthcheck e parada do processo DuckDB. Executar ambos no mesmo host,
com armazenamento local persistente compartilhado para bancos operacionais e
fila, snapshots, staging e artefatos. Montar a raiz sincronizada com `knowledge-taxonomies` e o editorial
selecionado como somente leitura e fornecer segredos em execução. Atualizar a imagem preserva esses
dados; a inicialização de bancos novos usa os schemas canônicos, sem migrations.

Definir limites de recursos a partir das medições, rotação de logs, retenção e
recuperação após interrupção. No ensaio, expor HTTP somente em loopback. A
configuração remota futura define domínio, HTTPS, acesso administrativo, SSH e
registry quando o destino for escolhido; esses dados não são pré-requisitos locais.

## 3. Teste

Em diretórios e volumes temporários, validar a configuração Kamal e construir a
imagem pelo destino local. Inspecionar seu conteúdo e iniciar containers reais
de API e worker pela identidade imutável dessa imagem, sem montar código do
checkout. O teste deve conferir comandos, ambiente e mounts contra a configuração
resolvida do Kamal, para que o ensaio não valide outra topologia.

Inicializar bancos novos, materializar `knowledge-test` e
`knowledge-taxonomies` em outra localização e
percorrer captura → build DuckDB → SQLite/mídias → publicação → consumo e atualização
no app. Reaproveitar as provas das fases 08/09 apontadas para a API empacotada.
Comprovar healthcheck, autorização, integridade, idiomas e proveniência. Conferir
versão/hash do motor e seu digest normativo contra a entrega; as regras não podem
ser carregadas da fonte montada nem de um checkout do host.

Enfileirar trabalho com worker parado, recriar os containers preservando volumes
e comprovar execução posterior, acesso às releases e preservação dos registros.
Interromper um build e provar recuperação sem promover release parcial. Conferir
que o acervo permanece inalterado e que runtime e imagem não dependem dos caminhos
da máquina do autor. Docker indisponível ou integração ignorada não dão aceite.

## 4. Implementação Mínima

Adicionar os arquivos de empacotamento, configuração Kamal e teste de integração
usando o runner Rails e o Docker real, sem criar outro framework ou pipeline.
Documentar os comandos para construir, iniciar/parar API e worker, consultar logs,
configurar mounts/segredos e recriar containers preservando dados na máquina local.
O entrypoint não apaga nem recria bancos existentes a cada inicialização.

Registrar origem do código, versões, arquitetura e identidade da imagem testada.
Imagem de checkout com alterações locais é evidência de ensaio; uma publicação
futura identifica o commit e a imagem entregues. Mudança da arquitetura de CPU
exige novo build e ensaio, sem presumir que uma imagem serve para qualquer VPS.

Preparar o procedimento de deploy futuro: Kamal publica a imagem em registry e
a VPS a obtém para executar web/worker, com seus dados persistentes e acervo
configurados. Executar essa implantação somente quando o destino for definido
e o usuário a solicitar; não criar recursos de nuvem nesta fase.

## 5. Quality Gate

Em `apps/hub-server`, com o destino local e credenciais sintéticas preparados:

```sh
bundle exec kamal config -d local
bundle exec kamal build dev -d local
bin/rails test test/integration/deployment_test.rb
```

O teste identifica a imagem gerada pelo comando anterior e falha se ela estiver
ausente; exige containers reais e o fluxo completo descrito acima. Apenas renderizar
YAML, construir a imagem ou responder ao healthcheck não conclui a fase. Limpar
somente recursos temporários criados pelo próprio ensaio.

Completar os gates comuns e a skill. Registrar comandos, identidade da imagem,
resultados e limites da prova local. Estes gates validam configuração/build Kamal
e execução em containers; não comprovam deploy via SSH, registry remoto ou HTTPS
público. A implantação real recebe validação própria quando for solicitada e não
é condição para concluir esta fase.
