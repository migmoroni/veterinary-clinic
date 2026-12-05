# Consumidores Do Catálogo No App

Auditoria dos consumidores que participam da reforma em H05. O produtor
externo entrega o catálogo e H03/H04 recebem/publicam os pacotes antes desse consumo. As referências
abaixo descrevem código e DDL presentes, sem propor conversão de dados privados.

| Consumidor presente | Contrato de consumo definido |
| --- | --- |
| `packages/engine/src/storage/{contracts,database_manifest,sqlite,data,sql_bridge}.rs` | Abrir o catálogo obtido, conferir application/user version, permitir consultas e manter a conexão privada independente. O bridge é genérico; não embutir interpretação clínica nele. |
| `packages/core-local/src/sqlite/client.ts` | As consultas públicas usam a conexão do catálogo instalado; ausência é um estado explícito, com obtenção após instalar o app. |
| `packages/core-local/src/sqlite/create/system/main/{schema,seeds,refresh}.ts` | A criação e os seeds de catálogo internos são removidos quando o consumo externo for ativado. O build do app permanece sem JSON de autoria, banco inicial ou dependência do hub. |
| `packages/modules/src/knowledge/repositories/product-catalog.repository.ts` | `product_components` distingue papéis e quantidade; `product_organizations` distingue fabricante, marca e distribuidor. Produto não pressupõe fabricante único, UUID ou nome único. Apresentações têm IDs locais qualificados. |
| `packages/modules/src/knowledge/repositories/manufacturer-catalog.repository.ts` | Ler `catalog.organization`, papéis, contatos, localidades e classificações. Preferências e itens privados continuam no banco privado. |
| `packages/modules/src/knowledge/repositories/active-ingredient-catalog.repository.ts` | O catálogo público usa substance, incluindo nomes normativos, relações e MeSH/ChEBI/ATCvet. Não restringir a entidade ao papel de princípio ativo. |
| `packages/modules/src/knowledge/repositories/condition-catalog.repository.ts` | Condição é mais ampla que doença: ler classificações, MeSH, táxons relevantes, agentes e substâncias causais sem confundir os papéis. |
| `packages/modules/src/knowledge/repositories/breed-reference.repository.ts` | Ler `life.entry` por classificação tipada e seus pais editoriais; o modelo público permite qualquer rank. Medidas têm fonte, unidade, intervalo e contexto. Os nomes são localizados no catálogo, sem depender de chaves i18n geradas do acervo. |
| `packages/app-services/src/search/{knowledge-search,treatment-catalog-search}.service.ts` | Pesquisar nomes/aliases e relações tabulares. Filtros usam IDs de táxon, conceito e localidade; não deduzir espécie, jurisdição ou disponibilidade pelo idioma. |
| `packages/types/src/domain/{product,manufacturer,active-ingredient,condition,pet,treatment}/` | Separar tipos públicos dos privados. Os públicos não presumem UUID, apenas cães/gatos, tipos hierárquicos embutidos ou arrays serializados de relações. Valores decimais de catálogo preservam coeficiente/expoente. |
| `packages/modules/src/knowledge/{products,manufacturers,active_ingredients,conditions,breeds}/` | Páginas e filtros leem os tipos atuais do catálogo, incluindo fontes, créditos, descritores de mídia e estados sem conteúdo. Táxons também possuem páginas por ID. |
| `packages/modules/src/medical_records/repositories/treatment-protocol.repository.ts` | A aplicação de um template cria protocolo, itens e doses privados com IDs próprios e períodos entre etapas. O ID público pode registrar proveniência; não rege a instância. |
| `packages/modules/src/medical_records/repositories/treatment.repository.ts` | Os fatos clínicos conservam seus IDs/referências após retirada do conteúdo. Resolver um ID ausente informa indisponibilidade; não altera o tratamento nem inventa substituto. |

## Identidades E Banco Privado

O DDL de `packages/core-local/src/sqlite/create/system/main/schema.ts` exige UUIDv4
para vários IDs públicos, nomes normalizados únicos e categorias fixas. O contrato
autoral usa identificadores textuais globais de até 200 caracteres, com nomes
repetidos permitidos e perfis explícitos. Essas identidades não são equivalentes.

No DDL privado de `packages/core-local/src/sqlite/create/user/main/schema.ts`,
`treatment_protocol_items.catalog_item_id` exige UUID, enquanto `pets.species`
e `pets.breed` são textos com limites próprios. A H05 deve atualizar os DDLs
canônicos de criação e tipos relevantes para novas referências. Não usar aliases,
nomes, pastas ou posição para converter uma referência existente. Se a operação
sobre um banco privado existente exigir conversão, apresentar essa dependência
ao usuário antes de implementá-la. Este gate não autoriza migrations ou backfills.

O catálogo usa FKs internas; o banco privado guarda referências lógicas externas.
Uma referência clínica já registrada conserva o ID original e seus próprios fatos.
Os novos fluxos só oferecem seleções disponíveis no catálogo ativo. Atualizações
do catálogo não escrevem em registros privados.

## Provas Obrigatórias De Consumo

Na H05: iniciar sem catálogo; obter o idioma selecionado; consultar os 13
perfis, seus vínculos e páginas; distinguir IDs globais/locais e nomes iguais;
mostrar uma referência retirada sem apagar o histórico; aplicar um template,
alterar a cópia privada e verificar que alterar/retirar o template preserva essa
cópia; manter o uso offline após instalar o pacote.

Na H06: executar A → B → C, incluindo remoções e falhas interrompidas, e
confrontar fatos e bytes do banco privado antes/depois. O conteúdo instalado é
substituído atomicamente, sem depender do acervo autoral no computador do cliente.
