# Acervo Externo De Conhecimento

O acervo completo vive em `../veterinary-clinic-data/knowledge`, fora do Git e
sincronizado pela solução de nuvem do operador. JSON, Markdown e mídias são
materializados nessa máquina antes de solicitar captura ao Rails. Contratos,
DDL, SQL e testes pertencem ao monorepo.

## Autoria

`knowledge/` contém somente `source.json` e seus arquivos inventariados. JSON usa
arrays de um único tipo com IDs e referências explícitos; cada entidade possui
traduções nos seis idiomas. Taxonomias declaram pai e posição por registro.
Seções declaram proprietário, título, ordem e caminhos Markdown por idioma.
Mídias declaram chaves estáveis, caminhos, MIME, legendas e alternativas; seus
bytes são distribuídos em objetos compartilhados por SHA-256.

Pastas e nomes de arquivos organizam a edição; não atribuem identidade ou tipo.
O inventário declara o tipo de cada JSON. As definições atuais estão nos
[contratos](../apps/hub-server/contracts/README.md), na
[matriz de consumo](../apps/hub-server/contracts/catalog-matrix.md) e no
[perfil de escala](../apps/hub-server/contracts/corpus.md).
Guias de autoria, modelos editoriais e relatórios ficam ao lado de `knowledge/`,
sem fazer parte do inventário de entrada.

Depois de editar o acervo, declarar novos caminhos/tipos no inventário e executar
em `apps/hub-server`, com o ambiente do operador configurado:

```sh
mise exec -- bin/rails hub:source:seal
mise exec -- bin/rails hub:source:audit
```

O primeiro comando confere a fonte e atualiza atomicamente tamanhos e SHA-256 dos
caminhos declarados; não gera SQLite nem descobre tipos. O segundo é somente
leitura e imprime cobertura, identidade da fonte e resultado da validação.
O relatório pode ser salvo fora da raiz de autoria.

A partir da raiz do monorepo, este comando delega ao mesmo auditor Rails usando
estado e credenciais temporários, sem acessar o banco operacional do usuário:

```sh
pnpm knowledge:audit -- --source ../veterinary-clinic-data/knowledge
```

O caminho é obrigatório. Ruby, Bundler e gems já devem estar disponíveis via
mise; a auditoria não instala dependências.

## Captura E Build

1. Sincronizar e materializar todos os bytes da fonte, incluindo mídias.
2. Solicitar `POST /admin/source-revisions` com o SHA-256 de `source.json`.
3. Solicitar `POST /admin/builds` para essa revisão e os idiomas desejados.
4. Consultar execução e release pela API administrativa.

API e worker usam processos separados. O worker fecha um snapshot imutável e
executa DuckDB sobre ele, produzindo um SQLite por idioma, `media.json` e objetos
compartilhados. Integridade, FKs, contratos e hashes são conferidos antes de
registrar a release. A raiz operacional é externa e disjunta da fonte.
A captura/build não escreve na autoria nem implementa sincronização de nuvem.

A [operação do hub](../apps/hub-server/README.md) detalha configuração e comandos.
Delta, publicação assinada e integração do app seguem as próximas fases do
[plano](plans/knowledge-server/README.md). A integração da fase 08 prevê o build do app sem catálogo e a obtenção posterior
do pacote compatível no idioma escolhido.
