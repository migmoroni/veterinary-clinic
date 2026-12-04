# ADR 001 — Rails Controla O Pipeline De Conhecimento

Status: adotada. O andamento da implementação está no [state](../state.md).

## Decisão

A API Rails é o primeiro componente implementado e a entrada operacional de
todo o pipeline. Active Record guarda os registros operacionais; Active Job e
Solid Queue recebem o trabalho assíncrono; serviços Rails capturam a fonte,
validam conteúdo, iniciam a transformação e publicam releases. Usar a fila
persistente também na máquina do autor. O Rails documenta esses componentes em
[Active Job](https://guides.rubyonrails.org/active_job_basics.html) e
[Solid Queue](https://github.com/rails/solid_queue).

DuckDB executa em um processo interno ao ambiente do servidor. O binding Python
oficial e o SQLite da biblioteca padrão atendem à projeção e exportação; esse
componente fica em `apps/hub-server/pipeline`. Não possui API, fila, publicação,
configuração de fonte ou histórico operacional próprios. Rails controla seus
argumentos, recursos, saída e término. Versões e ferramentas são fixadas antes
de instalar e executar, com os checkpoints do projeto.

Os testes unitários podem isolar SQL e transformação. Os gates do pipeline exigem
o caminho real pela API e worker; executar um script isolado não conclui o build
operacional. Não há uma CLI de produção paralela para o operador administrar.

## Motivo E Consequências

O objetivo é operar o servidor localmente e depois hospedá-lo em outra máquina.
Usar desde o início suas rotas, persistência, jobs, testes e instrumentação evita
criar infraestrutura de operação adicional para o gerador. O custo explícito é
manter Ruby/Rails, Python/DuckDB e o worker no ambiente produtor. O app recebe
SQLite e mídias prontos e não recebe essas dependências.

A [ADR 003](003-composed-source-contract.md) define a fonte composta e o pacote
contratual fixado no produtor. O banco operacional do Rails e os catálogos
SQLite publicados têm contratos e ciclos distintos. O acervo editorial permanece na pasta externa sincronizada;
não é carregado como uma segunda fonte de autoria em Active Record.

## Fronteiras

O hub distribui conteúdos adicionais. A CI futura do executável permanece no
repositório do `vet-app`, com GitHub Actions, Cloudflare R2 e downloads no site.
Ela não opera este pipeline. Prontuários, billing e sincronização de dados privados
pertencem a outro servidor.

O [índice](../README.md) organiza os arquivos de fase; os [contratos](../contracts.md)
definem as regras comuns. Cada fase especifica seus schemas, testes e gates.
Esta decisão não autoriza migrations, dependências não declaradas ou publicação externa.
