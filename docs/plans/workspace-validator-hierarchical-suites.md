# Plano: Composição De Suítes Do Workspace Validator

## Objetivo

Estruturar as validações como uma composição declarativa de suítes, permitindo
que uma suíte execute checks diretamente ou componha outras suítes. A
configuração pode formar árvores ou grafos acíclicos com referências
compartilhadas. Essa organização não introduz no `workspace-validator`
conhecimento sobre Svelte, TypeScript, Rust, Git, persistência ou qualquer
domínio do workspace consumidor.

Cada suíte também pode declarar o diretório de trabalho que delimita o contexto
de seus descendentes. O diretório é relativo à raiz do workspace, pode ser
substituído por uma suíte filha e usa a raiz quando nenhuma declaração
aplicável existe. Checks não declaram diretório: cada execução usa o contexto da
suíte folha que a contém. Assim, o mesmo check pode validar regiões diferentes
sem incorporar ao motor significados como `knowledge`, `frontend` ou qualquer
outra divisão do perfil consumidor.

Como referência de organização, os exemplos usam o nível `0` para suítes folha,
os níveis `1` e `2` para contextos temáticos ou regionais e o nível `3` para o
validador geral. Esses significados pertencem exclusivamente ao perfil: o motor
conhece apenas suítes, referências, checks e níveis derivados.

O nível é calculado de baixo para cima a partir dos descendentes e não muda
quando a suíte é selecionada diretamente ou reutilizada por outro pai. Durante
a execução interativa, cada suíte do caminho ativo possui sua própria barra de
progresso. A quantidade de barras acompanha as suítes do caminho ativo. Os
checks alimentam a barra da suíte folha e não criam barras próprias.

```text
Validação geral                         suíte de nível 3
├── Contexto A                          contexto de nível 2
│   └── Contexto B                      contexto de nível 1
│       └── Suíte específica            suíte folha de nível 0
└── Contexto C                          contexto de nível 2
    └── Contexto B                      referência compartilhada de nível 1
```

A projeção acima contém referências convergentes para `Contexto B`. A suíte e
seus descendentes possuem uma única definição, execução e resultado; cada
contexto que os referencia reutiliza esses resultados em seu próprio resumo.

## Resultado Esperado

Ao concluir este plano:

- `.validation/config.json` é a única fonte da composição, dos nomes, das
  descrições e da ordem das suítes;
- uma suíte folha contém checks e uma suíte composta contém suítes filhas;
- uma suíte nunca mistura checks e suítes filhas;
- somente suítes podem declarar diretórios de trabalho relativos à raiz;
- a ausência de diretório aplicável usa o `workspaceRoot`;
- herança e substituição produzem um único diretório efetivo por ID de suíte;
- o grafo de suítes é validado quanto a referências, ciclos, forma e
  dependências, caminhos e diretórios efetivos antes de qualquer subprocesso;
- um verificador de saúde único valida a configuração antes de execução,
  listagem ou explicação;
- uma configuração inválida encerra com erro de configuração e não produz
  execução parcial;
- a CLI oferece um comando dedicado para validar toda a configuração sem
  executar checks;
- qualquer suíte pode ser selecionada diretamente pela CLI;
- `package.json` expõe somente `validate` como entrada pública do validator e
  encaminha a seleção de suíte e as opções para a própria ferramenta;
- o executor percorre a composição em ordem determinística e executa cada check
  uma vez em cada suíte folha distinta que o referencia;
- referências convergentes à mesma suíte reutilizam seu resultado e não
  repetem seus subprocessos;
- o mesmo ID de check em suítes folhas diferentes produz execuções e resultados
  independentes, mesmo quando programa e argumentos coincidem;
- IDs diferentes executam separadamente, mesmo quando declaram o mesmo comando
  e os mesmos argumentos;
- o terminal exibe todas as barras das suítes do caminho executado;
- o check ativo aparece na mensagem da barra da suíte folha;
- cada suíte concluída apresenta resultado, duração e totais por estado;
- o relatório JSON normaliza suítes por ID e identifica resultados de checks
  pelo contexto de execução da suíte folha;
- o resultado sintético `repository.integrity` possui contrato próprio dentro
  de `RepositoryReport` e contribui uma única vez para o resumo geral;
- o relatório JSON usa `workspaceRoot: "."` e caminhos relativos portáveis;
- `list --tree` e `explain` permitem compreender a composição sem abrir o JSON;
- o crate continua genérico, síncrono, sequencial e reutilizável;
- as validações existentes mantêm sua finalidade e cobertura efetiva; ajustes
  de argumentos servem somente para executar essa mesma garantia no diretório
  declarado;
- nenhum novo executor externo ou dependência Rust é necessário.

## Princípios Da Solução

### Motor Agnóstico

O crate conhece somente estes conceitos:

- ferramenta;
- check;
- suíte folha;
- suíte composta;
- seleção de execução;
- dependência entre checks;
- composição entre suítes;
- diretório de trabalho declarado e efetivo da suíte;
- execução contextual de check;
- progresso;
- estados e relatórios.

Identificadores como `frontend`, `svelte`, `rust`, `knowledge` e `git` existem
somente no perfil consumidor. O código Rust não contém listas de stacks,
contextos, frameworks ou comandos próprios deste repositório.

### Composição Declarativa

Existem duas formas válidas de suíte:

```text
suíte folha     -> possui um ou mais checks e nenhuma suíte filha
suíte composta  -> possui uma ou mais suítes filhas e nenhum check direto
```

Essa separação elimina ambiguidades de ordem, contagem e agregação. Uma suíte
composta avança quando uma filha termina. Uma suíte folha avança quando um
check termina.

As referências formam um DAG. A mesma suíte pode integrar mais de um contexto,
e o mesmo check pode integrar mais de uma suíte folha. Árvore é apenas uma
projeção possível desse grafo para inspeção e apresentação. O motor não impõe
taxonomia, propriedade exclusiva ou relacionamento pai único aos elementos
declarados pelo consumidor.

O ID da suíte determina identidade, memoização e reutilização. O ID do check
determina somente a identidade da definição declarativa do comando. Cada
execução de check pertencente a uma suíte usa a chave estruturada
`(leaf_suite_id, check_id)`. Uma seleção direta de check usa um contexto direto
próprio.

Não deduplicar execuções de checks entre suítes por ID, programa, diretório,
argumentos ou conteúdo equivalente. Quando dois contextos precisam exatamente
da mesma execução e do mesmo resultado, eles compartilham a suíte folha que a
possui. Quando precisam aplicar a mesma definição em escopos distintos, usam o
mesmo check em suítes folhas diferentes.

### Execução Sequencial

As suítes filhas e os checks são executados sequencialmente na ordem declarada.
Uma falha não encerra checks ou suítes independentes. `dependsOn` continua
determinando exclusivamente quando um check precisa ser marcado como
`SKIPPED`.

Não introduzir paralelismo. Os comandos do workspace compartilham diretórios de
build, caches e artefatos intermediários.

### Contrato Atual Único

O contrato da configuração e do relatório usa `schemaVersion: 2`. O loader
aceita somente essa versão, os schemas publicados representam somente essa
versão e as fixtures usam somente a forma canônica definida neste plano.

## Contrato Da Configuração

### Semântica Dos Níveis

O resolvedor do plano calcula o nível de cada suíte de baixo para cima:

```text
nível(suíte folha)    = 0
nível(suíte composta) = 1 + máximo(nível de cada filha)
```

Fases operacionais e checks não contam como níveis de suíte. Uma suíte composta
pode referenciar ramos com quantidades diferentes de níveis; seu nível usa o
maior nível entre as filhas. Por isso, uma aresta pode saltar números na
projeção sem tornar a configuração inválida.

Não adicionar à configuração campos como `level`, `context`, `stack`,
`category` ou `parentId`. O nível é a posição da suíte em relação aos próprios
descendentes, e não uma propriedade fornecida pelo usuário. O significado de
cada composição vem de `id`, `label`, `description` e das relações declaradas
pelo perfil consumidor.

### Diretórios De Trabalho

`workspaceRoot` é a única âncora física da configuração. Somente suítes aceitam
`workingDirectory` opcional, sempre interpretado como caminho relativo a essa
âncora. `CheckConfig` não possui esse campo.

As regras de resolução são:

1. uma suíte com `workingDirectory` explícito usa esse diretório;
2. uma suíte sem o campo herda o diretório efetivo de seus pais;
3. uma suíte sem o campo e sem pais usa o `workspaceRoot`;
4. quando uma suíte sem o campo possui mais de um pai, todos os diretórios
   herdados devem resolver para o mesmo caminho;
5. todo check executado por uma suíte folha usa o diretório efetivo dessa folha;
6. `check <check-id>` e seu fechamento de dependências usam o `workspaceRoot`,
   pois não pertencem a uma execução de suíte.

A herança é transitiva e altera somente o contexto de execução. Cada suíte
filha conserva sua própria definição, ordem, checks e suítes descendentes, mas
usa o diretório efetivo recebido da mãe enquanto não declarar outro. Em uma
cadeia `A -> B -> C`:

```text
A declara workingDirectory: apps/vet-app
B não declara workingDirectory              -> efetivo: apps/vet-app
C não declara workingDirectory              -> efetivo: apps/vet-app
```

