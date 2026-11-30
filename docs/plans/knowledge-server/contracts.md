# Contratos E Arquitetura Do Servidor De Conhecimento

Regras comuns a todas as fases do [plano](README.md).

## Invariantes E Fronteiras

1. **A primeira implementação é a API Rails.** Toda operação de validação,
   captura, build e publicação nasce no servidor, inclusive na máquina do autor.
   Active Job e uma fila persistente executam o trabalho fora da requisição HTTP.
2. O acervo completo está em `veterinary-clinic-data/knowledge`, fora do Git:
   JSON, Markdown, padrões editoriais e mídias. A nuvem materializa a pasta na
   máquina do servidor antes da captura; o servidor processa uma revisão estável.
3. DuckDB é uma ferramenta interna do worker. Rails controla configuração,
   execuções, erros e releases. Há um único fluxo operacional pela API, sem
   ferramenta de geração independente para o operador administrar.
4. O produto entregue é um SQLite comum por idioma com todos os catálogos e
   textos, mais arquivos de mídia imutáveis por hash. O app consome esse pacote,
   sem DuckDB e sem gerar o banco público a partir de fontes editoriais. O build
   do app não inclui conhecimento nem depende do hub; após a instalação, o app
   obtém a release compatível para o idioma escolhido e passa a usá-la offline.
5. IDs persistem entre versões e idiomas. Referências guardadas no banco privado
   continuam válidas; atualizar conteúdo não reescreve fatos clínicos.
6. Atualização incremental é obrigatória: deltas para bases compatíveis e somente
   mídias ausentes. Instalação e troca de versão são atômicas e recuperáveis.
7. O hub oferta conteúdos adicionais. Prontuários, sincronização privada, billing
   e o servidor de dados sensíveis pertencem a outro escopo.
8. A CI futura do `vet-app` permanece neste repositório: GitHub Actions gera os
   executáveis, Cloudflare R2 os armazena e o site oferece os downloads. Esse
   fluxo não passa pelo hub e não condiciona a execução deste plano.
9. O hub possui imagem Docker e configuração Kamal próprias, mantidas no monorepo.
   Construção e ensaio em containers locais fazem parte da entrega, antes de
   contratar uma VPS. A implantação remota futura não condiciona o aceite local.

## Topologia E Dependências

```text
apps/hub-server/
  Dockerfile                       imagem de execução do hub, incluindo o pipeline
  .dockerignore                    exclusões do contexto de build
  app/controllers/                 API administrativa e distribuição pública
  app/models/                      execuções, revisões de fonte e releases
  app/jobs/                        Active Job; fila e recuperação pelo Rails
  app/services/knowledge/          captura, validação, build e publicação
  config/                          ambiente, banco, fila e raízes de arquivos
    deploy.yml                     configuração comum do Kamal
    deploy.local.yml               destino de configuração/build para ensaio local
  db/                              schemas canônicos do hub e da fila
  contracts/                       contratos declarativos e DDL dos catálogos
  pipeline/                        componente interno Python/DuckDB, SQL e testes
  test/                            testes Rails e integração do fluxo completo
../veterinary-clinic-data/knowledge/ fonte editorial sincronizada, somente leitura no build
<raiz operacional configurada>/     snapshots, staging, artefatos e logs; fora do Git
packages/engine/src/knowledge/      instalação e atualização no cliente
packages/engine/src/storage/        consulta somente leitura do catálogo instalado
packages/core-local/                queries do app
packages/app-services/              coordenação do consumo e idioma
```

Setas significam **depende de**:

```mermaid
flowchart TD
    API[Controllers Rails] --> JOB[Active Job]
    API --> MODEL[Modelos operacionais Active Record]
    JOB --> SERVICE[Serviços de conhecimento Rails]
    SERVICE --> MODEL
    SERVICE --> PROC[Processo interno Python e DuckDB]
    SERVICE --> CONTRACT[Contratos declarativos]
    PROC --> CONTRACT
    APP[App e serviços locais] --> ENGINE[Engine de conhecimento e storage]
    ENGINE --> ARTIFACT[Contrato dos artefatos publicados]
    CONTRACT --> ARTIFACT
```

