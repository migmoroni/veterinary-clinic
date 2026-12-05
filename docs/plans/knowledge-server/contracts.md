# Contratos Comuns Do Hub De Conhecimento

## Invariantes E Fronteiras

1. `veterinary-clinic-data` é proprietário do motor completo, contratos autorais,
   projeções DuckDB, DDL SQLite, documentos, mídias e geração de deltas.
2. Rails mantém API, autenticação administrativa, Active Record, Active Job,
   Solid Queue, recebimento, verificação, releases, publicação e downloads.
3. A fronteira é o [pacote fechado](../../../../veterinary-clinic-data/docs/knowledge-artifact-contract.md).
   O hub não lê JSON/Markdown autorais, instala o validador, inicia DuckDB ou
   gera conteúdo sob demanda de clientes. O gerador executa independentemente.
4. Recebimento e publicação são operações distintas. Apenas bytes registrados,
   completos, compatíveis e verificados podem compor uma publicação.
5. Um catálogo por idioma preserva IDs e relações. Objetos de mídia são externos,
   imutáveis e deduplicados por hash. O app instala somente os pacotes necessários.
6. O executável é construído sem catálogo. Conhecimento é obtido depois e usado
   offline; updates não escrevem nos bancos privados nem remodelam templates aplicados.
7. Duas imagens independentes compartilham apenas artefatos por armazenamento
   explícito. Ensaio local precede VPS. CI de executáveis/R2/site é outra iniciativa.

O [Meta-Harness](../../meta-harness-simple.md) e [AGENTS.md](../../../AGENTS.md)
regem a execução. O escopo não inclui sincronização de nuvem, prontuários em
servidor, billing, CMS, deploy remoto ou instalação automática de dependências.

## Topologia E Dependências

```text
veterinary-clinic-data/             motor, fonte e contrato de saída
  data/                            três acervos e licença de conteúdo
  src/vet_knowledge/                monólito modular Python, validação e produção
  Dockerfile                       imagem do produtor finito
apps/hub-server/
  app/controllers/                 administração e distribuição
  app/models/                      execuções, recebimentos, releases e fila
  app/jobs/                        recebimento, verificação e publicação
  app/services/knowledge/           arquivos, contratos e coordenação Rails
  contracts/                       API e recursos declarativos fixados de saída
  test/                            fixtures de artefatos e integração nativa
  Dockerfile                       imagem Rails, usada por web e worker
  config/deploy*.yml                Kamal do hub
<inbox configurada>/               pacotes prontos, somente leitura pelo hub
<estado configurado>/              banco/fila, staging, objetos e releases do hub
packages/engine/                   instalação, consultas e atualização do app
packages/core-local/               queries e referências privadas
packages/app-services/             coordenação dos estados do app
```

Setas significam depende de:

```mermaid
flowchart TD
    API[Controllers Rails] --> JOB[Active Job e Solid Queue]
    JOB --> SERVICE[Recebimento e publicação]
    SERVICE --> MODEL[Registros operacionais]
    SERVICE --> CONTRACT[Contrato declarativo de artefatos e SQLite]
    ENGINE[Engine e storage do app] --> CONTRACT
    APP[Serviços e componentes do app] --> ENGINE
    PRODUCER[Produtor nos dados] --> CONTRACT
```

O [mapa modular do produtor](../../../../veterinary-clinic-data/docs/plans/knowledge-producer/architecture.md)
define módulos, propriedade e acervos sob `data/`; sua implementação pertence a P01.
O kit de contratos vem do produtor com versão/hash e testes de conformidade.
A materialização no monorepo é explícita; schemas/DDL não são editados aqui como
segunda fonte. O hub usa Ruby e seu driver SQLite nativo, sem wheel, Python,
DuckDB, imports de checkout irmão ou código montado da fonte. Build da imagem
recebe dependências preparadas; runtime não instala nem busca contratos na rede.

## Configuração E Recebimento

`HUB_INBOX_ROOT` aponta à área confiável de entregas prontas, montada somente
leitura. `HUB_STATE_ROOT` é gravável, externa e disjunta. A operação administrativa
informa apenas ID de entrega sob essa raiz; não recebe path, comando ou URL.
Fonte editorial e workspace do produtor não são montados no hub.

Fechar em H02 os schemas da requisição e estados: queued, running, succeeded,
failed/cancelled conforme as operações efetivas. Idempotência vincula chave e
pedido canônico; registro/enqueue são transacionais com Solid Queue persistente.
Conferir limites e recusar query params/campos desconhecidos na administração.

| Recurso planejado | Responsabilidade | Fase |
| --- | --- | --- |
| `GET /up`, `GET /admin/status` | Saúde e estado administrativo | H01/H03 |
| `POST /admin/receipts` | Enfileirar recebimento por ID da entrega | H03 |
| `GET /admin/runs/:id` | Estado/diagnóstico operacional sem segredos | H03 |
| `GET /admin/releases/:id` | Metadados da release verificada | H03 |
| `POST /admin/publications` | Promover uma release registrada | H04 |
| `GET /knowledge/manifest` | Disponibilidade, locale e compatibilidade | H04 |
| `GET /knowledge/artifacts/:id` | Bytes imutáveis publicados | H04 |

Bearer administrativo, `no-store`, permissões, limites e erros sem caminhos
absolutos/segredos permanecem obrigatórios. Rotas/configurações de captura e
build autorais são retiradas em H03; não manter aliases ou duas operações concorrentes.

## Verificação E Atomicidade

