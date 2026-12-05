# Aproveitamento E Novo Aceite Da Fase 02

## Decisão

O produtor completo pertence aos dados; o hub recebe artefatos prontos. O
[relatório de validação existente](validation-02.md) permanece como evidência
das provas realizadas. Ele não aprova o novo contrato de recebimento.
H02 está pendente; [P01](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/01-producer-contract.md)
organiza os contratos e as transferências, o monólito modular e os acervos
sob `data/` antes de acrescentar a produção. O
[mapa do produtor](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/architecture.md)
define as fronteiras e os gates.

## Destino Dos Componentes

| Componente existente | Ação planejada | Aceite |
| --- | --- | --- |
| Validador, schemas de autoria e testes nos dados | Organizar no monólito modular e verificar fronteiras; acrescentar produção por fase | P01–P07 |
| Três acervos e caminhos de seus consumidores | Mover para `data/`, preservar bytes/IDs e ajustar comandos, licenças e testes | P01 |
| `contracts/catalog.sql` e `contracts/catalog-fields.json` deste plano | Transferir a origem única para os contratos do produtor; adaptar referências/testes | P01 |
| Precisão numérica e `pipeline/src/catalog_numbers.py` | Transferir helper/provas aplicáveis e integrá-los à projeção real | P01/P03 |
| Testes Rails/Rust de DDL, IDs, relações e digest | Preservar provas nativas, consumindo kit declarativo fixado | P01/H02 |
| Schemas de captura, revisão e seleção deste plano | Revisar para a CLI/API do produtor e transferir os pertinentes; retirar os demais | P01/P02 |
| Auditoria de consumidores do app | Usar na adaptação de consultas, referências e templates | H05/H06 |
| `ValidatorProcess`, `ValidatorContract` e launcher `validate.py` no hub | Retirar da integração operacional e dos testes específicos correspondentes | H03 |
| Locks/requirements e preparo do wheel do validador no hub | Retirar; o hub passa a fixar somente contratos de saída e fixtures | H02/H03 |
| Serviços Ruby de autoria, Markdown, captura e projeção editorial; `pipeline/` | Aproveitar apenas contratos/provas/controles necessários no produtor e remover do hub | P01–P07/H03 |
| API, Bearer, banco operacional, fila e controles de recebimento/artefatos úteis | Reutilizar e adaptar para pacotes prontos | H02/H03 |

Transferir a propriedade não significa copiar um segundo motor ou manter
compatibilidade. A mudança coordenada atualiza consumidores dos caminhos removidos.
O código público da autoria, a matriz relacional e a precisão não são refeitos
sem motivo; falha real encontrada pelos novos testes exige correção da causa.

## Ordem E Limites

1. P01 reorganiza módulos/acervos, verifica imports/layout, fixa contratos de
   saída, transfere DDL/matriz/provas e entrega kit declarado.
2. P02–P07 implementam e validam o produtor completo nos dados e sua imagem.
3. H02 testa manifestos, DDL e fixtures pelo Ruby/Rust, sem executar Python.
4. H03 ativa recebimento e remove os caminhos autorais do hub no mesmo corte.

Antes do corte, os testes existentes são evidência do código presente, não um
segundo contrato a preservar na implementação final. Não criar flags, aliases,
migrations ou leitores de formato substituído. A revisão documental não altera
código, SQL, schemas JSON, instalações, acervos ou bancos existentes.

H02 recebe novo relatório próprio de aceite. Os números do relatório existente
não são atribuídos a tarefas ainda pendentes. H03/H07 devem provar que runtime
e imagem do hub funcionam sem motor Python, fonte e checkout dos dados.
