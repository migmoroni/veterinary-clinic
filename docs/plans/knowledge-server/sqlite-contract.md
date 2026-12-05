# Contrato Do Catálogo SQLite

Estado: aprovado no [gate da fase 02](validation-02.md); ativação na fase 03. O SQL testado tem uma única fonte em
[contracts/catalog.sql](contracts/catalog.sql). A fase 03 move esse DDL para o
caminho canônico do produtor, remove o proposto e ativa os consumidores juntos.

## Identidade E Consulta

`application_id = 1447384139`, `user_version = 2`, tabelas `STRICT` e
`WITHOUT ROWID`. Cada arquivo contém um locale, sem fallback. `catalog_metadata`
registra somente versão, locale e digest lógico; revisão, horário, commit e hash
físico ficam no relatório externo. `entities.id` conserva a identidade global.
`profiles` fecha os 13 perfis e sua versão. As tabelas de domínio usam uma coluna
de perfil gerada e FK composta, impedindo especializar um produto como táxon.

IDs de fontes, conceitos, documentos, recursos, apresentações, autorizações,
componentes e etapas são locais. As PKs e FKs incluem o proprietário. Posições
preservam ordem, não substituem IDs. Relações tipadas apontam a `(id, profile)`;
relações de um domínio apontam à sua tabela. FKs diferidas são verificadas no
commit do catálogo inteiro. A ordem dos irmãos de conceitos inclui o pai nulo.

Não há JSON de domínio como substituto das relações. Ausências são NULL ou
ausência de linha; nenhum valor clínico é preenchido com zero ou texto vazio.
Nomes, aliases, resumos, apresentações, etapas, notas e documentos selecionam
apenas o locale do arquivo. Nomes científicos, sistemas, códigos e edições são
neutros. Registros de fontes mantêm seus textos originais e direitos declarados.

## Números Exatos

Números autorais são lidos pelo produtor com `decimal.Decimal`, diretamente dos
tokens JSON originais. O leitor JSON do DuckDB arredonda certos números mesmo
quando o destino é JSON ou VARCHAR; essas transformações não fornecem os valores
numéricos do catálogo. A prova com DuckDB 2.0.1 cobre fração de 39 dígitos, inteiro
acima de 2^53, mil dígitos e expoentes de dez mil.

O produtor omite as folhas numéricas da transformação tipada DuckDB e vincula os
coeficientes/expoentes exatos por proprietário e posição/caminho em tabela
temporária interna, limitada ao lote corrente. Os demais campos vêm dos arquivos
originais lidos pelo DuckDB. Não há reescrita dos JSON nem árvore editorial
intermediária. A prova de contrato já faz JSON original → relações DuckDB →
SQLite; a projeção completa dos 13 perfis é ativada na fase 03.

`numbers` representa um valor por coeficiente decimal inteiro e expoente de dez.
O coeficiente não tem zeros iniciais nem finais; zero é `0e0`. Exemplos:
`12.50 → 125e-1`, `1000 → 1e3`, `-0.125 → -125e-3`. A coluna `value` verifica
exatamente essa composição. Cada quantidade, intervalo, coordenada ou contagem
referencia esse texto; unidade e base temporal permanecem em colunas próprias.
Números fracionários nunca são REAL, nem arredondados para caber em INTEGER.

O contrato aceita até 1.000 dígitos significativos e expoente entre -10.000 e
10.000. Valores autorais fora dessa representação falham explicitamente no
produtor, antes da exportação. Os limites não alteram o que a autoria permite.
Conversão usa as tuplas de `Decimal`, sem `normalize()` dependente do contexto de
precisão. Contagens clínicas também usam essa representação; apenas posições,
versões e tamanhos técnicos limitados usam INTEGER de 64 bits. Limites semânticos
de quantidades e intervalos continuam sendo validados pelo motor; o produtor
compara o valor exato e a unidade com o original. Não há tolerância de teste.

Comparações numéricas requerem o valor decimal exato. Ordenar `value` como texto
ou fazer `CAST(... AS REAL)` não constitui comparação numérica válida. Os testes
incluem muitos dígitos, expoentes, limites, Unicode, NULL e rejeição de valores
não canônicos; o app recebe os pares exatos e define sua apresentação na fase 08.

## Digest Lógico

SHA-256 recebe `catalog-logical-v2\n`, o SHA-256 hexadecimal dos bytes do DDL
canônico, LF, o locale e LF. Para cada tabela exceto `catalog_metadata`, em ordem
ASCII de nome, acrescenta uma linha JSON `[nome, [colunas na ordem do DDL]]` e
uma linha JSON por registro, com seus valores nessa ordem. Registros são ordenados
pela PK completa com collation BINARY; colunas geradas também participam.
Cada linha usa JSON UTF-8 compacto, sem escape ASCII obrigatório, seguida de LF.
Só há string, INTEGER e NULL nas linhas; números autorais são textos canônicos.

O produtor e Rails usam o mesmo DDL e enquadramento. Caminhos de máquina, revisão,
commit, datas de execução, release e hash físico não entram no digest. Não se
inclui o próprio `content_digest`. O arquivo fechado recebe SHA-256 físico no
descritor externo. O gate da fase 03 confronta o digest calculado nos dois runtimes
e exige o DDL/constraints aprovados; a identidade de schema não dispensa essa prova.

## Matriz De Perfis E Campos

A [matriz verificável](contracts/catalog-fields.json) associa campos, relações,
tabelas, colunas e consultas. O gate confronta seus caminhos com os exemplos da
entrega e seus destinos com `PRAGMA table_xinfo`. Locales autorais são projetados
para uma linha localizada, não multiplicados em colunas por idioma.