Conferir versão de formato/schema, manifesto canônico, ID, inventário, nomes,
tamanhos, hashes, locales, objetos, licenças e disponibilidade das bases/destinos
dos deltas. Não confiar em timestamp, nome de arquivo, extensão ou flag ready.
Validar caminhos, symlinks, traversal, arquivos especiais, limites e alterações
durante a leitura/cópia. Dados recebidos não fornecem SQL executável ou código.

Copiar em fluxo para staging próprio; deduplicar objetos por bytes verificados.
Reabrir SQLite com driver nativo somente leitura e conferir DDL, versões,
metadados, integridade, FKs e digest conforme o contrato. Segurança da exibição
continua responsabilidade dos consumidores; não repetir validade autoral em Ruby.

Sincronizar e fechar os arquivos antes de registrar sucesso. H03 define a ordem
filesystem/transação, recuperação de órfãos e idempotência sem presumir transação
distribuída. Falha nunca disponibiliza release parcial. Após recebimento, a
remoção da inbox ou da máquina produtora não afeta os bytes registrados no hub.

## Publicação E Atualização

O hub mantém manifesto público assinado, canal, sequência, compatibilidade,
locales, snapshots/deltas e objetos. O manifesto de entrega do produtor é outra
estrutura. Credenciais de publicação e chaves privadas não chegam ao gerador/app.
Algoritmo/biblioteca de assinatura exigem escolha fundamentada e checkpoint.

Downloads não geram pacotes, deltas ou consultas à autoria. Seleção de atualização
usa a base instalada e as rotas recebidas. Primeira instalação, base fora da
janela, schema incompatível ou delta inadequado usam snapshot compatível segundo
o contrato. Retenção preserva as bases, destinos e objetos necessários às rotas
publicadas. O produtor é proprietário do codec e dos testes A/B/C de geração.

O teste de origem demonstrativa permanece identificável. Não promover conteúdo
de `knowledge-test` como oficial por inferência. Licenças/atribuições conservam
a origem; a validação técnica não certifica fatos clínicos dos exemplos.

## Consumo E Banco Privado

O [contrato SQLite](../../../../veterinary-clinic-data/docs/knowledge-sqlite-contract.md)
define os 13 perfis, números exatos, IDs globais/locais e digest por locale.
A [auditoria do app](app-consumers.md) identifica DDLs, tipos, queries e serviços
a ajustar em H05. Sem JSON universal substituindo relações e sem arredondar
valores clínicos para DOUBLE/REAL.

Referências privadas guardam IDs públicos como texto, sem FK entre arquivos.
Retirada de entidade preserva ID e fatos; resolver ausência não significa
inventar equivalência ou apontar para outra entidade. H05 fecha UI e restrições
de novas ações sem o conteúdo necessário. Nenhuma migration é inferida.

Aplicar `clinical.protocol` materializa estrutura, IDs, etapas e períodos
privados. A proveniência opcional não controla essas instâncias. Atualizar,
editar ou retirar o template mantém instâncias independentes. Atualização
pública isolada não escreve nos bancos privados. Ver [ADR 004](adr/004-catalog-and-private-references.md).

## Imagens, Recursos E Restrições

P07 entrega imagem do produtor. H07 entrega imagem Rails/Kamal e ensaio integrado.
Web e worker usam a mesma imagem Rails em containers distintos; o produtor usa
outra imagem e termina ao concluir a tarefa. Assim, duas imagens podem ocupar
três containers durante uma geração. Mesma VPS é uma topologia permitida.

O operador inicia a tarefa de geração; a integração é a inbox. Não montar o
socket Docker no hub, criar uma API do produtor ou acrescentar agendamento
remoto neste plano. Recriar containers conserva bancos e artefatos persistentes.

Antes de implementar, fixar budgets do recebimento/publicação/download: bytes,
arquivo, contagens, tempo, disco, concorrência e RSS. Medir web/worker separados;
streaming não elimina verificação. Usar entregas de escala de P05/P07, sem exigir
Python/fonte no ambiente de runtime do hub. Excesso é falha, não ajuste automático.

- Sem migrations, backfills, conversores, fallback autoral, aliases ou flags de transição.
- Sem motor autoral, projeções DuckDB ou parser Markdown de autoria no Rails.
- Sem dependência Python/DuckDB em runtime/imagem do hub ou app.
- Sem builds síncronos em HTTP, fila em memória ou geração durante download.
- Sem acervo em Active Record, dados/segredos/imagens editoriais no Git do monorepo.
- Sem catálogo inicial ou gerador no executável do app.
- Sem tipos soltos, supressões, testes ignorados ou zero testes como aprovação.

## Disciplina E Gates Comuns

Cada fase valida contrato antes da lógica; ao concluir uma substituição, adaptar
consumidores/fixtures e remover o caminho substituído no mesmo escopo. H03 é o
corte operacional: recebimento atual e remoção das rotinas de fonte/build Python.
Não herdar aprovação da integração do validador para essa nova fronteira.

Testes usam artefatos externos preparados e estados/segredos efêmeros. Quando
provam fila, HTTP, persistência, falhas ou containers, usar os componentes reais.
Casos ausentes, obrigatórios ignorados ou toda a integração simulada falham.
Kit/fixtures são preparados por comando explícito; runtime/gates não instalam
dependências nem geram dados autorais implicitamente.

Executar testes específicos e concluir implementações com a
[skill validate-workspace](../../../.agents/skills/validate-workspace/SKILL.md).
Os 14 comandos gerais, incluindo Rails, são obrigatórios. Ferramentas ausentes,
novas dependências e correções obedecem aos checkpoints e autorizações vigentes.
Atualizar state e relatório da fase com comandos/resultados/limites da evidência.
Esta revisão documental usa [validation-plan.md](validation-plan.md); não simula
aceite de código, imagem, SQLite produzido ou publicação.