O processo interno recebe parâmetros fechados do worker e devolve arquivos e
relatório. Não possui API, fila, publicação ou configuração operacional própria.
Seus testes podem executá-lo isoladamente; o aceite de um build exige API, fila
e worker reais. Rails não importa packages TypeScript ou o engine; o cliente
não importa código Ruby/Python. Contratos compartilhados são dados declarativos.

## Contratos Comuns

### Execuções E API

Configuração do servidor identifica a raiz do acervo e uma raiz operacional
distinta. Requisições não fornecem caminhos arbitrários, comandos ou URLs de
fontes. A administração usa credencial do operador fora do Git e dos logs. A API
começa em localhost; distribuição remota recebe configuração explícita.

| Recurso planejado | Responsabilidade | Fase |
| --- | --- | --- |
| `GET /up` e `GET /admin/status` | Saúde e estado operacional autenticado | 01 |
| `POST /admin/source-revisions` | Enfileirar captura e validação da fonte configurada | 02 |
| `GET /admin/runs/:id` | Consultar estado e resultado da execução | 02 |
| `POST /admin/builds` | Enfileirar build de uma revisão validada, para locales explícitos | 03 |
| `GET /admin/releases/:id` | Inspecionar resultado sem torná-lo público | 03 |
| `POST /admin/publications` | Promover release validada para um canal | 07 |
| `GET /knowledge/manifest` | Descobrir conteúdo compatível com idioma e capacidades do app | 07 |
| `GET /knowledge/artifacts/:id` | Obter exclusivamente artefatos publicados | 07 |

Cada fase fecha payloads, limites e códigos de erro antes de implementar suas
rotas. Criações assíncronas retornam `202` e identidade consultável. A chave de
idempotência pertence à operação e ao payload: repetição não duplica trabalho;
mesma chave com payload diferente é conflito. Não aceitar campos desconhecidos.

Os modelos registram estado de negócio, proveniência e artefatos; Solid Queue
mantém despacho, tentativas e workers. Não criar um segundo agendador. Distinguir
enfileiramento, execução, validação e publicação. Uma execução interrompida não
se torna bem-sucedida por existir um arquivo no disco. Fixar a consistência entre
registro operacional e fila, inclusive falha ao enfileirar, antes de aceitar jobs.

### Fonte, Identidades E Pacotes

O acervo externo atualizado é a base de autoria; sua organização pode mudar.
Preservar entidades, relações, documentos, traduções, seções e semântica. A fase
02 define JSON tipado, documentos Markdown e referências relativas a mídias,
confrontando o acervo com os consumidores reais do app. A fase 05 completa a
reorganização. Não usar tamanho de fixtures ou ausência de mídia no Git como
limite do modelo: o alvo inclui acervos de gigabytes.

O conjunto inicial de idiomas é `pt-BR`, `pt-PT`, `gn-PY`, `en-US`, `es-ES` e
`fr-FR`. Cada idioma anunciado precisa estar completo; sem fallback silencioso.
O app é distribuído sem catálogo. A primeira obtenção seleciona uma release pelo
manifesto e baixa o snapshot e as mídias necessários; o uso offline do conhecimento
começa após sua validação e ativação. Enquanto o pacote estiver ausente, o app
expõe esse estado e mantém utilizáveis as funções que não dependem dele.

IDs não derivam de nome, tradução, posição, pasta ou hash de conteúdo. Entidades
inativas preservam identidade e informação suficiente para referências históricas.

O SQLite possui DDL explícito, tabelas por domínio, PKs não nulas, FKs, CHECKs,
unicidade e índices das queries reais. JSON não substitui relações pesquisáveis.
Documentos e descritores de mídia ficam nesse banco; os bytes são objetos externos
compartilhados por SHA-256. Não existe um segundo banco público só de mídias.

