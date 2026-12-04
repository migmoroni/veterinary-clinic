# Fase 06 — Formato Incremental

Estado: pendente. Dependência: [05](05-complete-catalogs-and-scale.md) aprovada.
Ler [state](state.md) e [contratos](contracts.md).

## 1. Especificação

Escolher um codec único para atualizar pacotes produzidos pelo hub. Usar as
unidades verificadas da fonte: entidade, documento por locale, recurso/variante
e retirada. Separar mudança lógica, reorganização de arquivos e identidade física.

## 2. Contrato/Schema

Comparar patch binário mantido com SQLite Session, verificando suas restrições
contra o DDL atual. O engine declara `rusqlite` com `session`; isso não escolhe o
codec. Pesquisa em fontes primárias e autorização de dependências precedem ensaios.

Fechar schema, locale, base, destino, formato e prova de integridade final. Uma
base é identificada por conteúdo verificado, sem confiar só em versão declarada.
Definir representação canônica, retirada de linhas/arestas, ordem e números.
Mudança de schema, primeira instalação, base fora da janela e delta maior que
snapshot usam snapshot compatível. Não criar migrations de catálogos.

Mídias são objetos externos: transferir somente bytes necessários ainda ausentes.
O delta deve incluir metadados que preservem fontes, direitos e fechamento de
referências. Não reutilizar o protocolo de sincronização privada para conteúdo.

## 3. Teste

Gerar A/B/C pela API: sem alteração, 0,1% de linhas alteradas, uma tradução,
um fato neutro, uma página taxonômica, uma variante, uma retirada e reordenação
física da fonte. Verificar que os demais locales mantêm sua identidade quando cabível.

Aplicar com a biblioteca real do consumidor. Medir bytes sob compressão igual,
tempo, RSS e disco. Na alteração pequena, exigir delta menor que 25% do snapshot
e aplicação com RSS até 512 MiB no cenário de 1 GiB. Cobrir base errada e corrupção.

## 4. Implementação Mínima

Registrar ADR e medições, manter o codec escolhido e remover o experimento
alternativo do caminho operacional. O worker gera deltas de releases registradas;
requisições de clientes não iniciam builds personalizados. Identidade lógica e
hash físico permanecem critérios separados quando o formato exigir.

## 5. Quality Gate

Em `apps/hub-server`, criar e executar:

```sh
mise exec -- bin/rails test test/integration/delta_build_test.rb
```

Nenhuma opção que falhe o contrato recebe aprovação. Completar os
[gates comuns](contracts.md#disciplina-e-gates-comuns). Próxima fase: [07](07-publication.md).