| Perfil | Tabelas principais | Consulta do consumidor |
| --- | --- | --- |
| `knowledge.vocabulary` | `vocabularies`, `concepts`, `concept_matches`, `selections` | Árvore, rótulos e filtros por conceitos qualificados |
| `geo.place` | `places` | Jurisdição, ancestralidade e coordenadas exatas |
| `life.taxon` | `life_taxa` | Ancestralidade científica, aceito, sinônimos e página |
| `life.breed-classification` | `breed_classifications` | Nível descritivo de raças e seu táxon científico |
| `life.entry` | `life_entries`, `life_origins`, `life_measurements` | Objetos por classificação e características, sem limitar rank |
| `substance.definition` | `substances`, `substance_names`, `substance_classifications`, `substance_relationships` | Substâncias por nome, ATCvet, MeSH/ChEBI e relações |
| `knowledge.mesh-concept` | `mesh_concepts`, `mesh_broaders`, `mesh_tree_numbers` | Um descritor compartilhado entre condições e substâncias |
| `substance.chebi-class` | `chebi_classes`, `chebi_relations` | Classes isA e papéis hasRole, com múltiplos pais |
| `condition.monograph` | `conditions`, `condition_taxa`, `condition_substances`, `condition_mesh` | Condições por classificação, táxon, agente e substância causal |
| `catalog.organization` | `organizations`, `organization_contacts`, `organization_places` | Fabricante/autoridade, contato e abrangência |
| `catalog.product` | `products`, `product_components`, `product_presentations`, `product_authorizations`, `product_regulatory` | Produto individual, composição, apresentação e regulação contextual |
| `catalog.regulatory-concept` | `regulatory_concepts`, `regulatory_jurisdictions`, `regulatory_broaders` | Sistema/edição, autoridade, jurisdição e hierarquia |
| `clinical.protocol` | `protocols`, `protocol_steps`, `protocol_dosages`, `protocol_starts`, `protocol_endings` | Ler o molde ordenado e materializar uma cópia privada independente |

Envelope, identificadores, fontes, aliases e correspondências usam tabelas
comuns. `documents`, `document_sections`, `section_sources` e
`document_references` cobrem páginas de qualquer proprietário, incluindo táxons.
`resources`, seus créditos/fontes e `resource_variants` preservam identidade local
e variantes; `media_objects` referencia bytes externos por SHA-256 e tamanho.
Caminhos autorais e seus hashes ficam na revisão, sem vazar paths no catálogo.

`content_licenses` identifica o conjunto de origem e sua licença/aviso, conforme
o LICENSE capturado: CC BY-SA 4.0 para taxonomias/teste e CC BY-NC-SA 4.0 para
knowledge. Licenças e créditos de terceiros em fontes e recursos permanecem
distintos. A composição não atribui uma licença única a todos os materiais.

## Revisão, Seleção E Transporte

Os schemas propostos ficam em [contracts/](contracts/). Captura recebe somente
`editorial: knowledge|knowledge-test`; o servidor descobre os arquivos das duas
raízes, o registro de seções e o `LICENSE.md`, calcula inventário/hash e o persiste.
Não há digest manual de autoria. Inventário é ordenado por bytes UTF-8, sem
colisões, symlinks, arquivos especiais ou caminhos de diretórios excluídos.

O ID da revisão é SHA-256 de `knowledge-revision-v2\n`, seguido do editorial,
LF, identidade completa do motor em JSON compacto com chaves ordenadas, LF e,
para cada arquivo ordenado, `path`, NUL, tamanho
decimal, NUL, SHA-256, LF. `fileCount`, `totalBytes` e conjunto de raízes são
confrontados com as linhas. Captura registra a identidade completa do motor,
preserva os originais e fecha atomicamente antes de registrar sucesso.
O mesmo ID identifica uma única revisão validada pelo mesmo motor; o commit
do orquestrador fica no run. O digest lógico do catálogo não inclui essas identidades.

Build recebe revisão, conjunto explícito de locales e
`selection: {ids: [...], dependencyPolicy: require-explicit}`. A lista inclui
todas as dependências publicáveis; ausências falham com os diagnósticos do motor.
Não se seleciona silenciosamente outra entidade nem se descarta um rascunho.
Para idempotência, IDs/locales são ordenados como conjuntos, e operação, chave e
payload canônico determinam a execução. A ordem interna dos templates não muda.

Captura aceita até 2 KiB e build até 32 MiB, comportando 100 mil IDs de 200
caracteres em stdin, sem inseri-los em argv. Os limites de supervisão estão em
[validator-limits.json](../../../apps/hub-server/pipeline/validator-limits.json).
O resultado do motor conserva identidade, status, report e diagnósticos, inclusive
o marcador de excesso. Timeout, cancelamento, sinal, framing inválido e falhas
internas são falhas operacionais distintas de fonte inválida.
O supervisor limita o RSS somado de worker e filho a 1 GiB; também encerra o
grupo em falha e arma `PR_SET_PDEATHSIG` no launcher Linux. O aceite de escala do
produtor inteiro continua pertencendo à fase 05.

## Banco Privado E Aceite Posterior

O banco privado guarda IDs públicos e fatos próprios, sem FK entre arquivos.
Uma retirada torna a resolução indisponível, mantendo ID e fatos. O consumidor
não deve inventar equivalências entre os IDs atuais do app e os editoriais.
O [inventário de consumidores](app-consumers.md) define as alterações posteriores.
Não se convertem bancos privados nesta fase.

Ao aplicar `clinical.protocol`, o app cria IDs, etapas, períodos e opções
privados. Alterar ou retirar o catálogo não altera a instância. Na fase 08,
testar aplicação, edição independente, retirada e reabertura offline; na fase 09,
comparar os bytes/fatos privados antes e depois de atualizar o catálogo.