Separar versão do schema, versão do formato de distribuição, identidade do
conteúdo por idioma e identidade da release. `sourceDigest` identifica uma revisão
de dados; o commit identifica o código. O hash físico fica no descritor externo,
calculado após fechar o arquivo, nunca dentro do próprio banco. Datas e números
de publicação não forçam regravar catálogos cujo conteúdo permanece igual.

O banco privado guarda referências lógicas aos IDs públicos. A dose administrada
e os demais fatos do atendimento permanecem privados. Não criar FKs entre arquivos
nem migrar dados privados para ajustar identidades sem solicitação específica.

### Empacotamento E Operação Local

A [fase 10](10-deployment.md) entrega uma imagem exclusiva de `apps/hub-server`,
com contratos e pipeline internos, executada por API e worker em containers
distintos no mesmo host. O ensaio usa a imagem de execução sem montar código do
monorepo. O Dockerfile define seu conteúdo e Kamal coordena construção e deploy.

Acervo sincronizado, bancos operacionais/fila, snapshots e pacotes publicados
permanecem fora da imagem, em armazenamento persistente; o acervo é montado como
somente leitura. Segredos são fornecidos em execução. Trocar a imagem preserva
os dados. A validação local não exige VPS, domínio público ou publicação em registry;
o destino remoto é configurado e validado quando sua implantação for solicitada.
Ver [ADR 002](adr/002-local-container-packaging.md).

### Restrições De Implementação

- Sem migrations, backfills, importadores de versões anteriores ou caminhos de
  compatibilidade. Manter o schema canônico de bancos novos, inclusive no Rails;
  geradores não devem acrescentar migrations por convenção.
- Sem job síncrono na requisição, fila apenas em memória na operação local,
  interpolação em shell ou cópia do acervo para Active Record.
- Sem geração operacional paralela por script pnpm/Python e sem serviço HTTP
  separado para DuckDB. O worker é o responsável pelo processo e por seu término.
- Sem inferência de schema público, parser Markdown ou criptografia próprios,
  tipos livres, `any`, supressões de lint ou testes ignorados para obter aprovação.
- Sem acervo real, mídia editorial, bancos gerados ou segredos no Git; sem ler
  uma pasta sincronizada mutável depois de validar o snapshot.
- Sem geração de catálogos no build/runtime do cliente após sua integração.
  O estado final usa exclusivamente o pacote publicado.

## Disciplina E Gates Comuns

Seguir o [Meta-Harness](../../meta-harness-simple.md) e o
[AGENTS.md](../../../AGENTS.md). Cada arquivo de fase tem seu próprio ciclo de
especificação, contrato, testes, implementação mínima e gate. Ler o índice,
o state, estes contratos e o arquivo da fase atual; não carregar outros planos como dependência.

Todos os caminhos de testes, rotas e comandos novos indicados nas fases são
entregas planejadas. Não existem por terem sido escritos aqui. A fase correspondente cria
os testes e prova que eles foram descobertos e executados; zero testes, casos
obrigatórios ignorados ou doubles substituindo toda a integração não dão aceite.
Não criar um framework de testes próprio.

Os gates Rails usam o diretório `apps/hub-server`. As checagens comuns de Bundler,
schema canônico, suíte Rails completa, Zeitwerk, Solid Queue e RuboCop fazem parte
da skill geral, com raízes e bancos temporários. O gate específico da fase prova
seus critérios próprios; a skill confere também os demais testes implementados.

Desde a fase 03, alterações no componente Python também exigem, nesse diretório:

```sh
pipeline/.venv/bin/ruff check pipeline
pipeline/.venv/bin/mypy --strict pipeline/src
```

Depois executar a skill
[$validate-workspace](../../../.agents/skills/validate-workspace/SKILL.md) e
registrar todos os resultados em state. Esse gate geral não substitui os testes
específicos de cada fase. Dependências, instalações e correções seguem os checkpoints
aplicáveis. As versões são fixadas e declaradas antes da implementação que as usa;
ambiguidade estrutural não autoriza inventar uma alternativa silenciosa.
