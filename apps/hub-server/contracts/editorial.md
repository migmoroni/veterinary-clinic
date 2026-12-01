# Documentos E Mídia

## Autoria E Identidades

Uma seção pertence a uma entidade, com `id`, `key`, `position`, `titles` e um
caminho `.md` em `documents` para cada idioma. O texto é UTF-8, não vazio, sem
NUL, com até 1 MiB por arquivo e profundidade Markdown até 64. Títulos, textos,
legendas e alternativas são completos nos idiomas anunciados; não há fallback.

Uma entrada de mídia tem `id` da relação com a entidade, `assetKey` editorial
estável, caminho relativo no inventário, `contentType`, ordem, seleção principal,
`captions` e `alts` localizados. `alts` contém texto não vazio. Reutilizar um
`assetKey` exige o mesmo caminho e MIME. Chaves diferentes podem apontar para os
mesmos bytes. Alterar bytes conserva a chave editorial e altera o SHA-256.

Todos os documentos e assets do inventário precisam de ao menos uma referência
editorial. Caminhos nunca constituem identidades públicas. O arquivo de mídia
tem até 8 GiB; o acervo completo tem até 64 GiB, independentemente das fixtures.

## Perfil Markdown E Apresentação

O produtor Rails usa Commonmarker `2.10.1` (CommonMark/comrak), com tabelas,
strikethrough e autolinks GFM. Desativa HTML cru, IDs automáticos de headings,
tasklists, shortcodes e plugins de destaque; mantém softbreaks. A árvore é
inspecionada antes da renderização: HTML inline/bloco é erro, inclusive scripts,
iframes e comentários. Código escapado e cercas de código permanecem texto.
O HTML pronto tem até 4 MiB. O banco preserva o Markdown original validado.

Destinos permitidos, após o parser resolver escapes e entidades:

- `entity:<id>`: entidade existente; somente links.
- `asset:<assetKey>`: asset editorial existente; links para todos os formatos,
  imagens apenas para MIME `image/*`, com alternativa não vazia no documento.
- `https://...`: links externos com host e sem credenciais, controles ou barra
  invertida. O build não acessa a URL. Imagens remotas são recusadas.

Outros esquemas, caminhos de arquivo, URLs relativas e referências inexistentes
são erros. Links internos permanecem simbólicos no HTML; o consumidor resolve
os IDs usando o SQLite instalado e os objetos validados, e trata links externos
fora da navegação do app. A fase de consumo implementa esse tratamento antes de
exibir HTML. PDFs são anexos; não incorporam scripts, HTML ou navegação ao app.

## Objetos E Formatos

Marcel `1.2.1` identifica o MIME pelos bytes, sem confiar no nome ou no MIME
declarado. A identificação deve coincidir com `contentType` e a extensão:
JPEG (`.jpg`, `.jpeg`), PNG, WebP, GIF, AVIF, MP4, WebM, MP3, Ogg e PDF. SVG,
HTML, executáveis e tipos genéricos não são aceitos. Essa identificação não é
um decodificador nem prova de conformidade integral do arquivo. Os bytes são
preservados; não há transcodificação, thumbnails ou interpretação de anexos.

Rails copia em blocos de 256 KiB do snapshot imutável para um temporário
exclusivo, verifica tamanho/SHA-256 e MIME, sincroniza e fecha como somente
leitura, e renomeia para `<estado>/objects/<ambiente>/<sha256>`. A reutilização
exige verificar novamente os bytes. A mesma mídia ocupa um objeto, compartilhado
entre idiomas, chaves e releases. Falha pode deixar objetos íntegros sem release;
eles não tornam uma execução bem-sucedida. Temporários são removidos sob o lock.

`media.json` pertence à release: inventário fechado, ordenado por SHA-256, com
`path` relativo `objects/<sha256>`, tamanho e MIME, sem duplicatas. O relatório
registra hash, tamanho, contagem e bytes totais desse manifesto; não transporta
milhares de descritores pelo stdout limitado do filho. A publicação define as
URLs de distribuição em sua própria fase.

## Projeção E Fechamento

Rails produz cinco arquivos JSONL privados, tipados e validados: documentos,
assets, mídia localizada, referências a entidades e referências a assets. Um
índice fechado (`editorial.schema.json`) sela seus nomes, hashes, tamanhos e
contagens. Seu digest vai na requisição interna; o Python verifica os arquivos e
usa tipos DuckDB explícitos. Não interpreta Markdown ou arquivos de mídia.

O SQLite contém `sections`, `documents` (Markdown e HTML), `assets`, `media`,
`document_entities` e `document_assets`, com FKs e índices. A identidade do objeto
participa do digest lógico; metadados de operação e caminhos de autoria não.
Rails confere a projeção editorial contra os dados preparados e todos os objetos
antes de fechar a release. Sem catálogo, textos, relações, manifesto e objetos
coerentes, o job falha sem registrar uma release.

Erros `invalid_document` e `invalid_media` indicam o caminho relativo, sem
conteúdo ou caminhos absolutos. As proteções de snapshot, caminhos, supervisão,
cancelamento e fechamento atômico também se aplicam a este fluxo.
