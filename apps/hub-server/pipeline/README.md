# Processo Interno De Build

Escopo: componente presente no código. O [plano de recebimento](../../../docs/plans/knowledge-server/README.md)
atribui produção ao repositório dos dados e retira este componente do hub em H03;
o [mapa de aproveitamento](../../../docs/plans/knowledge-server/phase-02-review.md) orienta a mudança.

O [validador instalado](validator.md) possui identidade, dependências, preparo
offline e invocação supervisionada verificados. O contrato SQLite e suas
provas são aproveitados pelo produtor; a integração autoral do hub é retirada em H03.

O worker Rails é a entrada operacional. Python `3.14.10` vem do mise; o ambiente
`pipeline/.venv` usa DuckDB `2.0.1`, Ruff `0.17.6` e Mypy `2.4.1`, com dependências
e hashes fixados nos requirements. Os wheels são de CPython 3.14/Linux x86_64;
outra arquitetura exige fechar seus hashes na preparação da imagem.
`sqlite3` pertence à biblioteca padrão Python.
O processo não mantém fila, configuração editorial, releases ou publicação.

## Protocolo 1

Rails executa `.venv/bin/python -I -B src/build.py` com argumentos separados e
ambiente sem credenciais do operador. A entrada é um único JSON em stdin, até
16 KiB, validado por [pipeline-request.schema.json](../contracts/pipeline-request.schema.json).
Os caminhos absolutos vêm do worker: snapshot registrado e staging privativo.
O processo não recebe a fonte sincronizada nem caminhos da requisição HTTP.

Stdout contém um único JSON até 64 KiB de
[pipeline-result.schema.json](../contracts/pipeline-result.schema.json). Exit 0
exige `ok: true`; exit 1 exige erro controlado. Outros exits, sinais, resultado
ausente/inválido e saída excessiva falham. Exceções e SQL editorial não são
devolvidos ao operador. Não há instalação automática de extensões ou acesso à
rede por DuckDB. Stderr é limitado pelo supervisor e não compõe a API.

O relatório [build-report.schema.json](../contracts/build-report.schema.json)
contém release, revisão da fonte, commit, versões e exatamente um artefato por
idioma solicitado. O caminho é `<locale>.sqlite3`; tamanho e SHA-256 são físicos,
calculados após o fechamento. Também identifica `media.json` por hash, tamanho,
contagem e bytes totais dos objetos. `report.json` fica fora dos SQLite. Versões
do produtor incluem Ruby, Commonmarker e Marcel, além de Python/DuckDB/SQLite.

## Limites E Ciclo De Vida

Um flock exclusivo do Rails limita a operação a um build por vez, inclusive com
mais de um worker. O processo possui grupo próprio. O supervisor limita tempo a
600 segundos, saída combinada a 64 KiB e staging a 8 GiB; em falha ou interrupção
encerra o grupo e aguarda o filho. Linux `PR_SET_PDEATHSIG` encerra o Python se
perder o worker, inclusive por SIGKILL. O filho confere o PID após armar o sinal
para cobrir a corrida de inicialização.

DuckDB recebe 512 MiB de memória, dois threads de consulta, dois de I/O e até
4 GiB de spill privativo. A configuração de I/O é explícita; o pool não cresce
com a quantidade de CPUs do host.
Limites Linux restringem espaço de endereçamento a 4 GiB, arquivo individual a
2 GiB e CPU a 600 segundos. SQLite usa cache limitado. JSONL é ingerido em lotes
de até 8 MiB ou um registro de até 32 MiB. Os documentos de cada lote passam pela
projeção SQL e são ordenados por PK num SQLite privativo em `.spill`, com cache
de 8 MiB e limite de 2 GiB. Cada idioma é exportado por vez, uma linha de texto
por vez; o arquivo privativo é removido após a cópia. Não há acumulação de todos
os textos na tabela DuckDB. O staging de 8 GiB inclui esse processamento e os
arquivos de saída. O [perfil de escala](../contracts/corpus.md) fecha as provas.

Rails verifica novamente inventário/hashes do snapshot antes e depois do filho.
Python lê apenas os arquivos JSON declarados, com colunas e tipos de ingestão
explícitos no DuckDB. As projeções SQL selecionam o idioma sem fallback e ordenam
pela PK, independente da ordem dos arquivos ou dos registros. O DDL SQLite é
sempre [catalog.sql](../contracts/catalog.sql), executado num banco novo; inserções
usam lotes e parâmetros. Não há extensões SQLite/DuckDB de exportação.

