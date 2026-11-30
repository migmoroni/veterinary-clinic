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
```

Exigir catálogo, textos e todos os objetos coerentes no resultado do job. Completar
os gates comuns e a skill. Próxima fase: 05.