Se `B` declarar `workingDirectory: tools/example`, esse caminho passa a ser o
diretório efetivo de `B` e o contexto herdado por `C`. Portanto, todo check de
uma folha opera com o contexto resolvido pela cadeia de suítes que a contém,
sem obter outro `cwd` da definição do check ou do diretório usado para chamar a
CLI.

Valores explícitos de `workingDirectory` são sempre relativos ao
`workspaceRoot`; eles substituem o contexto herdado e não são concatenados ao
diretório do pai. O caminho `.` representa a própria raiz. Caminhos absolutos,
componentes que escapem por `..`, bytes NUL, arquivos no lugar de diretórios e
resoluções por symlink para fora do workspace são inválidos.

A resolução acontece sobre o documento integral depois da validação do DAG.
Ela produz um diretório canônico e independente da seleção para cada ID de
suíte. Uma suíte compartilhada por pais com contextos diferentes precisa
declarar seu próprio `workingDirectory`. Isso conserva a identidade, a
memoização e o resultado único da suíte.

Uma seleção direta de suíte usa o mesmo diretório efetivo derivado para ela. Uma
seleção direta de check usa sempre a raiz, independentemente das suítes que
também referenciam sua definição. Não recalcular diretórios com base no local
pelo qual a CLI foi invocada.

Internamente, representar cada diretório resolvido por seu caminho absoluto
canônico e por sua forma relativa normalizada ao `workspaceRoot`. A primeira é
usada para iniciar o subprocesso e comprovar contenção; a segunda aparece na
CLI e nos relatórios da suíte. A execução de check referencia sua suíte folha e
o runner consulta nela o diretório efetivo, sem copiar esse valor para a
definição, o plano ou o resultado do check. Não serializar caminhos absolutos
específicos da máquina.

Exemplo de contexto e substituição:

```json
{
  "suites": [
    {
      "id": "knowledge",
      "label": "Conhecimento",
      "description": "Valida as fontes e ferramentas de conhecimento.",
      "suites": ["knowledge.editorial", "knowledge.builder"]
    },
    {
      "id": "knowledge.editorial",
      "label": "Fonte editorial",
      "description": "Valida a fonte editorial canônica.",
      "workingDirectory": ".",
      "checks": ["knowledge.editorial.audit"]
    },
    {
      "id": "knowledge.builder",
      "label": "Knowledge Builder",
      "description": "Valida o compilador dos artefatos de conhecimento.",
      "workingDirectory": "tools/knowledge-builder",
      "checks": ["knowledge.builder.lint", "knowledge.builder.tests"]
    }
  ]
}
```

Nesse exemplo, `knowledge` usa a raiz por não declarar diretório,
`knowledge.editorial` permanece ancorada nela porque seu comando resolve os
caminhos editoriais a partir do workspace, e `knowledge.builder` usa a raiz do
próprio crate. Em uma composição cujo pai e suas filhas compartilham a mesma
raiz operacional, apenas o pai precisa declarar o campo e as filhas podem
herdá-lo. Se uma suíte de repositório for compartilhada com outros contextos,
ela pode declarar `.` para permanecer ancorada na raiz.

Exemplo de uma definição aplicada a dois escopos:

```text
check source.validate

suite knowledge.source
├── workingDirectory: data/knowledge
└── source.validate                         execução 1

suite knowledge.fixtures
├── workingDirectory: tools/knowledge-builder/fixtures
└── source.validate                         execução 2
```

As duas execuções são independentes. Para executar `source.validate` somente
uma vez e compartilhar seu resultado, ambos os contextos referenciam uma mesma
suíte folha proprietária em vez de criarem duas folhas.

`workingDirectory` define o `cwd` do subprocesso, mas não cria sandbox nem
restringe os arquivos que o programa consegue abrir. A cobertura exata de um
escopo depende também do comando e de seus argumentos. Quando uma validação
precisar de dois diretórios independentes, representá-los por suítes folha
distintas, em vez de executar implicitamente o mesmo check várias vezes.
Não criar `workingDirectories`, globs de diretório ou repetição automática por
pasta: cada suíte possui no máximo um `cwd` efetivo. O mesmo check pode aparecer
nas duas folhas e será executado uma vez em cada contexto.

### Descrição Dos Checks

Adicionar `description` obrigatório e não vazio a `CheckConfig`. O campo explica
a garantia fornecida pelo check e o significado de sua reprovação. `label`
permanece como nome curto para terminal e relatório.

```json
{
  "id": "frontend.svelte.static",
  "label": "Análise estática Svelte",
  "description": "Valida componentes Svelte e os tipos alcançados pela configuração do aplicativo.",
  "toolId": "pnpm",
  "args": ["check"],
  "requiresTools": [],
  "dependsOn": [],
  "timeoutSeconds": 900
}
```

O executor não interpreta `description`. O campo é usado por `list`, `explain`
e pelos relatórios. `workingDirectory` não pertence ao contrato do check e é
recusado como propriedade desconhecida. O ID `repository.integrity` permanece
reservado ao resultado sintético e não pode ser declarado como check.

### Suíte Folha

```json
{
  "id": "frontend.svelte",
  "label": "Svelte",
  "description": "Valida estaticamente o código Svelte do workspace.",
  "workingDirectory": "apps/vet-app",
  "checks": ["frontend.svelte.static"]
}
```

Regras:

- `checks` contém ao menos um ID;
- IDs são únicos dentro da suíte;
- todos os checks referenciados existem;
- a suíte não possui a propriedade `suites`;
- `workingDirectory` é opcional e segue a resolução canônica do documento;
- o fechamento transitivo de `dependsOn` de cada check está contido na mesma
  suíte folha;
- cada dependência aparece antes de seu consumidor.

A última regra torna toda suíte folha executável isoladamente.
Dependências são satisfeitas somente por execuções anteriores dentro da mesma
folha. Uma execução do mesmo check em outra suíte não satisfaz `dependsOn`.

### Suíte Composta

```json
{
  "id": "frontend",
  "label": "Frontend",
  "description": "Valida análise estática, testes e build do frontend.",
  "workingDirectory": "apps/vet-app",
  "suites": [
    "frontend.svelte",
    "typescript.tests",
    "frontend.build"
  ]
}
```

Regras:

- `suites` contém ao menos um ID;
- IDs são únicos dentro da suíte;
- todas as suítes referenciadas existem;
- a suíte não possui a propriedade `checks`;
- `workingDirectory` é opcional e fornece o contexto herdado pelas filhas que
  não o substituem;
- a ordem da lista é a ordem de execução;
- a composição não forma ciclos.

Uma suíte composta não inicia subprocesso diretamente. Seu diretório existe
como contexto declarativo e padrão para os descendentes.

### Forma Estrita

Representar a forma folha ou composta no schema com `oneOf`. A validação Rust
também comprova a exclusividade para produzir erros objetivos, incluindo o ID
da suíte e a regra violada.

Recusar:

- suíte sem `checks` e sem `suites`;
- suíte com ambos os campos;
- coleção vazia;
- referência inexistente;
- ID repetido dentro do mesmo array imediato de `checks` ou `suites`;
- autorreferência direta ou indireta;
- dependência de check ausente da suíte folha;
- dependência posicionada depois do consumidor;
- descrição ou label em branco;
- diretório de trabalho absoluto, inexistente, inseguro ou fora do
  `workspaceRoot` após resolução;
- diretório efetivo divergente para o mesmo ID de suíte;
- `workingDirectory` declarado em um check;
- check com o ID reservado `repository.integrity`;
- propriedades desconhecidas.

Convergência entre caminhos distintos é válida. Uma suíte pode ser referenciada
por vários pais, e essas referências compartilham sua execução e seu resultado.
Um check pode pertencer a várias folhas, mas somente sua definição é
compartilhada: cada folha produz uma execução contextual independente. A
restrição de duplicidade existe dentro da lista imediata de um mesmo objeto,
onde a segunda referência não acrescentaria significado.

## Resolução Da Composição

### Plano De Execução

Introduzir um modelo resolvido separado do modelo de configuração. Ele deve
representar a seleção sem alterar os objetos desserializados:

```text
ValidationSelection
├── Suite(root_suite_id)
└── Check(root_check_id)

ValidationPlan
├── selection
├── suites: PlannedSuite[]
├── check_executions: PlannedCheckExecution[]
├── check_order: CheckExecutionKey[]
└── descendant_check_executions: suite-id -> ordered-set<CheckExecutionKey>

PlannedSuite
├── id, label e description
├── kind: leaf | composite
├── level: inteiro derivado
├── working_directory: caminho canônico efetivo
├── suite_ids: suite-id[]
└── check_ids: check-id[]

CheckExecutionKey
├── Suite { suite_id, check_id }
└── Direct { check_id }

PlannedCheckExecution
├── key: CheckExecutionKey
└── definição do check e da ferramenta
```

Somente um dos campos `suite_ids` ou `check_ids` possui conteúdo. Cada suíte
alcançada aparece uma vez em `suites`, em ordem de primeiro encontro. As
referências permanecem como IDs, sem copiar recursivamente o objeto filho.

