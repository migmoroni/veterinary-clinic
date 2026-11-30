# Processo Interno De Build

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
calculados após o fechamento. `report.json` fica fora dos SQLite.

## Limites E Ciclo De Vida

Um flock exclusivo do Rails limita a operação a um build por vez, inclusive com
mais de um worker. O processo possui grupo próprio. O supervisor limita tempo a
600 segundos, saída combinada a 64 KiB e staging a 8 GiB; em falha ou interrupção
encerra o grupo e aguarda o filho. Linux `PR_SET_PDEATHSIG` encerra o Python se
perder o worker, inclusive por SIGKILL. O filho confere o PID após armar o sinal
para cobrir a corrida de inicialização.

DuckDB recebe 512 MiB de memória, dois threads e até 4 GiB de spill privativo.
Limites Linux restringem espaço de endereçamento a 4 GiB, arquivo individual a
2 GiB e CPU a 600 segundos. SQLite usa cache limitado e temporários em memória.
A fase 05 mede esses limites com o acervo completo; testes pequenos não provam
escala em gigabytes.

Rails verifica novamente inventário/hashes do snapshot antes e depois do filho.
Python lê apenas os arquivos JSON declarados, com colunas e tipos de ingestão
explícitos no DuckDB. As projeções SQL selecionam o idioma sem fallback e ordenam
pela PK, independente da ordem dos arquivos ou dos registros. O DDL SQLite é
sempre [catalog.sql](../contracts/catalog.sql), executado num banco novo; inserções
usam lotes e parâmetros. Não há extensões SQLite/DuckDB de exportação.

Nesta fase o build admite metadados estruturados de todos os domínios. Revisões
com `section`, `media`, `document` ou `asset` falham com `unsupported_content`;
esses dados não são descartados silenciosamente. A fase 04 implementa seus
formatos e sua exportação.

## Identidade E Fechamento

O digest lógico SHA-256 usa `catalog-logical-v1\n`, versão do schema, locale e
todas as tabelas de dados em ordem de nome, com suas colunas em ordem do DDL e
linhas em ordem da PK. Cada cabeçalho e linha é JSON UTF-8 compacto seguido por
LF. Valores REAL são representados como objetos `{"f64":"<hex>"}`, contendo
os oito bytes IEEE-754 em big endian; isso evita divergências de formatação de
expoentes entre runtimes. Normalização de busca é NFKD, remoção de marcas
combinantes e casefold.
Não inclui `catalog_metadata`, paths, fonte global, commit, versão de runtime,
datas ou identidade da release. A comparação física exige o mesmo toolchain;
o digest lógico é a identidade de conteúdo dentro da versão do schema.

Após commit e fechamento, o Python reabre cada banco somente leitura e exige
`integrity_check = ok` e `foreign_key_check` vazio. Rails reabre os arquivos com
seu SQLite nativo e repete integridade, metadados, DDL e digest lógico, além de
verificar nomes, conjunto de idiomas, tamanhos e hashes. Só então grava o
relatório, sincroniza, torna o diretório somente leitura e faz rename atômico no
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
