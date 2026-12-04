# Fase 07 — Publicação E Distribuição

Estado: pendente. Dependência: [06](06-incremental-format.md) aprovada.
Ler [state](state.md) e [contratos](contracts.md).

## 1. Especificação

Disponibilizar releases prontas por idioma e compatibilidade. Publicar não refaz
DuckDB; descoberta/download não enfileira geração. O destino inicial é o
armazenamento local do hub e HTTP local.

## 2. Contrato/Schema

Fechar promoção, manifesto e downloads. O manifesto assinado declara canal,
sequência, release, schema, capacidades, locales, snapshots/deltas, objetos,
tamanhos, hashes e atribuições necessárias. Definir locale ausente, incompatibilidade,
nenhuma atualização e base sem delta, com respostas verificáveis.

Escolher algoritmo e biblioteca de assinatura assimétrica antes de instalar.
Definir bytes canônicos e confiança de desenvolvimento/produção. O cliente
recebe a chave pública; a credencial Bearer do operador tem outra função.

Promover somente conjuntos completos, verificando disponibilidade dos objetos.
Retenção preserva snapshots/deltas suportados e mídias referenciadas. Fechar ordem
filesystem/transação e recuperação de falhas sem pressupor transação distribuída.

## 3. Teste

Publicar, repetir e interromper antes de cada transição; o canal válido permanece
utilizável. Cobrir concorrência, assinatura inválida, locale/schema incompatível,
release incompleta, replay e caminhos arbitrários. Transferir bytes reais por
HTTP com Range/retomada, ETag, limites e hashes corretos.

## 4. Implementação Mínima

Usar controllers, serviços e locks/transações Rails. Artefatos publicados são
imutáveis e pertencem a releases registradas. Fonte e staging não são acessíveis
pelo cliente. Fechar procedimento local de assinatura sem segredos no Git ou logs.

## 5. Quality Gate

Em `apps/hub-server`, criar e executar:

```sh
mise exec -- bin/rails test test/integration/publications_test.rb test/integration/artifact_downloads_test.rb
```

Exigir download real, assinatura e preservação do canal sob falha. Completar os
[gates comuns](contracts.md#disciplina-e-gates-comuns). Próxima fase: [08](08-app-consumption.md).