`suites` preserva a ordem derivada por percurso em profundidade e primeiro
encontro. `check_order` preserva a ordem real das ocorrências contextuais. Cada
ID de suíte aparece uma vez, enquanto um ID de check aparece uma vez para cada
suíte folha distinta que o referencia. Essa ordem serve para:

- selecionar as ferramentas dos checks relevantes no preflight, às quais se
  soma a ferramenta do provedor quando `repository` está configurado;
- preservar a ordem global de execução;
- preparar a captura do estado do repositório;
- comparar a cobertura da composição com os resultados produzidos.

`descendant_check_executions` mantém, para cada suíte, o conjunto ordenado e sem
repetição das chaves de execução alcançáveis. Uma suíte folha produz chaves
`Suite { suite_id, check_id }`. Quando a mesma folha é alcançada por mais de um
caminho, suas chaves permanecem únicas. Quando folhas diferentes usam o mesmo
check, suas chaves permanecem distintas.

Os diretórios presentes no plano já estão resolvidos, canonicalizados e
comprovadamente contidos no `workspaceRoot`. O runner não repete regras de
herança e não consulta relações de pais para decidir o `cwd` durante a
execução. Para contexto `Suite`, consulta `PlannedSuite.working_directory`; para
contexto `Direct`, usa o `workspaceRoot`.

### Validação Do Grafo

Separar no módulo de grafo:

- validação do DAG de ferramentas;
- validação do DAG de checks;
- validação do DAG de composição de suítes;
- cálculo dos níveis derivados durante a resolução do plano;
- resolução ordenada por primeiro encontro;
- validação de duplicidades nas listas imediatas;
- indexação de caminhos convergentes;
- resolução canônica dos diretórios herdados e substituídos;
- detecção de diretórios efetivos conflitantes para suítes compartilhadas;
- expansão contextual das definições de checks por suíte folha;
- comprovação do fechamento de dependências em folhas.

Usar travessias determinísticas e estruturas ordenadas nos diagnósticos. Erros
devem informar o caminho completo, por exemplo:

```text
suite frontend repeats child frontend.svelte in its immediate suites array
suite typescript.tests does not include dependency typescript.prepare before typescript.test
suite cycle detected: context-a -> context-b -> context-a
suite shared inherits conflicting working directories: apps/vet-app, data/knowledge
```

Reencontrar uma suíte por outro caminho registra a relação de pertencimento e
reutiliza o nó já indexado. Reencontrar uma definição de check em outra folha
produz uma nova `PlannedCheckExecution`, sem copiar ou alterar sua definição.
Estados internos `unseen`, `visiting` e `resolved` distinguem convergência
válida de ciclo no grafo de suítes.

As travessias do grafo usam pilha explícita ou ordem topológica. Não depender
da pilha de chamadas do Rust para detectar ciclos, calcular níveis, resolver o
plano ou executar suítes.

Resolver diretórios em ordem topológica depois de validar ciclos. Para suítes
sem diretório explícito, reunir os valores efetivos de todos os pais. Um
conjunto com mais de um caminho canônico é um erro de saúde da configuração, e
o diagnóstico lista o ID da suíte e as relações que produziram cada valor. As
definições de checks não participam dessa resolução.

## Saúde Da Configuração

### Fronteira De Validade

Centralizar toda a validação declarativa em uma única operação, conceitualmente:

```text
ParsedConfig
  -> validate_config_health(...)
  -> ValidatedConfig
```

Somente `ValidatedConfig` pode ser entregue ao resolvedor de planos, ao
preflight, ao runner e aos comandos de inspeção. Não espalhar verificações
declarativas pelo executor ou pelo renderer.

O verificador avalia o documento inteiro e comprova:

- versão e forma do contrato;
- unicidade e formato de todos os IDs;
- existência de todas as referências entre ferramentas, checks e suítes;
- ausência de ciclos nos DAGs de ferramentas, checks e suítes;
- exclusividade entre suítes folha e compostas;
- arrays imediatos sem IDs duplicados;
- existência e segurança de `workspaceRoot` e de cada `workingDirectory`
  declarado por suíte;
- ausência de `workingDirectory` nas definições de checks;
- resolução de um único diretório efetivo para cada ID de suíte;
- programa não vazio e sem byte NUL, além de argumentos sem byte NUL;
- requisitos de versão semanticamente válidos;
- timeouts dentro do contrato;
- fechamento e ordem de `dependsOn` em cada suíte folha;
- label e description obrigatórios e não vazios;
- propriedades desconhecidas recusadas pelo schema.

"Comando correto" significa que a declaração do check é estruturalmente válida,
segura para execução sem shell e ligada a uma ferramenta existente no próprio
documento. Disponibilidade do executável e conformidade de sua versão pertencem
ao preflight; o sucesso funcional do comando pertence à execução do check.

A saúde encerra sua responsabilidade estrutural ao comprovar que o DAG é
acíclico e que todas as demais invariáveis são válidas. Os níveis individuais
são derivados posteriormente pelo resolvedor do plano para execução, progresso
e relatório.

### Comando De Saúde

Adicionar:

```text
workspace-validator config validate [--config <path>]
```

Esse comando executa a mesma validação integral usada pelas demais operações e
não executa preflight, snapshots do repositório, ferramentas ou checks. Em
sucesso, apresenta o caminho da configuração, o `workspaceRoot` e os totais de
ferramentas, checks, suítes e diretórios efetivos distintos. Em falha,
apresenta diagnósticos com os IDs e caminhos envolvidos.

Exit codes:

- `0`: configuração saudável;
- `3`: configuração não encontrada, ilegível, malformada ou inválida;
- `4`: falha interna ao produzir o resultado da validação.

Sempre que a estrutura permitir continuar com segurança, coletar todos os
diagnósticos independentes em uma única passagem. Erros que impedem
desserialização ou indexação encerram a análise imediatamente com sua causa.

Todos os comandos que carregam uma configuração usam essa fronteira antes de
sua responsabilidade específica:

```text
validate/check  -> saúde integral -> resolução -> preflight -> execução
list/explain    -> saúde integral -> inspeção
config validate -> saúde integral -> resultado
schema          -> não carrega configuração
```

## Semântica De Execução

### Seleção De Suíte

`validate [suite]` resolve a suíte solicitada ou `defaultSuite` e executa:

1. validação integral da saúde da configuração;
2. resolução do subgrafo alcançável e de seus diretórios efetivos;
3. seleção das ferramentas usadas pelos checks descendentes e, quando
   configurada, pela integração com o repositório;
4. preflight das ferramentas;
5. snapshot inicial opcional do repositório;
6. abertura da suíte raiz;
7. percurso das referências na ordem declarada, com memoização por ID de suíte;
8. execução sequencial dos checks nas folhas;
9. fechamento das suítes de baixo para cima;
10. snapshot final e verificação opcional do repositório;
11. agregação do resultado geral;
12. emissão de um único relatório.

### Seleção De Check

`check <check-id>` continua calculando e executando o fechamento transitivo de
`dependsOn`. Essa seleção não cria uma suíte artificial e não exibe barra de
suíte. O terminal usa uma linha transitória com spinner e o relatório registra
a seleção como check. O check selecionado e suas dependências executam uma vez
no contexto direto, com `workspaceRoot` como `cwd`. A saúde integral da
configuração também é comprovada antes dessa resolução.

### Execução Com Memoização

Manter mapa global de estado e resultado somente para suítes. Resultados de
checks são armazenados por `CheckExecutionKey`, mas não formam um cache
consultado por outras suítes. Implementar uma rotina conceitualmente
equivalente a:

```text
run_suite(path, suite_id):
  se suite_id possui resultado concluído:
    emitir suite_reused(path, suite_id, result)
    retornar o resultado existente

  marcar suite_id como running
  emitir suite_started(path, suite_id)

  se a suíte é folha:
    criar resultados_locais vazios para esta folha
    para cada check_id em ordem:
      key = Suite { suite_id, check_id }
      emitir check_started(path, posição, total, check)
      se alguma dependência local não foi aprovada:
        result = SKIPPED com a causa da dependência
      senão:
        result = executar a definição de check no diretório efetivo da suíte
      guardar result em resultados_locais e resultados_por_execucao[key]
      emitir check_finished(path, posição, total, result)

  se a suíte é composta:
    para cada child_suite_id em ordem:
      run_suite(path + child_suite_id, child_suite_id)

  agregar descendant_check_executions[suite_id]
  guardar o único resultado de suite_id
  emitir suite_finished(path, suite_id, result)
```

Esse pseudocódigo define a semântica, não exige recursão na implementação. O
runner usa uma máquina de percurso com pilha explícita para suportar
composições profundas sem stack overflow.

O runner não manipula contadores nem barras diretamente. Cada referência
imediata concluída produz exatamente um evento que o reporter transforma em um
único avanço: `check_finished` para checks de folhas, `suite_finished` para a
primeira execução de uma filha e `suite_reused` para referências posteriores a
uma filha já concluída.

Um ID de check executa no máximo uma vez dentro de cada suíte folha, garantia já
assegurada pela proibição de IDs repetidos na lista imediata. Se duas folhas
distintas referenciam o mesmo check, cada uma executa a definição em seu próprio
diretório e produz seu próprio resultado, inclusive quando programa,
diretório e argumentos são idênticos.

