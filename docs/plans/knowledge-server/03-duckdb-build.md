# Fase 03 — Captura Composta E Build DuckDB Pelo Worker

Estado: pendente. Dependência: [02](02-source-revisions.md) aprovada.
Ler [state](state.md), [contratos](contracts.md), o
[SQLite aprovado](sqlite-contract.md) e a [matriz de campos](contracts/catalog-fields.json).

## 1. Especificação

Ativar o contrato aprovado no fluxo real: API → Solid Queue → captura composta
imutável → DuckDB → SQLite localizado → release consultável. O primeiro aceite
usa taxonomias compartilhadas e `knowledge-test`, em `pt-BR` e `en-US`.
Todos os perfis têm projeção explícita desde este corte operacional.

## 2. Contrato/Schema

Usar a instalação fixada de `vet-knowledge` e instalar o DDL canônico do hub.
Fechar config, revisão, requisições, protocolo do filho, relatório e metadados
de release. Versão/hash do motor, digest normativo e protocolo acompanham a revisão
e o relatório do build, separados da identidade do conteúdo localizado.
`HUB_SOURCE_ROOT` contém as raízes irmãs; a requisição escolhe somente o editorial.

Gerar o inventário técnico durante a captura, incluindo bytes, hashes e arquivos
necessários ao conjunto. Conferir origem antes/depois e o snapshot fechado.
A captura invoca o motor em autoria; o build invoca o mesmo motor para publicação
da seleção em cada locale, sempre sobre os arquivos capturados. Ambos preservam
os diagnósticos e falham se a identidade instalada não corresponder ao lock.
Um rascunho fora da seleção pode existir; dado inválido ou dependência faltante falha.

DuckDB 2.0.1 lê listas de `_entity.json` originais em lotes com tipos explícitos.
Python 3.14.10 e `sqlite3` inserem os resultados no DDL aprovado. JSONL, arrays
normalizados em disco ou outra árvore intermediária não participam da operação.
Tabelas temporárias internas são detalhes limitados do processamento SQL.

Supervisão mantém lock, timeout, limites, cancelamento, encerramento ao perder o
worker e recuperação de staging. Rename e commit operacional fecham a release;
existência de diretório não representa sucesso. Proveniência é externa ao SQLite.

## 3. Teste

Pela API/worker reais, capturar as duas raízes, executar o build e abrir os
mesmos SQLite com Rails e rusqlite. Conferir os 13 perfis, relações, locale,
valores, ausência de inferência pela pasta e os testemunhos de joins dos dados.

Recusar mistura de editoriais, colisão de IDs, fonte alterada, symlink, traversal,
placeholder, arquivo especial, contrato incompatível e seleção incompleta.
Mover pastas/reordenar chaves preserva IDs e digest lógico. Alterar apenas uma
tradução preserva o outro locale. Cobrir queda, timeout, disco, repetição,
cancelamento e interrupção entre filesystem e banco operacional. Comprovar pelo
worker real a identidade executada e a propagação dos diagnósticos da autoria.
Rodar em ambiente com pacote instalado e sem código do checkout de dados.

## 4. Implementação Mínima

Adequar em conjunto os serviços atuais de captura, requisições, leitores,
fixtures, pipeline, SQL, auditoria e verificadores dos artefatos. Remover os
contratos operacionais substituídos e suas rotinas, incluindo as regras de
autoria/publicação em Ruby e seus parsers/verificadores sem outra responsabilidade.
Manter testes de comportamento da fonte executando o pacote, sem copiar suas
regras ou manter comparação operacional entre dois validadores. Reutilizar a infraestrutura
Rails, os controles de filesystem/processo e os drivers já declarados.

O aceite compara a projeção às fontes originais e reabre o SQLite para conferir
DDL, FKs, integridade e digest lógico. Documentos e descritores conhecidos pela
fonte atravessam esse primeiro build; a fase 04 fecha a cobertura editorial e de
mídia antes da publicação. Atualizar os comandos operacionais e guias do hub.

## 5. Quality Gate

Em `apps/hub-server`:

```sh
mise exec -- bin/rails test test/integration/source_revisions_test.rb test/services/source_conformance_test.rb test/services/validator_process_test.rb test/integration/builds_test.rb test/jobs/knowledge_build_job_test.rb test/services/build_protocol_test.rb test/services/pipeline_process_test.rb
pipeline/.venv/bin/python -m unittest discover -s pipeline/tests -p 'test_*.py'
```

Usar fixtures atuais e comprovar a descoberta/execução dos testes. O gate exige
API, fila e filho reais. Completar os [gates comuns](contracts.md#disciplina-e-gates-comuns).
Próxima fase: [04](04-markdown-and-media.md).
