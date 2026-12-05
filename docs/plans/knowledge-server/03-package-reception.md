# H03 — Recebimento Operacional De Pacotes

Estado: pendente. Dependência: [H02](02-package-contract.md).
Ler [state](state.md) e [contratos](contracts.md).

## 1. Especificação

Ativar API → Solid Queue → recebimento/verificação → release registrada.
O hub opera somente sobre pacotes concluídos. Na mesma entrega, retirar sua
captura autoral, validação de domínio, projeções e execução Python/DuckDB.

## 2. Contrato/Schema

`POST /admin/receipts` exige Bearer, JSON fechado e Idempotency-Key; informa
`artifactSetId` sob `HUB_INBOX_ROOT`. Resolver somente o ID validado. Não aceitar
paths, links remotos ou descobrir por data o pacote mais recente.

Fechar schema canônico de runs/recebimentos/releases, transação de enqueue,
idempotência, concorrência, cancelamento e budgets. Banco novo usa DDL, sem
migrations ou conversão de estados existentes. Falta de pacote não cria sucesso.

Copiar arquivos verificados em fluxo para staging do hub, deduplicar objetos,
reabrir SQLite nativo e fechar sua própria cópia. Definir ordem fsync/rename/
commit, retomada/repetição e limpeza de órfãos. Incompleto nunca é publicável;
a inbox pode ser removida após sucesso sem afetar a release registrada.

## 3. Teste

Percorrer a API e o worker reais com artefatos externos de P07 e estado efêmero.
Cobrir enfileirar com worker parado, reiniciar processos, duas recepções iguais,
chave reaproveitada com payload diferente, cancelamento, disco, limites e
alteração/corrupção durante a cópia. Injetar interrupções antes/depois do rename
e do commit; não promover órfão nem duplicar release.

Excluir o acesso à fonte, checkout dos dados e Python no ambiente de runtime
do ensaio. Verificar remoção das rotas de captura/build, do requisito de raiz
autoral e das dependências/serviços substituídos. Medir recebimento de pacote
de escala e responsividade do status, sem gerar os dados dentro do worker.

## 4. Implementação Mínima

Adaptar controllers, models, jobs, config, DDL, filesystem, verificadores e guias.
Remover `pipeline/`, preparo/instalação do validador e regras Ruby de autoria/
Markdown/SQL sem outra responsabilidade; retirar dependências exclusivas após
conferir todos os usos. Manter controles de arquivos e integridade necessários
ao recebimento. Atualizar fixtures/testes e comandos operacionais conjuntamente.
O [mapa da fase 02](phase-02-review.md) define os itens já aproveitados nos dados.

## 5. Quality Gate

Em `apps/hub-server`, criar e executar:

```sh
mise exec -- bin/rails test test/integration/package_receipts_test.rb test/jobs/knowledge_receipt_job_test.rb test/integration/package_receipt_scale_test.rb test/integration/producer_independence_test.rb
```

Exigir fila/processos/arquivos reais, contagens e orçamentos completos. Completar
os [gates comuns](contracts.md#disciplina-e-gates-comuns).
Próxima: [H04](04-publication.md).