Um ID de suíte possui um único resultado. Uma referência posterior a uma suíte
concluída não percorre novamente seus descendentes e, portanto, também não
repete os checks pertencentes àquela suíte. O estado
`running` encontrado durante a recursão representa ciclo e já deve ter sido
recusado na resolução.

A memoização existe somente durante uma seleção de `validate`. Uma nova
invocação, mesmo para a mesma suíte, executa novamente sua composição. Não criar
cache persistente entre processos ou entre validações sucessivas.

Cada subprocesso recebe exatamente o `working_directory` canônico de sua suíte
folha proprietária. O runner encontra a suíte por `CheckExecutionKey`, não usa o
diretório corrente da invocação da CLI, não concatena caminhos durante o
percurso e não altera globalmente o diretório do processo do validator. No
contexto direto, usa o `workspaceRoot`.

O runner percorre todos os nós alcançáveis do plano aprovado. A validação de
ciclos garante que a composição seja finita.

`dependsOn` consulta somente os resultados locais da mesma suíte folha. Na
seleção direta, consulta somente os resultados do fechamento direto em execução.
Um check bloqueado ou pulado conta como referência imediata concluída para o
progresso, mas preserva seu estado real na agregação.

### Continuidade E Cancelamento

- `FAIL` não interrompe irmãos independentes;
- `BLOCKED` não interrompe checks que possuem ferramentas disponíveis;
- um dependente de check não aprovado recebe `SKIPPED`;
- o resultado problemático de um check alcança sua suíte proprietária e os
  ancestrais dessa execução, sem contaminar outra folha que usa a mesma
  definição;
- cancelamento encerra o subprocesso ativo;
- checks ainda não iniciados recebem o estado previsto pelo contrato de
  interrupção;
- todas as suítes abertas são finalizadas de baixo para cima para que o terminal
  e o relatório não fiquem estruturalmente incompletos;
- o processo interrompido mantém exit code `130`.

## Agregação De Resultados

### Resumo De Suíte

Cada suíte recebe um resumo dos checks descendentes:

```text
pass
fail
blocked
skipped
result
```

Calcular `result` com esta precedência:

```text
existe FAIL                         -> fail
não existe FAIL e há BLOCKED        -> blocked
não existe FAIL/BLOCKED e há SKIPPED -> blocked
todos os checks estão em PASS       -> pass
```

Não criar estado agregado `partial`. Os contadores preservam a composição
exata, enquanto `result` permanece compatível com os exit codes do executor.

Uma suíte agrega os resultados concretos das chaves únicas presentes em
`descendant_check_executions`, não a soma dos resumos das filhas. Assim, os
checks de uma mesma folha alcançada por dois caminhos contribuem uma vez para o
resumo, enquanto o mesmo check executado por duas folhas distintas contribui
duas vezes.

Resumos de suítes diferentes podem se sobrepor quando compartilham uma suíte
descendente. As execuções dessa descendente contribuem uma vez para cada
contexto e uma única vez para o ancestral comum. Por isso, totais de suítes
irmãs não são necessariamente aditivos e não devem ser somados para reconstruir
o total da raiz.

O resumo geral usa a coleção de resultados únicos por `CheckExecutionKey` e,
quando o provedor de repositório está configurado, acrescenta exatamente uma
ocorrência correspondente a `RepositoryReport.integrity.status`. Uma execução
pertencente a uma suíte reutilizada conserva seu estado em todos os contextos
que referenciam essa suíte. Execuções do mesmo check em folhas distintas
permanecem independentes e são contadas separadamente.

### Duração

- cada ocorrência contextual de check registra sua própria duração real;
- `SuiteResult.checkDurationMs` soma as durações das chaves únicas presentes em
  `descendant_check_executions` daquela suíte;
- a duração de uma execução pertencente a uma suíte compartilhada pode
  contribuir para mais de um resumo, portanto durações de suítes irmãs também
  não são aditivas;
- uma referência reutilizada à mesma suíte não cria uma segunda duração;
- preflight e snapshots do repositório não integram `checkDurationMs`;
- `RepositoryIntegrityResult.durationMs` soma somente o tempo efetivamente
  gasto nos snapshots, comandos auxiliares e comparação do repositório, sem
  incluir o intervalo em que os checks são executados;
- `ValidationReport.durationMs` cobre o tempo de parede do ciclo integral.

### Integridade Do Repositório

`repository.integrity` permanece um resultado sintético do ciclo integral e não
é inserido artificialmente em uma suíte. Consequentemente:

- snapshots e comandos do provedor de repositório sempre usam o
  `workspaceRoot`, independentemente do diretório da suíte selecionada;
- resumos de suítes incluem somente os checks alcançados por sua composição;
- `CheckExecutionResult[]` contém somente checks declarados na configuração;
- `RepositoryReport.integrity` contém o estado, a duração e a eventual causa do
  resultado sintético;
- quando o provedor está configurado, `RepositoryReport` existe inclusive se o
  preflight ou um snapshot falhar;
- o resumo geral inclui cada execução contextual de check e exatamente uma
  ocorrência de `repository.integrity`;
- o resultado geral pode ser `fail` mesmo quando a suíte selecionada conclui em
  `pass`, caso a execução altere o estado visível pelo Git;
- o relatório humano apresenta a integridade depois da composição de suítes e
  antes da conclusão geral.

Não criar um contexto de check artificial para a integridade. Quando o provedor
não está configurado, `repository` é omitido e nenhuma ocorrência adicional
entra no resumo geral.

Essa separação mantém a composição fiel à configuração e o gate geral fiel ao
ciclo de execução.

## Progresso Interativo

### Eventos

Evoluir `ProgressReporter` para receber eventos estruturados:

```text
validation_started(selection, workspace)
phase_started(phase)
phase_finished(phase, status)
suite_started(path, suite_id, derived_level, immediate_total)
suite_reused(path, suite_id, derived_level, suite_result)
check_started(suite_path, position, total, check)
check_finished(suite_path, position, total, result)
suite_finished(path, suite_id, derived_level, suite_result)
validation_finished(overall_result)
```

`path` contém os IDs desde a suíte selecionada até a suíte atual. O reporter não
recalcula a composição nem agrega estados; ele apenas representa eventos
emitidos pelo executor. `suite_reused` torna explícito que a referência foi
atendida por um resultado já concluído e não por uma nova execução. Não existe
evento `check_reused` entre suítes.

O reporter é o único proprietário dos contadores e das barras visuais. O
runner emite eventos, mas não incrementa progresso por outro caminho. Assim,
cada check ou referência de suíte avança sua proprietária exatamente uma vez.

`SilentProgress` implementa os mesmos eventos sem produzir saída. Testes usam
um recorder para comprovar a ordem completa.

### Barras De Suíte

Somente `suite_started` cria `indicatif::ProgressBar`:

- uma suíte composta usa como comprimento o número de filhas imediatas;
- uma suíte folha usa como comprimento o número de checks diretos;
- `check_started` altera a mensagem da barra folha para o label do check;
- `check_finished` avança a barra folha em uma unidade;
- `suite_finished` conclui a barra atual e avança sua mãe;
- `suite_reused` avança imediatamente a suíte que contém a nova referência; o
  renderer pode indicar o resultado reutilizado, mas não cria outra barra ativa
  para a suíte concluída;
- o nível exibido ou registrado vem de `PlannedSuite.level`, começando em `0`
  nas folhas e aumentando em direção aos contextos e à raiz;
- barras concluídas mostram estado, contadores e `checkDurationMs`;
- checks não criam spinner ou barra próprios durante uma execução de suíte.

Cada barra mede referências imediatas. Uma filha já concluída ainda ocupa uma
unidade da barra do novo pai e é resolvida imediatamente por `suite_reused`.
Checks de uma folha executada pela primeira vez sempre produzem seu próprio
resultado contextual; quando a folha inteira é reutilizada, nenhuma nova barra
ou evento de check é aberto. Em nenhum momento existem mais barras ativas do
que a quantidade de suítes no caminho atualmente percorrido.

Exemplo durante a execução:

```text
N3  Validação geral  [0/2] Executando Contexto A
N2  Contexto A       [0/1] Executando Contexto B
N1  Contexto B       [0/1] Executando Suíte específica
N0  Suíte específica [0/1] Executando check
```

Exemplo de conclusão:

```text
FAIL  N3  Validação geral   3 PASS | 1 FAIL | 0 BLOCKED | 0 SKIPPED  31.4 s
FAIL  N2  Contexto A        1 PASS | 1 FAIL | 0 BLOCKED | 0 SKIPPED  18.2 s
FAIL  N1  Contexto B        0 PASS | 1 FAIL | 0 BLOCKED | 0 SKIPPED   8.6 s
FAIL  N0  Suíte específica  0 PASS | 1 FAIL | 0 BLOCKED | 0 SKIPPED   8.6 s
```

Fases operacionais, como ferramentas e snapshots, usam linhas com spinner e não
entram na contagem de barras de suítes. Em terminal não interativo, não há visão
transitória. Em `--format json`, stdout contém somente o documento JSON e stderr
permanece sem progresso. Quando esse formato é chamado pelo script pnpm, usar
`pnpm --silent validate ... --format json` para que a apresentação de lifecycle
do pnpm não seja anexada ao stdout em resultados com exit code diferente de
zero.

