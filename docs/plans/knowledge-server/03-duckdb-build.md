# Fase 03 — Primeiro Build DuckDB Pelo Worker

Dependência: [fase 02](02-source-revisions.md) aprovada.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Adicionar `POST /admin/builds` para uma revisão validada e dois idiomas de fixture.
O worker Rails executa DuckDB e registra o resultado consultável pela API. A
fixture relaciona produto, fabricante, princípios ativos, taxonomia e traduções.
O primeiro build já percorre servidor, fila e processo real.

## 2. Contrato/Schema

Definir o protocolo interno do processo: revisão, locales, staging, limites,
versões, saída estruturada e códigos de erro. Rails controla os parâmetros e a
vida do processo. Usar o [binding Python de DuckDB](https://duckdb.org/docs/2.0/clients/python/overview)
com versão fixada e `sqlite3` da biblioteca padrão para criar o DDL explícito e
inserir resultados em lotes. Declarar Python, DuckDB, Ruff e Mypy antes de instalar.

Versões declaradas: Python `3.14.10`, DuckDB `2.0.1`, Ruff `0.17.6` e Mypy
`2.4.1`. O [protocolo interno](../../../apps/hub-server/pipeline/README.md) e os
[schemas](../../../apps/hub-server/contracts/README.md) fecham os parâmetros,
relatório e release. A instalação foi autorizada; requirements fixam todas as
dependências e hashes dos wheels para Linux x86_64/CPython 3.14.

Não inferir DDL a partir dos JSONs nem exportar por `CREATE TABLE AS SELECT` como
contrato público. O relatório externo registra proveniência, arquivos e hashes.
Dados localizados inalterados mantêm identidade de conteúdo, mesmo com outro build.

## 3. Teste

Solicitar o build pela API, executar o job e abrir os SQLite com SQLite comum e
`rusqlite`, conferindo relações, precisão, Unicode e índices esperados. Repetir
com outra ordem de descoberta e outro caminho absoluto. Alterar uma tradução e
provar estabilidade dos outros idiomas e IDs. Cobrir erro SQL, timeout, queda do
processo, repetição do job e interrupção após gerar só parte dos arquivos.

## 4. Implementação Mínima

Implementar projeções SQL específicas em `apps/hub-server/pipeline`, executadas
por um serviço Rails com argumentos separados, sem shell interpolado. A camada
Python só projeta/exporta; não mantém fila, publicação ou ledger próprios.
Começar com um build por vez. Limitar memória, disco temporário e tempo; encerrar
o processo filho quando a execução for cancelada ou perder seu worker.

Registrar `Release` como resultado validado e ainda não publicado. O job retorna
sucesso somente após fechar arquivos e verificar `integrity_check` e
`foreign_key_check`. A publicação será implementada na fase 07.

## 5. Quality Gate

```sh
bin/rails test test/integration/builds_test.rb test/jobs/knowledge_build_job_test.rb test/services/build_protocol_test.rb
pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'
```

Exigir API → fila → DuckDB → SQLite reais. Testes isolados do processo complementam
essa prova. O teste HTTP abre os mesmos arquivos com o SQLite nativo do Rails e
com `rusqlite`, compilando o exemplo de inspeção do engine via Cargo offline.
Cobrir também limites do processo, término ao perder o pai, lock entre workers e
interrupção antes do commit operacional, além de adulteração de DDL ou conteúdo.
Completar os gates comuns e a skill. Próxima fase: 04.
