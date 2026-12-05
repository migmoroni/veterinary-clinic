# Contratos Comuns Do Servidor De Conhecimento

## Invariantes E Fronteiras

1. A fonte de autoria é o contrato do repositório `veterinary-clinic-data`.
   A composição combina `knowledge-taxonomies/` com um editorial escolhido.
   O pacote Python `vet-knowledge`, mantido nos dados, é o motor único de
   validação da fonte, executado pela autoria e pelo worker Rails.
2. O Rails controla API, persistência operacional, Active Job, Solid Queue,
   captura imutável, processo DuckDB, fechamento e publicação dos artefatos.
3. DuckDB lê os `_entity.json` originais do snapshot com tipos explícitos.
   SQL projeta as relações; `sqlite3` cria o DDL público e insere em lotes.
4. Cada pacote de idioma reúne os domínios selecionados em um SQLite de consumo.
   Documentos e descritores pertencem a esse banco; bytes de mídia são externos.
5. A autoria aceita dados incompletos. A publicação exige seleção fechada,
   dependências válidas e conteúdo suficiente no idioma solicitado.
6. A identidade é o ID declarado. Pastas, nomes, ranks, tradução e hashes não
   geram IDs. Taxonomias têm conteúdo próprio e permanecem referenciáveis.
7. O app obtém conteúdo após instalar; seu build independe da fonte e do hub.
   O banco privado conserva fatos clínicos e referências lógicas ao catálogo.
8. Operação local e ensaio Docker/Kamal precedem VPS e CI do executável.

O [Meta-Harness](../../meta-harness-simple.md) e o [AGENTS.md](../../../AGENTS.md)
regem execução, validações e pedidos de dependências. A entrega não inclui
servidor de prontuários, billing, CMS nem sincronização da pasta de nuvem.

## Topologia E Dependências

```text
veterinary-clinic-data/
  src/vet_knowledge/                 motor e contratos canônicos empacotados
  knowledge-taxonomies/              classificações compartilhadas
  knowledge/                         objetos oficiais
  knowledge-test/                    objetos de teste
apps/hub-server/
  app/controllers/                   administração e distribuição HTTP
  app/models/                        execuções, revisões, releases e fila
  app/jobs/                          captura, build e publicação
  app/services/knowledge/             segurança, validação e coordenação
  contracts/                         API, revisão, release e DDL público
  pipeline/                          validador instalado, Python/DuckDB, SQL e testes
  test/                              conformidade e integração Rails
<raiz operacional externa>/          snapshots, staging, objetos e releases
packages/engine/src/knowledge/        obtenção, instalação e atualização no app
packages/engine/src/storage/          leitura do catálogo instalado
packages/core-local/                 queries locais
packages/app-services/               coordenação e estados do app
```

Setas significam depende de:

```mermaid
flowchart TD
    DATA[Contrato canônico dos dados] --> STANDARD[Padrões de cada domínio]
    BUNDLE[Pacote vet-knowledge e seus contratos] --> DATA
    API[Controllers Rails] --> JOB[Active Job e Solid Queue]
    API --> MODEL[Modelos operacionais]
    JOB --> SERVICE[Serviços Rails]
    SERVICE --> MODEL
    SERVICE --> BUNDLE
    SERVICE --> PROC[Processo Python e DuckDB]
    PROC --> BUNDLE
    PROC --> CATALOG[Contrato SQLite e artefatos]
    AUTHOR[Autoria e ferramentas dos dados] --> BUNDLE
    APP[Serviços e componentes do app] --> ENGINE[Engine e storage]
    ENGINE --> CATALOG
```

A dependência do produtor no motor e nos contratos é fixada na preparação do
ambiente e incluída no build da imagem. O runtime usa o pacote instalado, sem
importar um checkout irmão ou executar ferramentas da pasta sincronizada. A fonte
montada contém somente os dados necessários. Rails não importa packages TypeScript; o app não
recebe Ruby, Python ou DuckDB. Active Record não se torna outra fonte de autoria.

## Fonte Canônica E Conformidade

