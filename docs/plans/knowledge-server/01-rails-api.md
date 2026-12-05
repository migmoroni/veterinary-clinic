# Fase 01 — Base Rails Local

Estado: concluída. Dependências: nenhuma.

## 1. Especificação

A API e o worker Rails operam localmente em processos separados. Active Record
registra operações; Active Job e Solid Queue persistem os trabalhos. O banco
operacional é distinto dos catálogos públicos e criado por DDL em banco vazio.

## 2. Contrato/Schema

Usar as versões de `apps/hub-server/mise.toml`, `Gemfile` e `Gemfile.lock`:
Ruby 4.0.10, Rails 8.1.4.1 e Bundler/RubyGems 4.0.20. Manter autenticação Bearer,
`no-store`, health/status e erros sem segredos. Raízes operacionais são externas e
disjuntas. A configuração de inbox e recebimento é fechada em H02/H03;
o aceite desta fase é restrito à infraestrutura já implementada.

O schema canônico inclui a fila oficial. Registro e enqueue usam a mesma
transação, com rollback em falha. Banco não é preparado no boot; não há migrations.
Usar Solid Queue também nos testes de persistência.

## 3. Teste

Provar autorização, configuração inválida, rollback do enqueue, reinício do web,
execução posterior pelo worker real e ausência de segredos nas respostas.

## 4. Implementação Mínima

Reutilizar a base presente em `apps/hub-server`. Sua revisão segue os contratos
comuns e não recria outra API, scheduler ou banco de autoria.

## 5. Quality Gate

Em `apps/hub-server`:

```sh
mise exec -- bin/rails test test/integration/platform_test.rb test/jobs/persistent_queue_test.rb
```

A [validação dos dados](../../../../veterinary-clinic-data/docs/plans/knowledge-reform/validation-life-entry.md)
registra também o gate geral do workspace e os testes atuais do hub em PASS.
Isso aprova a infraestrutura, sem afirmar integração da fonte reformada.
Próxima execução global: [P01 do produtor](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/01-producer-contract.md).
Após P07, executar [H02](02-package-contract.md).
