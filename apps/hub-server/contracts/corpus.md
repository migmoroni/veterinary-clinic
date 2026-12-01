# Acervo E Orçamento De Execução

A fonte contém somente `source.json` e seus arquivos inventariados. Documentação
de autoria e relatórios ficam ao lado de `knowledge/`, fora dessa raiz e do Git.
Após editar os arquivos, `hub:source:seal` atualiza somente tamanhos e SHA-256 dos
caminhos/tipos já declarados. Recusa arquivos extras, symlinks e dados inválidos;
confere os bytes novamente antes da troca atômica do inventário. Não descobre
tipos, atribui IDs, captura revisões ou gera SQLite. Novos caminhos e tipos são
declarados pelo autor em `source.json`. `hub:source:audit` é somente leitura.
Cada JSON contém de 1 a 10.000 registros do tipo declarado no inventário; arquivos
podem ser divididos sem alterar identidades. O limite é de 1.000.000 registros por
revisão e 128 KiB de JSON por registro. Índices de validação conservam no máximo
64 MiB de registros indexados; traduções e textos são percorridos por arquivo.
Exceder um limite recusa a revisão, sem aprovar um subconjunto.

Mantêm-se os limites de 100.000 arquivos, 32 MiB por JSON/inventário, 1 MiB por
Markdown, 4 MiB por HTML, 8 GiB por mídia e 64 GiB por revisão. Números devem ser
finitos e obedecer aos intervalos do schema. IDs, relações e traduções completas
são obrigatórios; posições não atribuem identidade. Unidades de período incluem
minutos, horas, dias, semanas, meses e anos; comprimentos usam centímetros.

O worker lê um JSON por vez e renderiza um documento por vez. DuckDB dispõe de
512 MiB e armazenamento temporário limitado; a exportação mantém lotes pequenos,
inclusive para documentos. JSONL é ingerido em lotes de até 8 MiB (ou um registro
maior, limitado a 32 MiB). Cada lote de documentos passa pela projeção DuckDB e
é ordenado por PK em um SQLite temporário explícito, limitado a 2 GiB e incluído
no staging. Somente o idioma em construção ocupa esse arquivo; a cópia ao SQLite
público percorre uma linha por vez. Textos não são acumulados na tabela DuckDB.
O build fixa dois threads de consulta e dois de I/O;
não usa o pool assíncrono dimensionado pelo número de CPUs do host. O pico
agregado de RSS do supervisor Solid Queue,
worker e Python não pode exceder 1 GiB. O web é medido separadamente. O watchdog
de 600 segundos abrange o build, inclusive suas verificações Ruby.

O orçamento atual de staging é 8 GiB, incluindo JSONL editorial, processamento
temporário e SQLite; spill tem limite de 4 GiB, cada arquivo produzido pelo filho
e cada SQLite tem limite de 2 GiB. A revisão conserva uma cópia completa da fonte;
os objetos acrescentam uma cópia dos bytes únicos das mídias, compartilhada entre
idiomas e releases. A saída acrescenta os SQLite selecionados e `media.json`.
Reservar espaço para fonte, snapshot, objetos, staging e releases retidas antes
do ensaio; a medição registra cada parcela. Não há retenção/GC automático.

## Perfil Obrigatório De Escala

O teste cria arquivos regulares, escreve fisicamente pelo menos 1 GiB de Markdown
distribuído nos seis idiomas e pelo menos 1 GiB de mídias distintas. Não usa
arquivos esparsos, hardlinks ou conteúdo do operador. Mídias têm vários usos e são
compartilhadas entre idiomas. Executa captura pela API, depois builds de um e de
seis idiomas sobre a mesma revisão. Consulta status durante ambas as operações,
confere contagens, integridade e hashes, e recusa RSS agregado acima de 1 GiB.

Registra CPU, RAM, filesystem, duração, RSS agregado/web, bytes e ocupação de disco
em relatório temporário. O teste faz parte da descoberta normal do Rails e não
possui opt-out. O acervo real recebe uma execução complementar, isolada, com
inventário de cobertura e IDs da revisão/execuções, sem dados editoriais no Git.
Não se presume qualidade linguística pela presença de seis traduções: textos
demonstrativos existentes são preservados, sem inventar conteúdo clínico.