Referência de entrada:
[knowledge-source-contract.md](../../../../veterinary-clinic-data/docs/knowledge-source-contract.md).
O registro e schemas ficam em
[contracts/knowledge](../../../../veterinary-clinic-data/src/vet_knowledge/contracts/knowledge/).
O [motor entregue](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/validation-03.md)
contém código, schemas e refs locais no wheel `vet-knowledge 0.1.0`. O
[lock do hub](../../../apps/hub-server/pipeline/validator.lock.json) fixa versão,
commit, SHA-256 do artefato, `validationContractDigest`, protocolo e dependências,
com [aceite na fase 02](validation-02.md).
A imagem do hub contém o pacote instalado; não mantém cópias manuais das regras
ou schemas de autoria. Os caminhos canônicos da origem ficam em `src/vet_knowledge/`.

A matriz inclui os 13 perfis vigentes, campos, referências globais e IDs locais.
`life.entry` aponta por `classification: {id, profile}` a qualquer rank científico
ou ao nível descritivo `life.breed-classification`. `parentEntryId` é uma relação
editorial opcional. MeSH é compartilhado entre substance e conditions; ChEBI e
conceitos regulatórios mantêm suas relações próprias. Clinical fornece templates.

O pacote valida JSON Schema 2020-12, regras dos domínios, referências, seleção,
idiomas, Markdown e mídia autorais. A invocação supervisionada preserva diagnósticos
com código, arquivo relativo, JSON Pointer, linha/coluna e ID relacionado quando
aplicáveis. As provas usam os mesmos casos de conformidade da autoria, sem
reimplementar regras em Ruby ou impor publicação ao rascunho.

JSONSchemer valida os contratos HTTP e operacionais do Rails. O hub mantém
segurança da captura, supervisão e controles sobre os artefatos gerados. SQL e
drivers nativos verificam projeção, DDL, FKs, hashes e integridade do SQLite.
O renderer protege sua saída; a validade editorial da fonte pertence ao pacote.
Essas responsabilidades não formam outro motor de validação autoral.

O registro de implementação do pacote é distinto do fingerprint de entrega dos
dados e do digest da revisão. Aquele fingerprint inclui provas e dados auxiliares;
não serve como identidade isolada do motor. Editar conteúdo não exige rebuild do
pacote. Corrigir regra exige nova versão, mesmo quando o schema não muda.

O registro de seções de `knowledge-taxonomies/_standards/sections.json` pertence
à revisão capturada. Não fixar o seu conteúdo como lista manual do servidor.
Resumos, páginas taxonômicas, licenças, fontes e edições atravessam o pacote.

## Configuração, API E Captura

- `HUB_SOURCE_ROOT` identifica a pasta que contém as raízes de autoria.
  `HUB_STATE_ROOT` é externa, gravável e disjunta, inclusive por ancestralidade.
- A captura escolhe `knowledge` ou `knowledge-test` por enumeração fechada.
  A requisição não informa caminho, comando ou URL. O outro editorial e pastas
  como `.git`, `backups` e `nao-usar` não participam da descoberta.
- O inventário de caminhos, tamanhos e SHA-256 é produzido pela captura Rails.
  O autor não mantém `source.json`, JSONL, CSV nem listas manuais de arquivos.
- O snapshot conserva as duas raízes, os arquivos originais e o registro de
  seções. O worker compara inventário/bytes antes e depois; falha diante de
  alteração observada. A estabilização da sincronização precede a captura.
- Caminhos e descritores seguros, `NOFOLLOW`, limites, recusa de symlinks,
  placeholders, arquivos especiais e traversal continuam obrigatórios.
- A revisão registra o contrato fixado, o editorial, inventário e digest.
  A captura finaliza atomicamente antes de disponibilizar uma revisão para build.
- Revisão/build registram a identidade do motor e de seu contrato. O worker
  confere a instalação esperada antes de validar; divergência falha sem buscar
  outra versão ou executar código da fonte.
- A idempotência vincula operação, chave e payload. Criação e enqueue usam uma
  transação com Solid Queue persistente; falha não retorna sucesso.