Rails interpreta o Markdown com Commonmarker `2.10.1`, valida os formatos de
mídia com Marcel `1.2.1` e captura objetos imutáveis por hash. Prepara cinco
arquivos JSONL em `.editorial`, com nomes, tamanhos, contagens e hashes selados
por um índice. `editorialDigest`, na requisição interna, identifica esse índice.
O Python verifica o selo, os arquivos e `media.json`, lê JSONL com tipos
explícitos e exporta documentos, assets, mídia localizada e relações. Não
interpreta Markdown nem manipula bytes de mídia. Arquivos editoriais preparados
são privados e removidos antes do fechamento da release. O contrato completo
está em [editorial.md](../contracts/editorial.md).

## Identidade E Fechamento

O digest lógico SHA-256 usa `catalog-logical-v1\n`, versão do schema, locale e
todas as tabelas de dados em ordem de nome, com suas colunas em ordem do DDL e
linhas em ordem da PK. Cada cabeçalho e linha é JSON UTF-8 compacto seguido por
LF. Valores REAL são representados como objetos `{"f64":"<hex>"}`, contendo
os oito bytes IEEE-754 em big endian; isso evita divergências de formatação de
expoentes entre runtimes. Normalização de busca é NFKD, remoção de marcas
combinantes e casefold.
Não inclui `catalog_metadata`, caminhos de autoria/máquina, fonte global, commit, versão de runtime,
datas ou identidade da release. A comparação física exige o mesmo toolchain;
o digest lógico é a identidade de conteúdo dentro da versão do schema.

Cada SQLite é produzido em `.spill`, incluindo seu journal. Após commit e
fechamento, o Python reabre o banco somente leitura e exige
`integrity_check = ok` e `foreign_key_check` vazio. Sincroniza e calcula o hash
antes de mover o arquivo concluído para `<locale>.sqlite3` no staging privativo.
Rails reabre os arquivos com
seu SQLite nativo e repete integridade, metadados, DDL e digest lógico, além de
verificar nomes, conjunto de idiomas, tamanhos e hashes. Só então grava o
relatório, depois de conferir textos/relações contra o conjunto editorial
selado, manifesto e todos os objetos. Sincroniza, torna o diretório somente leitura e faz rename atômico no
mesmo pai. A transação operacional registra release validada e sucesso do job.
Uma interrupção deixa staging ou diretório sem registro, nunca release disponível.
Uma execução já concluída não gera outra release ao repetir seu job.

## API

`POST /admin/builds` exige Bearer, JSON fechado, até 2 KiB e `Idempotency-Key`
UUIDv4. Corpo: `{"sourceRevisionId":"<sha256>","locales":["pt-BR","en-US"]}`.
A revisão deve estar registrada; desconhecida retorna `404`. Locales são um
conjunto explícito, ordenado pelo servidor: a mesma chave e o mesmo conjunto
retornam a execução existente; outro conjunto/revisão retorna `409`.
Registro e enqueue são uma transação. `202` fornece `Location: /admin/runs/<id>`.

`GET /admin/runs/:id` inclui locales e, no sucesso, revisão e release.
`GET /admin/releases/:id` devolve somente metadados de uma release validada,
segundo [release.schema.json](../contracts/release.schema.json); desconhecida é
`404`. Administração rejeita query params, usa `no-store` e não serve arquivos
nem torna uma release pública. Publicação e downloads pertencem à fase 07.

Timeout, limites, erro SQL, queda do filho, versão divergente e relatório inválido
têm códigos persistidos específicos. Repetir a chave conserva inclusive falhas;
uma nova tentativa deliberada usa outra chave. Não há retry que trate arquivo
parcial como sucesso, migrations, importadores ou adaptações de dados privados.

Objetos ficam em `<estado>/objects/<ambiente>/<sha256>`, fora do staging limitado
a 8 GiB. São copiados e verificados em blocos, com limite de 8 GiB por arquivo,
cancelamento e deadline do build. Temporários são removidos sob o lock. Um
objeto fechado sem release pode ser reutilizado após nova verificação; a presença
do arquivo não transforma o job em sucesso. A fase 05 mede o acervo e os limites.
