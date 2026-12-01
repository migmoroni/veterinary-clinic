# Fase 04 — Markdown E Mídias

Dependência: [fase 03](03-duckdb-build.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Adicionar documentos e mídias ao mesmo build operado pelo Rails. Definir seções,
links a entidades/arquivos, formatos aceitos e apresentação necessária ao app.
Mídias são parte obrigatória do contrato, mesmo sem arquivos editoriais no Git.

## 2. Contrato/Schema

Fixar documentos por entidade/idioma e descritores com `assetKey`, caminho relativo,
hash, tamanho, MIME, ordem e texto alternativo localizado. A identidade editorial
do asset é distinta do hash de seus bytes. Declarar parser Markdown e política de
links/renderização; rejeitar HTML/scripts não permitidos. DuckDB armazena o texto
e suas relações, sem assumir parsing semântico ou processamento de mídia.

### Dependências Da Fase

Dependência autorizada e instalada:
[`commonmarker` `2.10.1`](https://github.com/gjtorikian/commonmarker/tree/v2.10.1)
está no `Gemfile`, com versão e checksums no `Gemfile.lock`. O parser CommonMark
expõe a árvore do documento para verificar HTML e destinos de links antes da
projeção. A distribuição nativa `x86_64-linux` declara suporte ao Ruby `4.0`.
Não implementar um parser próprio. A dependência pertence ao Rails produtor.

Instalação realizada em `apps/hub-server`, via mise:

```sh
mise exec -- bundle lock --add-checksums
mise exec -- bundle install
```

As versões existentes foram preservadas. A resolução acrescentou somente os
pacotes nativos e seus SHA-256; não acrescentou `rb_sys` nem outras dependências.
Para identificação de MIME, o Rails inclui `marcel` `1.2.1` no lockfile e no
ambiente; ele identifica o tipo pelos bytes, mas não prova conformidade completa
nem segurança de renderização.

Fontes verificadas em 2026-11-30:
[pacote nativo](https://rubygems.org/gems/commonmarker/versions/2.10.1-x86_64-linux),
[dependências da distribuição fonte](https://rubygems.org/gems/commonmarker/versions/2.10.1/dependencies)
e [Marcel](https://github.com/rails/marcel).

### Contrato Implementado

O [contrato editorial](../../../apps/hub-server/contracts/editorial.md) fecha
autoria, links, perfil Markdown, formatos e apresentação. O produtor fornece
Markdown e HTML pronto, assets com chave editorial estável e mídia com
alternativa localizada. O SQLite usa FKs para referências a entidades e assets.
Objetos ficam em armazenamento compartilhado por hash. O manifesto da release
descreve os objetos necessários sem inserir binários no SQLite ou no Git.
O worker compara a projeção com os dados preparados, verifica manifesto/objetos
e fecha a release pelo mesmo fluxo atômico.

## 3. Teste

Gerar arquivos sintéticos fora do checkout e executar pela API. Cobrir documento
inválido, referência inexistente, symlink/escape de caminho, mudança de bytes,
MIME divergente e leitura interrompida. A mesma mídia usada por dois idiomas é
armazenada uma vez. Texto alternativo e relações continuam corretos por locale.

## 4. Implementação Mínima

Usar serviços Rails para validar e capturar arquivos em blocos, reaproveitando a
revisão imutável. Produzir objetos por hash e passar texto/metadados tipados à
projeção. Preservar bytes originais validados; thumbnails ou transcodificação
precisam de necessidade e dependência próprias. Não criar CMS nem armazenamento
de binários em tabelas SQL.

## 5. Quality Gate

```sh
bin/rails test test/integration/editorial_build_test.rb test/services/media_integrity_test.rb
bin/rails test test/services/editorial_contract_test.rb test/services/markdown_document_test.rb test/services/editorial_projection_test.rb
pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'
pipeline/.venv/bin/ruff check pipeline
pipeline/.venv/bin/mypy --strict pipeline/src
```

Exigir catálogo, textos e todos os objetos coerentes no resultado do job. Completar
os gates comuns e a skill. Próxima fase: 05.
