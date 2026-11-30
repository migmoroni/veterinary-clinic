# Fase 01 — API Rails Local

Dependências: nenhuma. Esta é a primeira fase de implementação.

## Contexto E Regras Comuns

Ler o [índice](README.md), o [estado](state.md) e os [contratos](contracts.md).
Após o gate específico, cumprir os [gates comuns](contracts.md#disciplina-e-gates-comuns),
incluindo a skill `$validate-workspace`, e atualizar o state.

## 1. Especificação

Criar `apps/hub-server` como API Rails executável na máquina do autor. A primeira
entrega já inclui web, Active Record, SQLite operacional, Active Job e Solid
Queue persistente. Declarar versões de Ruby, Rails, gems e RuboCop, com lockfile e
procedimento reproduzível. A operação inicial é via HTTP; interface gráfica não
é requisito desta fase. O modo API usa as convenções do
[Rails para APIs](https://guides.rubyonrails.org/api_app.html).

## 2. Contrato/Schema

Fechar configuração, `GET /up`, `GET /admin/status`, autenticação do operador e
respostas de erro. Escolher explicitamente a organização dos bancos do hub/fila
e a política de transação/enfileiramento. SQLite é o armazenamento operacional;
não contém os catálogos. Usar schemas canônicos e constraints para bancos novos.
A fila deve funcionar também no ambiente local, conforme o
[Solid Queue](https://github.com/rails/solid_queue).

## 3. Teste

Provar boot, acesso autorizado/não autorizado, configuração inválida e ausência
de segredos nas respostas. Um job definido somente no teste é enfileirado com o
worker parado, sobrevive ao reinício do processo web e é executado pelo worker
real depois. O teste usa o backend persistente, não o adapter de teste em memória.
Conferir falha de conexão e falha de enfileiramento sem resposta falsa de sucesso.

## 4. Implementação Mínima

Criar a aplicação API, configuração, schemas, autenticação e health/status.
Documentar como iniciar/parar web e `bin/jobs`, preparar bancos vazios e executar
testes com bancos temporários. Manter secrets e arquivos operacionais fora do Git.
Não implementar DuckDB nem endpoints fictícios de geração nesta fase.

## 5. Quality Gate

```sh
bin/rails test test/integration/platform_test.rb test/jobs/persistent_queue_test.rb
```

Exigir fila real e processos distintos na prova de persistência. Completar os
gates comuns e a skill antes de marcar a API como pronta. Próxima fase: 02.
