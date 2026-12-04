# Validação Do Plano Com Motor Único

Revisão documental em 2026-12-04. Escopo: dependência do pacote de validação e
pontos de entrada, preservando as demais entregas do servidor.

## Contrato E Sequência

O [plano do motor](../../../../veterinary-clinic-data/docs/plans/knowledge-validator/README.md)
é executado primeiro no repositório de dados. Suas três fases entregam contratos,
extração e distribuição do pacote `vet-knowledge`. Depois, a fase 02 do servidor
fixa/testa a dependência e o DDL; a fase 03 ativa captura/build e remove as regras
autorais substituídas. A documentação de editorial e Docker respeita essa fronteira.

Schemas e regras de autoria pertencem ao pacote; JSONSchemer cuida dos contratos
operacionais Rails. Projeção, integridade do SQLite, objetos e proteção da saída
renderizada continuam responsabilidades dos respectivos produtores/consumidores.
O digest normativo do motor é distinto do fingerprint de entrega e da revisão.

## Verificação Documental

Conferir links locais, âncoras, sequência dos dois planos, cinco passos por fase,
estados pendentes, ausência de alterações de código/acervo e `git diff --check`
nos dois repositórios. O relatório deste trabalho fica em
`/tmp/knowledge-validator-plan-review.json`.

Resultado: **PASS** — 24 documentos, 253 links locais e 13 fases com os cinco
passos obrigatórios. Os índices/state indicam o motor fase 01, seguido da entrega
do pacote e das fases 02/03 do servidor. `git diff --check` passou nos dois
repositórios; as alterações estão limitadas a Markdown.

## Limites Da Evidência

O pacote, seu protocolo e os testes novos são entregas planejadas, ainda sem
aceite de implementação. A fase 01 do servidor mantém sua evidência de base Rails;
as fases 02–10 continuam pendentes. A
[validação da fonte](../../../../veterinary-clinic-data/docs/plans/knowledge-reform/validation-life-entry.md)
registra os testes existentes e não aprova o empacotamento ou a integração.

Os gates específicos e a skill validate-workspace serão executados nas fases
implementadas. A próxima execução está no [state](state.md).