## Relatório Versionado

### Seleção

Substituir a identificação textual ambígua por uma seleção estruturada:

```json
{
  "selection": {
    "kind": "suite",
    "id": "general"
  }
}
```

Valores aceitos para `kind`:

- `suite`;
- `check`.

### Resultado Da Suíte

Adicionar ao relatório uma coleção normalizada de resultados discriminados por
`kind`. Cada ID de suíte alcançado aparece uma vez e referencia seus membros por
ID.

Suíte composta:

```json
{
  "id": "frontend",
  "label": "Frontend",
  "description": "Valida análise estática, testes e build do frontend.",
  "kind": "composite",
  "level": 1,
  "workingDirectory": "apps/vet-app",
  "checkDurationMs": 12800,
  "summary": {
    "pass": 3,
    "fail": 0,
    "blocked": 0,
    "skipped": 0,
    "result": "pass"
  },
  "suiteIds": [
    "repository.git",
    "frontend.svelte",
    "typescript.tests",
    "frontend.build"
  ]
}
```

Suíte folha:

```json
{
  "id": "frontend.svelte",
  "label": "Svelte",
  "description": "Valida estaticamente o código Svelte do workspace.",
  "kind": "leaf",
  "level": 0,
  "workingDirectory": "apps/vet-app",
  "checkDurationMs": 4200,
  "summary": {
    "pass": 1,
    "fail": 0,
    "blocked": 0,
    "skipped": 0,
    "result": "pass"
  },
  "checkIds": ["frontend.svelte.static"]
}
```

Usar `oneOf` no schema do relatório para garantir que nós compostos tenham
`suiteIds` e nós folha tenham `checkIds`. Não aninhar objetos `SuiteResult` nem
duplicar resultados para representar caminhos convergentes. `level` é um
inteiro derivado e não negativo; toda folha registra `0`. `workingDirectory`
registra o caminho efetivo relativo ao `workspaceRoot`.

### Resultado Da Execução De Check

O relatório identifica cada resultado pela definição do check e pelo contexto
que a executou:

```json
{
  "checkId": "frontend.svelte.static",
  "context": {
    "kind": "suite",
    "suiteId": "frontend.svelte"
  },
  "label": "Análise estática Svelte",
  "argv": ["pnpm", "check"],
  "status": "pass",
  "durationMs": 4200,
  "timeoutSeconds": 900,
  "timedOut": false,
  "stdoutTruncated": false,
  "stderrTruncated": false
}
```

`context` usa `oneOf`:

```text
SuiteCheckContext  -> { kind: "suite", suiteId: <leaf-suite-id> }
DirectCheckContext -> { kind: "direct" }
```

A chave lógica de um resultado é `(context, checkId)`. O mesmo `checkId` pode
aparecer várias vezes em `checks`, desde que pertença a suítes folhas distintas.
A mesma suíte folha aparece uma única vez e, portanto, produz no máximo um
resultado para cada `checkId`. Na seleção direta, cada check do fechamento de
dependências aparece uma vez com contexto `direct`.

`CheckExecutionResult` não possui `workingDirectory`. Para contexto `suite`, o
diretório pertence ao `SuiteResult` indicado por `suiteId`; para contexto
`direct`, o contrato determina o `workspaceRoot`.

No relatório de uma seleção de suíte, todo `context.suiteId` referencia um
`SuiteResult` folha alcançado cujo `checkIds` contém o `checkId`. Contexto
`direct` aparece somente quando `selection.kind` é `check`. Validar essas
relações nos testes de contrato, além da forma individual de cada objeto.

### Resultado Da Integridade Do Repositório

Quando `repository` está configurado, o relatório contém um
`RepositoryReport` mesmo que o preflight do provedor ou um dos snapshots não
seja concluído:

```json
{
  "repository": {
    "provider": "git",
    "integrity": {
      "id": "repository.integrity",
      "label": "Integridade do repositório",
      "status": "pass",
      "durationMs": 86
    },
    "before": [],
    "after": [],
    "introduced": [],
    "removed": [],
    "changed": []
  }
}
```

`RepositoryIntegrityResult` possui:

```text
id: "repository.integrity"
label: "Integridade do repositório"
status: Status
durationMs: inteiro não negativo
reason?: texto não vazio
```

O ID e o label são constantes do contrato, não declarações configuráveis. O
estado usa o mesmo enum dos checks. `reason` é omitido em `pass` e obrigatório
em `fail`, `blocked` ou `skipped`. `durationMs` contabiliza somente o trabalho
do provedor e da comparação, sem incorporar a duração dos checks entre os dois
snapshots.

Os estados possuem a seguinte semântica:

- `pass`: os snapshots necessários e a comparação foram concluídos e nenhuma
  mutação proibida foi encontrada;
- `fail`: `detectMutations` está ativo e a comparação encontrou mutações
  produzidas durante a validação;
- `blocked`: por causa diferente de interrupção, o preflight do provedor, um
  snapshot ou a comparação não pôde ser concluído;
- `skipped`: a interrupção da execução impediu a conclusão da etapa antes que
  sua integridade pudesse ser determinada.

`before` e `after` aparecem quando o snapshot correspondente está disponível.
`introduced`, `removed` e `changed` aparecem somente quando ambos os snapshots
existem e a comparação foi concluída. Uma coleção disponível e vazia é
serializada como `[]`; a ausência do campo significa que aquela etapa não
produziu resultado. Dessa forma, repositório limpo não é confundido com
preflight, snapshot ou comparação indisponível.

`RepositoryReport.integrity` contribui exatamente uma ocorrência para o resumo
geral e nunca aparece em `checks`, em `SuiteResult.checkIds` ou em
`descendant_check_executions`. Se `repository` não está configurado, o campo é
omitido e o resumo geral é calculado somente com `CheckExecutionResult[]`.
Portanto, a soma dos quatro contadores de `summary` é igual a
`checks.length + 1` quando `repository` existe e a `checks.length` quando ele é
omitido.

### Caminhos Portáveis

No JSON, `ValidationReport.workspaceRoot` é sempre a string `"."`. Ela representa
a âncora lógica em relação à qual os demais caminhos do documento são
interpretados; não copia o valor declarativo de `Config.workspaceRoot` e não
expõe o caminho canônico absoluto usado internamente pelo processo.

Todos os demais campos estruturais de caminho do relatório são relativos a essa
âncora, usam `/` como separador e serializam `"."` quando apontam para a própria
raiz. Caminhos absolutos canônicos continuam disponíveis internamente para
validação de contenção e inicialização de subprocessos, mas não são usados
nesses campos do JSON. Saídas capturadas e argumentos permanecem conteúdo
literal dos subprocessos e não passam por reescrita de caminhos.

### Documento Completo

O contrato superior do relatório segue esta estrutura:

```text
ValidationReport
├── schemaVersion: 2
├── selection: ValidationSelection
├── workspaceRoot: "."
├── startedAtUnixMs
├── durationMs
├── tools: ToolResult[]
├── suites: SuiteResult[]
├── checks: CheckExecutionResult[]
├── repository?: RepositoryReport
└── summary: Summary
```

Para seleção por check, `suites` é uma coleção vazia. Para seleção por suíte,
`suites` contém cada suíte alcançada uma única vez, na ordem de primeiro
encontro. `checks` contém cada ocorrência contextual uma única vez, na ordem
real de execução. Suítes reutilizadas não duplicam ocorrências; definições de
checks usadas por folhas diferentes produzem entradas diferentes.

`selection.id` identifica a raiz usada para reconstruir a projeção. A
combinação de `suiteIds`, `checkIds`, `CheckExecutionResult.context` e coleções
normalizadas representa o DAG e suas execuções sem transformar uma de suas
possíveis árvores visuais no contrato persistido.

Atualizar conjuntamente:

- `CONFIG_SCHEMA_VERSION`;
- `REPORT_SCHEMA_VERSION`;
- tipos Rust;
- schemas gerados em `schemas/`;
- fixtures;
- testes de contrato;
- `README.md`;
- `docs/development-debian13.md`;
- `tools/workspace-validator/README.md`;
- `.agents/skills/validate-workspace/SKILL.md`.

## Relatório Humano

O relatório estável apresenta:

1. seleção, workspace e duração integral;
2. ferramentas relevantes;
3. projeção hierárquica da composição com nível derivado, diretório efetivo,
   estado, duração e contadores;
4. checks agrupados por suíte folha;
5. detalhes de `FAIL`, `BLOCKED` e `SKIPPED`;
6. integridade do repositório;
7. resumo geral e exit code correspondente.

Checks aprovados permanecem concisos. Checks problemáticos apresentam comando,
diretório, causa e saídas capturadas dentro do limite configurado.

Ao reencontrar uma suíte compartilhada na projeção, o relatório marca a
referência como reutilizada e aponta para o mesmo resultado. Ele não imprime
novamente os detalhes completos da suíte nem de suas execuções. Um check usado
por folhas diferentes é apresentado em cada folha com seu próprio diretório,
estado e duração. Os resumos exibidos deixam explícito que contextos podem se
sobrepor e não são aditivos.

Para seleção direta de check, o relatório omite a seção de composição e
apresenta o fechamento de dependências executado.