| Recurso | Responsabilidade | Fase |
| --- | --- | --- |
| `GET /up`, `GET /admin/status` | Saúde e status administrativo | 01 |
| `POST /admin/source-revisions`, `GET /admin/runs/:id` | Captura composta e resultado | 03 |
| `POST /admin/builds`, `GET /admin/releases/:id` | Build com seleção e locales explícitos | 03 |
| `POST /admin/publications` | Promoção de uma release pronta | 07 |
| `GET /knowledge/manifest` | Compatibilidade, idioma e atualização disponível | 07 |
| `GET /knowledge/artifacts/:id` | Bytes imutáveis publicados | 07 |

A fase 02 fecha os payloads antes da ativação conjunta na fase 03. A seleção
informa todos os IDs ou um conjunto explícito cujo fechamento de dependências
é verificado e registrado. Rascunhos não são descartados silenciosamente.
A administração usa Bearer e `no-store`; segredos e caminhos absolutos não
aparecem nos relatórios públicos. Processos web e worker são separados.

## SQLite, Identidades E Precisão

O DDL tem versão própria, tabelas `STRICT`, PKs não nulas, FKs, checks,
unicidade e índices das consultas reais. O [contrato aprovado](sqlite-contract.md)
fecha o modelo com a matriz perfil → campo → relação → tabela/coluna → consulta
do consumidor e o DDL de versão 2, ativados no produtor na fase 03.
Uma base global de identidades pode unir os perfis; dados e relações pesquisáveis
têm projeção explícita. JSON não serve como substituto universal dessas tabelas.

IDs locais de documentos, recursos, fontes, componentes, apresentações, autorizações
e etapas são qualificados pelo proprietário. Ordem de arrays com semântica,
como as etapas de clinical, é preservada. Não concatenar IDs para inventar
identidades globais. Características e classificações não são inferidas da pasta.

Ausência de fato mantém seu significado; não gerar zero, vazio, traduções ou
relacionamentos para completar um registro. O contrato define coeficiente e
expoente decimais exatos, limites numéricos e comparação com a fonte; conversão silenciosa
para DOUBLE/REAL não dá aceite. Unicode, null, intervalos e unidades são testados.

O pacote contém somente o locale solicitado. Conteúdo neutro e relações são
preservados. O digest lógico inclui schema e conteúdo em ordem canônica, com
representação numérica fechada. Proveniência global da fonte, commit, horário,
caminhos de máquina e identidade da release ficam no relatório externo. Editar
somente uma tradução não muda a identidade dos demais idiomas.

Captura, build, formato de distribuição e publicação possuem identidades/versões
separadas. O hash físico é calculado após fechar o arquivo e fica no descritor
externo. Rails reabre o SQLite com seu driver nativo para conferir DDL,
metadados, integridade, FKs e digest, além das verificações do produtor Python.

## Documentos E Mídias

Um documento é identificado pelo proprietário, ID local e locale. O Markdown
original, seções, referências e conteúdo preparado para exibição pertencem ao
mesmo catálogo, inclusive quando o proprietário é uma classificação.

Recursos têm identidade editorial distinta do hash de bytes; variantes mantêm
locale, MIME, natureza, uso, direitos e textos alternativos. Caminhos autorais
ficam na revisão e no relatório; descritores públicos apontam aos objetos por hash.
Objetos são copiados em fluxo, conferidos e compartilhados por SHA-256 entre
idiomas e releases. Não há base64 no JSON nem binários agregados em memória.
Uma mudança de mídia não força retransmitir objetos iguais.

A validação autoral de formatos, links `entity:`, `source:`, âncoras de seção e
caminhos relativos de mídia é do motor. HTML autoral é texto literal, conforme
o contrato da fonte; não executa embeds. A renderização preserva essa semântica
e verifica a segurança da saída produzida. Preservar fontes, licenças, atribuições
e edições declaradas; validar integridade técnica não certifica os fatos clínicos
do acervo de teste. DuckDB não interpreta Markdown nem transcodifica mídia.

## Referências Privadas E Templates

