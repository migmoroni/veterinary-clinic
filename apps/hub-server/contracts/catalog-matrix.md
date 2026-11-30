# Matriz De Conhecimento

Os contratos de autoria são independentes das pastas editoriais e dos tipos do
cliente. IDs são valores autorais persistentes: mover, traduzir ou reclassificar
um registro não altera sua identidade. Registros inativos continuam referenciáveis.

| Domínio | Identidade | Relações | Traduções | Consumidores atuais | Projeção SQLite |
| --- | --- | --- | --- | --- | --- |
| Produto | UUID; os 62 IDs do acervo coincidem com os defaults | Fabricante, ingredientes, classificações, táxons aplicáveis e alvos | Nome, aliases, seções e legendas | `packages/types/src/domain/product/{catalog,default-catalog}.ts`; `packages/modules/src/knowledge/repositories/product-catalog.repository.ts`; tratamentos | `products`, `product_ingredients`, `entity_terms` |
| Fabricante | UUID; os 12 IDs coincidem com os defaults | Tipo, classificações e regiões | Nome, aliases e perfil | `packages/types/src/domain/manufacturer`; repository de fabricantes | `manufacturers`, `entity_terms`, `entity_places` |
| Princípio ativo | UUID; os dois defaults existem entre os 17 registros autorais | Tipo, classificações e produtos | Nome, aliases e monografia | `packages/types/src/domain/active-ingredient`; repository de princípios ativos | `active_ingredients`, `product_ingredients`, `entity_terms` |
| Condição | UUID; o ID autoral coincide com o default | Tipo, classificações, regiões e alvos de produtos | Nome, aliases e monografia | `packages/types/src/domain/condition`; repository de condições | `conditions`, `entity_terms` |
| Vida/animais | UUID do perfil; identidade do termo taxonômico é distinta | Táxon, lugares de origem, tamanho e métricas por sexo/estágio | Nome taxonômico, aliases do perfil e seções | `packages/types/src/domain/pet/{taxonomy,breed-reference,default-breed-reference}.ts`; `packages/modules/src/knowledge/repositories/breed-reference.repository.ts` | `life_profiles`, `life_metrics`, `entity_places`, `terms` |
| Geografia | ID autoral estável, sem inferir identidade de nome/coordenadas | Pai explícito, códigos de país e centroide | Nome e aliases | Origens em `breed-reference`; seletores de geografia do app | `places`, `place_country_codes` |
| Taxonomia | ID explícito da taxonomia e ID explícito de cada termo | Pai explícito, domínio, finalidade, rank e ordem | Nome e aliases | Árvores e classificações em `packages/types/src/domain`; `packages/core-local/src/i18n/{type-tree,classification,breeds}` | `taxonomies`, `terms`, `entity_terms` |
| Protocolo | UUID preservado; doses possuem IDs próprios persistentes | Produtos, táxons aplicáveis, doses e validade | Nome, observação e rótulos de dose | `packages/types/src/domain/treatment/{default-protocol,protocol}.ts`; `packages/modules/src/medical_records/repositories/treatment-protocol.repository.ts` | `protocols`, `protocol_products`, `protocol_doses` |
| Editorial | ID explícito da seção, ligado ao proprietário | Ordem, chave editorial e Markdown por idioma | Título e documento em cada idioma | `sections` das extensões dos catálogos e perfis | `sections`, `documents` |
| Mídia | ID do descritor; SHA-256 identifica os bytes | Proprietário, arquivo relativo, posição e indicação de principal | Legendas por idioma | Coleções de imagens em `packages/core-local/src/sqlite/create/shared/catalog-entities.ts` e repositories | `media`; bytes externos ao SQLite |

## Identidades E Consumo

O app consulta hoje `manufacturer_catalog_items`, `active_ingredient_catalog_items`,
`condition_catalog_items`, `product_catalog_items`, `breed_reference_items` e
`treatment_protocols`. Extensões, aliases, tipos e espécies usam JSON em várias
dessas tabelas. A projeção pública possui relações explícitas e textos já
selecionados para um idioma. A fase 08 adapta queries e serviços ao contrato
público; não cria views ou aliases para conservar os schemas substituídos.

Perfis de vida usam UUIDs; referências de espécie e raça apontam para IDs de
termos, não para o ID do perfil. Os IDs canônicos desses termos preservam os
valores selecionados pelo app: `canine`, `feline`, `poodle`,
`polish-tatra-sheepdog` e os demais IDs explícitos do catálogo de raças. Cada
perfil conserva seu UUID autoral e declara esse termo em `taxonId`.

A auditoria identifica termo e perfil autoral para todas as 408 raças do app,
com IDs únicos, e lugar autoral para todas as suas origens. Os três protocolos
também preservam seus UUIDs. A fase 05 materializa essas identidades nos registros
de autoria organizados conforme o contrato; a geração não calcula IDs de nomes,
traduções, pastas ou posição. Outros termos recebem IDs técnicos explícitos,
únicos no vocabulário completo e independentes do pai. A fase 08 consulta os IDs
canônicos diretamente. Qualquer necessidade de converter referências privadas
depende de solicitação específica.

O engine usa `rusqlite 0.32.1`, com SQLite embarcado por `libsqlite3-sys 0.30.1`.
O DDL público é testado tanto no SQLite do produtor quanto nessa dependência do
engine. Não recebe prontuários, contas, dados privados, migrations ou tabelas de
sincronização do cliente. Os IDs públicos podem ser guardados como referências
lógicas no banco privado; não há foreign keys entre arquivos.