## Contrato Da CLI

Manter:

```text
workspace-validator validate [suite] [--config <path>] [--format human|json]
workspace-validator check <check-id> [--config <path>] [--format human|json]
workspace-validator schema config|report
```

Evoluir a inspeção para:

```text
workspace-validator config validate [--config <path>]
workspace-validator list [--tree] [--config <path>]
workspace-validator explain suite <suite-id> [--config <path>]
workspace-validator explain check <check-id> [--config <path>]
```

`config validate` audita o documento integral e termina sem executar qualquer
comando declarado nele.

`list --tree` mostra:

- suíte padrão;
- nível derivado de cada suíte;
- suítes selecionáveis e suas referências;
- uma projeção em árvore para leitura, com referências convergentes marcadas
  como compartilhadas;
- suítes reutilizadas sem duplicar suas definições na visualização global;
- checks que pertencem a cada folha;
- diretório efetivo de cada suíte, destacando herança e substituição;
- contexto de suíte de cada ocorrência de check;
- ferramentas declaradas.

`explain suite` mostra:

- ID, label e descrição;
- tipo folha ou composta;
- subgrafo alcançável e sua projeção hierárquica;
- todos os caminhos de pertencimento relevantes;
- nível derivado da suíte;
- diretório declarado, diretório efetivo e origem do valor efetivo;
- execuções contextuais de checks na ordem planejada;
- ferramentas necessárias;
- comandos efetivos sem executá-los.

`explain check` mostra:

- ID, label e descrição;
- ferramenta e argv;
- `workspaceRoot` como diretório da seleção direta;
- suítes folha que o referenciam e o diretório efetivo de cada uma;
- timeout;
- dependências transitivas;

Os comandos de inspeção são somente leitura e não executam preflight, checks ou
snapshots.

## Perfil Deste Workspace

### IDs Dos Checks

Usar IDs que expressem o executor e a finalidade, preservando as garantias dos
comandos:

| ID | Comando efetivo |
|---|---|
| `repository.git.diff` | `git diff --check` |
| `frontend.svelte.static` | `pnpm check` |
| `typescript.vitest.tests` | `pnpm test:run` |
| `frontend.vite.build` | `pnpm build` |
| `rust.workspace.format` | `cargo fmt --all -- --check` |
| `rust.workspace.compile` | `cargo check --workspace --all-targets` |
| `rust.workspace.lint` | `cargo clippy --workspace --all-targets -- -D warnings` |
| `rust.workspace.tests` | `cargo test --workspace --all-targets` |
| `knowledge.editorial.audit` | `pnpm knowledge:audit` |
| `knowledge.domain.validate` | `pnpm knowledge:validate` |
| `knowledge.builder.lint` | `cargo clippy -p knowledge-builder --all-targets -- -D warnings` |
| `knowledge.builder.tests` | `cargo test -p knowledge-builder --all-targets` |

Atualizar referências em suítes, testes, documentação e exemplos na mesma
alteração. Os IDs são nomes de configuração e não geram aliases paralelos.

### Suítes Folha

```text
repository.git
  repository.git.diff

frontend.svelte
  frontend.svelte.static

typescript.tests
  typescript.vitest.tests

frontend.build
  frontend.vite.build

rust.format
  rust.workspace.format

rust.compile
  rust.workspace.compile

rust.lint
  rust.workspace.lint

rust.tests
  rust.workspace.tests

knowledge.editorial
  knowledge.editorial.audit

knowledge.domain
  knowledge.domain.validate

knowledge.builder
  knowledge.builder.lint
  knowledge.builder.tests
```

### Suítes Compostas

```text
repository
  repository.git

frontend
  repository.git
  frontend.svelte
  typescript.tests
  frontend.build

rust
  repository.git
  rust.format
  rust.compile
  rust.lint
  rust.tests

knowledge
  repository.git
  knowledge.editorial
  knowledge.domain
  rust.format
  knowledge.builder

fast
  repository.git
  frontend.svelte
  rust.format
  rust.compile

general
  repository
  frontend
  rust
```

### Diretórios Do Perfil

Declarar diretórios no menor contexto que possua uma raiz operacional comum:

- `repository.git`, `repository`, `rust` e `general` permanecem em `.` porque
  seus comandos abrangem o workspace;
- `frontend` declara `apps/vet-app`; `frontend.build` herda esse diretório;
- `typescript.tests` declara `apps/vet-app`, de onde o script `test:run`
  resolve a suíte Vitest dos packages;
- `frontend.svelte` declara `apps/vet-app` explicitamente porque também é filha
  de `fast`, cujo contexto permanece na raiz;
- `knowledge` permanece em `.` porque compõe validações da fonte editorial e da
  ferramenta de build, localizadas em regiões diferentes;
- `knowledge.editorial` e `knowledge.domain` declaram `.` porque os comandos
  atuais resolvem `data/knowledge` e os demais caminhos a partir da raiz do
  workspace;
- `knowledge.builder` declara `tools/knowledge-builder`;
- qualquer folha compartilhada entre contextos com diretórios diferentes
  declara explicitamente o diretório canônico em que seu comando opera.

Ao converter o perfil, ajustar em conjunto o `workingDirectory` e os argumentos
de cada check para preservar a cobertura efetiva. Um comando que precisa partir
da raiz pertence a uma suíte folha cujo diretório efetivo é `.`, pois checks não
substituem o diretório de sua proprietária. Não usar o diretório da suíte como
substituto de argumentos de escopo exigidos pela ferramenta chamada.

Remover `workingDirectory` de todos os objetos em `checks`. Cada diretório
necessário pelo perfil fica no objeto de suíte correspondente.

`repository`, `frontend`, `rust`, `knowledge` e `fast` são contextos definidos
pelo perfil e continuam selecionáveis diretamente. `general` compõe os
contextos necessários ao gate completo. Esse arranjo não cria categorias
internas no motor.

`repository.git` é deliberadamente compartilhada. Em `general`, ela é
alcançada por `repository`, `frontend` e `rust`, mas seu check executa uma única
vez. As referências posteriores reutilizam o resultado, que contribui para o
resumo de cada contexto correspondente sem duplicar o total de `general`.

`rust.format` segue a mesma regra quando aparece em `rust`, `knowledge` e
`fast`: a suíte folha é a unidade compartilhada e, portanto, sua execução é
única em uma seleção que a alcance por vários caminhos. Em contrapartida, duas
suítes folhas diferentes podem referenciar o mesmo ID de check para aplicá-lo a
diretórios distintos; nesse caso existem duas execuções intencionais.

Na seleção de `general`, os ramos compostos deste perfil atingem três níveis,
com as folhas no nível `0`, os contextos no nível `1` e `general` no nível `2`.
Seleções diretas de `frontend`, `rust`, `fast` ou `knowledge` não renumeram
essas suítes: cada uma permanece no nível `1`. Outras composições podem
reutilizar as mesmas suítes folha.

O perfil não declara suítes vazias para contextos que ainda não possuem checks
próprios. Novas garantias entram como checks e suítes folha declarativos quando
possuírem comandos concretos.

### Scripts Do Workspace

Expor uma única entrada pública do validator em `package.json`:

```json
{
  "scripts": {
    "validate": "cargo run --quiet --locked -p workspace-validator -- validate"
  }
}
```

O script encaminha argumentos à CLI e produz estas formas de uso:

```text
pnpm validate                         -> executa defaultSuite
pnpm validate fast                    -> executa a suíte fast
pnpm validate frontend                -> executa a suíte frontend
pnpm validate rust                    -> executa a suíte rust
pnpm validate knowledge               -> executa a suíte knowledge
pnpm --silent validate --format json      -> executa defaultSuite em JSON
pnpm --silent validate fast --format json -> executa fast em JSON
```

Invocações humanas usam `pnpm validate`. Todo consumidor automatizado do JSON,
incluindo a skill do workspace, usa a opção longa `--silent` antes do nome do
script. Essa opção remove somente a apresentação do pnpm, preserva stdout e
stderr do validator e mantém seu exit code. Ela não cria outro script nem
contorna a entrada pública `validate`.

Não criar scripts `validate:*` por suíte, formato ou operação de inspeção. IDs,
disponibilidade, composição e descoberta de suítes pertencem a
`.validation/config.json` e ao `workspace-validator`. Adicionar, remover ou
renomear uma suíte não exige modificar `package.json`.

`config validate`, `list`, `explain`, `check` e `schema` permanecem comandos da
CLI do `workspace-validator`; não recebem aliases no workspace. Scripts como
`knowledge:audit` e `knowledge:validate`, assim como comandos de build e teste
usados pelos checks, continuam como implementações consumidas pelo perfil e não
invocam o validator recursivamente. A entrada pública para executar uma suíte de
validação é exclusivamente `pnpm validate`.

## Organização Interna

Manter as responsabilidades atuais e introduzir módulos somente onde há uma
responsabilidade nova:

```text
tools/workspace-validator/src/
├── config.rs                 descoberta, leitura e desserialização
├── health.rs                 saúde integral e produção de ValidatedConfig
├── graph.rs                  DAGs e regras de composição
├── model.rs                  contratos de configuração e relatório
├── plan.rs                   composição normalizada e ordem de execução
├── runner.rs                 memoização de suítes e execuções contextuais
├── progress.rs               eventos independentes de apresentação
└── report/
    ├── terminal.rs           barras de suítes e fases operacionais
    ├── human.rs              projeção legível da composição
    └── json.rs               serialização do contrato versionado
```