O banco privado armazena IDs públicos como referências lógicas, sem FK entre
arquivos. Quando um pacote retira uma entidade, o histórico conserva o ID e os
fatos registrados. A consulta sinaliza conteúdo indisponível e não substitui a
entidade por outra. Definir apresentação e restrições de novas ações na fase 08.

Clinical é molde: ao aplicar um protocolo, o app cria estrutura, IDs, etapas e
períodos próprios. Editar/atualizar/retirar o template não modifica instâncias.
Atualização de conteúdo não escreve nos bancos privados. A fase 08 audita os
IDs efetivamente usados pelos consumidores e os DDLs canônicos necessários;
conversão de bancos existentes ou de referências depende de solicitação explícita.
Ver [ADR 004](adr/004-catalog-and-private-references.md).

## Recursos, Segurança E Restrições

A fonte tem limites de 100 mil entidades, 500 mil entradas, manifesto de 2 MiB,
Markdown de 4 MiB e mídia de 8 GiB por arquivo, conforme o contrato dos dados.
A fase 05 mede o produtor completo com DuckDB limitado a 512 MiB e RSS agregado
worker/filho de até 1 GiB; web é medido separadamente. Spill, staging, discos,
saída e tempo têm orçamento prévio. Medir apenas a prova dos dados não aprova o servidor.

- Sem migrations, backfills, conversores, aliases de contrato ou leitura dupla.
- Sem JSONL/CSV ou outra árvore editorial como etapa intermediária. Tabelas
  temporárias internas do DuckDB e índices técnicos limitados são permitidos.
- Sem parser Markdown, criptografia ou framework de validação próprios; sem
  `any`, supressões, testes ignorados ou budgets alterados para mascarar falhas.
- Sem fila em memória, job síncrono HTTP, shell interpolado, acervo em Active
  Record ou processo Python com administração operacional própria.
- Sem leitura da fonte sincronizada após fechar a revisão; sem conteúdo real,
  bancos gerados, mídias editoriais ou segredos no Git do monorepo.
- Sem geração no app após integrar o pacote, nem conteúdo inicial embarcado.
- Sem instalação, download ou atualização de dependências sem o checkpoint devido.
- Sem motor autoral paralelo em Ruby/SQL, imports do checkout de dados em runtime,
  `PYTHONPATH` para carregar regras ou instalação editable no ambiente operacional.

## Disciplina E Gates Comuns

Cada fase valida seus contratos antes de escrever lógica. Ao ativar um contrato,
adaptar todos os consumidores e fixtures envolvidos e remover as partes substituídas.
A entrega do pacote nos dados precede a fase 02. O teste de instalação usa
artefatos locais verificados e ambiente preparado após o checkpoint; nenhum gate
instala dependências automaticamente. A fase 03 ativa captura e build em conjunto;
contratos ainda não integrados não são anunciados como capacidade operacional.
A fase 04 completa o aceite editorial
antes da publicação. O state não herda aprovação de testes de outro contrato.

Testes Rails usam fonte/estado vazios temporários, segredos efêmeros e processos
reais quando verificam fila, captura, build ou HTTP. O acervo real é somente
leitura e complementa fixtures, sem usar o banco operacional do autor.
Zero testes, casos obrigatórios ignorados ou doubles de toda a integração falham.

Em mudanças Python, executar em `apps/hub-server`:

```sh
pipeline/.venv/bin/ruff check pipeline
pipeline/.venv/bin/ruff format --check pipeline
pipeline/.venv/bin/ruff check --config pipeline/pyproject.toml script/prepare_validator_artifacts.py
pipeline/.venv/bin/ruff format --check --config pipeline/pyproject.toml script/prepare_validator_artifacts.py
pipeline/.venv/bin/mypy --strict pipeline/src script/prepare_validator_artifacts.py
pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'
```

Concluir implementações com a
[skill validate-workspace](../../../.agents/skills/validate-workspace/SKILL.md)
e registrar os resultados específicos e gerais. A skill não instala ferramentas
automaticamente. Corrigir causas de falha dentro da autorização vigente;
necessidade de dependência ou ambiguidade estrutural exige o checkpoint aplicável.
