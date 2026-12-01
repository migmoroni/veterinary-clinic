# Contratos De Conhecimento

JSON Schema 2020-12 fecha os campos de autoria e da API. O validador selecionado
é [`json_schemer` 2.5.0](https://github.com/davishmcclurg/json_schemer).
O parser `json` do Ruby recusa chaves duplicadas com `allow_duplicate_key: false`;
não existe parser ou validador estrutural próprio. Referências entre schemas são
resolvidas somente a partir destes arquivos, sem acesso à rede. Expressões usam
o resolver ECMA da biblioteca, inclusive as âncoras e classes de whitespace.

| Arquivo | Contrato |
| --- | --- |
| [authoring.schema.json](authoring.schema.json) | Registros tipados de cada domínio e suas relações |
| [source.schema.json](source.schema.json) | Inventário fechado da fonte: versão, idiomas, caminhos, tamanhos e SHA-256 |
| [capture-request.schema.json](capture-request.schema.json) | Parâmetro da captura pela API |
| [run.schema.json](run.schema.json) | Estado consultável da execução |
| [error.schema.json](error.schema.json) | Erros controlados das requisições administrativas |
| [revision.schema.json](revision.schema.json) | Identidade e resumo da revisão imutável |
| [build-request.schema.json](build-request.schema.json) | Revisão e idiomas explícitos do build |
| [pipeline-request.schema.json](pipeline-request.schema.json) | Entrada fechada do processo interno e limites de recursos |
| [pipeline-result.schema.json](pipeline-result.schema.json) | Resultado ou erro controlado do processo interno |
| [build-report.schema.json](build-report.schema.json) | Proveniência, versões e descritores dos arquivos gerados |
| [release.schema.json](release.schema.json) | Metadados administrativos de uma release validada |
| [editorial.schema.json](editorial.schema.json) | Dados editoriais JSONL privados e seu índice selado |
| [media-manifest.schema.json](media-manifest.schema.json) | Inventário dos objetos de mídia e descritor do manifesto |
| [editorial.md](editorial.md) | Perfil Markdown, links, formatos, identidades e fechamento de mídia |
| [catalog.sql](catalog.sql) | DDL canônico do SQLite público, um arquivo por idioma |
| [catalog-matrix.md](catalog-matrix.md) | Identidades, relações e consumidores do app |
| [corpus.md](corpus.md) | Limites de autoria, memória, disco e perfil obrigatório de escala |

O [protocolo do pipeline](../pipeline/README.md) especifica os limites, a
supervisão do filho e o fechamento dos SQLite/relatório pelo worker Rails.

## Autoria

Cada arquivo JSON de dados contém um array de registros de um único tipo. O
campo `kind` de sua entrada no inventário seleciona a definição correspondente
em `authoring.schema.json`. Cada domínio pode ser dividido em vários arquivos;
nomes de arquivos e pastas não definem IDs, parentesco ou ordem. Arrays vazios e
campos desconhecidos são recusados. O formato permite leitura tabular pelo
DuckDB sem executar código editorial.

Produtos, fabricantes, princípios ativos, condições, vida e protocolos usam
UUIDs autorais. Lugares, taxonomias e termos têm IDs explícitos persistentes.
Um termo aponta para seu pai por ID, sem codificar a árvore em sua posição no
arquivo. Cada perfil de vida aponta para um único táxon; o nome pertence ao
táxon. Nas traduções de vida, `name` é `null` e aliases/summary pertencem ao
perfil. Para os demais domínios, o nome é obrigatório. Há exatamente uma tradução
por entidade e idioma. Não existe fallback.

Taxonomias são únicas por domínio/finalidade. Pais de termos pertencem à mesma
taxonomia; árvores de termos e lugares não admitem ciclos nem mais de 32 níveis.
`maxSelections` limita
as classificações selecionadas sob um termo. Táxons de vida têm ranks explícitos
e consecutivos, de `domain` até `variety`. Seleções de classificação, aplicação
taxonômica e alvo resolvem termos do domínio/finalidade apropriados.

Cada seção tem proprietário, ID, chave, ordem, título e um caminho Markdown por
idioma. Cada descritor de mídia tem proprietário, ID da relação, `assetKey`
editorial estável, caminho, tipo, ordem, indicação de principal, legendas e
alternativas localizadas não vazias. Caminhos resolvem exclusivamente arquivos
declarados no inventário com `kind` igual a `document` ou `asset`, respectivamente.
Esses arquivos precisam estar referenciados. Uma chave editorial pode ser usada
por várias entidades; exige o mesmo caminho e tipo. Chaves distintas podem
compartilhar bytes. O build valida Markdown/MIME e produz a projeção descrita em
[editorial.md](editorial.md); a captura preserva e verifica todos os bytes.

## Fonte Estabilizada E Revisão

`source.json`, na raiz externa configurada, é o selo da revisão editorial. Ele
lista todos os arquivos da revisão com caminhos relativos, tipos, tamanhos e
SHA-256. A publicação editorial fecha esse selo por último, depois de materializar
os arquivos. O selo não lista a si próprio. Arquivos ausentes, extras,
placeholders, tamanhos ou hashes incorretos impedem a captura; a simples presença
de uma pasta sincronizada não prova completude.

`sourceDigest` é o SHA-256 dos bytes exatos de `source.json`. A requisição informa
esse digest esperado; trocar o selo durante a sincronização não troca a revisão
solicitada. O worker verifica o inventário completo antes de copiar, copia em
blocos para staging externo, verifica os bytes copiados e volta a confrontar o
selo e o inventário da fonte antes de fechar a revisão. Nunca lê a fonte mutável
para completar uma revisão já fechada.

Não são aceitos symlinks, arquivos especiais, caminhos absolutos, `.`/`..`,
separadores alternativos ou arquivos técnicos não inventariados. Caminhos usam
componentes ASCII portáveis, têm até 1024 caracteres e no máximo 32 níveis.
Há até 100 mil arquivos, 32 MiB por JSON, 1 MiB por Markdown, 8 GiB por arquivo
de mídia e 64 GiB por revisão. Esses limites são do contrato e independem do tamanho dos testes.
Leitura e cópia de arquivos grandes são feitas em blocos.

Uma revisão só é utilizável após validação, fechamento atômico do diretório e
registro de sucesso no banco operacional. Staging incompleto não é uma revisão.
O staging é um diretório oculto no mesmo pai do destino: os arquivos e diretórios
recebem somente leitura antes do rename atômico. Arquivos e diretórios são
sincronizados em disco antes do registro de sucesso. Um diretório já fechado só
é reutilizado após confrontar novamente seu inventário e todos os hashes; isso
cobre interrupção entre rename e commit sem tratar a presença de arquivos como
sucesso da execução. A identidade do conteúdo não contém o commit do código;
cada execução registra `codeRevision` separadamente.

O produtor opera em Linux. Leituras percorrem descritores de diretórios em
`/proc/self/fd` com `NOFOLLOW`, inclusive nos componentes intermediários. Trocar
um diretório por symlink durante a sincronização não permite sair da fonte.

## API Administrativa

`POST /admin/source-revisions` exige autenticação Bearer, `Content-Type:
application/json`, header `Idempotency-Key` com UUIDv4 e corpo fechado:

```json
{"sourceDigest":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"}
```

A criação grava execução e job Solid Queue na mesma transação. Retorna `202`,
`Location: /admin/runs/<id>` e o objeto de `run.schema.json`. Uma repetição da
mesma chave e payload retorna a execução existente, inclusive se terminou;
não enfileira novamente. A mesma chave com outro digest retorna `409`.
Uma nova tentativa deliberada usa outra chave.

`GET /admin/runs/:id` retorna `200` e o mesmo contrato; um ID desconhecido
retorna `404`. Estados: `queued` → `running` → `succeeded` ou `failed`.
Sucesso contém a revisão e não contém erro. Falha contém código/mensagem
controlados e não expõe exceções, segredos ou caminhos absolutos. Erros de dados
identificam, quando disponível, o arquivo relativo e o índice do registro no
array, começando em zero, sem repetir os valores inválidos. O acervo nunca
é fornecido pela requisição. Raízes e revisão do código vêm da configuração.

Corpos inválidos, campos extras, chaves duplicadas e parâmetros de query são
recusados com `400`; tipo de conteúdo incorreto, com `415`; corpo acima de 2 KiB,
com `413`. Falha do armazenamento/fila retorna `503`, sem registrar sucesso.
O resultado do job é consultado pela execução, não pelo status HTTP de criação.

`HUB_CODE_REVISION` identifica o commit executado, com 40 caracteres hexadecimais.
Web e worker usam o mesmo valor. O worker recusa tarefas enfileiradas para outro
commit. Quando o Solid Queue registra a interrupção de um job, a consulta da
execução reflete essa falha sem reclassificar uma operação já concluída.

## SQLite Público

`catalog.sql` é executado somente em um SQLite novo. Usa tabelas `STRICT`, chaves
não nulas, foreign keys, unicidade, checks e índices das consultas. Não contém
migrations nem dados privados. Os nomes localizados são materializados para um
único idioma; aliases, relações, classificações e métricas permanecem tabulares.
IDs autorais são preservados sem depender dos nomes localizados.

O banco inclui Markdown original, HTML validado, suas referências e descritores
de mídia com alternativa localizada. `assets` identifica a chave editorial e o
objeto; `media` liga o asset à entidade e define apresentação. Os bytes são
objetos externos por SHA-256, compartilhados entre idiomas e releases. O
`media.json` da release inventaria objetos únicos, com seu hash/tamanho no
relatório. Não existe banco público de mídia separado.
`content_digest` descreve o conteúdo lógico do idioma, sem ser o hash físico do
próprio SQLite. Proveniência global da fonte, commit, datas e hash físico ficam
no descritor externo do artefato, evitando mudanças de outros idiomas ou de
metadados operacionais em catálogos cujo conteúdo permanece igual.

O digest lógico usa tabelas e linhas ordenadas por PK, JSON UTF-8 compacto e
valores REAL como `{"f64":"<hex>"}` com bytes IEEE-754 em big endian, conforme
o protocolo do processo. A normalização de busca usa NFKD, remoção de marcas
combinantes e casefold.