Não criar módulos específicos por stack ou contexto. Não fazer o renderer
consultar `.validation/config.json` diretamente; ele recebe o plano e os
resultados estruturados. `health.rs` coordena regras declarativas e reutiliza os
algoritmos puros de `graph.rs`; ele não executa ferramentas nem checks.

## Estratégia De Testes

### Configuração E Schema

Cobrir:

- suíte folha válida;
- suíte composta válida;
- `oneOf` refletido no schema;
- ausência simultânea de `checks` e `suites`;
- presença simultânea de `checks` e `suites`;
- arrays vazios;
- referências inexistentes;
- ciclos diretos e indiretos;
- composições válidas com ramos de quantidades diferentes de níveis;
- ID repetido no mesmo array imediato de uma suíte;
- mesma suíte alcançada por pais diferentes;
- mesmo check referenciado por folhas diferentes;
- caminhos convergentes válidos dentro da mesma seleção;
- mesma suíte selecionável diretamente e, em outra composição, reutilizável por
  vários pais na mesma validação, sem cache entre invocações;
- dependência de check ausente da folha;
- dependência posicionada depois do consumidor;
- labels e descrições vazios;
- `workingDirectory` opcional em suítes;
- `workingDirectory` recusado em checks;
- ID de check `repository.integrity` recusado como reservado;
- caminho absoluto, arquivo, escape por `..` e symlink para fora do workspace;
- propriedades desconhecidas;
- sincronização dos schemas versionados.

### Saúde Da Configuração

Cobrir:

- produção de `ValidatedConfig` somente após todas as invariáveis aprovadas;
- convergência válida entre referências compartilhadas;
- composição profundamente aninhada e acíclica aprovada pelas mesmas
  invariáveis estruturais das demais composições;
- composição profundamente aninhada validada sem consumir a pilha de chamadas;
- erro em uma definição fora da suíte padrão detectado pela auditoria integral;
- programa vazio, argumento com NUL, diretório inseguro, timeout inválido e
  referência de ferramenta incorreta;
- suíte raiz sem diretório usando o `workspaceRoot`;
- suíte filha herdando o diretório do pai;
- suíte neta herdando transitivamente o diretório efetivo dos ancestrais;
- suíte filha substituindo o diretório herdado por outro caminho relativo à
  raiz;
- substituição em uma suíte intermediária tornando-se o contexto herdado por
  seus descendentes;
- vários pais fornecendo o mesmo diretório a uma suíte compartilhada;
- vários pais fornecendo diretórios diferentes a uma suíte sem substituição
  explícita;
- suíte compartilhada com diretório explícito resolvendo contextos parentais
  diferentes;
- mesmo check referenciado por folhas com diretórios iguais ou diferentes sem
  produzir conflito de configuração;
- diretório efetivo estável na seleção direta de suíte;
- seleção direta de check usando o `workspaceRoot`;
- múltiplos diagnósticos independentes apresentados na mesma auditoria;
- erro fatal de parse encerrando a auditoria com causa objetiva;
- `config validate` saudável com exit code `0`;
- `config validate` inválido com exit code `3`;
- ausência de preflight, snapshot e subprocessos durante `config validate`;
- configuração inválida impedindo `validate`, `check`, `list` e `explain` de
  iniciar suas responsabilidades específicas.

### Plano De Execução

Cobrir:

- expansão determinística em profundidade;
- preservação da ordem declarada;
- ordem única derivada pelo primeiro encontro de cada suíte e pela ocorrência
  de cada `(leaf_suite_id, check_id)`;
- conjuntos ordenados de `CheckExecutionKey` descendentes por suíte;
- múltiplos caminhos registrados para uma referência compartilhada;
- seleção exata das ferramentas descendentes;
- diretórios efetivos preservados somente em `PlannedSuite`, com execuções de
  checks referenciando a folha proprietária;
- seleção direta de folha;
- seleção direta de suíte composta;
- seleção direta de check e suas dependências;
- folhas sempre no nível `0`;
- suíte composta usando `1 +` o maior nível das filhas em ramos desiguais;
- cálculo recursivo dos níveis em uma composição profundamente aninhada;
- suíte compartilhada preservando o mesmo nível sob pais diferentes e em
  seleção direta;
- ausência de mutação dos modelos carregados.

### Execução E Agregação

Cobrir:

- runner iniciado somente com `ValidatedConfig` e plano integralmente resolvido;
- subprocesso iniciado no diretório canônico da `PlannedSuite` proprietária;
- check de folha sem diretório declarado executado no contexto herdado
  transitivamente de sua suíte ancestral;
- diretório corrente global do validator preservado durante todos os checks;
- todos os descendentes de uma composição saudável executados;
- percurso profundamente aninhado sem stack overflow;
- eventos de abertura e fechamento em ordem de pilha;
- evento explícito de reutilização somente para suíte;
- avanço da folha por check;
- avanço da composta por filha;
- `FAIL` propagado até a raiz;
- `BLOCKED` propagado até a raiz;
- `SKIPPED` contado e agregado como resultado bloqueado;
- continuidade de suítes irmãs independentes;
- `checkDurationMs` calculado por chaves contextuais descendentes únicas;
- resumos sobrepostos entre contextos sem soma indevida na raiz;
- falha propagada somente pela suíte proprietária e seus ancestrais;
- mesmo check executado independentemente por duas folhas com diretórios
  diferentes;
- mesmo check executado independentemente por duas folhas com diretório e argv
  idênticos;
- `dependsOn` resolvido com resultados da própria folha, sem aproveitar a
  execução pertencente a outra suíte;
- mesma suíte folha alcançada por dois caminhos executando seus checks somente
  uma vez;
- fechamento estrutural após cancelamento;
- integridade do repositório fora do resumo das suítes;
- integridade do repositório contribuindo exatamente uma ocorrência para o
  resumo geral quando o provedor está configurado;
- ausência de contribuição sintética quando o provedor não está configurado;
- ferramenta do provedor incluída no preflight mesmo quando nenhum check a
  referencia;
- `RepositoryReport` produzido com integridade `blocked` e causa explícita
  quando o preflight ou um snapshot falha;
- estados `pass`, `fail`, `blocked` e `skipped` da integridade produzidos pelas
  condições definidas no contrato;
- duração da integridade contabilizando somente operações do provedor e
  comparação, sem incluir o intervalo de execução dos checks;
- execução única por `(leaf_suite_id, check_id)`;
- execução separada de IDs diferentes com argv idêntico;
- reutilização única por ID de suíte.

### Terminal

Usar um reporter gravador para testar eventos sem depender de escape codes.
Adicionar testes direcionados para comprovar:

- criação de barra somente em `suite_started`;
- nenhuma barra em `check_started`;
- uma barra ativa para cada suíte do caminho percorrido;
- barras de uma fixture aninhada apresentadas da raiz até a folha;
- quantidade de barras acompanhando dinamicamente o caminho ativo;
- atualização da mensagem da folha com o check atual;
- contagem imediata correta para folha e composta;
- exatamente um avanço por referência imediata concluída e posição final igual
  ao total declarado pela suíte;
- referência compartilhada avançando imediatamente após `suite_reused`;
- ausência de segunda barra ativa para uma suíte já concluída;
- conclusão com estado, contadores e duração;
- fases operacionais fora da hierarquia;
- seleção direta de check sem barra de suíte;
- ausência de progresso no formato JSON;
- ausência de progresso transitório em saída não interativa.

### Relatórios E CLI

Cobrir:

- suítes normalizadas por ID e checks identificados por contexto no JSON;
- discriminação `leaf` e `composite`;
- nível derivado obrigatório em cada `SuiteResult` e nível `0` nas folhas;
- diretório efetivo relativo à raiz somente em resultados de suíte;
- `CheckExecutionResult` sem `workingDirectory` e ligado ao diretório por seu
  contexto de suíte;
- referências de suítes sem duplicação e ocorrências de checks sem duplicação
  da mesma chave contextual;
- mesmo `checkId` presente em resultados de duas suítes folhas distintas;
- contexto `direct` sem `suiteId` e com `workspaceRoot` definido pelo contrato;
- todo contexto `suite` referenciando uma folha que contém o respectivo
  `checkId`, e contexto `direct` restrito à seleção de check;
- `workspaceRoot` serializado exatamente como `"."` em todo relatório JSON;
- ausência de caminhos absolutos específicos da máquina nos campos estruturais
  de caminho do relatório JSON;
- `RepositoryReport.integrity` com ID e label constantes, estado, duração e
  causa condicional;
- soma dos contadores gerais igual a `checks.length + 1` com repositório e a
  `checks.length` sem repositório;
- snapshots indisponíveis omitidos e snapshots disponíveis, ainda que vazios,
  serializados como coleções;
- `repository.integrity` ausente de `checks`, `SuiteResult.checkIds` e da
  composição de suítes;
- ordem de primeiro encontro preservada nas coleções;
- reconstrução de caminhos convergentes por IDs;
- seleção estruturada de suíte e check;
- coleção `suites` vazia para seleção direta de check;
- resumo de suíte separado do resumo geral;
- relatório humano projetando a composição e marcando referências reutilizadas;
- `config validate` apresentando `workspaceRoot` e contagens, incluindo
  diretórios efetivos distintos;
- `config validate` relatando todos os diagnósticos disponíveis sem executar
  comandos;
- `list --tree` com composição determinística;
- `explain suite` sem executar comandos;
- `explain check` sem executar comandos;
- `package.json` contendo somente o script `validate` como entrada do validator
  e nenhum script com prefixo `validate:`;
- seleção padrão, seleção explícita de suíte e opções de formato encaminhadas
  por `pnpm validate` à CLI;
- stdout contendo um único documento JSON válido em `pass`, `fail` e `blocked`
  quando a entrada pública é chamada por
  `pnpm --silent validate ... --format json`;
- exit codes preservados para sucesso, falha, bloqueio e interrupção;
- portabilidade contra fixtures sem nomes deste workspace.

## Sequência De Implementação

1. Registrar o estado inicial e executar os testes específicos atuais do
   `workspace-validator` como baseline.
2. Definir os tipos de configuração e relatório do `schemaVersion: 2`, incluindo
   descrições, diretórios opcionais somente em suítes, seleção, nível derivado,
   suítes normalizadas, resultados contextuais de checks,
   `RepositoryIntegrityResult` e `workspaceRoot: "."`.
3. Separar descoberta e desserialização em `config.rs` da validação integral em
   `health.rs`.
4. Implementar a validação estrita das formas folha e composta.
5. Implementar a validação do DAG de suítes, a convergência válida, a rejeição
   de duplicidades imediatas, a resolução canônica de diretórios e as regras de
   dependência das folhas.
6. Produzir `ValidatedConfig` somente após validar todas as declarações e todos
   os caminhos, sem executar ferramentas.
7. Implementar `config validate` sobre a mesma fronteira de saúde e comprovar
   seus exit codes e sua ausência de subprocessos.
8. Criar `plan.rs` e resolver seleções de suíte e check em representações
   imutáveis próprias para execução, calculando os níveis individuais a partir
   das folhas e mantendo diretórios de suítes e `CheckExecutionKey` explícitos.
9. Refatorar o runner para percorrer o subgrafo completo com memoização somente
   por ID de suíte e manter o executor sequencial de subprocessos.
10. Implementar resumos e `checkDurationMs` sobre conjuntos únicos de execuções
    contextuais descendentes, acrescentando ao resumo geral uma única ocorrência
    da integridade quando o provedor de repositório está configurado.
11. Evoluir `ProgressReporter` e adaptar `SilentProgress` e reporters de teste.
12. Refatorar o terminal para criar barras apenas para suítes e usar o check
   ativo como mensagem da folha.
13. Atualizar o relatório JSON com suítes normalizadas, checks contextualizados
    por folha, integridade tipada do repositório e caminhos relativos à âncora
    `workspaceRoot: "."`, além do relatório humano com a projeção das
    referências.
14. Implementar `list --tree`, `explain suite` e `explain check` sobre
    `ValidatedConfig`.
15. Atualizar e regenerar os schemas JSON canônicos.
16. Converter `.validation/config.json` para a composição e os diretórios
    definidos neste plano, removendo `workingDirectory` de todos os checks e
    mantendo cada comando no escopo que ele valida.
17. Consolidar a entrada pnpm no único script `validate` e atualizar
    `README.md`, `docs/development-debian13.md`,
    `tools/workspace-validator/README.md` e
    `.agents/skills/validate-workspace/SKILL.md` para encaminharem suítes e
    opções à CLI, usando `pnpm --silent validate --format json` nos consumidores
    automatizados do relatório.
18. Executar testes unitários, de integração, saúde, CLI, progresso, relatórios e
   repositório do crate.
19. Executar `config validate` diretamente pela CLI e, pela entrada
    `pnpm validate`, executar `fast`, `frontend`, `rust` e `knowledge`,
    conferindo encaminhamento, composição, ordem, reutilização, contadores e
    exit codes. Conferir também a entrada JSON pública com
    `pnpm --silent validate ... --format json`.
20. Executar a skill `$validate-workspace` como gate geral final e apresentar o
   resultado completo antes de considerar o plano concluído.

## Critérios De Aceite

- `schema config` e `schema report` produzem somente contratos da versão `2`;
- toda suíte válida é folha ou composta, sem forma intermediária;
- `workingDirectory` existe somente em suítes, é opcional e sempre relativo ao
  `workspaceRoot`;
- uma definição de check com `workingDirectory` é recusada pelo schema;
- uma definição de check com o ID reservado `repository.integrity` é recusada;
- a ausência de qualquer diretório aplicável resolve para o `workspaceRoot`;
- herança e substituição produzem exatamente um diretório canônico por ID de
  suíte;
- o diretório efetivo de uma suíte composta é herdado transitivamente por todas
  as descendentes que não o substituem;
- cada filha preserva suas próprias regras e composição, enquanto seus checks
  executam exclusivamente com o `cwd` efetivo resolvido para a folha;
- caminhos absolutos, inexistentes ou que escapem da raiz são recusados antes
  de qualquer subprocesso;
- toda suíte folha possui nível derivado `0`;
- toda suíte composta possui nível igual a `1 +` o maior nível entre suas
  filhas;
- selecionar ou reutilizar uma suíte não altera seu nível derivado;
- validação, resolução e execução usam percurso stack-safe controlado por
  estruturas explícitas;
- `config validate` audita todas as ferramentas, checks e suítes sem executar
  comandos;
- nenhuma operação que consome a configuração ultrapassa a fronteira de saúde
  quando o documento é inválido;
- uma configuração estruturalmente inválida inicia zero preflights, snapshots
  ou subprocessos;
- todos os checks alcançáveis por uma composição saudável recebem seu resultado
  normal de execução;
- `general` executa as mesmas oito validações, uma única vez e na mesma ordem
  efetiva definida no perfil;
- `package.json` possui somente `validate` como entrada pública do validator e
  não possui scripts `validate:*`;
- `pnpm validate` usa `defaultSuite`, enquanto `pnpm validate <suite>` e as
  opções adicionais são encaminhados à CLI sem aliases por suíte;
- consumidores automatizados usam `pnpm --silent validate ... --format json`,
  recebem somente o documento JSON no stdout e preservam os exit codes do
  validator;
- adicionar, remover ou renomear suítes exige modificar somente a configuração
  declarativa e seus consumidores documentais, sem alterar `package.json`;
- `fast`, `frontend`, `rust` e `knowledge` são selecionáveis diretamente;
- uma folha pode ser executada diretamente;
- referências convergentes à mesma suíte são aceitas e reutilizadas;
- o mesmo check pode ser referenciado por várias suítes folhas;
- cada par `(leaf_suite_id, check_id)` executa no máximo uma vez por seleção;
- o mesmo `check_id` em folhas diferentes executa uma vez em cada folha,
  inclusive quando argv e diretório coincidem;
- IDs diferentes executam separadamente mesmo com comandos idênticos;
- cada ID de suíte produz um único resultado reutilizado por todos os pais;
- cada check pertencente a uma suíte executa no diretório efetivo dessa folha;
- uma seleção direta de check executa no `workspaceRoot`;
- o JSON serializa `workspaceRoot` exatamente como `"."` e não contém caminhos
  absolutos específicos da máquina em seus campos estruturais de caminho;
- resumos contam chaves de execução descendentes únicas e podem se sobrepor
  quando compartilham suítes;
- somente suítes criam barras de progresso;
- uma composição apresenta uma barra para cada suíte do caminho ativo, da raiz
  até a folha;
- cada `check_finished`, `suite_finished` ou `suite_reused` conclui exatamente
  uma referência imediata e nenhum outro componente incrementa a mesma barra;
- o check atual aparece na barra da folha sem criar uma barra adicional;
- suítes concluídas mostram estado, totais e duração;
- falhas independentes não interrompem a coleta dos demais resultados;
- o JSON permanece silencioso e válido em sucesso, falha e bloqueio tanto na
  CLI direta quanto pela entrada pnpm com `--silent`;
- a coleção JSON de suítes não duplica IDs, e a de checks não duplica a mesma
  chave `(context, checkId)`;
- as referências normalizadas e a ordem plana descrevem a mesma execução;
- quando o provedor de repositório está configurado, `RepositoryReport` existe
  mesmo diante de falha de preflight ou snapshot e contém
  `RepositoryIntegrityResult` com estado, duração e causa condicional;
- snapshots indisponíveis são omitidos, enquanto snapshots disponíveis e
  vazios são serializados como `[]`;
- `repository.integrity` contribui exatamente uma ocorrência para o resumo
  geral sem aparecer nos resultados de checks ou poluir a composição
  declarada;
- com repositório, a soma dos contadores gerais é `checks.length + 1`; sem
  repositório, é `checks.length`;
- sem provedor de repositório, `repository` é omitido e nenhuma ocorrência
  sintética entra no resumo geral;
- os comandos de inspeção não executam ferramentas nem alteram o workspace;
- os testes específicos e o gate geral terminam sem mutações inesperadas no
  repositório.
